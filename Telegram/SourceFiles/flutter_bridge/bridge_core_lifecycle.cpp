#include "flutter_bridge/bridge_controller.h"
#include "flutter_bridge/bridge_frame_push.h"
#include "flutter_bridge/secret_chats/secret_chats_bridge.h"

#include "chat_helpers/stickers_dice_pack.h"
#include "chat_helpers/stickers_gift_box_pack.h"
#include "data/data_auto_download.h"
#include "data/data_birthday.h"
#include "data/data_message_reactions.h"
#include "data/data_saved_music.h"
#include "export/export_controller.h"
#include "main/main_session_settings.h"
#include "ui/controls/tabbed_search.h"
#include "ui/widgets/fields/input_field.h"
#include "window/window_controller.h"

namespace FlutterBridge::detail {

Storage::SharedMediaType ParseSharedMediaKind(const std::string &kind) {
	if (kind == "photos") {
		return Storage::SharedMediaType::Photo;
	} else if (kind == "videos") {
		return Storage::SharedMediaType::Video;
	} else if (kind == "media") {
		return Storage::SharedMediaType::PhotoVideo;
	} else if (kind == "music") {
		return Storage::SharedMediaType::MusicFile;
	} else if (kind == "gifs") {
		return Storage::SharedMediaType::GIF;
	} else if (kind == "files") {
		return Storage::SharedMediaType::File;
	} else if (kind == "links") {
		return Storage::SharedMediaType::Link;
	} else if (kind == "voice") {
		return Storage::SharedMediaType::RoundVoiceFile;
	} else if (kind == "polls") {
		return Storage::SharedMediaType::Poll;
	}
	return Storage::SharedMediaType::Photo;
}

int64_t SteadyNowUs() {
	using namespace std::chrono;
	return duration_cast<microseconds>(
		steady_clock::now().time_since_epoch()).count();
}

std::string ToUtf8Json(const QJsonObject &obj) {
	return QJsonDocument(obj).toJson(QJsonDocument::Compact).toStdString();
}

QString PeerKindString(not_null<PeerData*> peer) {
	if (peer->isBot()) {
		return u"bot"_q;
	} else if (peer->isChannel() && !peer->isMegagroup()) {
		return u"channel"_q;
	} else if (peer->isChat() || peer->isMegagroup()) {
		return u"group"_q;
	}
	return u"user"_q;
}

QString PeerInitials(const QString &name) {
	const auto parts = name.trimmed().split(' ', Qt::SkipEmptyParts);
	if (parts.isEmpty()) {
		return u"?"_q;
	}
	if (parts.size() == 1) {
		return parts.front().left(1).toUpper();
	}
	return (parts.front().left(1) + parts.back().left(1)).toUpper();
}

QString DocCachePathFor(not_null<DocumentData*> doc) {
	const auto baseDir = QString::fromStdString(
		FlutterBridge::AyuDownloadCacheDir());
	if (baseDir.isEmpty()) {
		return {};
	}
	QString name = doc->filename().trimmed();
	if (name.isEmpty()) {
		if (const auto *sticker = doc->sticker()) {
			name = sticker->isLottie()
				? u"sticker.tgs"_q
				: (sticker->isWebm() ? u"sticker.webm"_q : u"sticker.webp"_q);
		} else if (doc->isVoiceMessage()) {
			name = u"voice.ogg"_q;
		} else if (doc->isGifv()) {
			name = u"animation.mp4"_q;
		} else if (doc->isVideoMessage()) {
			name = u"round.mp4"_q;
		} else if (doc->isVideoFile()) {
			name = u"video.mp4"_q;
		} else {
			name = u"file.bin"_q;
		}
	}
	name.replace(QLatin1Char('/'), QLatin1Char('_'));
	name.replace(QLatin1Char('\\'), QLatin1Char('_'));
	return baseDir
		+ QLatin1Char('/')
		+ QString::number(static_cast<qulonglong>(doc->id))
		+ QLatin1Char('_')
		+ name;
}

namespace {

std::unordered_map<DocumentId, QString> gDocLocalPathCache;

} // namespace

QString ResolveDocLocalPath(not_null<DocumentData*> doc) {
	if (const auto it = gDocLocalPathCache.find(doc->id);
			it != gDocLocalPathCache.end()) {
		return it->second;
	}
	QString resolved;
	const auto fp = doc->filepath(true);
	if (!fp.isEmpty() && QFileInfo::exists(fp)) {
		resolved = fp;
	} else {
		const auto cached = DocCachePathFor(doc);
		if (!cached.isEmpty() && QFileInfo::exists(cached)) {
			resolved = cached;
		}
	}
	if (gDocLocalPathCache.size() >= 4096) {
		gDocLocalPathCache.clear();
	}
	gDocLocalPathCache.emplace(doc->id, resolved);
	return resolved;
}

void InvalidateDocLocalPath(DocumentId docId) {
	if (docId == 0) {
		gDocLocalPathCache.clear();
	} else {
		gDocLocalPathCache.erase(docId);
	}
}

std::string ExtensionForDoc(not_null<DocumentData*> doc, const QString &path) {
	const QFileInfo fi(path);
	if (!fi.suffix().isEmpty()) {
		return "." + fi.suffix().toStdString();
	}
	if (const auto *sticker = doc->sticker()) {
		return sticker->isLottie()
			? ".tgs"
			: (sticker->isWebm() ? ".webm" : ".webp");
	}
	if (doc->isVoiceMessage()) {
		return ".ogg";
	}
	if (doc->isGifv() || doc->isVideoFile() || doc->isVideoMessage()) {
		return ".mp4";
	}
	return ".bin";
}

QString FormatDuration(crl::time ms) {
	const auto totalSec = std::max<int64>(0, ms / 1000);
	const auto mins = totalSec / 60;
	const auto secs = totalSec % 60;
	return QStringLiteral("%1:%2")
		.arg(mins)
		.arg(secs, 2, 10, QLatin1Char('0'));
}

QString ConnectionStateString(Main::Session *session) {
	if (!session) {
		return u"unauthorized"_q;
	}
	const auto state = session->account().mtp().dcstate(0);
	if (state == MTP::ConnectedState) {
		return u"connected"_q;
	} else if (state == MTP::ConnectingState) {
		return u"connecting"_q;
	} else if (state == MTP::DisconnectedState) {
		return u"disconnected"_q;
	}
	return u"waiting"_q;
}

QString EntityTypeString(EntityType type) {
	switch (type) {
	case EntityType::Bold:
	case EntityType::Semibold: return u"bold"_q;
	case EntityType::Italic: return u"italic"_q;
	case EntityType::Underline: return u"underline"_q;
	case EntityType::StrikeOut: return u"strike"_q;
	case EntityType::Code: return u"code"_q;
	case EntityType::Pre: return u"pre"_q;
	case EntityType::Blockquote: return u"blockquote"_q;
	case EntityType::Spoiler: return u"spoiler"_q;
	case EntityType::Url: return u"url"_q;
	case EntityType::CustomUrl: return u"custom_url"_q;
	case EntityType::Mention: return u"mention"_q;
	case EntityType::MentionName: return u"mention_name"_q;
	case EntityType::Hashtag: return u"hashtag"_q;
	case EntityType::Cashtag: return u"cashtag"_q;
	case EntityType::BotCommand: return u"bot_command"_q;
	case EntityType::Email: return u"email"_q;
	case EntityType::Phone: return u"phone"_q;
	case EntityType::BankCard: return u"bank_card"_q;
	case EntityType::TonAddress: return u"ton_address"_q;
	case EntityType::FormattedDate: return u"formatted_date"_q;
	case EntityType::CustomEmoji: return u"custom_emoji"_q;
	default: return {};
	}
}

QByteArray EncodeImagePng(const QImage &image) {
	if (image.isNull()) {
		return {};
	}
	QByteArray bytes;
	QBuffer buffer(&bytes);
	buffer.open(QIODevice::WriteOnly);
	image.save(&buffer, "PNG");
	return bytes;
}

QByteArray EncodeImageJpeg(const QImage &image) {
	if (image.isNull()) {
		return {};
	}
	QByteArray bytes;
	QBuffer buffer(&bytes);
	buffer.open(QIODevice::WriteOnly);
	image.save(&buffer, "JPEG", 88);
	return bytes;
}

QByteArray EncodePhotoForBridge(const QImage &image, bool fullSize) {
	if (image.isNull()) {
		return {};
	}
	if (!fullSize && (image.width() > 720 || image.height() > 720)) {
		const auto scaled = image.scaled(
			720,
			720,
			Qt::KeepAspectRatio,
			Qt::SmoothTransformation);
		return EncodeImageJpeg(scaled);
	}
	return EncodeImageJpeg(image);
}

bool ParseBoolValue(const std::string &value) {
	return value == "1" || value == "true" || value == "yes";
}

std::atomic<bool> gBridgeShuttingDown{false};
std::unique_ptr<CoreBridgeController> gController;

CoreBridgeController *TryController() {
	if (gBridgeShuttingDown.load(std::memory_order_acquire)) {
		return nullptr;
	}
	if (!gController) {
		gController = std::make_unique<CoreBridgeController>();
	}
	return gController.get();
}



CoreBridgeController::CoreBridgeController()
: _dialogsTimer([this] { EmitFoldersAndDialogs(); })
, _historyTimer([this] { EmitHistorySlice(); })
, _connectionTimer([this] { EmitSessionState(); })
, _flushMediaTimer([this] { FlushPendingMedia(); })
, _stickerRefreshTimer([this] {
	if (_activeHistory) {
		ScheduleHistoryEmit();
	}
})
, _forumTopicsTimer([this] {
	if (_activeForumPeerId) {
		EmitForumTopics(_activeForumPeerId);
	}
})
, _peerInfoTimer([this] {
	if (!_session) {
		return;
	}
	if (_activePeerId) {
		EmitPeerInfo();
	}
	if (_profilePeerId) {
		if (auto *peer = _session->data().peerLoaded(_profilePeerId)) {
			const auto payload = ToUtf8Json(
				BuildPeerInfoObject(peer, _profileTopicRootId));
			if (_profileTopicRootId > 0) {
				PostJsonEvent("topic_info", payload);
			}
			PostJsonEvent("profile_info", payload);
		}
	}
})
, _authRefreshTimer([this] { AuthStartQr(); })
, _micTestTimer([this] {
	if (_micTestTester) {
		QJsonObject o;
		o[u"level"_q] = static_cast<double>(
			std::clamp(_micTestTester->getAndResetLevel(), 0.0f, 1.0f));
		PostJsonEvent("mic_test_level", ToUtf8Json(o));
	}
}) {
}

CoreBridgeController::~CoreBridgeController() {
	Shutdown();
}

bool CoreBridgeController::EnsureStarted() {
	if (_started) {
		return false;
	}
	_started = true;
	FlutterBridge::AyuInit(cWorkingDir().toStdString());
	FlutterBridge::SecretChats::Init(cWorkingDir().toStdString());

	Core::App().domain().activeSessionValue(
	) | rpl::on_next([this](Main::Session *session) {
		OnSessionChanged(session);
	}, _domainLifetime);

	Core::App().settings().proxy().connectionTypeChanges(
	) | rpl::on_next([this] {
		EmitSessionState();
		EmitProxiesState();
	}, _domainLifetime);

	Core::App().domain().accountsChanges(
	) | rpl::on_next([this] {
		EmitAccountsList();
	}, _domainLifetime);

	Core::App().domain().unreadBadgeChanges(
	) | rpl::on_next([this] {
		EmitAccountsList();
	}, _domainLifetime);

	Core::App().calls().currentCallValue(
	) | rpl::on_next([this](Calls::Call *call) {
		BindActiveCall(call);
	}, _domainLifetime);

	Core::App().calls().currentGroupCallValue(
	) | rpl::on_next([this](Calls::GroupCall *call) {
		BindActiveGroupCall(call);
	}, _domainLifetime);

	Core::App().passcodeLockChanges(
	) | rpl::on_next([this](bool) {
		EmitPasscodeState();
	}, _domainLifetime);

	Core::App().domain().local().localPasscodeChanged(
	) | rpl::on_next([this] {
		EmitPasscodeState();
	}, _domainLifetime);

	return true;
}

void CoreBridgeController::RequestInitialState() {
	const auto freshlyStarted = EnsureStarted();
	PostJsonEvent(
		"host_info",
		"{\"gpuHint\":\"" + EscapeTextureJsonKey(HostGetGpuHint()) + "\"}");
	if (!freshlyStarted) {
		EmitSessionState();
		EmitPasscodeState();
		EmitAccountsList();
		EmitCoreSettings();
		EmitFoldersAndDialogs();
		EmitHistorySlice();
		EmitPeerInfo();
	} else {
		EmitPasscodeState();
		EmitAccountsList();
	}
}

void CoreBridgeController::SetCoreSetting(const std::string &key, const std::string &value) {
	using ChangeType = Window::Notifications::ChangeType;
	using NotifyView = Core::Settings::NotifyView;
	auto &s = Core::App().settings();
	auto &notifications = Core::App().notifications();
	bool changed = true;

	if (key == "desktopNotify") {
		s.setDesktopNotify(ParseBoolValue(value));
		notifications.notifySettingsChanged(ChangeType::DesktopEnabled);
	} else if (key == "flashBounceNotify") {
		s.setFlashBounceNotify(ParseBoolValue(value));
		notifications.notifySettingsChanged(ChangeType::FlashBounceEnabled);
	} else if (key == "soundNotify") {
		s.setSoundNotify(ParseBoolValue(value));
		notifications.notifySettingsChanged(ChangeType::SoundEnabled);
	} else if (key == "notificationsVolume") {
		const auto vol = std::clamp(
			QString::fromStdString(value).toInt(),
			0,
			100);
		s.setNotificationsVolume(static_cast<ushort>(vol));
	} else if (key == "notifyView") {
		const auto mode = std::clamp(
			QString::fromStdString(value).toInt(),
			0,
			2);
		s.setNotifyView(static_cast<NotifyView>(mode));
		notifications.notifySettingsChanged(ChangeType::ViewParams);
	} else if (key == "notifyAboutPinned") {
		s.setNotifyAboutPinned(ParseBoolValue(value));
	} else if (key == "notifyFromAll") {
		const bool enabled = ParseBoolValue(value);
		s.setNotifyFromAll(enabled);
		notifications.selectAccounts(nullptr, enabled);
	} else if (key == "includeMutedCounter") {
		s.setIncludeMutedCounter(ParseBoolValue(value));
		notifications.notifySettingsChanged(ChangeType::IncludeMuted);
	} else if (key == "includeMutedCounterFolders") {
		s.setIncludeMutedCounterFolders(ParseBoolValue(value));
		notifications.notifySettingsChanged(ChangeType::IncludeMuted);
	} else if (key == "countUnreadMessages") {
		s.setCountUnreadMessages(ParseBoolValue(value));
		notifications.notifySettingsChanged(ChangeType::CountMessages);
	} else if (key == "nativeNotifications") {
		s.setNativeNotifications(ParseBoolValue(value));
		notifications.createManager();
	} else if (key == "sendWithCtrlEnter") {
		s.setSendSubmitWay(ParseBoolValue(value)
			? Ui::InputSubmitSettings::CtrlEnter
			: Ui::InputSubmitSettings::Enter);
	} else if (key == "sendSilentByDefault") {
		s.setSendSilentByDefault(ParseBoolValue(value));
	} else if (key == "loopAnimatedStickers") {
		s.setLoopAnimatedStickers(ParseBoolValue(value));
	} else if (key == "largeEmoji") {
		s.setLargeEmoji(ParseBoolValue(value));
	} else if (key == "replaceEmoji") {
		s.setReplaceEmoji(ParseBoolValue(value));
	} else if (key == "suggestEmoji") {
		s.setSuggestEmoji(ParseBoolValue(value));
	} else if (key == "adaptiveForWide") {
		s.setAdaptiveForWide(ParseBoolValue(value));
	} else if (key == "askDownloadPath") {
		s.setAskDownloadPath(ParseBoolValue(value));
	} else if (key == "spellcheckerEnabled") {
		s.setSpellcheckerEnabled(ParseBoolValue(value));
	} else if (key == "hardwareAcceleratedVideo") {
		s.setHardwareAcceleratedVideo(ParseBoolValue(value));
	} else if (key == "translateButtonEnabled") {
		s.setTranslateButtonEnabled(ParseBoolValue(value));
	} else if (key == "translateChatEnabled") {
		s.setTranslateChatEnabled(ParseBoolValue(value));
	} else if (key == "autoDownloadPrivate"
			|| key == "autoDownloadGroups"
			|| key == "autoDownloadChannels") {
		if (!_session) {
			changed = false;
		} else {
			using Source = Data::AutoDownload::Source;
			const auto source = (key == "autoDownloadPrivate")
				? Source::User
				: ((key == "autoDownloadGroups")
					? Source::Group
					: Source::Channel);
			const bool enable = ParseBoolValue(value);
			auto &data = _session->settings().autoDownload();
			if (enable) {
				Data::AutoDownload::SetDefaultsForSource(data, source);
				_session->data().photoLoadSettingsChanged();
				_session->data().documentLoadSettingsChanged();
			} else {
				Data::AutoDownload::SetDisabledForSource(data, source);
				_session->data().checkPlayingAnimations();
			}
			_session->saveSettingsDelayed();
		}
	} else if (key == "powerSavingFlags") {
		bool ok = false;
		const auto raw = QString::fromStdString(value).toUInt(&ok);
		if (ok) {
			PowerSaving::Set(PowerSaving::Flags::from_raw(raw));
		} else {
			changed = false;
		}
	} else {
		changed = false;
	}

	if (changed) {
		Core::App().saveSettingsDelayed();
		EmitCoreSettings();
	}
}

void CoreBridgeController::EmitCoreSettings() {
	const auto &s = Core::App().settings();
	QJsonObject obj;
	obj[u"desktopNotify"_q] = s.desktopNotify();
	obj[u"flashBounceNotify"_q] = s.flashBounceNotify();
	obj[u"soundNotify"_q] = s.soundNotify();
	obj[u"notificationsVolume"_q] = static_cast<int>(s.notificationsVolume());
	obj[u"notifyView"_q] = static_cast<int>(s.notifyView());
	obj[u"notifyAboutPinned"_q] = s.notifyAboutPinned();
	obj[u"notifyFromAll"_q] = s.notifyFromAll();
	obj[u"includeMutedCounter"_q] = s.includeMutedCounter();
	obj[u"includeMutedCounterFolders"_q] = s.includeMutedCounterFolders();
	obj[u"countUnreadMessages"_q] = s.countUnreadMessages();
	obj[u"nativeNotifications"_q] = s.nativeNotifications();
	obj[u"sendWithCtrlEnter"_q] =
		(s.sendSubmitWay() == Ui::InputSubmitSettings::CtrlEnter);
	obj[u"sendSilentByDefault"_q] = s.sendSilentByDefault();
	obj[u"loopAnimatedStickers"_q] = s.loopAnimatedStickers();
	obj[u"largeEmoji"_q] = s.largeEmoji();
	obj[u"replaceEmoji"_q] = s.replaceEmoji();
	obj[u"suggestEmoji"_q] = s.suggestEmoji();
	obj[u"adaptiveForWide"_q] = s.adaptiveForWide();
	obj[u"askDownloadPath"_q] = s.askDownloadPath();
	obj[u"spellcheckerEnabled"_q] = s.spellcheckerEnabled();
	obj[u"hardwareAcceleratedVideo"_q] = s.hardwareAcceleratedVideo();
	obj[u"translateButtonEnabled"_q] = s.translateButtonEnabled();
	obj[u"translateChatEnabled"_q] = s.translateChatEnabled();
	using AutoSource = Data::AutoDownload::Source;
	obj[u"autoDownloadPrivate"_q] = _session
		? Data::AutoDownload::HasEnabledTypes(
			_session->settings().autoDownload(),
			AutoSource::User)
		: true;
	obj[u"autoDownloadGroups"_q] = _session
		? Data::AutoDownload::HasEnabledTypes(
			_session->settings().autoDownload(),
			AutoSource::Group)
		: true;
	obj[u"autoDownloadChannels"_q] = _session
		? Data::AutoDownload::HasEnabledTypes(
			_session->settings().autoDownload(),
			AutoSource::Channel)
		: true;
	obj[u"powerSavingFlags"_q] = static_cast<qint64>(
		PowerSaving::Current().value());
	PostJsonEvent("core_settings", ToUtf8Json(obj));
}

void CoreBridgeController::LoadAccounts() {
	EmitAccountsList();
}

void CoreBridgeController::RegisterDoc(not_null<DocumentData*> doc) {
	_docById.insert_or_assign(doc->id, doc);
}

DocumentData *CoreBridgeController::LookupDocById(DocumentId docId) const {
	if (docId == 0) {
		return nullptr;
	}
	if (const auto it = _docById.find(docId); it != _docById.end()) {
		if (!it->second->isNull()) {
			return it->second.get();
		}
	}
	if (_session) {
		if (auto *doc = _session->data().document(docId).get();
				doc && !doc->isNull()) {
			return doc;
		}
	}
	return nullptr;
}

void CoreBridgeController::EncodeQr(const QString &text) {
	QJsonObject out;
	out[u"text"_q] = text;
	if (text.isEmpty()) {
		out[u"size"_q] = 0;
		out[u"bits"_q] = QString();
		PostJsonEvent("qr_encoded", ToUtf8Json(out));
		return;
	}
	const auto qr = Qr::Encode(text, Qr::Redundancy::Quartile);
	QString bits;
	bits.reserve(qr.size * qr.size);
	for (int i = 0; i < qr.size * qr.size; ++i) {
		bits.append(qr.values[i] ? QLatin1Char('1') : QLatin1Char('0'));
	}
	out[u"size"_q] = qr.size;
	out[u"bits"_q] = bits;
	PostJsonEvent("qr_encoded", ToUtf8Json(out));
}

void CoreBridgeController::SwitchAccount(int32_t index) {
	for (const auto &entry : Core::App().domain().accounts()) {
		if (entry.index == index && entry.account) {
			if (!entry.account->sessionExists()) {
				return;
			}
			Core::App().domain().activate(entry.account.get());
			EmitAccountsList();
			return;
		}
	}
}

void CoreBridgeController::Shutdown() {
	if (_aliveToken) {
		*_aliveToken = false;
	}
	_dialogsTimer.cancel();
	_historyTimer.cancel();
	_connectionTimer.cancel();
	_flushMediaTimer.cancel();
	_stickerRefreshTimer.cancel();
	_forumTopicsTimer.cancel();
	_peerInfoTimer.cancel();
	_authRefreshTimer.cancel();
	_micTestTimer.cancel();
	_micTestTester.reset();
	_micTestDeviceId.reset();
	_diceRefreshAttempts = 0;
	_profilePeerLifetime.destroy();
	_profilePeerId = PeerId();
	_profileTopicRootId = 0;
	_fullInfoRequestedPeers.clear();
	_docById.clear();
	InvalidateDocLocalPath(0);
	_emittedDialogPeers.clear();
	_lastFoldersJson.clear();
	_regexCache.clear();
	_pendingPeerPhotos.clear();
	_lastEmittedPeerStatus.clear();
	_lastEmittedTyping.clear();
	_exportCancel = true;
	_exportActive = false;
	_exportGen++;
	_exportTimer.cancel();
	_exportLifetime.destroy();
	if (_exportController) {
		_exportController->cancelExportFast();
		_exportController.reset();
	}
	if (_session && _ivReqId) {
		_session->api().request(base::take(_ivReqId)).cancel();
	}
	_ivReqId = 0;
	_ivLifetime.destroy();
	FlutterBridge::ResetSettingsAndAuthBridgeState();
	FlutterBridge::ResetDialogsFoldersBridgeState();
	_premiumLifetime.destroy();
	_creditsStatus.reset();
	_creditsHistory.reset();
	_starsTxHistory.reset();
	_sendAsLifetime.destroy();
	_activeSendAsPeerId = PeerId();
	_requestedPersonalChannelMsgPeers.clear();
	FlutterBridge::HostCloseAllWebAppWindows();
	_scheduledPeerId = PeerId();
	if (_authApi && _authRequestId) {
		_authApi->request(base::take(_authRequestId)).cancel();
	}
	_authApi.reset();
	_authAccount = nullptr;
	_authLifetime.destroy();
	_privacyRulesLifetime.destroy();
	_cloudPasswordStateLifetime.destroy();
	_cloudPasswordActionLifetime.destroy();
	_stickerManagerLifetime.destroy();
	_privacyCache.clear();
	_archivedStickerSetsCache = QJsonArray();
	_featuredStickerSetsCache = QJsonArray();
	_effectsSubscribed = false;
	_tagsSubscribed = false;
	_pickerPreloaded = false;
	_savedSublistTagsLifetime.destroy();
	_usernamesLifetime.destroy();
	_peerColorsLifetime.destroy();
	_ringtonesLifetime.destroy();
	_loginEmailApi.reset();
	_groupCallInviteLink.clear();
	_sessionRequestFlags.clear();
	_lastSpyOnlineState.clear();
	_scheduledLifetime.destroy();
	_storiesLifetime.destroy();
	_storiesSubscribed = false;
	_groupCallLifetime.destroy();
	_groupCallRealLifetime.destroy();
	_mediaDevicesLifetime.destroy();
	_mediaDevicesSubscribed = false;
	_inviteLinksLifetime.destroy();
	_storyPhotoViews.clear();
	_storyDocViews.clear();
	_pendingStoryMedia.clear();
	_captureLifetime.destroy();
	_callLifetime.destroy();
	_callVideoLifetime.destroy();
	_groupCallVideoLifetime.destroy();
	_callInLastFrameMs = 0;
	_callOutLastFrameMs = 0;
	_callSignalBars = Calls::Call::kSignalBarStarting;
	if (_session && _callHistoryReqId) {
		_session->api().request(base::take(_callHistoryReqId)).cancel();
	}
	_callHistoryReqId = 0;
	_storyArchiveLifetime.destroy();
	_storyViewerLifetime.destroy();
	if (_storyViewer) {
		_storyViewer->stop();
		_storyViewer.reset();
	}
	ReleaseGpuTextureSlot("frame:story");
	_storyViewerPeerId = 0;
	_storyViewerId = 0;
	_storyViewerDefaultW = 0;
	_storyViewerDefaultH = 0;
	_storyViewerLastStateMs = 0;
	_videoViewerLifetime.destroy();
	if (_videoViewer) {
		_videoViewer->stop();
		_videoViewer.reset();
	}
	ReleaseGpuTextureSlot("frame:vview");
	_videoViewerPeerId = 0;
	_videoViewerMsgId = 0;
	_videoViewerDocId = 0;
	_videoViewerFileName.clear();
	_videoViewerCaption.clear();
	_videoViewerLocalPath.clear();
	_videoViewerDocDurationMs = 0;
	_videoViewerDefaultW = 0;
	_videoViewerDefaultH = 0;
	_videoViewerLastStateMs = 0;
	_statsLifetime.destroy();
	_activeStats.reset();
	_forumIconsLifetime.destroy();
	_similarChannelsLifetime.destroy();
	_walletPreviewLifetime.destroy();
	_giftAuctionLifetime.destroy();
	FlutterBridge::ResetWalletBridgeState();
	_storageStatsLifetime.destroy();
	_langListLifetime.destroy();
	if (Media::Capture::instance()->started()) {
		Media::Capture::instance()->stop();
	}
	for (auto &[k, stream] : _mediaStreams) {
		if (stream && stream->timer) {
			stream->timer->cancel();
		}
		ReleaseGpuTextureSlot("frame:" + k);
	}
	_mediaStreams.clear();
	_mediaStreamOrder.clear();
	_pendingStreamInit.clear();
	_customEmojiEntries.clear();
	_customEmojiOrder.clear();
	_customEmojiResumeQueue.clear();
	if (_customEmojiResumeTimer) {
		_customEmojiResumeTimer->cancel();
	}
	_pickerDocViews.clear();
	_pickerDocOrder.clear();
	_pendingPickerDocs.clear();
	_historyLifetime.destroy();
	_forumTopicsLifetime.destroy();
	_activeTopicRootId = 0;
	_activeForumPeerId = PeerId();
	_accountTtlDays = 180;
	_sessionLifetime.destroy();
	_domainLifetime.destroy();
	_avatarViews.clear();
	_avatarOrder.clear();
	_pendingAvatars.clear();
	_photoViews.clear();
	_photoOrder.clear();
	_pendingPhotos.clear();
	_docViews.clear();
	_docOrder.clear();
	_pendingDocs.clear();
	_activeDownloads.clear();
	_pendingSaveDownloads.clear();
	_pendingSavePhotos.clear();
	_autoCachePending.clear();
	if (_session && _gifSearchReqId) {
		_session->api().request(base::take(_gifSearchReqId)).cancel();
	}
	_gifBotUser = nullptr;
	_gifSearchReqId = 0;
	_pendingGifQuery.clear();
	_pendingGifOffset.clear();
	_pendingGifPeerId = PeerId();
	if (_session && _emojiStatusSearchReqId) {
		_session->api().request(base::take(_emojiStatusSearchReqId)).cancel();
	}
	_emojiStatusSearchReqId = 0;
	_emojiStatusSearchQuery.clear();
	_cachedStatusGroupsJson = QJsonArray();
	if (_session && _inlineBotReqId) {
		_session->api().request(base::take(_inlineBotReqId)).cancel();
	}
	_inlineBotReqId = 0;
	_inlineBotResults.clear();
	_transcribeLifetime.destroy();
	_transcribeSubscribedSession = nullptr;
	_activeHistory = nullptr;
	_commentReplies.reset();
	_activePeerId = PeerId();
	_activeTopicRootId = 0;
	_isCommentThread = false;
	_historyAroundId = 0;
	_pendingJumpNotifyId = 0;
	_lastSliceIds.clear();
	_session = nullptr;
	_started = false;
	FlutterBridge::AyuUpdateCurrentUserId(0);
	FlutterBridge::SecretChats::Shutdown();
	FlutterBridge::AyuShutdown();
}

void CoreBridgeController::OnSessionChanged(Main::Session *session) {
	if (_aliveToken) {
		*_aliveToken = false;
	}
	_aliveToken = std::make_shared<bool>(true);
	_historyTimer.cancel();
	_dialogsTimer.cancel();
	_connectionTimer.cancel();
	_flushMediaTimer.cancel();
	_stickerRefreshTimer.cancel();
	_forumTopicsTimer.cancel();
	_peerInfoTimer.cancel();
	_authRefreshTimer.cancel();
	_micTestTimer.cancel();
	_micTestTester.reset();
	_micTestDeviceId.reset();
	_diceRefreshAttempts = 0;
	_profilePeerLifetime.destroy();
	_profilePeerId = PeerId();
	_profileTopicRootId = 0;
	_fullInfoRequestedPeers.clear();
	_docById.clear();
	InvalidateDocLocalPath(0);
	_emittedDialogPeers.clear();
	_lastFoldersJson.clear();
	_regexCache.clear();
	_pendingPeerPhotos.clear();
	_lastEmittedPeerStatus.clear();
	_lastEmittedTyping.clear();
	_exportCancel = true;
	_exportActive = false;
	_exportGen++;
	_exportTimer.cancel();
	_exportLifetime.destroy();
	if (_exportController) {
		_exportController->cancelExportFast();
		_exportController.reset();
	}
	if (_session && _ivReqId) {
		_session->api().request(base::take(_ivReqId)).cancel();
	}
	_ivReqId = 0;
	_ivLifetime.destroy();
	FlutterBridge::ResetSettingsAndAuthBridgeState();
	FlutterBridge::ResetDialogsFoldersBridgeState();
	_premiumLifetime.destroy();
	_creditsStatus.reset();
	_creditsHistory.reset();
	_starsTxHistory.reset();
	_sendAsLifetime.destroy();
	_activeSendAsPeerId = PeerId();
	_requestedPersonalChannelMsgPeers.clear();
	FlutterBridge::HostCloseAllWebAppWindows();
	_historyLifetime.destroy();
	_forumTopicsLifetime.destroy();
	_privacyRulesLifetime.destroy();
	_cloudPasswordStateLifetime.destroy();
	_cloudPasswordActionLifetime.destroy();
	_stickerManagerLifetime.destroy();
	_privacyCache.clear();
	_archivedStickerSetsCache = QJsonArray();
	_featuredStickerSetsCache = QJsonArray();
	_effectsSubscribed = false;
	_tagsSubscribed = false;
	_pickerPreloaded = false;
	_savedSublistTagsLifetime.destroy();
	_usernamesLifetime.destroy();
	_peerColorsLifetime.destroy();
	_ringtonesLifetime.destroy();
	_loginEmailApi.reset();
	_groupCallInviteLink.clear();
	_sessionRequestFlags.clear();
	_lastSpyOnlineState.clear();
	_scheduledLifetime.destroy();
	_storiesLifetime.destroy();
	_storiesSubscribed = false;
	_inviteLinksLifetime.destroy();
	_storyPhotoViews.clear();
	_storyDocViews.clear();
	_pendingStoryMedia.clear();
	_scheduledPeerId = PeerId();
	if (_session && _gifSearchReqId) {
		_session->api().request(base::take(_gifSearchReqId)).cancel();
	}
	_gifBotUser = nullptr;
	_gifSearchReqId = 0;
	_pendingGifQuery.clear();
	_pendingGifOffset.clear();
	_pendingGifPeerId = PeerId();
	if (_session && _emojiStatusSearchReqId) {
		_session->api().request(base::take(_emojiStatusSearchReqId)).cancel();
	}
	_emojiStatusSearchReqId = 0;
	_emojiStatusSearchQuery.clear();
	_cachedStatusGroupsJson = QJsonArray();
	_activeTopicRootId = 0;
	_activeForumPeerId = PeerId();
	_accountTtlDays = 180;
	_sessionLifetime.destroy();
	_captureLifetime.destroy();
	_storageStatsLifetime.destroy();
	if (Media::Capture::instance()->started()) {
		Media::Capture::instance()->stop();
	}
	for (auto &[k, stream] : _mediaStreams) {
		if (stream && stream->timer) {
			stream->timer->cancel();
		}
		ReleaseGpuTextureSlot("frame:" + k);
	}
	_mediaStreams.clear();
	_mediaStreamOrder.clear();
	_pendingStreamInit.clear();
	_customEmojiEntries.clear();
	_customEmojiOrder.clear();
	_customEmojiResumeQueue.clear();
	if (_customEmojiResumeTimer) {
		_customEmojiResumeTimer->cancel();
	}
	_pickerDocViews.clear();
	_pickerDocOrder.clear();
	_pendingPickerDocs.clear();
	_avatarViews.clear();
	_avatarOrder.clear();
	_pendingAvatars.clear();
	_photoViews.clear();
	_photoOrder.clear();
	_pendingPhotos.clear();
	_docViews.clear();
	_docOrder.clear();
	_pendingDocs.clear();
	_activeDownloads.clear();
	_pendingSaveDownloads.clear();
	_pendingSavePhotos.clear();
	_autoCachePending.clear();
	_videoViewerLifetime.destroy();
	if (_videoViewer) {
		_videoViewer->stop();
		_videoViewer.reset();
	}
	ReleaseGpuTextureSlot("frame:vview");
	_videoViewerPeerId = 0;
	_videoViewerMsgId = 0;
	_videoViewerDocId = 0;
	_videoViewerFileName.clear();
	_videoViewerCaption.clear();
	_videoViewerLocalPath.clear();
	_videoViewerDocDurationMs = 0;
	_videoViewerDefaultW = 0;
	_videoViewerDefaultH = 0;
	_videoViewerLastStateMs = 0;
	_storyViewerLifetime.destroy();
	if (_storyViewer) {
		_storyViewer->stop();
		_storyViewer.reset();
	}
	ReleaseGpuTextureSlot("frame:story");
	_storyViewerPeerId = 0;
	_storyViewerId = 0;
	_storyViewerDefaultW = 0;
	_storyViewerDefaultH = 0;
	_storyViewerLastStateMs = 0;
	_storyArchiveLifetime.destroy();
	_callVideoLifetime.destroy();
	_groupCallVideoLifetime.destroy();
	_callInLastFrameMs = 0;
	_callOutLastFrameMs = 0;
	_callSignalBars = Calls::Call::kSignalBarStarting;
	if (_session && _callHistoryReqId) {
		_session->api().request(base::take(_callHistoryReqId)).cancel();
	}
	_callHistoryReqId = 0;
	_statsLifetime.destroy();
	_activeStats.reset();
	_forumIconsLifetime.destroy();
	_similarChannelsLifetime.destroy();
	_walletPreviewLifetime.destroy();
	_giftAuctionLifetime.destroy();
	FlutterBridge::ResetWalletBridgeState();
	if (_session && _inlineBotReqId) {
		_session->api().request(base::take(_inlineBotReqId)).cancel();
	}
	_inlineBotReqId = 0;
	_inlineBotResults.clear();
	_transcribeLifetime.destroy();
	_transcribeSubscribedSession = nullptr;
	_activeHistory = nullptr;
	_commentReplies.reset();
	_activePeerId = PeerId();
	_activeTopicRootId = 0;
	_isCommentThread = false;
	_historyAroundId = 0;
	_pendingJumpNotifyId = 0;
	_lastSliceIds.clear();
	_hasMoreOlder = false;
	_hasMoreNewer = false;
	_historyAroundId = 0;
	_pendingJumpNotifyId = 0;
	_historyLimitAfter = 10;
	_folderKind = 0;
	_filterId = 0;
	_dialogsLimit = 200;
	_session = session;
	FlutterBridge::AyuUpdateCurrentUserId(
		_session ? _session->userId().bare : 0);
	FlutterBridge::SecretChats::OnSessionChanged(_session);

	if (_session) {
		_authLifetime.destroy();
		_authApi.reset();
		_authAccount = nullptr;
		_authRequestId = 0;
		{
			QJsonObject st;
			st[u"step"_q] = u"authorized"_q;
			PostJsonEvent("auth_state", ToUtf8Json(st));
		}
		if (_authWindowRequested) {
			_authWindowRequested = false;
			if (auto *w = Core::App().activePrimaryWindow()) {
				w->widget()->hide();
			}
			FlutterBridge::ActivateHost();
		}

		_session->data().chatsFilters().changed(
		) | rpl::on_next([this] {
			ScheduleDialogsEmit();
		}, _sessionLifetime);

		// Dice Lottie packs load on demand during history serialization.

		_session->data().chatsListChanges(
		) | rpl::on_next([this](Data::Folder*) {
			ScheduleDialogsEmit();
		}, _sessionLifetime);

		_session->data().chatListEntryRefreshes(
		) | rpl::on_next([this](const Data::Session::ChatListEntryRefresh&) {
			ScheduleDialogsEmit();
		}, _sessionLifetime);

		_session->data().unreadBadgeChanges(
		) | rpl::on_next([this] {
			ScheduleDialogsEmit();
		}, _sessionLifetime);

		_session->data().newItemAdded(
		) | rpl::on_next([this](not_null<HistoryItem*> item) {
			if (FlutterBridge::AyuShouldAutoCacheMedia()
				&& (item->history()->peer->isUser()
					|| (FlutterBridge::AyuShouldAutoCacheGroups()
						&& (item->history()->peer->isChat()
							|| item->history()->peer->isMegagroup())))
				&& item->isRegular()
				&& !item->isLocal()) {
				if (const auto *media = item->media()) {
					if (auto *photo = media->photo()) {
						const auto &view = TouchPhotoEntry(
							item->fullId(),
							photo);
						view.media->wanted(
							Data::PhotoSize::Large,
							item->fullId());
						if (Image *img = view.media->image(Data::PhotoSize::Large)) {
							const QByteArray jpg = EncodePhotoForBridge(
								img->original(),
								true);
							if (!jpg.isEmpty()) {
								FlutterBridge::AyuArchiveMediaBytes(
									static_cast<int64_t>(photo->id),
									reinterpret_cast<const uint8_t*>(jpg.constData()),
									static_cast<size_t>(jpg.size()),
									".jpg");
							}
						} else {
							_pendingPhotos[item->fullId()] = true;
							_autoCachePending.insert(item->fullId());
						}
					} else if (auto *doc = media->document()) {
						if (doc->size > 0
							&& doc->size <= 15LL * 1024LL * 1024LL) {
							const auto existing = ResolveDocLocalPath(doc);
							if (!existing.isEmpty()) {
								FlutterBridge::AyuArchiveMediaFile(
									static_cast<int64_t>(doc->id),
									existing.toStdString(),
									ExtensionForDoc(doc, existing));
							} else if (!doc->loading()) {
								const auto dst = DocCachePathFor(doc);
								if (!dst.isEmpty()) {
									QDir().mkpath(
										QFileInfo(dst).absolutePath());
								}
								TouchDocEntry(item->fullId(), doc);
								doc->save(
									Data::FileOrigin(item->fullId()),
									dst,
									LoadFromCloudOrLocal,
									false);
								_autoCachePending.insert(item->fullId());
							}
						}
					}
				}
			}
			if (_activeHistory && item->history() == _activeHistory) {
				ScheduleHistoryEmit();
			}
			if (_session
					&& !item->out()
					&& item->isRegular()
					&& !item->isLocal()
					&& item->id > 0
					&& item->unread(item->history())) {
				const auto peer = item->history()->peer;
				const bool isMuted =
					_session->data().notifySettings().isMuted(peer);
				const bool isHidden = FlutterBridge::AyuIsPeerHidden(
					_session->userId().bare,
					peer->id.value);
				if (Core::App().settings().desktopNotify()
						&& FlutterBridge::IsHostWindowActive()
						&& peer->id != _activePeerId
						&& !isMuted
						&& !item->isSilent()
						&& !isHidden) {
					QJsonObject notif;
					notif[u"peerId"_q] = QString::number(peer->id.value);
					notif[u"topicRootId"_q] = QString::number(
						item->topicRootId().bare);
					notif[u"msgId"_q] = QString::number(item->id.bare);
					notif[u"title"_q] = peer->name();
					notif[u"senderName"_q] = item->from()->name();
					notif[u"preview"_q] = item->notificationText().text;
					notif[u"isGroup"_q] =
						(peer->isChat() || peer->isMegagroup());
					notif[u"isChannel"_q] = peer->isBroadcast();
					notif[u"isMuted"_q] = isMuted;
					PostJsonEvent("in_app_notification", ToUtf8Json(notif));
				}
			}
		}, _sessionLifetime);

		_session->data().itemDataChanges(
		) | rpl::on_next([this](not_null<HistoryItem*> item) {
			if (_activeHistory && item->history() == _activeHistory) {
				ScheduleHistoryEmit();
			}
		}, _sessionLifetime);

		_session->data().itemRemoved(
		) | rpl::on_next([this](not_null<const HistoryItem*> item) {
			if (_activeHistory && item->history() == _activeHistory) {
				ScheduleHistoryEmit();
			}
		}, _sessionLifetime);

		_session->changes().peerUpdates(
			Data::PeerUpdate::Flag::Photo
		) | rpl::on_next([this](const Data::PeerUpdate &update) {
			const auto raw = update.peer->id.value;
			_avatarViews.erase(raw);
			const auto it = _pendingAvatars.find(raw);
			const bool wasPending = (it != _pendingAvatars.end());
			const auto sizePx = wasPending ? it->second : 88;
			_pendingAvatars.erase(raw);
			const bool isActive = (_activePeerId == update.peer->id);
			const bool isDialog = _emittedDialogPeers.contains(raw);
			if (isActive || isDialog || wasPending) {
				RequestAvatar(static_cast<int64_t>(raw), sizePx);
			}
			if (isActive) {
				EmitPeerInfo();
				if (_activeHistory) {
					ScheduleHistoryEmit();
				}
			}
			if (isDialog) {
				ScheduleDialogsEmit();
			}
		}, _sessionLifetime);

		_session->changes().peerUpdates(
			Data::PeerUpdate::Flag::FullInfo
				| Data::PeerUpdate::Flag::BotCommands
		) | rpl::on_next([this](const Data::PeerUpdate &update) {
			_fullInfoRequestedPeers.erase(update.peer->id.value);
			if (_activePeerId == update.peer->id) {
				EmitPeerInfo();
			}
		}, _sessionLifetime);

		_session->storage().sharedMediaSliceUpdated(
		) | rpl::on_next([this](const Storage::SharedMediaSliceUpdate &update) {
			if (!update.data.count.has_value()) {
				return;
			}
			bool matches = (_activePeerId == update.peerId
				|| _profilePeerId == update.peerId);
			if (!matches && _activePeerId) {
				if (auto *activePeer = _session->data().peerLoaded(_activePeerId)) {
					if (const auto migrated = activePeer->migrateFrom()) {
						matches = (migrated->id == update.peerId);
					}
				}
			}
			if (matches) {
				SchedulePeerInfoEmit();
			}
		}, _sessionLifetime);

		_session->changes().peerUpdates(
			Data::PeerUpdate::Flag::OnlineStatus
		) | rpl::on_next([this](const Data::PeerUpdate &update) {
			if (!_session) {
				return;
			}
			const auto peer = update.peer;
			const auto rawId = peer->id.value;
			bool isOnline = false;
			QString onlineText;
			if (const auto user = peer->asUser()) {
				const auto now = base::unixtime::now();
				isOnline = Data::IsUserOnline(user, now);
				onlineText = user->isBot()
					? u"Bot"_q
					: Data::OnlineText(user, now);
				if (FlutterBridge::AyuIsSpyEnabled() && !user->isBot()) {
					const auto spyIt = _lastSpyOnlineState.find(rawId);
					if (spyIt == _lastSpyOnlineState.end()
							|| spyIt->second != isOnline) {
						_lastSpyOnlineState[rawId] = isOnline;
						FlutterBridge::AyuRecordOnlineHistory(
							_session->userId().bare,
							rawId,
							peer->name().toStdString(),
							isOnline,
							now);
					}
				}
			}
			if (peer->id != _activePeerId
					&& !_emittedDialogPeers.contains(rawId)) {
				return;
			}
			const auto prev = _lastEmittedPeerStatus.find(rawId);
			if (prev != _lastEmittedPeerStatus.end()
					&& prev->second.first == isOnline
					&& prev->second.second == onlineText) {
				return;
			}
			_lastEmittedPeerStatus[rawId] = std::make_pair(isOnline, onlineText);
			QJsonObject st;
			st[u"peerId"_q] = QString::number(rawId);
			st[u"isOnline"_q] = isOnline;
			st[u"onlineText"_q] = onlineText;
			PostJsonEvent("peer_status", ToUtf8Json(st));
			if (_activePeerId == peer->id) {
				EmitPeerInfo();
			}
		}, _sessionLifetime);

		_session->data().sendActionManager().animationUpdated(
		) | rpl::on_next([this](const Data::SendActionManager::AnimationUpdate &upd) {
			if (const auto h = upd.thread->asHistory()) {
				const auto rawId = h->peer->id.value;
				if (h->peer->id != _activePeerId
						&& !_emittedDialogPeers.contains(rawId)) {
					return;
				}
				// Never call sendActionPainter()->updateNeedsAnimating() here:
				// it synchronously fires animationUpdated() and overflows the stack.
				const auto typing = h->sendActionPainter()->actionText();
				const auto prev = _lastEmittedTyping.find(rawId);
				if (prev != _lastEmittedTyping.end() && prev->second == typing) {
					return;
				}
				_lastEmittedTyping[rawId] = typing;
				QJsonObject st;
				st[u"peerId"_q] = QString::number(rawId);
				st[u"typingText"_q] = typing;
				PostJsonEvent("typing_update", ToUtf8Json(st));
			}
		}, _sessionLifetime);

		_session->data().documentLoadProgress(
		) | rpl::on_next([this](not_null<DocumentData*> doc) {
			if (!doc->loading()) {
				InvalidateDocLocalPath(doc->id);
				if (!_flushMediaTimer.isActive()) {
					_flushMediaTimer.callOnce(24);
				}
			}
		}, _sessionLifetime);

		const auto player = Media::Player::instance();
		player->updatedNotifier(
		) | rpl::on_next([this](const auto &state) {
			if (state.id.type() != AudioMsgId::Type::Voice) {
				return;
			}
			const auto ctx = state.id.contextId();
			QJsonObject vp;
			vp[u"peerId"_q] = QString::number(ctx.peer.value);
			vp[u"msgId"_q] = QString::number(ctx.msg.bare);
			vp[u"stopped"_q] = Media::Player::IsStopped(state.state);
			vp[u"playing"_q] = Media::Player::IsActive(state.state);
			vp[u"paused"_q] = Media::Player::IsPaused(state.state);
			const int64 freq = (state.frequency > 0)
				? state.frequency
				: Media::Player::kDefaultFrequency;
			vp[u"positionMs"_q] = static_cast<qint64>(
				(state.position * 1000) / freq);
			vp[u"durationMs"_q] = static_cast<qint64>(
				(state.length * 1000) / freq);
			PostJsonEvent("voice_playback", ToUtf8Json(vp));
		}, _sessionLifetime);

		_session->downloaderTaskFinished(
		) | rpl::on_next([this] {
			InvalidateDocLocalPath(0);
			FlushPendingMedia();
		}, _sessionLifetime);

		_session->data().stickers().updated(
		) | rpl::on_next([this](Data::StickersType type) {
			if (!_pickerPreloaded) {
				if (type == Data::StickersType::Stickers && _activeHistory) {
					_stickerRefreshTimer.callOnce(120);
				}
				return;
			}
			if (type == Data::StickersType::Stickers) {
				EmitStickerSets();
				if (_activeHistory) {
					_stickerRefreshTimer.callOnce(120);
				}
			} else if (type == Data::StickersType::Emoji) {
				EmitCustomEmojiSets();
			}
			if (type == Data::StickersType::Stickers
					|| type == Data::StickersType::Emoji) {
				EmitStickerManager();
			}
		}, _sessionLifetime);

		auto &emojiStatuses = _session->data().emojiStatuses();
		emojiStatuses.recentUpdates(
		) | rpl::on_next([this] {
			EmitEmojiStatuses();
		}, _sessionLifetime);
		emojiStatuses.defaultUpdates(
		) | rpl::on_next([this] {
			EmitEmojiStatuses();
		}, _sessionLifetime);
		emojiStatuses.collectiblesUpdates(
		) | rpl::on_next([this] {
			EmitEmojiStatuses();
		}, _sessionLifetime);
		auto &reactions = _session->data().reactions();
		const auto reemitActiveReactions = [this] {
			if (_activeHistory) {
				LoadAvailableReactions(_activeHistory->peer->id.value);
			}
		};
		rpl::merge(
			reactions.topUpdates(),
			reactions.recentUpdates(),
			reactions.defaultUpdates(),
			reactions.favoriteUpdates()
		) | rpl::on_next(reemitActiveReactions, _sessionLifetime);
		emojiStatuses.statusGroupsValue(
		) | rpl::on_next([this](const Data::EmojiStatuses::Groups &groups) {
			QJsonArray arr;
			for (const auto &group : groups) {
				QJsonObject gObj;
				gObj[u"iconDocId"_q] = group.iconId;
				QJsonArray emoticonsArr;
				for (const auto &em : group.emoticons) {
					emoticonsArr.append(em);
				}
				gObj[u"emoticons"_q] = emoticonsArr;
				QString typeStr = u"normal"_q;
				if (group.type == Ui::EmojiGroupType::Greeting) {
					typeStr = u"greeting"_q;
				} else if (group.type == Ui::EmojiGroupType::Premium) {
					typeStr = u"premium"_q;
				}
				gObj[u"type"_q] = typeStr;
				arr.append(gObj);
			}
			_cachedStatusGroupsJson = std::move(arr);
			EmitEmojiStatuses();
		}, _sessionLifetime);

		_session->changes().peerUpdates(
			Data::PeerUpdate::Flag::EmojiStatus
		) | rpl::on_next([this](const Data::PeerUpdate &update) {
			if (!_session || !update.peer) {
				return;
			}
			if (update.peer == _session->user()) {
				EmitSessionState();
				ScheduleDialogsEmit();
				PostJsonEvent(
					"profile_info",
					ToUtf8Json(BuildPeerInfoObject(update.peer)));
				if (_activePeerId == update.peer->id) {
					EmitPeerInfo();
				}
				EmitEmojiStatuses();
			} else if (update.peer->id == _activePeerId) {
				EmitPeerInfo();
				ScheduleDialogsEmit();
			} else {
				ScheduleDialogsEmit();
			}
		}, _sessionLifetime);

		_session->giftBoxStickersPacks().updated(
		) | rpl::on_next([this] {
			if (_activeHistory) {
				_stickerRefreshTimer.callOnce(120);
			}
		}, _sessionLifetime);

		_session->data().stickers().savedGifsUpdated(
		) | rpl::on_next([this] {
			if (_pickerPreloaded) {
				EmitSavedGifs();
			}
		}, _sessionLifetime);

		_session->data().contactsLoaded().changes(
		) | rpl::on_next([this](bool) {
			EmitContactsList();
		}, _sessionLifetime);

		_session->api().authorizations().listValue(
		) | rpl::on_next([this](const Api::Authorizations::List &list) {
			EmitSessionsList(list);
		}, _sessionLifetime);

		_session->api().blockedPeers().slice(
		) | rpl::on_next([this](const Api::BlockedPeers::Slice &slice) {
			EmitBlockedList(slice);
		}, _sessionLifetime);

		_session->api().selfDestruct().periodDefaultHistoryTTL(
		) | rpl::on_next([this](TimeId) {
			EmitPrivacyTtl();
		}, _sessionLifetime);

		_session->api().selfDestruct().daysAccountTTL(
		) | rpl::on_next([this](int days) {
			_accountTtlDays = days;
			EmitPrivacyTtl();
		}, _sessionLifetime);

		_session->data().notifySettings().exceptionsUpdates(
		) | rpl::on_next([this](Data::DefaultNotify) {
			EmitNotificationsState();
		}, _sessionLifetime);

		_session->data().stories().stealthModeValue(
		) | rpl::on_next([this](const Data::StealthMode &stealth) {
			EmitStoryStealthState(stealth);
		}, _sessionLifetime);

		_session->data().savedMusic().changed(
		) | rpl::on_next([this](PeerId peerId) {
			if (!_session
					|| (_activePeerId != peerId
						&& _profilePeerId != peerId)) {
				return;
			}
			if (auto *peer = _session->data().peerLoaded(peerId)) {
				const auto payload = ToUtf8Json(BuildPeerInfoObject(peer));
				if (_activePeerId == peerId) {
					PostJsonEvent("peer_info", payload);
				}
				if (_profilePeerId == peerId) {
					PostJsonEvent("profile_info", payload);
				}
			} else if (_activePeerId == peerId) {
				EmitPeerInfo();
			}
		}, _sessionLifetime);
	}

	EmitAccountsList();

	EmitSessionState();
	EmitCoreSettings();
	EmitFoldersAndDialogs();
	EmitHistorySlice();
	EmitPeerInfo();
}

void CoreBridgeController::EmitSessionState() {
	QJsonObject obj;
	obj[u"authorized"_q] = (_session != nullptr);
	obj[u"connectionState"_q] = ConnectionStateString(_session);
	if (_session) {
		const auto self = _session->user();
		obj[u"selfId"_q] = QString::number(self->id.value);
		obj[u"selfName"_q] = self->name();
		obj[u"selfFirstName"_q] = self->firstName;
		obj[u"selfLastName"_q] = self->lastName;
		obj[u"selfUsername"_q] = self->username();
		obj[u"selfPhone"_q] = self->phone();
		obj[u"selfBio"_q] = self->about();
		obj[u"selfColorIndex"_q] = static_cast<int>(self->colorIndex());
		obj[u"selfIsPremium"_q] = self->isPremium();
		obj[u"bioLimit"_q] = self->isPremium() ? 140 : 70;
		const auto selfPersonalChannelId = self->personalChannelId()
			? peerFromChannel(self->personalChannelId()).value
			: uint64(0);
		QString selfPersonalChannelTitle;
		if (self->personalChannelId()) {
			if (auto *ch = _session->data().peerLoaded(
					peerFromChannel(self->personalChannelId()))) {
				selfPersonalChannelTitle = ch->name();
			}
		}
		obj[u"selfPersonalChannelId"_q] = QString::number(
			static_cast<qulonglong>(selfPersonalChannelId));
		obj[u"selfPersonalChannelTitle"_q] = selfPersonalChannelTitle;
		const auto bday = self->birthday();
		obj[u"selfBirthdayDay"_q] = bday.valid() ? bday.day() : 0;
		obj[u"selfBirthdayMonth"_q] = bday.valid() ? bday.month() : 0;
		obj[u"selfBirthdayYear"_q] = bday.valid() ? bday.year() : 0;
		obj[u"selfAccentColorIndex"_q] = static_cast<int>(self->colorIndex());
		obj[u"selfProfileColorIndex"_q] = self->colorProfileIndex().has_value()
			? static_cast<int>(*self->colorProfileIndex())
			: -1;
		obj[u"selfBackgroundEmojiId"_q] = QString::number(
			static_cast<qulonglong>(self->backgroundEmojiId()));
		obj[u"selfProfileBackgroundEmojiId"_q] = QString::number(
			static_cast<qulonglong>(self->profileBackgroundEmojiId()));
		const auto selfEmojiStatus = self->emojiStatusId();
		const auto selfEmojiStatusDocId = selfEmojiStatus.collectible
			? selfEmojiStatus.collectible->documentId
			: selfEmojiStatus.documentId;
		obj[u"selfEmojiStatusDocId"_q] = QString::number(
			static_cast<qulonglong>(selfEmojiStatusDocId));
		obj[u"selfEmojiStatusUntil"_q] = static_cast<qint64>(
			_session->data().emojiStatuses().automaticClearAt(self));
		obj[u"selfEmojiStatusCollectibleId"_q] = selfEmojiStatus.collectible
			? QString::number(static_cast<qulonglong>(
				selfEmojiStatus.collectible->id))
			: u"0"_q;
		const auto dcState = _session->account().mtp().dcstate(0);
		if (dcState != MTP::ConnectedState) {
			if (!_connectionTimer.isActive()) {
				_connectionTimer.callOnce(1000);
			}
		} else {
			_connectionTimer.cancel();
		}
	} else {
		_connectionTimer.cancel();
	}
	PostJsonEvent("session_state", ToUtf8Json(obj));
}

void CoreBridgeController::EmitAccountsList() {
	const auto &domain = Core::App().domain();
	if (!domain.started() || domain.accounts().empty()) {
		QJsonObject out;
		out[u"accounts"_q] = QJsonArray();
		PostJsonEvent("accounts_list", ToUtf8Json(out));
		return;
	}
	const auto *activeAcc = &domain.active();
	QJsonArray arr;
	for (const auto &entry : domain.accounts()) {
		if (!entry.account) {
			continue;
		}
		auto *acc = entry.account.get();
		QJsonObject o;
		o[u"index"_q] = entry.index;
		o[u"isActive"_q] = (acc == activeAcc);
		if (acc->sessionExists()) {
			const auto self = acc->session().user();
			o[u"userId"_q] = QString::number(self->id.value);
			o[u"name"_q] = self->name();
			o[u"username"_q] = self->username();
			o[u"phone"_q] = self->phone();
			o[u"colorIndex"_q] = static_cast<int>(self->colorIndex());
			o[u"initials"_q] = PeerInitials(self->name());
			o[u"hasAvatar"_q] = self->hasUserpic();
			o[u"unreadCount"_q] = acc->session().data().unreadBadge();
		} else {
			o[u"userId"_q] = u"0"_q;
			o[u"name"_q] = u"Pending account"_q;
			o[u"username"_q] = QString();
			o[u"phone"_q] = QString();
			o[u"colorIndex"_q] = entry.index;
			o[u"initials"_q] = u"?"_q;
			o[u"hasAvatar"_q] = false;
			o[u"unreadCount"_q] = 0;
		}
		arr.append(o);
	}
	QJsonObject out;
	out[u"accounts"_q] = arr;
	PostJsonEvent("accounts_list", ToUtf8Json(out));
}

} // namespace FlutterBridge::detail


