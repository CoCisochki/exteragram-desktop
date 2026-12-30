#pragma once

#include "flutter_bridge/ayu_hooks_qt.h"
#include "flutter_bridge/ayu_store.h"
#include "flutter_bridge/flutter_bridge_internal.h"
#include "flutter_bridge/flutter_host.h"

#include "api/api_authorizations.h"
#include "api/api_blocked_peers.h"
#include "api/api_chat_participants.h"
#include "api/api_cloud_password.h"
#include "api/api_common.h"
#include "api/api_credits.h"
#include "api/api_editing.h"
#include "api/api_invite_links.h"
#include "api/api_peer_photo.h"
#include "api/api_polls.h"
#include "api/api_premium.h"
#include "api/api_self_destruct.h"
#include "api/api_send_progress.h"
#include "api/api_sending.h"
#include "api/api_statistics.h"
#include "api/api_text_entities.h"
#include "api/api_todo_lists.h"
#include "api/api_transcribes.h"
#include "api/api_updates.h"
#include "api/api_user_privacy.h"
#include "apiwrap.h"
#include "base/options.h"
#include "base/random.h"
#include "base/timer.h"
#include "base/unixtime.h"
#include "calls/calls_call.h"
#include "calls/calls_instance.h"
#include "calls/group/calls_group_call.h"
#include "calls/group/calls_group_common.h"
#include "core/application.h"
#include "core/core_cloud_password.h"
#include "core/core_settings.h"
#include "core/core_settings_proxy.h"
#include "data/components/credits.h"
#include "data/components/scheduled_messages.h"
#include "data/data_changes.h"
#include "data/data_channel.h"
#include "data/data_chat.h"
#include "data/data_chat_filters.h"
#include "data/data_chat_participant_status.h"
#include "data/data_credits.h"
#include "data/data_document.h"
#include "data/data_document_media.h"
#include "data/data_drafts.h"
#include "data/data_emoji_statuses.h"
#include "data/data_folder.h"
#include "data/data_forum.h"
#include "data/data_forum_topic.h"
#include "data/data_group_call.h"
#include "data/data_histories.h"
#include "data/data_history_messages.h"
#include "data/data_media_types.h"
#include "data/data_message_reaction_id.h"
#include "data/data_messages.h"
#include "data/data_peer.h"
#include "data/data_peer_bot_command.h"
#include "data/data_poll.h"
#include "data/data_stories.h"
#include "data/data_story.h"
#include "webrtc/webrtc_audio_input_tester.h"
#include "webrtc/webrtc_device_common.h"
#include "webrtc/webrtc_environment.h"
#include "webrtc/webrtc_video_track.h"
#include "data/data_peer_values.h"
#include "data/data_photo.h"
#include "data/data_photo_media.h"
#include "data/data_replies_list.h"
#include "data/data_search_controller.h"
#include "data/data_send_action.h"
#include "data/data_session.h"
#include "data/data_star_gift.h"
#include "data/data_types.h"
#include "data/data_user.h"
#include "data/data_web_page.h"
#include "data/notify/data_notify_settings.h"
#include "data/notify/data_peer_notify_settings.h"
#include "data/stickers/data_custom_emoji.h"
#include "data/stickers/data_stickers.h"
#include "data/stickers/data_stickers_set.h"
#include "dialogs/dialogs_entry.h"
#include "dialogs/dialogs_indexed_list.h"
#include "dialogs/dialogs_main_list.h"
#include "dialogs/dialogs_row.h"
#include "ffmpeg/ffmpeg_frame_generator.h"
#include "history/history.h"
#include "history/history_item_reply_markup.h"
#include "history/history_item.h"
#include "history/history_item_components.h"
#include "inline_bots/inline_bot_result.h"
#include "lang/lang_cloud_manager.h"
#include "lang/lang_instance.h"
#include "lottie/lottie_animation.h"
#include "lottie/lottie_frame_generator.h"
#include "main/main_account.h"
#include "main/main_app_config.h"
#include "main/main_domain.h"
#include "main/main_session.h"
#include "main/session/send_as_peers.h"
#include "media/audio/media_audio.h"
#include "media/audio/media_audio_capture.h"
#include "media/audio/media_audio_capture_common.h"
#include "media/media_common.h"
#include "media/player/media_player_instance.h"
#include "media/streaming/media_streaming_common.h"
#include "media/streaming/media_streaming_instance.h"
#include "media/streaming/media_streaming_player.h"
#include "mtproto/facade.h"
#include "mtproto/mtproto_config.h"
#include "mtproto/mtp_instance.h"
#include "mtproto/proxy_check.h"
#include "qr/qr_generate.h"
#include "storage/cache/storage_cache_database.h"
#include "storage/localimageloader.h"
#include "storage/storage_domain.h"
#include "storage/storage_media_prepare.h"
#include "storage/storage_shared_media.h"
#include "storage/storage_user_photos.h"
#include "ui/chat/attach/attach_prepare.h"
#include "ui/effects/frame_generator.h"
#include "ui/image/image.h"
#include "ui/power_saving.h"
#include "ui/text/text_custom_emoji.h"
#include "ui/text/text_entity.h"
#include "ui/text/text_options.h"
#include "ui/text/text_utilities.h"
#include "ui/userpic_view.h"
#include "window/notifications_manager.h"

#include <algorithm>
#include <atomic>
#include <chrono>
#include <deque>
#include <limits>
#include <set>
#include <map>
#include <memory>
#include <unordered_map>
#include <unordered_set>
#include <utility>

#include <crl/crl.h>

#include <QtCore/QBuffer>
#include <QtCore/QCoreApplication>
#include <QtCore/QDir>
#include <QtCore/QEvent>
#include <QtCore/QFile>
#include <QtCore/QFileInfo>
#include <QtCore/QJsonArray>
#include <QtCore/QJsonDocument>
#include <QtCore/QJsonObject>
#include <QtCore/QPointer>
#include <QtCore/QRegularExpression>
#include <QtCore/QStandardPaths>
#include <QtCore/QString>
#include <QtCore/QStringList>
#include <QtCore/QThread>
#include <QtGui/QGuiApplication>
#include <QtGui/QImageReader>
#include <QtGui/QPainter>

