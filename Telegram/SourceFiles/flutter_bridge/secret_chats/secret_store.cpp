#include "flutter_bridge/secret_chats/secret_store.h"

#include "flutter_bridge/secret_chats/secret_crypto.h"

#include <openssl/crypto.h>
#include <sqlite3.h>
#include <algorithm>
#include <array>
#include <atomic>
#include <cerrno>
#include <cstring>
#include <filesystem>
#include <fstream>
#include <mutex>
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
#else
#include <fcntl.h>
#include <sys/stat.h>
#include <unistd.h>
#endif // _WIN32

namespace FlutterBridge::SecretChats {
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

std::mutex gMu;
sqlite3 *gDb = nullptr;
fs::path gMediaDir;
std::array<uint8_t, kLocalKeySize> gKey{};
bool gHasKey = false;
std::atomic<uint64_t> gCurrentAccountUserId{0};

uint64_t ResolveAcctId(uint64_t accountUserId) {
	return accountUserId
		? accountUserId
		: gCurrentAccountUserId.load(std::memory_order_acquire);
}

bool ExecSql(const char *sql) {
	char *err = nullptr;
	const int rc = sqlite3_exec(gDb, sql, nullptr, nullptr, &err);
	if (err) sqlite3_free(err);
	return rc == SQLITE_OK;
}

bool ExecIntStmt(const char *sql, int64_t a, int32_t b = 0, int32_t c = 0, int n = 1) {
	sqlite3_stmt *st = nullptr;
	if (!gDb || sqlite3_prepare_v2(gDb, sql, -1, &st, nullptr) != SQLITE_OK) return false;
	sqlite3_bind_int64(st, 1, a);
	if (n >= 2) sqlite3_bind_int(st, 2, b);
	if (n >= 3) sqlite3_bind_int(st, 3, c);
	const bool ok = sqlite3_step(st) == SQLITE_DONE;
	sqlite3_finalize(st);
	return ok;
}

bool ReadExact(const fs::path &p, uint8_t *dst, size_t len) {
	std::ifstream in(p, std::ios::binary);
	if (!in) return false;
	in.read(reinterpret_cast<char*>(dst), static_cast<std::streamsize>(len));
	return in.gcount() == static_cast<std::streamsize>(len) && in.peek() == std::char_traits<char>::eof();
}

bool WriteKey0600(const fs::path &p, const std::array<uint8_t, kLocalKeySize> &k) {
#ifndef _WIN32
	const int fd = ::open(p.c_str(), O_WRONLY | O_CREAT | O_EXCL, 0600);
	if (fd < 0) return false;
	(void)::fchmod(fd, 0600);
	for (size_t off = 0; off < k.size();) {
		const ssize_t n = ::write(fd, k.data() + off, k.size() - off);
		if (n <= 0) { if (n < 0 && errno == EINTR) continue; ::close(fd); ::unlink(p.c_str()); return false; }
		off += size_t(n);
	}
	(void)::fsync(fd); ::close(fd);
	return true;
#else
	const HANDLE h = ::CreateFileW(
		p.c_str(),
		GENERIC_WRITE,
		0,
		nullptr,
		CREATE_NEW,
		FILE_ATTRIBUTE_NORMAL,
		nullptr);
	if (h == INVALID_HANDLE_VALUE) return false;
	for (size_t off = 0; off < k.size();) {
		const DWORD chunk = static_cast<DWORD>((std::min)<size_t>(k.size() - off, 0x40000000u));
		DWORD written = 0;
		if (!::WriteFile(h, k.data() + off, chunk, &written, nullptr) || written == 0) {
			::CloseHandle(h);
			::DeleteFileW(p.c_str());
			return false;
		}
		off += static_cast<size_t>(written);
	}
	(void)::FlushFileBuffers(h);
	::CloseHandle(h);
	return true;
#endif // !_WIN32
}

bool LoadOrCreateKey(const fs::path &keyPath, const fs::path &dbPath) {
	std::error_code ec;
	if (fs::exists(keyPath, ec)) {
#ifndef _WIN32
		(void)::chmod(keyPath.c_str(), 0600);
#endif // !_WIN32
		return ReadExact(keyPath, gKey.data(), gKey.size());
	}
	// Refuse to generate a fresh key over an existing non-empty database.
	if (fs::exists(dbPath, ec) && fs::file_size(dbPath, ec) > 0) return false;
	RandomBytes(bytes::make_span(reinterpret_cast<gsl::byte*>(gKey.data()), gKey.size()));
	return WriteKey0600(keyPath, gKey) || ReadExact(keyPath, gKey.data(), gKey.size());
}

void BindBlob(sqlite3_stmt *st, int idx, const void *d, size_t n) {
	if (d && n) sqlite3_bind_blob(st, idx, d, int(n), SQLITE_TRANSIENT);
	else sqlite3_bind_null(st, idx);
}

std::optional<std::vector<uint8_t>> DecryptCol(sqlite3_stmt *st, int col) {
	const auto *p = static_cast<const uint8_t*>(sqlite3_column_blob(st, col));
	const int n = sqlite3_column_bytes(st, col);
	return (p && n > 0) ? DecryptLocal(gKey, p, size_t(n)) : std::nullopt;
}

SecretChatRecord ReadChat(sqlite3_stmt *st) {
	SecretChatRecord c;
	c.chatId = sqlite3_column_int(st, 0); c.accessHash = sqlite3_column_int64(st, 1);
	c.peerUserId = uint64_t(sqlite3_column_int64(st, 2)); c.isAdmin = sqlite3_column_int(st, 3) != 0;
	if (const auto *t = sqlite3_column_text(st, 4))
		c.state.assign(reinterpret_cast<const char*>(t), size_t(sqlite3_column_bytes(st, 4)));
	c.layer = sqlite3_column_int(st, 5);
	if (const auto *g = sqlite3_column_blob(st, 6)) {
		const int n = sqlite3_column_bytes(st, 6);
		if (n > 0) { c.gAOrB.resize(size_t(n)); std::memcpy(c.gAOrB.data(), g, size_t(n)); }
	}
	if (auto rp = DecryptCol(st, 7)) {
		c.randomPower.resize(rp->size());
		if (!rp->empty()) std::memcpy(c.randomPower.data(), rp->data(), rp->size());
		OPENSSL_cleanse(rp->data(), rp->size());
	}
	if (auto ak = DecryptCol(st, 8)) {
		if (ak->size() == c.authKey.size()) { std::memcpy(c.authKey.data(), ak->data(), ak->size()); c.hasAuthKey = true; }
		OPENSSL_cleanse(ak->data(), ak->size());
	}
	c.keyFingerprint = sqlite3_column_int64(st, 9); c.ttlSeconds = sqlite3_column_int(st, 10);
	c.inSeqNo = sqlite3_column_int(st, 11); c.outSeqNo = sqlite3_column_int(st, 12);
	c.typing = sqlite3_column_int64(st, 13); c.updatedAt = sqlite3_column_int64(st, 14);
	c.accountUserId = uint64_t(sqlite3_column_int64(st, 15));
	return c;
}

std::string ReadTextCol(sqlite3_stmt *st, int col) {
	if (const auto *t = sqlite3_column_text(st, col)) {
		return std::string(reinterpret_cast<const char*>(t), size_t(sqlite3_column_bytes(st, col)));
	}
	return {};
}

void RemoveCachedMediaFileLocked(const std::string &pathUtf8) {
	if (pathUtf8.empty() || gMediaDir.empty()) return;
	std::error_code ec;
	const fs::path p = PathFromUtf8(pathUtf8).lexically_normal();
	const fs::path dir = gMediaDir.lexically_normal();
#ifdef _WIN32
	const fs::path parent = p.parent_path().lexically_normal();
	const bool sameDir = fs::equivalent(parent, dir, ec);
	if (ec) {
		const std::wstring parentStr = parent.wstring();
		const std::wstring dirStr = dir.wstring();
		if (::CompareStringOrdinal(
				parentStr.c_str(),
				static_cast<int>(parentStr.size()),
				dirStr.c_str(),
				static_cast<int>(dirStr.size()),
				TRUE) != CSTR_EQUAL) {
			return;
		}
		ec.clear();
	} else if (!sameDir) {
		return;
	}
#else
	if (p.parent_path() != dir) return;
#endif // _WIN32
	(void)fs::remove(p, ec);
}

void RemoveMediaForQueryLocked(const char *sql, int64_t arg1, int64_t arg2 = 0, int nArgs = 1) {
	if (!gDb || gMediaDir.empty()) return;
	sqlite3_stmt *sel = nullptr;
	if (sqlite3_prepare_v2(gDb, sql, -1, &sel, nullptr) != SQLITE_OK) return;
	sqlite3_bind_int64(sel, 1, arg1);
	if (nArgs >= 2) sqlite3_bind_int64(sel, 2, arg2);
	std::vector<std::string> paths;
	while (sqlite3_step(sel) == SQLITE_ROW) {
		if (auto pb = DecryptCol(sel, 0)) {
			paths.emplace_back(reinterpret_cast<const char*>(pb->data()), pb->size());
			OPENSSL_cleanse(pb->data(), pb->size());
		}
	}
	sqlite3_finalize(sel);
	for (const auto &p : paths) RemoveCachedMediaFileLocked(p);
}

void MigrateMessagesMediaColumnsLocked() {
	if (!gDb) return;
	std::unordered_set<std::string> cols;
	sqlite3_stmt *st = nullptr;
	if (sqlite3_prepare_v2(gDb, "PRAGMA table_info(secret_messages);", -1, &st, nullptr) == SQLITE_OK) {
		while (sqlite3_step(st) == SQLITE_ROW) cols.insert(ReadTextCol(st, 1));
		sqlite3_finalize(st);
	}
	const struct { const char *name; const char *ddl; } kMigrations[] = {
		{ "media_kind", "ALTER TABLE secret_messages ADD COLUMN media_kind TEXT NOT NULL DEFAULT '';" },
		{ "media_path_enc", "ALTER TABLE secret_messages ADD COLUMN media_path_enc BLOB;" },
		{ "media_mime", "ALTER TABLE secret_messages ADD COLUMN media_mime TEXT NOT NULL DEFAULT '';" },
		{ "media_name_enc", "ALTER TABLE secret_messages ADD COLUMN media_name_enc BLOB;" },
		{ "media_size", "ALTER TABLE secret_messages ADD COLUMN media_size INTEGER NOT NULL DEFAULT 0;" },
	};
	for (const auto &m : kMigrations) {
		if (cols.find(m.name) == cols.end()) (void)ExecSql(m.ddl);
	}
}

void MigrateChatsAccountColumnLocked() {
	if (!gDb) return;
	bool hasAccountCol = false;
	sqlite3_stmt *st = nullptr;
	if (sqlite3_prepare_v2(gDb, "PRAGMA table_info(secret_chats);", -1, &st, nullptr) == SQLITE_OK) {
		while (sqlite3_step(st) == SQLITE_ROW) {
			if (ReadTextCol(st, 1) == "account_user_id") {
				hasAccountCol = true;
				break;
			}
		}
		sqlite3_finalize(st);
	}
	if (!hasAccountCol) {
		(void)ExecSql("ALTER TABLE secret_chats ADD COLUMN account_user_id INTEGER NOT NULL DEFAULT 0;");
	}
	(void)ExecSql("CREATE INDEX IF NOT EXISTS idx_secret_chats_account ON secret_chats(account_user_id,updated_at DESC,chat_id DESC);");
}

SecretMessageRecord ReadMsg(sqlite3_stmt *st) {
	SecretMessageRecord m;
	m.randomId = sqlite3_column_int64(st, 0); m.chatId = sqlite3_column_int(st, 1);
	m.fromSelf = sqlite3_column_int(st, 2) != 0;
	if (auto tb = DecryptCol(st, 3)) {
		m.text.assign(reinterpret_cast<const char*>(tb->data()), tb->size());
		OPENSSL_cleanse(tb->data(), tb->size());
	}
	m.replyToRandomId = sqlite3_column_int64(st, 4); m.date = sqlite3_column_int(st, 5);
	m.ttlSeconds = sqlite3_column_int(st, 6); m.expireAt = sqlite3_column_int64(st, 7);
	m.isService = sqlite3_column_int(st, 8) != 0; m.readByPeer = sqlite3_column_int(st, 9) != 0;
	m.localRead = sqlite3_column_int(st, 10) != 0;
	m.mediaKind = ReadTextCol(st, 11);
	if (auto pb = DecryptCol(st, 12)) {
		m.mediaPath.assign(reinterpret_cast<const char*>(pb->data()), pb->size());
		OPENSSL_cleanse(pb->data(), pb->size());
	}
	m.mediaMime = ReadTextCol(st, 13);
	if (auto nb = DecryptCol(st, 14)) {
		m.mediaName.assign(reinterpret_cast<const char*>(nb->data()), nb->size());
		OPENSSL_cleanse(nb->data(), nb->size());
	}
	m.mediaSize = sqlite3_column_int64(st, 15);
	return m;
}

void WipeLocked() {
	if (gDb) { sqlite3_close(gDb); gDb = nullptr; }
	gMediaDir.clear();
	OPENSSL_cleanse(gKey.data(), gKey.size());
	gHasKey = false;
}

constexpr const char *kChatCols =
	"chat_id,access_hash,peer_user_id,is_admin,state,layer,g_a_or_b,"
	"random_power,auth_key_enc,key_fingerprint,ttl_seconds,in_seq_no,out_seq_no,typing,updated_at,account_user_id";
constexpr const char *kMsgCols =
	"random_id,chat_id,from_self,text_enc,reply_to_random_id,date,"
	"ttl_seconds,expire_at,is_service,read_by_peer,local_read,"
	"media_kind,media_path_enc,media_mime,media_name_enc,media_size";

} // namespace

