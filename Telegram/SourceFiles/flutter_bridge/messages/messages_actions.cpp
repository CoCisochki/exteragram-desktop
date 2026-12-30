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

EntitiesInText ParseBridgeEntities(
		const QString &text,
		const QString &entitiesJsonQ) {
	EntitiesInText entities;
	if (entitiesJsonQ.isEmpty() || entitiesJsonQ == u"[]"_q) {
		return entities;
	}
	const auto doc = QJsonDocument::fromJson(entitiesJsonQ.toUtf8());
	if (!doc.isArray()) {
		return entities;
	}
	for (const auto &val : doc.array()) {
		const auto o = val.toObject();
		const auto typeStr = o[u"type"_q].toString();
		const int offset = o[u"offset"_q].toInt(-1);
		const int length = o[u"length"_q].toInt(0);
		if (offset < 0 || length <= 0 || offset + length > text.size()) {
			continue;
		}
		EntityType etype = EntityType::Invalid;
		QString dataStr = o[u"data"_q].toString();
		if (typeStr == u"bold"_q) {
			etype = EntityType::Bold;
		} else if (typeStr == u"italic"_q) {
			etype = EntityType::Italic;
		} else if (typeStr == u"underline"_q) {
			etype = EntityType::Underline;
		} else if (typeStr == u"strike"_q) {
			etype = EntityType::StrikeOut;
		} else if (typeStr == u"code"_q) {
			etype = EntityType::Code;
		} else if (typeStr == u"pre"_q) {
			etype = EntityType::Pre;
		} else if (typeStr == u"spoiler"_q) {
			etype = EntityType::Spoiler;
		} else if (typeStr == u"blockquote"_q) {
			etype = EntityType::Blockquote;
			const bool collapsed = o[u"collapsed"_q].toBool(false)
				|| dataStr == u"1"_q
				|| dataStr == u"collapsed"_q;
			dataStr = collapsed ? u"1"_q : QString();
		} else if (typeStr == u"custom_url"_q) {
			etype = EntityType::CustomUrl;
		} else if (typeStr == u"mention_name"_q) {
			etype = EntityType::MentionName;
		} else if (typeStr == u"formatted_date"_q) {
			etype = EntityType::FormattedDate;
		} else if (typeStr == u"bank_card"_q) {
			etype = EntityType::BankCard;
		} else if (typeStr == u"ton_address"_q) {
			etype = EntityType::TonAddress;
		} else if (typeStr == u"custom_emoji"_q) {
			bool ok = false;
			const auto docId = dataStr.toULongLong(&ok);
			if (!ok || docId == 0) {
				continue;
			}
			etype = EntityType::CustomEmoji;
			dataStr = Data::SerializeCustomEmojiId(
				static_cast<DocumentId>(docId));
		}
		if (etype != EntityType::Invalid) {
			entities.push_back(EntityInText(etype, offset, length, dataStr));
		}
	}
	std::stable_sort(
		entities.begin(),
		entities.end(),
		[](const EntityInText &a, const EntityInText &b) {
			if (a.offset() != b.offset()) {
				return a.offset() < b.offset();
			}
			return a.length() > b.length();
		});
	return entities;
}

void CoreBridgeController::OpenChat(int64_t peerIdRaw) {
	if (!_session) {
		return;
	}
	if (peerIdRaw == 0) {
		_historyLifetime.destroy();
		_commentReplies.reset();
		_activePeerId = PeerId();
		_activeTopicRootId = 0;
		_isCommentThread = false;
		_historyAroundId = 0;
		_pendingJumpNotifyId = 0;
		_activeHistory = nullptr;
		_lastSliceIds.clear();
		_hasMoreOlder = false;
		_hasMoreNewer = false;
		return;
	}
	const auto peerId = PeerId(static_cast<uint64>(peerIdRaw));
	const auto history = _session->data().history(peerId);
	const auto unreadCount = history->unreadCount();
	const auto inboxReadTill = history->inboxReadTillId();
	const MsgId targetAroundId = (unreadCount > 0 && inboxReadTill.bare > 1)
		? inboxReadTill
		: MsgId(0);
	if (_activePeerId == peerId
		&& _activeTopicRootId == 0
		&& !_isCommentThread
		&& _historyAroundId == targetAroundId
		&& _activeHistory != nullptr) {
		EmitPeerInfo();
		EmitHistorySlice();
		return;
	}
	_activePeerId = peerId;
	_activeTopicRootId = 0;
	_isCommentThread = false;
	_diceRefreshAttempts = 0;
	_historyAroundId = targetAroundId;
	_pendingJumpNotifyId = 0;
	_historyLimitBefore = (targetAroundId > 0) ? 25 : kInitialHistoryLimit;
	_historyLimitAfter = (targetAroundId > 0) ? 30 : 10;
	_activeHistory = history;
	SubscribeHistoryViewer();
	EmitPeerInfo();
}