namespace Export {
class Controller;
} // namespace Export


namespace FlutterBridge::detail {

inline constexpr int kMaxDialogsEmit = 200;
inline constexpr int kInitialHistoryLimit = 50;
inline constexpr int kHistoryPageStep = 50;
inline constexpr size_t kMaxAvatarCache = 96;
inline constexpr size_t kMaxPhotoCache = 32;
inline constexpr size_t kMaxDocCache = 32;
inline constexpr size_t kMaxPickerDocCache = 48;
inline constexpr size_t kMaxCustomEmojiCache = 72;
inline constexpr size_t kMaxMediaStreams = 8;

Storage::SharedMediaType ParseSharedMediaKind(const std::string &kind);
int64_t SteadyNowUs();
std::string ToUtf8Json(const QJsonObject &obj);
QString PeerKindString(not_null<PeerData*> peer);
QString PeerInitials(const QString &name);
QString DocCachePathFor(not_null<DocumentData*> doc);
QString ResolveDocLocalPath(not_null<DocumentData*> doc);
void InvalidateDocLocalPath(DocumentId docId = 0);
std::string ExtensionForDoc(not_null<DocumentData*> doc, const QString &path);
void ResetSettingsBridgeStateImpl();
void ResetAuthBridgeStateImpl();
QString FormatDuration(crl::time ms);
QString ConnectionStateString(Main::Session *session);
QString EntityTypeString(EntityType type);
QByteArray EncodeImagePng(const QImage &image);
QByteArray EncodeImageJpeg(const QImage &image);
QByteArray EncodePhotoForBridge(const QImage &image, bool fullSize);
bool ParseBoolValue(const std::string &value);

struct AvatarEntry {
	Ui::PeerUserpicView view;
};
struct PhotoEntry {
	std::shared_ptr<Data::PhotoMedia> media;
	bool fullRequested = false;
};
struct DocEntry {
	std::shared_ptr<Data::DocumentMedia> media;
};
struct CustomEmojiEntry {
	int32_t sizePx = 64;
	Data::CustomEmojiManager::SizeTag sizeTag =
		Data::CustomEmojiManager::SizeTag::Isolated;
	bool forceFirstFrame = true;
	crl::time lastPaintMs = 0;
	std::unique_ptr<Ui::Text::CustomEmoji> emoji;
};
struct PendingPeerPhoto {
	std::string key;
	PhotoId photoId = 0;
	std::shared_ptr<Data::PhotoMedia> media;
};
struct MediaStreamEntry {
	std::string key;
	int64_t peerId = 0;
	int64_t msgId = 0;
	int64_t docId = 0;
	Data::FileOrigin origin;
	QSize sourceDimensions;
	int32_t targetSize = 240;
	bool loop = true;
	bool emittedFirstFrame = false;
	std::shared_ptr<Data::DocumentMedia> media;
	std::unique_ptr<Ui::FrameGenerator> generator;
	std::unique_ptr<base::Timer> timer;
	QImage storage;
};

class CoreBridgeController final {
public:
	CoreBridgeController();
	~CoreBridgeController();
	bool EnsureStarted();
	void RequestInitialState();
	void SetCoreSetting(const std::string &key, const std::string &value);
	void EmitCoreSettings();
	void SelectFolder(int32_t folderKind, int32_t filterId);
	void MarkFolderRead(int32_t folderKind, int32_t filterId);
	void LoadMoreDialogs();
	void SetDialogSearch(const std::string &queryUtf8);
	void OpenChat(int64_t peerIdRaw);
	void LoadPeerInfo(uint64_t peerIdRaw);
	void LoadCommonGroups(uint64_t peerIdRaw);
	void EncodeQr(const QString &text);
	void LoadForumTopics(int64_t peerIdRaw);
	void OpenForumTopic(
			int64_t peerIdRaw,
			int64_t topicRootIdRaw,
			bool isCommentThread = false);
	void EmitForumTopics(PeerId peerId);
	void LoadOlderMessages(int64_t peerIdRaw);
	void MarkChatRead(int64_t peerIdRaw, int64_t topicRootIdRaw = 0);
	void SendText(
			int64_t peerIdRaw,
			const std::string &textUtf8,
			int64_t replyToMsgId);
	void SendTextWithEntities(
			int64_t peerIdRaw,
			const std::string &textUtf8,
			const std::string &entitiesJsonUtf8,
			int64_t replyToMsgId);
	void JumpToMessage(int64_t peerIdRaw, int64_t msgId);
	void LoadNewerMessages(int64_t peerIdRaw);
	void LoadPinnedMessages(
			int64_t peerIdRaw,
			int64_t topicRootIdRaw = 0);
	void OpenDiscussion(int64_t channelPeerIdRaw, int64_t postMsgId);
	void PressCallbackButton(
			int64_t peerIdRaw,
			int64_t msgId,
			const std::string &dataB64Utf8);
	void PinDialog(int64_t peerIdRaw, bool pinned);
	void ArchiveDialog(int64_t peerIdRaw, bool archived);
	void MarkDialogUnread(int64_t peerIdRaw, bool unread);
	void ClearChatHistory(int64_t peerIdRaw, bool revoke);
	void DeleteOrLeaveChat(int64_t peerIdRaw, bool revoke);
	void JoinPeer(int64_t peerIdRaw);
	void ResolveUsername(const std::string &usernameUtf8);
	void ResolveUsernameInfo(const std::string &usernameUtf8);
	void SendAlbum(
			int64_t peerIdRaw,
			const std::string &pathsJsonUtf8,
			const std::string &captionUtf8,
			bool asPhoto,
			int64_t replyToMsgId);
	void DeleteMessage(int64_t peerIdRaw, int64_t msgId, bool revoke);
	void EditMessage(
			int64_t peerIdRaw,
			int64_t msgId,
			const std::string &textUtf8);
	void ForwardMessage(
			int64_t fromPeerIdRaw,
			int64_t msgId,
			int64_t toPeerIdRaw);
	void ForwardMessagesBatch(
			uint64_t fromPeerIdRaw,
			const std::string &msgIdsCsv,
			uint64_t toPeerIdRaw,
			bool hideSender,
			const std::string &comment,
			int64_t topicRootId);
	void PinMessage(
			int64_t peerIdRaw,
			int64_t msgId,
			bool unpin,
			bool silent);
	void ToggleReaction(
			int64_t peerIdRaw,
			int64_t msgId,
			const std::string &emojiUtf8);
	void LoadAvailableReactions(uint64_t peerIdRaw);
	void LoadMessageReactionsList(
			uint64_t peerIdRaw,
			int64_t msgId,
			const std::string &reactionEmojiUtf8,
			uint64_t reactionDocId,
			const std::string &offsetUtf8);
	void LoadStickerSetPreview(
			uint64_t setId,
			uint64_t accessHash,
			const std::string &shortNameUtf8);
	void ToggleStickerSetInstalled(
			uint64_t setId,
			uint64_t accessHash,
			bool install);
	void SearchStickerSets(const std::string &queryUtf8);
	void LoadAvailableEffects();
	void EmitAvailableEffects();
	void SendMessageWithEffect(
			uint64_t peerIdRaw,
			const std::string &textUtf8,
			int64_t replyToMsgId,
			uint64_t effectId);
	void LoadSavedReactionTags(uint64_t sublistPeerIdRaw);
	void EmitSavedReactionTags(uint64_t sublistPeerIdRaw);
	void SearchSavedByTag(
			uint64_t sublistPeerIdRaw,
			const std::string &reactionEmojiUtf8,
			uint64_t reactionDocId,
			int64_t offsetId,
			int32_t limit);
	void ToggleFavedSticker(uint64_t docId, bool fave);
	void SaveMediaBatch(
			uint64_t peerIdRaw,
			const std::string &msgIdsCsv,
			const std::string &destDirUtf8);
	void SetPeerMuted(int64_t peerIdRaw, bool muted);
	void SendFile(
			int64_t peerIdRaw,
			const std::string &pathUtf8,
			const std::string &captionUtf8,
			bool asPhoto,
			int64_t replyToMsgId);
	void RequestSticker(int64_t peerIdRaw, int64_t msgId);
	void DownloadMedia(int64_t peerIdRaw, int64_t msgId);
	void SaveMediaToDownloads(int64_t peerIdRaw, int64_t msgId);
	void VoicePlayPause(int64_t peerIdRaw, int64_t msgId);
	void VoiceSeek(int64_t peerIdRaw, int64_t msgId, double progress01);
	void GlobalSearch(const std::string &queryUtf8);
	void SearchChatMessages(
			int64_t peerIdRaw,
			const std::string &queryUtf8,
			int64_t offsetId);
	void LoadSharedMedia(
			int64_t peerIdRaw,
			const std::string &mediaKindUtf8,
			int64_t offsetId);
	void RequestAvatar(int64_t peerIdRaw, int32_t sizePx);
	void MarkPeerReadExplicit(int64_t peerIdRaw);
	void SendTyping(int64_t peerIdRaw);
	void NotifyUserActivity();
	void LoadStickers();
	void RequestDocThumb(int64_t docIdRaw);
	void SendSticker(
			int64_t peerIdRaw,
			int64_t docIdRaw,
			int64_t replyToMsgId);
	void SendGif(
			int64_t peerIdRaw,
			int64_t docIdRaw,
			int64_t replyToMsgId);
	void SendDice(
			int64_t peerIdRaw,
			const std::string &emojiUtf8,
			int64_t replyToMsgId);
	void StartMediaStream(
			const std::string &streamKey,
			int64_t peerIdRaw,
			int64_t msgId,
			int64_t docIdRaw,
			int32_t targetSizePx,
			bool loop);
	void StopMediaStream(const std::string &streamKey);
	void RequestCustomEmoji(int64_t docIdRaw, int32_t sizePx);
	void ReleaseCustomEmoji(int64_t docIdRaw);
	void ResumeCustomEmojis();
	void EmitCustomEmojiSets();
	void LoadEmojiStatuses();
	void EmitEmojiStatuses();
	void SearchEmojiStatuses(
			const QString &query,
			const QString &emoticon,
			const QStringList &emoticons);
	void ToggleCustomEmojiSet(uint64_t setId, bool install);
	void SearchGifs(
			const std::string &queryUtf8,
			const std::string &offsetUtf8,
			int64_t peerIdRaw);
	void SendInlineGif(
			int64_t peerIdRaw,
			const std::string &queryIdUtf8,
			const std::string &resultIdUtf8,
			int64_t replyToMsgId);
	void VoiceRecordStart(int64_t peerIdRaw);
	void VoiceRecordStop(
			int64_t peerIdRaw,
			int64_t replyToMsgId,
			bool sendNow);
	// ---- Stage 3: Full Flutter replacements for legacy Qt screens ----