bool StoreInit(const std::string &workDirUtf8) {
	std::lock_guard<std::mutex> lock(gMu);
	if (gDb && gHasKey) return true;
	if (workDirUtf8.empty()) return false;
	std::error_code ec;
	const fs::path tdata = PathFromUtf8(workDirUtf8) / "tdata";
	fs::create_directories(tdata, ec);
	gMediaDir = tdata / "secret_media";
	fs::create_directories(gMediaDir, ec);
#ifndef _WIN32
	(void)::chmod(gMediaDir.c_str(), 0700);
#endif // !_WIN32
	const fs::path dbPath = tdata / "secret_chats.db";
	if (!LoadOrCreateKey(tdata / "secret_chats.key", dbPath)) { WipeLocked(); return false; }
	gHasKey = true;
	const std::u8string dbUtf8 = dbPath.u8string();
	if (sqlite3_open_v2(reinterpret_cast<const char*>(dbUtf8.c_str()), &gDb,
			SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX, nullptr) != SQLITE_OK) {
		WipeLocked(); return false;
	}
#ifndef _WIN32
	(void)::chmod(dbPath.c_str(), 0600);
#endif // !_WIN32
	ExecSql("PRAGMA journal_mode=WAL; PRAGMA synchronous=NORMAL; PRAGMA busy_timeout=5000;"
		"CREATE TABLE IF NOT EXISTS secret_chats ("
		"chat_id INTEGER PRIMARY KEY, access_hash INTEGER NOT NULL DEFAULT 0,"
		"peer_user_id INTEGER NOT NULL DEFAULT 0, is_admin INTEGER NOT NULL DEFAULT 0,"
		"state TEXT NOT NULL DEFAULT 'waiting', layer INTEGER NOT NULL DEFAULT 73,"
		"g_a_or_b BLOB, random_power BLOB, auth_key_enc BLOB,"
		"key_fingerprint INTEGER NOT NULL DEFAULT 0, ttl_seconds INTEGER NOT NULL DEFAULT 0,"
		"in_seq_no INTEGER NOT NULL DEFAULT 0, out_seq_no INTEGER NOT NULL DEFAULT 0,"
		"typing INTEGER NOT NULL DEFAULT 0, updated_at INTEGER NOT NULL DEFAULT 0,"
		"account_user_id INTEGER NOT NULL DEFAULT 0);"
		"CREATE TABLE IF NOT EXISTS secret_messages ("
		"random_id INTEGER PRIMARY KEY, chat_id INTEGER NOT NULL,"
		"from_self INTEGER NOT NULL DEFAULT 0, text_enc BLOB,"
		"reply_to_random_id INTEGER NOT NULL DEFAULT 0, date INTEGER NOT NULL DEFAULT 0,"
		"ttl_seconds INTEGER NOT NULL DEFAULT 0, expire_at INTEGER NOT NULL DEFAULT 0,"
		"is_service INTEGER NOT NULL DEFAULT 0, read_by_peer INTEGER NOT NULL DEFAULT 0,"
		"local_read INTEGER NOT NULL DEFAULT 0,"
		"media_kind TEXT NOT NULL DEFAULT '', media_path_enc BLOB,"
		"media_mime TEXT NOT NULL DEFAULT '', media_name_enc BLOB,"
		"media_size INTEGER NOT NULL DEFAULT 0);"
		"CREATE INDEX IF NOT EXISTS idx_secret_messages_chat_date ON secret_messages(chat_id,date DESC,random_id DESC);"
		"CREATE INDEX IF NOT EXISTS idx_secret_messages_expire ON secret_messages(expire_at) WHERE expire_at>0;");
	MigrateMessagesMediaColumnsLocked();
	MigrateChatsAccountColumnLocked();
#ifndef _WIN32
	(void)::chmod(dbPath.c_str(), 0600);
	const fs::path walPath = PathFromUtf8(std::string(reinterpret_cast<const char*>(dbUtf8.data()), dbUtf8.size()) + "-wal");
	const fs::path shmPath = PathFromUtf8(std::string(reinterpret_cast<const char*>(dbUtf8.data()), dbUtf8.size()) + "-shm");
	if (fs::exists(walPath, ec)) (void)::chmod(walPath.c_str(), 0600);
	if (fs::exists(shmPath, ec)) (void)::chmod(shmPath.c_str(), 0600);
#endif // !_WIN32
	return true;
}