void CoreBridgeController::OpenForumTopic(
		int64_t peerIdRaw,
		int64_t topicRootIdRaw,
		bool isCommentThread) {
	if (!_session || peerIdRaw == 0) {
		return;
	}
	const auto peerId = PeerId(static_cast<uint64>(peerIdRaw));
	const auto topicId = MsgId(std::max<int64_t>(0, topicRootIdRaw));
	const auto history = _session->data().history(peerId);
	MsgId targetAroundId = 0;
	if (!isCommentThread && topicId > 0 && history->peer->isForum()) {
		if (auto *forum = history->peer->forum()) {
			if (auto *topic = forum->enforceTopicFor(topicId)) {
				if (const auto replies = topic->replies()) {
					const auto topicUnread = replies->displayedUnreadCount();
					const auto topicReadTill = replies->inboxReadTillId();
					if (topicUnread > 0 && topicReadTill.bare > 1) {
						targetAroundId = topicReadTill;
					}
				}
			}
		}
	}
	_activePeerId = peerId;
	_activeTopicRootId = topicId;
	_isCommentThread = isCommentThread;
	_diceRefreshAttempts = 0;
	_historyAroundId = targetAroundId;
	_pendingJumpNotifyId = 0;
	_historyLimitBefore = (targetAroundId > 0) ? 25 : kInitialHistoryLimit;
	_historyLimitAfter = (targetAroundId > 0) ? 30 : 10;
	_activeHistory = history;
	SubscribeHistoryViewer();
	EmitPeerInfo();
}

void CoreBridgeController::JumpToMessage(int64_t peerIdRaw, int64_t msgId) {
	if (!_session || peerIdRaw == 0) {
		return;
	}
	const auto peerId = PeerId(static_cast<uint64>(peerIdRaw));
	if (_activePeerId != peerId) {
		_activePeerId = peerId;
		_activeTopicRootId = 0;
		_isCommentThread = false;
		_activeHistory = _session->data().history(peerId);
		EmitPeerInfo();
		QJsonObject act;
		act[u"peerId"_q] = QString::number(peerId.value);
		PostJsonEvent("chat_activated", ToUtf8Json(act));
	} else if (!_isCommentThread) {
		if (msgId > 0 && _activeHistory && _activeHistory->peer->isForum()) {
			if (auto *item = _session->data().message(peerId, MsgId(msgId))) {
				const auto targetTopic = item->topicRootId();
				if (_activeTopicRootId != targetTopic) {
					_activeTopicRootId = targetTopic;
					EmitPeerInfo();
				}
			}
		} else if (_activeHistory && !_activeHistory->peer->isForum()
				&& _activeTopicRootId != 0) {
			_activeTopicRootId = 0;
			EmitPeerInfo();
		}
	}
	if (msgId <= 0) {
		_historyAroundId = 0;
		_pendingJumpNotifyId = 0;
		_historyLimitBefore = kInitialHistoryLimit;
		_historyLimitAfter = 10;
	} else {
		_historyAroundId = MsgId(msgId);
		_pendingJumpNotifyId = MsgId(msgId);
		_historyLimitBefore = 30;
		_historyLimitAfter = 30;
	}
	_diceRefreshAttempts = 0;
	SubscribeHistoryViewer();
}

void CoreBridgeController::LoadNewerMessages(int64_t peerIdRaw) {
	if (!_session || peerIdRaw == 0) {
		return;
	}
	const auto peerId = PeerId(static_cast<uint64>(peerIdRaw));
	if (_activePeerId != peerId || !_activeHistory) {
		return;
	}
	if (_hasMoreNewer && _historyAroundId > 0) {
		_historyLimitAfter += kHistoryPageStep;
	} else {
		_historyAroundId = 0;
		_historyLimitBefore = kInitialHistoryLimit;
		_historyLimitAfter = 10;
	}
	SubscribeHistoryViewer();
}