	void LoadFolders();
	void SaveFolder(const std::string &jsonUtf8);
	void DeleteFolder(int32_t filterIdRaw);
	void UpdateProfile(const std::string &jsonUtf8);
	void LoadContacts();
	void CreateGroup(const std::string &jsonUtf8);
	void CreateChannel(const std::string &jsonUtf8);
	void LoadPrivacy();
	void TerminateSession(const std::string &hashStrUtf8);
	void SetPeerBlocked(int64_t peerIdRaw, bool blocked);
	void SetGlobalTtl(int32_t historyTtlSec, int32_t accountTtlDays);
	void LoadProxies();
	void SaveProxy(const std::string &jsonUtf8);
	void DeleteProxy(int32_t index);
	void TranslateMessage(
			int64_t peerIdRaw,
			int64_t msgId,
			const std::string &toLangUtf8);
	void LoadAccounts();
	void SwitchAccount(int32_t index);
	void StartCall(int64_t peerIdRaw, bool video);
	void CallAction(const std::string &actionUtf8);
	void LoadStorage();
	void ClearStorage();
	void LoadLanguages();
	void SetLanguage(const std::string &langIdUtf8);
	void Logout();
	void UploadProfilePhoto(const std::string &pathUtf8);
	void ClearProfilePhoto();
	void LoadNotifications();
	void SetNotificationSetting(const std::string &jsonUtf8);
	void EmitNotificationsState();
	void LoadExperimental();
	void SetExperimental(const std::string &idUtf8, int32_t value);
	// ---- Wave 3: Privacy rules, 2FA, local passcode, native auth, stickers & contacts ----
	void LoadPrivacyRules();
	void SetPrivacyRule(const std::string &jsonUtf8);
	void EmitPrivacyRules();
	void LoadCloudPassword();
	void SetCloudPassword(const std::string &jsonUtf8);
	void ConfirmCloudEmail(const std::string &codeUtf8);
	void ResendCloudEmail();
	void ResetCloudPassword(bool cancel);
	void EmitCloudPasswordState(const Core::CloudPasswordState &st);
	void LoadPasscodeState();
	void EmitPasscodeState();
	void SetLocalPasscode(const std::string &oldUtf8, const std::string &newUtf8);
	void LockPasscode();
	void UnlockPasscode(const std::string &passcodeUtf8);
	void AuthStartQr();
	void AuthSendPhone(const std::string &phoneUtf8);
	void AuthSendCode(const std::string &codeUtf8);
	void AuthResendCode();
	void AuthSendPassword(const std::string &passwordUtf8);
	void AuthCancel();
	void LoadStickerManager();
	void EmitStickerManager();
	void StickerSetAction(const std::string &jsonUtf8);
	void AddContact(const std::string &jsonUtf8);
	Main::Account *EnsureAuthAccount();
	void SendAuthCodeRequest(Main::Account *account);
	void HandleQrTokenResult(
			const MTPauth_LoginToken &result,
			Main::Account *account);
	void RequestAuthPasswordState(Main::Account *account);
	void FinishNativeAuth(
			const MTPauth_Authorization &auth,
			Main::Account *account);
	void CreateForumTopic(
			int64_t peerIdRaw,
			const std::string &titleUtf8,
			int32_t colorId,
			int64_t iconEmojiId);
	void EditForumTopic(
			int64_t peerIdRaw,
			int64_t rootId,
			const std::string &jsonUtf8);
	void PinForumTopic(int64_t peerIdRaw, int64_t rootId, bool pinned);
	void DeleteForumTopic(int64_t peerIdRaw, int64_t rootId);
	void LoadChatAdmin(int64_t peerIdRaw);
	void UpdateChatAdmin(const std::string &jsonUtf8);
	void LoadChatParticipants(
			int64_t peerIdRaw,
			const std::string &filterUtf8,
			const std::string &queryUtf8);
	void CreatePoll(const std::string &jsonUtf8);
	void VotePoll(
			int64_t peerIdRaw,
			int64_t msgId,
			const std::string &optionsJsonUtf8);
	void ClosePoll(int64_t peerIdRaw, int64_t msgId);
	void ReloadPoll(int64_t peerIdRaw, int64_t msgId);
	void LoadScheduled(int64_t peerIdRaw);
	void EmitScheduled(PeerId peerId);
	void SendScheduledNow(int64_t peerIdRaw, int64_t remoteMsgId);
	void DeleteScheduled(int64_t peerIdRaw, int64_t remoteMsgId);
	void SendScheduledText(
			int64_t peerIdRaw,
			const std::string &textUtf8,
			int64_t scheduleDate,
			int64_t replyToMsgId);
	void SaveDraft(
			int64_t peerIdRaw,
			const std::string &textUtf8,
			int64_t replyToMsgId,
			int64_t topicRootId);
	void LoadStories(bool hidden);
	void EmitStoriesSources(bool hidden);
	void OpenPeerStories(int64_t peerIdRaw);
	void EmitPeerStories(PeerId peerId);
	void MarkStoryRead(int64_t peerIdRaw, int32_t storyId);
	void ReactStory(
			int64_t peerIdRaw,
			int32_t storyId,
			const std::string &emojiUtf8);
	void RequestStoryMedia(int64_t peerIdRaw, int32_t storyId);
	void LoadMediaDevices();
	void EmitMediaDevicesState();
	void SetMediaDevice(
			const std::string &kindUtf8,
			const std::string &deviceIdUtf8);
	void CallToggleCamera(bool enabled);
	void CallSetVolume(int32_t percent);
	void JoinGroupCall(int64_t peerIdRaw);
	void GroupCallAction(const std::string &jsonUtf8);
	void BindActiveGroupCall(Calls::GroupCall *call);
	void EmitGroupCallState();
	void LoadPremiumStars();
	QJsonObject SerializeCreditsHistoryEntry(
			const Data::CreditsHistoryEntry &e);
	void LoadStarsTransactions(
			const std::string &filterUtf8,
			const std::string &offsetUtf8);
	void LoadAffiliatePrograms(
			const std::string &modeUtf8,
			const std::string &offsetUtf8);
	void SendAsAction(const std::string &jsonUtf8);
	void EmitSendAsPeers(PeerData *peer);
	void MessageExtraAction(const std::string &jsonUtf8);
	void LoadPeerPhotos(uint64_t peerIdRaw);
	void LoadStarGifts(int64_t peerIdRaw);
	void LoadStarGiftsPaged(
			uint64_t peerIdRaw,
			const std::string &offsetUtf8,
			int32_t collectionId,
			int32_t sortFlags);
	void LoadStarGiftCatalog();
	void SendStarGift(
			uint64_t peerIdRaw,
			uint64_t giftId,
			const std::string &message,
			bool hideName,
			bool includeUpgrade);
	void ManageStarGift(
			uint64_t peerIdRaw,
			const std::string &savedId,
			const std::string &action);
	void LoadWalletState();
	void WalletEstimateFee(
			const std::string &destination,
			int64_t amountNano,
			const std::string &comment);
	void WalletSend(
			const std::string &destination,
			int64_t amountNano,
			const std::string &comment);
	void OpenNativeWallet();
	void LoadBoosts(int64_t peerIdRaw);
	void ApplyBoost(int64_t peerIdRaw, const std::string &slotsJsonUtf8);
	void GlobalSearchTabbed(
			const std::string &tabUtf8,
			const std::string &queryUtf8,
			int32_t offsetRate,
			int64_t offsetPeerIdRaw,
			int64_t offsetId);
	void ExportChat(
			int64_t peerIdRaw,
			const std::string &formatUtf8,
			int32_t limit);
	void CancelExportChat();
	void OpenWebApp(
			int64_t botPeerIdRaw,
			int64_t chatPeerIdRaw,
			const std::string &urlUtf8,
			const std::string &startParamUtf8,
			const std::string &themeParamsJsonUtf8);
	void OpenMainWebApp(
			int64_t botPeerIdRaw,
			int64_t chatPeerIdRaw,
			const std::string &startParamUtf8,
			const std::string &themeParamsJsonUtf8);
	void SetAyuSettings(const std::string &jsonUtf8);
	void GetEditHistory(int64_t peerIdRaw, int64_t msgId);
	void GetAyuStats();
	void ClearAyuMediaCache();
	void RequestPhoto(int64_t peerIdRaw, int64_t msgId, bool fullSize);
	void Shutdown();
	void SendExistingDoc(
			int64_t peerIdRaw,
			int64_t docIdRaw,
			int64_t replyToMsgId);
	DocEntry &TouchPickerDocEntry(
			DocumentId docId,
			not_null<DocumentData*> doc);
	bool EmitDocThumbForDoc(
			const std::string &key,
			Data::FileOrigin origin,
			not_null<DocumentData*> doc,
			DocEntry &entry);
	bool TryCreateStreamGenerator(
			MediaStreamEntry &entry,
			not_null<DocumentData*> doc);
	void TickMediaStream(const std::string &streamKey);
	void PaintCustomEmoji(DocumentId docId);
	void DrainCustomEmojiResumeQueue();
	void EmitStickerSets();
	void EmitSavedGifs();
	AvatarEntry &TouchAvatarEntry(uint64 rawId, not_null<PeerData*> peer);
	PhotoEntry &TouchPhotoEntry(FullMsgId fullId, not_null<PhotoData*> photo);
	DocEntry &TouchDocEntry(FullMsgId fullId, not_null<DocumentData*> doc);
	bool EmitDocThumbnail(
			FullMsgId fullId,
			not_null<DocumentData*> doc,
			DocEntry &entry,
			bool enqueueIfMissing);
	void OnSessionChanged(Main::Session *session);
	void FlushPendingMedia();
	void SubscribeHistoryViewer();
	void ScheduleDialogsEmit();
	void ScheduleHistoryEmit();
	void EmitSessionState();
	Dialogs::MainList *ResolveActiveList();
	void EmitFoldersAndDialogs();
	QJsonObject SerializeMessage(
			not_null<HistoryItem*> item,
			PeerId contextPeerId,
			int32_t precomputedEditCount = -1);
	void EmitHistorySlice();
	QJsonObject BuildPeerInfoObject(
			not_null<PeerData*> peer,
			MsgId topicRootId = 0);
	void RegisterDoc(not_null<DocumentData*> doc);
	DocumentData *LookupDocById(DocumentId docId) const;
	void EmitPeerInfo();
	void ScheduleForumTopicsEmit();
	void SchedulePeerInfoEmit();
	void EmitFoldersDetail();
	void EmitContactsList();
	void EmitSessionsList(const Api::Authorizations::List &list);
	void EmitBlockedList(const Api::BlockedPeers::Slice &slice);
	void EmitPrivacyTtl();
	void EmitProxiesState();
	void EmitAccountsList();
	void BindActiveCall(Calls::Call *call);
	void EmitCallState(
			not_null<Calls::Call*> call,
			Calls::Call::State st,
			bool muted);
	void EmitLanguagesList();

