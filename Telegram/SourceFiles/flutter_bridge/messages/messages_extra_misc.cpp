#include "flutter_bridge/messages/messages_internal.h"
#include "flutter_bridge/bridge_controller.h"
#include "flutter_bridge/secret_chats/secret_chats_bridge.h"

#include "api/api_editing.h"
#include "api/api_statistics_data_deserialize.h"
#include "base/call_delayed.h"
#include "chat_helpers/stickers_dice_pack.h"
#include "chat_helpers/stickers_gift_box_pack.h"
#include "core/local_url_handlers.h"
#include "data/data_auto_download.h"
#include "data/data_download_manager.h"
#include "data/data_message_reactions.h"
#include "data/data_saved_messages.h"
#include "data/data_statistics.h"
#include "data/data_statistics_chart.h"
#include "data/data_todo_list.h"
#include "history/history_unread_things.h"
#include "main/main_session_settings.h"

#include <QtCore/QFileInfo>
#include <QtCore/QRegularExpression>
#include <QtCore/QUrl>
#include <QtCore/QUrlQuery>
#include <cmath>

namespace FlutterBridge::detail {

bool HandleExtraMiscAction(
		CoreBridgeController &ctrl,
		const QJsonObject &obj,
		const QString &action,
		const ExtraActionContext &ctx) {
	auto *const ctrlPtr = &ctrl;
	const auto alive = ctx.alive;
	auto *capturedSession = ctx.capturedSession;

	if (action == u"delete_own_messages"_q) {
		const auto peerIdRaw = ParseJsonU64(obj, u"peerId"_q);
		auto *peer = ResolvePeerForBridge((*ctx.session), peerIdRaw);
		if (!HasValidPeerInput(peer)) {
			return true;
		}
		const auto targetPeerId = peer->id;
		if (auto *channel = peer->asChannel();
				channel && channel->isMegagroup() && channel->canDeleteMessages()) {
			(*ctx.session)->api().deleteAllFromParticipant(channel, (*ctx.session)->user());
			QJsonObject res;
			res[u"ok"_q] = true;
			res[u"action"_q] = u"delete_own_messages"_q;
			PostJsonEvent("wave5_action_result", ToUtf8Json(res));
			return true;
		}
		const auto collected = std::make_shared<std::vector<MsgId>>();
		const auto removeNext = std::make_shared<Fn<void(int)>>();
		const auto requestNext = std::make_shared<Fn<void(MsgId)>>();
		const auto removeNextWeak = std::weak_ptr<Fn<void(int)>>(removeNext);
		const auto requestNextWeak = std::weak_ptr<Fn<void(MsgId)>>(requestNext);
		const auto finish = [
			ctrlPtr, ctx,
			alive,
			capturedSession,
			removeNextWeak,
			requestNextWeak
		](int deletedTotal) {
			crl::on_main([
				ctrlPtr, ctx,
				alive,
				capturedSession,
				removeNextWeak,
				requestNextWeak,
				deletedTotal
			] {
				if (auto rn = removeNextWeak.lock()) {
					*rn = nullptr;
				}
				if (auto req = requestNextWeak.lock()) {
					*req = nullptr;
				}
				if (!*alive || (*ctx.session) != capturedSession || !(*ctx.session)) {
					return;
				}
				ctrlPtr->ScheduleDialogsEmit();
				QJsonObject res;
				res[u"ok"_q] = true;
				res[u"action"_q] = u"delete_own_messages"_q;
				res[u"count"_q] = deletedTotal;
				PostJsonEvent("wave5_action_result", ToUtf8Json(res));
			});
		};
		*removeNext = [
			ctx,
			alive,
			capturedSession,
			targetPeerId,
			collected,
			removeNextWeak,
			requestNextWeak,
			finish
		](int index) {
			auto rn = removeNextWeak.lock();
			auto req = requestNextWeak.lock();
			if (!*alive || (*ctx.session) != capturedSession || !(*ctx.session)) {
				if (rn) {
					*rn = nullptr;
				}
				if (req) {
					*req = nullptr;
				}
				return;
			}
			auto *loadedPeer = (*ctx.session)->data().peerLoaded(targetPeerId);
			if (!HasValidPeerInput(loadedPeer) || index >= int(collected->size())) {
				finish(index);
				return;
			}
			const int count = std::min<int>(100, int(collected->size()) - index);
			QVector<MTPint> ids;
			ids.reserve(count);
			for (int i = 0; i < count; ++i) {
				ids.push_back(MTP_int((*collected)[index + i].bare));
			}
			const auto onBatchDone = [
				ctx,
				alive,
				capturedSession,
				targetPeerId,
				ids,
				index,
				count,
				rn,
				req,
				finish
			](const MTPmessages_AffectedMessages &result) {
				if (!*alive || (*ctx.session) != capturedSession || !(*ctx.session)) {
					if (rn) {
						*rn = nullptr;
					}
					if (req) {
						*req = nullptr;
					}
					return;
				}
				auto *p = (*ctx.session)->data().peerLoaded(targetPeerId);
				if (!p) {
					finish(index);
					return;
				}
				(*ctx.session)->api().applyAffectedMessages(p, result);
				if (auto *history = (*ctx.session)->data().historyLoaded(targetPeerId)) {
					std::vector<not_null<HistoryItem*>> remove;
					for (const auto &id : ids) {
						history->rememberDeletedMessage(id.v);
						if (const auto item = (*ctx.session)->data().message(targetPeerId, id.v)) {
							remove.push_back(item);
						}
					}
					if (!remove.empty()) {
						(*ctx.session)->data().notifyItemsAboutToBeDestroyed(remove);
						for (const auto &item : remove) {
							item->destroy();
						}
						history->requestChatListMessage();
					}
				}
				const int nextIdx = index + count;
				base::call_delayed(350, capturedSession, [
					ctx,
					alive,
					capturedSession,
					rn,
					req,
					nextIdx
				] {
					if (!*alive || (*ctx.session) != capturedSession || !(*ctx.session)) {
						if (rn) {
							*rn = nullptr;
						}
						if (req) {
							*req = nullptr;
						}
						return;
					}
					if (rn && *rn) {
						(*rn)(nextIdx);
					} else if (req) {
						*req = nullptr;
					}
				});
			};
			const auto onBatchFail = [
				ctx,
				alive,
				capturedSession,
				finish,
				index
			](const MTP::Error &) {
				if (!*alive || (*ctx.session) != capturedSession || !(*ctx.session)) {
					return;
				}
				finish(index);
			};
			if (auto *ch = loadedPeer->asChannel()) {
				(*ctx.session)->api().request(MTPchannels_DeleteMessages(
					ch->inputChannel(),
					MTP_vector<MTPint>(ids)
				)).done(onBatchDone).fail(onBatchFail).send();
			} else {
				using DFlag = MTPmessages_DeleteMessages::Flag;
				(*ctx.session)->api().request(MTPmessages_DeleteMessages(
					MTP_flags(DFlag::f_revoke),
					MTP_vector<MTPint>(ids)
				)).done(onBatchDone).fail(onBatchFail).send();
			}
		};
		*requestNext = [
			ctx,
			alive,
			capturedSession,
			targetPeerId,
			collected,
			requestNextWeak,
			removeNextWeak
		](MsgId from) {
			auto req = requestNextWeak.lock();
			auto rn = removeNextWeak.lock();
			if (!*alive || (*ctx.session) != capturedSession || !(*ctx.session)) {
				if (req) {
					*req = nullptr;
				}
				if (rn) {
					*rn = nullptr;
				}
				return;
			}
			auto *loadedPeer = (*ctx.session)->data().peerLoaded(targetPeerId);
			if (!HasValidPeerInput(loadedPeer)) {
				if (req) {
					*req = nullptr;
				}
				if (rn) {
					*rn = nullptr;
				}
				return;
			}
			using SFlag = MTPmessages_Search::Flag;
			(*ctx.session)->api().request(MTPmessages_Search(
				MTP_flags(SFlag::f_from_id),
				loadedPeer->input(),
				MTP_string(),
				MTP_inputPeerSelf(),
				MTPInputPeer(),
				MTPVector<MTPReaction>(),
				MTP_int(0),
				MTP_inputMessagesFilterEmpty(),
				MTP_int(0),
				MTP_int(0),
				MTP_int(from.bare),
				MTP_int(0),
				MTP_int(100),
				MTP_int(0),
				MTP_int(0),
				MTP_long(0)
			)).done([
				ctx,
				alive,
				capturedSession,
				targetPeerId,
				collected,
				req,
				rn
			](const MTPmessages_Messages &result) {
				if (!*alive || (*ctx.session) != capturedSession || !(*ctx.session)) {
					if (req) {
						*req = nullptr;
					}
					if (rn) {
						*rn = nullptr;
					}
					return;
				}
				const QVector<MTPMessage> *msgs = nullptr;
				result.match([&](const MTPDmessages_messages &d) {
					msgs = &d.vmessages().v;
				}, [&](const MTPDmessages_messagesSlice &d) {
					msgs = &d.vmessages().v;
				}, [&](const MTPDmessages_channelMessages &d) {
					msgs = &d.vmessages().v;
				}, [](const MTPDmessages_messagesNotModified &) {});
				MsgId minId = 0;
				int batchCount = 0;
				if (msgs) {
					for (const auto &tlMsg : *msgs) {
						MsgId mid = 0;
						tlMsg.match([&](const MTPDmessage &m) {
							mid = MsgId(m.vid().v);
						}, [&](const MTPDmessageService &m) {
							mid = MsgId(m.vid().v);
						}, [](const MTPDmessageEmpty &) {});
						if (mid.bare > 0) {
							if (minId.bare == 0 || mid < minId) {
								minId = mid;
							}
							collected->push_back(mid);
							++batchCount;
						}
					}
				}
				if (batchCount >= 100 && minId.bare > 1) {
					if (req && *req) {
						(*req)(MsgId(minId.bare - 1));
					}
				} else if (rn && *rn) {
					(*rn)(0);
				}
			}).fail([
				ctx,
				alive,
				capturedSession,
				req,
				rn
			](const MTP::Error &) {
				if (!*alive || (*ctx.session) != capturedSession || !(*ctx.session)) {
					if (req) {
						*req = nullptr;
					}
					if (rn) {
						*rn = nullptr;
					}
					return;
				}
				if (rn && *rn) {
					(*rn)(0);
				} else if (req) {
					*req = nullptr;
				}
			}).send();
		};
		(*requestNext)(MsgId(0));
		return true;
	}

	if (action == u"load_downloads"_q || action == u"downloads_clear"_q) {
		auto &dm = Core::App().downloadManager();
		if (action == u"downloads_clear"_q) {
			dm.clearIfFinished();
		}
		QJsonArray items;
		for (const auto *id : dm.loadingList()) {
			const auto item = id->object.item;
			QJsonObject o;
			o[u"peerId"_q] = QString::number(item->history()->peer->id.value);
			o[u"peerTitle"_q] = item->history()->peer->name();
			o[u"msgId"_q] = QString::number(item->id.bare);
			o[u"path"_q] = id->path;
			QString fname = QFileInfo(id->path).fileName();
			if (fname.isEmpty() && id->object.document) {
				fname = id->object.document->filename();
			}
			o[u"fileName"_q] = fname.isEmpty() ? u"Downloading..."_q : fname;
			o[u"ready"_q] = static_cast<qint64>(id->ready);
			o[u"total"_q] = static_cast<qint64>(id->total);
			o[u"done"_q] = id->done;
			o[u"started"_q] = static_cast<qint64>(id->started / 1000);
			items.append(o);
		}
		for (const auto *id : dm.loadedList()) {
			QJsonObject o;
			o[u"peerId"_q] = QString::number(id->itemId.peer.value);
			QString pTitle;
			if (auto *p = (*ctx.session)->data().peerLoaded(id->itemId.peer)) {
				pTitle = p->name();
			}
			o[u"peerTitle"_q] = pTitle;
			o[u"msgId"_q] = QString::number(id->itemId.msg.bare);
			o[u"path"_q] = id->path;
			const QString fname = QFileInfo(id->path).fileName();
			o[u"fileName"_q] = fname.isEmpty() ? u"Downloaded file"_q : fname;
			o[u"ready"_q] = static_cast<qint64>(id->size);
			o[u"total"_q] = static_cast<qint64>(id->size);
			o[u"done"_q] = true;
			o[u"started"_q] = static_cast<qint64>(id->started / 1000);
			items.append(o);
		}
		QJsonObject out;
		out[u"items"_q] = items;
		PostJsonEvent("downloads_state", ToUtf8Json(out));
		return true;
	}

	if (action == u"mic_test_toggle"_q) {
		const bool enabled = obj.value(u"enabled"_q).toBool(false);
		(*ctx.micTestTimer).cancel();
		(*ctx.micTestTester).reset();
		(*ctx.micTestDeviceId).reset();
		if (enabled) {
			(*ctx.micTestDeviceId) = std::make_unique<Webrtc::DeviceResolver>(
				&Core::App().mediaDevices(),
				Webrtc::DeviceType::Capture,
				Core::App().settings().captureDeviceIdValue());
			(*ctx.micTestTester) = std::make_unique<Webrtc::AudioInputTester>(
				(*ctx.micTestDeviceId)->value());
			(*ctx.micTestTimer).callEach(75);
		} else {
			QJsonObject o;
			o[u"level"_q] = 0.0;
			PostJsonEvent("mic_test_level", ToUtf8Json(o));
		}
		return true;
	}

	if (action == u"send_text_ex_entities"_q) {
		const auto peerIdRaw = ParseJsonU64(obj, u"peerId"_q);
		const auto textQ = obj.value(u"text"_q).toString();
		if (peerIdRaw == 0 || textQ.trimmed().isEmpty()) {
			return true;
		}
		const auto entitiesJson = obj.value(u"entitiesJson"_q).toString();
		const auto replyToMsgId = ParseJsonI64(obj, u"replyToMsgId"_q);
		const auto topicRootIdRaw = ParseJsonI64(obj, u"topicRootId"_q);
		const auto quoteQ = obj.value(u"quoteText"_q).toString();
		const int quoteOffset = std::max<int>(
			0,
			obj.value(u"quoteOffset"_q).toInt(0));
		const bool silent = obj.value(u"silent"_q).toBool(
			Core::App().settings().sendSilentByDefault());
		const int scheduleDate = obj.value(u"scheduleDate"_q).toInt(0);
		const bool disableWebPreview = obj.value(
			u"disableWebPreview"_q).toBool(false);
		const bool invertMedia = obj.value(u"invertMedia"_q).toBool(false);
		const auto effectId = ParseJsonU64(obj, u"effectId"_q);

		const auto peerId = PeerId(peerIdRaw);
		const auto history = (*ctx.session)->data().history(peerId);
		Api::SendAction sendAction(history);
		sendAction.clearDraft = (scheduleDate <= 0);
		sendAction.options.silent = silent;
		if (scheduleDate > 0) {
			sendAction.options.scheduled = TimeId(scheduleDate);
		}
		sendAction.options.invertCaption = invertMedia;
		if (effectId != 0) {
			sendAction.options.effectId = static_cast<EffectId>(effectId);
		}
		const auto effectiveTopic = (topicRootIdRaw > 0)
			? MsgId(static_cast<int32>(topicRootIdRaw))
			: ((peerId == (*ctx.activePeerId)) ? (*ctx.activeTopicRootId) : MsgId(0));
		if (replyToMsgId > 0 || effectiveTopic > 0 || !quoteQ.isEmpty()) {
			sendAction.replyTo = FullReplyTo{
				.messageId = FullMsgId(
					peerId,
					(replyToMsgId > 0)
						? MsgId(static_cast<int32>(replyToMsgId))
						: effectiveTopic),
				.quote = TextWithEntities{ quoteQ, {} },
				.topicRootId = effectiveTopic,
				.quoteOffset = quoteOffset,
			};
		}
		const auto entities = ParseBridgeEntities(textQ, entitiesJson);
		Api::MessageToSend message(sendAction);
		message.textWithTags = TextWithTags{
			textQ,
			TextUtilities::ConvertEntitiesToTextTags(entities),
		};
		message.webPage.removed = disableWebPreview;
		message.webPage.invert = invertMedia;
		if (scheduleDate <= 0
			&& quoteQ.isEmpty()
			&& entities.empty()
			&& Api::SendDice(message)) {
			return true;
		}
		(*ctx.session)->api().sendMessage(std::move(message));
		if (scheduleDate <= 0 && peerId == (*ctx.activePeerId)) {
			ctrlPtr->ScheduleHistoryEmit();
		}
		return true;
	}

	if (action == u"edit_message_entities"_q) {
		const auto peerIdRaw = ParseJsonU64(obj, u"peerId"_q);
		const auto msgIdRaw = ParseJsonI64(obj, u"msgId"_q);
		const auto textQ = obj.value(u"text"_q).toString();
		if (peerIdRaw == 0 || msgIdRaw <= 0) {
			return true;
		}
		const auto fullId = FullMsgId(
			PeerId(peerIdRaw),
			MsgId(static_cast<int32>(msgIdRaw)));
		auto *item = (*ctx.session)->data().message(fullId);
		if (!item) {
			return true;
		}
		const auto entitiesJson = obj.value(u"entitiesJson"_q).toString();
		TextWithEntities prepared{
			textQ,
			ParseBridgeEntities(textQ, entitiesJson),
		};
		TextUtilities::ParseEntities(
			prepared,
			TextParseLinks
				| TextParseMentions
				| TextParseHashtags
				| TextParseBotCommands
				| TextParseMultiline);
		const auto alive = ctx.alive;
		auto *capturedSession = (*ctx.session);
		if (item->media() && item->media()->allowsEditCaption()) {
			Api::EditCaption(
				item,
				prepared,
				Api::SendOptions{},
				[ctrlPtr, ctx, alive, capturedSession] {
					if (*alive && (*ctx.session) == capturedSession && (*ctx.session)) {
						ctrlPtr->ScheduleHistoryEmit();
					}
				},
				nullptr);
		} else if (!textQ.trimmed().isEmpty()) {
			Api::EditTextMessage(
				item,
				prepared,
				Data::WebPageDraft::FromItem(item),
				Api::SendOptions{},
				[ctrlPtr, ctx, alive, capturedSession](mtpRequestId) {
					if (*alive && (*ctx.session) == capturedSession && (*ctx.session)) {
						ctrlPtr->ScheduleHistoryEmit();
					}
				},
				nullptr,
				false);
		}
		return true;
	}

	if (action == u"load_shared_media_topic"_q) {
		const auto peerIdRaw = ParseJsonU64(obj, u"peerId"_q);
		const auto topicRootIdRaw = ParseJsonI64(obj, u"topicRootId"_q);
		const auto kindStr = obj.value(u"kind"_q).toString(u"photos"_q);
		const auto offsetIdRaw = ParseJsonI64(obj, u"offsetId"_q);
		auto *peer = ResolvePeerForBridge((*ctx.session), peerIdRaw);
		if (!HasValidPeerInput(peer) || topicRootIdRaw <= 0) {
			return true;
		}
		const auto kindUtf8 = kindStr.toStdString();
		const auto mediaType = ParseSharedMediaKind(kindUtf8);
		const auto filter = Api::PrepareSearchFilter(mediaType);
		if (filter.type() == mtpc_inputMessagesFilterEmpty) {
			return true;
		}
		const int mtpOffsetId = static_cast<int>(
			std::clamp<int64_t>(offsetIdRaw, 0, 0x3FFFFFFF));
		const int mtpTopicId = static_cast<int>(
			std::clamp<int64_t>(topicRootIdRaw, 1, 0x3FFFFFFF));
		const auto peerId = peer->id;
		auto *capturedSession = (*ctx.session);
		(*ctx.session)->api().request(MTPmessages_Search(
			MTP_flags(MTPmessages_Search::Flag::f_top_msg_id),
			peer->input(),
			MTP_string(),
			MTP_inputPeerEmpty(),
			MTPInputPeer(),
			MTPVector<MTPReaction>(),
			MTP_int(mtpTopicId),
			filter,
			MTP_int(0),
			MTP_int(0),
			MTP_int(mtpOffsetId),
			MTP_int(0),
			MTP_int(50),
			MTP_int(0),
			MTP_int(0),
			MTP_long(0)
		)).done([ctrlPtr, ctx, alive, capturedSession, peerId, peerIdRaw, topicRootIdRaw, kindStr, mediaType, offsetIdRaw](
				const Api::SearchRequestResult &result) {
			if (!*alive || (*ctx.session) != capturedSession || !(*ctx.session)) {
				return;
			}
			auto *loadedPeer = (*ctx.session)->data().peerLoaded(peerId);
			if (!loadedPeer) {
				return;
			}
			const auto parsed = Api::ParseSearchResult(
				loadedPeer,
				mediaType,
				MsgId(static_cast<int32>(offsetIdRaw)),
				Data::LoadDirection::Before,
				result);
			QJsonArray arr;
			for (const auto &id : parsed.messageIds) {
				if (auto *item = (*ctx.session)->data().message(loadedPeer->id, id)) {
					arr.append(ctrlPtr->SerializeMessage(item, loadedPeer->id));
				}
			}
			QJsonObject out;
			out[u"peerId"_q] = QString::number(static_cast<qulonglong>(peerIdRaw));
			out[u"topicRootId"_q] = QString::number(topicRootIdRaw);
			out[u"kind"_q] = kindStr;
			out[u"fullCount"_q] = parsed.fullCount;
			out[u"messages"_q] = arr;
			PostJsonEvent("shared_media", ToUtf8Json(out));
		}).send();
		return true;
	}

	if (action == u"import_chat_invite"_q) {
		auto hash = obj.value(u"hash"_q).toString().trimmed();
		if (hash.isEmpty()) {
			hash = obj.value(u"arg1"_q).toString().trimmed();
		}
		if (hash.isEmpty()) {
			return true;
		}
		auto *capturedSession = (*ctx.session);
		(*ctx.session)->api().request(MTPmessages_ImportChatInvite(
			MTP_string(hash)
		)).done([ctrlPtr, ctx, alive, capturedSession](
				const MTPmessages_ChatInviteJoinResult &result) {
			if (!*alive || (*ctx.session) != capturedSession || !(*ctx.session)) {
				return;
			}
			PeerData *joinedPeer = nullptr;
			const auto handleUpdates = [&](const MTPUpdates &updates) {
				(*ctx.session)->api().applyUpdates(updates);
				const auto extract = [&](const MTPVector<MTPChat> &chats) {
					if (!chats.v.isEmpty()) {
						joinedPeer = (*ctx.session)->data().processChats(chats);
					}
				};
				updates.match([&](const MTPDupdates &d) {
					extract(d.vchats());
				}, [&](const MTPDupdatesCombined &d) {
					extract(d.vchats());
				}, [](const auto &) {});
			};
			result.match([&](const MTPDmessages_chatInviteJoinResultOk &d) {
				handleUpdates(d.vupdates());
			}, [&](const MTPDmessages_chatInviteJoinResultWebView &d) {
				(*ctx.session)->data().processUsers(d.vusers());
				auto *bot = (*ctx.session)->data().userLoaded(UserId(d.vbot_id().v));
				QJsonObject act;
				act[u"type"_q] = u"invite_webview"_q;
				act[u"botId"_q] = QString::number(d.vbot_id().v);
				act[u"botUsername"_q] = bot ? bot->username() : QString();
				act[u"queryId"_q] = QString::number(d.vquery_id().v);
				PostJsonEvent("deeplink_action", ToUtf8Json(act));
			});
			if (joinedPeer) {
				QJsonObject act;
				act[u"peerId"_q] = QString::number(joinedPeer->id.value);
				act[u"topicRootId"_q] = u"0"_q;
				PostJsonEvent("chat_activated", ToUtf8Json(act));
				ctrlPtr->OpenChat(static_cast<int64_t>(joinedPeer->id.value));
				ctrlPtr->ScheduleDialogsEmit();
			}
		}).fail([alive](const MTP::Error &error) {
			if (!*alive) {
				return;
			}
			QJsonObject act;
			if (error.type() == u"INVITE_REQUEST_SENT"_q) {
				act[u"type"_q] = u"invite_requested"_q;
			} else {
				act[u"type"_q] = u"error"_q;
				act[u"error"_q] = error.type();
			}
			PostJsonEvent("deeplink_action", ToUtf8Json(act));
		}).send();
		return true;
	}

	if (action == u"audio_player_volume"_q) {
		const double current = Core::App().settings().songVolume();
		const double rawVol = obj.value(u"volume"_q).toDouble(current);
		const double clamped = std::isfinite(rawVol)
			? std::clamp(rawVol, 0.0, 1.0)
			: current;
		const bool muted = obj.value(u"muted"_q).toBool(false);
		const double effective = muted ? 0.0 : clamped;
		if (!muted && clamped > 0.0) {
			Core::App().settings().setRememberedSongVolume(clamped);
		}
		Core::App().settings().setSongVolume(effective);
		Media::Player::mixer()->setSongVolume(effective);
		Core::App().saveSettingsDelayed();
		return true;
	}

	if (action == u"save_story_video"_q) {
		const auto peerIdRaw = ParseJsonU64(obj, u"peerId"_q);
		const auto storyIdRaw = ParseJsonI64(obj, u"storyId"_q);
		const auto emitSaveResult = [peerIdRaw, storyIdRaw](
				bool ok,
				const QString &path,
				const QString &error) {
			QJsonObject out;
			out[u"ok"_q] = ok;
			out[u"peerId"_q] = QString::number(
				static_cast<qulonglong>(peerIdRaw));
			out[u"storyId"_q] = static_cast<qint64>(storyIdRaw);
			out[u"path"_q] = path;
			out[u"error"_q] = error;
			PostJsonEvent("story_save_result", ToUtf8Json(out));
		};
		if (peerIdRaw == 0
				|| storyIdRaw <= 0
				|| storyIdRaw > std::numeric_limits<StoryId>::max()) {
			emitSaveResult(false, QString(), u"Invalid story target"_q);
			return true;
		}
		const auto peerId = PeerId(peerIdRaw);
		const auto storyId = static_cast<StoryId>(storyIdRaw);
		const auto looked = (*ctx.session)->data().stories().lookup(
			FullStoryId{ peerId, storyId });
		if (!looked) {
			emitSaveResult(false, QString(), u"Story not found"_q);
			return true;
		}
		auto *doc = (*looked)->document();
		if (!doc) {
			emitSaveResult(false, QString(), u"Story has no video"_q);
			return true;
		}
		auto src = ResolveDocLocalPath(doc);
		if (src.isEmpty()) {
			InvalidateDocLocalPath(doc->id);
			src = ResolveDocLocalPath(doc);
		}
		if (src.isEmpty()) {
			const auto cacheDst = DocCachePathFor(doc);
			if (!cacheDst.isEmpty()) {
				QDir().mkpath(QFileInfo(cacheDst).absolutePath());
			}
			if (!doc->loading()) {
				doc->save(
					Data::FileOriginStory(peerId, storyId),
					cacheDst,
					LoadFromCloudOrLocal,
					false);
			}
			emitSaveResult(
				false,
				QString(),
				u"Story video is not cached yet; download started"_q);
			return true;
		}
		QString downloads = QStandardPaths::writableLocation(
			QStandardPaths::DownloadLocation);
		if (downloads.isEmpty()) {
			downloads = QDir::homePath() + u"/Downloads"_q;
		}
		QDir().mkpath(downloads);
		auto rawName = doc->filename();
		rawName.replace(QLatin1Char('\\'), QLatin1Char('/'));
		auto name = QFileInfo(rawName).fileName();
		name.replace(QRegularExpression(u"[^\\w.\\- ]+"_q), u"_"_q);
		name = name.trimmed();
		const auto ext = QString::fromStdString(ExtensionForDoc(doc, src));
		if (name.isEmpty() || name == u"."_q || name == u".."_q) {
			name = QStringLiteral("story_%1_%2%3")
				.arg(static_cast<qulonglong>(peerId.value))
				.arg(storyId)
				.arg(ext);
		} else if (!name.contains(QLatin1Char('.'))) {
			name += ext;
		}
		auto dst = downloads + QLatin1Char('/') + name;
		if (QFileInfo::exists(dst)) {
			const QFileInfo dfi(name);
			const auto base = dfi.completeBaseName();
			const auto suffix = dfi.suffix().isEmpty()
				? QString()
				: (QLatin1Char('.') + dfi.suffix());
			for (int i = 1; i < 1000 && QFileInfo::exists(dst); ++i) {
				dst = downloads + QStringLiteral("/%1_%2%3")
					.arg(base)
					.arg(i)
					.arg(suffix);
			}
		}
		if (QFileInfo::exists(dst)) {
			emitSaveResult(false, QString(), u"Destination file already exists"_q);
		} else if (QFile::copy(src, dst)) {
			emitSaveResult(true, dst, QString());
		} else {
			emitSaveResult(false, QString(), u"Failed to save story video"_q);
		}
		return true;
	}

	if (action == u"report_content"_q) {
		const auto kind = obj.value(u"kind"_q).toString().trimmed().toLower();
		const auto peerIdRaw = ParseJsonU64(obj, u"peerId"_q);
		const auto msgIdRaw = ParseJsonI64(obj, u"msgId"_q);
		const auto storyIdRaw = ParseJsonI64(obj, u"storyId"_q);
		const auto emitReport = [peerIdRaw, msgIdRaw, storyIdRaw](
				bool ok,
				const QString &kind,
				bool done,
				const QString &error,
				bool commentRequired = false,
				bool commentOptional = false,
				const QString &title = QString(),
				const QJsonArray &options = QJsonArray(),
				const QString &optionHex = QString()) {
			QJsonObject out;
			out[u"ok"_q] = ok;
			out[u"kind"_q] = kind;
			out[u"peerId"_q] = QString::number(
				static_cast<qulonglong>(peerIdRaw));
			out[u"msgId"_q] = static_cast<qint64>(msgIdRaw);
			out[u"storyId"_q] = static_cast<qint64>(storyIdRaw);
			out[u"done"_q] = done;
			out[u"error"_q] = error;
			out[u"commentRequired"_q] = commentRequired;
			out[u"commentOptional"_q] = commentOptional;
			out[u"title"_q] = title;
			out[u"options"_q] = options;
			if (!optionHex.isEmpty()) {
				out[u"optionHex"_q] = optionHex;
			}
			PostJsonEvent("report_result", ToUtf8Json(out));
		};
		auto *peer = ResolvePeerForBridge((*ctx.session), peerIdRaw);
		if (!HasValidPeerInput(peer)) {
			emitReport(false, kind, false, u"Invalid peer"_q);
			return true;
		}
		const auto isValidHex = [](const QString &s) {
			if ((s.size() % 2) != 0) {
				return false;
			}
			for (const auto ch : s) {
				const auto u = ch.unicode();
				const bool isHex = (u >= '0' && u <= '9')
					|| (u >= 'a' && u <= 'f')
					|| (u >= 'A' && u <= 'F');
				if (!isHex) {
					return false;
				}
			}
			return true;
		};
		const auto optionHex = obj.value(u"option"_q).toString().trimmed();
		if (!optionHex.isEmpty() && !isValidHex(optionHex)) {
			emitReport(false, kind, false, u"Invalid report option"_q);
			return true;
		}
		const auto optionBytes = optionHex.isEmpty()
			? QByteArray()
			: QByteArray::fromHex(optionHex.toLatin1());
		if (!optionHex.isEmpty() && optionBytes.isEmpty()) {
			emitReport(false, kind, false, u"Invalid report option"_q);
			return true;
		}
		const auto comment = obj.value(u"comment"_q).toString();
		const auto handleReportResult = [
			ctx, alive, capturedSession, emitReport, kind
		](const MTPReportResult &result) {
			if (!*alive || (*ctx.session) != capturedSession || !(*ctx.session)) {
				return;
			}
			result.match([&](const MTPDreportResultChooseOption &data) {
				QJsonArray opts;
				for (const auto &tl : data.voptions().v) {
					QJsonObject item;
					item[u"text"_q] = qs(tl.data().vtext());
					item[u"optionHex"_q] = QString::fromLatin1(
						tl.data().voption().v.toHex());
					opts.append(item);
				}
				emitReport(
					true, kind, false, QString(), false, false,
					qs(data.vtitle()), opts);
			}, [&](const MTPDreportResultAddComment &data) {
				const bool optional = data.is_optional();
				emitReport(
					true, kind, false, QString(), !optional, optional,
					QString(), QJsonArray(),
					QString::fromLatin1(data.voption().v.toHex()));
			}, [&](const MTPDreportResultReported &) {
				emitReport(true, kind, true, QString());
			});
		};
		const auto handleReportFail = [
			ctx, alive, capturedSession, emitReport, kind
		](const MTP::Error &error) {
			if (!*alive || (*ctx.session) != capturedSession || !(*ctx.session)) {
				return;
			}
			emitReport(false, kind, false, error.type());
		};
		if (kind == u"message"_q) {
			if (msgIdRaw <= 0 || msgIdRaw > std::numeric_limits<int32>::max()) {
				emitReport(false, kind, false, u"Invalid message id"_q);
				return true;
			}
			QVector<MTPint> ids{ MTP_int(static_cast<int32>(msgIdRaw)) };
			(*ctx.session)->api().request(MTPmessages_Report(
				peer->input(),
				MTP_vector<MTPint>(ids),
				MTP_bytes(optionBytes),
				MTP_string(comment)
			)).done(handleReportResult).fail(handleReportFail).send();
			return true;
		}
		if (kind == u"story"_q) {
			if (storyIdRaw <= 0
					|| storyIdRaw > std::numeric_limits<StoryId>::max()) {
				emitReport(false, kind, false, u"Invalid story id"_q);
				return true;
			}
			QVector<MTPint> ids{ MTP_int(static_cast<StoryId>(storyIdRaw)) };
			(*ctx.session)->api().request(MTPstories_Report(
				peer->input(),
				MTP_vector<MTPint>(ids),
				MTP_bytes(optionBytes),
				MTP_string(comment)
			)).done(handleReportResult).fail(handleReportFail).send();
			return true;
		}
		if (kind == u"peer"_q) {
			if (optionHex.isEmpty()) {
				struct PeerReasonOption {
					const char *key;
					const char *label;
				};
				constexpr PeerReasonOption kReasons[] = {
					{ "spam", "Spam" },
					{ "fake", "Fake account" },
					{ "violence", "Violence" },
					{ "child_abuse", "Child abuse" },
					{ "pornography", "Pornography" },
					{ "copyright", "Copyright" },
					{ "illegal_drugs", "Illegal drugs" },
					{ "personal_details", "Personal details" },
					{ "other", "Other" },
				};
				QJsonArray opts;
				for (const auto &r : kReasons) {
					QJsonObject item;
					item[u"text"_q] = QString::fromLatin1(r.label);
					item[u"optionHex"_q] = QString::fromLatin1(
						QByteArray(r.key).toHex());
					opts.append(item);
				}
				emitReport(
					true, kind, false, QString(), false, false,
					u"Report"_q, opts);
				return true;
			}
			const auto reasonKey = QString::fromLatin1(optionBytes).trimmed().toLower();
			std::optional<MTPreportReason> reason;
			if (reasonKey == u"spam"_q) reason = MTP_inputReportReasonSpam();
			else if (reasonKey == u"fake"_q) reason = MTP_inputReportReasonFake();
			else if (reasonKey == u"violence"_q) reason = MTP_inputReportReasonViolence();
			else if (reasonKey == u"child_abuse"_q) reason = MTP_inputReportReasonChildAbuse();
			else if (reasonKey == u"pornography"_q) reason = MTP_inputReportReasonPornography();
			else if (reasonKey == u"copyright"_q) reason = MTP_inputReportReasonCopyright();
			else if (reasonKey == u"illegal_drugs"_q) reason = MTP_inputReportReasonIllegalDrugs();
			else if (reasonKey == u"personal_details"_q) reason = MTP_inputReportReasonPersonalDetails();
			else if (reasonKey == u"other"_q) reason = MTP_inputReportReasonOther();
			if (!reason) {
				emitReport(false, kind, false, u"Unknown report reason"_q);
				return true;
			}
			(*ctx.session)->api().request(MTPaccount_ReportPeer(
				peer->input(),
				*reason,
				MTP_string(comment)
			)).done([ctx, alive, capturedSession, emitReport, kind](const MTPBool &) {
				if (!*alive || (*ctx.session) != capturedSession || !(*ctx.session)) {
					return;
				}
				emitReport(true, kind, true, QString());
			}).fail(handleReportFail).send();
			return true;
		}
		emitReport(false, kind, false, u"Unsupported report kind"_q);
		return true;
	}

	return false;
}

} // namespace FlutterBridge::detail