void CoreBridgeController::LoadPinnedMessages(
		int64_t peerIdRaw,
		int64_t topicRootIdRaw) {
	if (!_session || peerIdRaw == 0) {
		return;
	}
	const auto peerId = PeerId(static_cast<uint64>(peerIdRaw));
	auto *peer = _session->data().peerLoaded(peerId);
	if (!HasValidPeerInput(peer)) {
		return;
	}
	const int32 topicRootId = (topicRootIdRaw > 0)
		? static_cast<int32>(topicRootIdRaw)
		: 0;
	using Flag = MTPmessages_Search::Flag;
	auto req = MTPmessages_Search(
		MTP_flags(topicRootId > 0 ? Flag::f_top_msg_id : Flag(0)),
		peer->input(),
		MTP_string(),
		MTP_inputPeerEmpty(),
		MTPInputPeer(),
		MTPVector<MTPReaction>(),
		MTP_int(topicRootId),
		MTP_inputMessagesFilterPinned(),
		MTP_int(0),
		MTP_int(0),
		MTP_int(0),
		MTP_int(0),
		MTP_int(50),
		MTP_int(0),
		MTP_int(0),
		MTP_long(0));
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	_session->api().request(std::move(req)).done(
		[this, alive, capturedSession, peerId, peerIdRaw, topicRootIdRaw](
				const Api::SearchRequestResult &result) {
			if (!*alive || _session != capturedSession || !_session) {
				return;
			}
			auto *loadedPeer = _session->data().peerLoaded(peerId);
			if (!loadedPeer) {
				return;
			}
			const auto parsed = Api::ParseSearchResult(
				loadedPeer,
				Storage::SharedMediaType::kCount,
				MsgId(0),
				Data::LoadDirection::Before,
				result);
			QJsonArray arr;
			for (const auto &id : parsed.messageIds) {
				if (auto *item = _session->data().message(loadedPeer->id, id)) {
					arr.append(SerializeMessage(item, loadedPeer->id));
				}
			}
			QJsonObject out;
			out[u"peerId"_q] = QString::number(static_cast<qulonglong>(peerIdRaw));
			out[u"topicRootId"_q] = QString::number(
				std::max<int64_t>(0, topicRootIdRaw));
			out[u"totalCount"_q] = parsed.fullCount;
			out[u"messages"_q] = arr;
			PostJsonEvent("pinned_messages", ToUtf8Json(out));
		}).fail([this, alive, capturedSession, peerIdRaw, topicRootIdRaw](
				const MTP::Error &error) {
			if (!*alive || _session != capturedSession) {
				return;
			}
			QJsonObject out;
			out[u"peerId"_q] = QString::number(static_cast<qulonglong>(peerIdRaw));
			out[u"topicRootId"_q] = QString::number(
				std::max<int64_t>(0, topicRootIdRaw));
			out[u"totalCount"_q] = 0;
			out[u"messages"_q] = QJsonArray();
			out[u"error"_q] = error.type();
			PostJsonEvent("pinned_messages", ToUtf8Json(out));
		}).send();
}

void CoreBridgeController::OpenDiscussion(
		int64_t channelPeerIdRaw,
		int64_t postMsgId) {
	if (!_session || channelPeerIdRaw == 0 || postMsgId <= 0) {
		return;
	}
	auto *peer = _session->data().peerLoaded(
		PeerId(static_cast<uint64>(channelPeerIdRaw)));
	if (!HasValidPeerInput(peer)) {
		return;
	}
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	_session->api().request(MTPmessages_GetDiscussionMessage(
		peer->input(),
		MTP_int(MsgId(postMsgId))
	)).done([this, alive, capturedSession, channelPeerIdRaw, postMsgId](
			const MTPmessages_DiscussionMessage &result) {
		if (!*alive || _session != capturedSession || !_session) {
			return;
		}
		result.match([&](const MTPDmessages_discussionMessage &data) {
			_session->data().processUsers(data.vusers());
			_session->data().processChats(data.vchats());
			_session->data().processMessages(
				data.vmessages(),
				NewMessageType::Existing);
			const auto &list = data.vmessages().v;
			if (list.isEmpty()) {
				return;
			}
			PeerId dPeer;
			MsgId dMsgId;
			list.front().match([&](const MTPDmessage &md) {
				dPeer = peerFromMTP(md.vpeer_id());
				dMsgId = MsgId(md.vid().v);
			}, [&](const MTPDmessageService &ms) {
				dPeer = peerFromMTP(ms.vpeer_id());
				dMsgId = MsgId(ms.vid().v);
			}, [](const MTPDmessageEmpty &) {});
			if (dPeer && dMsgId > 0) {
				QJsonObject act;
				act[u"peerId"_q] = QString::number(static_cast<qulonglong>(dPeer.value));
				act[u"topicRootId"_q] = QString::number(dMsgId.bare);
				PostJsonEvent("chat_activated", ToUtf8Json(act));
				OpenForumTopic(
					static_cast<int64_t>(dPeer.value),
					static_cast<int64_t>(dMsgId.bare),
					true);
			}
		});
	}).fail([this, alive, capturedSession](const MTP::Error &error) {
		if (!*alive || _session != capturedSession) {
			return;
		}
		QJsonObject out;
		out[u"ok"_q] = false;
		out[u"action"_q] = u"open_discussion"_q;
		out[u"error"_q] = error.type();
		PostJsonEvent("wave5_action_result", ToUtf8Json(out));
	}).send();
}