	// Wave A methods.
	void VideoViewerOpen(uint64_t peerIdRaw, int64_t msgId, uint64_t docIdRaw);
	void VideoViewerControl(const std::string &action, double value);
	void PlayerSetSpeed(double speed);
	void PlayerNextPrev(int32_t delta);
	void TranscribeVoice(uint64_t peerIdRaw, int64_t msgId);
	void SendMediaAdvanced(
			uint64_t peerIdRaw,
			const std::string &pathsCsv,
			const std::string &caption,
			bool asDocument,
			bool spoiler,
			int32_t ttlSeconds,
			bool hdPhoto,
			bool silent,
			int32_t scheduleDate,
			int64_t replyToMsgId,
			int64_t topicRootId);
	void SendMessageEx(
			uint64_t peerIdRaw,
			const std::string &text,
			int64_t replyToMsgId,
			int64_t topicRootId,
			const std::string &quoteText,
			int32_t quoteOffset,
			bool silent,
			int32_t scheduleDate,
			bool disableWebPreview,
			bool invertMedia);
	void ToggleTodoItem(
			uint64_t peerIdRaw,
			int64_t msgId,
			int32_t todoId,
			bool completed);
	void LoadPollVoters(
			uint64_t peerIdRaw,
			int64_t msgId,
			const std::string &optionHex);
	void UnlockPaidMedia(uint64_t peerIdRaw, int64_t msgId);
	void QueryInlineBot(
			uint64_t peerIdRaw,
			const std::string &botUsername,
			const std::string &query,
			const std::string &offset);
	void SendInlineResult(
			uint64_t peerIdRaw,
			uint64_t botIdRaw,
			uint64_t queryIdRaw,
			const std::string &resultId,
			int64_t replyToMsgId,
			int64_t topicRootId);
	void SearchChatMessagesEx(
			uint64_t peerIdRaw,
			const std::string &query,
			uint64_t fromPeerIdRaw,
			int32_t minDate,
			int32_t maxDate);
	void TranslateChat(
			uint64_t peerIdRaw,
			const std::string &toLang,
			bool enabled);
	void PinDialogInFolder(uint64_t peerIdRaw, int32_t filterId, bool pinned);
	void ReorderFolders(const std::string &idsCsv);
	void ExportFolderLink(int32_t filterId, const std::string &title);
	void CheckFolderLink(const std::string &slug);
	void JoinFolderLink(const std::string &slug);
	void LoadSavedSublists();
	void SetArchiveAndMute(bool enabled);

