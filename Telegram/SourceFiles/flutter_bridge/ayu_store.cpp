#include "flutter_bridge/ayu_store.h"

#include <sqlite3.h>

#include <algorithm>
#include <atomic>
#include <chrono>
#include <filesystem>
#include <fstream>
#include <iomanip>
#include <mutex>
#include <sstream>
#include <unordered_set>

namespace FlutterBridge {
namespace {

namespace fs = std::filesystem;

constexpr int64_t kMaxAutoCacheFileBytes = 15LL * 1024LL * 1024LL;

std::mutex gStoreMutex;
sqlite3 *gDb = nullptr;
std::string gMediaDir;
std::string gDownloadCacheDir;
AyuSettings gSettings{};
std::unordered_set<uint64_t> gOneShotReadPeers;
std::atomic<uint64_t> gCurrentAccountUserId{0};
std::atomic<int> gDownloadBoostLevel{0};
std::atomic<bool> gSpyEnabled{false};
std::unordered_map<uint64_t, std::unordered_map<uint64_t, AyuPeerOverride>>
	gPeerOverrides;
std::vector<AyuRegexFilter> gRegexFilters;

int64_t NowUnixSeconds() {
	using namespace std::chrono;
	return duration_cast<seconds>(system_clock::now().time_since_epoch()).count();
}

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

bool ExecSql(sqlite3 *db, const char *sql) {
	if (!db || !sql) {
		return false;
	}
	char *err = nullptr;
	const int rc = sqlite3_exec(db, sql, nullptr, nullptr, &err);
	if (err) {
		sqlite3_free(err);
	}
	return rc == SQLITE_OK;
}

struct StmtGuard {
	sqlite3_stmt *stmt = nullptr;
	~StmtGuard() {
		if (stmt) {
			sqlite3_finalize(stmt);
		}
	}
};

void EnforceMediaQuotaLocked(int64_t maxBytes) {
	if (!gDb || maxBytes <= 0) {
		return;
	}
	StmtGuard sumStmt;
	int64_t totalBytes = 0;
	if (sqlite3_prepare_v2(
			gDb,
			"SELECT COALESCE(SUM(size_bytes), 0) FROM media_blobs;",
			-1,
			&sumStmt.stmt,
			nullptr) == SQLITE_OK) {
		if (sqlite3_step(sumStmt.stmt) == SQLITE_ROW) {
			totalBytes = sqlite3_column_int64(sumStmt.stmt, 0);
		}
	}
	if (totalBytes <= maxBytes) {
		return;
	}

	std::vector<std::string> toDeleteHashes;
	{
		StmtGuard selStmt;
		if (sqlite3_prepare_v2(
				gDb,
				"SELECT hash, local_path, size_bytes FROM media_blobs "
				"ORDER BY last_used_at ASC;",
				-1,
				&selStmt.stmt,
				nullptr) != SQLITE_OK) {
			return;
		}
		while (totalBytes > maxBytes && sqlite3_step(selStmt.stmt) == SQLITE_ROW) {
			const unsigned char *h = sqlite3_column_text(selStmt.stmt, 0);
			const unsigned char *p = sqlite3_column_text(selStmt.stmt, 1);
			const int64_t sz = sqlite3_column_int64(selStmt.stmt, 2);
			if (p) {
				std::error_code ec;
				fs::remove(reinterpret_cast<const char*>(p), ec);
			}
			if (h) {
				toDeleteHashes.emplace_back(reinterpret_cast<const char*>(h));
			}
			totalBytes -= sz;
		}
	}
	for (const auto &hash : toDeleteHashes) {
		StmtGuard delStmt;
		if (sqlite3_prepare_v2(
				gDb,
				"DELETE FROM media_blobs WHERE hash = ?1;",
				-1,
				&delStmt.stmt,
				nullptr) == SQLITE_OK) {
			sqlite3_bind_text(
				delStmt.stmt,
				1,
				hash.c_str(),
				static_cast<int>(hash.size()),
				SQLITE_TRANSIENT);
			sqlite3_step(delStmt.stmt);
		}
	}
}

void TouchOrInsertBlobLocked(
		const std::string &hash,
		int64_t docOrPhotoId,
		const std::string &localPath,
		int64_t sizeBytes) {
	if (!gDb || hash.empty() || localPath.empty()) {
		return;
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
	EnforceMediaQuotaLocked(quotaBytes);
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
				if (fs::exists(path, ec)) {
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

void AyuInit(const std::string &workDirUtf8) {
	std::lock_guard<std::mutex> lock(gStoreMutex);
	if (gDb || workDirUtf8.empty()) {
		return;
	}
	std::error_code ec;
	fs::path base(workDirUtf8);
	fs::create_directories(base, ec);
	fs::path mediaDir = base / "ayu_media";
	fs::create_directories(mediaDir, ec);
	gMediaDir = mediaDir.string();
	fs::path dlDir = base / "ayu_download_cache";
	fs::create_directories(dlDir, ec);
	gDownloadCacheDir = dlDir.string();

	const std::string dbPath = (base / "ayu_store.db").string();
	if (sqlite3_open_v2(
			dbPath.c_str(),
			&gDb,
			SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX,
			nullptr) != SQLITE_OK) {
		if (gDb) {
			sqlite3_close(gDb);
			gDb = nullptr;
		}
		return;
	}

	ExecSql(gDb, "PRAGMA journal_mode=WAL;");
	ExecSql(gDb, "PRAGMA synchronous=NORMAL;");
	ExecSql(gDb, "PRAGMA busy_timeout=5000;");
	ExecSql(gDb,
		"CREATE TABLE IF NOT EXISTS deleted_messages ("
		"  account_user_id INTEGER NOT NULL DEFAULT 0,"
		"  peer_id INTEGER NOT NULL,"
		"  msg_id INTEGER NOT NULL,"
		"  topic_id INTEGER NOT NULL DEFAULT 0,"
		"  reply_to_msg_id INTEGER NOT NULL DEFAULT 0,"
		"  grouped_id INTEGER NOT NULL DEFAULT 0,"
		"  fwd_from_name TEXT NOT NULL DEFAULT '',"
		"  from_id INTEGER NOT NULL DEFAULT 0,"
		"  from_name TEXT NOT NULL DEFAULT '',"
		"  from_color_index INTEGER NOT NULL DEFAULT 0,"
		"  date INTEGER NOT NULL DEFAULT 0,"
		"  deleted_at INTEGER NOT NULL DEFAULT 0,"
		"  is_out INTEGER NOT NULL DEFAULT 0,"
		"  text TEXT NOT NULL DEFAULT '',"
		"  entities_json TEXT NOT NULL DEFAULT '[]',"
		"  media_type TEXT NOT NULL DEFAULT 'none',"
		"  media_label TEXT NOT NULL DEFAULT '',"
		"  media_blob_path TEXT NOT NULL DEFAULT '',"
		"  PRIMARY KEY (account_user_id, peer_id, msg_id)"
		");");
	ExecSql(gDb,
		"CREATE INDEX IF NOT EXISTS idx_deleted_peer_msg "
		"ON deleted_messages(peer_id, msg_id);");
	ExecSql(gDb,
		"CREATE TABLE IF NOT EXISTS edit_history ("
		"  id INTEGER PRIMARY KEY AUTOINCREMENT,"
		"  peer_id INTEGER NOT NULL,"
		"  msg_id INTEGER NOT NULL,"
		"  edited_at INTEGER NOT NULL DEFAULT 0,"
		"  prev_text TEXT NOT NULL DEFAULT '',"
		"  prev_media_label TEXT NOT NULL DEFAULT ''"
		");");
	ExecSql(gDb,
		"CREATE INDEX IF NOT EXISTS idx_edit_peer_msg "
		"ON edit_history(peer_id, msg_id, id DESC);");
	ExecSql(gDb,
		"CREATE TABLE IF NOT EXISTS media_blobs ("
		"  hash TEXT PRIMARY KEY,"
		"  doc_id INTEGER NOT NULL DEFAULT 0,"
		"  local_path TEXT NOT NULL,"
		"  size_bytes INTEGER NOT NULL DEFAULT 0,"
		"  last_used_at INTEGER NOT NULL DEFAULT 0"
		");");
	// Idempotent schema migrations for multi-account, forum topics, and reply/forward metadata.
	ExecSql(gDb, "ALTER TABLE deleted_messages ADD COLUMN account_user_id INTEGER NOT NULL DEFAULT 0;");
	ExecSql(gDb, "ALTER TABLE deleted_messages ADD COLUMN topic_id INTEGER NOT NULL DEFAULT 0;");
	ExecSql(gDb, "ALTER TABLE deleted_messages ADD COLUMN reply_to_msg_id INTEGER NOT NULL DEFAULT 0;");
	ExecSql(gDb, "ALTER TABLE deleted_messages ADD COLUMN grouped_id INTEGER NOT NULL DEFAULT 0;");
	ExecSql(gDb, "ALTER TABLE deleted_messages ADD COLUMN fwd_from_name TEXT NOT NULL DEFAULT '';");
	ExecSql(gDb, "ALTER TABLE edit_history ADD COLUMN account_user_id INTEGER NOT NULL DEFAULT 0;");
	bool needPkMigrate = false;
	{
		StmtGuard pkCheck;
		if (sqlite3_prepare_v2(
				gDb,
				"SELECT COUNT(*) FROM pragma_table_info('deleted_messages') WHERE pk > 0;",
				-1,
				&pkCheck.stmt,
				nullptr) == SQLITE_OK
			&& sqlite3_step(pkCheck.stmt) == SQLITE_ROW) {
			const int pkCols = sqlite3_column_int(pkCheck.stmt, 0);
			needPkMigrate = (pkCols > 0 && pkCols < 3);
		}
	}
	if (needPkMigrate && ExecSql(gDb, "BEGIN IMMEDIATE;")) {
		const bool ok =
			ExecSql(gDb, "DROP TABLE IF EXISTS deleted_messages_v2;")
			&& ExecSql(gDb,
				"CREATE TABLE deleted_messages_v2 ("
				"  account_user_id INTEGER NOT NULL DEFAULT 0,"
				"  peer_id INTEGER NOT NULL,"
				"  msg_id INTEGER NOT NULL,"
				"  topic_id INTEGER NOT NULL DEFAULT 0,"
				"  reply_to_msg_id INTEGER NOT NULL DEFAULT 0,"
				"  grouped_id INTEGER NOT NULL DEFAULT 0,"
				"  fwd_from_name TEXT NOT NULL DEFAULT '',"
				"  from_id INTEGER NOT NULL DEFAULT 0,"
				"  from_name TEXT NOT NULL DEFAULT '',"
				"  from_color_index INTEGER NOT NULL DEFAULT 0,"
				"  date INTEGER NOT NULL DEFAULT 0,"
				"  deleted_at INTEGER NOT NULL DEFAULT 0,"
				"  is_out INTEGER NOT NULL DEFAULT 0,"
				"  text TEXT NOT NULL DEFAULT '',"
				"  entities_json TEXT NOT NULL DEFAULT '[]',"
				"  media_type TEXT NOT NULL DEFAULT 'none',"
				"  media_label TEXT NOT NULL DEFAULT '',"
				"  media_blob_path TEXT NOT NULL DEFAULT '',"
				"  PRIMARY KEY (account_user_id, peer_id, msg_id)"
				");")
			&& ExecSql(gDb,
				"INSERT OR IGNORE INTO deleted_messages_v2("
				"account_user_id, peer_id, msg_id, topic_id, reply_to_msg_id, grouped_id, fwd_from_name,"
				"from_id, from_name, from_color_index, date, deleted_at, is_out, text, entities_json,"
				"media_type, media_label, media_blob_path) "
				"SELECT account_user_id, peer_id, msg_id, topic_id, reply_to_msg_id, grouped_id, fwd_from_name,"
				"from_id, from_name, from_color_index, date, deleted_at, is_out, text, entities_json,"
				"media_type, media_label, media_blob_path FROM deleted_messages;")
			&& ExecSql(gDb, "DROP TABLE deleted_messages;")
			&& ExecSql(gDb, "ALTER TABLE deleted_messages_v2 RENAME TO deleted_messages;")
			&& ExecSql(gDb,
				"CREATE INDEX IF NOT EXISTS idx_deleted_peer_msg "
				"ON deleted_messages(peer_id, msg_id);");
		ExecSql(gDb, ok ? "COMMIT;" : "ROLLBACK;");
	}
	ExecSql(gDb,
		"CREATE INDEX IF NOT EXISTS idx_deleted_peer_topic_msg "
		"ON deleted_messages(peer_id, topic_id, msg_id);");
	ExecSql(gDb,
		"CREATE TABLE IF NOT EXISTS local_peer_overrides ("
		"  account_user_id INTEGER NOT NULL DEFAULT 0,"
		"  peer_id INTEGER NOT NULL,"
		"  hidden INTEGER NOT NULL DEFAULT 0,"
		"  custom_title TEXT NOT NULL DEFAULT '',"
		"  PRIMARY KEY (account_user_id, peer_id)"
		");");
	gPeerOverrides.clear();
	{
		StmtGuard ovStmt;
		if (sqlite3_prepare_v2(
				gDb,
				"SELECT account_user_id, peer_id, hidden, custom_title "
				"FROM local_peer_overrides;",
				-1,
				&ovStmt.stmt,
				nullptr) == SQLITE_OK) {
			while (sqlite3_step(ovStmt.stmt) == SQLITE_ROW) {
				AyuPeerOverride ov;
				ov.accountUserId = static_cast<uint64_t>(
					sqlite3_column_int64(ovStmt.stmt, 0));
				ov.peerId = static_cast<uint64_t>(
					sqlite3_column_int64(ovStmt.stmt, 1));
				ov.hidden = sqlite3_column_int(ovStmt.stmt, 2) != 0;
				if (const auto *s = sqlite3_column_text(ovStmt.stmt, 3)) {
					ov.customTitle = reinterpret_cast<const char*>(s);
				}
				if (ov.peerId != 0 && (ov.hidden || !ov.customTitle.empty())) {
					gPeerOverrides[ov.accountUserId][ov.peerId] = std::move(ov);
				}
			}
		}
	}
	ExecSql(gDb,
		"CREATE TABLE IF NOT EXISTS kv_settings ("
		"  key TEXT PRIMARY KEY,"
		"  value TEXT NOT NULL DEFAULT ''"
		");");
	ExecSql(gDb,
		"CREATE TABLE IF NOT EXISTS regex_filters ("
		"  id INTEGER PRIMARY KEY AUTOINCREMENT,"
		"  account_user_id INTEGER NOT NULL DEFAULT 0,"
		"  peer_id INTEGER NOT NULL DEFAULT 0,"
		"  pattern TEXT NOT NULL DEFAULT '',"
		"  case_insensitive INTEGER NOT NULL DEFAULT 1,"
		"  is_shadow_ban_user INTEGER NOT NULL DEFAULT 0,"
		"  target_user_id INTEGER NOT NULL DEFAULT 0,"
		"  enabled INTEGER NOT NULL DEFAULT 1"
		");");
	ExecSql(gDb,
		"CREATE INDEX IF NOT EXISTS idx_regex_filters_acct "
		"ON regex_filters(account_user_id, peer_id);");
	ExecSql(gDb,
		"CREATE TABLE IF NOT EXISTS online_history ("
		"  id INTEGER PRIMARY KEY AUTOINCREMENT,"
		"  account_user_id INTEGER NOT NULL DEFAULT 0,"
		"  peer_id INTEGER NOT NULL DEFAULT 0,"
		"  peer_name TEXT NOT NULL DEFAULT '',"
		"  online INTEGER NOT NULL DEFAULT 0,"
		"  ts INTEGER NOT NULL DEFAULT 0"
		");");
	ExecSql(gDb,
		"CREATE INDEX IF NOT EXISTS idx_online_history_acct_ts "
		"ON online_history(account_user_id, ts DESC);");
	{
		StmtGuard kvStmt;
		if (sqlite3_prepare_v2(
				gDb,
				"SELECT key, value FROM kv_settings;",
				-1,
				&kvStmt.stmt,
				nullptr) == SQLITE_OK) {
			while (sqlite3_step(kvStmt.stmt) == SQLITE_ROW) {
				const auto *k = sqlite3_column_text(kvStmt.stmt, 0);
				const auto *v = sqlite3_column_text(kvStmt.stmt, 1);
				if (!k || !v) {
					continue;
				}
				const std::string key(reinterpret_cast<const char*>(k));
				const std::string val(reinterpret_cast<const char*>(v));
				if (key == "download_boost_level") {
					try {
						gDownloadBoostLevel.store(
							std::clamp(std::stoi(val), 0, 2),
							std::memory_order_release);
					} catch (...) {
					}
				} else if (key == "spy_enabled") {
					gSpyEnabled.store(
						(val == "1" || val == "true"),
						std::memory_order_release);
				}
			}
		}
	}
	gRegexFilters.clear();
	{
		StmtGuard rfStmt;
		if (sqlite3_prepare_v2(
				gDb,
				"SELECT id, account_user_id, peer_id, pattern, case_insensitive, "
				"is_shadow_ban_user, target_user_id, enabled "
				"FROM regex_filters ORDER BY id ASC;",
				-1,
				&rfStmt.stmt,
				nullptr) == SQLITE_OK) {
			while (sqlite3_step(rfStmt.stmt) == SQLITE_ROW) {
				AyuRegexFilter f;
				f.id = sqlite3_column_int64(rfStmt.stmt, 0);
				f.accountUserId = static_cast<uint64_t>(
					sqlite3_column_int64(rfStmt.stmt, 1));
				f.peerId = static_cast<uint64_t>(
					sqlite3_column_int64(rfStmt.stmt, 2));
				if (const auto *s = sqlite3_column_text(rfStmt.stmt, 3)) {
					f.pattern = reinterpret_cast<const char*>(s);
				}
				f.caseInsensitive = sqlite3_column_int(rfStmt.stmt, 4) != 0;
				f.isShadowBanUser = sqlite3_column_int(rfStmt.stmt, 5) != 0;
				f.targetUserId = static_cast<uint64_t>(
					sqlite3_column_int64(rfStmt.stmt, 6));
				f.enabled = sqlite3_column_int(rfStmt.stmt, 7) != 0;
				gRegexFilters.push_back(std::move(f));
			}
		}
	}
}

void AyuUpdateCurrentUserId(uint64_t userId) {
	gCurrentAccountUserId.store(userId, std::memory_order_release);
}

void AyuShutdown() {
	std::lock_guard<std::mutex> lock(gStoreMutex);
	gOneShotReadPeers.clear();
	gPeerOverrides.clear();
	gRegexFilters.clear();
	if (gDb) {
		sqlite3_close(gDb);
		gDb = nullptr;
	}
}

void AyuUpdateSettings(const AyuSettings &settings) {
	std::lock_guard<std::mutex> lock(gStoreMutex);
	gSettings = settings;
	if (gDb) {
		const int64_t quotaBytes =
			static_cast<int64_t>(std::max<int32_t>(256, gSettings.mediaQuotaMb))
			* 1024LL * 1024LL;
		EnforceMediaQuotaLocked(quotaBytes);
	}
}

AyuSettings AyuGetSettings() {
	std::lock_guard<std::mutex> lock(gStoreMutex);
	return gSettings;
}

bool AyuShouldSaveDeletedMessages() {
	std::lock_guard<std::mutex> lock(gStoreMutex);
	return gSettings.saveDeletedMessages;
}

bool AyuShouldSaveDeletedMedia() {
	std::lock_guard<std::mutex> lock(gStoreMutex);
	return gSettings.saveDeletedMessages && gSettings.saveDeletedMedia;
}

bool AyuShouldAutoCacheMedia() {
	std::lock_guard<std::mutex> lock(gStoreMutex);
	return gSettings.saveDeletedMessages
		&& gSettings.saveDeletedMedia
		&& gSettings.mediaCacheAuto;
}

bool AyuShouldAutoCacheGroups() {
	std::lock_guard<std::mutex> lock(gStoreMutex);
	return gSettings.saveDeletedMessages
		&& gSettings.saveDeletedMedia
		&& gSettings.mediaCacheAuto
		&& gSettings.mediaCacheAutoGroups;
}

bool AyuShouldSaveEditHistory() {
	std::lock_guard<std::mutex> lock(gStoreMutex);
	return gSettings.saveEditHistory;
}

bool AyuShouldSuppressRead() {
	std::lock_guard<std::mutex> lock(gStoreMutex);
	return gSettings.ghostEnabled && gSettings.dontReadMessages;
}

bool AyuShouldReadOnSendReply() {
	std::lock_guard<std::mutex> lock(gStoreMutex);
	return gSettings.ghostEnabled && gSettings.dontReadMessages && gSettings.readOnSendReply;
}

bool AyuShouldSuppressTyping() {
	std::lock_guard<std::mutex> lock(gStoreMutex);
	return gSettings.ghostEnabled && gSettings.dontSendTyping;
}

bool AyuShouldSuppressOnline() {
	std::lock_guard<std::mutex> lock(gStoreMutex);
	return gSettings.ghostEnabled && gSettings.dontSendOnline;
}

bool AyuShouldGoOfflineAfterSend() {
	std::lock_guard<std::mutex> lock(gStoreMutex);
	return gSettings.ghostEnabled && gSettings.offlineAfterSend;
}

bool AyuShouldSuppressStoryRead() {
	std::lock_guard<std::mutex> lock(gStoreMutex);
	return gSettings.ghostEnabled && gSettings.dontReadStories;
}

bool AyuShouldSuppressViews() {
	std::lock_guard<std::mutex> lock(gStoreMutex);
	return gSettings.ghostEnabled && gSettings.dontIncrementViews;
}

bool AyuIsStreamerMode() {
	std::lock_guard<std::mutex> lock(gStoreMutex);
	return gSettings.streamerMode;
}

void AyuSetStreamerMode(bool enabled) {
	std::lock_guard<std::mutex> lock(gStoreMutex);
	gSettings.streamerMode = enabled;
}

int AyuDownloadBoostLevel() {
	return gDownloadBoostLevel.load(std::memory_order_acquire);
}

void AyuSetDownloadBoostLevel(int level) {
	const int clamped = std::clamp(level, 0, 2);
	gDownloadBoostLevel.store(clamped, std::memory_order_release);
	AyuSetKvSetting("download_boost_level", std::to_string(clamped));
}

void AyuGrantOneShotRead(uint64_t peerIdRaw) {
	if (peerIdRaw == 0) {
		return;
	}
	std::lock_guard<std::mutex> lock(gStoreMutex);
	gOneShotReadPeers.insert(peerIdRaw);
}

bool AyuHasOneShotRead(uint64_t peerIdRaw) {
	std::lock_guard<std::mutex> lock(gStoreMutex);
	return gOneShotReadPeers.contains(peerIdRaw);
}

bool AyuConsumeOneShotRead(uint64_t peerIdRaw) {
	std::lock_guard<std::mutex> lock(gStoreMutex);
	return gOneShotReadPeers.erase(peerIdRaw) > 0;
}

std::string AyuArchiveMediaFile(
		int64_t docOrPhotoId,
		const std::string &sourcePathUtf8,
		const std::string &extHint) {
	if (sourcePathUtf8.empty()) {
		return "";
	}
	std::lock_guard<std::mutex> lock(gStoreMutex);
	if (!gDb || gMediaDir.empty() || !gSettings.saveDeletedMedia) {
		return "";
	}
	std::error_code ec;
	const fs::path src(sourcePathUtf8);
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
	const std::string existing = LookupExistingBlobPathLocked(hash);
	if (!existing.empty()) {
		TouchOrInsertBlobLocked(hash, docOrPhotoId, existing, fileSize);
		return existing;
	}
	const std::string dstPath = (fs::path(gMediaDir) / (hash + SanitizeExtension(extHint))).string();
	fs::copy_file(src, dstPath, fs::copy_options::overwrite_existing, ec);
	if (ec) {
		return "";
	}
	TouchOrInsertBlobLocked(hash, docOrPhotoId, dstPath, fileSize);
	return dstPath;
}

std::string AyuArchiveMediaBytes(
		int64_t docOrPhotoId,
		const uint8_t *bytes,
		size_t size,
		const std::string &extHint) {
	if (!bytes || size == 0 || static_cast<int64_t>(size) > kMaxAutoCacheFileBytes) {
		return "";
	}
	std::lock_guard<std::mutex> lock(gStoreMutex);
	if (!gDb || gMediaDir.empty() || !gSettings.saveDeletedMedia) {
		return "";
	}
	const std::string hash = HexId(docOrPhotoId, Fnv1a64(bytes, size));
	const std::string existing = LookupExistingBlobPathLocked(hash);
	if (!existing.empty()) {
		TouchOrInsertBlobLocked(hash, docOrPhotoId, existing, static_cast<int64_t>(size));
		return existing;
	}
	const std::string dstPath = (fs::path(gMediaDir) / (hash + SanitizeExtension(extHint))).string();
	std::ofstream out(dstPath, std::ios::binary | std::ios::trunc);
	if (!out) {
		return "";
	}
	out.write(reinterpret_cast<const char*>(bytes), static_cast<std::streamsize>(size));
	out.close();
	if (!out) {
		return "";
	}
	TouchOrInsertBlobLocked(hash, docOrPhotoId, dstPath, static_cast<int64_t>(size));
	return dstPath;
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
		const std::string &prevMediaLabel) {
	if (peerId == 0 || msgId <= 0) {
		return;
	}
	std::lock_guard<std::mutex> lock(gStoreMutex);
	if (!gDb || !gSettings.saveEditHistory) {
		return;
	}
	const int64_t ts = editedAt > 0 ? editedAt : NowUnixSeconds();
	const uint64_t acctId = gCurrentAccountUserId.load(std::memory_order_acquire);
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
	StmtGuard stmt;
	if (sqlite3_prepare_v2(
			gDb,
			"SELECT msg_id, from_id, from_name, from_color_index, date, deleted_at, "
			"is_out, text, entities_json, media_type, media_label, media_blob_path, "
			"account_user_id, topic_id, reply_to_msg_id, grouped_id, fwd_from_name "
			"FROM deleted_messages "
			"WHERE peer_id = ?1 AND msg_id >= ?2 AND msg_id <= ?3 "
			"AND (?4 = 0 OR account_user_id = ?4 OR account_user_id = 0) "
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
	StmtGuard stmt;
	if (sqlite3_prepare_v2(
			gDb,
			"SELECT COUNT(*) FROM edit_history WHERE peer_id = ?1 AND msg_id = ?2 "
			"AND (?3 = 0 OR account_user_id = ?3 OR account_user_id = 0);",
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
	StmtGuard stmt;
	if (sqlite3_prepare_v2(
			gDb,
			"SELECT msg_id, COUNT(*) FROM edit_history "
			"WHERE peer_id = ?1 AND msg_id >= ?2 AND msg_id <= ?3 "
			"AND (?4 = 0 OR account_user_id = ?4 OR account_user_id = 0) "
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
	StmtGuard stmt;
	if (sqlite3_prepare_v2(
			gDb,
			"SELECT edited_at, prev_text, prev_media_label FROM edit_history "
			"WHERE peer_id = ?1 AND msg_id = ?2 "
			"AND (?3 = 0 OR account_user_id = ?3 OR account_user_id = 0) "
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

AyuStats AyuGetStats() {
	std::lock_guard<std::mutex> lock(gStoreMutex);
	AyuStats stats;
	if (!gDb) {
		return stats;
	}
	{
		StmtGuard stmt;
		if (sqlite3_prepare_v2(gDb, "SELECT COUNT(*) FROM deleted_messages;", -1, &stmt.stmt, nullptr) == SQLITE_OK
			&& sqlite3_step(stmt.stmt) == SQLITE_ROW) {
			stats.deletedCount = sqlite3_column_int64(stmt.stmt, 0);
		}
	}
	{
		StmtGuard stmt;
		if (sqlite3_prepare_v2(gDb, "SELECT COUNT(*) FROM edit_history;", -1, &stmt.stmt, nullptr) == SQLITE_OK
			&& sqlite3_step(stmt.stmt) == SQLITE_ROW) {
			stats.editCount = sqlite3_column_int64(stmt.stmt, 0);
		}
	}
	{
		StmtGuard stmt;
		if (sqlite3_prepare_v2(gDb, "SELECT COALESCE(SUM(size_bytes), 0) FROM media_blobs;", -1, &stmt.stmt, nullptr) == SQLITE_OK
			&& sqlite3_step(stmt.stmt) == SQLITE_ROW) {
			const int64_t bytes = sqlite3_column_int64(stmt.stmt, 0);
			stats.mediaCacheMb = static_cast<double>(bytes) / (1024.0 * 1024.0);
		}
	}
	return stats;
}

void AyuClearMediaCache() {
	std::lock_guard<std::mutex> lock(gStoreMutex);
	if (!gMediaDir.empty()) {
		std::error_code ec;
		for (const auto &entry : fs::directory_iterator(gMediaDir, ec)) {
			fs::remove(entry.path(), ec);
		}
	}
	if (gDb) {
		ExecSql(gDb, "DELETE FROM media_blobs;");
		ExecSql(gDb, "UPDATE deleted_messages SET media_blob_path = '';");
	}
}

bool AyuVacuum() {
	std::lock_guard<std::mutex> lock(gStoreMutex);
	if (!gDb) {
		return false;
	}
	return ExecSql(gDb, "VACUUM;");
}

bool AyuExportDb(const std::string &destPathUtf8, std::string *errorOut) {
	if (destPathUtf8.empty()) {
		if (errorOut) {
			*errorOut = "Destination path is empty";
		}
		return false;
	}
	std::lock_guard<std::mutex> lock(gStoreMutex);
	if (!gDb) {
		if (errorOut) {
			*errorOut = "Database is not initialized";
		}
		return false;
	}
	std::error_code ec;
	const fs::path dstPath(destPathUtf8);
	if (dstPath.has_parent_path()) {
		fs::create_directories(dstPath.parent_path(), ec);
	}
	fs::remove(dstPath, ec);
	sqlite3 *dstDb = nullptr;
	if (sqlite3_open_v2(
			destPathUtf8.c_str(),
			&dstDb,
			SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE,
			nullptr) != SQLITE_OK) {
		if (errorOut) {
			*errorOut = dstDb ? sqlite3_errmsg(dstDb) : "Failed to open destination DB";
		}
		if (dstDb) {
			sqlite3_close(dstDb);
		}
		return false;
	}
	sqlite3_backup *backup = sqlite3_backup_init(dstDb, "main", gDb, "main");
	if (!backup) {
		if (errorOut) {
			*errorOut = sqlite3_errmsg(dstDb);
		}
		sqlite3_close(dstDb);
		return false;
	}
	const int rc = sqlite3_backup_step(backup, -1);
	sqlite3_backup_finish(backup);
	const int closeRc = sqlite3_close(dstDb);
	if (rc != SQLITE_DONE) {
		if (errorOut) {
			*errorOut = sqlite3_errstr(rc);
		}
		fs::remove(dstPath, ec);
		return false;
	}
	if (closeRc != SQLITE_OK) {
		if (errorOut) {
			*errorOut = sqlite3_errstr(closeRc);
		}
		return false;
	}
	return true;
}

void AyuSetPeerOverride(
		uint64_t accountUserId,
		uint64_t peerId,
		bool hidden,
		const std::string &customTitle) {
	if (peerId == 0) {
		return;
	}
	if (!hidden && customTitle.empty()) {
		AyuClearPeerOverride(accountUserId, peerId);
		return;
	}
	std::lock_guard<std::mutex> lock(gStoreMutex);
	const uint64_t acctId = (accountUserId != 0)
		? accountUserId
		: gCurrentAccountUserId.load(std::memory_order_acquire);
	AyuPeerOverride ov;
	ov.accountUserId = acctId;
	ov.peerId = peerId;
	ov.hidden = hidden;
	ov.customTitle = customTitle;
	gPeerOverrides[acctId][peerId] = ov;
	if (!gDb) {
		return;
	}
	StmtGuard stmt;
	if (sqlite3_prepare_v2(
			gDb,
			"INSERT INTO local_peer_overrides(account_user_id, peer_id, hidden, custom_title) "
			"VALUES(?1, ?2, ?3, ?4) "
			"ON CONFLICT(account_user_id, peer_id) DO UPDATE SET "
			"hidden = excluded.hidden, custom_title = excluded.custom_title;",
			-1,
			&stmt.stmt,
			nullptr) == SQLITE_OK) {
		sqlite3_bind_int64(stmt.stmt, 1, static_cast<int64_t>(acctId));
		sqlite3_bind_int64(stmt.stmt, 2, static_cast<int64_t>(peerId));
		sqlite3_bind_int(stmt.stmt, 3, hidden ? 1 : 0);
		sqlite3_bind_text(
			stmt.stmt,
			4,
			customTitle.c_str(),
			static_cast<int>(customTitle.size()),
			SQLITE_TRANSIENT);
		sqlite3_step(stmt.stmt);
	}
}

void AyuClearPeerOverride(uint64_t accountUserId, uint64_t peerId) {
	if (peerId == 0) {
		return;
	}
	std::lock_guard<std::mutex> lock(gStoreMutex);
	const uint64_t acctId = (accountUserId != 0)
		? accountUserId
		: gCurrentAccountUserId.load(std::memory_order_acquire);
	if (auto it = gPeerOverrides.find(acctId); it != gPeerOverrides.end()) {
		it->second.erase(peerId);
	}
	if (!gDb) {
		return;
	}
	StmtGuard stmt;
	if (sqlite3_prepare_v2(
			gDb,
			"DELETE FROM local_peer_overrides WHERE account_user_id = ?1 AND peer_id = ?2;",
			-1,
			&stmt.stmt,
			nullptr) == SQLITE_OK) {
		sqlite3_bind_int64(stmt.stmt, 1, static_cast<int64_t>(acctId));
		sqlite3_bind_int64(stmt.stmt, 2, static_cast<int64_t>(peerId));
		sqlite3_step(stmt.stmt);
	}
}

std::vector<AyuPeerOverride> AyuListPeerOverrides(uint64_t accountUserId) {
	std::vector<AyuPeerOverride> out;
	std::lock_guard<std::mutex> lock(gStoreMutex);
	const uint64_t acctId = (accountUserId != 0)
		? accountUserId
		: gCurrentAccountUserId.load(std::memory_order_acquire);
	auto collect = [&](uint64_t key) {
		if (const auto it = gPeerOverrides.find(key); it != gPeerOverrides.end()) {
			for (const auto &[pid, ov] : it->second) {
				out.push_back(ov);
			}
		}
	};
	collect(acctId);
	if (acctId != 0) {
		collect(0);
	}
	return out;
}

bool AyuIsPeerHidden(uint64_t accountUserId, uint64_t peerId) {
	if (peerId == 0) {
		return false;
	}
	std::lock_guard<std::mutex> lock(gStoreMutex);
	const uint64_t acctId = (accountUserId != 0)
		? accountUserId
		: gCurrentAccountUserId.load(std::memory_order_acquire);
	if (const auto it = gPeerOverrides.find(acctId); it != gPeerOverrides.end()) {
		if (const auto pit = it->second.find(peerId); pit != it->second.end()) {
			return pit->second.hidden;
		}
	}
	if (acctId != 0) {
		if (const auto it = gPeerOverrides.find(0); it != gPeerOverrides.end()) {
			if (const auto pit = it->second.find(peerId); pit != it->second.end()) {
				return pit->second.hidden;
			}
		}
	}
	return false;
}

std::string AyuGetPeerCustomTitle(uint64_t accountUserId, uint64_t peerId) {
	if (peerId == 0) {
		return {};
	}
	std::lock_guard<std::mutex> lock(gStoreMutex);
	const uint64_t acctId = (accountUserId != 0)
		? accountUserId
		: gCurrentAccountUserId.load(std::memory_order_acquire);
	if (const auto it = gPeerOverrides.find(acctId); it != gPeerOverrides.end()) {
		if (const auto pit = it->second.find(peerId); pit != it->second.end()) {
			return pit->second.customTitle;
		}
	}
	if (acctId != 0) {
		if (const auto it = gPeerOverrides.find(0); it != gPeerOverrides.end()) {
			if (const auto pit = it->second.find(peerId); pit != it->second.end()) {
				return pit->second.customTitle;
			}
		}
	}
	return {};
}

std::string AyuGetKvSetting(const std::string &key) {
	if (key.empty()) {
		return {};
	}
	std::lock_guard<std::mutex> lock(gStoreMutex);
	if (!gDb) {
		return {};
	}
	StmtGuard stmt;
	if (sqlite3_prepare_v2(
			gDb,
			"SELECT value FROM kv_settings WHERE key = ?1 LIMIT 1;",
			-1,
			&stmt.stmt,
			nullptr) != SQLITE_OK) {
		return {};
	}
	sqlite3_bind_text(
		stmt.stmt,
		1,
		key.c_str(),
		static_cast<int>(key.size()),
		SQLITE_TRANSIENT);
	if (sqlite3_step(stmt.stmt) == SQLITE_ROW) {
		if (const auto *s = sqlite3_column_text(stmt.stmt, 0)) {
			return reinterpret_cast<const char*>(s);
		}
	}
	return {};
}

void AyuSetKvSetting(const std::string &key, const std::string &value) {
	if (key.empty()) {
		return;
	}
	std::lock_guard<std::mutex> lock(gStoreMutex);
	if (!gDb) {
		return;
	}
	StmtGuard stmt;
	if (sqlite3_prepare_v2(
			gDb,
			"INSERT INTO kv_settings(key, value) VALUES(?1, ?2) "
			"ON CONFLICT(key) DO UPDATE SET value = excluded.value;",
			-1,
			&stmt.stmt,
			nullptr) == SQLITE_OK) {
		sqlite3_bind_text(
			stmt.stmt,
			1,
			key.c_str(),
			static_cast<int>(key.size()),
			SQLITE_TRANSIENT);
		sqlite3_bind_text(
			stmt.stmt,
			2,
			value.c_str(),
			static_cast<int>(value.size()),
			SQLITE_TRANSIENT);
		sqlite3_step(stmt.stmt);
	}
}

bool AyuIsSpyEnabled() {
	return gSpyEnabled.load(std::memory_order_acquire);
}

void AyuSetSpyEnabled(bool enabled) {
	gSpyEnabled.store(enabled, std::memory_order_release);
	AyuSetKvSetting("spy_enabled", enabled ? "1" : "0");
}

void AyuRecordOnlineHistory(
		uint64_t accountUserId,
		uint64_t peerId,
		const std::string &peerName,
		bool online,
		int64_t ts) {
	if (peerId == 0) {
		return;
	}
	std::lock_guard<std::mutex> lock(gStoreMutex);
	if (!gDb) {
		return;
	}
	const uint64_t acctId = (accountUserId != 0)
		? accountUserId
		: gCurrentAccountUserId.load(std::memory_order_acquire);
	StmtGuard stmt;
	if (sqlite3_prepare_v2(
			gDb,
			"INSERT INTO online_history(account_user_id, peer_id, peer_name, online, ts) "
			"VALUES(?1, ?2, ?3, ?4, ?5);",
			-1,
			&stmt.stmt,
			nullptr) == SQLITE_OK) {
		sqlite3_bind_int64(stmt.stmt, 1, static_cast<int64_t>(acctId));
		sqlite3_bind_int64(stmt.stmt, 2, static_cast<int64_t>(peerId));
		sqlite3_bind_text(
			stmt.stmt,
			3,
			peerName.c_str(),
			static_cast<int>(peerName.size()),
			SQLITE_TRANSIENT);
		sqlite3_bind_int(stmt.stmt, 4, online ? 1 : 0);
		sqlite3_bind_int64(stmt.stmt, 5, ts > 0 ? ts : NowUnixSeconds());
		sqlite3_step(stmt.stmt);
	}
}

std::vector<AyuOnlineHistoryEntry> AyuLoadSpyLog(
		uint64_t accountUserId,
		uint64_t peerId,
		int32_t limit) {
	std::vector<AyuOnlineHistoryEntry> out;
	std::lock_guard<std::mutex> lock(gStoreMutex);
	if (!gDb) {
		return out;
	}
	const uint64_t acctId = (accountUserId != 0)
		? accountUserId
		: gCurrentAccountUserId.load(std::memory_order_acquire);
	const int32_t safeLimit = std::clamp<int32_t>(limit, 1, 1000);
	StmtGuard stmt;
	if (sqlite3_prepare_v2(
			gDb,
			"SELECT id, account_user_id, peer_id, peer_name, online, ts "
			"FROM online_history "
			"WHERE (?1 = 0 OR account_user_id = ?1 OR account_user_id = 0) "
			"AND (?2 = 0 OR peer_id = ?2) "
			"ORDER BY ts DESC, id DESC LIMIT ?3;",
			-1,
			&stmt.stmt,
			nullptr) != SQLITE_OK) {
		return out;
	}
	sqlite3_bind_int64(stmt.stmt, 1, static_cast<int64_t>(acctId));
	sqlite3_bind_int64(stmt.stmt, 2, static_cast<int64_t>(peerId));
	sqlite3_bind_int(stmt.stmt, 3, safeLimit);
	while (sqlite3_step(stmt.stmt) == SQLITE_ROW) {
		AyuOnlineHistoryEntry e;
		e.id = sqlite3_column_int64(stmt.stmt, 0);
		e.accountUserId = static_cast<uint64_t>(
			sqlite3_column_int64(stmt.stmt, 1));
		e.peerId = static_cast<uint64_t>(sqlite3_column_int64(stmt.stmt, 2));
		if (const auto *s = sqlite3_column_text(stmt.stmt, 3)) {
			e.peerName = reinterpret_cast<const char*>(s);
		}
		e.online = sqlite3_column_int(stmt.stmt, 4) != 0;
		e.ts = sqlite3_column_int64(stmt.stmt, 5);
		out.push_back(std::move(e));
	}
	return out;
}

void AyuClearSpyLog(uint64_t accountUserId, uint64_t peerId) {
	std::lock_guard<std::mutex> lock(gStoreMutex);
	if (!gDb) {
		return;
	}
	const uint64_t acctId = (accountUserId != 0)
		? accountUserId
		: gCurrentAccountUserId.load(std::memory_order_acquire);
	StmtGuard stmt;
	if (sqlite3_prepare_v2(
			gDb,
			"DELETE FROM online_history "
			"WHERE (?1 = 0 OR account_user_id = ?1 OR account_user_id = 0) "
			"AND (?2 = 0 OR peer_id = ?2);",
			-1,
			&stmt.stmt,
			nullptr) == SQLITE_OK) {
		sqlite3_bind_int64(stmt.stmt, 1, static_cast<int64_t>(acctId));
		sqlite3_bind_int64(stmt.stmt, 2, static_cast<int64_t>(peerId));
		sqlite3_step(stmt.stmt);
	}
}

std::vector<AyuRegexFilter> AyuListRegexFilters(uint64_t accountUserId) {
	std::vector<AyuRegexFilter> out;
	std::lock_guard<std::mutex> lock(gStoreMutex);
	const uint64_t acctId = (accountUserId != 0)
		? accountUserId
		: gCurrentAccountUserId.load(std::memory_order_acquire);
	for (const auto &f : gRegexFilters) {
		if (acctId == 0 || f.accountUserId == 0 || f.accountUserId == acctId) {
			out.push_back(f);
		}
	}
	return out;
}

int64_t AyuAddRegexFilter(const AyuRegexFilter &filter) {
	std::lock_guard<std::mutex> lock(gStoreMutex);
	if (!gDb) {
		return 0;
	}
	const uint64_t acctId = (filter.accountUserId != 0)
		? filter.accountUserId
		: gCurrentAccountUserId.load(std::memory_order_acquire);
	StmtGuard stmt;
	if (sqlite3_prepare_v2(
			gDb,
			"INSERT INTO regex_filters(account_user_id, peer_id, pattern, "
			"case_insensitive, is_shadow_ban_user, target_user_id, enabled) "
			"VALUES(?1, ?2, ?3, ?4, ?5, ?6, ?7);",
			-1,
			&stmt.stmt,
			nullptr) != SQLITE_OK) {
		return 0;
	}
	sqlite3_bind_int64(stmt.stmt, 1, static_cast<int64_t>(acctId));
	sqlite3_bind_int64(stmt.stmt, 2, static_cast<int64_t>(filter.peerId));
	sqlite3_bind_text(
		stmt.stmt,
		3,
		filter.pattern.c_str(),
		static_cast<int>(filter.pattern.size()),
		SQLITE_TRANSIENT);
	sqlite3_bind_int(stmt.stmt, 4, filter.caseInsensitive ? 1 : 0);
	sqlite3_bind_int(stmt.stmt, 5, filter.isShadowBanUser ? 1 : 0);
	sqlite3_bind_int64(
		stmt.stmt,
		6,
		static_cast<int64_t>(filter.targetUserId));
	sqlite3_bind_int(stmt.stmt, 7, filter.enabled ? 1 : 0);
	if (sqlite3_step(stmt.stmt) != SQLITE_DONE) {
		return 0;
	}
	AyuRegexFilter stored = filter;
	stored.id = sqlite3_last_insert_rowid(gDb);
	stored.accountUserId = acctId;
	gRegexFilters.push_back(stored);
	return stored.id;
}

bool AyuDeleteRegexFilter(int64_t id) {
	if (id <= 0) {
		return false;
	}
	std::lock_guard<std::mutex> lock(gStoreMutex);
	if (!gDb) {
		return false;
	}
	StmtGuard stmt;
	if (sqlite3_prepare_v2(
			gDb,
			"DELETE FROM regex_filters WHERE id = ?1;",
			-1,
			&stmt.stmt,
			nullptr) != SQLITE_OK) {
		return false;
	}
	sqlite3_bind_int64(stmt.stmt, 1, id);
	if (sqlite3_step(stmt.stmt) != SQLITE_DONE) {
		return false;
	}
	const auto oldSize = gRegexFilters.size();
	gRegexFilters.erase(
		std::remove_if(
			gRegexFilters.begin(),
			gRegexFilters.end(),
			[id](const AyuRegexFilter &f) { return f.id == id; }),
		gRegexFilters.end());
	return gRegexFilters.size() != oldSize || sqlite3_changes(gDb) > 0;
}

bool AyuToggleRegexFilter(int64_t id, std::optional<bool> enabledOpt) {
	if (id <= 0) {
		return false;
	}
	std::lock_guard<std::mutex> lock(gStoreMutex);
	if (!gDb) {
		return false;
	}
	bool newEnabled = true;
	bool found = false;
	for (auto &f : gRegexFilters) {
		if (f.id == id) {
			newEnabled = enabledOpt.value_or(!f.enabled);
			f.enabled = newEnabled;
			found = true;
			break;
		}
	}
	if (!found) {
		return false;
	}
	StmtGuard stmt;
	if (sqlite3_prepare_v2(
			gDb,
			"UPDATE regex_filters SET enabled = ?1 WHERE id = ?2;",
			-1,
			&stmt.stmt,
			nullptr) != SQLITE_OK) {
		return false;
	}
	sqlite3_bind_int(stmt.stmt, 1, newEnabled ? 1 : 0);
	sqlite3_bind_int64(stmt.stmt, 2, id);
	return sqlite3_step(stmt.stmt) == SQLITE_DONE;
}

} // namespace FlutterBridge