void StoreShutdown() { std::lock_guard<std::mutex> lock(gMu); WipeLocked(); }
void StoreSetAccountUserId(uint64_t userId) {
	gCurrentAccountUserId.store(userId, std::memory_order_release);
}
bool StoreIsOpen() { std::lock_guard<std::mutex> lock(gMu); return gDb && gHasKey; }
std::string StoreMediaDirUtf8() {
	std::lock_guard<std::mutex> lock(gMu);
	if (gMediaDir.empty()) return {};
	const std::u8string u8 = gMediaDir.u8string();
	return std::string(reinterpret_cast<const char*>(u8.data()), u8.size());
}

bool UpsertChat(const SecretChatRecord &c) {
	std::lock_guard<std::mutex> lock(gMu);
	if (!gDb || !gHasKey) return false;
	const uint64_t acctId = ResolveAcctId(c.accountUserId);
	if (acctId == 0) return false;
	const auto rp = c.randomPower.empty() ? std::vector<uint8_t>{} : EncryptLocal(gKey, reinterpret_cast<const uint8_t*>(c.randomPower.data()), c.randomPower.size());
	const auto ak = !c.hasAuthKey ? std::vector<uint8_t>{} : EncryptLocal(gKey, reinterpret_cast<const uint8_t*>(c.authKey.data()), c.authKey.size());
	sqlite3_stmt *st = nullptr;
	const char *sql =
		"INSERT INTO secret_chats(chat_id,access_hash,peer_user_id,is_admin,state,layer,"
		"g_a_or_b,random_power,auth_key_enc,key_fingerprint,ttl_seconds,in_seq_no,out_seq_no,typing,updated_at,account_user_id) "
		"VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?) ON CONFLICT(chat_id) DO UPDATE SET "
		"access_hash=excluded.access_hash,peer_user_id=excluded.peer_user_id,is_admin=excluded.is_admin,"
		"state=excluded.state,layer=excluded.layer,g_a_or_b=excluded.g_a_or_b,random_power=excluded.random_power,"
		"auth_key_enc=excluded.auth_key_enc,key_fingerprint=excluded.key_fingerprint,ttl_seconds=excluded.ttl_seconds,"
		"in_seq_no=excluded.in_seq_no,out_seq_no=excluded.out_seq_no,typing=excluded.typing,updated_at=excluded.updated_at,"
		"account_user_id=excluded.account_user_id "
		"WHERE secret_chats.account_user_id=excluded.account_user_id OR secret_chats.account_user_id=0;";
	if (sqlite3_prepare_v2(gDb, sql, -1, &st, nullptr) != SQLITE_OK) return false;
	sqlite3_bind_int(st, 1, c.chatId); sqlite3_bind_int64(st, 2, c.accessHash);
	sqlite3_bind_int64(st, 3, int64_t(c.peerUserId)); sqlite3_bind_int(st, 4, c.isAdmin ? 1 : 0);
	sqlite3_bind_text(st, 5, c.state.c_str(), -1, SQLITE_TRANSIENT); sqlite3_bind_int(st, 6, c.layer);
	BindBlob(st, 7, c.gAOrB.data(), c.gAOrB.size()); BindBlob(st, 8, rp.data(), rp.size()); BindBlob(st, 9, ak.data(), ak.size());
	sqlite3_bind_int64(st, 10, c.keyFingerprint); sqlite3_bind_int(st, 11, c.ttlSeconds);
	sqlite3_bind_int(st, 12, c.inSeqNo); sqlite3_bind_int(st, 13, c.outSeqNo);
	sqlite3_bind_int64(st, 14, c.typing); sqlite3_bind_int64(st, 15, c.updatedAt);
	sqlite3_bind_int64(st, 16, int64_t(acctId));
	const bool ok = sqlite3_step(st) == SQLITE_DONE && sqlite3_changes(gDb) > 0; sqlite3_finalize(st); return ok;
}

