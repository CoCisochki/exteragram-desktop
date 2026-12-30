#include "flutter_bridge/ayu/ayu_store_internal.h"
#include "flutter_bridge/ayu_store.h"

#include <sqlite3.h>

#include <algorithm>
#include <atomic>
#include <cctype>
#include <chrono>
#include <ctime>
#include <filesystem>
#include <fstream>
#include <iomanip>
#include <mutex>
#include <sstream>
#include <string_view>
#include <unordered_set>

namespace FlutterBridge {
using namespace AyuInternal;

namespace {

constexpr int64_t kMaxAutoCacheFileBytes = 15LL * 1024LL * 1024LL;

uint64_t Fnv1a64(const uint8_t *data, size_t len) {
	uint64_t h = 14695981039346656037ULL;
	for (size_t i = 0; i < len; ++i) {
		h ^= data[i];
		h *= 1099511628211ULL;
	}
	return h;
}

std::string HexId(int64_t id, uint64_t digest) {
	std::ostringstream oss;
	oss << std::hex << std::setfill('0') << std::setw(16)
		<< static_cast<uint64_t>(id) << "_" << std::setw(16) << digest;
	return oss.str();
}

std::vector<std::string> TouchOrInsertBlobLocked(
		const std::string &hash,
		int64_t docOrPhotoId,
		const std::string &localPath,
		int64_t sizeBytes) {
	if (!gDb || hash.empty() || localPath.empty()) {
		return {};
	}
	const int64_t now = NowUnixSeconds();
	StmtGuard stmt;
	if (sqlite3_prepare_v2(
			gDb,
			"INSERT INTO media_blobs(hash, doc_id, local_path, size_bytes, last_used_at) "
			"VALUES(?1, ?2, ?3, ?4, ?5) "
			"ON CONFLICT(hash) DO UPDATE SET last_used_at = excluded.last_used_at;",
			-1,
			&stmt.stmt,
			nullptr) == SQLITE_OK) {
		sqlite3_bind_text(stmt.stmt, 1, hash.c_str(), static_cast<int>(hash.size()), SQLITE_TRANSIENT);
		sqlite3_bind_int64(stmt.stmt, 2, docOrPhotoId);
		sqlite3_bind_text(stmt.stmt, 3, localPath.c_str(), static_cast<int>(localPath.size()), SQLITE_TRANSIENT);
		sqlite3_bind_int64(stmt.stmt, 4, sizeBytes);
		sqlite3_bind_int64(stmt.stmt, 5, now);
		sqlite3_step(stmt.stmt);
	}
	const int64_t quotaBytes =
		static_cast<int64_t>(std::max<int32_t>(256, gSettings.mediaQuotaMb))
		* 1024LL * 1024LL;
	return EnforceMediaQuotaLocked(quotaBytes, hash);
}

std::string LookupExistingBlobPathLocked(const std::string &hash) {
	if (!gDb || hash.empty()) {
		return "";
	}
	StmtGuard stmt;
	if (sqlite3_prepare_v2(
			gDb,
			"SELECT local_path FROM media_blobs WHERE hash = ?1 LIMIT 1;",
			-1,
			&stmt.stmt,
			nullptr) == SQLITE_OK) {
		sqlite3_bind_text(stmt.stmt, 1, hash.c_str(), static_cast<int>(hash.size()), SQLITE_TRANSIENT);
		if (sqlite3_step(stmt.stmt) == SQLITE_ROW) {
			const unsigned char *p = sqlite3_column_text(stmt.stmt, 0);
			if (p) {
				std::string path(reinterpret_cast<const char*>(p));
				std::error_code ec;
				if (fs::exists(PathFromUtf8(path), ec)) {
					return path;
				}
			}
		}
	}
	return "";
}

std::string SanitizeExtension(const std::string &extHint) {
	if (extHint.empty()) {
		return ".bin";
	}
	std::string out;
	if (extHint.front() != '.') {
		out.push_back('.');
	}
	for (char ch : extHint) {
		if ((ch >= 'a' && ch <= 'z') || (ch >= 'A' && ch <= 'Z')
			|| (ch >= '0' && ch <= '9') || ch == '.') {
			out.push_back(ch);
		}
		if (out.size() >= 12) {
			break;
		}
	}
	return out.size() <= 1 ? ".bin" : out;
}

} // namespace

std::string AyuArchiveMediaFile(
		int64_t docOrPhotoId,
		const std::string &sourcePathUtf8,
		const std::string &extHint) {
	if (sourcePathUtf8.empty()) {
		return "";
	}
	std::string mediaDir;
	{
		std::lock_guard<std::mutex> lock(gStoreMutex);
		if (!gDb || gMediaDir.empty() || !gSettings.saveDeletedMedia) {
			return "";
		}
		mediaDir = gMediaDir;
	}
	std::error_code ec;
	const fs::path src = PathFromUtf8(sourcePathUtf8);
	if (!fs::exists(src, ec) || !fs::is_regular_file(src, ec)) {
		return "";
	}
	const auto fileSize = static_cast<int64_t>(fs::file_size(src, ec));
	if (ec || fileSize <= 0 || fileSize > kMaxAutoCacheFileBytes) {
		return "";
	}
	std::ifstream in(src, std::ios::binary);
	if (!in) {
		return "";
	}
	std::vector<uint8_t> buf(static_cast<size_t>(fileSize));
	in.read(reinterpret_cast<char*>(buf.data()), fileSize);
	if (!in) {
		return "";
	}
	const std::string hash = HexId(docOrPhotoId, Fnv1a64(buf.data(), buf.size()));
	std::vector<std::string> pathsToRemove;
	std::string existingResult;
	{
		std::lock_guard<std::mutex> lock(gStoreMutex);
		if (!gDb || !gSettings.saveDeletedMedia) {
			return "";
		}
		const std::string existing = LookupExistingBlobPathLocked(hash);
		if (!existing.empty()) {
			pathsToRemove = TouchOrInsertBlobLocked(hash, docOrPhotoId, existing, fileSize);
			existingResult = existing;
		}
	}
	if (!existingResult.empty()) {
		RemovePathsUnlocked(pathsToRemove);
		return existingResult;
	}
	static std::atomic<uint64_t> tmpSeq{0};
	const fs::path dst = PathFromUtf8(mediaDir) / (hash + SanitizeExtension(extHint));
	const fs::path tmp = PathFromUtf8(
		PathToUtf8(dst) + "." + std::to_string(++tmpSeq) + ".tmp");
	fs::copy_file(src, tmp, fs::copy_options::overwrite_existing, ec);
	if (ec) {
		std::error_code rmEc;
		fs::remove(tmp, rmEc);
		return "";
	}
	std::string resultPath;
	{
		std::lock_guard<std::mutex> lock(gStoreMutex);
		if (!gDb || !gSettings.saveDeletedMedia) {
			std::error_code rmEc;
			fs::remove(tmp, rmEc);
			return "";
		}
		const std::string existing = LookupExistingBlobPathLocked(hash);
		if (!existing.empty()) {
			std::error_code rmEc;
			fs::remove(tmp, rmEc);
			pathsToRemove = TouchOrInsertBlobLocked(hash, docOrPhotoId, existing, fileSize);
			resultPath = existing;
		} else {
			ec.clear();
			fs::rename(tmp, dst, ec);
			if (ec) {
				std::error_code rmEc;
				fs::remove(tmp, rmEc);
				return "";
			}
			const std::string dstPath = PathToUtf8(dst);
			pathsToRemove = TouchOrInsertBlobLocked(hash, docOrPhotoId, dstPath, fileSize);
			resultPath = dstPath;
		}
	}
	RemovePathsUnlocked(pathsToRemove);
	return resultPath;
}

std::string AyuArchiveMediaBytes(
		int64_t docOrPhotoId,
		const uint8_t *bytes,
		size_t size,
		const std::string &extHint) {
	if (!bytes || size == 0 || static_cast<int64_t>(size) > kMaxAutoCacheFileBytes) {
		return "";
	}
	std::vector<std::string> pathsToRemove;
	std::string resultPath;
	{
		std::lock_guard<std::mutex> lock(gStoreMutex);
		if (!gDb || gMediaDir.empty() || !gSettings.saveDeletedMedia) {
			return "";
		}
		const std::string hash = HexId(docOrPhotoId, Fnv1a64(bytes, size));
		const std::string existing = LookupExistingBlobPathLocked(hash);
		if (!existing.empty()) {
			pathsToRemove = TouchOrInsertBlobLocked(hash, docOrPhotoId, existing, static_cast<int64_t>(size));
			resultPath = existing;
		} else {
			const fs::path dst = PathFromUtf8(gMediaDir) / (hash + SanitizeExtension(extHint));
			std::ofstream out(dst, std::ios::binary | std::ios::trunc);
			if (!out) {
				return "";
			}
			out.write(reinterpret_cast<const char*>(bytes), static_cast<std::streamsize>(size));
			out.close();
			if (!out) {
				return "";
			}
			const std::string dstPath = PathToUtf8(dst);
			pathsToRemove = TouchOrInsertBlobLocked(hash, docOrPhotoId, dstPath, static_cast<int64_t>(size));
			resultPath = dstPath;
		}
	}
	RemovePathsUnlocked(pathsToRemove);
	return resultPath;
}

void AyuRecordDeletedMessage(const AyuDeletedMessage &msg) {
	if (msg.peerId == 0 || msg.msgId <= 0) {
		return;
	}
	std::lock_guard<std::mutex> lock(gStoreMutex);
	if (!gDb || !gSettings.saveDeletedMessages) {
		return;
	}
	const int64_t deletedAt = msg.deletedAt > 0 ? msg.deletedAt : NowUnixSeconds();
	const uint64_t acctId = (msg.accountUserId != 0)
		? msg.accountUserId
		: gCurrentAccountUserId.load(std::memory_order_acquire);
	if (acctId == 0) {
		return;
	}
	StmtGuard stmt;
	if (sqlite3_prepare_v2(
			gDb,
			"INSERT INTO deleted_messages("
			"peer_id, msg_id, from_id, from_name, from_color_index, date, deleted_at, "
			"is_out, text, entities_json, media_type, media_label, media_blob_path, "
			"account_user_id, topic_id, reply_to_msg_id, grouped_id, fwd_from_name) "
			"VALUES(?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9, ?10, ?11, ?12, ?13, ?14, ?15, ?16, ?17, ?18) "
			"ON CONFLICT(account_user_id, peer_id, msg_id) DO UPDATE SET "
			"deleted_at = excluded.deleted_at, "
			"text = CASE WHEN deleted_messages.text = '' THEN excluded.text ELSE deleted_messages.text END, "
			"media_label = CASE WHEN deleted_messages.media_label = '' THEN excluded.media_label ELSE deleted_messages.media_label END, "
			"topic_id = CASE WHEN deleted_messages.topic_id = 0 THEN excluded.topic_id ELSE deleted_messages.topic_id END, "
			"reply_to_msg_id = CASE WHEN deleted_messages.reply_to_msg_id = 0 THEN excluded.reply_to_msg_id ELSE deleted_messages.reply_to_msg_id END, "
			"grouped_id = CASE WHEN deleted_messages.grouped_id = 0 THEN excluded.grouped_id ELSE deleted_messages.grouped_id END, "
			"fwd_from_name = CASE WHEN deleted_messages.fwd_from_name = '' THEN excluded.fwd_from_name ELSE deleted_messages.fwd_from_name END, "
			"media_blob_path = CASE WHEN deleted_messages.media_blob_path = '' "
			"THEN excluded.media_blob_path ELSE deleted_messages.media_blob_path END;",
			-1,
			&stmt.stmt,
			nullptr) != SQLITE_OK) {
		return;
	}
	sqlite3_bind_int64(stmt.stmt, 1, static_cast<int64_t>(msg.peerId));
	sqlite3_bind_int64(stmt.stmt, 2, msg.msgId);
	sqlite3_bind_int64(stmt.stmt, 3, static_cast<int64_t>(msg.fromId));
	sqlite3_bind_text(stmt.stmt, 4, msg.fromName.c_str(), static_cast<int>(msg.fromName.size()), SQLITE_TRANSIENT);
	sqlite3_bind_int(stmt.stmt, 5, msg.fromColorIndex);
	sqlite3_bind_int64(stmt.stmt, 6, msg.date);
	sqlite3_bind_int64(stmt.stmt, 7, deletedAt);
	sqlite3_bind_int(stmt.stmt, 8, msg.isOut ? 1 : 0);
	sqlite3_bind_text(stmt.stmt, 9, msg.text.c_str(), static_cast<int>(msg.text.size()), SQLITE_TRANSIENT);
	sqlite3_bind_text(stmt.stmt, 10, msg.entitiesJson.c_str(), static_cast<int>(msg.entitiesJson.size()), SQLITE_TRANSIENT);
	sqlite3_bind_text(stmt.stmt, 11, msg.mediaType.c_str(), static_cast<int>(msg.mediaType.size()), SQLITE_TRANSIENT);
	sqlite3_bind_text(stmt.stmt, 12, msg.mediaLabel.c_str(), static_cast<int>(msg.mediaLabel.size()), SQLITE_TRANSIENT);
	sqlite3_bind_text(stmt.stmt, 13, msg.mediaBlobPath.c_str(), static_cast<int>(msg.mediaBlobPath.size()), SQLITE_TRANSIENT);
	sqlite3_bind_int64(stmt.stmt, 14, static_cast<int64_t>(acctId));
	sqlite3_bind_int64(stmt.stmt, 15, msg.topicId);
	sqlite3_bind_int64(stmt.stmt, 16, msg.replyToMsgId);
	sqlite3_bind_int64(stmt.stmt, 17, msg.groupedId);
	sqlite3_bind_text(stmt.stmt, 18, msg.fwdFromName.c_str(), static_cast<int>(msg.fwdFromName.size()), SQLITE_TRANSIENT);
	sqlite3_step(stmt.stmt);
}

void AyuRecordPreEdit(
		uint64_t peerId,
		int64_t msgId,
		int64_t editedAt,
		const std::string &prevText,
		const std::string &prevMediaLabel,
		uint64_t accountUserId) {
	if (peerId == 0 || msgId <= 0) {
		return;
	}
	std::lock_guard<std::mutex> lock(gStoreMutex);
	if (!gDb || !gSettings.saveEditHistory) {
		return;
	}
	const int64_t ts = editedAt > 0 ? editedAt : NowUnixSeconds();
	const uint64_t acctId = accountUserId
		? accountUserId
		: gCurrentAccountUserId.load(std::memory_order_acquire);
	if (acctId == 0) {
		return;
	}
	{
		StmtGuard checkStmt;
		if (sqlite3_prepare_v2(
				gDb,
				"SELECT prev_text, prev_media_label FROM edit_history "
				"WHERE account_user_id = ?1 AND peer_id = ?2 AND msg_id = ?3 "
				"ORDER BY id DESC LIMIT 1;",
				-1,
				&checkStmt.stmt,
				nullptr) == SQLITE_OK) {
			sqlite3_bind_int64(checkStmt.stmt, 1, static_cast<int64_t>(acctId));
			sqlite3_bind_int64(checkStmt.stmt, 2, static_cast<int64_t>(peerId));
			sqlite3_bind_int64(checkStmt.stmt, 3, msgId);
			if (sqlite3_step(checkStmt.stmt) == SQLITE_ROW) {
				const auto *t = sqlite3_column_text(checkStmt.stmt, 0);
				const auto *m = sqlite3_column_text(checkStmt.stmt, 1);
				const std::string_view lastText(
					t ? reinterpret_cast<const char*>(t) : "",
					t ? static_cast<size_t>(sqlite3_column_bytes(checkStmt.stmt, 0)) : 0);
				const std::string_view lastMedia(
					m ? reinterpret_cast<const char*>(m) : "",
					m ? static_cast<size_t>(sqlite3_column_bytes(checkStmt.stmt, 1)) : 0);
				if (lastText == prevText && lastMedia == prevMediaLabel) {
					return;
				}
			}
		}
	}
	StmtGuard stmt;
	if (sqlite3_prepare_v2(
			gDb,
			"INSERT INTO edit_history(peer_id, msg_id, edited_at, prev_text, prev_media_label, account_user_id) "
			"VALUES(?1, ?2, ?3, ?4, ?5, ?6);",
			-1,
			&stmt.stmt,
			nullptr) != SQLITE_OK) {
		return;
	}
	sqlite3_bind_int64(stmt.stmt, 1, static_cast<int64_t>(peerId));
	sqlite3_bind_int64(stmt.stmt, 2, msgId);
	sqlite3_bind_int64(stmt.stmt, 3, ts);
	sqlite3_bind_text(stmt.stmt, 4, prevText.c_str(), static_cast<int>(prevText.size()), SQLITE_TRANSIENT);
	sqlite3_bind_text(stmt.stmt, 5, prevMediaLabel.c_str(), static_cast<int>(prevMediaLabel.size()), SQLITE_TRANSIENT);
	sqlite3_bind_int64(stmt.stmt, 6, static_cast<int64_t>(acctId));
	sqlite3_step(stmt.stmt);
}

std::vector<AyuDeletedMessage> AyuLoadDeletedInRange(
		uint64_t peerId,
		int64_t minMsgId,
		int64_t maxMsgId,
		int64_t topicId) {
	std::vector<AyuDeletedMessage> result;
	if (peerId == 0) {
		return result;
	}
	std::lock_guard<std::mutex> lock(gStoreMutex);
	if (!gDb || !gSettings.saveDeletedMessages) {
		return result;
	}
	const uint64_t acctId = gCurrentAccountUserId.load(std::memory_order_acquire);
	if (acctId == 0) {
		return result;
	}
	StmtGuard stmt;
	if (sqlite3_prepare_v2(
			gDb,
			"SELECT msg_id, from_id, from_name, from_color_index, date, deleted_at, "
			"is_out, text, entities_json, media_type, media_label, media_blob_path, "
			"account_user_id, topic_id, reply_to_msg_id, grouped_id, fwd_from_name "
			"FROM deleted_messages "
			"WHERE peer_id = ?1 AND msg_id >= ?2 AND msg_id <= ?3 "
			"AND account_user_id = ?4 "
			"AND (?5 <= 0 OR topic_id = ?5) "
			"ORDER BY msg_id ASC LIMIT 100;",
			-1,
			&stmt.stmt,
			nullptr) != SQLITE_OK) {
		return result;
	}
	sqlite3_bind_int64(stmt.stmt, 1, static_cast<int64_t>(peerId));
	sqlite3_bind_int64(stmt.stmt, 2, minMsgId);
	sqlite3_bind_int64(stmt.stmt, 3, maxMsgId);
	sqlite3_bind_int64(stmt.stmt, 4, static_cast<int64_t>(acctId));
	sqlite3_bind_int64(stmt.stmt, 5, topicId);
	while (sqlite3_step(stmt.stmt) == SQLITE_ROW) {
		AyuDeletedMessage m;
		m.peerId = peerId;
		m.msgId = sqlite3_column_int64(stmt.stmt, 0);
		m.fromId = static_cast<uint64_t>(sqlite3_column_int64(stmt.stmt, 1));
		if (const auto *s = sqlite3_column_text(stmt.stmt, 2)) {
			m.fromName = reinterpret_cast<const char*>(s);
		}
		m.fromColorIndex = sqlite3_column_int(stmt.stmt, 3);
		m.date = sqlite3_column_int64(stmt.stmt, 4);
		m.deletedAt = sqlite3_column_int64(stmt.stmt, 5);
		m.isOut = sqlite3_column_int(stmt.stmt, 6) != 0;
		if (const auto *s = sqlite3_column_text(stmt.stmt, 7)) {
			m.text = reinterpret_cast<const char*>(s);
		}
		if (const auto *s = sqlite3_column_text(stmt.stmt, 8)) {
			m.entitiesJson = reinterpret_cast<const char*>(s);
		}
		if (const auto *s = sqlite3_column_text(stmt.stmt, 9)) {
			m.mediaType = reinterpret_cast<const char*>(s);
		}
		if (const auto *s = sqlite3_column_text(stmt.stmt, 10)) {
			m.mediaLabel = reinterpret_cast<const char*>(s);
		}
		if (const auto *s = sqlite3_column_text(stmt.stmt, 11)) {
			m.mediaBlobPath = reinterpret_cast<const char*>(s);
		}
		m.accountUserId = static_cast<uint64_t>(sqlite3_column_int64(stmt.stmt, 12));
		m.topicId = sqlite3_column_int64(stmt.stmt, 13);
		m.replyToMsgId = sqlite3_column_int64(stmt.stmt, 14);
		m.groupedId = sqlite3_column_int64(stmt.stmt, 15);
		if (const auto *s = sqlite3_column_text(stmt.stmt, 16)) {
			m.fwdFromName = reinterpret_cast<const char*>(s);
		}
		result.push_back(std::move(m));
	}
	return result;
}

int32_t AyuCountEditHistory(uint64_t peerId, int64_t msgId) {
	if (peerId == 0 || msgId <= 0) {
		return 0;
	}
	std::lock_guard<std::mutex> lock(gStoreMutex);
	if (!gDb) {
		return 0;
	}
	const uint64_t acctId = gCurrentAccountUserId.load(std::memory_order_acquire);
	if (acctId == 0) {
		return 0;
	}
	StmtGuard stmt;
	if (sqlite3_prepare_v2(
			gDb,
			"SELECT COUNT(*) FROM edit_history WHERE peer_id = ?1 AND msg_id = ?2 "
			"AND account_user_id = ?3;",
			-1,
			&stmt.stmt,
			nullptr) != SQLITE_OK) {
		return 0;
	}
	sqlite3_bind_int64(stmt.stmt, 1, static_cast<int64_t>(peerId));
	sqlite3_bind_int64(stmt.stmt, 2, msgId);
	sqlite3_bind_int64(stmt.stmt, 3, static_cast<int64_t>(acctId));
	if (sqlite3_step(stmt.stmt) == SQLITE_ROW) {
		return sqlite3_column_int(stmt.stmt, 0);
	}
	return 0;
}

std::unordered_map<int64_t, int32_t> AyuCountEditHistoryMap(
		uint64_t peerId,
		int64_t minMsgId,
		int64_t maxMsgId) {
	std::unordered_map<int64_t, int32_t> counts;
	if (peerId == 0 || minMsgId > maxMsgId) {
		return counts;
	}
	std::lock_guard<std::mutex> lock(gStoreMutex);
	if (!gDb) {
		return counts;
	}
	const uint64_t acctId = gCurrentAccountUserId.load(std::memory_order_acquire);
	if (acctId == 0) {
		return counts;
	}
	StmtGuard stmt;
	if (sqlite3_prepare_v2(
			gDb,
			"SELECT msg_id, COUNT(*) FROM edit_history "
			"WHERE peer_id = ?1 AND msg_id >= ?2 AND msg_id <= ?3 "
			"AND account_user_id = ?4 "
			"GROUP BY msg_id;",
			-1,
			&stmt.stmt,
			nullptr) != SQLITE_OK) {
		return counts;
	}
	sqlite3_bind_int64(stmt.stmt, 1, static_cast<int64_t>(peerId));
	sqlite3_bind_int64(stmt.stmt, 2, minMsgId);
	sqlite3_bind_int64(stmt.stmt, 3, maxMsgId);
	sqlite3_bind_int64(stmt.stmt, 4, static_cast<int64_t>(acctId));
	while (sqlite3_step(stmt.stmt) == SQLITE_ROW) {
		const int64_t mid = sqlite3_column_int64(stmt.stmt, 0);
		const int32_t cnt = sqlite3_column_int(stmt.stmt, 1);
		if (cnt > 0) {
			counts[mid] = cnt;
		}
	}
	return counts;
}

std::string AyuDownloadCacheDir() {
	std::lock_guard<std::mutex> lock(gStoreMutex);
	return gDownloadCacheDir;
}

std::vector<AyuEditHistoryItem> AyuLoadEditHistory(
		uint64_t peerId,
		int64_t msgId) {
	std::vector<AyuEditHistoryItem> result;
	if (peerId == 0 || msgId <= 0) {
		return result;
	}
	std::lock_guard<std::mutex> lock(gStoreMutex);
	if (!gDb) {
		return result;
	}
	const uint64_t acctId = gCurrentAccountUserId.load(std::memory_order_acquire);
	if (acctId == 0) {
		return result;
	}
	StmtGuard stmt;
	if (sqlite3_prepare_v2(
			gDb,
			"SELECT edited_at, prev_text, prev_media_label FROM edit_history "
			"WHERE peer_id = ?1 AND msg_id = ?2 "
			"AND account_user_id = ?3 "
			"ORDER BY id DESC LIMIT 50;",
			-1,
			&stmt.stmt,
			nullptr) != SQLITE_OK) {
		return result;
	}
	sqlite3_bind_int64(stmt.stmt, 1, static_cast<int64_t>(peerId));
	sqlite3_bind_int64(stmt.stmt, 2, msgId);
	sqlite3_bind_int64(stmt.stmt, 3, static_cast<int64_t>(acctId));
	while (sqlite3_step(stmt.stmt) == SQLITE_ROW) {
		AyuEditHistoryItem item;
		item.editedAt = sqlite3_column_int64(stmt.stmt, 0);
		if (const auto *s = sqlite3_column_text(stmt.stmt, 1)) {
			item.prevText = reinterpret_cast<const char*>(s);
		}
		if (const auto *s = sqlite3_column_text(stmt.stmt, 2)) {
			item.prevMediaLabel = reinterpret_cast<const char*>(s);
		}
		result.push_back(std::move(item));
	}
	return result;
}

} // namespace FlutterBridge