void CoreBridgeController::PressCallbackButton(
		int64_t peerIdRaw,
		int64_t msgId,
		const std::string &dataB64Utf8) {
	if (!_session || peerIdRaw == 0 || msgId <= 0) {
		return;
	}
	auto *peer = _session->data().peerLoaded(
		PeerId(static_cast<uint64>(peerIdRaw)));
	if (!HasValidPeerInput(peer)) {
		return;
	}
	const auto rawBytes = QByteArray::fromBase64(
		QByteArray::fromStdString(dataB64Utf8));
	using Flag = MTPmessages_GetBotCallbackAnswer::Flag;
	auto flags = MTPmessages_GetBotCallbackAnswer::Flags(0);
	if (!rawBytes.isEmpty()) {
		flags |= Flag::f_data;
	}
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	_session->api().request(MTPmessages_GetBotCallbackAnswer(
		MTP_flags(flags),
		peer->input(),
		MTP_int(MsgId(msgId)),
		MTP_bytes(rawBytes),
		MTP_inputCheckPasswordEmpty()
	)).done([this, alive, capturedSession, peerIdRaw, msgId](
			const MTPmessages_BotCallbackAnswer &result) {
		if (!*alive || _session != capturedSession || !_session) {
			return;
		}
		const auto &d = result.data();
		QJsonObject out;
		out[u"peerId"_q] = QString::number(static_cast<qulonglong>(peerIdRaw));
		out[u"msgId"_q] = QString::number(msgId);
		out[u"message"_q] = d.vmessage() ? qs(*d.vmessage()) : QString();
		out[u"url"_q] = d.vurl() ? qs(*d.vurl()) : QString();
		out[u"alert"_q] = d.is_alert();
		PostJsonEvent("bot_callback_answer", ToUtf8Json(out));
	}).fail([this, alive, capturedSession, peerIdRaw, msgId](
			const MTP::Error &error) {
		if (!*alive || _session != capturedSession) {
			return;
		}
		QJsonObject out;
		out[u"peerId"_q] = QString::number(static_cast<qulonglong>(peerIdRaw));
		out[u"msgId"_q] = QString::number(msgId);
		out[u"message"_q] = error.type();
		out[u"url"_q] = QString();
		out[u"alert"_q] = false;
		PostJsonEvent("bot_callback_answer", ToUtf8Json(out));
	}).send();
}

void CoreBridgeController::LoadOlderMessages(int64_t peerIdRaw) {
	if (!_session || peerIdRaw == 0) {
		return;
	}
	const auto peerId = PeerId(static_cast<uint64>(peerIdRaw));
	if (_activePeerId != peerId || !_activeHistory) {
		return;
	}
	_historyLimitBefore += kHistoryPageStep;
	SubscribeHistoryViewer();
}

void CoreBridgeController::SendText(
		int64_t peerIdRaw,
		const std::string &textUtf8,
		int64_t replyToMsgId) {
	if (!_session || peerIdRaw == 0) {
		return;
	}
	const auto text = QString::fromStdString(textUtf8);
	if (text.trimmed().isEmpty()) {
		return;
	}
	const auto peerId = PeerId(static_cast<uint64>(peerIdRaw));
	const auto history = _session->data().history(peerId);
	Api::SendAction action(history);
	action.clearDraft = true;
	action.options.silent = Core::App().settings().sendSilentByDefault();
	const auto topicRoot = (peerId == _activePeerId)
		? _activeTopicRootId
		: MsgId(0);
	if (replyToMsgId > 0 || topicRoot > 0) {
		action.replyTo = FullReplyTo{
			.messageId = FullMsgId(
				peerId,
				replyToMsgId > 0 ? MsgId(replyToMsgId) : topicRoot),
			.topicRootId = topicRoot,
		};
	}
	Api::MessageToSend message(action);
	message.textWithTags = { text, {} };
	if (Api::SendDice(message)) {
		return;
	}
	_session->api().sendMessage(std::move(message));
	if (peerId == _activePeerId) {
		ScheduleHistoryEmit();
	}
}