std::optional<SecretChatRecord> GetChat(int32_t chatId, uint64_t accountUserId) {
	std::lock_guard<std::mutex> lock(gMu); if (!gDb || !gHasKey) return std::nullopt;
	const uint64_t acctId = ResolveAcctId(accountUserId);
	if (acctId == 0) return std::nullopt;
	sqlite3_stmt *st = nullptr;
	const std::string sql = std::string("SELECT ") + kChatCols
		+ " FROM secret_chats WHERE chat_id=? AND account_user_id=? LIMIT 1;";
	if (sqlite3_prepare_v2(gDb, sql.c_str(), -1, &st, nullptr) != SQLITE_OK) return std::nullopt;
	sqlite3_bind_int(st, 1, chatId);
	sqlite3_bind_int64(st, 2, int64_t(acctId));
	std::optional<SecretChatRecord> res; if (sqlite3_step(st) == SQLITE_ROW) res = ReadChat(st);
	sqlite3_finalize(st); return res;
}

std::vector<SecretChatRecord> ListChats(uint64_t accountUserId) {
	std::lock_guard<std::mutex> lock(gMu); std::vector<SecretChatRecord> out; if (!gDb || !gHasKey) return out;
	const uint64_t acctId = ResolveAcctId(accountUserId);
	if (acctId == 0) return out;
	sqlite3_stmt *st = nullptr;
	const std::string sql = std::string("SELECT ") + kChatCols
		+ " FROM secret_chats WHERE account_user_id=? ORDER BY updated_at DESC,chat_id DESC;";
	if (sqlite3_prepare_v2(gDb, sql.c_str(), -1, &st, nullptr) != SQLITE_OK) return out;
	sqlite3_bind_int64(st, 1, int64_t(acctId));
	while (sqlite3_step(st) == SQLITE_ROW) out.push_back(ReadChat(st));
	sqlite3_finalize(st); return out;
}