	// Wave B methods.
	void LoadScreenSources();
	void CallToggleScreenShare(bool enabled, const std::string &sourceIdUtf8);
	void LoadCallHistory(int32_t offsetId, int32_t limit);
	void SetCallAudioPrefs(bool noiseSuppression, bool audioDucking);
	void StoryVideoControl(
			int64_t peerIdRaw,
			int32_t storyId,
			const std::string &actionUtf8,
			int32_t argMs);
	void LoadStoryArchive(int64_t peerIdRaw, int32_t albumId);
	void ActivateStoryStealth();
	void LoadStoryViews(
			int64_t peerIdRaw,
			int32_t storyId,
			const std::string &offsetUtf8);
	void ReplyStory(
			int64_t peerIdRaw,
			int32_t storyId,
			const std::string &textUtf8);
	void SendStory(const std::string &jsonUtf8);
	void StoryAction(
			int64_t peerIdRaw,
			int32_t storyId,
			const std::string &actionUtf8);
	void LoadAdminLog(
			int64_t peerIdRaw,
			const std::string &queryUtf8,
			int32_t filterMask,
			int64_t maxId);
	void LoadJoinRequests(
			int64_t peerIdRaw,
			const std::string &linkUtf8,
			const std::string &queryUtf8);
	void ProcessJoinRequest(
			int64_t peerIdRaw,
			int64_t userIdRaw,
			const std::string &linkUtf8,
			bool approve,
			bool all);
	void LoadForumDefaultIcons();
	void LoadSimilarChannels(int64_t peerIdRaw);
	void LoadChannelStats(int64_t peerIdRaw);
	void SendWebAppData(
			int64_t botPeerIdRaw,
			const std::string &buttonTextUtf8,
			const std::string &dataUtf8);
	void OpenWebAppInvoice(const std::string &slugUtf8);