void CoreBridgeController::SendTextWithEntities(
		int64_t peerIdRaw,
		const std::string &textUtf8,
		const std::string &entitiesJsonUtf8,
		int64_t replyToMsgId) {
	if (!_session || peerIdRaw == 0) {
		return;
	}
	const auto text = QString::fromStdString(textUtf8);
	if (text.trimmed().isEmpty()) {
		return;
	}
	EntitiesInText entities = ParseBridgeEntities(
		text,
		QString::fromStdString(entitiesJsonUtf8));
	if (entities.empty()) {
		SendText(peerIdRaw, textUtf8, replyToMsgId);
		return;
	}
	const auto peerId = PeerId(static_cast<uint64>(peerIdRaw));
	const auto history = _session->data().history(peerId);
	Api::SendAction action(history);
	action.clearDraft = true;
	action.options.silent = Core::App().settings().sendSilentByDefault();
	const auto topicRoot = (peerId == _activePeerId)
		? _activeTopicRootId
		: MsgId(0);
	if (replyToMsgId > 0 || topicRoot > 0) {
		action.replyTo = FullReplyTo{
			.messageId = FullMsgId(
				peerId,
				replyToMsgId > 0 ? MsgId(replyToMsgId) : topicRoot),
			.topicRootId = topicRoot,
		};
	}
	Api::MessageToSend message(action);
	message.textWithTags = TextWithTags{
		text,
		TextUtilities::ConvertEntitiesToTextTags(entities),
	};
	_session->api().sendMessage(std::move(message));
	if (peerId == _activePeerId) {
		ScheduleHistoryEmit();
	}
}

void CoreBridgeController::DeleteMessage(int64_t peerIdRaw, int64_t msgId, bool revoke) {
	if (!_session || peerIdRaw == 0 || msgId <= 0) {
		return;
	}
	const auto fullId = FullMsgId(
		PeerId(static_cast<uint64>(peerIdRaw)),
		MsgId(msgId));
	_session->data().histories().deleteMessages(
		MessageIdsList{ fullId },
		revoke);
}

void CoreBridgeController::EditMessage(
		int64_t peerIdRaw,
		int64_t msgId,
		const std::string &textUtf8) {
	if (!_session || peerIdRaw == 0 || msgId <= 0) {
		QJsonObject err;
		err[u"ok"_q] = false;
		err[u"action"_q] = u"edit_message"_q;
		err[u"error"_q] = u"INVALID_PARAMS"_q;
		PostJsonEvent("wave4_action_result", ToUtf8Json(err));
		return;
	}
	const auto text = QString::fromStdString(textUtf8);
	const auto fullId = FullMsgId(
		PeerId(static_cast<uint64>(peerIdRaw)),
		MsgId(msgId));
	auto *item = _session->data().message(fullId);
	if (!item) {
		QJsonObject err;
		err[u"ok"_q] = false;
		err[u"action"_q] = u"edit_message"_q;
		err[u"error"_q] = u"MESSAGE_NOT_FOUND"_q;
		PostJsonEvent("wave4_action_result", ToUtf8Json(err));
		return;
	}
	const bool canEditCaption = item->media()
		&& item->media()->allowsEditCaption();
	if (text.trimmed().isEmpty() && !canEditCaption) {
		QJsonObject err;
		err[u"ok"_q] = false;
		err[u"action"_q] = u"edit_message"_q;
		err[u"error"_q] = u"EMPTY_MESSAGE"_q;
		PostJsonEvent("wave4_action_result", ToUtf8Json(err));
		return;
	}
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	const auto parsed = TextUtilities::ParseEntities(
		text,
		TextParseLinks
			| TextParseMentions
			| TextParseHashtags
			| TextParseBotCommands
			| TextParseMultiline);
	if (canEditCaption) {
		Api::EditCaption(
			item,
			parsed,
			Api::SendOptions{},
			[this, alive, capturedSession] {
				if (*alive && _session == capturedSession && _session) {
					ScheduleHistoryEmit();
				}
			},
			nullptr);
	} else {
		Api::EditTextMessage(
			item,
			parsed,
			Data::WebPageDraft::FromItem(item),
			Api::SendOptions{},
			[this, alive, capturedSession](mtpRequestId) {
				if (*alive && _session == capturedSession && _session) {
					ScheduleHistoryEmit();
				}
			},
			nullptr,
			false);
	}
}