std::optional<int32_t> ReserveOutSeqNo(int32_t chatId, uint64_t accountUserId) {
	std::lock_guard<std::mutex> lock(gMu);
	if (!gDb || !gHasKey) return std::nullopt;
	const uint64_t acctId = ResolveAcctId(accountUserId);
	if (acctId == 0) return std::nullopt;
	sqlite3_stmt *sel = nullptr;
	if (sqlite3_prepare_v2(
			gDb,
			"SELECT out_seq_no FROM secret_chats WHERE chat_id=? AND account_user_id=? LIMIT 1;",
			-1, &sel, nullptr) != SQLITE_OK) {
		return std::nullopt;
	}
	sqlite3_bind_int(sel, 1, chatId);
	sqlite3_bind_int64(sel, 2, int64_t(acctId));
	if (sqlite3_step(sel) != SQLITE_ROW) {
		sqlite3_finalize(sel);
		return std::nullopt;
	}
	const int32_t reserved = sqlite3_column_int(sel, 0);
	sqlite3_finalize(sel);

	sqlite3_stmt *upd = nullptr;
	if (sqlite3_prepare_v2(
			gDb,
			"UPDATE secret_chats SET out_seq_no=? WHERE chat_id=? AND account_user_id=?;",
			-1, &upd, nullptr) != SQLITE_OK) {
		return std::nullopt;
	}
	sqlite3_bind_int(upd, 1, reserved + 1);
	sqlite3_bind_int(upd, 2, chatId);
	sqlite3_bind_int64(upd, 3, int64_t(acctId));
	const bool ok = sqlite3_step(upd) == SQLITE_DONE && sqlite3_changes(gDb) > 0;
	sqlite3_finalize(upd);
	return ok ? std::optional<int32_t>(reserved) : std::nullopt;
}

bool UpdateChatTyping(int32_t chatId, int64_t typingUntilUnix, uint64_t accountUserId) {
	std::lock_guard<std::mutex> lock(gMu);
	if (!gDb) return false;
	const uint64_t acctId = ResolveAcctId(accountUserId);
	if (acctId == 0) return false;
	sqlite3_stmt *st = nullptr;
	if (sqlite3_prepare_v2(
			gDb,
			"UPDATE secret_chats SET typing=? WHERE chat_id=? AND account_user_id=?;",
			-1, &st, nullptr) != SQLITE_OK) return false;
	sqlite3_bind_int64(st, 1, typingUntilUnix);
	sqlite3_bind_int(st, 2, chatId);
	sqlite3_bind_int64(st, 3, int64_t(acctId));
	const bool ok = sqlite3_step(st) == SQLITE_DONE;
	sqlite3_finalize(st);
	return ok;
}

bool DiscardChat(int32_t chatId, bool deleteHistory, int64_t nowUnix, uint64_t accountUserId) {
	std::lock_guard<std::mutex> lock(gMu);
	if (!gDb) return false;
	const uint64_t acctId = ResolveAcctId(accountUserId);
	if (acctId == 0) return false;
	sqlite3_stmt *st = nullptr;
	if (sqlite3_prepare_v2(
			gDb,
			"UPDATE secret_chats SET state='discarded',random_power=NULL,auth_key_enc=NULL,typing=0,updated_at=? "
			"WHERE chat_id=? AND account_user_id=?;",
			-1, &st, nullptr) != SQLITE_OK) return false;
	sqlite3_bind_int64(st, 1, nowUnix);
	sqlite3_bind_int(st, 2, chatId);
	sqlite3_bind_int64(st, 3, int64_t(acctId));
	const bool ok = sqlite3_step(st) == SQLITE_DONE && sqlite3_changes(gDb) > 0;
	sqlite3_finalize(st);
	if (ok && deleteHistory) {
		RemoveMediaForQueryLocked("SELECT media_path_enc FROM secret_messages WHERE chat_id=? AND media_path_enc IS NOT NULL;", chatId);
		(void)ExecIntStmt("DELETE FROM secret_messages WHERE chat_id=?;", chatId);
	}
	return ok;
}