namespace FlutterBridge {

using namespace detail;

void DispatchOnQtMain(std::function<void()> fn) {
	if (!fn || gBridgeShuttingDown.load(std::memory_order_acquire)) {
		return;
	}
	crl::on_main([fn = std::move(fn)] {
		if (!gBridgeShuttingDown.load(std::memory_order_acquire)) {
			fn();
		}
	});
}

void DispatchPingOnQtMain(
		uint64_t seq,
		int64_t clientTsUs,
		std::function<void(PingReply)> onReply) {
	if (!onReply || gBridgeShuttingDown.load(std::memory_order_acquire)) {
		return;
	}
	crl::on_main([seq, clientTsUs, onReply = std::move(onReply)] {
		if (gBridgeShuttingDown.load(std::memory_order_acquire)) {
			return;
		}
		auto *app = QCoreApplication::instance();
		PingReply reply;
		reply.seq = seq;
		reply.clientTsUs = clientTsUs;
		reply.qtTsUs = SteadyNowUs();
		reply.onMainThread = app && (QThread::currentThread() == app->thread());
		reply.qtVersion = qVersion();
		reply.platformName = QGuiApplication::platformName().toStdString();
		onReply(std::move(reply));
	});
}

void ShutdownCoreBridge() {
	gBridgeShuttingDown.store(true, std::memory_order_release);
	auto destroyFn = [] {
		if (gController) {
			gController->Shutdown();
			gController.reset();
		}
		ResetAllGpuTextureSlots();
	};
	auto *app = QCoreApplication::instance();
	if (app && QThread::currentThread() == app->thread()) {
		destroyFn();
	} else {
		crl::on_main(std::move(destroyFn));
	}
}

void DispatchRequestInitialState() {
	DispatchOnQtMain([] {
		if (auto *c = TryController()) {
			c->RequestInitialState();
		}
	});
}

void DispatchSetCoreSetting(std::string keyUtf8, std::string valueUtf8) {
	DispatchOnQtMain([keyUtf8 = std::move(keyUtf8), valueUtf8 = std::move(valueUtf8)] {
		if (auto *c = TryController()) {
			c->SetCoreSetting(keyUtf8, valueUtf8);
		}
	});
}

void DispatchLoadAccounts() {
	DispatchOnQtMain([] {
		if (auto *c = TryController()) {
			c->LoadAccounts();
		}
	});
}

void DispatchSwitchAccount(int32_t index) {
	DispatchOnQtMain([index] {
		if (auto *c = TryController()) {
			c->SwitchAccount(index);
		}
	});
}

void DispatchEncodeQr(std::string textUtf8) {
	DispatchOnQtMain([textUtf8 = std::move(textUtf8)] {
		if (auto *c = TryController()) {
			c->EncodeQr(QString::fromStdString(textUtf8));
		}
	});
}

void DispatchLoadStarGiftCatalog() {
	DispatchOnQtMain([] {
		if (auto *c = TryController()) {
			c->LoadStarGiftCatalog();
		}
	});
}

void DispatchSendStarGift(
		uint64_t peerIdRaw,
		uint64_t giftId,
		std::string messageUtf8,
		bool hideName,
		bool includeUpgrade) {
	DispatchOnQtMain([peerIdRaw, giftId, messageUtf8 = std::move(messageUtf8),
			hideName, includeUpgrade] {
		if (auto *c = TryController()) {
			c->SendStarGift(
				peerIdRaw,
				giftId,
				messageUtf8,
				hideName,
				includeUpgrade);
		}
	});
}

void DispatchManageStarGift(
		uint64_t peerIdRaw,
		std::string savedIdUtf8,
		std::string actionUtf8) {
	DispatchOnQtMain([peerIdRaw, savedIdUtf8 = std::move(savedIdUtf8),
			actionUtf8 = std::move(actionUtf8)] {
		if (auto *c = TryController()) {
			c->ManageStarGift(peerIdRaw, savedIdUtf8, actionUtf8);
		}
	});
}

void DispatchLoadWalletState() {
	DispatchOnQtMain([] {
		if (auto *c = TryController()) {
			c->LoadWalletState();
		}
	});
}

void DispatchWalletEstimateFee(
		std::string destinationUtf8,
		int64_t amountNano,
		std::string commentUtf8) {
	DispatchOnQtMain([destinationUtf8 = std::move(destinationUtf8),
			amountNano, commentUtf8 = std::move(commentUtf8)] {
		if (auto *c = TryController()) {
			c->WalletEstimateFee(destinationUtf8, amountNano, commentUtf8);
		}
	});
}

void DispatchWalletSend(
		std::string destinationUtf8,
		int64_t amountNano,
		std::string commentUtf8) {
	DispatchOnQtMain([destinationUtf8 = std::move(destinationUtf8),
			amountNano, commentUtf8 = std::move(commentUtf8)] {
		if (auto *c = TryController()) {
			c->WalletSend(destinationUtf8, amountNano, commentUtf8);
		}
	});
}

void DispatchOpenNativeWallet() {
	DispatchOnQtMain([] {
		if (auto *c = TryController()) {
			c->OpenNativeWallet();
		}
	});
}

void DispatchPinDialogInFolder(
		uint64_t peerIdRaw,
		int32_t filterId,
		bool pinned) {
	DispatchOnQtMain([peerIdRaw, filterId, pinned] {
		if (auto *c = TryController()) {
			c->PinDialogInFolder(peerIdRaw, filterId, pinned);
		}
	});
}

void DispatchReorderFolders(std::string idsCsv) {
	DispatchOnQtMain([idsCsv = std::move(idsCsv)] {
		if (auto *c = TryController()) {
			c->ReorderFolders(idsCsv);
		}
	});
}

void DispatchExportFolderLink(int32_t filterId, std::string title) {
	DispatchOnQtMain([filterId, title = std::move(title)] {
		if (auto *c = TryController()) {
			c->ExportFolderLink(filterId, title);
		}
	});
}

void DispatchCheckFolderLink(std::string slug) {
	DispatchOnQtMain([slug = std::move(slug)] {
		if (auto *c = TryController()) {
			c->CheckFolderLink(slug);
		}
	});
}

void DispatchJoinFolderLink(std::string slug) {
	DispatchOnQtMain([slug = std::move(slug)] {
		if (auto *c = TryController()) {
			c->JoinFolderLink(slug);
		}
	});
}

void DispatchLoadSavedSublists() {
	DispatchOnQtMain([] {
		if (auto *c = TryController()) {
			c->LoadSavedSublists();
		}
	});
}

void DispatchSetArchiveAndMute(bool enabled) {
	DispatchOnQtMain([enabled] {
		if (auto *c = TryController()) {
			c->SetArchiveAndMute(enabled);
		}
	});
}

uint64_t ActivePeerIdRaw() {
	if (detail::gBridgeShuttingDown.load(std::memory_order_acquire)
			|| !detail::gController) {
		return 0;
	}
	return detail::gController->activePeerIdRaw();
}

bool ShouldHideHostOnClose() {
	const auto mode = Core::App().settings().workMode();
	return (mode == Core::Settings::WorkMode::WindowAndTray)
		|| (mode == Core::Settings::WorkMode::TrayOnly);
}

void DispatchOpenChatTarget(
		int64_t peerIdRaw,
		int64_t topicRootId,
		int64_t msgId) {
	DispatchOnQtMain([peerIdRaw, topicRootId, msgId] {
		if (auto *c = TryController()) {
			if (topicRootId > 0) {
				c->OpenForumTopic(peerIdRaw, topicRootId);
			} else if (msgId > 0) {
				c->JumpToMessage(peerIdRaw, msgId);
			} else {
				c->OpenChat(peerIdRaw);
			}
			QJsonObject out;
			out[u"peerId"_q] = QString::number(
				static_cast<qulonglong>(peerIdRaw));
			out[u"topicRootId"_q] = QString::number(topicRootId);
			out[u"msgId"_q] = QString::number(msgId);
			PostJsonEvent("open_chat_target", detail::ToUtf8Json(out));
		}
	});
}

void DispatchStorageAction(std::string jsonUtf8) {
	DispatchOnQtMain([jsonUtf8 = std::move(jsonUtf8)] {
		if (auto *c = TryController()) {
			c->StorageAction(jsonUtf8);
		}
	});
}

void DispatchProxyAction(std::string jsonUtf8) {
	DispatchOnQtMain([jsonUtf8 = std::move(jsonUtf8)] {
		if (auto *c = TryController()) {
			c->ProxyAction(jsonUtf8);
		}
	});
}

void DispatchSetAutoLock(int32_t seconds) {
	DispatchOnQtMain([seconds] {
		if (auto *c = TryController()) {
			c->SetAutoLock(seconds);
		}
	});
}

void DispatchCloudPasswordExtra(std::string jsonUtf8) {
	DispatchOnQtMain([jsonUtf8 = std::move(jsonUtf8)] {
		if (auto *c = TryController()) {
			c->CloudPasswordExtra(jsonUtf8);
		}
	});
}

void DispatchLoadWebsites() {
	DispatchOnQtMain([] {
		if (auto *c = TryController()) {
			c->LoadWebsites();
		}
	});
}

void DispatchTerminateWebsite(uint64_t hash, bool blockBot) {
	DispatchOnQtMain([hash, blockBot] {
		if (auto *c = TryController()) {
			c->TerminateWebsite(hash, blockBot);
		}
	});
}

void DispatchSensitiveContentAction(int32_t action, bool enabled) {
	DispatchOnQtMain([action, enabled] {
		if (auto *c = TryController()) {
			c->SensitiveContentAction(action, enabled);
		}
	});
}

void DispatchGlobalPrivacyAction(std::string jsonUtf8) {
	DispatchOnQtMain([jsonUtf8 = std::move(jsonUtf8)] {
		if (auto *c = TryController()) {
			c->GlobalPrivacyAction(jsonUtf8);
		}
	});
}

void DispatchPasskeysAction(std::string jsonUtf8) {
	DispatchOnQtMain([jsonUtf8 = std::move(jsonUtf8)] {
		if (auto *c = TryController()) {
			c->PasskeysAction(jsonUtf8);
		}
	});
}

void DispatchBusinessAction(std::string jsonUtf8) {
	DispatchOnQtMain([jsonUtf8 = std::move(jsonUtf8)] {
		if (auto *c = TryController()) {
			c->BusinessAction(jsonUtf8);
		}
	});
}

void DispatchSpellcheckAction(std::string jsonUtf8) {
	DispatchOnQtMain([jsonUtf8 = std::move(jsonUtf8)] {
		if (auto *c = TryController()) {
			c->SpellcheckAction(jsonUtf8);
		}
	});
}

void DispatchHotkeysAction(std::string jsonUtf8) {
	DispatchOnQtMain([jsonUtf8 = std::move(jsonUtf8)] {
		if (auto *c = TryController()) {
			c->HotkeysAction(jsonUtf8);
		}
	});
}

void DispatchSetDownloadBoost(int32_t level) {
	DispatchOnQtMain([level] {
		if (auto *c = TryController()) {
			c->SetDownloadBoost(level);
		}
	});
}

void DispatchSaveMediaToPath(
		int64_t peerIdRaw,
		int64_t msgId,
		std::string destPathUtf8) {
	DispatchOnQtMain([peerIdRaw, msgId, destPathUtf8 = std::move(destPathUtf8)] {
		if (auto *c = TryController()) {
			c->SaveMediaToPath(peerIdRaw, msgId, destPathUtf8);
		}
	});
}

} // namespace FlutterBridge
