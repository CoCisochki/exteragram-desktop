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
#include "flutter_bridge/core/core_internal.h"

namespace FlutterBridge::detail {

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
	std::string hostInfo = "{\"gpuHint\":\"" + EscapeTextureJsonKey(HostGetGpuHint()) + "\"";
	if (const auto totalRamMb = HostGetTotalRamMb(); totalRamMb > 0) {
		hostInfo += ",\"totalRamMb\":" + std::to_string(totalRamMb);
	}
	hostInfo += '}';
	PostJsonEvent("host_info", hostInfo);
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
	if (_controllerAliveToken) {
		*_controllerAliveToken = false;
	}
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

} // namespace FlutterBridge
