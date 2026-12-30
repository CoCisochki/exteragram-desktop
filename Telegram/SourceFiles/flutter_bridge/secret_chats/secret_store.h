#pragma once

#include "base/bytes.h"
#include "mtproto/mtproto_auth_key.h"

#include <cstdint>
#include <optional>
#include <string>
#include <vector>

namespace FlutterBridge::SecretChats {

struct SecretChatRecord {
	int32_t chatId = 0;
	int64_t accessHash = 0;
	uint64_t peerUserId = 0;
	bool isAdmin = false;
	std::string state; // waiting | requested | ready | discarded
	int32_t layer = 73;
	bytes::vector gAOrB; // Stores g_a for both roles once available.
	bytes::vector randomPower;
	bool hasAuthKey = false;
	MTP::AuthKey::Data authKey{};
	int64_t keyFingerprint = 0;
	int32_t ttlSeconds = 0;
	int32_t inSeqNo = 0;
	int32_t outSeqNo = 0;
	int64_t typing = 0;
	int64_t updatedAt = 0;
	uint64_t accountUserId = 0;
};

struct SecretMessageRecord {
	int64_t randomId = 0;
	int32_t chatId = 0;
	bool fromSelf = false;
	std::string text;
	int64_t replyToRandomId = 0;
	int32_t date = 0;
	int32_t ttlSeconds = 0;
	int64_t expireAt = 0;
	bool isService = false;
	bool readByPeer = false;
	bool localRead = false;
	std::string mediaKind; // "" | "photo" | "file"
	std::string mediaPath; // local decrypted cache path
	std::string mediaMime;
	std::string mediaName;
	int64_t mediaSize = 0;
};

struct ExpiredBatch {
	std::vector<int32_t> affectedChatIds;
	std::vector<std::pair<int32_t, int64_t>> removed;
};

bool StoreInit(const std::string &workDirUtf8);
void StoreShutdown();
void StoreSetAccountUserId(uint64_t userId);
[[nodiscard]] bool StoreIsOpen();
[[nodiscard]] std::string StoreMediaDirUtf8();

bool UpsertChat(const SecretChatRecord &chat);
[[nodiscard]] std::optional<SecretChatRecord> GetChat(int32_t chatId, uint64_t accountUserId = 0);
[[nodiscard]] std::vector<SecretChatRecord> ListChats(uint64_t accountUserId = 0);
[[nodiscard]] std::optional<int32_t> ReserveOutSeqNo(int32_t chatId, uint64_t accountUserId = 0);
bool UpdateChatTyping(int32_t chatId, int64_t typingUntilUnix, uint64_t accountUserId = 0);
bool DiscardChat(int32_t chatId, bool deleteHistory, int64_t nowUnix, uint64_t accountUserId = 0);

bool InsertMessage(const SecretMessageRecord &msg);
bool UpdateMessageMedia(
	int32_t chatId,
	int64_t randomId,
	const std::string &mediaKind,
	const std::string &mediaPath,
	const std::string &mediaMime,
	const std::string &mediaName,
	int64_t mediaSize,
	const std::optional<std::string> &textOverride = std::nullopt,
	uint64_t accountUserId = 0);
[[nodiscard]] std::vector<SecretMessageRecord> ListMessages(
	int32_t chatId,
	int32_t beforeDate,
	int64_t beforeRandomId,
	int limit,
	bool *outHasMore = nullptr,
	uint64_t accountUserId = 0);
bool DeleteMessages(int32_t chatId, const std::vector<int64_t> &randomIds, uint64_t accountUserId = 0);
bool FlushChatMessages(int32_t chatId, uint64_t accountUserId = 0);
bool MarkReadByPeer(int32_t chatId, int32_t maxDate, int64_t nowUnix, uint64_t accountUserId = 0);
bool MarkLocalRead(int32_t chatId, int32_t maxDate, int64_t nowUnix, uint64_t accountUserId = 0);
[[nodiscard]] int32_t GetMaxIncomingDate(int32_t chatId, uint64_t accountUserId = 0);
[[nodiscard]] int64_t NextExpireAt(uint64_t accountUserId = 0);
[[nodiscard]] ExpiredBatch PurgeExpiredMessages(int64_t nowUnix, uint64_t accountUserId = 0);

} // namespace FlutterBridge::SecretChats
