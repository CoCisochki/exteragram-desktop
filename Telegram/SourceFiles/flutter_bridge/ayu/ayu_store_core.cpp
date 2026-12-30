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
namespace AyuInternal {

std::mutex gStoreMutex;
sqlite3 *gDb = nullptr;
std::string gMediaDir;
std::string gDownloadCacheDir;
std::string gDbPath;
AyuSettings gSettings{};
std::unordered_map<uint64_t, uint32_t> gOnlineHistoryInsertCount;
std::atomic<uint64_t> gCurrentAccountUserId{0};
std::atomic<bool> gSpyEnabled{false};
std::unordered_map<uint64_t, std::unordered_map<uint64_t, AyuPeerOverride>>
	gPeerOverrides;
std::vector<AyuRegexFilter> gRegexFilters;

fs::path PathFromUtf8(std::string_view utf8) {
	if (utf8.empty()) {
		return {};
	}
	return fs::path(std::u8string_view(
		reinterpret_cast<const char8_t*>(utf8.data()),
		utf8.size()));
}

std::string PathToUtf8(const fs::path &p) {
	const std::u8string u8 = p.u8string();
	return std::string(reinterpret_cast<const char*>(u8.data()), u8.size());
}

int64_t NowUnixSeconds() {
	using namespace std::chrono;
	return duration_cast<seconds>(system_clock::now().time_since_epoch()).count();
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

void RemovePathsUnlocked(const std::vector<std::string> &paths) {
	for (const auto &localPath : paths) {
		if (!localPath.empty()) {
			std::error_code ec;
			fs::remove(PathFromUtf8(localPath), ec);
		}
	}
}

std::vector<std::string> EnforceMediaQuotaLocked(
		int64_t maxBytes,
		const std::string &excludeHash) {
	std::vector<std::string> removedPaths;
	if (!gDb || maxBytes <= 0) {
		return removedPaths;
	}
	StmtGuard sumStmt;
	int64_t totalBytes = 0;
	if (sqlite3_prepare_v2(
			gDb,
			excludeHash.empty()
				? "SELECT COALESCE(SUM(size_bytes), 0) FROM media_blobs;"
				: "SELECT COALESCE(SUM(size_bytes), 0) FROM media_blobs WHERE hash != ?1;",
			-1,
			&sumStmt.stmt,
			nullptr) == SQLITE_OK) {
		if (!excludeHash.empty()) {
			sqlite3_bind_text(
				sumStmt.stmt,
				1,
				excludeHash.c_str(),
				static_cast<int>(excludeHash.size()),
				SQLITE_TRANSIENT);
		}
		if (sqlite3_step(sumStmt.stmt) == SQLITE_ROW) {
			totalBytes = sqlite3_column_int64(sumStmt.stmt, 0);
		}
	}
	if (totalBytes <= maxBytes) {
		return removedPaths;
	}

	std::vector<std::pair<std::string, std::string>> toDelete;
	{
		StmtGuard selStmt;
		if (sqlite3_prepare_v2(
				gDb,
				"SELECT hash, local_path, size_bytes FROM media_blobs "
				"ORDER BY last_used_at ASC;",
				-1,
				&selStmt.stmt,
				nullptr) != SQLITE_OK) {
			return removedPaths;
		}
		while (totalBytes > maxBytes && sqlite3_step(selStmt.stmt) == SQLITE_ROW) {
			const unsigned char *h = sqlite3_column_text(selStmt.stmt, 0);
			const unsigned char *p = sqlite3_column_text(selStmt.stmt, 1);
			const int64_t sz = sqlite3_column_int64(selStmt.stmt, 2);
			std::string hashStr = h ? reinterpret_cast<const char*>(h) : "";
			if (!excludeHash.empty() && hashStr == excludeHash) {
				continue;
			}
			std::string localPath = p ? reinterpret_cast<const char*>(p) : "";
			toDelete.emplace_back(std::move(hashStr), std::move(localPath));
			totalBytes -= sz;
		}
	}
	if (toDelete.empty()) {
		return removedPaths;
	}
	const bool inTx = ExecSql(gDb, "BEGIN IMMEDIATE;");
	bool ok = true;
	for (const auto &[hash, localPath] : toDelete) {
		if (!localPath.empty()) {
			StmtGuard clearStmt;
			if (sqlite3_prepare_v2(
					gDb,
					"UPDATE deleted_messages SET media_blob_path = '' "
					"WHERE media_blob_path = ?1;",
					-1,
					&clearStmt.stmt,
					nullptr) != SQLITE_OK) {
				ok = false;
				break;
			}
			sqlite3_bind_text(
				clearStmt.stmt,
				1,
				localPath.c_str(),
				static_cast<int>(localPath.size()),
				SQLITE_TRANSIENT);
			if (sqlite3_step(clearStmt.stmt) != SQLITE_DONE) {
				ok = false;
				break;
			}
		}
		StmtGuard delStmt;
		if (sqlite3_prepare_v2(
				gDb,
				"DELETE FROM media_blobs WHERE hash = ?1;",
				-1,
				&delStmt.stmt,
				nullptr) != SQLITE_OK) {
			ok = false;
			break;
		}
		sqlite3_bind_text(
			delStmt.stmt,
			1,
			hash.c_str(),
			static_cast<int>(hash.size()),
			SQLITE_TRANSIENT);
		if (sqlite3_step(delStmt.stmt) != SQLITE_DONE) {
			ok = false;
			break;
		}
	}
	if (inTx) {
		ExecSql(gDb, ok ? "COMMIT;" : "ROLLBACK;");
	}
	if (ok) {
		removedPaths.reserve(toDelete.size());
		for (auto &[hash, localPath] : toDelete) {
			if (!localPath.empty()) {
				removedPaths.push_back(std::move(localPath));
			}
		}
	}
	return removedPaths;
}

} // namespace AyuInternal

using namespace AyuInternal;

namespace {

std::unordered_map<uint64_t, std::unordered_set<uint64_t>> gOneShotReadPeers;
std::atomic<int> gDownloadBoostLevel{0};

} // namespace

void AyuInit(const std::string &workDirUtf8) {
	std::lock_guard<std::mutex> lock(gStoreMutex);
	if (gDb || workDirUtf8.empty()) {
		return;
	}
	std::error_code ec;
	const fs::path base = PathFromUtf8(workDirUtf8);
	fs::create_directories(base, ec);
	const fs::path mediaDir = base / "ayu_media";
	fs::create_directories(mediaDir, ec);
	gMediaDir = PathToUtf8(mediaDir);
	const fs::path dlDir = base / "ayu_download_cache";
	fs::create_directories(dlDir, ec);
	gDownloadCacheDir = PathToUtf8(dlDir);

	const fs::path dbPath = base / "ayu_store.db";
	gDbPath = PathToUtf8(dbPath);
	const std::u8string dbPathUtf8 = dbPath.u8string();
	if (sqlite3_open_v2(
			reinterpret_cast<const char*>(dbPathUtf8.c_str()),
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
	ExecSql(gDb, "PRAGMA cache_size=-4000;");
	ExecSql(gDb, "PRAGMA temp_store=MEMORY;");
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
	gOnlineHistoryInsertCount.clear();
	gPeerOverrides.clear();
	gRegexFilters.clear();
	gDbPath.clear();
	if (gDb) {
		sqlite3_close(gDb);
		gDb = nullptr;
	}
}

void AyuUpdateSettings(const AyuSettings &settings) {
	std::vector<std::string> pathsToRemove;
	{
		std::lock_guard<std::mutex> lock(gStoreMutex);
		gSettings = settings;
		if (gDb) {
			const int64_t quotaBytes =
				static_cast<int64_t>(std::max<int32_t>(256, gSettings.mediaQuotaMb))
				* 1024LL * 1024LL;
			pathsToRemove = EnforceMediaQuotaLocked(quotaBytes);
		}
	}
	RemovePathsUnlocked(pathsToRemove);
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

void AyuGrantOneShotRead(uint64_t peerIdRaw, uint64_t accountUserId) {
	if (peerIdRaw == 0) {
		return;
	}
	const uint64_t acctId = accountUserId
		? accountUserId
		: gCurrentAccountUserId.load(std::memory_order_acquire);
	if (acctId == 0) {
		return;
	}
	std::lock_guard<std::mutex> lock(gStoreMutex);
	gOneShotReadPeers[acctId].insert(peerIdRaw);
}

bool AyuHasOneShotRead(uint64_t peerIdRaw, uint64_t accountUserId) {
	const uint64_t acctId = accountUserId
		? accountUserId
		: gCurrentAccountUserId.load(std::memory_order_acquire);
	if (acctId == 0) {
		return false;
	}
	std::lock_guard<std::mutex> lock(gStoreMutex);
	const auto it = gOneShotReadPeers.find(acctId);
	return it != gOneShotReadPeers.end() && it->second.contains(peerIdRaw);
}

bool AyuConsumeOneShotRead(uint64_t peerIdRaw, uint64_t accountUserId) {
	const uint64_t acctId = accountUserId
		? accountUserId
		: gCurrentAccountUserId.load(std::memory_order_acquire);
	if (acctId == 0) {
		return false;
	}
	std::lock_guard<std::mutex> lock(gStoreMutex);
	const auto it = gOneShotReadPeers.find(acctId);
	if (it == gOneShotReadPeers.end()) {
		return false;
	}
	const bool erased = it->second.erase(peerIdRaw) > 0;
	if (it->second.empty()) {
		gOneShotReadPeers.erase(it);
	}
	return erased;
}

} // namespace FlutterBridge