bool InsertMessage(const SecretMessageRecord &m) {
	std::lock_guard<std::mutex> lock(gMu); if (!gDb || !gHasKey) return false;
	const auto enc = EncryptLocal(gKey, reinterpret_cast<const uint8_t*>(m.text.data()), m.text.size());
	const auto pathEnc = m.mediaPath.empty() ? std::vector<uint8_t>{}
		: EncryptLocal(gKey, reinterpret_cast<const uint8_t*>(m.mediaPath.data()), m.mediaPath.size());
	const auto nameEnc = m.mediaName.empty() ? std::vector<uint8_t>{}
		: EncryptLocal(gKey, reinterpret_cast<const uint8_t*>(m.mediaName.data()), m.mediaName.size());
	sqlite3_stmt *st = nullptr;
	const char *sql =
		"INSERT OR IGNORE INTO secret_messages("
		"random_id,chat_id,from_self,text_enc,reply_to_random_id,date,ttl_seconds,expire_at,"
		"is_service,read_by_peer,local_read,media_kind,media_path_enc,media_mime,media_name_enc,media_size"
		") VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?);";
	if (sqlite3_prepare_v2(gDb, sql, -1, &st, nullptr) != SQLITE_OK) return false;
	sqlite3_bind_int64(st, 1, m.randomId); sqlite3_bind_int(st, 2, m.chatId); sqlite3_bind_int(st, 3, m.fromSelf ? 1 : 0);
	BindBlob(st, 4, enc.data(), enc.size()); sqlite3_bind_int64(st, 5, m.replyToRandomId);
	sqlite3_bind_int(st, 6, m.date); sqlite3_bind_int(st, 7, m.ttlSeconds); sqlite3_bind_int64(st, 8, m.expireAt);
	sqlite3_bind_int(st, 9, m.isService ? 1 : 0); sqlite3_bind_int(st, 10, m.readByPeer ? 1 : 0); sqlite3_bind_int(st, 11, m.localRead ? 1 : 0);
	sqlite3_bind_text(st, 12, m.mediaKind.c_str(), -1, SQLITE_TRANSIENT);
	BindBlob(st, 13, pathEnc.data(), pathEnc.size());
	sqlite3_bind_text(st, 14, m.mediaMime.c_str(), -1, SQLITE_TRANSIENT);
	BindBlob(st, 15, nameEnc.data(), nameEnc.size());
	sqlite3_bind_int64(st, 16, m.mediaSize);
	const bool ok = sqlite3_step(st) == SQLITE_DONE; sqlite3_finalize(st); return ok;
}

bool UpdateMessageMedia(
		int32_t chatId, int64_t randomId, const std::string &mediaKind,
		const std::string &mediaPath, const std::string &mediaMime,
		const std::string &mediaName, int64_t mediaSize,
		const std::optional<std::string> &textOverride,
		uint64_t accountUserId) {
	std::lock_guard<std::mutex> lock(gMu);
	if (!gDb || !gHasKey) return false;
	const uint64_t acctId = ResolveAcctId(accountUserId);
	if (acctId == 0) return false;
	const auto pathEnc = mediaPath.empty() ? std::vector<uint8_t>{}
		: EncryptLocal(gKey, reinterpret_cast<const uint8_t*>(mediaPath.data()), mediaPath.size());
	const auto nameEnc = mediaName.empty() ? std::vector<uint8_t>{}
		: EncryptLocal(gKey, reinterpret_cast<const uint8_t*>(mediaName.data()), mediaName.size());
	const char *sql = textOverride.has_value()
		? "UPDATE secret_messages SET media_kind=?,media_path_enc=?,media_mime=?,media_name_enc=?,media_size=?,text_enc=? "
			"WHERE chat_id=? AND random_id=? AND EXISTS (SELECT 1 FROM secret_chats c WHERE c.chat_id=secret_messages.chat_id AND c.account_user_id=?);"
		: "UPDATE secret_messages SET media_kind=?,media_path_enc=?,media_mime=?,media_name_enc=?,media_size=? "
			"WHERE chat_id=? AND random_id=? AND EXISTS (SELECT 1 FROM secret_chats c WHERE c.chat_id=secret_messages.chat_id AND c.account_user_id=?);";
	sqlite3_stmt *st = nullptr;
	if (sqlite3_prepare_v2(gDb, sql, -1, &st, nullptr) != SQLITE_OK) return false;
	sqlite3_bind_text(st, 1, mediaKind.c_str(), -1, SQLITE_TRANSIENT);
	BindBlob(st, 2, pathEnc.data(), pathEnc.size());
	sqlite3_bind_text(st, 3, mediaMime.c_str(), -1, SQLITE_TRANSIENT);
	BindBlob(st, 4, nameEnc.data(), nameEnc.size());
	sqlite3_bind_int64(st, 5, mediaSize);
	if (textOverride.has_value()) {
		const auto enc = EncryptLocal(gKey, reinterpret_cast<const uint8_t*>(textOverride->data()), textOverride->size());
		BindBlob(st, 6, enc.data(), enc.size());
		sqlite3_bind_int(st, 7, chatId);
		sqlite3_bind_int64(st, 8, randomId);
		sqlite3_bind_int64(st, 9, int64_t(acctId));
	} else {
		sqlite3_bind_int(st, 6, chatId);
		sqlite3_bind_int64(st, 7, randomId);
		sqlite3_bind_int64(st, 8, int64_t(acctId));
	}
	const bool ok = sqlite3_step(st) == SQLITE_DONE && sqlite3_changes(gDb) > 0;
	sqlite3_finalize(st);
	return ok;
}

std::vector<SecretMessageRecord> ListMessages(
		int32_t chatId, int32_t beforeDate, int64_t beforeRandomId, int limit, bool *outHasMore,
		uint64_t accountUserId) {
	std::lock_guard<std::mutex> lock(gMu); std::vector<SecretMessageRecord> out;
	if (outHasMore) *outHasMore = false;
	if (!gDb || !gHasKey) return out;
	const uint64_t acctId = ResolveAcctId(accountUserId);
	if (acctId == 0) return out;
	const int lim = std::clamp(limit, 1, 200); const bool hasCur = beforeDate > 0;
	const std::string sql = std::string("SELECT ") + kMsgCols
		+ " FROM secret_messages WHERE chat_id=? "
		+ "AND EXISTS (SELECT 1 FROM secret_chats c WHERE c.chat_id=secret_messages.chat_id AND c.account_user_id=?) "
		+ (hasCur ? "AND (date<? OR (date=? AND random_id<?)) " : "")
		+ "ORDER BY date DESC,random_id DESC LIMIT ?;";
	sqlite3_stmt *st = nullptr;
	if (sqlite3_prepare_v2(gDb, sql.c_str(), -1, &st, nullptr) != SQLITE_OK) return out;
	sqlite3_bind_int(st, 1, chatId);
	sqlite3_bind_int64(st, 2, int64_t(acctId));
	if (hasCur) { sqlite3_bind_int(st, 3, beforeDate); sqlite3_bind_int(st, 4, beforeDate); sqlite3_bind_int64(st, 5, beforeRandomId); sqlite3_bind_int(st, 6, lim + 1); }
	else sqlite3_bind_int(st, 3, lim + 1);
	while (sqlite3_step(st) == SQLITE_ROW) out.push_back(ReadMsg(st));
	sqlite3_finalize(st);
	if (int(out.size()) > lim) { out.resize(size_t(lim)); if (outHasMore) *outHasMore = true; }
	std::reverse(out.begin(), out.end()); return out;
}

