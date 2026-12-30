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
namespace {

namespace fs = std::filesystem;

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

constexpr int64_t kMaxAutoCacheFileBytes = 15LL * 1024LL * 1024LL;
constexpr int64_t kOnlineHistoryRetentionSeconds = 90LL * 24LL * 60LL * 60LL;
constexpr int64_t kOnlineHistoryMaxRowsPerAccount = 50000;
constexpr uint32_t kOnlineHistoryPruneInterval = 128;

std::mutex gStoreMutex;
sqlite3 *gDb = nullptr;
std::string gMediaDir;
std::string gDownloadCacheDir;
std::string gDbPath;
AyuSettings gSettings{};
std::unordered_map<uint64_t, std::unordered_set<uint64_t>> gOneShotReadPeers;
std::unordered_map<uint64_t, uint32_t> gOnlineHistoryInsertCount;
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
		const std::string &excludeHash = {}) {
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

std::string ToLowerAscii(std::string s) {
	std::transform(s.begin(), s.end(), s.begin(), [](unsigned char ch) {
		return static_cast<char>(std::tolower(ch));
	});
	return s;
}

std::string EscapeLikePattern(const std::string &raw) {
	std::string out;
	out.reserve(raw.size() + 4);
	out.push_back('%');
	for (char ch : raw) {
		if (ch == '\\' || ch == '%' || ch == '_') {
			out.push_back('\\');
		}
		out.push_back(ch);
	}
	out.push_back('%');
	return out;
}

std::string GuessMimeType(
		const std::string &mediaType,
		const std::string &localPath) {
	if (!localPath.empty()) {
		const std::string ext = ToLowerAscii(PathToUtf8(PathFromUtf8(localPath).extension()));
		if (ext == ".jpg" || ext == ".jpeg") return "image/jpeg";
		if (ext == ".png") return "image/png";
		if (ext == ".webp") return "image/webp";
		if (ext == ".gif") return "image/gif";
		if (ext == ".tgs") return "application/x-tgsticker";
		if (ext == ".mp4" || ext == ".mov") return "video/mp4";
		if (ext == ".webm") return "video/webm";
		if (ext == ".ogg" || ext == ".opus") return "audio/ogg";
		if (ext == ".mp3") return "audio/mpeg";
		if (ext == ".m4a") return "audio/mp4";
		if (ext == ".wav") return "audio/wav";
		if (ext == ".pdf") return "application/pdf";
		if (ext == ".txt") return "text/plain";
		if (ext == ".json") return "application/json";
		if (ext == ".zip") return "application/zip";
	}
	if (mediaType == "photo") return "image/jpeg";
	if (mediaType == "sticker_tgs") return "application/x-tgsticker";
	if (mediaType == "sticker_webp") return "image/webp";
	if (mediaType == "sticker_webm") return "video/webm";
	if (mediaType == "gif" || mediaType == "video" || mediaType == "video_note") {
		return "video/mp4";
	}
	if (mediaType == "voice") return "audio/ogg";
	if (mediaType == "document") return "application/octet-stream";
	return "";
}

std::string FormatUtcTimestamp(int64_t unixSec) {
	if (unixSec <= 0) {
		return "unknown";
	}
	const std::time_t t = static_cast<std::time_t>(unixSec);
	std::tm tmBuf{};
#ifdef _WIN32
	gmtime_s(&tmBuf, &t);
#else
	gmtime_r(&t, &tmBuf);
#endif
	char buf[32] = {};
	if (std::strftime(buf, sizeof(buf), "%Y-%m-%d %H:%M:%S UTC", &tmBuf) == 0) {
		return "unknown";
	}
	return std::string(buf);
}

std::string EscapeJson(const std::string &s) {
	std::string out;
	out.reserve(s.size() + 8);
	for (unsigned char c : s) {
		switch (c) {
		case '"': out += "\\\""; break;
		case '\\': out += "\\\\"; break;
		case '\b': out += "\\b"; break;
		case '\f': out += "\\f"; break;
		case '\n': out += "\\n"; break;
		case '\r': out += "\\r"; break;
		case '\t': out += "\\t"; break;
		default:
			if (c < 0x20) {
				std::ostringstream oss;
				oss << "\\u" << std::hex << std::setfill('0') << std::setw(4)
					<< static_cast<unsigned int>(c);
				out += oss.str();
			} else {
				out.push_back(static_cast<char>(c));
			}
			break;
		}
	}
	return out;
}

std::string EscapeHtml(const std::string &s) {
	std::string out;
	out.reserve(s.size() + 16);
	for (char c : s) {
		switch (c) {
		case '&': out += "&amp;"; break;
		case '<': out += "&lt;"; break;
		case '>': out += "&gt;"; break;
		case '"': out += "&quot;"; break;
		case '\'': out += "&#39;"; break;
		default: out.push_back(c); break;
		}
	}
	return out;
}

std::vector<AyuBrowserRow> QueryHistoryLocked(
		const std::string &kind,
		int64_t dialogIdFilter,
		const std::string &searchQuery,
		int limit,
		int offset) {
	std::vector<AyuBrowserRow> rows;
	if (!gDb) {
		return rows;
	}
	const std::string normKind = ToLowerAscii(kind);
	const bool wantDeleted = normKind.empty() || normKind == "all" || normKind == "deleted";
	const bool wantEdited = normKind.empty() || normKind == "all" || normKind == "edited";
	if (!wantDeleted && !wantEdited) {
		return rows;
	}

	std::string sql;
	if (wantDeleted) {
		sql +=
			"SELECT 'deleted' AS kind, d.peer_id AS dialog_id, d.msg_id AS message_id, "
			"d.from_id AS from_id, d.from_name AS from_name, d.date AS date, "
			"CASE WHEN d.deleted_at > 0 THEN d.deleted_at ELSE d.date END AS event_time, "
			"d.text AS text, d.media_type AS media_type, d.media_label AS media_label, "
			"COALESCE(b.hash, '') AS media_hash, d.media_blob_path AS local_path "
			"FROM deleted_messages d "
			"LEFT JOIN media_blobs b "
			"ON d.media_blob_path != '' AND b.local_path = d.media_blob_path "
			"WHERE d.account_user_id = ?1 "
			"AND (?2 = 0 OR d.peer_id = ?2) "
			"AND (?3 = 0 OR d.text LIKE ?4 ESCAPE '\\' "
			"OR d.media_label LIKE ?4 ESCAPE '\\' OR d.from_name LIKE ?4 ESCAPE '\\')";
	}
	if (wantDeleted && wantEdited) {
		sql += " UNION ALL ";
	}
	if (wantEdited) {
		sql +=
			"SELECT 'edited' AS kind, e.peer_id AS dialog_id, e.msg_id AS message_id, "
			"0 AS from_id, '' AS from_name, e.edited_at AS date, "
			"e.edited_at AS event_time, e.prev_text AS text, "
			"'' AS media_type, e.prev_media_label AS media_label, "
			"'' AS media_hash, '' AS local_path "
			"FROM edit_history e "
			"WHERE e.account_user_id = ?1 "
			"AND (?2 = 0 OR e.peer_id = ?2) "
			"AND (?3 = 0 OR e.prev_text LIKE ?4 ESCAPE '\\' "
			"OR e.prev_media_label LIKE ?4 ESCAPE '\\')";
	}
	sql += " ORDER BY event_time DESC, message_id DESC";
	if (limit > 0) {
		sql += " LIMIT ?5 OFFSET ?6";
	}
	sql += ";";

	const uint64_t acctId = gCurrentAccountUserId.load(std::memory_order_acquire);
	if (acctId == 0) {
		return rows;
	}
	StmtGuard stmt;
	if (sqlite3_prepare_v2(gDb, sql.c_str(), -1, &stmt.stmt, nullptr) != SQLITE_OK) {
		return rows;
	}
	const int hasSearch = searchQuery.empty() ? 0 : 1;
	const std::string likePat = hasSearch ? EscapeLikePattern(searchQuery) : "";
	sqlite3_bind_int64(stmt.stmt, 1, static_cast<int64_t>(acctId));
	sqlite3_bind_int64(stmt.stmt, 2, dialogIdFilter);
	sqlite3_bind_int(stmt.stmt, 3, hasSearch);
	sqlite3_bind_text(
		stmt.stmt,
		4,
		likePat.c_str(),
		static_cast<int>(likePat.size()),
		SQLITE_TRANSIENT);
	if (limit > 0) {
		sqlite3_bind_int(stmt.stmt, 5, limit);
		sqlite3_bind_int(stmt.stmt, 6, std::max(0, offset));
	}

	while (sqlite3_step(stmt.stmt) == SQLITE_ROW) {
		AyuBrowserRow r;
		if (const auto *s = sqlite3_column_text(stmt.stmt, 0)) {
			r.kind = reinterpret_cast<const char*>(s);
		}
		r.dialogId = sqlite3_column_int64(stmt.stmt, 1);
		r.messageId = sqlite3_column_int64(stmt.stmt, 2);
		r.fromId = sqlite3_column_int64(stmt.stmt, 3);
		if (const auto *s = sqlite3_column_text(stmt.stmt, 4)) {
			r.fromName = reinterpret_cast<const char*>(s);
		}
		r.date = sqlite3_column_int64(stmt.stmt, 5);
		r.eventTime = sqlite3_column_int64(stmt.stmt, 6);
		if (const auto *s = sqlite3_column_text(stmt.stmt, 7)) {
			r.text = reinterpret_cast<const char*>(s);
		}
		if (const auto *s = sqlite3_column_text(stmt.stmt, 8)) {
			r.mediaType = reinterpret_cast<const char*>(s);
		}
		if (const auto *s = sqlite3_column_text(stmt.stmt, 9)) {
			r.mediaLabel = reinterpret_cast<const char*>(s);
		}
		if (const auto *s = sqlite3_column_text(stmt.stmt, 10)) {
			r.mediaHash = reinterpret_cast<const char*>(s);
		}
		if (const auto *s = sqlite3_column_text(stmt.stmt, 11)) {
			r.localPath = reinterpret_cast<const char*>(s);
		}
		r.mimeType = GuessMimeType(r.mediaType, r.localPath);
		rows.push_back(std::move(r));
	}
	return rows;
}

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

AyuStats AyuGetStats() {
	std::lock_guard<std::mutex> lock(gStoreMutex);
	AyuStats stats;
	if (!gDb) {
		return stats;
	}
	const uint64_t acctId = gCurrentAccountUserId.load(std::memory_order_acquire);
	if (acctId == 0) {
		return stats;
	}
	{
		StmtGuard stmt;
		if (sqlite3_prepare_v2(
				gDb,
				"SELECT COUNT(*) FROM deleted_messages "
				"WHERE account_user_id = ?1;",
				-1,
				&stmt.stmt,
				nullptr) == SQLITE_OK) {
			sqlite3_bind_int64(stmt.stmt, 1, static_cast<int64_t>(acctId));
			if (sqlite3_step(stmt.stmt) == SQLITE_ROW) {
				stats.deletedCount = sqlite3_column_int64(stmt.stmt, 0);
			}
		}
	}
	{
		StmtGuard stmt;
		if (sqlite3_prepare_v2(
				gDb,
				"SELECT COUNT(*) FROM edit_history "
				"WHERE account_user_id = ?1;",
				-1,
				&stmt.stmt,
				nullptr) == SQLITE_OK) {
			sqlite3_bind_int64(stmt.stmt, 1, static_cast<int64_t>(acctId));
			if (sqlite3_step(stmt.stmt) == SQLITE_ROW) {
				stats.editCount = sqlite3_column_int64(stmt.stmt, 0);
			}
		}
	}
	{
		StmtGuard stmt;
		if (sqlite3_prepare_v2(
				gDb,
				"SELECT COALESCE(SUM(size_bytes), 0) FROM media_blobs "
				"WHERE local_path IN ("
				"  SELECT media_blob_path FROM deleted_messages "
				"  WHERE account_user_id = ?1 AND media_blob_path != '');",
				-1,
				&stmt.stmt,
				nullptr) == SQLITE_OK) {
			sqlite3_bind_int64(stmt.stmt, 1, static_cast<int64_t>(acctId));
			if (sqlite3_step(stmt.stmt) == SQLITE_ROW) {
				const int64_t bytes = sqlite3_column_int64(stmt.stmt, 0);
				stats.mediaCacheMb = static_cast<double>(bytes) / (1024.0 * 1024.0);
			}
		}
	}
	return stats;
}

void AyuClearMediaCache() {
	std::lock_guard<std::mutex> lock(gStoreMutex);
	const uint64_t acctId = gCurrentAccountUserId.load(std::memory_order_acquire);
	if (acctId == 0 || !gDb) {
		return;
	}
	{
		StmtGuard clearStmt;
		if (sqlite3_prepare_v2(
				gDb,
				"UPDATE deleted_messages SET media_blob_path = '' "
				"WHERE account_user_id = ?1 AND media_blob_path != '';",
				-1,
				&clearStmt.stmt,
				nullptr) == SQLITE_OK) {
			sqlite3_bind_int64(clearStmt.stmt, 1, static_cast<int64_t>(acctId));
			sqlite3_step(clearStmt.stmt);
		}
	}
	std::vector<std::pair<std::string, std::string>> orphanBlobs;
	{
		StmtGuard selStmt;
		if (sqlite3_prepare_v2(
				gDb,
				"SELECT hash, local_path FROM media_blobs "
				"WHERE NOT EXISTS ("
				"  SELECT 1 FROM deleted_messages d "
				"  WHERE d.media_blob_path != '' "
				"  AND d.media_blob_path = media_blobs.local_path);",
				-1,
				&selStmt.stmt,
				nullptr) == SQLITE_OK) {
			while (sqlite3_step(selStmt.stmt) == SQLITE_ROW) {
				const auto *h = sqlite3_column_text(selStmt.stmt, 0);
				const auto *p = sqlite3_column_text(selStmt.stmt, 1);
				orphanBlobs.emplace_back(
					h ? reinterpret_cast<const char*>(h) : "",
					p ? reinterpret_cast<const char*>(p) : "");
			}
		}
	}
	const auto nowFt = fs::file_time_type::clock::now();
	for (const auto &[hash, localPath] : orphanBlobs) {
		if (!localPath.empty()) {
			std::error_code ec;
			const fs::path p = PathFromUtf8(localPath);
			const auto mtime = fs::last_write_time(p, ec);
			// Skip files written within 60s so concurrent AyuArchiveMedia* -> AyuRecordDeletedMessage finishes linking them.
			if (!ec && (nowFt - mtime) < std::chrono::seconds(60)) {
				continue;
			}
			ec.clear();
			fs::remove(p, ec);
		}
		if (!hash.empty()) {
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
	std::string liveDbPath;
	{
		std::lock_guard<std::mutex> lock(gStoreMutex);
		if (!gDb || gDbPath.empty()) {
			if (errorOut) {
				*errorOut = "Database is not initialized";
			}
			return false;
		}
		liveDbPath = gDbPath;
	}
	std::error_code ec;
	const fs::path dstPath = PathFromUtf8(destPathUtf8);
	const fs::path livePath = PathFromUtf8(liveDbPath);
	const fs::path dstCanon = fs::weakly_canonical(dstPath, ec);
	ec.clear();
	const fs::path liveCanon = fs::weakly_canonical(livePath, ec);
	const auto matchesPath = [&](const fs::path &candidate) {
		std::error_code cmpEc;
		const fs::path candCanon = fs::weakly_canonical(candidate, cmpEc);
		if (!cmpEc && !dstCanon.empty() && dstCanon == candCanon) {
			return true;
		}
		cmpEc.clear();
		return fs::exists(dstPath, cmpEc) && !cmpEc
			&& fs::exists(candidate, cmpEc) && !cmpEc
			&& fs::equivalent(dstPath, candidate, cmpEc) && !cmpEc;
	};
	if ((!liveCanon.empty() && !dstCanon.empty() && dstCanon == liveCanon)
		|| matchesPath(livePath)
		|| matchesPath(PathFromUtf8(liveDbPath + "-wal"))
		|| matchesPath(PathFromUtf8(liveDbPath + "-shm"))) {
		if (errorOut) {
			*errorOut = "Destination path matches live database";
		}
		return false;
	}
	ec.clear();
	if (dstPath.has_parent_path()) {
		fs::create_directories(dstPath.parent_path(), ec);
	}
	const fs::path tmpPath = PathFromUtf8(destPathUtf8 + ".tmp");
	ec.clear();
	fs::remove(tmpPath, ec);
	sqlite3 *srcDb = nullptr;
	const std::u8string liveUtf8 = livePath.u8string();
	if (sqlite3_open_v2(
			reinterpret_cast<const char*>(liveUtf8.c_str()),
			&srcDb,
			SQLITE_OPEN_READONLY,
			nullptr) != SQLITE_OK) {
		if (errorOut) {
			*errorOut = srcDb ? sqlite3_errmsg(srcDb) : "Failed to open source DB";
		}
		if (srcDb) {
			sqlite3_close(srcDb);
		}
		return false;
	}
	sqlite3_busy_timeout(srcDb, 5000);
	sqlite3 *dstDb = nullptr;
	const std::u8string tmpUtf8 = tmpPath.u8string();
	if (sqlite3_open_v2(
			reinterpret_cast<const char*>(tmpUtf8.c_str()),
			&dstDb,
			SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE,
			nullptr) != SQLITE_OK) {
		if (errorOut) {
			*errorOut = dstDb ? sqlite3_errmsg(dstDb) : "Failed to open destination DB";
		}
		if (dstDb) {
			sqlite3_close(dstDb);
		}
		sqlite3_close(srcDb);
		ec.clear();
		fs::remove(tmpPath, ec);
		return false;
	}
	sqlite3_backup *backup = sqlite3_backup_init(dstDb, "main", srcDb, "main");
	if (!backup) {
		if (errorOut) {
			*errorOut = sqlite3_errmsg(dstDb);
		}
		sqlite3_close(dstDb);
		sqlite3_close(srcDb);
		ec.clear();
		fs::remove(tmpPath, ec);
		return false;
	}
	int rc = SQLITE_OK;
	int busyRetries = 0;
	while (true) {
		rc = sqlite3_backup_step(backup, 64);
		if (rc == SQLITE_OK) {
			busyRetries = 0;
			continue;
		}
		if ((rc == SQLITE_BUSY || rc == SQLITE_LOCKED) && ++busyRetries <= 200) {
			sqlite3_sleep(25);
			continue;
		}
		break;
	}
	sqlite3_backup_finish(backup);
	const int closeRc = sqlite3_close(dstDb);
	sqlite3_close(srcDb);
	if (rc != SQLITE_DONE) {
		if (errorOut) {
			*errorOut = sqlite3_errstr(rc);
		}
		ec.clear();
		fs::remove(tmpPath, ec);
		return false;
	}
	if (closeRc != SQLITE_OK) {
		if (errorOut) {
			*errorOut = sqlite3_errstr(closeRc);
		}
		ec.clear();
		fs::remove(tmpPath, ec);
		return false;
	}
	ec.clear();
	fs::rename(tmpPath, dstPath, ec);
	if (ec) {
		if (errorOut) {
			*errorOut = ec.message();
		}
		std::error_code rmEc;
		fs::remove(tmpPath, rmEc);
		return false;
	}
	return true;
}

std::vector<AyuBrowserRow> AyuBrowseHistory(
		const std::string &kind,
		int64_t dialogIdFilter,
		const std::string &searchQuery,
		int limit,
		int offset) {
	const int safeLimit = std::clamp(limit, 1, 201);
	const int safeOffset = std::max(0, offset);
	std::lock_guard<std::mutex> lock(gStoreMutex);
	return QueryHistoryLocked(kind, dialogIdFilter, searchQuery, safeLimit, safeOffset);
}

bool AyuExportArchive(
		const std::string &outPath,
		const std::string &format,
		int64_t dialogIdFilter,
		int *outCount,
		std::string *outError) {
	if (outCount) {
		*outCount = 0;
	}
	if (outError) {
		outError->clear();
	}
	if (outPath.empty()) {
		if (outError) {
			*outError = "Destination path is empty";
		}
		return false;
	}
	const std::string fmt = ToLowerAscii(format);
	if (fmt != "json" && fmt != "html" && fmt != "txt") {
		if (outError) {
			*outError = "Unsupported export format";
		}
		return false;
	}

	std::vector<AyuBrowserRow> rows;
	{
		std::lock_guard<std::mutex> lock(gStoreMutex);
		if (!gDb) {
			if (outError) {
				*outError = "Database is not initialized";
			}
			return false;
		}
		rows = QueryHistoryLocked("all", dialogIdFilter, "", -1, 0);
	}

	std::error_code ec;
	const fs::path dstPath = PathFromUtf8(outPath);
	if (dstPath.has_parent_path()) {
		fs::create_directories(dstPath.parent_path(), ec);
	}
	std::ofstream out(dstPath, std::ios::binary | std::ios::trunc);
	if (!out) {
		if (outError) {
			*outError = "Failed to open destination file";
		}
		return false;
	}

	if (fmt == "json") {
		out << "[\n";
		for (size_t i = 0; i < rows.size(); ++i) {
			const auto &r = rows[i];
			out << "  {\n"
				<< "    \"kind\": \"" << EscapeJson(r.kind) << "\",\n"
				<< "    \"dialogId\": \"" << r.dialogId << "\",\n"
				<< "    \"messageId\": \"" << r.messageId << "\",\n"
				<< "    \"fromId\": \"" << r.fromId << "\",\n"
				<< "    \"fromName\": \"" << EscapeJson(r.fromName) << "\",\n"
				<< "    \"date\": " << r.date << ",\n"
				<< "    \"eventTime\": " << r.eventTime << ",\n"
				<< "    \"text\": \"" << EscapeJson(r.text) << "\",\n"
				<< "    \"mediaType\": \"" << EscapeJson(r.mediaType) << "\",\n"
				<< "    \"mediaLabel\": \"" << EscapeJson(r.mediaLabel) << "\",\n"
				<< "    \"mediaHash\": \"" << EscapeJson(r.mediaHash) << "\",\n"
				<< "    \"mimeType\": \"" << EscapeJson(r.mimeType) << "\",\n"
				<< "    \"localPath\": \"" << EscapeJson(r.localPath) << "\"\n"
				<< "  }" << (i + 1 < rows.size() ? "," : "") << "\n";
		}
		out << "]\n";
	} else if (fmt == "html") {
		out << "<!DOCTYPE html>\n<html lang=\"en\"><head><meta charset=\"utf-8\">"
			<< "<meta name=\"viewport\" content=\"width=device-width,initial-scale=1\">"
			<< "<title>AyuGram Local Archive</title><style>"
			<< "body{margin:0;padding:24px;background:#0e1621;color:#e8eef5;"
			<< "font-family:-apple-system,BlinkMacSystemFont,'Segoe UI',Roboto,sans-serif;}"
			<< ".wrap{max-width:960px;margin:0 auto;}"
			<< "header{margin-bottom:20px;border-bottom:1px solid #223041;padding-bottom:12px;}"
			<< "h1{margin:0 0 4px;font-size:20px;font-weight:600;}"
			<< ".meta{color:#8fa0b5;font-size:13px;}"
			<< ".row{background:#17212b;border:1px solid #223041;border-radius:12px;"
			<< "padding:12px 14px;margin-bottom:10px;}"
			<< ".top{display:flex;gap:8px;align-items:center;flex-wrap:wrap;margin-bottom:6px;}"
			<< ".badge{font-size:11px;font-weight:600;padding:2px 8px;border-radius:999px;}"
			<< ".del{background:rgba(239,68,68,.18);color:#f87171;}"
			<< ".edt{background:rgba(96,165,250,.18);color:#7cc4ff;}"
			<< ".peer{font-weight:600;font-size:13.5px;}"
			<< ".ts{margin-left:auto;color:#8fa0b5;font-size:12px;}"
			<< ".txt{white-space:pre-wrap;word-break:break-word;font-size:14px;line-height:1.45;}"
			<< ".media{margin-top:8px;color:#9eb0c4;font-size:12px;background:#101923;"
			<< "border-radius:8px;padding:6px 10px;font-family:monospace;}"
			<< "</style></head><body><div class=\"wrap\"><header>"
			<< "<h1>AyuGram Local Archive</h1>"
			<< "<div class=\"meta\">Entries: " << rows.size();
		if (dialogIdFilter != 0) {
			out << " &middot; Dialog ID: " << dialogIdFilter;
		}
		out << "</div></header>\n";
		for (const auto &r : rows) {
			const bool isDel = (r.kind == "deleted");
			out << "<article class=\"row\"><div class=\"top\">"
				<< "<span class=\"badge " << (isDel ? "del\">Deleted" : "edt\">Edited")
				<< "</span>"
				<< "<span class=\"peer\">Chat " << r.dialogId
				<< " &middot; Msg #" << r.messageId;
			if (!r.fromName.empty()) {
				out << " &middot; " << EscapeHtml(r.fromName);
			} else if (r.fromId != 0) {
				out << " &middot; From " << r.fromId;
			}
			out << "</span><span class=\"ts\">"
				<< EscapeHtml(FormatUtcTimestamp(r.eventTime))
				<< "</span></div>";
			if (!r.text.empty()) {
				out << "<div class=\"txt\">" << EscapeHtml(r.text) << "</div>";
			}
			if (!r.localPath.empty() || !r.mediaLabel.empty() || !r.mediaType.empty()) {
				out << "<div class=\"media\">Media: ";
				if (!r.mediaType.empty()) {
					out << EscapeHtml(r.mediaType) << " ";
				}
				if (!r.mediaLabel.empty()) {
					out << "[" << EscapeHtml(r.mediaLabel) << "] ";
				}
				if (!r.mimeType.empty()) {
					out << "(" << EscapeHtml(r.mimeType) << ") ";
				}
				if (!r.localPath.empty()) {
					out << EscapeHtml(r.localPath);
				}
				out << "</div>";
			}
			out << "</article>\n";
		}
		out << "</div></body></html>\n";
	} else {
		out << "=== AyuGram Local Archive ===\n"
			<< "Entries: " << rows.size() << "\n";
		if (dialogIdFilter != 0) {
			out << "Dialog ID: " << dialogIdFilter << "\n";
		}
		out << "\n";
		for (const auto &r : rows) {
			out << "[" << FormatUtcTimestamp(r.eventTime) << "] "
				<< (r.kind == "deleted" ? "[DELETED]" : "[EDITED]")
				<< " Chat " << r.dialogId << " | Msg #" << r.messageId;
			if (!r.fromName.empty()) {
				out << " | " << r.fromName;
			} else if (r.fromId != 0) {
				out << " | From " << r.fromId;
			}
			out << "\n";
			if (!r.text.empty()) {
				out << r.text << "\n";
			}
			if (!r.localPath.empty() || !r.mediaLabel.empty() || !r.mediaType.empty()) {
				out << "Media:";
				if (!r.mediaType.empty()) out << " " << r.mediaType;
				if (!r.mediaLabel.empty()) out << " [" << r.mediaLabel << "]";
				if (!r.mimeType.empty()) out << " (" << r.mimeType << ")";
				if (!r.localPath.empty()) out << " -> " << r.localPath;
				out << "\n";
			}
			out << "------------------------------------------------------------\n";
		}
	}

	out.flush();
	const bool writeOk = static_cast<bool>(out);
	out.close();
	if (!writeOk || !out) {
		fs::remove(dstPath, ec);
		if (outError) {
			*outError = "Failed while writing export file";
		}
		return false;
	}
	if (outCount) {
		*outCount = static_cast<int>(rows.size());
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
	bool inserted = false;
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
		inserted = (sqlite3_step(stmt.stmt) == SQLITE_DONE);
	}
	if (inserted) {
		uint32_t &insertCount = gOnlineHistoryInsertCount[acctId];
		if ((insertCount++ % kOnlineHistoryPruneInterval) == 0) {
			const int64_t cutoffTs = NowUnixSeconds() - kOnlineHistoryRetentionSeconds;
			{
				StmtGuard delOld;
				if (sqlite3_prepare_v2(
						gDb,
						"DELETE FROM online_history "
						"WHERE account_user_id = ?1 AND ts < ?2;",
						-1,
						&delOld.stmt,
						nullptr) == SQLITE_OK) {
					sqlite3_bind_int64(delOld.stmt, 1, static_cast<int64_t>(acctId));
					sqlite3_bind_int64(delOld.stmt, 2, cutoffTs);
					sqlite3_step(delOld.stmt);
				}
			}
			{
				StmtGuard delExcess;
				if (sqlite3_prepare_v2(
						gDb,
						"DELETE FROM online_history "
						"WHERE account_user_id = ?1 "
						"AND id IN ("
						"  SELECT id FROM online_history "
						"  WHERE account_user_id = ?1 "
						"  ORDER BY ts DESC, id DESC "
						"  LIMIT -1 OFFSET ?2"
						");",
						-1,
						&delExcess.stmt,
						nullptr) == SQLITE_OK) {
					sqlite3_bind_int64(delExcess.stmt, 1, static_cast<int64_t>(acctId));
					sqlite3_bind_int64(delExcess.stmt, 2, kOnlineHistoryMaxRowsPerAccount);
					sqlite3_step(delExcess.stmt);
				}
			}
		}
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
	if (acctId == 0) {
		return out;
	}
	const int32_t safeLimit = std::clamp<int32_t>(limit, 1, 1000);
	StmtGuard stmt;
	if (sqlite3_prepare_v2(
			gDb,
			"SELECT id, account_user_id, peer_id, peer_name, online, ts "
			"FROM online_history "
			"WHERE account_user_id = ?1 "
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
	if (acctId == 0) {
		return;
	}
	StmtGuard stmt;
	if (sqlite3_prepare_v2(
			gDb,
			"DELETE FROM online_history "
			"WHERE account_user_id = ?1 "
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
	if (acctId == 0) {
		return out;
	}
	for (const auto &f : gRegexFilters) {
		if (f.accountUserId == acctId) {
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
	const uint64_t acctId = gCurrentAccountUserId.load(std::memory_order_acquire);
	if (acctId == 0) {
		return false;
	}
	StmtGuard stmt;
	if (sqlite3_prepare_v2(
			gDb,
			"DELETE FROM regex_filters WHERE id = ?1 AND account_user_id = ?2;",
			-1,
			&stmt.stmt,
			nullptr) != SQLITE_OK) {
		return false;
	}
	sqlite3_bind_int64(stmt.stmt, 1, id);
	sqlite3_bind_int64(stmt.stmt, 2, static_cast<int64_t>(acctId));
	if (sqlite3_step(stmt.stmt) != SQLITE_DONE) {
		return false;
	}
	const auto oldSize = gRegexFilters.size();
	gRegexFilters.erase(
		std::remove_if(
			gRegexFilters.begin(),
			gRegexFilters.end(),
			[id, acctId](const AyuRegexFilter &f) {
				return f.id == id && f.accountUserId == acctId;
			}),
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
	const uint64_t acctId = gCurrentAccountUserId.load(std::memory_order_acquire);
	if (acctId == 0) {
		return false;
	}
	bool newEnabled = true;
	size_t matchIdx = 0;
	bool found = false;
	for (size_t i = 0; i < gRegexFilters.size(); ++i) {
		const auto &f = gRegexFilters[i];
		if (f.id == id && f.accountUserId == acctId) {
			newEnabled = enabledOpt.value_or(!f.enabled);
			matchIdx = i;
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
			"UPDATE regex_filters SET enabled = ?1 WHERE id = ?2 "
			"AND account_user_id = ?3;",
			-1,
			&stmt.stmt,
			nullptr) != SQLITE_OK) {
		return false;
	}
	sqlite3_bind_int(stmt.stmt, 1, newEnabled ? 1 : 0);
	sqlite3_bind_int64(stmt.stmt, 2, id);
	sqlite3_bind_int64(stmt.stmt, 3, static_cast<int64_t>(acctId));
	if (sqlite3_step(stmt.stmt) != SQLITE_DONE) {
		return false;
	}
	gRegexFilters[matchIdx].enabled = newEnabled;
	return true;
}

} // namespace FlutterBridge