	// Wave C methods.
	void WalletAction(const std::string &jsonUtf8);
	void LoadResaleStarGifts(
			uint64_t giftId,
			const std::string &sortModeUtf8,
			bool starsOnly,
			bool tonOnly,
			const std::string &offsetUtf8);
	void BuyResaleStarGift(
			const std::string &slugUtf8,
			int64_t toPeerIdRaw,
			bool payTon,
			const std::string &messageUtf8,
			bool showName);
	void UpdateStarGiftPrice(
			const std::string &savedIdUtf8,
			int64_t amount,
			bool isTon);
	void LoadStarGiftUpgradePreview(uint64_t giftId);
	void UpgradeStarGift(
			const std::string &savedIdUtf8,
			bool keepOriginalDetails,
			bool payStars);
	void TransferStarGift(
			const std::string &savedIdUtf8,
			int64_t toPeerIdRaw,
			bool payStars);
	void StarGiftAuction(const std::string &jsonUtf8);
	void StarGiftOffer(const std::string &jsonUtf8);
	void StarGiftCraft(const std::string &jsonUtf8);
	void StarGiftCollections(const std::string &jsonUtf8);
	void WearStarGift(uint64_t collectibleId, const std::string &modeUtf8);
	void LoadPremiumGiftOptions(int64_t peerIdRaw);
	void GiftPremiumStars(
			int64_t userIdRaw,
			int32_t months,
			const std::string &messageUtf8);
	void GiftCodeAction(const std::string &slugUtf8, bool apply);
	void LoadGiveawayInfo(int64_t peerIdRaw, int64_t msgId);
	void LoadStarsOptions(int64_t userIdRaw);
	void LoadStarsRevenue(int64_t peerIdRaw, bool isTon);
	void WithdrawStarsRevenue(
			int64_t peerIdRaw,
			bool isTon,
			int64_t amount,
			const std::string &cloudPasswordUtf8);
	void StarsSubscriptionsAction(const std::string &jsonUtf8);
	void PaymentAction(const std::string &jsonUtf8);
	void PaidReactionAction(const std::string &jsonUtf8);

	// Wave D methods.
	void LoadInstantView(const std::string &urlUtf8, int64_t hash);
	void ExportAction(const std::string &jsonUtf8);
	void PasteClipboardRich();
	void StorageAction(const std::string &jsonUtf8);
	void ProxyAction(const std::string &jsonUtf8);
	void SetAutoLock(int32_t seconds);
	void CloudPasswordExtra(const std::string &jsonUtf8);
	void LoadWebsites();
	void TerminateWebsite(uint64_t hash, bool blockBot);
	void SensitiveContentAction(int32_t action, bool enabled);
	void GlobalPrivacyAction(const std::string &jsonUtf8);
	void PasskeysAction(const std::string &jsonUtf8);
	void BusinessAction(const std::string &jsonUtf8);
	void SpellcheckAction(const std::string &jsonUtf8);
	void HotkeysAction(const std::string &jsonUtf8);
	void AyuDbAction(const std::string &jsonUtf8);
	void SetDownloadBoost(int32_t level);

	// Phase 3 methods.
	void AccountProfileAction(const std::string &jsonUtf8);
	void PeerNotifyAction(const std::string &jsonUtf8);
	void RingtonesAction(const std::string &jsonUtf8);
	void SessionSettingsAction(const std::string &jsonUtf8);
	void RepostStory(
			uint64_t fromPeerIdRaw,
			int32_t storyId,
			const std::string &captionUtf8,
			const std::string &privacyJsonUtf8,
			int32_t periodSec,
			bool pinned);
	void PickSavePath(int64_t requestId, const std::string &suggestedNameUtf8);
	void SaveMediaToPath(
			int64_t peerIdRaw,
			int64_t msgId,
			const std::string &destPathUtf8);
	void ReadTextFile(int64_t requestId, const std::string &pathUtf8);
	void WriteTextFile(
			int64_t requestId,
			const std::string &pathUtf8,
			const std::string &contentUtf8);