bool DeleteMessages(int32_t chatId, const std::vector<int64_t> &randomIds, uint64_t accountUserId) {
	std::lock_guard<std::mutex> lock(gMu); if (!gDb || randomIds.empty()) return false;
	const uint64_t acctId = ResolveAcctId(accountUserId);
	if (acctId == 0) return false;
	sqlite3_stmt *st = nullptr;
	const char *sql =
		"DELETE FROM secret_messages WHERE chat_id=? AND random_id=? "
		"AND EXISTS (SELECT 1 FROM secret_chats c WHERE c.chat_id=secret_messages.chat_id AND c.account_user_id=?);";
	if (sqlite3_prepare_v2(gDb, sql, -1, &st, nullptr) != SQLITE_OK) return false;
	for (const auto rid : randomIds) {
		if (!gMediaDir.empty()) {
			sqlite3_stmt *sel = nullptr;
			if (sqlite3_prepare_v2(
					gDb,
					"SELECT media_path_enc FROM secret_messages WHERE chat_id=? AND random_id=? AND media_path_enc IS NOT NULL "
					"AND EXISTS (SELECT 1 FROM secret_chats c WHERE c.chat_id=secret_messages.chat_id AND c.account_user_id=?);",
					-1, &sel, nullptr) == SQLITE_OK) {
				sqlite3_bind_int(sel, 1, chatId);
				sqlite3_bind_int64(sel, 2, rid);
				sqlite3_bind_int64(sel, 3, int64_t(acctId));
				std::vector<std::string> paths;
				while (sqlite3_step(sel) == SQLITE_ROW) {
					if (auto pb = DecryptCol(sel, 0)) {
						paths.emplace_back(reinterpret_cast<const char*>(pb->data()), pb->size());
						OPENSSL_cleanse(pb->data(), pb->size());
					}
				}
				sqlite3_finalize(sel);
				for (const auto &p : paths) RemoveCachedMediaFileLocked(p);
			}
		}
		sqlite3_reset(st);
		sqlite3_bind_int(st, 1, chatId);
		sqlite3_bind_int64(st, 2, rid);
		sqlite3_bind_int64(st, 3, int64_t(acctId));
		(void)sqlite3_step(st);
	}
	sqlite3_finalize(st); return true;
}

bool FlushChatMessages(int32_t chatId, uint64_t accountUserId) {
	std::lock_guard<std::mutex> lock(gMu);
	if (!gDb) return false;
	const uint64_t acctId = ResolveAcctId(accountUserId);
	if (acctId == 0) return false;
	if (!gMediaDir.empty()) {
		sqlite3_stmt *sel = nullptr;
		if (sqlite3_prepare_v2(
				gDb,
				"SELECT media_path_enc FROM secret_messages WHERE chat_id=? AND media_path_enc IS NOT NULL "
				"AND EXISTS (SELECT 1 FROM secret_chats c WHERE c.chat_id=secret_messages.chat_id AND c.account_user_id=?);",
				-1, &sel, nullptr) == SQLITE_OK) {
			sqlite3_bind_int(sel, 1, chatId);
			sqlite3_bind_int64(sel, 2, int64_t(acctId));
			std::vector<std::string> paths;
			while (sqlite3_step(sel) == SQLITE_ROW) {
				if (auto pb = DecryptCol(sel, 0)) {
					paths.emplace_back(reinterpret_cast<const char*>(pb->data()), pb->size());
					OPENSSL_cleanse(pb->data(), pb->size());
				}
			}
			sqlite3_finalize(sel);
			for (const auto &p : paths) RemoveCachedMediaFileLocked(p);
		}
	}
	sqlite3_stmt *st = nullptr;
	if (sqlite3_prepare_v2(
			gDb,
			"DELETE FROM secret_messages WHERE chat_id=? "
			"AND EXISTS (SELECT 1 FROM secret_chats c WHERE c.chat_id=secret_messages.chat_id AND c.account_user_id=?);",
			-1, &st, nullptr) != SQLITE_OK) return false;
	sqlite3_bind_int(st, 1, chatId);
	sqlite3_bind_int64(st, 2, int64_t(acctId));
	const bool ok = sqlite3_step(st) == SQLITE_DONE;
	sqlite3_finalize(st);
	return ok;
}

bool MarkReadByPeer(int32_t chatId, int32_t maxDate, int64_t nowUnix, uint64_t accountUserId) {
	std::lock_guard<std::mutex> lock(gMu);
	if (!gDb) return false;
	const uint64_t acctId = ResolveAcctId(accountUserId);
	if (acctId == 0) return false;
	sqlite3_stmt *st = nullptr;
	if (sqlite3_prepare_v2(
			gDb,
			"UPDATE secret_messages SET read_by_peer=1,expire_at=CASE WHEN ttl_seconds>0 AND expire_at=0 THEN ?+ttl_seconds ELSE expire_at END "
			"WHERE chat_id=? AND from_self=1 AND date<=? "
			"AND EXISTS (SELECT 1 FROM secret_chats c WHERE c.chat_id=secret_messages.chat_id AND c.account_user_id=?);",
			-1, &st, nullptr) != SQLITE_OK) return false;
	sqlite3_bind_int64(st, 1, nowUnix);
	sqlite3_bind_int(st, 2, chatId);
	sqlite3_bind_int(st, 3, maxDate);
	sqlite3_bind_int64(st, 4, int64_t(acctId));
	const bool ok = sqlite3_step(st) == SQLITE_DONE;
	sqlite3_finalize(st);
	return ok;
}