void CoreBridgeController::ForwardMessage(
		int64_t fromPeerIdRaw,
		int64_t msgId,
		int64_t toPeerIdRaw) {
	if (!_session || fromPeerIdRaw == 0 || msgId <= 0 || toPeerIdRaw == 0) {
		QJsonObject err;
		err[u"ok"_q] = false;
		err[u"action"_q] = u"forward_message"_q;
		err[u"error"_q] = u"INVALID_PARAMS"_q;
		PostJsonEvent("wave4_action_result", ToUtf8Json(err));
		return;
	}
	const auto fromId = FullMsgId(
		PeerId(static_cast<uint64>(fromPeerIdRaw)),
		MsgId(msgId));
	auto *item = _session->data().message(fromId);
	if (!item) {
		QJsonObject err;
		err[u"ok"_q] = false;
		err[u"action"_q] = u"forward_message"_q;
		err[u"error"_q] = u"MESSAGE_NOT_FOUND"_q;
		PostJsonEvent("wave4_action_result", ToUtf8Json(err));
		return;
	}
	const auto toPeerId = PeerId(static_cast<uint64>(toPeerIdRaw));
	const auto targetHistory = _session->data().history(toPeerId);
	Api::SendAction fwdAction(targetHistory);
	if (toPeerId == _activePeerId && _activeTopicRootId > 0) {
		fwdAction.replyTo = FullReplyTo{
			.messageId = FullMsgId(toPeerId, _activeTopicRootId),
			.topicRootId = _activeTopicRootId,
		};
	}
	_session->api().forwardMessages(
		Data::ResolvedForwardDraft{
			.items = HistoryItemsList{ item },
			.options = Data::ForwardOptions::PreserveInfo,
		},
		fwdAction);
}

void CoreBridgeController::ForwardMessagesBatch(
		uint64_t fromPeerIdRaw,
		const std::string &msgIdsCsv,
		uint64_t toPeerIdRaw,
		bool hideSender,
		const std::string &comment,
		int64_t topicRootId) {
	if (!_session || fromPeerIdRaw == 0 || toPeerIdRaw == 0) {
		QJsonObject err;
		err[u"ok"_q] = false;
		err[u"action"_q] = u"forward_messages_batch"_q;
		err[u"error"_q] = u"INVALID_PARAMS"_q;
		PostJsonEvent("wave4_action_result", ToUtf8Json(err));
		return;
	}
	const auto fromPeerId = PeerId(fromPeerIdRaw);
	const auto toPeerId = PeerId(toPeerIdRaw);
	const auto targetHistory = _session->data().history(toPeerId);

	HistoryItemsList items;
	const auto parts = QString::fromStdString(msgIdsCsv).split(
		QLatin1Char(','),
		Qt::SkipEmptyParts);
	for (const auto &part : parts) {
		bool ok = false;
		const auto idVal = part.trimmed().toLongLong(&ok);
		if (!ok || idVal <= 0) {
			continue;
		}
		if (auto *item = _session->data().message(
				FullMsgId(fromPeerId, MsgId(idVal)))) {
			items.push_back(item);
		}
	}
	if (items.empty()) {
		return;
	}
	std::sort(
		items.begin(),
		items.end(),
		[](not_null<HistoryItem*> a, not_null<HistoryItem*> b) {
			return a->id < b->id;
		});

	const auto topicRoot = (topicRootId > 0)
		? MsgId(topicRootId)
		: ((toPeerId == _activePeerId && _activeTopicRootId > 0)
			? _activeTopicRootId
			: MsgId(0));
	const auto commentText = QString::fromStdString(comment).trimmed();
	if (!commentText.isEmpty()) {
		Api::SendAction commentAction(targetHistory);
		commentAction.options.silent = Core::App().settings().sendSilentByDefault();
		if (topicRoot > 0) {
			commentAction.replyTo = FullReplyTo{
				.messageId = FullMsgId(toPeerId, topicRoot),
				.topicRootId = topicRoot,
			};
		}
		Api::MessageToSend msg(commentAction);
		msg.textWithTags = { commentText, {} };
		_session->api().sendMessage(std::move(msg));
	}

	Api::SendAction fwdAction(targetHistory);
	fwdAction.options.silent = Core::App().settings().sendSilentByDefault();
	if (topicRoot > 0) {
		fwdAction.replyTo = FullReplyTo{
			.messageId = FullMsgId(toPeerId, topicRoot),
			.topicRootId = topicRoot,
		};
	}
	_session->api().forwardMessages(
		Data::ResolvedForwardDraft{
			.items = std::move(items),
			.options = hideSender
				? Data::ForwardOptions::NoSenderNames
				: Data::ForwardOptions::PreserveInfo,
		},
		fwdAction);
}

