#pragma once

#include <cstdint>
#include <string>
#include <unordered_map>
#include <vector>

namespace FlutterBridge {

struct AyuSettings {
	bool saveDeletedMessages = true;
	bool saveDeletedMedia = true;
	bool mediaCacheAuto = true;
	bool mediaCacheAutoGroups = true;
	int32_t mediaQuotaMb = 2048;
	bool saveEditHistory = true;

	bool ghostEnabled = false;
	bool dontReadMessages = true;
	bool readOnSendReply = false;
	bool dontSendTyping = true;
	bool dontSendOnline = true;
	bool offlineAfterSend = true;
};

struct AyuDeletedMessage {
	uint64_t accountUserId = 0;
	uint64_t peerId = 0;
	int64_t msgId = 0;
	int64_t topicId = 0;
	int64_t replyToMsgId = 0;
	int64_t groupedId = 0;
	std::string fwdFromName;
	uint64_t fromId = 0;
	std::string fromName;
	int32_t fromColorIndex = 0;
	int64_t date = 0;
	int64_t deletedAt = 0;
	bool isOut = false;
	std::string text;
	std::string entitiesJson;
	std::string mediaType;
	std::string mediaLabel;
	std::string mediaBlobPath;
};

struct AyuEditHistoryItem {
	int64_t editedAt = 0;
	std::string prevText;
	std::string prevMediaLabel;
};

struct AyuStats {
	int64_t deletedCount = 0;
	int64_t editCount = 0;
	double mediaCacheMb = 0.0;
};

void AyuInit(const std::string &workDirUtf8);
void AyuShutdown();
void AyuUpdateCurrentUserId(uint64_t userId);

void AyuUpdateSettings(const AyuSettings &settings);
AyuSettings AyuGetSettings();

bool AyuShouldSaveDeletedMessages();
bool AyuShouldSaveDeletedMedia();
bool AyuShouldAutoCacheMedia();
bool AyuShouldAutoCacheGroups();
bool AyuShouldSaveEditHistory();

bool AyuShouldSuppressRead();
bool AyuShouldReadOnSendReply();
bool AyuShouldSuppressTyping();
bool AyuShouldSuppressOnline();
bool AyuShouldGoOfflineAfterSend();

void AyuGrantOneShotRead(uint64_t peerIdRaw);
bool AyuHasOneShotRead(uint64_t peerIdRaw);
bool AyuConsumeOneShotRead(uint64_t peerIdRaw);

std::string AyuArchiveMediaFile(
	int64_t docOrPhotoId,
	const std::string &sourcePathUtf8,
	const std::string &extHint);
std::string AyuArchiveMediaBytes(
	int64_t docOrPhotoId,
	const uint8_t *bytes,
	size_t size,
	const std::string &extHint);

void AyuRecordDeletedMessage(const AyuDeletedMessage &msg);
void AyuRecordPreEdit(
	uint64_t peerId,
	int64_t msgId,
	int64_t editedAt,
	const std::string &prevText,
	const std::string &prevMediaLabel);

std::vector<AyuDeletedMessage> AyuLoadDeletedInRange(
	uint64_t peerId,
	int64_t minMsgId,
	int64_t maxMsgId,
	int64_t topicId = 0);
int32_t AyuCountEditHistory(uint64_t peerId, int64_t msgId);
std::unordered_map<int64_t, int32_t> AyuCountEditHistoryMap(
	uint64_t peerId,
	int64_t minMsgId,
	int64_t maxMsgId);
std::vector<AyuEditHistoryItem> AyuLoadEditHistory(
	uint64_t peerId,
	int64_t msgId);
std::string AyuDownloadCacheDir();

AyuStats AyuGetStats();
void AyuClearMediaCache();

} // namespace FlutterBridge
