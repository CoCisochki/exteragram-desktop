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
#include "data/data_saved_sublist.h"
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

bool HandleExtraChatAction(
		CoreBridgeController &ctrl,
		const QJsonObject &obj,
		const QString &action,
		const ExtraActionContext &ctx) {
	auto *const ctrlPtr = &ctrl;
	const auto alive = ctx.alive;
	auto *capturedSession = ctx.capturedSession;

	if (action == u"save_gif"_q) {
		const auto docIdRaw = ParseJsonU64(obj, u"docId"_q);
		const bool saved = obj.value(u"saved"_q).toBool(true);
		const auto emitRes = [docIdRaw, saved](bool ok, const QString &err) {
			QJsonObject out;
			out[u"docId"_q] = QString::number(
				static_cast<qulonglong>(docIdRaw));
			out[u"saved"_q] = saved;
			out[u"ok"_q] = ok;
			out[u"error"_q] = err;
			PostJsonEvent("save_gif_result", ToUtf8Json(out));
		};
		auto *gifDoc = ctrlPtr->LookupDocById(static_cast<DocumentId>(docIdRaw));
		if (!gifDoc || gifDoc->isNull()) {
			emitRes(false, u"DOC_NOT_FOUND"_q);
			return true;
		}
		const DocumentId gifDocId = gifDoc->id;
		(*ctx.session)->api().request(MTPmessages_SaveGif(
			gifDoc->mtpInput(),
			MTP_bool(!saved)
		)).done([ctrlPtr, ctx, alive, capturedSession, gifDocId, saved, emitRes](
				const MTPBool &) {
			if (!*alive || (*ctx.session) != capturedSession || !(*ctx.session)) {
				return;
			}
			auto &stickers = (*ctx.session)->data().stickers();
			auto &savedList = stickers.savedGifsRef();
			if (auto *resolvedDoc = ctrlPtr->LookupDocById(gifDocId);
					resolvedDoc && !resolvedDoc->isNull()) {
				const auto idx = savedList.indexOf(resolvedDoc);
				if (saved) {
					if (idx < 0) {
						savedList.prepend(resolvedDoc);
					} else if (idx > 0) {
						savedList.remove(idx);
						savedList.prepend(resolvedDoc);
					}
				} else if (idx >= 0) {
					savedList.remove(idx);
				}
				stickers.notifySavedGifsUpdated();
			}
			(*ctx.session)->api().updateSavedGifs();
			emitRes(true, QString());
			ctrlPtr->EmitSavedGifs();
		}).fail([alive, emitRes](const MTP::Error &error) {
			if (!*alive) {
				return;
			}
			emitRes(false, error.type());
		}).send();
		return true;
	}

	if (action == u"load_read_participants"_q) {
		const auto peerIdRaw = ParseJsonU64(obj, u"peerId"_q);
		const auto msgId = obj.value(u"msgId"_q).isString()
			? obj.value(u"msgId"_q).toString().toLongLong()
			: static_cast<qint64>(obj.value(u"msgId"_q).toDouble());
		auto *peer = ResolvePeerForBridge((*ctx.session), peerIdRaw);
		const auto emitFail = [peerIdRaw, msgId](const QString &err) {
			QJsonObject out;
			out[u"peerId"_q] = QString::number(
				static_cast<qulonglong>(peerIdRaw));
			out[u"msgId"_q] = static_cast<qint64>(msgId);
			out[u"readers"_q] = QJsonArray();
			out[u"error"_q] = err;
			PostJsonEvent("message_read_participants", ToUtf8Json(out));
		};
		if (!HasValidPeerInput(peer) || msgId <= 0) {
			emitFail(peer ? u"PEER_ID_INVALID"_q : u"INVALID_TARGET"_q);
			return true;
		}
		(*ctx.session)->api().request(MTPmessages_GetMessageReadParticipants(
			peer->input(),
			MTP_int(static_cast<int32>(msgId))
		)).done([ctx, alive, capturedSession, resolvedId = peer->id.value, msgId](
				const MTPVector<MTPReadParticipantDate> &result) {
			if (!*alive || (*ctx.session) != capturedSession || !(*ctx.session)) {
				return;
			}
			QJsonArray readers;
			for (const auto &entry : result.v) {
				const auto &d = entry.data();
				const auto uPeerId = peerFromUser(UserId(d.vuser_id().v));
				auto *p = capturedSession->data().peerLoaded(uPeerId);
				QJsonObject ro;
				ro[u"peerId"_q] = QString::number(
					static_cast<qulonglong>(uPeerId.value));
				ro[u"name"_q] = p
					? p->name()
					: QString::number(static_cast<qulonglong>(d.vuser_id().v));
				ro[u"date"_q] = static_cast<qint64>(d.vdate().v);
				readers.append(ro);
			}
			QJsonObject out;
			out[u"peerId"_q] = QString::number(
				static_cast<qulonglong>(resolvedId));
			out[u"msgId"_q] = static_cast<qint64>(msgId);
			out[u"readers"_q] = readers;
			PostJsonEvent("message_read_participants", ToUtf8Json(out));
		}).fail([alive, emitFail](const MTP::Error &error) {
			if (!*alive) {
				return;
			}
			emitFail(error.type());
		}).send();
		return true;
	}

	auto makeSendAction = [&](
			not_null<PeerData*> targetPeer,
			int64_t topicRaw) -> std::optional<Api::SendAction> {
		History *history = (*ctx.session)->data().history(targetPeer->id);
		Data::Thread *thread = history;
		if (topicRaw > 0) {
			auto *topic = targetPeer->forumTopicFor(
				MsgId(static_cast<int32>(topicRaw)));
			if (!topic) {
				return std::nullopt;
			}
			thread = topic;
		}
		auto sendAction = Api::SendAction(thread);
		sendAction.clearDraft = false;
		return sendAction;
	};

	if (action == u"send_todo"_q) {
		const auto peerIdRaw = ParseJsonU64(obj, u"peerId"_q);
		const auto topicRootIdRaw = ParseJsonI64(obj, u"topicRootId"_q);
		const auto title = obj.value(u"title"_q).toString().trimmed();
		const bool othersCanAppend = obj.value(u"othersCanAppend"_q).toBool(false);
		const bool othersCanComplete = obj.value(u"othersCanComplete"_q).toBool(true);
		const auto emitRes = [peerIdRaw](bool ok, const QString &err) {
			QJsonObject out;
			out[u"peerId"_q] = QString::number(
				static_cast<qulonglong>(peerIdRaw));
			out[u"ok"_q] = ok;
			out[u"error"_q] = err;
			PostJsonEvent("send_todo_result", ToUtf8Json(out));
		};
		auto *peer = ResolvePeerForBridge((*ctx.session), peerIdRaw);
		if (!HasValidPeerInput(peer)) {
			emitRes(false, peer ? u"PEER_ID_INVALID"_q : u"INVALID_TARGET"_q);
			return true;
		}
		if (title.isEmpty()) {
			emitRes(false, u"TITLE_EMPTY"_q);
			return true;
		}
		TodoListData todoData(&(*ctx.session)->data(), FullMsgId());
		todoData.title = TextWithEntities{ title };
		TodoListData::Flags flags;
		if (othersCanAppend) {
			flags |= TodoListData::Flag::OthersCanAppend;
		}
		if (othersCanComplete) {
			flags |= TodoListData::Flag::OthersCanComplete;
		}
		todoData.setFlags(flags);
		int nextItemId = 1;
		for (const auto &entry : obj.value(u"items"_q).toArray()) {
			if (static_cast<int>(todoData.items.size())
				>= TodoListData::kMaxOptions) {
				break;
			}
			const auto itemText = entry.isObject()
				? (entry.toObject().value(u"text"_q).toString().trimmed().isEmpty()
					? entry.toObject().value(u"title"_q).toString().trimmed()
					: entry.toObject().value(u"text"_q).toString().trimmed())
				: entry.toString().trimmed();
			if (itemText.isEmpty()) {
				continue;
			}
			todoData.items.push_back(TodoListItem{
				.text = TextWithEntities{ itemText },
				.id = nextItemId++,
			});
		}
		if (todoData.items.empty()) {
			emitRes(false, u"ITEMS_EMPTY"_q);
			return true;
		}
		auto sendAction = makeSendAction(peer, topicRootIdRaw);
		if (!sendAction) {
			emitRes(false, u"TOPIC_NOT_FOUND"_q);
			return true;
		}
		(*ctx.session)->api().todoLists().create(
			todoData,
			std::move(*sendAction),
			[ctrlPtr, ctx, alive, capturedSession, emitRes] {
				if (!*alive || (*ctx.session) != capturedSession || !(*ctx.session)) {
					return;
				}
				emitRes(true, QString());
				ctrlPtr->ScheduleHistoryEmit();
			},
			[alive, emitRes](const QString &error) {
				if (!*alive) {
					return;
				}
				emitRes(false, error);
			});
		return true;
	}

	if (action == u"send_location"_q) {
		const auto peerIdRaw = ParseJsonU64(obj, u"peerId"_q);
		const auto topicRootIdRaw = ParseJsonI64(obj, u"topicRootId"_q);
		const auto latVal = obj.value(u"lat"_q);
		const auto lonVal = obj.value(u"lon"_q);
		const auto emitRes = [peerIdRaw](bool ok, const QString &err) {
			QJsonObject out;
			out[u"peerId"_q] = QString::number(
				static_cast<qulonglong>(peerIdRaw));
			out[u"ok"_q] = ok;
			out[u"error"_q] = err;
			PostJsonEvent("send_location_result", ToUtf8Json(out));
		};
		auto *peer = ResolvePeerForBridge((*ctx.session), peerIdRaw);
		if (!HasValidPeerInput(peer)) {
			emitRes(false, peer ? u"PEER_ID_INVALID"_q : u"INVALID_TARGET"_q);
			return true;
		}
		if (!latVal.isDouble() || !lonVal.isDouble()) {
			emitRes(false, u"INVALID_COORDINATES"_q);
			return true;
		}
		const double lat = latVal.toDouble();
		const double lon = lonVal.toDouble();
		if (!std::isfinite(lat) || !std::isfinite(lon)
			|| lat < -90.0 || lat > 90.0 || lon < -180.0 || lon > 180.0) {
			emitRes(false, u"INVALID_COORDINATES"_q);
			return true;
		}
		auto sendAction = makeSendAction(peer, topicRootIdRaw);
		if (!sendAction) {
			emitRes(false, u"TOPIC_NOT_FOUND"_q);
			return true;
		}
		Api::SendLocation(std::move(*sendAction), lat, lon);
		emitRes(true, QString());
		ctrlPtr->ScheduleHistoryEmit();
		return true;
	}

	if (action == u"send_contact"_q) {
		const auto peerIdRaw = ParseJsonU64(obj, u"peerId"_q);
		const auto topicRootIdRaw = ParseJsonI64(obj, u"topicRootId"_q);
		const auto targetUserIdRaw = ParseJsonU64(obj, u"targetUserId"_q);
		const auto emitRes = [peerIdRaw, targetUserIdRaw](
				bool ok,
				const QString &err) {
			QJsonObject out;
			out[u"peerId"_q] = QString::number(
				static_cast<qulonglong>(peerIdRaw));
			out[u"targetUserId"_q] = QString::number(
				static_cast<qulonglong>(targetUserIdRaw));
			out[u"ok"_q] = ok;
			out[u"error"_q] = err;
			PostJsonEvent("send_contact_result", ToUtf8Json(out));
		};
		auto *peer = ResolvePeerForBridge((*ctx.session), peerIdRaw);
		if (!HasValidPeerInput(peer)) {
			emitRes(false, peer ? u"PEER_ID_INVALID"_q : u"INVALID_TARGET"_q);
			return true;
		}
		UserData *targetUser = nullptr;
		if (targetUserIdRaw == 0
			|| targetUserIdRaw == (*ctx.session)->userPeerId().value
			|| targetUserIdRaw == static_cast<uint64_t>((*ctx.session)->userId().bare)) {
			targetUser = (*ctx.session)->user();
		} else if (auto *resolved = ResolvePeerForBridge((*ctx.session), targetUserIdRaw)) {
			targetUser = resolved->asUser();
		}
		if (!targetUser) {
			emitRes(false, u"USER_NOT_FOUND"_q);
			return true;
		}
		auto sendAction = makeSendAction(peer, topicRootIdRaw);
		if (!sendAction) {
			emitRes(false, u"TOPIC_NOT_FOUND"_q);
			return true;
		}
		(*ctx.session)->api().shareContact(
			targetUser,
			std::move(*sendAction),
			[ctrlPtr, ctx, alive, capturedSession, emitRes](bool ok) {
				if (!*alive || (*ctx.session) != capturedSession || !(*ctx.session)) {
					return;
				}
				emitRes(ok, ok ? QString() : u"PHONE_UNAVAILABLE"_q);
				if (ok) {
					ctrlPtr->ScheduleHistoryEmit();
				}
			});
		return true;
	}

	if (action == u"send_bot_requested_peer"_q) {
		const auto peerIdRaw = ParseJsonU64(obj, u"peerId"_q);
		auto msgId = ParseJsonI64(obj, u"msgId"_q);
		const int32 buttonId = static_cast<int32>(ParseJsonI64(obj, u"buttonId"_q));
		const auto emitRes = [peerIdRaw](bool ok, const QString &err) {
			QJsonObject out;
			out[u"peerId"_q] = QString::number(
				static_cast<qulonglong>(peerIdRaw));
			out[u"ok"_q] = ok;
			out[u"error"_q] = err;
			PostJsonEvent("send_bot_requested_peer_result", ToUtf8Json(out));
		};
		auto *peer = ResolvePeerForBridge((*ctx.session), peerIdRaw);
		if (!HasValidPeerInput(peer)) {
			emitRes(false, peer ? u"PEER_ID_INVALID"_q : u"INVALID_TARGET"_q);
			return true;
		}
		if (msgId <= 0) {
			if (auto *history = (*ctx.session)->data().historyLoaded(peer->id)) {
				msgId = history->lastKeyboardId.bare;
			}
		}
		if (msgId <= 0) {
			emitRes(false, u"MSG_ID_INVALID"_q);
			return true;
		}
		QVector<MTPInputPeer> inputPeers;
		const auto appendPeer = [&](uint64_t selectedRaw) {
			auto *selected = ResolvePeerForBridge((*ctx.session), selectedRaw);
			if (HasValidPeerInput(selected)) {
				inputPeers.append(selected->input());
			}
		};
		const auto selectedArr = obj.value(u"selectedPeerIds"_q).toArray();
		if (!selectedArr.isEmpty()) {
			for (const auto &entry : selectedArr) {
				const uint64_t raw = entry.isString()
					? entry.toString().toULongLong()
					: static_cast<uint64_t>(entry.toDouble());
				appendPeer(raw);
			}
		} else {
			appendPeer(ParseJsonU64(obj, u"selectedPeerId"_q));
		}
		if (inputPeers.isEmpty()) {
			emitRes(false, u"PEER_ID_INVALID"_q);
			return true;
		}
		using Flag = MTPmessages_SendBotRequestedPeer::Flag;
		(*ctx.session)->api().request(MTPmessages_SendBotRequestedPeer(
			MTP_flags(Flag::f_msg_id),
			peer->input(),
			MTP_int(static_cast<int32>(msgId)),
			MTPstring(),
			MTP_int(buttonId),
			MTP_vector<MTPInputPeer>(inputPeers)
		)).done([ctrlPtr, ctx, alive, capturedSession, emitRes](const MTPUpdates &result) {
			if (!*alive || (*ctx.session) != capturedSession || !(*ctx.session)) {
				return;
			}
			(*ctx.session)->api().applyUpdates(result);
			emitRes(true, QString());
			ctrlPtr->ScheduleHistoryEmit();
		}).fail([alive, emitRes](const MTP::Error &error) {
			if (!*alive) {
				return;
			}
			emitRes(false, error.type());
		}).send();
		return true;
	}

	if (action == u"unpin_all"_q) {
		const auto peerIdRaw = ParseJsonU64(obj, u"peerId"_q);
		const auto topMsgIdRaw = ParseJsonI64(obj, u"topMsgId"_q);
		auto *peer = ResolvePeerForBridge((*ctx.session), peerIdRaw);
		if (!HasValidPeerInput(peer)) {
			return true;
		}
		const auto api = &(*ctx.session)->api();
		const auto peerId = peer->id;
		const auto topicRootId = MsgId(
			static_cast<int32>(std::max<int64_t>(0, topMsgIdRaw)));
		const auto sendRequest = [
				ctx,
				alive,
				capturedSession,
				api,
				peerId,
				topicRootId](auto self) -> void {
			if (!*alive || (*ctx.session) != capturedSession || !(*ctx.session)) {
				return;
			}
			auto *p = (*ctx.session)->data().peerLoaded(peerId);
			if (!p) {
				return;
			}
			using Flag = MTPmessages_UnpinAllMessages::Flag;
			api->request(MTPmessages_UnpinAllMessages(
				MTP_flags(topicRootId ? Flag::f_top_msg_id : Flag(0)),
				p->input(),
				MTP_int(topicRootId.bare),
				MTPInputPeer()
			)).done([
					ctx,
					alive,
					capturedSession,
					api,
					peerId,
					topicRootId,
					self](const MTPmessages_AffectedHistory &result) {
				if (!*alive || (*ctx.session) != capturedSession || !(*ctx.session)) {
					return;
				}
				auto *loadedPeer = (*ctx.session)->data().peerLoaded(peerId);
				if (!loadedPeer) {
					return;
				}
				const auto offset = api->applyAffectedHistory(
					loadedPeer,
					result);
				if (offset > 0) {
					self(self);
				} else {
					if (auto *history = (*ctx.session)->data().historyLoaded(peerId)) {
						history->unpinMessagesFor(topicRootId, PeerId());
					}
					QJsonObject out;
					out[u"peerId"_q] = QString::number(peerId.value);
					out[u"topicRootId"_q] = QString::number(topicRootId.bare);
					out[u"totalCount"_q] = 0;
					out[u"messages"_q] = QJsonArray();
					PostJsonEvent("pinned_messages", ToUtf8Json(out));
				}
			}).send();
		};
		sendRequest(sendRequest);
		return true;
	}

	if (action == u"topic_mute"_q) {
		const auto peerIdRaw = ParseJsonU64(obj, u"peerId"_q);
		const auto rootIdRaw = ParseJsonU64(obj, u"rootId"_q);
		const bool muted = obj.value(u"muted"_q).toBool(false);
		auto *peer = ResolvePeerForBridge((*ctx.session), peerIdRaw);
		auto *topic = (peer && rootIdRaw > 0)
			? peer->forumTopicFor(MsgId(static_cast<int32>(rootIdRaw)))
			: nullptr;
		if (!topic) {
			return true;
		}
		Data::MuteValue mute;
		if (muted) {
			mute.forever = true;
		} else {
			mute.unmute = true;
		}
		(*ctx.session)->data().notifySettings().update(
			topic,
			mute,
			std::nullopt,
			std::nullopt,
			std::nullopt);
		ctrlPtr->EmitForumTopics(peer->id);
		return true;
	}

	if (action == u"load_pinned_messages"_q || action == u"load_pinned"_q) {
		auto peerIdRaw = ParseJsonU64(obj, u"peerId"_q);
		if (peerIdRaw == 0 && (*ctx.activePeerId)) {
			peerIdRaw = (*ctx.activePeerId).value;
		}
		auto topicRootIdRaw = ParseJsonI64(obj, u"topicRootId"_q);
		if (topicRootIdRaw <= 0) {
			topicRootIdRaw = ParseJsonI64(obj, u"arg1"_q);
		}
		if (peerIdRaw != 0) {
			ctrlPtr->LoadPinnedMessages(
				static_cast<int64_t>(peerIdRaw),
				std::max<int64_t>(0, topicRootIdRaw));
		}
		return true;
	}

	if (action == u"load_topic_info"_q) {
		auto peerIdRaw = ParseJsonU64(obj, u"peerId"_q);
		if (peerIdRaw == 0 && (*ctx.activePeerId)) {
			peerIdRaw = (*ctx.activePeerId).value;
		}
		auto topicRootIdRaw = ParseJsonI64(obj, u"topicRootId"_q);
		if (topicRootIdRaw <= 0) {
			topicRootIdRaw = ParseJsonI64(obj, u"arg1"_q);
		}
		if (auto *peer = ResolvePeerForBridge((*ctx.session), peerIdRaw)) {
			const auto topicRootId = MsgId(
				static_cast<int32>(std::max<int64_t>(0, topicRootIdRaw)));
			(*ctx.profilePeerId) = peer->id;
			(*ctx.profileTopicRootId) = topicRootId;
			if (auto *topic = peer->forumTopicFor(topicRootId)) {
				EnsureTopicMessageCountRequested(
					(*ctx.session),
					peer,
					topic,
					alive,
					[ctrlPtr, ctx, alive, capturedSession, targetPeerId = peer->id, topicRootId] {
						if (*alive && (*ctx.session) == capturedSession && (*ctx.session)
							&& (*ctx.profilePeerId) == targetPeerId
							&& (*ctx.profileTopicRootId) == topicRootId) {
							if (auto *p = (*ctx.session)->data().peerLoaded(targetPeerId)) {
								const auto payload = ToUtf8Json(
									ctrlPtr->BuildPeerInfoObject(p, topicRootId));
								PostJsonEvent("topic_info", payload);
								PostJsonEvent("profile_info", payload);
							}
						}
					});
			}
			const auto infoObj = ctrlPtr->BuildPeerInfoObject(peer, topicRootId);
			const auto payload = ToUtf8Json(infoObj);
			PostJsonEvent("topic_info", payload);
			PostJsonEvent("profile_info", payload);
			const auto needsRefresh = infoObj[u"sharedMediaCount"_q].toInt(-1) < 0
				|| infoObj[u"sharedFilesCount"_q].toInt(-1) < 0
				|| infoObj[u"sharedLinksCount"_q].toInt(-1) < 0
				|| infoObj[u"sharedMusicCount"_q].toInt(-1) < 0
				|| infoObj[u"sharedGifsCount"_q].toInt(-1) < 0;
			if (needsRefresh) {
				for (const int delayMs : { 350, 1000 }) {
					base::call_delayed(delayMs, (*ctx.session), [
						ctrlPtr, ctx,
						alive,
						capturedSession,
						targetPeerId = peer->id,
						topicRootId
					] {
						if (!*alive || (*ctx.session) != capturedSession || !(*ctx.session)) {
							return;
						}
						if ((*ctx.profilePeerId) == targetPeerId
							&& (*ctx.profileTopicRootId) == topicRootId) {
							if (auto *p = (*ctx.session)->data().peerLoaded(targetPeerId)) {
								const auto refreshed = ToUtf8Json(
									ctrlPtr->BuildPeerInfoObject(p, topicRootId));
								PostJsonEvent("topic_info", refreshed);
								PostJsonEvent("profile_info", refreshed);
							}
						}
					});
				}
			}
		}
		return true;
	}

	if (action == u"topic_read"_q || action == u"mark_topic_read"_q) {
		const auto peerIdRaw = ParseJsonU64(obj, u"peerId"_q);
		auto rootIdRaw = ParseJsonU64(obj, u"rootId"_q);
		if (rootIdRaw == 0) {
			rootIdRaw = ParseJsonU64(obj, u"topicRootId"_q);
		}
		if (rootIdRaw == 0) {
			rootIdRaw = ParseJsonU64(obj, u"arg1"_q);
		}
		auto *peer = ResolvePeerForBridge((*ctx.session), peerIdRaw);
		auto *topic = (peer && rootIdRaw > 0)
			? peer->forumTopicFor(MsgId(static_cast<int32>(rootIdRaw)))
			: nullptr;
		if (!topic) {
			return true;
		}
		const bool force = obj.value(u"force"_q).toBool(false);
		const auto replies = force ? topic->replies() : nullptr;
		const auto tillBefore = replies
			? replies->computeInboxReadTillFull()
			: MsgId(0);
		const auto lastKnown = force
			? topic->lastKnownServerMessageId()
			: MsgId(0);
		const auto lastItem = (force && IsServerMsgId(lastKnown))
			? (*ctx.session)->data().message(peer->id, lastKnown)
			: nullptr;
		const auto hadUnknownUnread = replies && !replies->unreadCountKnown();
		if (force) {
			FlutterBridge::AyuGrantOneShotRead(peer->id.value);
		}
		topic->readTillEnd();
		if (force) {
			const auto tillAfter = replies
				? replies->computeInboxReadTillFull()
				: MsgId(0);
			const auto armedRead = replies
				&& IsServerMsgId(lastKnown)
				&& (tillAfter > tillBefore
					|| (lastKnown == tillBefore
						&& (hadUnknownUnread || (lastItem && lastItem->out()))));
			if (!armedRead) {
				FlutterBridge::AyuConsumeOneShotRead(peer->id.value);
			}
		}
		ctrlPtr->EmitForumTopics(peer->id);
		return true;
	}

	if (action == u"pin_saved_sublist"_q) {
		const auto peerIdRaw = ParseJsonU64(obj, u"peerId"_q);
		const bool pinned = obj.value(u"pinned"_q).toBool(false);
		const auto emitPinResult = [peerIdRaw, pinned](
				bool ok,
				const QString &error) {
			QJsonObject out;
			out[u"ok"_q] = ok;
			out[u"action"_q] = u"pin_saved_sublist"_q;
			out[u"peerId"_q] = QString::number(
				static_cast<qulonglong>(peerIdRaw));
			out[u"pinned"_q] = pinned;
			out[u"error"_q] = error;
			PostJsonEvent("wave5_action_result", ToUtf8Json(out));
		};
		auto *sublistPeer = ResolvePeerForBridge((*ctx.session), peerIdRaw);
		if (!HasValidPeerInput(sublistPeer)) {
			emitPinResult(false, u"PEER_NOT_FOUND"_q);
			return true;
		}
		const auto sublistPeerId = sublistPeer->id;
		auto &saved = (*ctx.session)->data().savedMessages();
		std::optional<bool> prevPinned;
		if (auto *sl = saved.sublistLoaded(sublistPeer)) {
			prevPinned = sl->isPinnedDialog(FilterId());
			(*ctx.session)->data().setChatPinned(sl, FilterId(), pinned);
		}
		const auto flags = pinned
			? MTPmessages_ToggleSavedDialogPin::Flag::f_pinned
			: MTPmessages_ToggleSavedDialogPin::Flag(0);
		(*ctx.session)->api().request(MTPmessages_ToggleSavedDialogPin(
			MTP_flags(flags),
			MTP_inputDialogPeer(sublistPeer->input())
		)).done([ctrlPtr, ctx, alive, capturedSession, emitPinResult](
				const MTPBool &) {
			if (!*alive || (*ctx.session) != capturedSession || !(*ctx.session)) {
				return;
			}
			(*ctx.session)->data().notifyPinnedDialogsOrderUpdated();
			ctrlPtr->LoadSavedSublists();
			emitPinResult(true, QString());
		}).fail([ctrlPtr, ctx, alive, capturedSession, sublistPeerId, prevPinned, emitPinResult](
				const MTP::Error &error) {
			if (!*alive || (*ctx.session) != capturedSession || !(*ctx.session)) {
				return;
			}
			if (prevPinned.has_value()) {
				if (auto *p = (*ctx.session)->data().peerLoaded(sublistPeerId)) {
					if (auto *sl = (*ctx.session)->data().savedMessages().sublistLoaded(p)) {
						(*ctx.session)->data().setChatPinned(sl, FilterId(), *prevPinned);
					}
				}
			}
			ctrlPtr->LoadSavedSublists();
			emitPinResult(false, error.type());
		}).send();
		ctrlPtr->LoadSavedSublists();
		return true;
	}

	if (action == u"send_media_inverted"_q) {
		const auto peerIdRaw = ParseJsonU64(obj, u"peerId"_q);
		if (peerIdRaw == 0) {
			return true;
		}
		const auto collectPaths = [&](const QString &key) {
			QStringList out;
			for (const auto &v : obj.value(key).toArray()) {
				const auto p = v.toString().trimmed();
				if (!p.isEmpty() && QFileInfo::exists(p)) {
					out.append(p);
					if (out.size() >= 10) {
						break;
					}
				}
			}
			return out;
		};
		const auto photoPaths = collectPaths(u"photoPaths"_q);
		const auto docPaths = collectPaths(u"docPaths"_q);
		if (photoPaths.isEmpty() && docPaths.isEmpty()) {
			return true;
		}
		const auto captionQ = obj.value(u"caption"_q).toString();
		const auto replyToMsgId = ParseJsonI64(obj, u"replyToMsgId"_q);
		const auto topicRootIdRaw = ParseJsonI64(obj, u"topicRootId"_q);
		const bool silent = obj.value(u"silent"_q).toBool(
			Core::App().settings().sendSilentByDefault());
		const bool invertMedia = obj.value(u"invertMedia"_q).toBool(true);
		const auto peerId = PeerId(peerIdRaw);
		const auto history = (*ctx.session)->data().history(peerId);
		const auto effectiveTopic = (topicRootIdRaw > 0
				&& topicRootIdRaw <= std::numeric_limits<int32>::max())
			? MsgId(static_cast<int32>(topicRootIdRaw))
			: ((peerId == (*ctx.activePeerId))
				? (*ctx.activeTopicRootId)
				: MsgId(0));
		const auto validReplyId = (replyToMsgId > 0
				&& replyToMsgId <= std::numeric_limits<int32>::max())
			? MsgId(static_cast<int32>(replyToMsgId))
			: MsgId(0);
		bool captionUsed = false;
		const auto sendBatch = [&](const QStringList &paths, SendMediaType type) {
			if (paths.isEmpty()) {
				return;
			}
			auto list = Storage::PrepareMediaList(
				paths,
				320,
				(*ctx.session)->premium());
			if (list.files.empty()) {
				return;
			}
			if (!captionUsed && !captionQ.trimmed().isEmpty()) {
				list.files.front().caption = TextWithTags{ captionQ, {} };
				captionUsed = true;
			}
			Api::SendAction sendAction(history);
			sendAction.options.silent = silent;
			sendAction.options.invertCaption = invertMedia;
			if (validReplyId > 0 || effectiveTopic > 0) {
				sendAction.replyTo = FullReplyTo{
					.messageId = FullMsgId(
						peerId,
						(validReplyId > 0) ? validReplyId : effectiveTopic),
					.topicRootId = effectiveTopic,
				};
			}
			const auto album = (list.files.size() > 1)
				? std::make_shared<SendingAlbum>()
				: nullptr;
			(*ctx.session)->api().sendFiles(
				std::move(list),
				type,
				album,
				std::move(sendAction));
		};
		sendBatch(photoPaths, SendMediaType::Photo);
		sendBatch(docPaths, SendMediaType::File);
		return true;
	}

	if (action == u"load_saved_sublist_messages"_q) {
		const auto sublistPeerIdRaw = ParseJsonU64(obj, u"sublistPeerId"_q);
		auto *sublistPeer = ResolvePeerForBridge((*ctx.session), sublistPeerIdRaw);
		if (!HasValidPeerInput(sublistPeer)) {
			return true;
		}
		const auto sublistPeerId = sublistPeer->id;
		const int limit = 60;
		using Flag = MTPmessages_GetSavedHistory::Flag;
		(*ctx.session)->api().request(MTPmessages_GetSavedHistory(
			MTP_flags(Flag(0)),
			MTPInputPeer(),
			sublistPeer->input(),
			MTP_int(0),
			MTP_int(0),
			MTP_int(0),
			MTP_int(limit),
			MTP_int(0),
			MTP_int(0),
			MTP_long(0)
		)).done([ctrlPtr, ctx, alive, capturedSession, sublistPeerId, limit](
				const MTPmessages_Messages &result) {
			if (!*alive || (*ctx.session) != capturedSession || !(*ctx.session)) {
				return;
			}
			const auto selfPeerId = (*ctx.session)->userPeerId();
			std::vector<MsgId> msgIds;
			bool hasMoreOlder = false;
			const auto collect = [&](const QVector<MTPMessage> &messages) {
				(*ctx.session)->data().processMessages(
					messages,
					NewMessageType::Existing);
				msgIds.reserve(messages.size());
				for (const auto &tlMsg : messages) {
					tlMsg.match([&](const MTPDmessage &m) {
						msgIds.push_back(MsgId(m.vid().v));
					}, [&](const MTPDmessageService &m) {
						msgIds.push_back(MsgId(m.vid().v));
					}, [](const MTPDmessageEmpty &) {});
				}
			};
			result.match([&](const MTPDmessages_messages &d) {
				(*ctx.session)->data().processUsers(d.vusers());
				(*ctx.session)->data().processChats(d.vchats());
				collect(d.vmessages().v);
			}, [&](const MTPDmessages_messagesSlice &d) {
				(*ctx.session)->data().processUsers(d.vusers());
				(*ctx.session)->data().processChats(d.vchats());
				collect(d.vmessages().v);
				hasMoreOlder = (d.vmessages().v.size() >= limit);
			}, [&](const MTPDmessages_channelMessages &d) {
				(*ctx.session)->data().processUsers(d.vusers());
				(*ctx.session)->data().processChats(d.vchats());
				collect(d.vmessages().v);
				hasMoreOlder = (d.vmessages().v.size() >= limit);
			}, [](const MTPDmessages_messagesNotModified &) {});

			std::stable_sort(
				msgIds.begin(),
				msgIds.end(),
				[](MsgId a, MsgId b) { return a.bare < b.bare; });
			QJsonArray messagesArray;
			for (const auto id : msgIds) {
				if (auto *item = (*ctx.session)->data().message(selfPeerId, id)) {
					messagesArray.append(ctrlPtr->SerializeMessage(item, selfPeerId));
				}
			}
			QJsonObject payload;
			payload[u"peerId"_q] = QString::number(selfPeerId.value);
			payload[u"savedSublistPeerId"_q] =
				QString::number(sublistPeerId.value);
			if (auto *sp = (*ctx.session)->data().peerLoaded(sublistPeerId)) {
				payload[u"savedSublistTitle"_q] = sp->name();
			}
			payload[u"topicRootId"_q] = u"0"_q;
			payload[u"hasMoreOlder"_q] = hasMoreOlder;
			payload[u"hasMoreNewer"_q] = false;
			payload[u"readInboxMaxId"_q] = u"0"_q;
			payload[u"messages"_q] = messagesArray;
			PostJsonEvent("history_slice", ToUtf8Json(payload));
		}).send();
		return true;
	}

	if (action == u"release_custom_emoji"_q) {
		const auto singleId = ParseJsonU64(obj, u"docId"_q);
		if (singleId != 0) {
			ctrlPtr->ReleaseCustomEmoji(static_cast<int64_t>(singleId));
		}
		const auto arr = obj.value(u"docIds"_q).toArray();
		for (const auto &v : arr) {
			uint64_t id = 0;
			if (v.isString()) {
				bool ok = false;
				id = static_cast<uint64_t>(v.toString().toULongLong(&ok));
				if (!ok) {
					id = 0;
				}
			} else if (v.isDouble()) {
				const auto d = v.toDouble();
				if (d > 0) {
					id = static_cast<uint64_t>(d);
				}
			}
			if (id != 0) {
				ctrlPtr->ReleaseCustomEmoji(static_cast<int64_t>(id));
			}
		}
		return true;
	}

	return false;
}

} // namespace FlutterBridge::detail
