#include "flutter_bridge/bridge_controller.h"
#include "flutter_bridge/bridge_frame_push.h"
#include "flutter_bridge/media/media_internal.h"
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
namespace {

struct DownloadProgressThrottle {
	crl::time lastEmitMs = 0;
	double lastProgress = -1.0;
};

std::unordered_map<DocumentId, DownloadProgressThrottle> gDownloadProgressThrottle;

} // namespace

void ResetStoryDocOrder();
void ResetGroupCallTextureSlots();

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
	gDownloadProgressThrottle.clear();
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
	ResetStoryDocOrder();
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
	ResetEmittedPhotoThumbPlaceholders();
	ReleaseActiveVnoteSlot();
	ResetPendingVoiceSeek();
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
	ResetGroupCallTextureSlots();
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
			const bool loading = doc->loading();
			const bool finished = !loading
				&& !doc->cancelled()
				&& (doc->loadedInMediaCache() || !doc->filepath(false).isEmpty());
			const double progress = loading
				? std::clamp(static_cast<double>(doc->progress()), 0.0, 1.0)
				: (finished ? 1.0 : 0.0);
			const auto now = crl::now();
			auto &throttle = gDownloadProgressThrottle[doc->id];
			const double delta = progress - throttle.lastProgress;
			const bool shouldEmit = !loading
				|| throttle.lastProgress < 0.0
				|| (now - throttle.lastEmitMs) >= 150
				|| delta >= 0.02
				|| delta <= -0.02;
			if (shouldEmit) {
				throttle.lastEmitMs = now;
				throttle.lastProgress = progress;
				QJsonObject dp;
				dp[u"docId"_q] = QString::number(doc->id);
				dp[u"progress"_q] = progress;
				dp[u"loading"_q] = loading;
				PostJsonEvent("download_progress", ToUtf8Json(dp));
			}
			if (!loading) {
				gDownloadProgressThrottle.erase(doc->id);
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

} // namespace FlutterBridge::detail