	uint64_t activePeerIdRaw() const { return _activePeerId.value; }
	int64_t activeTopicRootIdRaw() const { return _activeTopicRootId.bare; }

	void EmitStoryStealthState(const Data::StealthMode &stealth);
	void EmitStoryVideoState(
			bool force = false,
			const QString &error = QString());
	void PumpStoryVideoFrame();
	void StopStoryViewer(bool emitState = true);
	void EmitCallVideoFrame(
			not_null<Webrtc::VideoTrack*> track,
			const std::string &channelKey,
			int64_t &lastEmitMs);

	void EnsurePlayerSubscribed();
	void EnsureTranscribeSubscribed();
	void EmitPlayerState(const Media::Player::TrackState &state);
	void EmitTranscribeUpdate(
			not_null<HistoryItem*> item,
			const Api::Transcribes::Entry &entry);
	void EmitVideoViewerState(
			bool force = false,
			const QString &error = QString());
	void PumpVideoViewerFrame();
	void SendInlineBotQuery(
			uint64_t peerIdRaw,
			not_null<UserData*> botUser,
			const QString &botUsername,
			const std::string &query,
			const std::string &offset);
	void EmitInlineBotEmpty(
			uint64_t peerIdRaw,
			const QString &botUsername,
			const QString &error = QString());

private:
	bool _started = false;
	bool _didFirstShow = false;
	bool _authWindowRequested = false;
	Main::Session *_session = nullptr;
	int32_t _folderKind = 0;
	int32_t _filterId = 0;
	QString _searchQuery;
	PeerId _activePeerId;
	PeerId _profilePeerId;
	MsgId _profileTopicRootId = 0;
	rpl::lifetime _profilePeerLifetime;
	MsgId _activeTopicRootId = 0;
	bool _isCommentThread = false;
	PeerId _activeForumPeerId;
	rpl::lifetime _forumTopicsLifetime;
	History *_activeHistory = nullptr;
	int _historyLimitBefore = kInitialHistoryLimit;
	int _historyLimitAfter = 10;
	MsgId _historyAroundId = 0;
	MsgId _pendingJumpNotifyId = 0;
	std::shared_ptr<Data::RepliesList> _commentReplies;
	std::vector<FullMsgId> _lastSliceIds;
	bool _hasMoreOlder = false;
	bool _hasMoreNewer = false;
	base::Timer _dialogsTimer;
	base::Timer _historyTimer;
	base::Timer _connectionTimer;
	base::Timer _flushMediaTimer;
	base::Timer _stickerRefreshTimer;
	base::Timer _forumTopicsTimer;
	base::Timer _peerInfoTimer;
	std::unordered_set<uint64_t> _fullInfoRequestedPeers;
	std::unordered_map<DocumentId, not_null<DocumentData*>> _docById;
	std::unordered_set<uint64> _emittedDialogPeers;
	std::string _lastFoldersJson;
	std::unordered_map<std::string, QRegularExpression> _regexCache;
	std::unordered_map<std::string, PendingPeerPhoto> _pendingPeerPhotos;
	std::unordered_map<uint64, std::pair<bool, QString>> _lastEmittedPeerStatus;
	std::unordered_map<uint64, QString> _lastEmittedTyping;
	rpl::lifetime _domainLifetime;
	rpl::lifetime _sessionLifetime;
	rpl::lifetime _historyLifetime;
	std::unordered_map<uint64, AvatarEntry> _avatarViews;
	std::deque<uint64> _avatarOrder;
	std::unordered_map<uint64, int32_t> _pendingAvatars;
	std::map<FullMsgId, PhotoEntry> _photoViews;
	std::deque<FullMsgId> _photoOrder;
	std::map<FullMsgId, bool> _pendingPhotos;
	std::map<FullMsgId, DocEntry> _docViews;
	std::deque<FullMsgId> _docOrder;
	std::set<FullMsgId> _pendingDocs;
	std::set<FullMsgId> _activeDownloads;
	std::set<FullMsgId> _pendingSaveDownloads;
	std::set<FullMsgId> _pendingSavePhotos;
	std::set<FullMsgId> _autoCachePending;
	std::unordered_map<DocumentId, DocEntry> _pickerDocViews;
	std::deque<DocumentId> _pickerDocOrder;
	std::set<DocumentId> _pendingPickerDocs;
	std::unordered_map<DocumentId, std::unique_ptr<CustomEmojiEntry>>
		_customEmojiEntries;
	std::deque<DocumentId> _customEmojiOrder;
	std::deque<DocumentId> _customEmojiResumeQueue;
	std::unique_ptr<base::Timer> _customEmojiResumeTimer;
	QImage _customEmojiScratch;
	std::unordered_map<std::string, std::unique_ptr<MediaStreamEntry>>
		_mediaStreams;
	std::deque<std::string> _mediaStreamOrder;
	std::set<std::string> _pendingStreamInit;
	rpl::lifetime _captureLifetime;
	rpl::lifetime _callLifetime;
	rpl::lifetime _storageStatsLifetime;
	rpl::lifetime _langListLifetime;
	int _accountTtlDays = 180;
	rpl::lifetime _privacyRulesLifetime;
	rpl::lifetime _cloudPasswordStateLifetime;
	rpl::lifetime _cloudPasswordActionLifetime;
	rpl::lifetime _authLifetime;
	rpl::lifetime _stickerManagerLifetime;
	std::map<Api::UserPrivacy::Key, Api::UserPrivacy::Rule> _privacyCache;
	std::unique_ptr<MTP::Sender> _authApi;
	Main::Account *_authAccount = nullptr;
	mtpRequestId _authRequestId = 0;
	base::Timer _authRefreshTimer;
	bool _authForceRefresh = false;
	bool _authPhoneRetryDone = false;
	QString _authPhone;
	QByteArray _authPhoneHash;
	Core::CloudPasswordState _authPwdState;
	QJsonArray _archivedStickerSetsCache;
	QJsonArray _featuredStickerSetsCache;
	UserData *_gifBotUser = nullptr;
	mtpRequestId _gifSearchReqId = 0;
	QString _pendingGifQuery;
	QString _pendingGifOffset;
	PeerId _pendingGifPeerId;
	mtpRequestId _emojiStatusSearchReqId = 0;
	QString _emojiStatusSearchQuery;
	QJsonArray _cachedStatusGroupsJson;
	rpl::lifetime _scheduledLifetime;
	rpl::lifetime _storiesLifetime;
	rpl::lifetime _groupCallLifetime;
	rpl::lifetime _groupCallRealLifetime;
	rpl::lifetime _mediaDevicesLifetime;
	bool _storiesHiddenMode = false;
	bool _storiesSubscribed = false;
	bool _mediaDevicesSubscribed = false;
	PeerId _scheduledPeerId;
	std::vector<Webrtc::DeviceInfo> _playbackDevices;
	std::vector<Webrtc::DeviceInfo> _captureDevices;
	std::vector<Webrtc::DeviceInfo> _cameraDevices;
	std::map<std::string, std::shared_ptr<Data::PhotoMedia>> _storyPhotoViews;
	std::map<std::string, std::shared_ptr<Data::DocumentMedia>> _storyDocViews;
	std::map<std::string, FullStoryId> _pendingStoryMedia;
	rpl::lifetime _inviteLinksLifetime;
	crl::time _captureStartMs = 0;
	crl::time _captureLastEmitMs = 0;
	// Lifetime of the controller itself (not rotated on account/session switch).
	std::shared_ptr<bool> _controllerAliveToken = std::make_shared<bool>(true);
	std::shared_ptr<bool> _aliveToken = std::make_shared<bool>(true);
	base::binary_guard _languageGuard;
	rpl::lifetime _premiumLifetime;
	std::unique_ptr<Api::CreditsStatus> _creditsStatus;
	std::unique_ptr<Api::CreditsHistory> _creditsHistory;
	std::unique_ptr<Api::CreditsHistory> _starsTxHistory;
	rpl::lifetime _sendAsLifetime;
	PeerId _activeSendAsPeerId;
	std::unordered_set<uint64_t> _requestedPersonalChannelMsgPeers;
	bool _exportActive = false;
	bool _exportCancel = false;
	uint64_t _exportGen = 0;
	base::Timer _exportTimer;
	size_t _dialogsLimit = 200;

