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

constexpr int64_t kOnlineHistoryRetentionSeconds = 90LL * 24LL * 60LL * 60LL;
constexpr int64_t kOnlineHistoryMaxRowsPerAccount = 50000;
constexpr uint32_t kOnlineHistoryPruneInterval = 128;

} // namespace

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
