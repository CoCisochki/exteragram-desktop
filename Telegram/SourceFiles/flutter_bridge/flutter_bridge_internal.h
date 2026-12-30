#pragma once

#include <cstddef>
#include <cstdint>
#include <functional>
#include <string>

namespace FlutterBridge {

constexpr int64_t kEventPong = 1;
constexpr int64_t kEventJson = 2;
constexpr int64_t kEventMediaBytes = 3;

struct PingReply {
	uint64_t seq = 0;
	int64_t clientTsUs = 0;
	int64_t qtTsUs = 0;
	bool onMainThread = false;
	std::string qtVersion;
	std::string platformName;
};

// C++ -> Dart event emitters (implemented in flutter_bridge_api.cpp).
void PostJsonEvent(const std::string &kind, const std::string &jsonPayload);
void PostMediaBytesEvent(
	const std::string &key,
	const uint8_t *data,
	size_t size);
void ResetBridgePort();

// Dart -> Qt main thread dispatches (implemented in flutter_bridge_core.cpp).
void DispatchOnQtMain(std::function<void()> fn);
void DispatchPingOnQtMain(
	uint64_t seq,
	int64_t clientTsUs,
	std::function<void(PingReply)> onReply);
void ShutdownCoreBridge();
void ResetWalletBridgeState();
void ResetSettingsAndAuthBridgeState();
void ResetDialogsFoldersBridgeState();

void DispatchRequestInitialState();
void DispatchPortRegistered();
void DispatchSelectFolder(int32_t folderKind, int32_t filterId);
void DispatchMarkFolderRead(int32_t folderKind, int32_t filterId);
void DispatchLoadMoreDialogs();
void DispatchSetDialogSearch(std::string queryUtf8);
void DispatchOpenChat(int64_t peerIdRaw);
void DispatchOpenTelegramUrl(std::string urlUtf8);
void DispatchLoadOlderMessages(int64_t peerIdRaw);
void DispatchMarkChatRead(int64_t peerIdRaw);
void DispatchSendText(
	int64_t peerIdRaw,
	std::string textUtf8,
	int64_t replyToMsgId);
void DispatchSendTextWithEntities(
	int64_t peerIdRaw,
	std::string textUtf8,
	std::string entitiesJsonUtf8,
	int64_t replyToMsgId);
void DispatchDeleteMessage(
	int64_t peerIdRaw,
	int64_t msgId,
	bool revoke);
void DispatchRequestAvatar(int64_t peerIdRaw, int32_t sizePx);
void DispatchRequestPhoto(
	int64_t peerIdRaw,
	int64_t msgId,
	bool fullSize);
void DispatchSetCoreSetting(std::string keyUtf8, std::string valueUtf8);

// Phase 3 bridge dispatches.
void DispatchEditMessage(int64_t peerIdRaw, int64_t msgId, std::string textUtf8);
void DispatchForwardMessage(int64_t fromPeerIdRaw, int64_t msgId, int64_t toPeerIdRaw);
void DispatchPinMessage(int64_t peerIdRaw, int64_t msgId, bool unpin, bool silent);
void DispatchToggleReaction(int64_t peerIdRaw, int64_t msgId, std::string emojiUtf8);
void DispatchSetPeerMuted(int64_t peerIdRaw, bool muted);
void DispatchSendFile(
	int64_t peerIdRaw,
	std::string pathUtf8,
	std::string captionUtf8,
	bool asPhoto,
	int64_t replyToMsgId);
void DispatchRequestSticker(int64_t peerIdRaw, int64_t msgId);
void DispatchDownloadMedia(int64_t peerIdRaw, int64_t msgId);
void DispatchSaveMediaToDownloads(int64_t peerIdRaw, int64_t msgId);
void DispatchVoicePlayPause(int64_t peerIdRaw, int64_t msgId);
void DispatchVoiceSeek(int64_t peerIdRaw, int64_t msgId, double progress01);
void DispatchGlobalSearch(std::string queryUtf8);
void DispatchSearchChatMessages(
	int64_t peerIdRaw,
	std::string queryUtf8,
	int64_t offsetId);
void DispatchLoadSharedMedia(
	int64_t peerIdRaw,
	std::string mediaKindUtf8,
	int64_t offsetId);

// Phase 4 AyuGram dispatches.
void DispatchSetAyuSettings(std::string jsonUtf8);
void DispatchGetEditHistory(int64_t peerIdRaw, int64_t msgId);
void DispatchGetAyuStats();
void DispatchClearAyuMediaCache();
void DispatchMarkPeerReadExplicit(int64_t peerIdRaw);
void DispatchSendTyping(int64_t peerIdRaw);
void DispatchNotifyUserActivity();

// Stage 2 dispatches.
void DispatchLoadStickers();
void DispatchRequestDocThumb(int64_t docId);
void DispatchSendSticker(int64_t peerIdRaw, int64_t docId, int64_t replyToMsgId);
void DispatchSendGif(int64_t peerIdRaw, int64_t docId, int64_t replyToMsgId);
void DispatchSendDice(int64_t peerIdRaw, std::string emojiUtf8, int64_t replyToMsgId);
void DispatchStartMediaStream(
	std::string streamKeyUtf8,
	int64_t peerIdRaw,
	int64_t msgId,
	int64_t docId,
	int32_t targetSizePx,
	bool loop);
void DispatchStopMediaStream(std::string streamKeyUtf8);
void DispatchRequestCustomEmoji(int64_t docId, int32_t sizePx);
void DispatchSearchGifs(
	std::string queryUtf8,
	std::string offsetUtf8,
	int64_t peerIdRaw);
void DispatchSendInlineGif(
	int64_t peerIdRaw,
	std::string queryIdUtf8,
	std::string resultIdUtf8,
	int64_t replyToMsgId);
void DispatchVoiceRecordStart(int64_t peerIdRaw);
void DispatchVoiceRecordStop(int64_t peerIdRaw, int64_t replyToMsgId, bool sendNow);

// Stage 3 dispatches.
void DispatchLoadFolders();
void DispatchSaveFolder(std::string jsonUtf8);
void DispatchDeleteFolder(int32_t filterId);
void DispatchUpdateProfile(std::string jsonUtf8);
void DispatchLoadContacts();
void DispatchCreateGroup(std::string jsonUtf8);
void DispatchCreateChannel(std::string jsonUtf8);
void DispatchLoadPrivacy();
void DispatchTerminateSession(std::string hashStrUtf8);
void DispatchSetPeerBlocked(int64_t peerIdRaw, bool blocked);
void DispatchSetGlobalTtl(int32_t historyTtlSec, int32_t accountTtlDays);
void DispatchLoadProxies();
void DispatchSaveProxy(std::string jsonUtf8);
void DispatchDeleteProxy(int32_t index);
void DispatchTranslateMessage(int64_t peerIdRaw, int64_t msgId, std::string toLangUtf8);
void DispatchLoadAccounts();
void DispatchSwitchAccount(int32_t index);
void DispatchStartCall(int64_t peerIdRaw, bool video);
void DispatchCallAction(std::string actionUtf8);
void DispatchLoadStorage();
void DispatchClearStorage();
void DispatchLoadLanguages();
void DispatchSetLanguage(std::string langIdUtf8);
void DispatchLoadForumTopics(int64_t peerIdRaw);
void DispatchOpenForumTopic(int64_t peerIdRaw, int64_t topicRootId);

// Wave 2 dispatches.
void DispatchLogout();
void DispatchUploadProfilePhoto(std::string pathUtf8);
void DispatchClearProfilePhoto();
void DispatchLoadNotifications();
void DispatchSetNotificationSetting(std::string jsonUtf8);
void DispatchLoadExperimental();
void DispatchSetExperimental(std::string idUtf8, int32_t value);

// Wave 3 dispatches.
void DispatchLoadPrivacyRules();
void DispatchSetPrivacyRule(std::string jsonUtf8);
void DispatchLoadCloudPassword();
void DispatchSetCloudPassword(std::string jsonUtf8);
void DispatchConfirmCloudEmail(std::string codeUtf8);
void DispatchResendCloudEmail();
void DispatchResetCloudPassword(bool cancel);
void DispatchLoadPasscodeState();
void DispatchSetLocalPasscode(std::string oldUtf8, std::string newUtf8);
void DispatchLockPasscode();
void DispatchUnlockPasscode(std::string passcodeUtf8);
void DispatchAuthStartQr();
void DispatchAuthSendPhone(std::string phoneUtf8);
void DispatchAuthSendCode(std::string codeUtf8);
void DispatchAuthResendCode();
void DispatchAuthSendPassword(std::string passwordUtf8);
void DispatchAuthCancel();
void DispatchLoadStickerManager();
void DispatchStickerSetAction(std::string jsonUtf8);
void DispatchAddContact(std::string jsonUtf8);

// Wave 4 dispatches.
void DispatchCreateForumTopic(
	int64_t peerIdRaw,
	std::string titleUtf8,
	int32_t colorId,
	int64_t iconEmojiId);
void DispatchEditForumTopic(
	int64_t peerIdRaw,
	int64_t rootId,
	std::string jsonUtf8);
void DispatchPinForumTopic(int64_t peerIdRaw, int64_t rootId, bool pinned);
void DispatchDeleteForumTopic(int64_t peerIdRaw, int64_t rootId);
void DispatchLoadChatAdmin(int64_t peerIdRaw);
void DispatchUpdateChatAdmin(std::string jsonUtf8);
void DispatchLoadChatParticipants(
	int64_t peerIdRaw,
	std::string filterUtf8,
	std::string queryUtf8);
void DispatchCreatePoll(std::string jsonUtf8);
void DispatchVotePoll(
	int64_t peerIdRaw,
	int64_t msgId,
	std::string optionsJsonUtf8);
void DispatchClosePoll(int64_t peerIdRaw, int64_t msgId);
void DispatchReloadPoll(int64_t peerIdRaw, int64_t msgId);
void DispatchLoadScheduled(int64_t peerIdRaw);
void DispatchSendScheduledNow(int64_t peerIdRaw, int64_t remoteMsgId);
void DispatchDeleteScheduled(int64_t peerIdRaw, int64_t remoteMsgId);
void DispatchSendScheduledText(
	int64_t peerIdRaw,
	std::string textUtf8,
	int64_t scheduleDate,
	int64_t replyToMsgId);
void DispatchSaveDraft(
	int64_t peerIdRaw,
	std::string textUtf8,
	int64_t replyToMsgId,
	int64_t topicRootId);
void DispatchLoadStories(bool hidden);
void DispatchOpenPeerStories(int64_t peerIdRaw);
void DispatchMarkStoryRead(int64_t peerIdRaw, int32_t storyId);
void DispatchReactStory(
	int64_t peerIdRaw,
	int32_t storyId,
	std::string emojiUtf8);
void DispatchRequestStoryMedia(int64_t peerIdRaw, int32_t storyId);
void DispatchLoadMediaDevices();
void DispatchSetMediaDevice(std::string kindUtf8, std::string deviceIdUtf8);
void DispatchCallToggleCamera(bool enabled);
void DispatchCallSetVolume(int32_t percent);
void DispatchJoinGroupCall(int64_t peerIdRaw);
void DispatchGroupCallAction(std::string jsonUtf8);

// Wave 5 dispatches (Premium/Stars/Gifts/Boosts, tabbed global search, export, Mini Apps).
void DispatchLoadPremiumStars();
void DispatchLoadStarGifts(int64_t peerIdRaw);
void DispatchLoadStarGiftsPaged(
	uint64_t peerIdRaw,
	std::string offsetUtf8,
	int32_t collectionId,
	int32_t sortFlags);
void DispatchLoadBoosts(int64_t peerIdRaw);
void DispatchApplyBoost(int64_t peerIdRaw, std::string slotsJsonUtf8);
void DispatchGlobalSearchTabbed(
	std::string tabUtf8,
	std::string queryUtf8,
	int32_t offsetRate,
	int64_t offsetPeerIdRaw,
	int64_t offsetId);
void DispatchExportChat(
	int64_t peerIdRaw,
	std::string formatUtf8,
	int32_t limit);
void DispatchCancelExportChat();
void DispatchOpenWebApp(
	int64_t botPeerIdRaw,
	int64_t chatPeerIdRaw,
	std::string urlUtf8,
	std::string startParamUtf8,
	std::string themeParamsJsonUtf8);
void DispatchOpenMainWebApp(
	int64_t botPeerIdRaw,
	int64_t chatPeerIdRaw,
	std::string startParamUtf8,
	std::string themeParamsJsonUtf8);

// Wave 7 dispatches.
void DispatchJumpToMessage(int64_t peerIdRaw, int64_t msgId);
void DispatchLoadNewerMessages(int64_t peerIdRaw);
void DispatchLoadPinnedMessages(int64_t peerIdRaw);
void DispatchPinDialog(int64_t peerIdRaw, bool pinned);
void DispatchArchiveDialog(int64_t peerIdRaw, bool archived);
void DispatchMarkDialogUnread(int64_t peerIdRaw, bool unread);
void DispatchClearChatHistory(int64_t peerIdRaw, bool revoke);
void DispatchDeleteOrLeaveChat(int64_t peerIdRaw, bool revoke);
void DispatchJoinPeer(int64_t peerIdRaw);
void DispatchResolveUsername(std::string usernameUtf8);
void DispatchResolveUsernameInfo(std::string usernameUtf8);
void DispatchPressCallbackButton(
	int64_t peerIdRaw,
	int64_t msgId,
	std::string dataB64Utf8);
void DispatchOpenDiscussion(int64_t channelPeerIdRaw, int64_t postMsgId);
void DispatchSendAlbum(
	int64_t peerIdRaw,
	std::string pathsJsonUtf8,
	std::string captionUtf8,
	bool asPhoto,
	int64_t replyToMsgId);

void DispatchLoadPeerInfo(uint64_t peerIdRaw);
void DispatchLoadCommonGroups(uint64_t peerIdRaw);
void DispatchEncodeQr(std::string textUtf8);

void DispatchLoadAvailableReactions(uint64_t peerIdRaw);
void DispatchForwardMessagesBatch(
	uint64_t fromPeerIdRaw,
	std::string msgIdsCsvUtf8,
	uint64_t toPeerIdRaw,
	bool hideSender,
	std::string commentUtf8,
	int64_t topicRootId);
void DispatchLoadStarGiftCatalog();
void DispatchSendStarGift(
	uint64_t peerIdRaw,
	uint64_t giftId,
	std::string messageUtf8,
	bool hideName,
	bool includeUpgrade);
void DispatchManageStarGift(
	uint64_t peerIdRaw,
	std::string savedIdUtf8,
	std::string actionUtf8);
void DispatchLoadWalletState();
void DispatchWalletEstimateFee(
	std::string destinationUtf8,
	int64_t amountNano,
	std::string commentUtf8);
void DispatchWalletSend(
	std::string destinationUtf8,
	int64_t amountNano,
	std::string commentUtf8);
void DispatchOpenNativeWallet();

// Wave A dispatches.
void DispatchVideoViewerOpen(
	uint64_t peerIdRaw,
	int64_t msgId,
	uint64_t docIdRaw);
void DispatchVideoViewerControl(std::string actionUtf8, double value);
void DispatchPlayerSetSpeed(double speed);
void DispatchPlayerNextPrev(int32_t delta);
void DispatchTranscribeVoice(uint64_t peerIdRaw, int64_t msgId);
void DispatchSendMediaAdvanced(
	uint64_t peerIdRaw,
	std::string pathsCsvUtf8,
	std::string captionUtf8,
	bool asDocument,
	bool spoiler,
	int32_t ttlSeconds,
	bool hdPhoto,
	bool silent,
	int32_t scheduleDate,
	int64_t replyToMsgId,
	int64_t topicRootId);
void DispatchSendMessageEx(
	uint64_t peerIdRaw,
	std::string textUtf8,
	int64_t replyToMsgId,
	int64_t topicRootId,
	std::string quoteTextUtf8,
	int32_t quoteOffset,
	bool silent,
	int32_t scheduleDate,
	bool disableWebPreview,
	bool invertMedia);
void DispatchToggleTodoItem(
	uint64_t peerIdRaw,
	int64_t msgId,
	int32_t todoId,
	bool completed);
void DispatchLoadPollVoters(
	uint64_t peerIdRaw,
	int64_t msgId,
	std::string optionHexUtf8);
void DispatchUnlockPaidMedia(uint64_t peerIdRaw, int64_t msgId);
void DispatchQueryInlineBot(
	uint64_t peerIdRaw,
	std::string botUsernameUtf8,
	std::string queryUtf8,
	std::string offsetUtf8);
void DispatchSendInlineResult(
	uint64_t peerIdRaw,
	uint64_t botIdRaw,
	uint64_t queryIdRaw,
	std::string resultIdUtf8,
	int64_t replyToMsgId,
	int64_t topicRootId);
void DispatchSearchChatMessagesEx(
	uint64_t peerIdRaw,
	std::string queryUtf8,
	uint64_t fromPeerIdRaw,
	int32_t minDate,
	int32_t maxDate);
void DispatchTranslateChat(
	uint64_t peerIdRaw,
	std::string toLangUtf8,
	bool enabled);
void DispatchPinDialogInFolder(
	uint64_t peerIdRaw,
	int32_t filterId,
	bool pinned);
void DispatchReorderFolders(std::string idsCsvUtf8);
void DispatchExportFolderLink(int32_t filterId, std::string titleUtf8);
void DispatchCheckFolderLink(std::string slugUtf8);
void DispatchJoinFolderLink(std::string slugUtf8);
void DispatchLoadSavedSublists();
void DispatchSetArchiveAndMute(bool enabled);

// Wave B dispatches.
void DispatchLoadScreenSources();
void DispatchCallToggleScreenShare(bool enabled, std::string sourceIdUtf8);
void DispatchLoadCallHistory(int32_t offsetId, int32_t limit);
void DispatchSetCallAudioPrefs(bool noiseSuppression, bool audioDucking);
void DispatchStoryVideoControl(
	int64_t peerIdRaw,
	int32_t storyId,
	std::string actionUtf8,
	int32_t argMs);
void DispatchLoadStoryArchive(int64_t peerIdRaw, int32_t albumId);
void DispatchActivateStoryStealth();
void DispatchLoadStoryViews(
	int64_t peerIdRaw,
	int32_t storyId,
	std::string offsetUtf8);
void DispatchReplyStory(
	int64_t peerIdRaw,
	int32_t storyId,
	std::string textUtf8);
void DispatchSendStory(std::string jsonUtf8);
void DispatchStoryAction(
	int64_t peerIdRaw,
	int32_t storyId,
	std::string actionUtf8);
void DispatchLoadAdminLog(
	int64_t peerIdRaw,
	std::string queryUtf8,
	int32_t filterMask,
	int64_t maxId);
void DispatchLoadJoinRequests(
	int64_t peerIdRaw,
	std::string linkUtf8,
	std::string queryUtf8);
void DispatchProcessJoinRequest(
	int64_t peerIdRaw,
	int64_t userIdRaw,
	std::string linkUtf8,
	bool approve,
	bool all);
void DispatchLoadForumDefaultIcons();
void DispatchLoadSimilarChannels(int64_t peerIdRaw);
void DispatchLoadChannelStats(int64_t peerIdRaw);
void DispatchSendWebAppData(
	int64_t botPeerIdRaw,
	std::string buttonTextUtf8,
	std::string dataUtf8);
void DispatchOpenWebAppInvoice(std::string slugUtf8);

// Wave C dispatches.
void DispatchWalletAction(std::string jsonUtf8);
void DispatchLoadResaleStarGifts(
	uint64_t giftId,
	std::string sortModeUtf8,
	bool starsOnly,
	bool tonOnly,
	std::string offsetUtf8);
void DispatchBuyResaleStarGift(
	std::string slugUtf8,
	int64_t toPeerIdRaw,
	bool payTon,
	std::string messageUtf8,
	bool showName);
void DispatchUpdateStarGiftPrice(
	std::string savedIdUtf8,
	int64_t amount,
	bool isTon);
void DispatchLoadStarGiftUpgradePreview(uint64_t giftId);
void DispatchUpgradeStarGift(
	std::string savedIdUtf8,
	bool keepOriginalDetails,
	bool payStars);
void DispatchTransferStarGift(
	std::string savedIdUtf8,
	int64_t toPeerIdRaw,
	bool payStars);
void DispatchStarGiftAuction(std::string jsonUtf8);
void DispatchStarGiftOffer(std::string jsonUtf8);
void DispatchStarGiftCraft(std::string jsonUtf8);
void DispatchStarGiftCollections(std::string jsonUtf8);
void DispatchWearStarGift(uint64_t collectibleId, std::string modeUtf8);
void DispatchLoadPremiumGiftOptions(int64_t peerIdRaw);
void DispatchGiftPremiumStars(
	int64_t userIdRaw,
	int32_t months,
	std::string messageUtf8);
void DispatchGiftCodeAction(std::string slugUtf8, bool apply);
void DispatchLoadGiveawayInfo(int64_t peerIdRaw, int64_t msgId);
void DispatchLoadStarsOptions(int64_t userIdRaw);
void DispatchLoadStarsRevenue(int64_t peerIdRaw, bool isTon);
void DispatchWithdrawStarsRevenue(
	int64_t peerIdRaw,
	bool isTon,
	int64_t amount,
	std::string cloudPasswordUtf8);
void DispatchStarsSubscriptionsAction(std::string jsonUtf8);
void DispatchPaymentAction(std::string jsonUtf8);
void DispatchPaidReactionAction(std::string jsonUtf8);

// Wave D dispatches.
void DispatchLoadInstantView(std::string urlUtf8, int64_t hash);
void DispatchExportAction(std::string jsonUtf8);
void DispatchPasteClipboardRich();
void DispatchStorageAction(std::string jsonUtf8);
void DispatchProxyAction(std::string jsonUtf8);
void DispatchSetAutoLock(int32_t seconds);
void DispatchCloudPasswordExtra(std::string jsonUtf8);
void DispatchLoadWebsites();
void DispatchTerminateWebsite(uint64_t hash, bool blockBot);
void DispatchSensitiveContentAction(int32_t action, bool enabled);
void DispatchGlobalPrivacyAction(std::string jsonUtf8);
void DispatchPasskeysAction(std::string jsonUtf8);
void DispatchBusinessAction(std::string jsonUtf8);
void DispatchSpellcheckAction(std::string jsonUtf8);
void DispatchHotkeysAction(std::string jsonUtf8);
void DispatchAyuDbAction(std::string jsonUtf8);
void DispatchSetDownloadBoost(int32_t level);
void DispatchPickSavePath(int64_t requestId, std::string suggestedNameUtf8);
void DispatchSaveMediaToPath(
	int64_t peerIdRaw,
	int64_t msgId,
	std::string destPathUtf8);
void DispatchReadTextFile(int64_t requestId, std::string pathUtf8);
void DispatchWriteTextFile(
	int64_t requestId,
	std::string pathUtf8,
	std::string contentUtf8);
void DispatchOpenChatTarget(
	int64_t peerIdRaw,
	int64_t topicRootId,
	int64_t msgId);

// Phase 2 dispatches.
void DispatchLoadMessageReactionsList(
	uint64_t peerIdRaw,
	int64_t msgId,
	std::string reactionEmojiUtf8,
	uint64_t reactionDocId,
	std::string offsetUtf8);
void DispatchLoadStickerSetPreview(
	uint64_t setId,
	uint64_t accessHash,
	std::string shortNameUtf8);
void DispatchToggleStickerSetInstalled(
	uint64_t setId,
	uint64_t accessHash,
	bool install);
void DispatchSearchStickerSets(std::string queryUtf8);
void DispatchLoadAvailableEffects();
void DispatchSendMessageWithEffect(
	uint64_t peerIdRaw,
	std::string textUtf8,
	int64_t replyToMsgId,
	uint64_t effectId);
void DispatchLoadSavedReactionTags(uint64_t sublistPeerIdRaw);
void DispatchSearchSavedByTag(
	uint64_t sublistPeerIdRaw,
	std::string reactionEmojiUtf8,
	uint64_t reactionDocId,
	int64_t offsetId,
	int32_t limit);
void DispatchToggleFavedSticker(uint64_t docId, bool fave);
void DispatchSaveMediaBatch(
	uint64_t peerIdRaw,
	std::string msgIdsCsvUtf8,
	std::string destDirUtf8);

// Phase 3 dispatches.
void DispatchAccountProfileAction(std::string jsonUtf8);
void DispatchPeerNotifyAction(std::string jsonUtf8);
void DispatchRingtonesAction(std::string jsonUtf8);
void DispatchSessionSettingsAction(std::string jsonUtf8);
void DispatchRepostStory(
	uint64_t fromPeerIdRaw,
	int32_t storyId,
	std::string captionUtf8,
	std::string privacyJsonUtf8,
	int32_t periodSec,
	bool pinned);

// Overhaul dispatches.
void DispatchLoadStarsTransactions(
	std::string filterUtf8,
	std::string offsetUtf8);
void DispatchLoadAffiliatePrograms(
	std::string modeUtf8,
	std::string offsetUtf8);
void DispatchSendAsAction(std::string jsonUtf8);
void DispatchMessageExtraAction(std::string jsonUtf8);

// Host window activity tracking (for online/idle handling under -new-ui).
void SetHostWindowActive(bool active);
bool IsHostWindowActive();
uint64_t ActivePeerIdRaw();
int64_t ActiveTopicRootIdRaw();
bool ShouldHideHostOnClose();
void DispatchResumeCustomEmojis();

// Window & native dialog operations executed on the shared GLib/Qt main thread.
void HostStartDrag();
void HostStartResize(int32_t edge);
void HostMinimize();
void HostToggleMaximize();
void HostHide();
void HostClose();
void HostPickFile(int64_t requestId, bool mediaOnly);
void HostPasteClipboardImage(int64_t requestId);
void HostPasteClipboardRich();
void HostPickSavePath(int64_t requestId, const std::string &suggestedNameUtf8);
void HostOpenWebAppWindow(
	const std::string &titleUtf8,
	const std::string &urlUtf8,
	const std::string &headerColorHex,
	const std::string &bgColorHex);
void HostCloseAllWebAppWindows();
void HostWebViewControl(const std::string &jsonUtf8);

} // namespace FlutterBridge
