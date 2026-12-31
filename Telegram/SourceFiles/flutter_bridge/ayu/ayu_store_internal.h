#pragma once

#include "flutter_bridge/ayu_store.h"

#include <sqlite3.h>

#include <atomic>
#include <cstdint>
#include <filesystem>
#include <mutex>
#include <string>
#include <string_view>
#include <unordered_map>
#include <vector>

namespace FlutterBridge::AyuInternal {

namespace fs = std::filesystem;

struct StmtGuard {
	sqlite3_stmt *stmt = nullptr;
	~StmtGuard() {
		if (stmt) {
			sqlite3_finalize(stmt);
		}
	}
};

extern std::mutex gStoreMutex;
extern sqlite3 *gDb;
extern std::string gMediaDir;
extern std::string gDownloadCacheDir;
extern std::string gDbPath;
extern AyuSettings gSettings;
extern std::unordered_map<uint64_t, uint32_t> gOnlineHistoryInsertCount;
extern std::atomic<uint64_t> gCurrentAccountUserId;
extern std::atomic<bool> gSpyEnabled;
extern std::unordered_map<uint64_t, std::unordered_map<uint64_t, AyuPeerOverride>>
	gPeerOverrides;
extern std::vector<AyuRegexFilter> gRegexFilters;

fs::path PathFromUtf8(std::string_view utf8);
std::string PathToUtf8(const fs::path &p);
int64_t NowUnixSeconds();
bool ExecSql(sqlite3 *db, const char *sql);
void RemovePathsUnlocked(const std::vector<std::string> &paths);
bool AtomicReplaceFile(
	const fs::path &tmp,
	const fs::path &dst,
	std::string *errorOut = nullptr);
std::vector<std::string> EnforceMediaQuotaLocked(
	int64_t maxBytes,
	const std::string &excludeHash = {});

} // namespace FlutterBridge::AyuInternal
