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

#ifdef _WIN32
#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>
#endif

namespace FlutterBridge {
namespace AyuInternal {

bool AtomicReplaceFile(
		const fs::path &tmp,
		const fs::path &dst,
		std::string *errorOut) {
#ifdef _WIN32
	if (MoveFileExW(
			tmp.c_str(),
			dst.c_str(),
			MOVEFILE_REPLACE_EXISTING | MOVEFILE_WRITE_THROUGH) != 0) {
		return true;
	}
	if (errorOut) {
		*errorOut = "MoveFileExW failed (error " + std::to_string(GetLastError()) + ")";
	}
	return false;
#else
	std::error_code ec;
	fs::rename(tmp, dst, ec);
	if (ec) {
		if (errorOut) {
			*errorOut = ec.message();
		}
		return false;
	}
	return true;
#endif
}

} // namespace AyuInternal
using namespace AyuInternal;

namespace {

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
	if (!AtomicReplaceFile(tmpPath, dstPath, errorOut)) {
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

} // namespace FlutterBridge