	std::unique_ptr<Media::Streaming::Instance> _videoViewer;
	Media::Streaming::PlaybackOptions _videoViewerOptions;
	rpl::lifetime _videoViewerLifetime;
	uint64_t _videoViewerPeerId = 0;
	int64_t _videoViewerMsgId = 0;
	uint64_t _videoViewerDocId = 0;
	QString _videoViewerFileName;
	QString _videoViewerCaption;
	QString _videoViewerLocalPath;
	crl::time _videoViewerDocDurationMs = 0;
	int _videoViewerDefaultW = 0;
	int _videoViewerDefaultH = 0;
	crl::time _videoViewerLastStateMs = 0;

	rpl::lifetime _playerLifetime;
	bool _playerSubscribed = false;
	Main::Session *_transcribeSubscribedSession = nullptr;
	rpl::lifetime _transcribeLifetime;
	mtpRequestId _inlineBotReqId = 0;
	std::vector<std::shared_ptr<InlineBots::Result>> _inlineBotResults;

	rpl::lifetime _callVideoLifetime;
	rpl::lifetime _groupCallVideoLifetime;
	int64_t _callInLastFrameMs = 0;
	int64_t _callOutLastFrameMs = 0;
	int _callSignalBars = Calls::Call::kSignalBarStarting;
	mtpRequestId _callHistoryReqId = 0;

	std::unique_ptr<Media::Streaming::Instance> _storyViewer;
	Media::Streaming::PlaybackOptions _storyViewerOptions;
	rpl::lifetime _storyViewerLifetime;
	int64_t _storyViewerPeerId = 0;
	int32_t _storyViewerId = 0;
	crl::time _storyViewerLastStateMs = 0;
	int _storyViewerDefaultW = 0;
	int _storyViewerDefaultH = 0;
	rpl::lifetime _storyArchiveLifetime;

	rpl::lifetime _statsLifetime;
	std::unique_ptr<Api::Statistics> _activeStats;
	rpl::lifetime _forumIconsLifetime;
	rpl::lifetime _similarChannelsLifetime;
	rpl::lifetime _walletPreviewLifetime;
	rpl::lifetime _giftAuctionLifetime;

	std::unique_ptr<Export::Controller> _exportController;
	rpl::lifetime _exportLifetime;
	rpl::lifetime _ivLifetime;
	mtpRequestId _ivReqId = 0;
	bool _effectsSubscribed = false;
	bool _tagsSubscribed = false;
	bool _pickerPreloaded = false;
	rpl::lifetime _savedSublistTagsLifetime;
	rpl::lifetime _usernamesLifetime;
	rpl::lifetime _peerColorsLifetime;
	rpl::lifetime _ringtonesLifetime;
	std::unique_ptr<MTP::Sender> _loginEmailApi;
	QString _groupCallInviteLink;
	std::unordered_map<uint64_t, std::pair<bool, bool>> _sessionRequestFlags;
	std::unordered_map<uint64_t, bool> _lastSpyOnlineState;
	std::unique_ptr<Webrtc::DeviceResolver> _micTestDeviceId;
	std::unique_ptr<Webrtc::AudioInputTester> _micTestTester;
	base::Timer _micTestTimer;
	int _diceRefreshAttempts = 0;
};

CoreBridgeController *TryController();

} // namespace FlutterBridge::detail
