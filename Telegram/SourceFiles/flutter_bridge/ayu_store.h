#pragma once

#include <cstdint>
#include <optional>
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
	bool dontReadStories = true;
	bool dontIncrementViews = true;
	bool streamerMode = false;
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

struct AyuBrowserRow {
	int64_t dialogId = 0;
	int64_t messageId = 0;
	int64_t fromId = 0;
	int64_t date = 0;
	int64_t eventTime = 0;
	std::string kind; // "deleted" | "edited"
	std::string fromName;
	std::string text;
	std::string mediaType;
	std::string mediaLabel;
	std::string mediaHash;
	std::string mimeType;
	std::string localPath;
};

struct AyuPeerOverride {
	uint64_t accountUserId = 0;
	uint64_t peerId = 0;
	bool hidden = false;
	std::string customTitle;
};

struct AyuRegexFilter {
	int64_t id = 0;
	uint64_t accountUserId = 0;
	uint64_t peerId = 0;
	std::string pattern;
	bool caseInsensitive = true;
	bool isShadowBanUser = false;
	uint64_t targetUserId = 0;
	bool enabled = true;
};

struct AyuOnlineHistoryEntry {
	int64_t id = 0;
	uint64_t accountUserId = 0;
	uint64_t peerId = 0;
	std::string peerName;
	bool online = false;
	int64_t ts = 0;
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
bool AyuShouldSuppressStoryRead();
bool AyuShouldSuppressViews();

bool AyuIsStreamerMode();
void AyuSetStreamerMode(bool enabled);

int AyuDownloadBoostLevel();
void AyuSetDownloadBoostLevel(int level);

void AyuGrantOneShotRead(uint64_t peerIdRaw, uint64_t accountUserId = 0);
bool AyuHasOneShotRead(uint64_t peerIdRaw, uint64_t accountUserId = 0);
bool AyuConsumeOneShotRead(uint64_t peerIdRaw, uint64_t accountUserId = 0);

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
	const std::string &prevMediaLabel,
	uint64_t accountUserId = 0);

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
bool AyuVacuum();
bool AyuExportDb(const std::string &destPathUtf8, std::string *errorOut);

std::vector<AyuBrowserRow> AyuBrowseHistory(
	const std::string &kind,
	int64_t dialogIdFilter,
	const std::string &searchQuery,
	int limit,
	int offset);
bool AyuExportArchive(
	const std::string &outPath,
	const std::string &format,
	int64_t dialogIdFilter,
	int *outCount,
	std::string *outError);

void AyuSetPeerOverride(
	uint64_t accountUserId,
	uint64_t peerId,
	bool hidden,
	const std::string &customTitle);
void AyuClearPeerOverride(uint64_t accountUserId, uint64_t peerId);
std::vector<AyuPeerOverride> AyuListPeerOverrides(uint64_t accountUserId);
bool AyuIsPeerHidden(uint64_t accountUserId, uint64_t peerId);
std::string AyuGetPeerCustomTitle(uint64_t accountUserId, uint64_t peerId);

std::string AyuGetKvSetting(const std::string &key);
void AyuSetKvSetting(const std::string &key, const std::string &value);

bool AyuIsSpyEnabled();
void AyuSetSpyEnabled(bool enabled);
void AyuRecordOnlineHistory(
	uint64_t accountUserId,
	uint64_t peerId,
	const std::string &peerName,
	bool online,
	int64_t ts);
std::vector<AyuOnlineHistoryEntry> AyuLoadSpyLog(
	uint64_t accountUserId,
	uint64_t peerId = 0,
	int32_t limit = 200);
void AyuClearSpyLog(uint64_t accountUserId, uint64_t peerId = 0);

std::vector<AyuRegexFilter> AyuListRegexFilters(uint64_t accountUserId);
int64_t AyuAddRegexFilter(const AyuRegexFilter &filter);
bool AyuDeleteRegexFilter(int64_t id);
bool AyuToggleRegexFilter(
	int64_t id,
	std::optional<bool> enabledOpt = std::nullopt);

} // namespace FlutterBridge