void CoreBridgeController::PinMessage(
		int64_t peerIdRaw,
		int64_t msgId,
		bool unpin,
		bool silent) {
	if (!_session || peerIdRaw == 0 || msgId <= 0) {
		return;
	}
	auto *peer = _session->data().peerLoaded(
		PeerId(static_cast<uint64>(peerIdRaw)));
	if (!HasValidPeerInput(peer)) {
		return;
	}
	using Flag = MTPmessages_UpdatePinnedMessage::Flag;
	auto flags = MTPmessages_UpdatePinnedMessage::Flags(0);
	if (unpin) {
		flags |= Flag::f_unpin;
	}
	if (silent) {
		flags |= Flag::f_silent;
	}
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	_session->api().request(MTPmessages_UpdatePinnedMessage(
		MTP_flags(flags),
		peer->input(),
		MTP_int(MsgId(msgId))
	)).done([this, alive, capturedSession](const MTPUpdates &result) {
		if (*alive && _session == capturedSession && _session) {
			_session->api().applyUpdates(result);
			ScheduleHistoryEmit();
		}
	}).fail([this, alive, capturedSession, unpin](const MTP::Error &error) {
		if (!*alive || _session != capturedSession) {
			return;
		}
		QJsonObject out;
		out[u"ok"_q] = false;
		out[u"action"_q] = unpin ? u"unpin_message"_q : u"pin_message"_q;
		out[u"error"_q] = error.type();
		PostJsonEvent("wave5_action_result", ToUtf8Json(out));
	}).send();
}

void CoreBridgeController::ToggleReaction(
		int64_t peerIdRaw,
		int64_t msgId,
		const std::string &emojiUtf8) {
	if (!_session || peerIdRaw == 0 || msgId <= 0 || emojiUtf8.empty()) {
		return;
	}
	const auto fullId = FullMsgId(
		PeerId(static_cast<uint64>(peerIdRaw)),
		MsgId(msgId));
	auto *item = _session->data().message(fullId);
	if (!item) {
		return;
	}
	if (emojiUtf8.rfind("custom:", 0) == 0) {
		bool ok = false;
		const auto docId = QString::fromStdString(emojiUtf8.substr(7))
			.toULongLong(&ok);
		if (!ok || docId == 0) {
			return;
		}
		item->toggleReaction(
			Data::ReactionId{ static_cast<DocumentId>(docId) },
			HistoryReactionSource::Selector);
	} else {
		item->toggleReaction(
			Data::ReactionId{ QString::fromStdString(emojiUtf8) },
			HistoryReactionSource::Selector);
	}
	ScheduleHistoryEmit();
}