bool MarkLocalRead(int32_t chatId, int32_t maxDate, int64_t nowUnix, uint64_t accountUserId) {
	std::lock_guard<std::mutex> lock(gMu);
	if (!gDb) return false;
	const uint64_t acctId = ResolveAcctId(accountUserId);
	if (acctId == 0) return false;
	sqlite3_stmt *st = nullptr;
	if (sqlite3_prepare_v2(
			gDb,
			"UPDATE secret_messages SET local_read=1,expire_at=CASE WHEN ttl_seconds>0 AND expire_at=0 THEN ?+ttl_seconds ELSE expire_at END "
			"WHERE chat_id=? AND from_self=0 AND date<=? "
			"AND EXISTS (SELECT 1 FROM secret_chats c WHERE c.chat_id=secret_messages.chat_id AND c.account_user_id=?);",
			-1, &st, nullptr) != SQLITE_OK) return false;
	sqlite3_bind_int64(st, 1, nowUnix);
	sqlite3_bind_int(st, 2, chatId);
	sqlite3_bind_int(st, 3, maxDate);
	sqlite3_bind_int64(st, 4, int64_t(acctId));
	const bool ok = sqlite3_step(st) == SQLITE_DONE;
	sqlite3_finalize(st);
	return ok;
}

int32_t GetMaxIncomingDate(int32_t chatId, uint64_t accountUserId) {
	std::lock_guard<std::mutex> lock(gMu);
	if (!gDb) return 0;
	const uint64_t acctId = ResolveAcctId(accountUserId);
	if (acctId == 0) return 0;
	sqlite3_stmt *st = nullptr;
	if (sqlite3_prepare_v2(
			gDb,
			"SELECT COALESCE(MAX(date),0) FROM secret_messages WHERE chat_id=? AND from_self=0 "
			"AND EXISTS (SELECT 1 FROM secret_chats c WHERE c.chat_id=secret_messages.chat_id AND c.account_user_id=?);",
			-1, &st, nullptr) != SQLITE_OK) return 0;
	sqlite3_bind_int(st, 1, chatId);
	sqlite3_bind_int64(st, 2, int64_t(acctId));
	const int32_t v = (sqlite3_step(st) == SQLITE_ROW) ? sqlite3_column_int(st, 0) : 0;
	sqlite3_finalize(st);
	return v;
}

int64_t NextExpireAt(uint64_t accountUserId) {
	std::lock_guard<std::mutex> lock(gMu);
	if (!gDb) return 0;
	const uint64_t acctId = ResolveAcctId(accountUserId);
	if (acctId == 0) return 0;
	sqlite3_stmt *st = nullptr;
	if (sqlite3_prepare_v2(
			gDb,
			"SELECT COALESCE(MIN(m.expire_at),0) FROM secret_messages m "
			"JOIN secret_chats c ON c.chat_id=m.chat_id "
			"WHERE m.expire_at>0 AND c.account_user_id=?;",
			-1, &st, nullptr) != SQLITE_OK) return 0;
	sqlite3_bind_int64(st, 1, int64_t(acctId));
	const int64_t v = (sqlite3_step(st) == SQLITE_ROW) ? sqlite3_column_int64(st, 0) : 0;
	sqlite3_finalize(st);
	return v;
}

ExpiredBatch PurgeExpiredMessages(int64_t nowUnix, uint64_t accountUserId) {
	std::lock_guard<std::mutex> lock(gMu);
	ExpiredBatch batch;
	if (!gDb) return batch;
	const uint64_t acctId = ResolveAcctId(accountUserId);
	if (acctId == 0) return batch;
	sqlite3_stmt *sel = nullptr;
	if (sqlite3_prepare_v2(
			gDb,
			"SELECT m.chat_id,m.random_id,m.media_path_enc FROM secret_messages m "
			"JOIN secret_chats c ON c.chat_id=m.chat_id "
			"WHERE m.expire_at>0 AND m.expire_at<=? AND c.account_user_id=?;",
			-1, &sel, nullptr) != SQLITE_OK) return batch;
	sqlite3_bind_int64(sel, 1, nowUnix);
	sqlite3_bind_int64(sel, 2, int64_t(acctId));
	std::unordered_set<int32_t> seen;
	std::vector<std::string> mediaToRemove;
	while (sqlite3_step(sel) == SQLITE_ROW) {
		const int32_t cid = sqlite3_column_int(sel, 0);
		batch.removed.emplace_back(cid, sqlite3_column_int64(sel, 1));
		if (auto pb = DecryptCol(sel, 2)) {
			mediaToRemove.emplace_back(reinterpret_cast<const char*>(pb->data()), pb->size());
			OPENSSL_cleanse(pb->data(), pb->size());
		}
		if (seen.insert(cid).second) batch.affectedChatIds.push_back(cid);
	}
	sqlite3_finalize(sel);
	for (const auto &p : mediaToRemove) RemoveCachedMediaFileLocked(p);
	if (!batch.removed.empty()) {
		sqlite3_stmt *del = nullptr;
		if (sqlite3_prepare_v2(
				gDb,
				"DELETE FROM secret_messages WHERE expire_at>0 AND expire_at<=? "
				"AND EXISTS (SELECT 1 FROM secret_chats c WHERE c.chat_id=secret_messages.chat_id AND c.account_user_id=?);",
				-1, &del, nullptr) == SQLITE_OK) {
			sqlite3_bind_int64(del, 1, nowUnix);
			sqlite3_bind_int64(del, 2, int64_t(acctId));
			(void)sqlite3_step(del);
			sqlite3_finalize(del);
		}
	}
	return batch;
}

} // namespace FlutterBridge::SecretChats