void CoreBridgeController::LoadAvailableReactions(uint64_t peerIdRaw) {
	if (!_session) {
		return;
	}
	auto &reactions = _session->data().reactions();
	if (reactions.list(Data::Reactions::Type::Active).empty()) {
		reactions.refreshDefault();
	}
	if (reactions.list(Data::Reactions::Type::Top).empty()) {
		reactions.refreshTop();
	}
	if (reactions.list(Data::Reactions::Type::Recent).empty()) {
		reactions.refreshRecent();
	}

	std::optional<Data::AllowedReactions> allowed;
	bool isChannel = false;
	if (peerIdRaw != 0) {
		if (auto *peer = _session->data().peerLoaded(PeerId(peerIdRaw))) {
			if (const auto *channel = peer->asChannel()) {
				isChannel = true;
				allowed = channel->allowedReactions();
			} else if (const auto *chat = peer->asChat()) {
				allowed = chat->allowedReactions();
			}
		}
	}

	const bool hasPremium = _session->premium();
	const bool paidEnabled = isChannel && allowed && allowed->paidEnabled;
	const bool customAllowed = hasPremium
		&& (!allowed || allowed->type == Data::AllowedReactionsType::All);
	QString allowedType = u"all"_q;
	if (allowed) {
		switch (allowed->type) {
		case Data::AllowedReactionsType::All:
			allowedType = u"all"_q;
			break;
		case Data::AllowedReactionsType::Default:
			allowedType = u"default"_q;
			break;
		case Data::AllowedReactionsType::Some:
			allowedType = allowed->some.empty() ? u"none"_q : u"some"_q;
			break;
		}
	}

	const auto isAllowed = [&](const Data::ReactionId &id) -> bool {
		if (id.empty() || id.paid()) {
			return false;
		}
		if (!allowed || allowed->type == Data::AllowedReactionsType::All) {
			return !id.custom() || hasPremium;
		}
		if (allowed->type == Data::AllowedReactionsType::Default) {
			return !id.custom();
		}
		for (const auto &entry : allowed->some) {
			if (entry == id) {
				return true;
			}
		}
		return false;
	};

	const auto serialize = [&](const Data::Reaction &r) {
		if (const auto cid = r.id.custom()) {
			if (auto *doc = _session->data().document(cid).get();
					doc && !doc->isNull()) {
				RegisterDoc(doc);
			}
		}
		QJsonObject o;
		o[u"emoji"_q] = r.id.emoji();
		o[u"customId"_q] = QString::number(
			static_cast<qulonglong>(r.id.custom()));
		o[u"title"_q] = r.title;
		o[u"isPremium"_q] = r.premium || (r.id.custom() != 0);
		return o;
	};

	const auto appendFiltered = [&](
			const std::vector<Data::Reaction> &src,
			std::set<Data::ReactionId> *seen) {
		QJsonArray arr;
		for (const auto &r : src) {
			if (!isAllowed(r.id)) {
				continue;
			}
			if (seen && !seen->insert(r.id).second) {
				continue;
			}
			arr.append(serialize(r));
		}
		return arr;
	};

	const QJsonArray recentArr = appendFiltered(
		reactions.list(Data::Reactions::Type::Recent),
		nullptr);
	const QJsonArray topArr = appendFiltered(
		reactions.list(Data::Reactions::Type::Top),
		nullptr);

	std::set<Data::ReactionId> seenAll;
	QJsonArray allArr = appendFiltered(
		reactions.list(Data::Reactions::Type::Active),
		&seenAll);
	if (allowed && allowed->type == Data::AllowedReactionsType::Some) {
		const auto &fullList = reactions.list(Data::Reactions::Type::All);
		for (const auto &rid : allowed->some) {
			if (rid.empty() || rid.paid() || !seenAll.insert(rid).second) {
				continue;
			}
			const auto it = std::find_if(
				fullList.begin(),
				fullList.end(),
				[&](const Data::Reaction &r) { return r.id == rid; });
			if (it != fullList.end()) {
				allArr.append(serialize(*it));
			} else {
				if (const auto cid = rid.custom()) {
					if (auto *doc = _session->data().document(cid).get();
							doc && !doc->isNull()) {
						RegisterDoc(doc);
					}
				}
				QJsonObject o;
				o[u"emoji"_q] = rid.emoji();
				o[u"customId"_q] = QString::number(
					static_cast<qulonglong>(rid.custom()));
				o[u"title"_q] = rid.custom() ? u"Custom"_q : QString();
				o[u"isPremium"_q] = (rid.custom() != 0);
				allArr.append(o);
			}
		}
	}

	QJsonValue defaultVal = QJsonValue::Null;
	if (const auto *fav = reactions.favorite();
			fav && isAllowed(fav->id)) {
		defaultVal = serialize(*fav);
	} else {
		const auto favId = reactions.favoriteId();
		if (isAllowed(favId)) {
			QJsonObject o;
			o[u"emoji"_q] = favId.emoji();
			o[u"customId"_q] = QString::number(
				static_cast<qulonglong>(favId.custom()));
			o[u"title"_q] = QString();
			o[u"isPremium"_q] = (favId.custom() != 0);
			defaultVal = o;
		}
	}

	QJsonObject out;
	out[u"peerId"_q] = QString::number(static_cast<qulonglong>(peerIdRaw));
	out[u"allowedType"_q] = allowedType;
	out[u"paidEnabled"_q] = paidEnabled;
	out[u"customAllowed"_q] = customAllowed;
	out[u"defaultReaction"_q] = defaultVal;
	out[u"recent"_q] = recentArr;
	out[u"top"_q] = topArr;
	out[u"all"_q] = allArr;
	PostJsonEvent("available_reactions", ToUtf8Json(out));
}

} // namespace FlutterBridge::detail
