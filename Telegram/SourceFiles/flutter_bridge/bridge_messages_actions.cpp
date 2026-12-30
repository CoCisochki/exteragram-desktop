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

void CacheTopicMessageCount(
	Main::Session *session,
	PeerId peerId,
	MsgId topicRootId,
	int count);
void EnsureTopicMessageCountRequested(
	Main::Session *session,
	PeerData *peer,
	Data::ForumTopic *topic,
	const std::shared_ptr<bool> &alive,
	Fn<void()> onLoaded);
void OpenUniqueGiftBySlugFromBridge(
	CoreBridgeController &ctrl,
	not_null<Main::Session*> session,
	const QString &slug,
	const std::shared_ptr<bool> &alive);

namespace {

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

QString ButtonColorString(HistoryMessageMarkupButton::Color color) {
	using C = HistoryMessageMarkupButton::Color;
	switch (color) {
	case C::Primary: return u"primary"_q;
	case C::Danger: return u"danger"_q;
	case C::Success: return u"success"_q;
	case C::Normal:
	default: return u"normal"_q;
	}
}

void AppendButtonVisual(
		QJsonObject &bObj,
		const HistoryMessageMarkupButton &btn,
		Main::Session *session,
		CoreBridgeController *ctrl) {
	bObj[u"color"_q] = ButtonColorString(btn.visual.color);
	if (btn.visual.iconId != 0) {
		bObj[u"iconId"_q] = QString::number(
			static_cast<qulonglong>(btn.visual.iconId));
		if (session && ctrl) {
			if (const auto doc = session->data().document(btn.visual.iconId);
					doc && doc->id != 0) {
				ctrl->RegisterDoc(doc);
			}
		}
	}
}

bool HasValidPeerInput(PeerData *peer) {
	if (!peer) {
		return false;
	}
	if (const auto *channel = peer->asChannel()) {
		return channel->accessHash() != 0
			|| (!channel->isLoaded()
				&& channel->owner().messageWithPeer(channel->id) != nullptr);
	}
	if (const auto *user = peer->asUser()) {
		return user->isSelf()
			|| user->accessHash() != 0
			|| (!user->isLoaded()
				&& user->owner().messageWithPeer(user->id) != nullptr);
	}
	return true;
}

} // namespace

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

void CoreBridgeController::SearchChatMessages(
		int64_t peerIdRaw,
		const std::string &queryUtf8,
		int64_t offsetId) {
	if (!_session || peerIdRaw == 0) {
		return;
	}
	auto *peer = _session->data().peerLoaded(
		PeerId(static_cast<uint64>(peerIdRaw)));
	if (!HasValidPeerInput(peer)) {
		return;
	}
	const auto q = QString::fromStdString(queryUtf8).trimmed();
	if (q.isEmpty()) {
		return;
	}
	const auto mtpOffsetId = int(std::clamp(
		offsetId,
		int64_t(0),
		int64_t(0x3FFFFFFF)));
	auto req = MTPmessages_Search(
		MTP_flags(0),
		peer->input(),
		MTP_string(q),
		MTP_inputPeerEmpty(),
		MTPInputPeer(),
		MTPVector<MTPReaction>(),
		MTP_int(0),
		MTP_inputMessagesFilterEmpty(),
		MTP_int(0),
		MTP_int(0),
		MTP_int(mtpOffsetId),
		MTP_int(0),
		MTP_int(50),
		MTP_int(0),
		MTP_int(0),
		MTP_long(0));
	const auto peerId = peer->id;
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	_session->api().request(std::move(req)).done(
		[this, alive, capturedSession, peerId, peerIdRaw, q, offsetId](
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
				MsgId(offsetId),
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
			out[u"query"_q] = q;
			out[u"fullCount"_q] = parsed.fullCount;
			out[u"messages"_q] = arr;
			PostJsonEvent("chat_search_results", ToUtf8Json(out));
		}).send();
}

void CoreBridgeController::SendTyping(int64_t peerIdRaw) {
	if (!_session || peerIdRaw == 0) {
		return;
	}
	const auto peerId = PeerId(static_cast<uint64>(peerIdRaw));
	if (auto *history = _session->data().historyLoaded(peerId)) {
		_session->sendProgressManager().update(
			history,
			Api::SendProgressType::Typing);
	}
}

void CoreBridgeController::NotifyUserActivity() {
	Core::App().updateNonIdle();
}

void CoreBridgeController::TranslateMessage(
		int64_t peerIdRaw,
		int64_t msgId,
		const std::string &toLangUtf8) {
	if (!_session || peerIdRaw == 0 || msgId <= 0) {
		return;
	}
	const auto fullId = FullMsgId(
		PeerId(static_cast<uint64>(peerIdRaw)),
		MsgId(msgId));
	auto *item = _session->data().message(fullId);
	if (!item || !HasValidPeerInput(item->history()->peer)) {
		return;
	}
	auto toLang = QString::fromStdString(toLangUtf8).trimmed();
	if (toLang.isEmpty()) {
		toLang = Lang::GetInstance().id();
		if (toLang.isEmpty()) {
			toLang = u"en"_q;
		}
	}
	const auto dash = toLang.indexOf(QLatin1Char('-'));
	if (dash > 0) {
		toLang = toLang.left(dash);
	}
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	using Flag = MTPmessages_TranslateText::Flag;
	_session->api().request(MTPmessages_TranslateText(
		MTP_flags(Flag::f_peer | Flag::f_id),
		item->history()->peer->input(),
		MTP_vector<MTPint>(1, MTP_int(item->id.bare)),
		MTPVector<MTPTextWithEntities>(),
		MTP_string(toLang),
		MTPstring()
	)).done([this, alive, capturedSession, peerIdRaw, msgId, toLang](
			const MTPmessages_TranslatedText &result) {
		if (!*alive || _session != capturedSession || !_session) {
			return;
		}
		QStringList parts;
		for (const auto &tw : result.data().vresult().v) {
			parts.append(Api::ParseTextWithEntities(_session, tw).text);
		}
		QJsonObject out;
		out[u"peerId"_q] = QString::number(static_cast<qulonglong>(peerIdRaw));
		out[u"msgId"_q] = QString::number(msgId);
		out[u"lang"_q] = toLang;
		out[u"text"_q] = parts.join(QLatin1Char('\n'));
		PostJsonEvent("message_translated", ToUtf8Json(out));
	}).fail([this, alive, peerIdRaw, msgId](const MTP::Error &error) {
		if (!*alive) {
			return;
		}
		QJsonObject err;
		err[u"peerId"_q] = QString::number(static_cast<qulonglong>(peerIdRaw));
		err[u"msgId"_q] = QString::number(msgId);
		err[u"error"_q] = error.type();
		PostJsonEvent("message_translated", ToUtf8Json(err));
	}).send();
}

void CoreBridgeController::SubscribeHistoryViewer() {
	_historyLifetime.destroy();
	_commentReplies.reset();
	if (!_session || !_activeHistory) {
		_lastSliceIds.clear();
		_hasMoreOlder = false;
		_hasMoreNewer = false;
		EmitHistorySlice();
		return;
	}
	Data::MessagePosition anchor = Data::MaxMessagePosition;
	if (_historyAroundId > 0 && _activePeerId) {
		const auto fullId = FullMsgId(_activePeerId, _historyAroundId);
		const auto *item = _session->data().message(fullId);
		anchor = item
			? item->position()
			: Data::MessagePosition{ .fullId = fullId, .date = 0 };
	}
	if (_activeTopicRootId > 0
		&& !_isCommentThread
		&& _activeHistory->peer->isForum()) {
		if (auto *forum = _activeHistory->peer->forum()) {
			if (auto *topic = forum->enforceTopicFor(_activeTopicRootId)) {
				topic->replies()->source(
					anchor,
					_historyLimitBefore,
					_historyLimitAfter
				) | rpl::on_next([this, peerId = _activePeerId, topicId = _activeTopicRootId](
						Data::MessagesSlice &&slice) {
					_lastSliceIds = std::move(slice.ids);
					_hasMoreOlder = slice.skippedBefore.value_or(0) > 0;
					_hasMoreNewer = slice.skippedAfter.value_or(0) > 0;
					if (slice.fullCount.has_value() && _session) {
						CacheTopicMessageCount(
							_session,
							peerId,
							topicId,
							*slice.fullCount);
						SchedulePeerInfoEmit();
						ScheduleForumTopicsEmit();
					}
					ScheduleHistoryEmit();
				}, _historyLifetime);
				return;
			}
		}
	}
	if (_activeTopicRootId > 0) {
		_commentReplies = std::make_shared<Data::RepliesList>(
			_activeHistory,
			_activeTopicRootId);
		_commentReplies->source(
			anchor,
			_historyLimitBefore,
			_historyLimitAfter
		) | rpl::on_next([this](Data::MessagesSlice &&slice) {
			_lastSliceIds = std::move(slice.ids);
			_hasMoreOlder = slice.skippedBefore.value_or(0) > 0;
			_hasMoreNewer = slice.skippedAfter.value_or(0) > 0;
			ScheduleHistoryEmit();
		}, _historyLifetime);
		return;
	}
	Data::HistoryMessagesViewer(
		_activeHistory,
		anchor,
		_historyLimitBefore,
		_historyLimitAfter
	) | rpl::on_next([this](Data::MessagesSlice &&slice) {
		_lastSliceIds = std::move(slice.ids);
		_hasMoreOlder = slice.skippedBefore.value_or(0) > 0;
		_hasMoreNewer = slice.skippedAfter.value_or(0) > 0;
		ScheduleHistoryEmit();
	}, _historyLifetime);
}

void CoreBridgeController::ScheduleHistoryEmit() {
	if (!_historyTimer.isActive()) {
		_historyTimer.callOnce(25);
	}
}

QJsonObject CoreBridgeController::SerializeMessage(
		not_null<HistoryItem*> item,
		PeerId contextPeerId,
		int32_t precomputedEditCount) {
	QJsonObject mObj;
	mObj[u"msgId"_q] = QString::number(item->id.bare);
	mObj[u"peerId"_q] = QString::number(contextPeerId.value);
	mObj[u"groupedId"_q] = QString::number(
		static_cast<uint64_t>(item->groupId().value));
	const auto sender = item->from();
	mObj[u"fromId"_q] = QString::number(sender->id.value);
	mObj[u"viaBotId"_q] = item->viaBot()
		? QString::number(item->viaBot()->id.value)
		: u"0"_q;
	mObj[u"fromName"_q] = sender->name();
	mObj[u"fromColorIndex"_q] = static_cast<int>(sender->colorIndex());
	mObj[u"fromHasAvatar"_q] = sender->hasUserpic();
	mObj[u"senderAccentColorIndex"_q] = static_cast<int>(sender->colorIndex());
	mObj[u"senderBackgroundEmojiId"_q] = QString::number(
		static_cast<qulonglong>(sender->backgroundEmojiId()));
	{
		const auto senderStatus = sender->emojiStatusId();
		const auto senderStatusDocId = senderStatus.collectible
			? senderStatus.collectible->documentId
			: senderStatus.documentId;
		mObj[u"senderEmojiStatusDocId"_q] = QString::number(
			static_cast<qulonglong>(senderStatusDocId));
	}
	{
		QString adminTitle;
		const auto authorUser = item->author()->asUser();
		const auto ctxPeer = item->history()->peer;
		if (const auto mg = ctxPeer->asMegagroup()) {
			if (authorUser && mg->mgInfo) {
				const auto uid = peerToUser(authorUser->id);
				const bool isCreator = (mg->mgInfo->creator == authorUser);
				const bool isAdmin = mg->mgInfo->admins.contains(uid);
				if (isCreator || isAdmin) {
					const auto it = mg->mgInfo->memberRanks.find(uid);
					if (it != mg->mgInfo->memberRanks.end() && !it->second.isEmpty()) {
						adminTitle = it->second;
					} else {
						adminTitle = isCreator ? u"Owner"_q : u"Admin"_q;
					}
				} else {
					adminTitle = item->fromRank();
				}
			}
		} else if (const auto ch = ctxPeer->asChat()) {
			if (authorUser) {
				const auto uid = peerToUser(authorUser->id);
				const auto it = ch->memberRanks.find(uid);
				if (it != ch->memberRanks.end() && !it->second.isEmpty()) {
					adminTitle = it->second;
				} else if (uid == ch->creator) {
					adminTitle = u"Owner"_q;
				} else if (ch->admins.contains(authorUser)) {
					adminTitle = u"Admin"_q;
				}
			}
		}
		mObj[u"senderAdminTitle"_q] = adminTitle;
	}
	mObj[u"starsPaid"_q] = item->starsPaid();
	mObj[u"date"_q] = static_cast<qint64>(item->date());
	const auto *edited = item->Get<HistoryMessageEdited>();
	mObj[u"editDate"_q] = static_cast<qint64>(edited ? edited->date : 0);
	const auto history = item->history();
	bool outLayout = item->out();
	if (history->peer->isSelf()) {
		if (const auto *fwd = item->Get<HistoryMessageForwarded>()) {
			outLayout = !fwd->forwardOfForward()
				? (fwd->originalSender && fwd->originalSender->isSelf())
				: (fwd->savedFromSender && fwd->savedFromSender->isSelf());
		} else {
			outLayout = true;
		}
	}
	mObj[u"isOut"_q] = outLayout;
	mObj[u"canEdit"_q] = item->allowsEdit(base::unixtime::now());
	mObj[u"isRead"_q] = !item->unread(history);
	mObj[u"isService"_q] = item->isService();

	if (item->isService()) {
		mObj[u"text"_q] = item->notificationText().text;
		mObj[u"entities"_q] = QJsonArray();
	} else {
		const auto &tw = item->originalText();
		mObj[u"text"_q] = tw.text;
		QJsonArray entArr;
		for (const auto &entity : tw.entities) {
			const auto typeStr = EntityTypeString(entity.type());
			if (typeStr.isEmpty()) {
				continue;
			}
			QJsonObject eObj;
			eObj[u"type"_q] = typeStr;
			eObj[u"offset"_q] = entity.offset();
			eObj[u"length"_q] = entity.length();
			eObj[u"data"_q] = (entity.type() == EntityType::CustomEmoji)
				? QString::number(Data::ParseCustomEmojiData(entity.data()))
				: entity.data();
			entArr.append(eObj);
		}
		mObj[u"entities"_q] = entArr;
	}

	// Topic metadata for forum supergroups
	const auto peer = history->peer;
	const auto topicRoot = peer->isForum() ? item->topicRootId() : MsgId(0);
	if (topicRoot > 0) {
		mObj[u"topicRootId"_q] = QString::number(topicRoot.bare);
		if (auto *topic = peer->forumTopicFor(topicRoot)) {
			mObj[u"topicTitle"_q] = topic->title();
			mObj[u"topicColorId"_q] = topic->colorId();
		} else {
			mObj[u"topicTitle"_q] = QString();
			mObj[u"topicColorId"_q] = 0;
		}
	} else {
		mObj[u"topicRootId"_q] = u"0"_q;
		mObj[u"topicTitle"_q] = QString();
		mObj[u"topicColorId"_q] = 0;
	}

	// Reply summary — ignore forum topic root anchor replies so messages
	// inside a topic do not render bogus empty "Reply" headers.
	const auto replyId = item->replyToId();
	const auto replyFullId = item->replyToFullId();
	const auto replyQuoteText = item->replyTo().quote.text;
	const bool isTopicAnchorOnly = peer->isForum()
		&& replyId > 0
		&& replyId == item->topicRootId();
	auto *replied = (!isTopicAnchorOnly && replyFullId)
		? _session->data().message(replyFullId)
		: nullptr;
	if (!isTopicAnchorOnly
		&& replyId > 0
		&& (replied != nullptr || !replyQuoteText.isEmpty())) {
		auto serializeReplyEntities = [&](const EntitiesInText &entities) {
			QJsonArray arr;
			for (const auto &entity : entities) {
				const auto typeStr = EntityTypeString(entity.type());
				if (typeStr.isEmpty()) {
					continue;
				}
				QJsonObject eObj;
				eObj[u"type"_q] = typeStr;
				eObj[u"offset"_q] = entity.offset();
				eObj[u"length"_q] = entity.length();
				if (entity.type() == EntityType::CustomEmoji) {
					const auto docId = Data::ParseCustomEmojiData(entity.data());
					const auto docIdStr = QString::number(
						static_cast<qulonglong>(docId));
					eObj[u"data"_q] = docIdStr;
					eObj[u"documentId"_q] = docIdStr;
					if (auto *doc = _session->data().document(docId).get();
							doc && !doc->isNull()) {
						RegisterDoc(doc);
					}
				} else {
					eObj[u"data"_q] = entity.data();
					eObj[u"documentId"_q] = QString();
				}
				arr.append(eObj);
			}
			return arr;
		};
		mObj[u"replyToMsgId"_q] = QString::number(replyId.bare);
		if (replied) {
			const auto repliedSender = replied->from();
			mObj[u"replyToAuthor"_q] = repliedSender->name();
			mObj[u"replyToAccentColorIndex"_q] =
				static_cast<int>(repliedSender->colorIndex());
			mObj[u"replyToBackgroundEmojiId"_q] = QString::number(
				static_cast<qulonglong>(repliedSender->backgroundEmojiId()));
			if (!replyQuoteText.isEmpty()) {
				mObj[u"replyToPreview"_q] = replyQuoteText.left(120);
				mObj[u"replyToEntities"_q] =
					serializeReplyEntities(item->replyTo().quote.entities);
			} else {
				const auto replyNotif = replied->notificationText();
				mObj[u"replyToPreview"_q] = replyNotif.text.left(120);
				mObj[u"replyToEntities"_q] =
					serializeReplyEntities(replyNotif.entities);
			}
			mObj[u"replyHasPhoto"_q] =
				(replied->media() && replied->media()->photo() != nullptr);
		} else {
			mObj[u"replyToAuthor"_q] = u"Quote"_q;
			mObj[u"replyToAccentColorIndex"_q] = -1;
			mObj[u"replyToBackgroundEmojiId"_q] = u"0"_q;
			mObj[u"replyToPreview"_q] = replyQuoteText.left(120);
			mObj[u"replyToEntities"_q] =
				serializeReplyEntities(item->replyTo().quote.entities);
			mObj[u"replyHasPhoto"_q] = false;
		}
	} else {
		mObj[u"replyToMsgId"_q] = u"0"_q;
		mObj[u"replyToAccentColorIndex"_q] = -1;
		mObj[u"replyToBackgroundEmojiId"_q] = u"0"_q;
		mObj[u"replyToEntities"_q] = QJsonArray();
	}
	mObj[u"replyQuote"_q] = replyQuoteText;

	// Reactions
	QJsonArray reactArr;
	for (const auto &reaction : item->reactions()) {
		if (reaction.id.paid()) {
			continue;
		}
		QJsonObject rObj;
		rObj[u"emoji"_q] = reaction.id.emoji();
		rObj[u"customId"_q] = QString::number(reaction.id.custom());
		rObj[u"count"_q] = reaction.count;
		rObj[u"chosen"_q] = reaction.my;
		reactArr.append(rObj);
	}
	mObj[u"reactions"_q] = reactArr;
	mObj[u"canViewReactions"_q] = item->canViewReactions();

	// Rich media metadata
	QString mediaType = u"none"_q;
	int mediaW = 0;
	int mediaH = 0;
	QString mediaLabel;
	QString fileName;
	qint64 fileSize = 0;
	QString mimeType;
	qint64 durationMs = 0;
	QJsonArray waveformArr;
	double downloadProgress = 0.0;
	bool isDownloading = false;
	QString localFilePath;
	QString webpageUrl;
	QString webpageTitle;
	QString webpageSite;
	QString webpageDescription;
	QString webPageThumbDocId = u"0"_q;
	bool webPageHasPhoto = false;
	bool webPageHasIv = false;
	QString audioTitle;
	QString audioPerformer;
	qint64 audioDuration = 0;
	QString docIdStr = u"0"_q;
	QString transcribedText;
	bool transcribePending = false;
	bool mediaSpoiler = false;
	int dcId = 0;
	QString stickerSetId;
	QString stickerSetAccessHash;
	QString stickerSetShortName;
	QString contactUserId;
	QString contactFirstName;
	QString contactLastName;
	QString contactName;
	QString contactPhone;
	std::optional<double> locationLat;
	std::optional<double> locationLon;
	QString venueTitle;
	QString venueAddress;
	int callDuration = 0;
	bool callIsVideo = false;
	QString callReason;
	QString invoiceTitle;
	QString invoiceDescription;
	QString invoiceCurrency;
	qint64 invoiceTotalAmount = 0;
	QString invoiceReceiptMsgId = u"0"_q;
	QString invoiceStartParam;
	bool invoiceIsTest = false;
	bool isGiveaway = false;
	int giveawayMonths = 0;
	qint64 giveawayStars = 0;
	int giveawayQuantity = 0;
	qint64 giveawayUntilDate = 0;
	int giveawayWinnersCount = 0;
	bool giveawayIsResults = false;
	QString giveawayPrizeDescription;
	QString giftOfferSlug;
	qint64 giftOfferPrice = 0;
	bool giftOfferIsTon = false;
	bool giftOfferAccepted = false;
	bool giftOfferDeclined = false;

	QString fwdFromName;
	QString fwdFromPeerId = u"0"_q;
	qint64 fwdFromDate = 0;
	if (const auto *fwd = item->Get<HistoryMessageForwarded>()) {
		fwdFromDate = static_cast<qint64>(fwd->originalDate);
		if (fwd->originalSender) {
			fwdFromName = fwd->originalSender->name();
			fwdFromPeerId = QString::number(fwd->originalSender->id.value);
		} else if (fwd->originalHiddenSenderInfo) {
			fwdFromName = fwd->originalHiddenSenderInfo->name;
		}
	}
	mObj[u"fwdFromName"_q] = fwdFromName;
	mObj[u"fwdFromPeerId"_q] = fwdFromPeerId;
	mObj[u"fwdFromDate"_q] = fwdFromDate;

	const auto *viewsComp = item->Get<HistoryMessageViews>();
	mObj[u"viewsCount"_q] = std::max(0, item->viewsCount());
	mObj[u"forwardsCount"_q] = viewsComp
		? std::max(0, viewsComp->forwardsCount)
		: 0;
	QString postAuthor = item->originalPostAuthor();
	if (postAuthor.isEmpty()) {
		if (const auto *signedComp = item->Get<HistoryMessageSigned>()) {
			postAuthor = signedComp->author;
		}
	}
	mObj[u"postAuthor"_q] = postAuthor;
	mObj[u"repliesCount"_q] = std::max(0, item->repliesCount());
	const auto *channelPeer = history->peer->asChannel();
	const bool hasComments = (channelPeer && channelPeer->isBroadcast()
			&& channelPeer->discussionLink() != nullptr)
		|| (viewsComp && viewsComp->commentsMegagroupId != 0);
	mObj[u"hasComments"_q] = hasComments;

	if (const auto *media = item->media()) {
		mediaSpoiler = media->hasSpoiler();
		if (auto *photo = media->photo()) {
			mediaType = u"photo"_q;
			mediaW = photo->width();
			mediaH = photo->height();
			const auto rawDc = static_cast<int32_t>(
				static_cast<uint32_t>(photo->mediaKey().first & 0xFFFFFFFFULL));
			dcId = rawDc ? rawDc : _session->mainDcId();
		} else if (auto *doc = media->document()) {
			RegisterDoc(doc);
			docIdStr = QString::number(doc->id);
			const auto rawDc = static_cast<int32_t>(
				static_cast<uint32_t>(doc->mediaKey().first & 0xFFFFFFFFULL));
			dcId = rawDc ? rawDc : _session->mainDcId();
			fileName = doc->filename();
			fileSize = static_cast<qint64>(doc->size);
			mimeType = doc->mimeString();
			durationMs = static_cast<qint64>(doc->duration());
			downloadProgress = doc->progress();
			isDownloading = doc->loading();
			localFilePath = ResolveDocLocalPath(doc);
			mediaW = doc->dimensions.width();
			mediaH = doc->dimensions.height();
			if (const auto *sticker = doc->sticker()) {
				if (sticker->isLottie()) {
					mediaType = u"sticker_tgs"_q;
				} else if (sticker->isWebm()) {
					mediaType = u"sticker_webm"_q;
				} else {
					mediaType = u"sticker_webp"_q;
				}
				mediaLabel = sticker->alt.isEmpty()
					? u"Sticker"_q
					: u"Sticker "_q + sticker->alt;
				if (sticker->set.id != 0 || !sticker->set.shortName.isEmpty()) {
					stickerSetId = QString::number(
						static_cast<qulonglong>(sticker->set.id));
					stickerSetAccessHash = QString::number(
						static_cast<qulonglong>(sticker->set.accessHash));
					stickerSetShortName = sticker->set.shortName;
				}
			} else if (doc->isGifv()) {
				mediaType = u"gif"_q;
				mediaLabel = u"GIF"_q;
			} else if (doc->isVoiceMessage()) {
				mediaType = u"voice"_q;
				mediaLabel = u"Voice message "_q
					+ FormatDuration(doc->duration());
				if (const auto *v = doc->voice()) {
					for (const auto sample : v->waveform) {
						waveformArr.append(std::clamp<int>(sample, 0, 31));
					}
				}
				const auto &tr = _session->api().transcribes().entry(item);
				transcribedText = tr.shown ? tr.result : QString();
				transcribePending = tr.pending || (tr.requestId != 0);
			} else if (doc->isVideoMessage()) {
				mediaType = u"video_note"_q;
				mediaLabel = u"Video message "_q
					+ FormatDuration(doc->duration());
				const auto &tr = _session->api().transcribes().entry(item);
				transcribedText = tr.shown ? tr.result : QString();
				transcribePending = tr.pending || (tr.requestId != 0);
			} else if (doc->isVideoFile()) {
				mediaType = u"video"_q;
				mediaLabel = fileName.isEmpty()
					? u"Video "_q + FormatDuration(doc->duration())
					: fileName;
			} else if (doc->isAudioFile()) {
				mediaType = u"audio"_q;
				if (const auto *song = doc->song()) {
					audioTitle = song->title;
					audioPerformer = song->performer;
				}
				audioDuration = static_cast<qint64>(doc->duration());
				if (!audioTitle.isEmpty() && !audioPerformer.isEmpty()) {
					mediaLabel = audioPerformer + u" - "_q + audioTitle;
				} else if (!audioTitle.isEmpty()) {
					mediaLabel = audioTitle;
				} else {
					mediaLabel = fileName.isEmpty()
						? u"Audio "_q + FormatDuration(doc->duration())
						: fileName;
				}
			} else {
				mediaType = u"document"_q;
				mediaLabel = fileName.isEmpty() ? u"File"_q : fileName;
			}
		}
		if (const auto *wp = media->webpage()) {
			const bool hasWebContent = (wp->pendingTill <= 0)
				&& (wp->type != WebPageType::None)
				&& (!wp->title.isEmpty()
					|| !wp->siteName.isEmpty()
					|| !wp->description.text.isEmpty()
					|| (wp->photo && !wp->photo->isNull())
					|| (wp->document && !wp->document->isNull())
					|| (wp->iv != nullptr));
			if (hasWebContent) {
				if (mediaType == u"none"_q) {
					mediaType = u"webpage"_q;
				}
				webpageUrl = wp->url;
				webpageTitle = wp->title;
				webpageSite = wp->siteName;
				webpageDescription = wp->description.text.left(240);
				if (wp->document && !wp->document->isNull()) {
					RegisterDoc(wp->document);
					TouchPickerDocEntry(wp->document->id, wp->document);
					webPageThumbDocId = QString::number(wp->document->id);
				}
				if (wp->photo && !wp->photo->isNull()) {
					webPageHasPhoto = true;
				}
				webPageHasIv = (wp->iv != nullptr);
			}
		}
		if (const auto *tl = media->todolist()) {
			if (mediaType == u"none"_q) {
				mediaType = u"todolist"_q;
			}
			QJsonObject tObj;
			tObj[u"id"_q] = QString::number(static_cast<qulonglong>(tl->id.msg.bare));
			tObj[u"title"_q] = tl->title.text;
			tObj[u"othersCanAppend"_q] = tl->othersCanAppend();
			tObj[u"othersCanComplete"_q] = tl->othersCanComplete();
			QJsonArray tItems;
			for (const auto &ti : tl->items) {
				QJsonObject tiObj;
				tiObj[u"id"_q] = ti.id;
				tiObj[u"title"_q] = ti.text.text;
				tiObj[u"text"_q] = ti.text.text;
				tiObj[u"completed"_q] = (ti.completedBy != nullptr
					|| ti.completionDate != 0);
				tiObj[u"completedByPeerId"_q] = ti.completedBy
					? QString::number(ti.completedBy->id.value)
					: u"0"_q;
				tiObj[u"completedAt"_q] = static_cast<qint64>(ti.completionDate);
				tItems.append(tiObj);
			}
			tObj[u"items"_q] = tItems;
			mObj[u"todoList"_q] = tObj;
			if (mediaLabel.isEmpty()) {
				mediaLabel = tl->title.text;
			}
		}
		if (const auto *inv = media->invoice()) {
			invoiceTitle = inv->title;
			invoiceDescription = inv->description.text;
			invoiceCurrency = inv->currency;
			invoiceTotalAmount = static_cast<qint64>(inv->amount);
			invoiceReceiptMsgId = QString::number(inv->receiptMsgId.bare);
			invoiceIsTest = inv->isTest;
			if (!inv->isPaidMedia) {
				if (mediaType == u"none"_q) {
					mediaType = u"invoice"_q;
				}
				if (mediaLabel.isEmpty()) {
					mediaLabel = inv->title.isEmpty()
						? u"Invoice"_q
						: inv->title;
				}
			}
		}
		if (const auto *gs = media->giveawayStart()) {
			isGiveaway = true;
			giveawayMonths = gs->months;
			giveawayStars = static_cast<qint64>(gs->credits);
			giveawayQuantity = gs->quantity;
			giveawayUntilDate = static_cast<qint64>(gs->untilDate);
			giveawayWinnersCount = gs->quantity;
			giveawayIsResults = false;
			giveawayPrizeDescription = gs->additionalPrize;
			if (mediaType == u"none"_q) {
				mediaType = u"giveaway"_q;
			}
			if (mediaLabel.isEmpty()) {
				mediaLabel = u"Giveaway"_q;
			}
		} else if (const auto *gr = media->giveawayResults()) {
			isGiveaway = true;
			giveawayMonths = gr->months;
			giveawayStars = static_cast<qint64>(gr->credits);
			giveawayQuantity = gr->winnersCount;
			giveawayUntilDate = static_cast<qint64>(gr->untilDate);
			giveawayWinnersCount = gr->winnersCount;
			giveawayIsResults = true;
			giveawayPrizeDescription = gr->additionalPrize;
			if (mediaType == u"none"_q) {
				mediaType = u"giveaway_results"_q;
			}
			if (mediaLabel.isEmpty()) {
				mediaLabel = u"Giveaway results"_q;
			}
		}
		if (const auto *inv = media->invoice(); inv && inv->isPaidMedia) {
			mediaType = u"paid_media"_q;
			const bool purchased = !Data::HasUnpaidMedia(*inv);
			QJsonObject pmObj;
			pmObj[u"stars"_q] = static_cast<qint64>(inv->amount);
			pmObj[u"starsAmount"_q] = static_cast<qint64>(inv->amount);
			pmObj[u"purchased"_q] = purchased;
			pmObj[u"unlocked"_q] = purchased;
			pmObj[u"mediaCount"_q] = static_cast<int>(inv->extendedMedia.size());
			QJsonArray docIdsArr;
			QJsonArray localPathsArr;
			int previewW = 0;
			int previewH = 0;
			for (const auto &em : inv->extendedMedia) {
				if (!em) {
					continue;
				}
				if (auto *p = em->photo()) {
					if (previewW == 0) {
						previewW = p->width();
						previewH = p->height();
					}
				} else if (auto *d = em->document()) {
					RegisterDoc(d);
					docIdsArr.append(QString::number(d->id));
					const auto lp = ResolveDocLocalPath(d);
					if (!lp.isEmpty()) {
						localPathsArr.append(lp);
					}
					if (previewW == 0) {
						previewW = d->dimensions.width();
						previewH = d->dimensions.height();
					}
				}
			}
			pmObj[u"previewWidth"_q] = previewW;
			pmObj[u"previewHeight"_q] = previewH;
			pmObj[u"docIds"_q] = docIdsArr;
			pmObj[u"localPaths"_q] = localPathsArr;
			mObj[u"paidMedia"_q] = pmObj;
			if (mediaLabel.isEmpty()) {
				mediaLabel = u"Paid media (%1 Stars)"_q.arg(inv->amount);
			}
		}
		if (const auto *poll = media->poll()) {
			mediaType = u"poll"_q;
			QJsonObject pObj;
			pObj[u"id"_q] = QString::number(static_cast<qulonglong>(poll->id));
			pObj[u"question"_q] = poll->question.text;
			pObj[u"closed"_q] = poll->closed();
			pObj[u"quiz"_q] = poll->quiz();
			pObj[u"multiChoice"_q] = poll->multiChoice();
			pObj[u"publicVotes"_q] = poll->publicVotes();
			pObj[u"totalVoters"_q] = poll->totalVoters;
			pObj[u"solution"_q] = poll->solution.text;
			pObj[u"closeDate"_q] = static_cast<qint64>(poll->closeDate);
			QJsonArray ansArr;
			for (const auto &ans : poll->answers) {
				QJsonObject aObj;
				aObj[u"text"_q] = ans.text.text;
				aObj[u"optionHex"_q] = QString::fromLatin1(ans.option.toHex());
				aObj[u"votes"_q] = ans.votes;
				aObj[u"chosen"_q] = ans.chosen;
				aObj[u"correct"_q] = ans.correct;
				ansArr.append(aObj);
			}
			pObj[u"answers"_q] = ansArr;
			mObj[u"poll"_q] = pObj;
		}
		if (const auto *contact = media->sharedContact()) {
			if (mediaType == u"none"_q) {
				mediaType = u"contact"_q;
			}
			contactUserId = QString::number(
				static_cast<qulonglong>(contact->userId.bare));
			contactFirstName = contact->firstName;
			contactLastName = contact->lastName;
			contactName = (contact->firstName + u" "_q + contact->lastName).trimmed();
			contactPhone = contact->phoneNumber;
			if (mediaLabel.isEmpty()) {
				mediaLabel = contactName.isEmpty() ? u"Contact"_q : contactName;
			}
		} else if (const auto *loc = media->location()) {
			if (mediaType == u"none"_q) {
				mediaType = u"location"_q;
			}
			if (const auto *geo = std::get_if<GeoPointLocation>(
					&loc->location().file().data)) {
				locationLat = geo->lat;
				locationLon = geo->lon;
			}
			venueTitle = media->notificationText().text.left(120);
			venueAddress = media->clipboardText().rich.text.left(240);
			if (mediaLabel.isEmpty()) {
				mediaLabel = venueTitle.isEmpty() ? u"Location"_q : venueTitle;
			}
		} else if (const auto *call = media->call()) {
			if (mediaType == u"none"_q) {
				mediaType = u"call"_q;
			}
			callDuration = call->duration;
			callIsVideo = call->video;
			callReason = Data::MediaCall::Text(
				item,
				call->state,
				call->conferenceId != 0,
				call->video);
			if (mediaLabel.isEmpty()) {
				mediaLabel = callReason;
			}
		} else if (const auto *dice = dynamic_cast<const Data::MediaDice*>(media)) {
			mediaType = u"dice"_q;
			const auto emoji = dice->emoji();
			const auto value = dice->value();
			mObj[u"diceEmoji"_q] = emoji;
			mObj[u"diceValue"_q] = value;
			const auto origin = Data::FileOrigin(item->fullId());
			auto &packs = _session->diceStickersPacks();
			if (Stickers::DicePacks::IsSlot(emoji)) {
				constexpr int kShifts[3] = { 3, 9, 15 };
				const auto partVal = [&](int p) {
					return ((value - 1) >> (p * 2)) & 0x03;
				};
				const auto complexIdx = [&](int p) {
					if (value <= 0 || value > 64) {
						return kShifts[p] + 5;
					}
					if (value == 64) {
						return kShifts[p] + 0;
					}
					switch (partVal(p)) {
					case 0: return kShifts[p] + 2;
					case 1: return kShifts[p] + 3;
					case 2: return kShifts[p] + 4;
					default: return kShifts[p] + 1;
					}
				};
				const bool isWin = (value > 0 && value <= 64
					&& partVal(0) == partVal(1)
					&& partVal(1) == partVal(2));
				const std::array<int, 5> indices = {
					isWin ? 1 : 0,
					2,
					complexIdx(0),
					complexIdx(1),
					complexIdx(2),
				};
				QJsonArray slotDocIds;
				bool missingAny = false;
				for (const int idx : indices) {
					if (auto *doc = packs.lookup(emoji, idx)) {
						RegisterDoc(doc);
						TouchPickerDocEntry(doc->id, doc);
						const auto docOrigin = doc->stickerOrGifOrigin()
							? doc->stickerOrGifOrigin()
							: origin;
						if (ResolveDocLocalPath(doc).isEmpty() && !doc->loading()) {
							doc->save(docOrigin, QString(), LoadFromCloudOrLocal, true);
						}
						slotDocIds.append(
							QString::number(static_cast<qulonglong>(doc->id)));
					} else {
						slotDocIds.append(u"0"_q);
						missingAny = true;
					}
				}
				mObj[u"diceDocIds"_q] = slotDocIds;
				mObj[u"diceDocId"_q] = slotDocIds.isEmpty()
					? u"0"_q
					: slotDocIds[0].toString();
				if (missingAny && !_stickerRefreshTimer.isActive() && _diceRefreshAttempts < 6) {
					++_diceRefreshAttempts;
					_stickerRefreshTimer.callOnce(700);
				}
			} else {
				if (auto *doc = packs.lookup(emoji, value)) {
					RegisterDoc(doc);
					TouchPickerDocEntry(doc->id, doc);
					const auto docOrigin = doc->stickerOrGifOrigin()
						? doc->stickerOrGifOrigin()
						: origin;
					if (ResolveDocLocalPath(doc).isEmpty() && !doc->loading()) {
						doc->save(docOrigin, QString(), LoadFromCloudOrLocal, true);
					}
					mObj[u"diceDocId"_q] = QString::number(
						static_cast<qulonglong>(doc->id));
				} else {
					mObj[u"diceDocId"_q] = u"0"_q;
					if (!_stickerRefreshTimer.isActive() && _diceRefreshAttempts < 6) {
						++_diceRefreshAttempts;
						_stickerRefreshTimer.callOnce(700);
					}
				}
			}
		}
		if (const auto *gift = media->gift()) {
			mediaType = u"gift"_q;
			QString giftTypeStr = u"star_gift"_q;
			switch (gift->type) {
			case Data::GiftType::Premium: giftTypeStr = u"premium"_q; break;
			case Data::GiftType::Credits: giftTypeStr = u"credits"_q; break;
			case Data::GiftType::Ton: giftTypeStr = u"ton"_q; break;
			case Data::GiftType::StarGift: giftTypeStr = u"star_gift"_q; break;
			case Data::GiftType::ChatTheme: giftTypeStr = u"chat_theme"_q; break;
			case Data::GiftType::BirthdaySuggest: giftTypeStr = u"birthday"_q; break;
			case Data::GiftType::GiftOffer: giftTypeStr = u"offer"_q; break;
			case Data::GiftType::OnchainOffer: giftTypeStr = u"onchain_offer"_q; break;
			}
			QJsonObject gObj;
			gObj[u"giftType"_q] = giftTypeStr;
			gObj[u"isUnique"_q] = (gift->unique != nullptr);
			gObj[u"count"_q] = static_cast<qint64>(gift->count);
			gObj[u"stars"_q] = (gift->type == Data::GiftType::StarGift
					|| gift->type == Data::GiftType::Credits)
				? static_cast<qint64>(gift->count)
				: static_cast<qint64>(0);
			gObj[u"starsConverted"_q] = gift->starsConverted;
			gObj[u"starsToUpgrade"_q] = gift->starsToUpgrade;
			gObj[u"giftId"_q] = QString::number(
				static_cast<qulonglong>(gift->stargiftId));
			gObj[u"title"_q] = gift->unique
				? gift->unique->title
				: gift->giftTitle;
			gObj[u"slug"_q] = gift->unique
				? gift->unique->slug
				: gift->slug;
			gObj[u"number"_q] = gift->unique
				? gift->unique->number
				: gift->giftNum;
			gObj[u"limitedCount"_q] = gift->limitedCount;
			gObj[u"limitedLeft"_q] = gift->limitedLeft;
			gObj[u"anonymous"_q] = gift->anonymous;
			gObj[u"converted"_q] = gift->converted;
			gObj[u"upgraded"_q] = gift->upgraded;
			gObj[u"saved"_q] = gift->saved;
			gObj[u"refunded"_q] = gift->refunded;
			gObj[u"upgradable"_q] = gift->upgradable;
			QString savedId;
			if (gift->channel && gift->channelSavedId) {
				savedId = u"c:%1:%2"_q
					.arg(gift->channel->id.value)
					.arg(gift->channelSavedId);
			} else if (gift->realGiftMsgId) {
				savedId = u"u:%1"_q.arg(gift->realGiftMsgId.bare);
			} else if (IsServerMsgId(item->id) && peer->isUser()) {
				savedId = u"u:%1"_q.arg(item->id.bare);
			} else if (gift->unique && !gift->unique->slug.isEmpty()) {
				savedId = u"s:%1"_q.arg(gift->unique->slug);
			}
			gObj[u"savedId"_q] = savedId;
			gObj[u"canSave"_q] = !gift->saved;
			gObj[u"canConvert"_q] = (!gift->converted && gift->starsConverted > 0);
			gObj[u"canUpgrade"_q] = (gift->upgradable && !gift->upgraded);
			gObj[u"message"_q] = gift->message.text;
			gObj[u"summaryText"_q] = item->notificationText().text;
			const auto *giftBox = dynamic_cast<const Data::MediaGiftBox*>(media);
			PeerData *giftFrom = giftBox ? giftBox->from().get() : sender.get();
			gObj[u"fromName"_q] = gift->anonymous
				? u"Anonymous"_q
				: (giftFrom ? giftFrom->name() : QString());
			gObj[u"fromPeerId"_q] = (!gift->anonymous && giftFrom)
				? QString::number(giftFrom->id.value)
				: u"0"_q;

			DocumentData *giftDoc = gift->unique
				? gift->unique->model.document.get()
				: nullptr;
			Data::FileOrigin giftOrigin = Data::FileOrigin(item->fullId());
			if (!giftDoc && gift->document) {
				giftDoc = gift->document;
			}
			if (!giftDoc) {
				auto &packs = _session->giftBoxStickersPacks();
				if (gift->type == Data::GiftType::Ton) {
					packs.tonLoad();
					giftDoc = packs.tonLookup(
						static_cast<int>(gift->count / 1'000'000'000LL));
					giftOrigin = packs.tonOrigin();
				} else {
					packs.load();
					const int months = (gift->type == Data::GiftType::Credits)
						? packs.monthsForStars(static_cast<int>(gift->count))
						: (gift->type == Data::GiftType::Premium
							? static_cast<int>(gift->count / 30)
							: 3);
					giftDoc = packs.lookup(months);
					giftOrigin = packs.origin();
				}
			}
			if (giftDoc) {
				RegisterDoc(giftDoc);
				TouchPickerDocEntry(giftDoc->id, giftDoc);
				if (!giftOrigin) {
					giftOrigin = giftDoc->stickerOrGifOrigin();
				}
				if (ResolveDocLocalPath(giftDoc).isEmpty() && !giftDoc->loading()) {
					giftDoc->save(giftOrigin, QString(), LoadFromCloudOrLocal, true);
				}
				gObj[u"stickerDocId"_q] = QString::number(
					static_cast<qulonglong>(giftDoc->id));
			} else {
				gObj[u"stickerDocId"_q] = u"0"_q;
			}

			if (const auto &unique = gift->unique) {
				const auto rarityLabel = [](const Data::UniqueGiftAttribute &attr) {
					switch (attr.rarityType()) {
					case Data::UniqueGiftRarity::Uncommon: return u"Uncommon"_q;
					case Data::UniqueGiftRarity::Rare: return u"Rare"_q;
					case Data::UniqueGiftRarity::Epic: return u"Epic"_q;
					case Data::UniqueGiftRarity::Legendary: return u"Legendary"_q;
					case Data::UniqueGiftRarity::Default: break;
					}
					const int permille = attr.rarityPermille();
					return (permille > 0)
						? (QString::number(
							permille / 10.0,
							'f',
							(permille % 10 == 0) ? 0 : 1) + u"%"_q)
						: u"< 0.1%"_q;
				};
				if (auto *patternDoc = unique->pattern.document.get();
						patternDoc && !patternDoc->isNull()) {
					RegisterDoc(patternDoc);
					TouchPickerDocEntry(patternDoc->id, patternDoc);
					gObj[u"patternDocId"_q] = QString::number(
						static_cast<qulonglong>(patternDoc->id));
				} else {
					gObj[u"patternDocId"_q] = u"0"_q;
				}
				gObj[u"uniqueId"_q] = QString::number(
					static_cast<qulonglong>(unique->id));
				gObj[u"backdropCenter"_q] = static_cast<qint64>(
					unique->backdrop.centerColor.rgba());
				gObj[u"backdropEdge"_q] = static_cast<qint64>(
					unique->backdrop.edgeColor.rgba());
				gObj[u"backdropPattern"_q] = static_cast<qint64>(
					unique->backdrop.patternColor.rgba());
				gObj[u"backdropText"_q] = static_cast<qint64>(
					unique->backdrop.textColor.rgba());
				gObj[u"modelName"_q] = unique->model.name;
				gObj[u"modelRarity"_q] = unique->model.rarityValue;
				gObj[u"modelRarityLabel"_q] = rarityLabel(unique->model);
				gObj[u"patternName"_q] = unique->pattern.name;
				gObj[u"patternRarity"_q] = unique->pattern.rarityValue;
				gObj[u"patternRarityLabel"_q] = rarityLabel(unique->pattern);
				gObj[u"backdropName"_q] = unique->backdrop.name;
				gObj[u"backdropRarity"_q] = unique->backdrop.rarityValue;
				gObj[u"backdropRarityLabel"_q] = rarityLabel(unique->backdrop);
				gObj[u"ownerPeerId"_q] = unique->ownerId
					? QString::number(static_cast<qulonglong>(unique->ownerId.value))
					: u"0"_q;
				gObj[u"ownerName"_q] = unique->ownerName;
				gObj[u"ownerAddress"_q] = unique->ownerAddress;
				gObj[u"giftAddress"_q] = unique->giftAddress;
				gObj[u"resaleStars"_q] = static_cast<qint64>(unique->starsForResale);
				gObj[u"resaleNanoTon"_q] = static_cast<qint64>(unique->nanoTonForResale);
				gObj[u"transferStars"_q] = static_cast<qint64>(unique->starsForTransfer);
				gObj[u"onlyAcceptTon"_q] = unique->onlyAcceptTon;
				gObj[u"resaleTonOnly"_q] = unique->onlyAcceptTon;
				gObj[u"resellTonOnly"_q] = unique->onlyAcceptTon;
				gObj[u"onchainSale"_q] = unique->onchainSale;
				gObj[u"canExportAt"_q] = static_cast<qint64>(unique->exportAt);
				gObj[u"canTransferAt"_q] = static_cast<qint64>(unique->canTransferAt);
				gObj[u"canResellAt"_q] = static_cast<qint64>(unique->canResellAt);
				gObj[u"canCraftAt"_q] = static_cast<qint64>(unique->canCraftAt);
				gObj[u"craftChancePermille"_q] = unique->craftChancePermille;
				gObj[u"crafted"_q] = unique->crafted;
				gObj[u"burned"_q] = unique->burned;
				gObj[u"starsMinOffer"_q] = static_cast<qint64>(unique->starsMinOffer);
				gObj[u"nanoTonMinOffer"_q] = static_cast<qint64>(unique->nanoTonMinOffer);
				gObj[u"valueCurrency"_q] = unique->value
					? unique->value->currency
					: QString();
				gObj[u"valueAmount"_q] = static_cast<qint64>(
					unique->value ? unique->value->valuePrice : 0);
				gObj[u"valueFloorAmount"_q] = static_cast<qint64>(
					unique->value ? unique->value->minimumPrice : 0);
				gObj[u"valueAverageAmount"_q] = static_cast<qint64>(
					unique->value ? unique->value->averagePrice : 0);
			} else {
				gObj[u"patternDocId"_q] = u"0"_q;
				gObj[u"uniqueId"_q] = QString();
				gObj[u"backdropCenter"_q] = 0;
				gObj[u"backdropEdge"_q] = 0;
				gObj[u"backdropPattern"_q] = 0;
				gObj[u"backdropText"_q] = 0;
				gObj[u"modelName"_q] = QString();
				gObj[u"modelRarity"_q] = 0;
				gObj[u"modelRarityLabel"_q] = QString();
				gObj[u"patternName"_q] = QString();
				gObj[u"patternRarity"_q] = 0;
				gObj[u"patternRarityLabel"_q] = QString();
				gObj[u"backdropName"_q] = QString();
				gObj[u"backdropRarity"_q] = 0;
				gObj[u"backdropRarityLabel"_q] = QString();
				gObj[u"ownerPeerId"_q] = u"0"_q;
				gObj[u"ownerName"_q] = QString();
				gObj[u"ownerAddress"_q] = QString();
				gObj[u"giftAddress"_q] = QString();
				gObj[u"resaleStars"_q] = -1;
				gObj[u"resaleNanoTon"_q] = -1;
				gObj[u"transferStars"_q] = -1;
				gObj[u"onlyAcceptTon"_q] = false;
				gObj[u"resaleTonOnly"_q] = false;
				gObj[u"resellTonOnly"_q] = false;
				gObj[u"onchainSale"_q] = false;
				gObj[u"canExportAt"_q] = 0;
				gObj[u"canTransferAt"_q] = 0;
				gObj[u"canResellAt"_q] = 0;
				gObj[u"canCraftAt"_q] = 0;
				gObj[u"craftChancePermille"_q] = 0;
				gObj[u"crafted"_q] = false;
				gObj[u"burned"_q] = false;
				gObj[u"starsMinOffer"_q] = -1;
				gObj[u"nanoTonMinOffer"_q] = 0;
				gObj[u"valueCurrency"_q] = QString();
				gObj[u"valueAmount"_q] = 0;
				gObj[u"valueFloorAmount"_q] = 0;
				gObj[u"valueAverageAmount"_q] = 0;
			}
			mObj[u"gift"_q] = gObj;
		}
	}
	if (const auto *suggestion = item->Get<HistoryMessageSuggestion>()) {
		giftOfferSlug = suggestion->gift
			? suggestion->gift->slug
			: QString();
		giftOfferIsTon = suggestion->price.ton();
		giftOfferPrice = giftOfferIsTon
			? static_cast<qint64>(
				suggestion->price.whole() * 1'000'000'000LL
				+ suggestion->price.nano())
			: static_cast<qint64>(suggestion->price.whole());
		giftOfferAccepted = suggestion->accepted;
		giftOfferDeclined = suggestion->rejected;
	} else if (const auto *onchain = item->Get<HistoryServiceGiftOnchainOffer>()) {
		giftOfferSlug = onchain->gift
			? onchain->gift->slug
			: QString();
		giftOfferPrice = static_cast<qint64>(onchain->amount);
		giftOfferIsTon = true;
		giftOfferAccepted = onchain->accepted;
		giftOfferDeclined = onchain->declined;
	}
	mObj[u"invoiceTitle"_q] = invoiceTitle;
	mObj[u"invoiceDescription"_q] = invoiceDescription;
	mObj[u"invoiceCurrency"_q] = invoiceCurrency;
	mObj[u"invoiceTotalAmount"_q] = invoiceTotalAmount;
	mObj[u"invoiceReceiptMsgId"_q] = invoiceReceiptMsgId;
	mObj[u"invoiceStartParam"_q] = invoiceStartParam;
	mObj[u"invoiceIsTest"_q] = invoiceIsTest;
	mObj[u"isGiveaway"_q] = isGiveaway;
	mObj[u"giveawayMonths"_q] = giveawayMonths;
	mObj[u"giveawayStars"_q] = giveawayStars;
	mObj[u"giveawayQuantity"_q] = giveawayQuantity;
	mObj[u"giveawayUntilDate"_q] = giveawayUntilDate;
	mObj[u"giveawayWinnersCount"_q] = giveawayWinnersCount;
	mObj[u"giveawayIsResults"_q] = giveawayIsResults;
	mObj[u"giveawayPrizeDescription"_q] = giveawayPrizeDescription;
	mObj[u"giftOfferSlug"_q] = giftOfferSlug;
	mObj[u"giftOfferPrice"_q] = giftOfferPrice;
	mObj[u"giftOfferIsTon"_q] = giftOfferIsTon;
	mObj[u"giftOfferAccepted"_q] = giftOfferAccepted;
	mObj[u"giftOfferDeclined"_q] = giftOfferDeclined;
	{
		int paidReactionsCount = 0;
		for (const auto &reaction : item->reactionsWithLocal()) {
			if (reaction.id.paid()) {
				paidReactionsCount = reaction.count;
				break;
			}
		}
		int myPaidReactions = 0;
		QJsonArray topPaidArr;
		for (const auto &tp : item->topPaidReactionsWithLocal()) {
			if (tp.my) {
				myPaidReactions = static_cast<int>(tp.count);
			}
			QJsonObject tpObj;
			const bool anon = (tp.peer == nullptr);
			tpObj[u"peerId"_q] = tp.peer
				? QString::number(tp.peer->id.value)
				: u"0"_q;
			tpObj[u"name"_q] = tp.peer ? tp.peer->name() : u"Anonymous"_q;
			tpObj[u"count"_q] = static_cast<int>(tp.count);
			tpObj[u"anonymous"_q] = anon;
			topPaidArr.append(tpObj);
		}
		mObj[u"paidReactionsCount"_q] = paidReactionsCount;
		mObj[u"myPaidReactions"_q] = myPaidReactions;
		mObj[u"paidReactionsAnonymous"_q] =
			(item->reactionsLocalShownPeer() == PeerId());
		mObj[u"topPaidReactors"_q] = topPaidArr;
	}
	if (const auto eid = item->effectId(); eid != 0) {
		mObj[u"effectId"_q] = QString::number(static_cast<qulonglong>(eid));
	}
	if (dcId != 0) {
		mObj[u"dcId"_q] = dcId;
	}
	if (!stickerSetId.isEmpty() || !stickerSetShortName.isEmpty()) {
		mObj[u"stickerSetId"_q] = stickerSetId;
		mObj[u"stickerSetAccessHash"_q] = stickerSetAccessHash;
		mObj[u"stickerSetShortName"_q] = stickerSetShortName;
	}
	if (!contactUserId.isEmpty()) {
		mObj[u"contactUserId"_q] = contactUserId;
		mObj[u"contactFirstName"_q] = contactFirstName;
		mObj[u"contactLastName"_q] = contactLastName;
	}
	if (locationLat && locationLon) {
		mObj[u"locationLat"_q] = *locationLat;
		mObj[u"locationLon"_q] = *locationLon;
	}
	mObj[u"contactName"_q] = contactName;
	mObj[u"contactPhone"_q] = contactPhone;
	mObj[u"venueTitle"_q] = venueTitle;
	mObj[u"venueAddress"_q] = venueAddress;
	mObj[u"callDuration"_q] = callDuration;
	mObj[u"callIsVideo"_q] = callIsVideo;
	mObj[u"callReason"_q] = callReason;
	mObj[u"mediaType"_q] = mediaType;
	mObj[u"mediaWidth"_q] = mediaW;
	mObj[u"mediaHeight"_q] = mediaH;
	mObj[u"mediaLabel"_q] = mediaLabel;
	mObj[u"fileName"_q] = fileName;
	mObj[u"fileSize"_q] = fileSize;
	mObj[u"mimeType"_q] = mimeType;
	mObj[u"durationMs"_q] = durationMs;
	mObj[u"waveform"_q] = waveformArr;
	mObj[u"downloadProgress"_q] = downloadProgress;
	mObj[u"isDownloading"_q] = isDownloading;
	mObj[u"localFilePath"_q] = localFilePath;
	mObj[u"webpageUrl"_q] = webpageUrl;
	mObj[u"webpageTitle"_q] = webpageTitle;
	mObj[u"webpageSite"_q] = webpageSite;
	mObj[u"webpageDescription"_q] = webpageDescription;
	mObj[u"webPageThumbDocId"_q] = webPageThumbDocId;
	mObj[u"webPageHasPhoto"_q] = webPageHasPhoto;
	mObj[u"webPageHasIv"_q] = webPageHasIv;
	mObj[u"docId"_q] = docIdStr;
	mObj[u"audioTitle"_q] = audioTitle;
	mObj[u"audioPerformer"_q] = audioPerformer;
	mObj[u"duration"_q] = audioDuration;
	mObj[u"mediaSpoiler"_q] = mediaSpoiler;
	mObj[u"hasSpoiler"_q] = mediaSpoiler;
	mObj[u"transcribedText"_q] = transcribedText;
	mObj[u"transcribePending"_q] = transcribePending;
	if (const auto *fc = item->Get<HistoryMessageFactcheck>();
			fc && !fc->data.empty()) {
		mObj[u"factcheckText"_q] = fc->data.text.text;
		mObj[u"factcheckCountry"_q] = fc->data.country;
	} else {
		mObj[u"factcheckText"_q] = QString();
		mObj[u"factcheckCountry"_q] = QString();
	}
	mObj[u"editHistoryCount"_q] = (precomputedEditCount >= 0)
		? precomputedEditCount
		: FlutterBridge::AyuCountEditHistory(
			contextPeerId.value,
			item->id.bare);
	mObj[u"isDeletedLocally"_q] = false;
	mObj[u"deletedAt"_q] = 0;
	{
		bool ayuFiltered = false;
		const uint64_t acctId = _session ? _session->userId().bare : 0ULL;
		const uint64_t senderIdVal = static_cast<uint64_t>(sender->id.value);
		const uint64_t ctxPeerVal = static_cast<uint64_t>(contextPeerId.value);
		const QString textForFilter = item->isService()
			? item->notificationText().text
			: item->originalText().text;
		for (const auto &f : FlutterBridge::AyuListRegexFilters(acctId)) {
			if (!f.enabled) {
				continue;
			}
			if (f.peerId != 0 && f.peerId != ctxPeerVal) {
				continue;
			}
			if (f.isShadowBanUser) {
				if (f.targetUserId != 0 && f.targetUserId == senderIdVal) {
					ayuFiltered = true;
					break;
				}
			} else if (!f.pattern.empty() && !textForFilter.isEmpty()) {
				const auto cacheKey = std::string(
					f.caseInsensitive ? "i:" : "s:") + f.pattern;
				auto it = _regexCache.find(cacheKey);
				if (it == _regexCache.end()) {
					if (_regexCache.size() >= 256) {
						_regexCache.clear();
					}
					QRegularExpression compiled(
						QString::fromStdString(f.pattern),
						f.caseInsensitive
							? QRegularExpression::CaseInsensitiveOption
							: QRegularExpression::NoPatternOption);
					it = _regexCache.emplace(
						cacheKey,
						std::move(compiled)).first;
				}
				if (it->second.isValid()
						&& it->second.match(textForFilter).hasMatch()) {
					ayuFiltered = true;
					break;
				}
			}
		}
		mObj[u"ayuFiltered"_q] = ayuFiltered;
	}
	if (const auto *markup = item->inlineReplyMarkup()) {
		QJsonArray rowsArr;
		for (const auto &row : markup->data.rows) {
			QJsonArray btnArr;
			for (const auto &btn : row) {
				using BT = HistoryMessageMarkupButton::Type;
				QString bType = u"other"_q;
				switch (btn.type) {
				case BT::Url: bType = u"url"_q; break;
				case BT::WebView: bType = u"webview"_q; break;
				case BT::SimpleWebView: bType = u"simple_webview"_q; break;
				case BT::Callback:
				case BT::CallbackWithPassword: bType = u"callback"_q; break;
				case BT::CopyText: bType = u"copy"_q; break;
				case BT::SwitchInline:
				case BT::SwitchInlineSame: bType = u"switch_inline"_q; break;
				default: break;
				}
				QJsonObject bObj;
				bObj[u"text"_q] = btn.text;
				bObj[u"type"_q] = bType;
				if (btn.type == BT::Url
						|| btn.type == BT::WebView
						|| btn.type == BT::SimpleWebView) {
					bObj[u"url"_q] = QString::fromUtf8(btn.data);
				} else if (btn.type == BT::Callback
						|| btn.type == BT::CallbackWithPassword) {
					bObj[u"callbackData"_q] = QString::fromLatin1(
						btn.data.toBase64());
				} else if (btn.type == BT::CopyText) {
					bObj[u"copyText"_q] = QString::fromUtf8(btn.data);
				} else if (btn.type == BT::SwitchInline
						|| btn.type == BT::SwitchInlineSame) {
					bObj[u"switchInline"_q] = QString::fromUtf8(btn.data);
				}
				AppendButtonVisual(bObj, btn, _session, this);
				btnArr.append(bObj);
			}
			if (!btnArr.isEmpty()) {
				rowsArr.append(btnArr);
			}
		}
		if (!rowsArr.isEmpty()) {
			mObj[u"inlineButtons"_q] = rowsArr;
		}
	}
	return mObj;
}

void CoreBridgeController::EmitHistorySlice() {
	QJsonObject payload;
	payload[u"peerId"_q] = _activePeerId
		? QString::number(_activePeerId.value)
		: u"0"_q;
	payload[u"topicRootId"_q] = QString::number(_activeTopicRootId.bare);
	if (_activeTopicRootId > 0 && _activeHistory && _activeHistory->peer->isForum()) {
		if (auto *t = _activeHistory->peer->forumTopicFor(_activeTopicRootId)) {
			payload[u"topicTitle"_q] = t->title();
			payload[u"topicColorId"_q] = t->colorId();
		}
	}
	payload[u"hasMoreOlder"_q] = _hasMoreOlder;
	payload[u"hasMoreNewer"_q] = _hasMoreNewer;
	MsgId inboxReadTill = _activeHistory
		? _activeHistory->inboxReadTillId()
		: MsgId(0);
	int activeUnreadCount = _activeHistory ? _activeHistory->unreadCount() : 0;
	if (_activeTopicRootId > 0
			&& !_isCommentThread
			&& _activeHistory
			&& _activeHistory->peer->isForum()) {
		if (auto *t = _activeHistory->peer->forumTopicFor(_activeTopicRootId)) {
			if (const auto replies = t->replies()) {
				inboxReadTill = replies->inboxReadTillId();
				activeUnreadCount = replies->displayedUnreadCount();
			}
		}
	} else if (_isCommentThread && _commentReplies) {
		inboxReadTill = _commentReplies->inboxReadTillId();
		activeUnreadCount = _commentReplies->displayedUnreadCount();
	}
	payload[u"readInboxMaxId"_q] = QString::number(inboxReadTill.bare);
	payload[u"inboxReadTillId"_q] = QString::number(inboxReadTill.bare);
	QJsonArray rkRows;
	std::optional<QJsonObject> rkRich;
	if (_session
			&& _activeHistory
			&& !_isCommentThread
			&& _activeHistory->lastKeyboardId > 0) {
		if (auto *kbItem = _session->data().message(
				_activeHistory->peer->id,
				_activeHistory->lastKeyboardId)) {
			// Prevent a different topic's keyboard from leaking into the active topic.
			const auto matchesTopicScope = (_activeTopicRootId <= 0)
				|| (kbItem->topicRootId() == _activeTopicRootId);
			if (const auto *kb = matchesTopicScope
					? kbItem->Get<HistoryMessageReplyMarkup>()
					: nullptr) {
				if (!(kb->data.flags & ReplyMarkupFlag::Inline)
					&& !(kb->data.flags & ReplyMarkupFlag::None)) {
					QJsonArray richRows;
					for (const auto &row : kb->data.rows) {
						QJsonArray rArr;
						QJsonArray richRow;
						for (const auto &btn : row) {
							if (!btn.text.isEmpty()) {
								rArr.append(btn.text);
							}
							using BT = HistoryMessageMarkupButton::Type;
							QString bType = u"other"_q;
							QString bData;
							switch (btn.type) {
							case BT::Default: bType = u"default"_q; break;
							case BT::Url:
								bType = u"url"_q;
								bData = QString::fromUtf8(btn.data);
								break;
							case BT::Callback:
								bType = u"callback"_q;
								bData = QString::fromLatin1(
									btn.data.toBase64());
								break;
							case BT::CallbackWithPassword:
								bType = u"callback_password"_q;
								bData = QString::fromLatin1(
									btn.data.toBase64());
								break;
							case BT::RequestPhone: bType = u"request_phone"_q; break;
							case BT::RequestLocation: bType = u"request_location"_q; break;
							case BT::RequestPoll:
								bType = u"request_poll"_q;
								if (!btn.data.isEmpty()) {
									bData = (btn.data[0] != 0)
										? u"quiz"_q
										: u"regular"_q;
								}
								break;
							case BT::RequestPeer:
								bType = u"request_peer"_q;
								bData = QString::number(btn.buttonId);
								break;
							case BT::SwitchInline:
								bType = u"switch_inline"_q;
								bData = QString::fromUtf8(btn.data);
								break;
							case BT::SwitchInlineSame:
								bType = u"switch_inline_same"_q;
								bData = QString::fromUtf8(btn.data);
								break;
							case BT::Game: bType = u"game"_q; break;
							case BT::Buy: bType = u"buy"_q; break;
							case BT::Auth:
								bType = u"auth"_q;
								bData = QString::fromUtf8(btn.data);
								break;
							case BT::UserProfile:
								bType = u"user_profile"_q;
								bData = QString::fromUtf8(btn.data);
								break;
							case BT::WebView:
								bType = u"webview"_q;
								bData = QString::fromUtf8(btn.data);
								break;
							case BT::SimpleWebView:
								bType = u"simple_webview"_q;
								bData = QString::fromUtf8(btn.data);
								break;
							case BT::CopyText:
								bType = u"copy_text"_q;
								bData = QString::fromUtf8(btn.data);
								break;
							case BT::Disabled: bType = u"disabled"_q; break;
							default: break;
							}
							if (!btn.text.isEmpty()) {
								QJsonObject bObj;
								bObj[u"text"_q] = btn.text;
								bObj[u"type"_q] = bType;
								bObj[u"data"_q] = bData;
								if (btn.type == BT::RequestPoll
									&& !btn.data.isEmpty()
									&& btn.data[0] != 0) {
									bObj[u"isQuiz"_q] = true;
								}
								AppendButtonVisual(bObj, btn, _session, this);
								richRow.append(bObj);
							}
						}
						if (!rArr.isEmpty()) {
							rkRows.append(rArr);
						}
						if (!richRow.isEmpty()) {
							richRows.append(richRow);
						}
					}
					if (!richRows.isEmpty()) {
						QJsonObject richObj;
						richObj[u"singleUse"_q] = bool(
							kb->data.flags & ReplyMarkupFlag::SingleUse);
						richObj[u"resize"_q] = bool(
							kb->data.flags & ReplyMarkupFlag::Resize);
						richObj[u"persistent"_q] = bool(
							kb->data.flags & ReplyMarkupFlag::Persistent);
						richObj[u"selective"_q] = bool(
							kb->data.flags & ReplyMarkupFlag::Selective);
						richObj[u"placeholder"_q] = kb->data.placeholder;
						richObj[u"rows"_q] = richRows;
						rkRich = std::move(richObj);
					}
				}
			}
		}
	}
	payload[u"replyKeyboard"_q] = rkRows;
	if (rkRich) {
		payload[u"replyKeyboardRich"_q] = *rkRich;
	}
	if (_activeHistory) {
		const auto *draft = _activeHistory->localDraft(
			_activeTopicRootId,
			PeerId());
		if (!draft || Data::DraftIsNull(draft)) {
			draft = _activeHistory->cloudDraft(_activeTopicRootId, PeerId());
		}
		if (draft && !Data::DraftIsNull(draft)) {
			payload[u"draftText"_q] = draft->textWithTags.text;
			payload[u"draftReplyId"_q] = QString::number(
				draft->reply.messageId.msg.bare);
		} else {
			payload[u"draftText"_q] = QString();
			payload[u"draftReplyId"_q] = u"0"_q;
		}
	}

	struct MergedMsg {
		int64_t sortId = 0;
		QJsonObject obj;
	};
	std::vector<MergedMsg> merged;
	std::set<int64_t> liveIds;
	int64_t minId = std::numeric_limits<int64_t>::max();
	int64_t maxId = 0;

	std::unordered_map<int64_t, int32_t> editCountMap;
	MsgId firstUnreadNonService = 0;
	MsgId firstUnreadAny = 0;
	if (_session && _activeHistory && !_lastSliceIds.empty()) {
		for (const auto &fullId : _lastSliceIds) {
			if (auto *item = _session->data().message(fullId)) {
				const int64_t bare = item->id.bare;
				if (bare > 0) {
					minId = std::min(minId, bare);
					maxId = std::max(maxId, bare);
				}
			}
		}
		if (maxId > 0 && _activePeerId) {
			editCountMap = FlutterBridge::AyuCountEditHistoryMap(
				_activePeerId.value,
				minId,
				maxId);
		}
		merged.reserve(_lastSliceIds.size());
		for (const auto &fullId : _lastSliceIds) {
			auto *item = _session->data().message(fullId);
			if (!item) {
				continue;
			}
			const int64_t bare = item->id.bare;
			liveIds.insert(bare);
			if (inboxReadTill.bare > 0
					&& !item->out()
					&& item->id > inboxReadTill) {
				if (!firstUnreadAny) {
					firstUnreadAny = item->id;
				}
				if (!firstUnreadNonService && !item->isService()) {
					firstUnreadNonService = item->id;
				}
			}
			const auto ecIt = editCountMap.find(bare);
			const int32_t editCount = (ecIt != editCountMap.end())
				? ecIt->second
				: 0;
			merged.push_back(MergedMsg{
				bare,
				SerializeMessage(item, _activePeerId, editCount),
			});
		}
		// Proactively warm avatars and small thumbs/stickers for visible tail messages.
		int avatarPreloadBudget = 16;
		int mediaPreloadBudget = 12;
		for (auto rIt = _lastSliceIds.rbegin();
				rIt != _lastSliceIds.rend()
					&& (avatarPreloadBudget > 0 || mediaPreloadBudget > 0);
				++rIt) {
			auto *item = _session->data().message(*rIt);
			if (!item) {
				continue;
			}
			if (avatarPreloadBudget > 0) {
				const auto sender = item->from();
				if (sender
						&& sender->hasUserpic()
						&& !_avatarViews.contains(sender->id.value)
						&& !_pendingAvatars.contains(sender->id.value)) {
					RequestAvatar(static_cast<int64_t>(sender->id.value), 88);
					avatarPreloadBudget--;
				}
			}
			if (mediaPreloadBudget > 0
					&& item->fullId().peer == _activePeerId) {
				if (const auto *media = item->media()) {
					if (media->photo()) {
						if (!_photoViews.contains(item->fullId())
								&& !_pendingPhotos.contains(item->fullId())) {
							RequestPhoto(
								static_cast<int64_t>(_activePeerId.value),
								item->id.bare,
								false);
							mediaPreloadBudget--;
						}
					} else if (auto *doc = media->document()) {
						if ((doc->sticker()
									|| doc->hasThumbnail()
									|| doc->isGifv()
									|| doc->isVideoFile()
									|| doc->isVideoMessage())
								&& !_docViews.contains(item->fullId())
								&& !_pendingDocs.contains(item->fullId())) {
							RequestSticker(
								static_cast<int64_t>(_activePeerId.value),
								item->id.bare);
							mediaPreloadBudget--;
						}
					}
				}
			}
		}
	}
	MsgId firstUnreadMsgId = firstUnreadNonService
		? firstUnreadNonService
		: firstUnreadAny;
	if (!firstUnreadMsgId && activeUnreadCount > 0 && inboxReadTill.bare > 0) {
		firstUnreadMsgId = MsgId(inboxReadTill.bare + 1);
	}
	payload[u"firstUnreadMsgId"_q] = QString::number(firstUnreadMsgId.bare);

	if (_activePeerId
		&& FlutterBridge::AyuShouldSaveDeletedMessages()) {
		const int64_t qMin = _lastSliceIds.empty()
			? 0
			: (_hasMoreOlder ? minId : 0);
		const int64_t qMax = (_hasMoreNewer && maxId > 0)
			? maxId
			: std::numeric_limits<int64_t>::max();
		const auto deletedList = FlutterBridge::AyuLoadDeletedInRange(
			_activePeerId.value,
			qMin,
			qMax,
			_activeTopicRootId.bare);
		std::unordered_map<int64_t, int32_t> delEditMap;
		if (!deletedList.empty()) {
			int64_t dMin = std::numeric_limits<int64_t>::max();
			int64_t dMax = 0;
			for (const auto &del : deletedList) {
				if (del.msgId > 0) {
					dMin = std::min(dMin, del.msgId);
					dMax = std::max(dMax, del.msgId);
				}
			}
			if (dMax > 0) {
				delEditMap = FlutterBridge::AyuCountEditHistoryMap(
					_activePeerId.value,
					dMin,
					dMax);
			}
		}
		for (const auto &del : deletedList) {
			if (liveIds.contains(del.msgId)) {
				continue;
			}
			QJsonObject dObj;
			dObj[u"msgId"_q] = QString::number(del.msgId);
			dObj[u"peerId"_q] = QString::number(del.peerId);
			dObj[u"groupedId"_q] = QString::number(
				static_cast<uint64_t>(del.groupedId));
			dObj[u"fromId"_q] = QString::number(del.fromId);
			dObj[u"fromName"_q] = QString::fromStdString(del.fromName);
			dObj[u"fromColorIndex"_q] = del.fromColorIndex;
			dObj[u"fromHasAvatar"_q] = (del.fromId != 0);
			dObj[u"date"_q] = static_cast<qint64>(del.date);
			dObj[u"editDate"_q] = 0;
			dObj[u"isOut"_q] = del.isOut;
			dObj[u"isRead"_q] = true;
			dObj[u"isService"_q] = false;
			dObj[u"text"_q] = QString::fromStdString(del.text);
			const auto entDoc = QJsonDocument::fromJson(
				QByteArray::fromStdString(del.entitiesJson));
			dObj[u"entities"_q] = entDoc.isArray() ? entDoc.array() : QJsonArray();
			dObj[u"replyToMsgId"_q] = QString::number(del.replyToMsgId);
			dObj[u"fwdFromName"_q] = QString::fromStdString(del.fwdFromName);
			dObj[u"reactions"_q] = QJsonArray();
			dObj[u"mediaType"_q] = QString::fromStdString(del.mediaType);
			int dw = 0;
			int dh = 0;
			if (!del.mediaBlobPath.empty() && del.mediaType == "photo") {
				const QSize imgSize = QImageReader(
					QString::fromStdString(del.mediaBlobPath)).size();
				if (imgSize.isValid()) {
					dw = imgSize.width();
					dh = imgSize.height();
				}
			}
			dObj[u"mediaWidth"_q] = dw;
			dObj[u"mediaHeight"_q] = dh;
			dObj[u"mediaLabel"_q] = QString::fromStdString(del.mediaLabel);
			dObj[u"localFilePath"_q] = QString::fromStdString(del.mediaBlobPath);
			dObj[u"isDeletedLocally"_q] = true;
			dObj[u"deletedAt"_q] = static_cast<qint64>(del.deletedAt);
			const auto dEcIt = delEditMap.find(del.msgId);
			dObj[u"editHistoryCount"_q] = (dEcIt != delEditMap.end())
				? dEcIt->second
				: 0;
			merged.push_back(MergedMsg{ del.msgId, std::move(dObj) });
		}
		std::stable_sort(
			merged.begin(),
			merged.end(),
			[](const MergedMsg &a, const MergedMsg &b) {
				return a.sortId < b.sortId;
			});
	}

	QJsonArray messagesArray;
	for (auto &entry : merged) {
		messagesArray.append(std::move(entry.obj));
	}

	payload[u"messages"_q] = messagesArray;
	PostJsonEvent("history_slice", ToUtf8Json(payload));
	if (_pendingJumpNotifyId > 0
			&& _activePeerId
			&& liveIds.contains(static_cast<int64_t>(_pendingJumpNotifyId.bare))) {
		const auto notifyId = _pendingJumpNotifyId;
		_pendingJumpNotifyId = 0;
		QJsonObject jObj;
		jObj[u"peerId"_q] = QString::number(_activePeerId.value);
		jObj[u"msgId"_q] = QString::number(notifyId.bare);
		PostJsonEvent("jump_ready", ToUtf8Json(jObj));
	}
}

void CoreBridgeController::SendMediaAdvanced(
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
		int64_t topicRootId) {
	if (!_session || peerIdRaw == 0 || pathsCsv.empty()) {
		return;
	}
	QStringList paths;
	const auto rawQ = QString::fromStdString(pathsCsv).trimmed();
	if (rawQ.startsWith(QLatin1Char('['))) {
		const auto doc = QJsonDocument::fromJson(rawQ.toUtf8());
		if (doc.isArray()) {
			for (const auto &v : doc.array()) {
				const auto p = v.toString().trimmed();
				if (!p.isEmpty() && QFileInfo::exists(p)) {
					paths.append(p);
					if (paths.size() >= 10) {
						break;
					}
				}
			}
		}
	} else {
		for (const auto &part : rawQ.split(QLatin1Char(','), Qt::SkipEmptyParts)) {
			const auto p = part.trimmed();
			if (!p.isEmpty() && QFileInfo::exists(p)) {
				paths.append(p);
				if (paths.size() >= 10) {
					break;
				}
			}
		}
	}
	if (paths.isEmpty()) {
		return;
	}
	auto list = Storage::PrepareMediaList(
		paths,
		320,
		_session->premium());
	if (list.files.empty()) {
		return;
	}
	const auto captionQ = QString::fromStdString(caption);
	if (!captionQ.trimmed().isEmpty()) {
		list.files.front().caption = TextWithTags{ captionQ, {} };
	}
	for (auto &file : list.files) {
		file.spoiler = spoiler;
		if (ttlSeconds > 0 && scheduleDate <= 0) {
			file.ttlSeconds = ttlSeconds;
		}
		file.sendLargePhotos = hdPhoto;
	}
	const auto peerId = PeerId(peerIdRaw);
	const auto history = _session->data().history(peerId);
	Api::SendAction action(history);
	action.options.silent = silent;
	if (scheduleDate > 0) {
		action.options.scheduled = TimeId(scheduleDate);
	}
	const auto effectiveTopic = (topicRootId != 0)
		? MsgId(topicRootId)
		: ((peerId == _activePeerId) ? _activeTopicRootId : MsgId(0));
	if (replyToMsgId > 0 || effectiveTopic != 0) {
		action.replyTo = FullReplyTo{
			.messageId = FullMsgId(
				peerId,
				(replyToMsgId > 0) ? MsgId(replyToMsgId) : effectiveTopic),
			.topicRootId = effectiveTopic,
		};
	}
	const auto album = (list.files.size() > 1)
		? std::make_shared<SendingAlbum>()
		: nullptr;
	_session->api().sendFiles(
		std::move(list),
		asDocument ? SendMediaType::File : SendMediaType::Photo,
		album,
		std::move(action));
}

void CoreBridgeController::SendMessageEx(
		uint64_t peerIdRaw,
		const std::string &text,
		int64_t replyToMsgId,
		int64_t topicRootId,
		const std::string &quoteText,
		int32_t quoteOffset,
		bool silent,
		int32_t scheduleDate,
		bool disableWebPreview,
		bool invertMedia) {
	if (!_session || peerIdRaw == 0) {
		return;
	}
	const auto textQ = QString::fromStdString(text);
	if (textQ.trimmed().isEmpty()) {
		return;
	}
	const auto peerId = PeerId(peerIdRaw);
	const auto history = _session->data().history(peerId);
	Api::SendAction action(history);
	action.clearDraft = (scheduleDate <= 0);
	action.options.silent = silent;
	if (scheduleDate > 0) {
		action.options.scheduled = TimeId(scheduleDate);
	}
	action.options.invertCaption = invertMedia;
	const auto effectiveTopic = (topicRootId != 0)
		? MsgId(topicRootId)
		: ((peerId == _activePeerId) ? _activeTopicRootId : MsgId(0));
	const auto quoteQ = QString::fromStdString(quoteText);
	if (replyToMsgId > 0 || effectiveTopic != 0 || !quoteQ.isEmpty()) {
		action.replyTo = FullReplyTo{
			.messageId = FullMsgId(
				peerId,
				(replyToMsgId > 0) ? MsgId(replyToMsgId) : effectiveTopic),
			.quote = TextWithEntities{ quoteQ, {} },
			.topicRootId = effectiveTopic,
			.quoteOffset = std::max<int>(0, quoteOffset),
		};
	}
	Api::MessageToSend message(action);
	message.textWithTags = TextWithTags{ textQ, {} };
	message.webPage.removed = disableWebPreview;
	message.webPage.invert = invertMedia;
	if (scheduleDate <= 0 && quoteQ.isEmpty() && Api::SendDice(message)) {
		return;
	}
	_session->api().sendMessage(std::move(message));
}

void CoreBridgeController::ToggleTodoItem(
		uint64_t peerIdRaw,
		int64_t msgId,
		int32_t todoId,
		bool completed) {
	if (!_session || peerIdRaw == 0 || msgId == 0 || todoId <= 0) {
		return;
	}
	const auto fullId = FullMsgId(PeerId(peerIdRaw), MsgId(msgId));
	_session->api().todoLists().toggleCompletion(fullId, todoId, completed);
}

void CoreBridgeController::LoadPollVoters(
		uint64_t peerIdRaw,
		int64_t msgId,
		const std::string &optionHex) {
	if (!_session || peerIdRaw == 0 || msgId == 0) {
		return;
	}
	const auto fullId = FullMsgId(PeerId(peerIdRaw), MsgId(msgId));
	auto *item = _session->data().message(fullId);
	if (!item || !item->isRegular() || !HasValidPeerInput(item->history()->peer)) {
		return;
	}
	const auto optionBytes = QByteArray::fromHex(
		QByteArray::fromStdString(optionHex));
	if (!optionHex.empty() && optionBytes.isEmpty()) {
		QJsonObject out;
		out[u"peerId"_q] = QString::number(static_cast<qulonglong>(peerIdRaw));
		out[u"msgId"_q] = QString::number(msgId);
		out[u"optionHex"_q] = QString::fromStdString(optionHex);
		out[u"count"_q] = 0;
		out[u"voters"_q] = QJsonArray();
		out[u"error"_q] = u"INVALID_OPTION"_q;
		PostJsonEvent("poll_voters", ToUtf8Json(out));
		return;
	}
	using Flag = MTPmessages_GetPollVotes::Flag;
	const auto flags = optionBytes.isEmpty()
		? Flag(0)
		: Flag::f_option;
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	_session->api().request(MTPmessages_GetPollVotes(
		MTP_flags(flags),
		item->history()->peer->input(),
		MTP_int(item->id),
		MTP_bytes(optionBytes),
		MTP_string(),
		MTP_int(50)
	)).done([this, alive, capturedSession, peerIdRaw, msgId, optionHex](
			const MTPmessages_VotesList &result) {
		if (!*alive || _session != capturedSession || !_session) {
			return;
		}
		QJsonArray votersArr;
		int count = 0;
		result.match([&](const MTPDmessages_votesList &data) {
			count = data.vcount().v;
			auto &owner = _session->data();
			owner.processUsers(data.vusers());
			owner.processChats(data.vchats());
			for (const auto &vote : data.vvotes().v) {
				vote.match([&](const auto &v) {
					const auto peer = owner.peer(peerFromMTP(v.vpeer()));
					QJsonObject vo;
					vo[u"peerId"_q] = QString::number(peer->id.value);
					vo[u"name"_q] = peer->name();
					vo[u"username"_q] = peer->username();
					vo[u"colorIndex"_q] = static_cast<int>(peer->colorIndex());
					vo[u"initials"_q] = PeerInitials(peer->name());
					vo[u"hasAvatar"_q] = peer->hasUserpic();
					vo[u"date"_q] = static_cast<qint64>(v.vdate().v);
					votersArr.append(vo);
				});
			}
		});
		QJsonObject out;
		out[u"peerId"_q] = QString::number(static_cast<qulonglong>(peerIdRaw));
		out[u"msgId"_q] = QString::number(msgId);
		out[u"optionHex"_q] = QString::fromStdString(optionHex);
		out[u"count"_q] = count;
		out[u"voters"_q] = votersArr;
		PostJsonEvent("poll_voters", ToUtf8Json(out));
	}).fail([alive, peerIdRaw, msgId, optionHex](const MTP::Error &error) {
		if (!*alive) {
			return;
		}
		QJsonObject out;
		out[u"peerId"_q] = QString::number(static_cast<qulonglong>(peerIdRaw));
		out[u"msgId"_q] = QString::number(msgId);
		out[u"optionHex"_q] = QString::fromStdString(optionHex);
		out[u"count"_q] = 0;
		out[u"voters"_q] = QJsonArray();
		out[u"error"_q] = error.type();
		PostJsonEvent("poll_voters", ToUtf8Json(out));
	}).send();
}

void CoreBridgeController::UnlockPaidMedia(
		uint64_t peerIdRaw,
		int64_t msgId) {
	if (!_session || peerIdRaw == 0 || msgId == 0) {
		return;
	}
	const auto fullId = FullMsgId(PeerId(peerIdRaw), MsgId(msgId));
	auto *item = _session->data().message(fullId);
	if (!item || !HasValidPeerInput(item->history()->peer)) {
		return;
	}
	const auto invoice = MTP_inputInvoiceMessage(
		item->history()->peer->input(),
		MTP_int(item->id.bare));
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	const auto emitDone = [peerIdRaw, msgId](
			bool ok,
			const QString &err = QString()) {
		QJsonObject out;
		out[u"ok"_q] = ok;
		out[u"peerId"_q] = QString::number(static_cast<qulonglong>(peerIdRaw));
		out[u"msgId"_q] = QString::number(msgId);
		if (!err.isEmpty()) {
			out[u"error"_q] = err;
		}
		PostJsonEvent("paid_media_unlocked", ToUtf8Json(out));
	};
	_session->api().request(MTPpayments_GetPaymentForm(
		MTP_flags(0),
		invoice,
		MTPDataJSON()
	)).done([this, alive, capturedSession, invoice, emitDone](
			const MTPpayments_PaymentForm &result) {
		if (!*alive || _session != capturedSession || !_session) {
			return;
		}
		int64 formId = 0;
		bool hasForm = false;
		result.match([&](const MTPDpayments_paymentFormStars &data) {
			formId = data.vform_id().v;
			hasForm = true;
		}, [&](const MTPDpayments_paymentFormStarGift &data) {
			formId = data.vform_id().v;
			hasForm = true;
		}, [](const MTPDpayments_paymentForm &) {});
		if (!hasForm) {
			emitDone(false, u"UNEXPECTED_PAYMENT_FORM"_q);
			return;
		}
		capturedSession->api().request(MTPpayments_SendStarsForm(
			MTP_long(formId),
			invoice
		)).done([this, alive, capturedSession, emitDone](
				const MTPpayments_PaymentResult &payResult) {
			if (!*alive || _session != capturedSession || !_session) {
				return;
			}
			payResult.match([&](const MTPDpayments_paymentResult &data) {
				capturedSession->api().applyUpdates(data.vupdates());
				capturedSession->credits().load(true);
				ScheduleHistoryEmit();
				emitDone(true);
			}, [&](const MTPDpayments_paymentVerificationNeeded &) {
				emitDone(false, u"VERIFICATION_NEEDED"_q);
			});
		}).fail([alive, emitDone](const MTP::Error &error) {
			if (!*alive) {
				return;
			}
			emitDone(false, error.type());
		}).send();
	}).fail([alive, emitDone](const MTP::Error &error) {
		if (!*alive) {
			return;
		}
		emitDone(false, error.type());
	}).send();
}

void CoreBridgeController::SearchChatMessagesEx(
		uint64_t peerIdRaw,
		const std::string &query,
		uint64_t fromPeerIdRaw,
		int32_t minDate,
		int32_t maxDate) {
	if (!_session || peerIdRaw == 0) {
		return;
	}
	auto *peer = _session->data().peerLoaded(PeerId(peerIdRaw));
	if (!HasValidPeerInput(peer)) {
		return;
	}
	const auto q = QString::fromStdString(query).trimmed();
	PeerData *fromPeer = (fromPeerIdRaw != 0)
		? _session->data().peerLoaded(PeerId(fromPeerIdRaw))
		: nullptr;
	if (fromPeer && !HasValidPeerInput(fromPeer)) {
		fromPeer = nullptr;
	}
	if (q.isEmpty() && !fromPeer && minDate <= 0 && maxDate <= 0) {
		return;
	}
	using Flag = MTPmessages_Search::Flag;
	auto flags = MTPmessages_Search::Flags(0);
	if (fromPeer) {
		flags |= Flag::f_from_id;
	}
	auto req = MTPmessages_Search(
		MTP_flags(flags),
		peer->input(),
		MTP_string(q),
		fromPeer ? fromPeer->input() : MTP_inputPeerEmpty(),
		MTPInputPeer(),
		MTPVector<MTPReaction>(),
		MTP_int(0),
		MTP_inputMessagesFilterEmpty(),
		MTP_int(std::max(0, minDate)),
		MTP_int(std::max(0, maxDate)),
		MTP_int(0),
		MTP_int(0),
		MTP_int(50),
		MTP_int(0),
		MTP_int(0),
		MTP_long(0));
	const auto peerId = peer->id;
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	_session->api().request(std::move(req)).done(
		[this, alive, capturedSession, peerId, peerIdRaw, q](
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
			out[u"query"_q] = q;
			out[u"fullCount"_q] = parsed.fullCount;
			out[u"messages"_q] = arr;
			PostJsonEvent("chat_search_results", ToUtf8Json(out));
		}).send();
}

void CoreBridgeController::TranslateChat(
		uint64_t peerIdRaw,
		const std::string &toLang,
		bool enabled) {
	if (!_session || peerIdRaw == 0) {
		return;
	}
	auto *peer = _session->data().peerLoaded(PeerId(peerIdRaw));
	if (!peer) {
		return;
	}
	peer->saveTranslationDisabled(!enabled);

	auto toLangQ = QString::fromStdString(toLang).trimmed();
	if (toLangQ.isEmpty()) {
		toLangQ = Lang::GetInstance().id();
		if (toLangQ.isEmpty()) {
			toLangQ = u"en"_q;
		}
	}
	const auto dash = toLangQ.indexOf(QLatin1Char('-'));
	if (dash > 0) {
		toLangQ = toLangQ.left(dash);
	}

	if (!enabled) {
		QJsonObject out;
		out[u"peerId"_q] = QString::number(static_cast<qulonglong>(peerIdRaw));
		out[u"enabled"_q] = false;
		out[u"lang"_q] = toLangQ;
		out[u"translations"_q] = QJsonObject();
		PostJsonEvent("chat_translation_state", ToUtf8Json(out));
		return;
	}

	QVector<MTPint> mtpIds;
	std::vector<int64_t> msgIds;
	if (_activePeerId == peer->id && !_lastSliceIds.empty()) {
		for (auto it = _lastSliceIds.rbegin();
				it != _lastSliceIds.rend() && msgIds.size() < 30;
				++it) {
			if (auto *item = _session->data().message(*it)) {
				if (!item->isService()
						&& item->isRegular()
						&& !item->originalText().text.trimmed().isEmpty()) {
					mtpIds.append(MTP_int(item->id.bare));
					msgIds.push_back(item->id.bare);
				}
			}
		}
	}
	if (mtpIds.isEmpty()) {
		QJsonObject out;
		out[u"peerId"_q] = QString::number(static_cast<qulonglong>(peerIdRaw));
		out[u"enabled"_q] = true;
		out[u"lang"_q] = toLangQ;
		out[u"translations"_q] = QJsonObject();
		PostJsonEvent("chat_translation_state", ToUtf8Json(out));
		return;
	}

	if (!HasValidPeerInput(peer)) {
		return;
	}
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	using Flag = MTPmessages_TranslateText::Flag;
	_session->api().request(MTPmessages_TranslateText(
		MTP_flags(Flag::f_peer | Flag::f_id),
		peer->input(),
		MTP_vector<MTPint>(mtpIds),
		MTPVector<MTPTextWithEntities>(),
		MTP_string(toLangQ),
		MTPstring()
	)).done([this, alive, capturedSession, peerIdRaw, msgIds, toLangQ](
			const MTPmessages_TranslatedText &result) {
		if (!*alive || _session != capturedSession || !_session) {
			return;
		}
		QJsonObject translations;
		const auto &vec = result.data().vresult().v;
		const auto count = std::min<int>(
			vec.size(),
			static_cast<int>(msgIds.size()));
		for (int i = 0; i < count; ++i) {
			const auto txt = Api::ParseTextWithEntities(_session, vec[i]).text;
			if (!txt.isEmpty()) {
				translations[QString::number(msgIds[i])] = txt;
			}
		}
		QJsonObject out;
		out[u"peerId"_q] = QString::number(static_cast<qulonglong>(peerIdRaw));
		out[u"enabled"_q] = true;
		out[u"lang"_q] = toLangQ;
		out[u"translations"_q] = translations;
		PostJsonEvent("chat_translation_state", ToUtf8Json(out));
	}).fail([this, alive, peerIdRaw, toLangQ](const MTP::Error &error) {
		if (!*alive) {
			return;
		}
		QJsonObject out;
		out[u"peerId"_q] = QString::number(static_cast<qulonglong>(peerIdRaw));
		out[u"enabled"_q] = true;
		out[u"lang"_q] = toLangQ;
		out[u"error"_q] = error.type();
		out[u"translations"_q] = QJsonObject();
		PostJsonEvent("chat_translation_state", ToUtf8Json(out));
	}).send();
}

namespace {

void EmitEconomyActionResult(
		const QString &action,
		bool ok,
		const QString &error = QString(),
		const QJsonObject &extra = QJsonObject()) {
	QJsonObject out = extra;
	out[u"action"_q] = action;
	out[u"ok"_q] = ok;
	out[u"error"_q] = error;
	PostJsonEvent("economy_action_result", ToUtf8Json(out));
}

uint64_t ParseJsonU64(const QJsonObject &obj, const QString &key) {
	const auto val = obj.value(key);
	if (val.isString()) {
		bool ok = false;
		const auto parsed = val.toString().toULongLong(&ok);
		return ok ? static_cast<uint64_t>(parsed) : 0ULL;
	}
	if (val.isDouble()) {
		const auto v = val.toInteger(0);
		return (v > 0) ? static_cast<uint64_t>(v) : 0ULL;
	}
	return 0ULL;
}

int64_t ParseJsonI64(const QJsonObject &obj, const QString &key) {
	const auto val = obj.value(key);
	if (val.isString()) {
		bool ok = false;
		const auto parsed = val.toString().toLongLong(&ok);
		return ok ? static_cast<int64_t>(parsed) : 0LL;
	}
	if (val.isDouble()) {
		return static_cast<int64_t>(val.toInteger(0));
	}
	return 0LL;
}

UserData *ResolveUserForBridge(
		not_null<Main::Session*> session,
		int64_t userIdRaw) {
	if (userIdRaw == 0) {
		return nullptr;
	}
	const auto raw = static_cast<uint64>(userIdRaw);
	if (auto *u = session->data().userLoaded(UserId(raw))) {
		return u;
	}
	if (auto *p = session->data().peerLoaded(PeerId(raw))) {
		return p->asUser();
	}
	return nullptr;
}

PeerData *ResolvePeerForBridge(
		not_null<Main::Session*> session,
		uint64_t peerIdRaw) {
	if (peerIdRaw == 0) {
		return nullptr;
	}
	if (auto *p = session->data().peerLoaded(PeerId(peerIdRaw))) {
		return p;
	}
	if (auto *u = session->data().userLoaded(UserId(peerIdRaw))) {
		return u;
	}
	return nullptr;
}

QString RevenueLineHexColor(const Data::StatisticalChart::Line &line) {
	if (line.color.isValid()) {
		return line.color.name(QColor::HexRgb);
	}
	if (line.colorKey == u"BLUE"_q) return u"#4CA4F5"_q;
	if (line.colorKey == u"GREEN"_q) return u"#66C97E"_q;
	if (line.colorKey == u"RED"_q) return u"#E06C75"_q;
	if (line.colorKey == u"GOLDEN"_q) return u"#E5C07B"_q;
	if (line.colorKey == u"LIGHTBLUE"_q) return u"#56B6C2"_q;
	if (line.colorKey == u"LIGHTGREEN"_q) return u"#98C379"_q;
	if (line.colorKey == u"ORANGE"_q) return u"#F0934D"_q;
	if (line.colorKey == u"INDIGO"_q) return u"#6C7BFF"_q;
	if (line.colorKey == u"PURPLE"_q) return u"#B388EB"_q;
	if (line.colorKey == u"CYAN"_q) return u"#4ECDC4"_q;
	return QString();
}

QJsonObject SerializeRevenueGraph(
		const Data::StatisticalGraph &g,
		const QString &id,
		const QString &title) {
	QJsonObject o;
	o[u"id"_q] = id;
	o[u"title"_q] = title;
	o[u"type"_q] = u"line"_q;
	o[u"isPercentage"_q] = g.chart.hasPercentages;
	o[u"isStacked"_q] = false;
	o[u"hasZoom"_q] = !g.zoomToken.isEmpty();
	if (!g.error.isEmpty()) {
		o[u"error"_q] = g.error;
	}
	if (!g.zoomToken.isEmpty()) {
		o[u"token"_q] = g.zoomToken;
	}
	QJsonArray xArr;
	for (const auto xVal : g.chart.x) {
		xArr.append(static_cast<qint64>(xVal));
	}
	o[u"xTimestamps"_q] = xArr;
	QJsonArray seriesArr;
	for (const auto &line : g.chart.lines) {
		QJsonObject so;
		so[u"id"_q] = line.idString;
		so[u"name"_q] = line.name;
		const auto colorHex = RevenueLineHexColor(line);
		if (!colorHex.isEmpty()) {
			so[u"color"_q] = colorHex;
		}
		QJsonArray valArr;
		for (const auto yVal : line.y) {
			valArr.append(static_cast<double>(yVal));
		}
		so[u"values"_q] = valArr;
		seriesArr.append(so);
	}
	o[u"series"_q] = seriesArr;
	return o;
}

qint64 StarsAmountToInt64(const MTPStarsAmount &tl) {
	return tl.match([](const MTPDstarsAmount &d) -> qint64 {
		return static_cast<qint64>(d.vamount().v);
	}, [](const MTPDstarsTonAmount &d) -> qint64 {
		return static_cast<qint64>(d.vamount().v);
	});
}

void AppendInvoiceFields(QJsonObject &out, const MTPDinvoice &inv) {
	out[u"currency"_q] = qs(inv.vcurrency());
	QJsonArray pricesArr;
	qint64 totalAmount = 0;
	for (const auto &lp : inv.vprices().v) {
		const auto &lpd = lp.data();
		const auto amt = static_cast<qint64>(lpd.vamount().v);
		totalAmount += amt;
		QJsonObject po;
		po[u"label"_q] = qs(lpd.vlabel());
		po[u"amount"_q] = amt;
		pricesArr.append(po);
	}
	out[u"prices"_q] = pricesArr;
	out[u"totalAmount"_q] = totalAmount;
	out[u"isTest"_q] = inv.is_test();
	out[u"isFlexible"_q] = inv.is_flexible();
	out[u"isRecurring"_q] = inv.is_recurring();
	out[u"nameRequested"_q] = inv.is_name_requested();
	out[u"phoneRequested"_q] = inv.is_phone_requested();
	out[u"emailRequested"_q] = inv.is_email_requested();
	out[u"shippingRequested"_q] = inv.is_shipping_address_requested();
	out[u"maxTipAmount"_q] = static_cast<qint64>(
		inv.vmax_tip_amount().value_or_empty());
	QJsonArray tipsArr;
	if (const auto tips = inv.vsuggested_tip_amounts()) {
		for (const auto &t : tips->v) {
			tipsArr.append(static_cast<qint64>(t.v));
		}
	}
	out[u"suggestedTips"_q] = tipsArr;
	out[u"termsUrl"_q] = qs(inv.vterms_url().value_or_empty());
	out[u"subscriptionPeriod"_q] = inv.vsubscription_period().value_or_empty();
}

} // namespace

void CoreBridgeController::LoadPremiumGiftOptions(int64_t peerIdRaw) {
	if (!_session) {
		return;
	}
	auto *peer = (peerIdRaw != 0)
		? ResolvePeerForBridge(_session, static_cast<uint64_t>(peerIdRaw))
		: nullptr;
	using Flag = MTPpayments_GetPremiumGiftCodeOptions::Flag;
	const bool hasBoostPeer = (peer != nullptr
		&& peer->isChannel()
		&& HasValidPeerInput(peer));
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	_session->api().request(MTPpayments_GetPremiumGiftCodeOptions(
		MTP_flags(hasBoostPeer ? Flag::f_boost_peer : Flag(0)),
		hasBoostPeer ? peer->input() : MTPInputPeer()
	)).done([this, alive, capturedSession, peerIdRaw](
			const MTPVector<MTPPremiumGiftCodeOption> &result) {
		if (!*alive || _session != capturedSession || !_session) {
			return;
		}
		QJsonArray optionsArr;
		for (const auto &opt : result.v) {
			const auto &d = opt.data();
			const auto currency = qs(d.vcurrency());
			const auto amount = static_cast<qint64>(d.vamount().v);
			QJsonObject o;
			o[u"months"_q] = d.vmonths().v;
			o[u"currency"_q] = currency;
			o[u"amount"_q] = amount;
			o[u"starsAmount"_q] = (currency == u"XTR"_q)
				? amount
				: qint64(0);
			o[u"users"_q] = d.vusers().v;
			o[u"storeProduct"_q] = qs(d.vstore_product().value_or_empty());
			optionsArr.append(o);
		}
		QJsonObject out;
		out[u"peerId"_q] = QString::number(static_cast<qulonglong>(peerIdRaw));
		out[u"options"_q] = optionsArr;
		PostJsonEvent("premium_gift_options", ToUtf8Json(out));
	}).fail([alive, peerIdRaw](const MTP::Error &error) {
		if (!*alive) {
			return;
		}
		QJsonObject out;
		out[u"peerId"_q] = QString::number(static_cast<qulonglong>(peerIdRaw));
		out[u"options"_q] = QJsonArray();
		out[u"error"_q] = error.type();
		PostJsonEvent("premium_gift_options", ToUtf8Json(out));
	}).send();
}

void CoreBridgeController::GiftPremiumStars(
		int64_t userIdRaw,
		int32_t months,
		const std::string &messageUtf8) {
	if (!_session) {
		return;
	}
	auto *user = ResolveUserForBridge(_session, userIdRaw);
	if (!HasValidPeerInput(user)) {
		EmitEconomyActionResult(
			u"gift_premium_stars"_q,
			false,
			user ? u"PEER_ID_INVALID"_q : u"USER_NOT_FOUND"_q);
		return;
	}
	const auto msgQ = QString::fromStdString(messageUtf8).trimmed();
	using Flag = MTPDinputInvoicePremiumGiftStars::Flag;
	const auto invoice = MTP_inputInvoicePremiumGiftStars(
		MTP_flags(msgQ.isEmpty() ? Flag(0) : Flag::f_message),
		user->inputUser(),
		MTP_int(months),
		MTP_textWithEntities(
			MTP_string(msgQ),
			MTP_vector<MTPMessageEntity>()));
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	_session->api().request(MTPpayments_GetPaymentForm(
		MTP_flags(0),
		invoice,
		MTPDataJSON()
	)).done([this, alive, capturedSession, invoice](
			const MTPpayments_PaymentForm &result) {
		if (!*alive || _session != capturedSession || !_session) {
			return;
		}
		int64 formId = 0;
		bool hasForm = false;
		result.match([&](const MTPDpayments_paymentFormStars &data) {
			formId = data.vform_id().v;
			hasForm = true;
		}, [&](const MTPDpayments_paymentFormStarGift &data) {
			formId = data.vform_id().v;
			hasForm = true;
		}, [](const MTPDpayments_paymentForm &) {});
		if (!hasForm) {
			EmitEconomyActionResult(
				u"gift_premium_stars"_q,
				false,
				u"UNEXPECTED_PAYMENT_FORM"_q);
			return;
		}
		capturedSession->api().request(MTPpayments_SendStarsForm(
			MTP_long(formId),
			invoice
		)).done([this, alive, capturedSession](
				const MTPpayments_PaymentResult &payResult) {
			if (!*alive || _session != capturedSession || !_session) {
				return;
			}
			payResult.match([&](const MTPDpayments_paymentResult &data) {
				capturedSession->api().applyUpdates(data.vupdates());
				capturedSession->credits().load(true);
				EmitEconomyActionResult(u"gift_premium_stars"_q, true);
			}, [&](const MTPDpayments_paymentVerificationNeeded &data) {
				QJsonObject extra;
				extra[u"url"_q] = qs(data.vurl());
				EmitEconomyActionResult(
					u"gift_premium_stars"_q,
					false,
					u"VERIFICATION_NEEDED"_q,
					extra);
			});
		}).fail([alive](const MTP::Error &error) {
			if (!*alive) {
				return;
			}
			EmitEconomyActionResult(
				u"gift_premium_stars"_q,
				false,
				error.type());
		}).send();
	}).fail([alive](const MTP::Error &error) {
		if (!*alive) {
			return;
		}
		EmitEconomyActionResult(
			u"gift_premium_stars"_q,
			false,
			error.type());
	}).send();
}

void CoreBridgeController::GiftCodeAction(
		const std::string &slugUtf8,
		bool apply) {
	if (!_session) {
		return;
	}
	const auto slugQ = QString::fromStdString(slugUtf8).trimmed();
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	if (slugQ.isEmpty()) {
		if (apply) {
			EmitEconomyActionResult(
				u"apply_gift_code"_q,
				false,
				u"EMPTY_SLUG"_q);
		} else {
			QJsonObject out;
			out[u"slug"_q] = QString();
			out[u"valid"_q] = false;
			out[u"error"_q] = u"EMPTY_SLUG"_q;
			PostJsonEvent("gift_code_info", ToUtf8Json(out));
		}
		return;
	}
	if (apply) {
		_session->api().request(MTPpayments_ApplyGiftCode(
			MTP_string(slugQ)
		)).done([this, alive, capturedSession](const MTPUpdates &result) {
			if (!*alive || _session != capturedSession || !_session) {
				return;
			}
			capturedSession->api().applyUpdates(result);
			EmitEconomyActionResult(u"apply_gift_code"_q, true);
		}).fail([alive](const MTP::Error &error) {
			if (!*alive) {
				return;
			}
			EmitEconomyActionResult(
				u"apply_gift_code"_q,
				false,
				error.type());
		}).send();
		return;
	}
	_session->api().request(MTPpayments_CheckGiftCode(
		MTP_string(slugQ)
	)).done([this, alive, capturedSession, slugQ](
			const MTPpayments_CheckedGiftCode &result) {
		if (!*alive || _session != capturedSession || !_session) {
			return;
		}
		const auto &d = result.data();
		capturedSession->data().processUsers(d.vusers());
		capturedSession->data().processChats(d.vchats());
		const auto fromPeerId = d.vfrom_id()
			? peerFromMTP(*d.vfrom_id())
			: PeerId();
		auto *fromPeer = fromPeerId
			? capturedSession->data().peerLoaded(fromPeerId)
			: nullptr;
		const auto toPeerId = d.vto_id()
			? peerFromUser(*d.vto_id())
			: PeerId();
		auto *toPeer = toPeerId
			? capturedSession->data().peerLoaded(toPeerId)
			: nullptr;
		QJsonObject out;
		out[u"slug"_q] = slugQ;
		out[u"months"_q] = d.vdays().v / 30;
		out[u"fromPeerId"_q] = QString::number(fromPeerId.value);
		out[u"fromName"_q] = fromPeer ? fromPeer->name() : QString();
		out[u"toPeerId"_q] = QString::number(toPeerId.value);
		out[u"toName"_q] = toPeer ? toPeer->name() : QString();
		out[u"date"_q] = static_cast<qint64>(d.vdate().v);
		out[u"usedDate"_q] = static_cast<qint64>(d.vused_date().value_or_empty());
		out[u"isGiveaway"_q] = d.is_via_giveaway();
		out[u"giveawayMsgId"_q] = QString::number(
			static_cast<qulonglong>(d.vgiveaway_msg_id().value_or_empty()));
		out[u"valid"_q] = (d.vdays().v > 0);
		out[u"error"_q] = QString();
		PostJsonEvent("gift_code_info", ToUtf8Json(out));
	}).fail([alive, slugQ](const MTP::Error &error) {
		if (!*alive) {
			return;
		}
		QJsonObject out;
		out[u"slug"_q] = slugQ;
		out[u"months"_q] = 0;
		out[u"fromPeerId"_q] = u"0"_q;
		out[u"fromName"_q] = QString();
		out[u"toPeerId"_q] = u"0"_q;
		out[u"usedDate"_q] = 0;
		out[u"isGiveaway"_q] = false;
		out[u"valid"_q] = false;
		out[u"error"_q] = error.type();
		PostJsonEvent("gift_code_info", ToUtf8Json(out));
	}).send();
}

void CoreBridgeController::LoadGiveawayInfo(int64_t peerIdRaw, int64_t msgId) {
	if (!_session || peerIdRaw == 0 || msgId == 0) {
		return;
	}
	auto *peer = ResolvePeerForBridge(
		_session,
		static_cast<uint64_t>(peerIdRaw));
	if (!HasValidPeerInput(peer)) {
		return;
	}
	int monthsFromMsg = 0;
	qint64 starsFromMsg = 0;
	if (auto *item = _session->data().message(
			FullMsgId(peer->id, MsgId(msgId)))) {
		if (const auto *media = item->media()) {
			if (const auto *gs = media->giveawayStart()) {
				monthsFromMsg = gs->months;
				starsFromMsg = static_cast<qint64>(gs->credits);
			} else if (const auto *gr = media->giveawayResults()) {
				monthsFromMsg = gr->months;
				starsFromMsg = static_cast<qint64>(gr->credits);
			}
		}
	}
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	_session->api().request(MTPpayments_GetGiveawayInfo(
		peer->input(),
		MTP_int(msgId)
	)).done([this, alive, capturedSession, peerIdRaw, msgId, monthsFromMsg, starsFromMsg](
			const MTPpayments_GiveawayInfo &result) {
		if (!*alive || _session != capturedSession || !_session) {
			return;
		}
		QJsonObject out;
		out[u"peerId"_q] = QString::number(static_cast<qulonglong>(peerIdRaw));
		out[u"msgId"_q] = QString::number(msgId);
		out[u"months"_q] = monthsFromMsg;
		result.match([&](const MTPDpayments_giveawayInfo &d) {
			QString reason;
			if (d.is_preparing_results()) {
				reason = u"preparing_results"_q;
			} else if (d.vjoined_too_early_date()) {
				reason = u"joined_too_early"_q;
			} else if (d.vadmin_disallowed_chat_id()) {
				reason = u"admin_disallowed"_q;
			} else if (d.vdisallowed_country()) {
				reason = u"country:"_q + qs(*d.vdisallowed_country());
			}
			out[u"isResults"_q] = false;
			out[u"preparingResults"_q] = d.is_preparing_results();
			out[u"refunded"_q] = false;
			out[u"startDate"_q] = static_cast<qint64>(d.vstart_date().v);
			out[u"finishDate"_q] = 0;
			out[u"joinedTooEarlyDate"_q] = static_cast<qint64>(
				d.vjoined_too_early_date().value_or_empty());
			out[u"adminDisallowedChatId"_q] = QString::number(
				static_cast<qulonglong>(
					d.vadmin_disallowed_chat_id().value_or_empty()));
			out[u"disallowedCountry"_q] = d.vdisallowed_country()
				? qs(*d.vdisallowed_country())
				: QString();
			out[u"winnersCount"_q] = 0;
			out[u"activatedCount"_q] = 0;
			out[u"isWinner"_q] = false;
			out[u"giftCodeSlug"_q] = QString();
			out[u"disallowedReason"_q] = reason;
			out[u"participating"_q] = d.is_participating();
			out[u"starsCount"_q] = starsFromMsg;
		}, [&](const MTPDpayments_giveawayInfoResults &d) {
			const auto starsPrize = static_cast<qint64>(
				d.vstars_prize().value_or_empty());
			out[u"isResults"_q] = true;
			out[u"preparingResults"_q] = false;
			out[u"refunded"_q] = d.is_refunded();
			out[u"startDate"_q] = static_cast<qint64>(d.vstart_date().v);
			out[u"finishDate"_q] = static_cast<qint64>(d.vfinish_date().v);
			out[u"untilDate"_q] = static_cast<qint64>(d.vfinish_date().v);
			out[u"winnersCount"_q] = d.vwinners_count().v;
			out[u"activatedCount"_q] = d.vactivated_count().value_or_empty();
			out[u"isWinner"_q] = d.is_winner();
			out[u"giftCodeSlug"_q] = qs(d.vgift_code_slug().value_or_empty());
			out[u"disallowedReason"_q] = d.is_refunded()
				? u"refunded"_q
				: QString();
			out[u"participating"_q] = false;
			out[u"starsCount"_q] = (starsPrize > 0) ? starsPrize : starsFromMsg;
		});
		PostJsonEvent("giveaway_info", ToUtf8Json(out));
	}).fail([alive, peerIdRaw, msgId](const MTP::Error &error) {
		if (!*alive) {
			return;
		}
		QJsonObject out;
		out[u"peerId"_q] = QString::number(static_cast<qulonglong>(peerIdRaw));
		out[u"msgId"_q] = QString::number(msgId);
		out[u"error"_q] = error.type();
		PostJsonEvent("giveaway_info", ToUtf8Json(out));
	}).send();
}

void CoreBridgeController::LoadStarsOptions(int64_t userIdRaw) {
	if (!_session) {
		return;
	}
	struct State {
		bool topupDone = false;
		bool giftDone = false;
		QJsonArray topup;
		QJsonArray gift;
		QString error;
	};
	auto state = std::make_shared<State>();
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	const auto maybeEmit = [this, alive, capturedSession, userIdRaw, state]() {
		if (!*alive || _session != capturedSession || !_session) {
			return;
		}
		if (!state->topupDone || !state->giftDone) {
			return;
		}
		QJsonObject out;
		out[u"userId"_q] = QString::number(static_cast<qulonglong>(userIdRaw));
		out[u"topup"_q] = state->topup;
		out[u"gift"_q] = state->gift;
		if (!state->error.isEmpty()) {
			out[u"error"_q] = state->error;
		}
		PostJsonEvent("stars_options", ToUtf8Json(out));
	};

	_session->api().request(MTPpayments_GetStarsTopupOptions(
	)).done([state, maybeEmit](const MTPVector<MTPStarsTopupOption> &result) {
		for (const auto &opt : result.v) {
			const auto &d = opt.data();
			QJsonObject o;
			o[u"stars"_q] = static_cast<qint64>(d.vstars().v);
			o[u"currency"_q] = qs(d.vcurrency());
			o[u"amount"_q] = static_cast<qint64>(d.vamount().v);
			o[u"extended"_q] = d.is_extended();
			o[u"storeProduct"_q] = qs(d.vstore_product().value_or_empty());
			state->topup.append(o);
		}
		state->topupDone = true;
		maybeEmit();
	}).fail([state, maybeEmit](const MTP::Error &error) {
		if (state->error.isEmpty()) {
			state->error = error.type();
		}
		state->topupDone = true;
		maybeEmit();
	}).send();

	auto *user = ResolveUserForBridge(_session, userIdRaw);
	if (user && !HasValidPeerInput(user)) {
		user = nullptr;
	}
	using Flag = MTPpayments_GetStarsGiftOptions::Flag;
	_session->api().request(MTPpayments_GetStarsGiftOptions(
		MTP_flags(user ? Flag::f_user_id : Flag(0)),
		user ? user->inputUser() : MTPInputUser()
	)).done([state, maybeEmit](const MTPVector<MTPStarsGiftOption> &result) {
		for (const auto &opt : result.v) {
			const auto &d = opt.data();
			QJsonObject o;
			o[u"stars"_q] = static_cast<qint64>(d.vstars().v);
			o[u"currency"_q] = qs(d.vcurrency());
			o[u"amount"_q] = static_cast<qint64>(d.vamount().v);
			o[u"extended"_q] = d.is_extended();
			o[u"isGift"_q] = true;
			o[u"storeProduct"_q] = qs(d.vstore_product().value_or_empty());
			state->gift.append(o);
		}
		state->giftDone = true;
		maybeEmit();
	}).fail([state, maybeEmit](const MTP::Error &error) {
		if (state->error.isEmpty()) {
			state->error = error.type();
		}
		state->giftDone = true;
		maybeEmit();
	}).send();
}

void CoreBridgeController::LoadStarsRevenue(int64_t peerIdRaw, bool isTon) {
	if (!_session) {
		return;
	}
	auto *peer = (peerIdRaw == 0)
		? static_cast<PeerData*>(_session->user())
		: ResolvePeerForBridge(_session, static_cast<uint64_t>(peerIdRaw));
	if (!HasValidPeerInput(peer)) {
		return;
	}
	using Flag = MTPpayments_GetStarsRevenueStats::Flag;
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	_session->api().request(MTPpayments_GetStarsRevenueStats(
		MTP_flags(isTon ? Flag::f_ton : Flag(0)),
		peer->isSelf() ? MTP_inputPeerSelf() : peer->input()
	)).done([this, alive, capturedSession, peerIdRaw, isTon](
			const MTPpayments_StarsRevenueStats &result) {
		if (!*alive || _session != capturedSession || !_session) {
			return;
		}
		const auto &d = result.data();
		const auto &st = d.vstatus().data();
		QJsonArray graphs;
		{
			const auto revGraph = Api::StatisticalGraphFromTL(
				d.vrevenue_graph());
			graphs.append(SerializeRevenueGraph(
				revGraph,
				u"revenue"_q,
				u"Revenue"_q));
		}
		if (const auto topHours = d.vtop_hours_graph()) {
			const auto thGraph = Api::StatisticalGraphFromTL(*topHours);
			graphs.append(SerializeRevenueGraph(
				thGraph,
				u"top_hours"_q,
				u"Top Hours"_q));
		}
		QJsonObject out;
		out[u"peerId"_q] = QString::number(static_cast<qulonglong>(peerIdRaw));
		out[u"isTon"_q] = isTon;
		out[u"currentBalance"_q] = StarsAmountToInt64(st.vcurrent_balance());
		out[u"availableBalance"_q] = StarsAmountToInt64(
			st.vavailable_balance());
		out[u"overallRevenue"_q] = StarsAmountToInt64(st.voverall_revenue());
		out[u"usdRate"_q] = d.vusd_rate().v;
		out[u"withdrawalEnabled"_q] = st.is_withdrawal_enabled();
		out[u"nextWithdrawalAt"_q] = static_cast<qint64>(
			st.vnext_withdrawal_at().value_or_empty());
		out[u"graphs"_q] = graphs;
		PostJsonEvent("stars_revenue_stats", ToUtf8Json(out));
	}).fail([alive, peerIdRaw, isTon](const MTP::Error &error) {
		if (!*alive) {
			return;
		}
		QJsonObject out;
		out[u"peerId"_q] = QString::number(static_cast<qulonglong>(peerIdRaw));
		out[u"isTon"_q] = isTon;
		out[u"graphs"_q] = QJsonArray();
		out[u"error"_q] = error.type();
		PostJsonEvent("stars_revenue_stats", ToUtf8Json(out));
	}).send();
}

void CoreBridgeController::WithdrawStarsRevenue(
		int64_t peerIdRaw,
		bool isTon,
		int64_t amount,
		const std::string &cloudPasswordUtf8) {
	if (!_session) {
		return;
	}
	const auto emitWithdrawal = [peerIdRaw, isTon](
			bool ok,
			const QString &url,
			const QString &error) {
		QJsonObject out;
		out[u"ok"_q] = ok;
		out[u"peerId"_q] = QString::number(static_cast<qulonglong>(peerIdRaw));
		out[u"isTon"_q] = isTon;
		out[u"url"_q] = url;
		out[u"error"_q] = error;
		PostJsonEvent("stars_withdrawal_result", ToUtf8Json(out));
	};
	auto *peer = (peerIdRaw == 0)
		? static_cast<PeerData*>(_session->user())
		: ResolvePeerForBridge(_session, static_cast<uint64_t>(peerIdRaw));
	if (!HasValidPeerInput(peer)) {
		emitWithdrawal(
			false,
			QString(),
			peer ? u"PEER_ID_INVALID"_q : u"PEER_NOT_FOUND"_q);
		return;
	}
	const auto peerId = peer->id;
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	_session->api().cloudPassword().reload([
			this,
			alive,
			capturedSession,
			peerId,
			isTon,
			amount,
			cloudPasswordUtf8,
			emitWithdrawal](std::optional<Core::CloudPasswordState> passOpt) {
		if (!*alive || _session != capturedSession || !_session) {
			return;
		}
		auto *loadedPeer = _session->data().peerLoaded(peerId);
		if (!HasValidPeerInput(loadedPeer)) {
			emitWithdrawal(
				false,
				QString(),
				loadedPeer ? u"PEER_ID_INVALID"_q : u"PEER_NOT_FOUND"_q);
			return;
		}
		if (!passOpt) {
			emitWithdrawal(false, QString(), u"PASSWORD_STATE_UNAVAILABLE"_q);
			return;
		}
		const auto &pass = *passOpt;
		MTPInputCheckPasswordSRP srp = MTP_inputCheckPasswordEmpty();
		if (pass.hasPassword) {
			if (cloudPasswordUtf8.empty()) {
				emitWithdrawal(false, QString(), u"PASSWORD_REQUIRED"_q);
				return;
			}
			if (!pass.mtp.request) {
				emitWithdrawal(false, QString(), u"PASSWORD_STATE_INVALID"_q);
				return;
			}
			const auto pwdBytes = QByteArray::fromStdString(cloudPasswordUtf8);
			const auto hash = Core::ComputeCloudPasswordHash(
				pass.mtp.request.algo,
				bytes::make_span(pwdBytes));
			const auto check = Core::ComputeCloudPasswordCheck(
				pass.mtp.request,
				hash);
			if (!check) {
				emitWithdrawal(false, QString(), u"PASSWORD_CHECK_FAILED"_q);
				return;
			}
			srp = check.result;
		}
		using Flag = MTPpayments_GetStarsRevenueWithdrawalUrl::Flag;
		using Flags = MTPpayments_GetStarsRevenueWithdrawalUrl::Flags;
		auto flags = Flags(0);
		if (isTon) {
			flags |= Flag::f_ton;
		}
		if (amount > 0) {
			flags |= Flag::f_amount;
		}
		capturedSession->api().request(
			MTPpayments_GetStarsRevenueWithdrawalUrl(
				MTP_flags(flags),
				loadedPeer->isSelf() ? MTP_inputPeerSelf() : loadedPeer->input(),
				MTP_long(amount),
				srp)
		).done([alive, emitWithdrawal](
				const MTPpayments_StarsRevenueWithdrawalUrl &r) {
			if (!*alive) {
				return;
			}
			emitWithdrawal(true, qs(r.data().vurl()), QString());
		}).fail([alive, emitWithdrawal](const MTP::Error &error) {
			if (!*alive) {
				return;
			}
			emitWithdrawal(false, QString(), error.type());
		}).send();
	});
}

void CoreBridgeController::StarsSubscriptionsAction(
		const std::string &jsonUtf8) {
	if (!_session) {
		return;
	}
	const auto doc = QJsonDocument::fromJson(QByteArray::fromStdString(jsonUtf8));
	const auto obj = doc.object();
	const auto action = obj.value(u"action"_q).toString();
	const auto peerIdRaw = ParseJsonU64(obj, u"peerId"_q);
	const auto subId = obj.value(u"subscriptionId"_q).toString();
	const auto offset = obj.value(u"offset"_q).toString();
	const auto missingBalance = obj.value(u"missingBalance"_q).toBool(false);

	auto *peer = (peerIdRaw == 0)
		? static_cast<PeerData*>(_session->user())
		: ResolvePeerForBridge(_session, peerIdRaw);
	if (!HasValidPeerInput(peer)) {
		const auto err = peer ? u"PEER_ID_INVALID"_q : u"PEER_NOT_FOUND"_q;
		if (action == u"load"_q) {
			QJsonObject out;
			out[u"peerId"_q] = QString::number(static_cast<qulonglong>(peerIdRaw));
			out[u"subscriptions"_q] = QJsonArray();
			out[u"error"_q] = err;
			PostJsonEvent("stars_subscriptions", ToUtf8Json(out));
		} else {
			EmitEconomyActionResult(action, false, err);
		}
		return;
	}
	const auto inputPeer = peer->isSelf()
		? MTP_inputPeerSelf()
		: peer->input();
	const auto resolvedPeerId = peer->id.value;
	const auto alive = _aliveToken;
	auto *capturedSession = _session;

	if (action == u"load"_q) {
		using Flag = MTPpayments_GetStarsSubscriptions::Flag;
		_session->api().request(MTPpayments_GetStarsSubscriptions(
			MTP_flags(missingBalance ? Flag::f_missing_balance : Flag(0)),
			inputPeer,
			MTP_string(offset)
		)).done([this, alive, capturedSession, resolvedPeerId](
				const MTPpayments_StarsStatus &result) {
			if (!*alive || _session != capturedSession || !_session) {
				return;
			}
			const auto &d = result.data();
			capturedSession->data().processUsers(d.vusers());
			capturedSession->data().processChats(d.vchats());
			QJsonArray subsArr;
			if (const auto subs = d.vsubscriptions()) {
				for (const auto &sub : subs->v) {
					const auto &s = sub.data();
					const auto subPeerId = peerFromMTP(s.vpeer());
					auto *subPeer = capturedSession->data().peerLoaded(
						subPeerId);
					QJsonObject so;
					so[u"id"_q] = qs(s.vid());
					so[u"peerId"_q] = QString::number(subPeerId.value);
					so[u"peerName"_q] = subPeer
						? subPeer->name()
						: QString();
					so[u"title"_q] = qs(s.vtitle().value_or_empty());
					so[u"starsAmount"_q] = static_cast<qint64>(
						s.vpricing().data().vamount().v);
					so[u"period"_q] = s.vpricing().data().vperiod().v;
					so[u"untilDate"_q] = static_cast<qint64>(
						s.vuntil_date().v);
					so[u"canceled"_q] = s.is_canceled();
					so[u"botCanceled"_q] = s.is_bot_canceled();
					so[u"expired"_q] = (base::unixtime::now() > s.vuntil_date().v);
					so[u"canRefulfill"_q] = s.is_can_refulfill();
					so[u"missingBalance"_q] = s.is_missing_balance();
					so[u"chatInviteHash"_q] = qs(
						s.vchat_invite_hash().value_or_empty());
					QString photoDocId = u"0"_q;
					if (const auto photo = s.vphoto()) {
						const auto sessionUniqueId = capturedSession->uniqueId();
						static uint64_t kSubPhotoDocSessionId = 0;
						static std::map<
							std::pair<uint64_t, QString>,
							DocumentId> kSubPhotoDocCache;
						if (kSubPhotoDocSessionId != sessionUniqueId) {
							kSubPhotoDocSessionId = sessionUniqueId;
							kSubPhotoDocCache.clear();
						}
						const auto cacheKey = std::make_pair(
							sessionUniqueId,
							qs(s.vid()));
						DocumentData *webDoc = nullptr;
						if (const auto it = kSubPhotoDocCache.find(cacheKey);
								it != kSubPhotoDocCache.end()
								&& it->second != 0) {
							webDoc = LookupDocById(it->second);
						}
						if (!webDoc) {
							if (auto *created =
									capturedSession->data().documentFromWeb(
										*photo,
										ImageLocation(),
										ImageLocation());
									created && !created->isNull()) {
								webDoc = created;
								kSubPhotoDocCache[cacheKey] = webDoc->id;
							}
						}
						if (webDoc && !webDoc->isNull()) {
							RegisterDoc(webDoc);
							photoDocId = QString::number(
								static_cast<qulonglong>(webDoc->id));
						}
					}
					so[u"photoDocId"_q] = photoDocId;
					subsArr.append(so);
				}
			}
			QJsonObject out;
			out[u"peerId"_q] = QString::number(resolvedPeerId);
			out[u"subscriptions"_q] = subsArr;
			out[u"nextOffset"_q] = qs(
				d.vsubscriptions_next_offset().value_or_empty());
			PostJsonEvent("stars_subscriptions", ToUtf8Json(out));
		}).fail([alive, resolvedPeerId](const MTP::Error &error) {
			if (!*alive) {
				return;
			}
			QJsonObject out;
			out[u"peerId"_q] = QString::number(resolvedPeerId);
			out[u"subscriptions"_q] = QJsonArray();
			out[u"error"_q] = error.type();
			PostJsonEvent("stars_subscriptions", ToUtf8Json(out));
		}).send();
		return;
	}

	if (action == u"cancel"_q || action == u"renew"_q) {
		const bool canceled = (action == u"cancel"_q);
		using Flag = MTPpayments_ChangeStarsSubscription::Flag;
		_session->api().request(MTPpayments_ChangeStarsSubscription(
			MTP_flags(Flag::f_canceled),
			inputPeer,
			MTP_string(subId),
			MTP_bool(canceled)
		)).done([alive, action](const MTPBool &) {
			if (!*alive) {
				return;
			}
			EmitEconomyActionResult(action, true);
		}).fail([alive, action](const MTP::Error &error) {
			if (!*alive) {
				return;
			}
			EmitEconomyActionResult(action, false, error.type());
		}).send();
		return;
	}

	if (action == u"fulfill"_q) {
		_session->api().request(MTPpayments_FulfillStarsSubscription(
			inputPeer,
			MTP_string(subId)
		)).done([alive](const MTPBool &) {
			if (!*alive) {
				return;
			}
			EmitEconomyActionResult(u"fulfill"_q, true);
		}).fail([alive](const MTP::Error &error) {
			if (!*alive) {
				return;
			}
			EmitEconomyActionResult(u"fulfill"_q, false, error.type());
		}).send();
		return;
	}

	EmitEconomyActionResult(action, false, u"UNKNOWN_ACTION"_q);
}

void CoreBridgeController::PaymentAction(const std::string &jsonUtf8) {
	if (!_session) {
		return;
	}
	const auto doc = QJsonDocument::fromJson(QByteArray::fromStdString(jsonUtf8));
	const auto obj = doc.object();
	const auto action = obj.value(u"action"_q).toString();
	const auto peerIdRaw = ParseJsonU64(obj, u"peerId"_q);
	const auto msgId = ParseJsonI64(obj, u"msgId"_q);
	const auto slug = obj.value(u"slug"_q).toString().trimmed();
	const auto formId = ParseJsonI64(obj, u"formId"_q);
	const auto chatInviteHash = obj.value(u"chatInviteHash"_q).toString().trimmed();

	auto *peer = ResolvePeerForBridge(_session, peerIdRaw);
	const auto buildInvoice = [&](MTPInputInvoice &outInv) -> bool {
		if (!slug.isEmpty()) {
			outInv = MTP_inputInvoiceSlug(MTP_string(slug));
			return true;
		}
		if (!chatInviteHash.isEmpty()) {
			outInv = MTP_inputInvoiceChatInviteSubscription(
				MTP_string(chatInviteHash));
			return true;
		}
		if (HasValidPeerInput(peer) && msgId != 0) {
			outInv = MTP_inputInvoiceMessage(
				peer->input(),
				MTP_int(static_cast<int32_t>(msgId)));
			return true;
		}
		return false;
	};

	const auto alive = _aliveToken;
	auto *capturedSession = _session;

	if (action == u"load_form"_q) {
		MTPInputInvoice invoice;
		if (!buildInvoice(invoice)) {
			QJsonObject out;
			out[u"peerId"_q] = QString::number(static_cast<qulonglong>(peerIdRaw));
			out[u"msgId"_q] = QString::number(msgId);
			out[u"slug"_q] = slug;
			out[u"error"_q] = u"INVALID_INVOICE_TARGET"_q;
			PostJsonEvent("payment_form", ToUtf8Json(out));
			return;
		}
		_session->api().request(MTPpayments_GetPaymentForm(
			MTP_flags(0),
			invoice,
			MTPDataJSON()
		)).done([this, alive, capturedSession, peerIdRaw, msgId, slug](
				const MTPpayments_PaymentForm &result) {
			if (!*alive || _session != capturedSession || !_session) {
				return;
			}
			QJsonObject out;
			out[u"peerId"_q] = QString::number(static_cast<qulonglong>(peerIdRaw));
			out[u"msgId"_q] = QString::number(msgId);
			out[u"slug"_q] = slug;
			result.match([&](const MTPDpayments_paymentForm &d) {
				capturedSession->data().processUsers(d.vusers());
				out[u"formId"_q] = QString::number(d.vform_id().v);
				out[u"isStars"_q] = false;
				out[u"botId"_q] = QString::number(d.vbot_id().v);
				out[u"providerId"_q] = QString::number(d.vprovider_id().v);
				out[u"title"_q] = qs(d.vtitle());
				out[u"description"_q] = qs(d.vdescription());
				out[u"url"_q] = qs(d.vurl());
				out[u"nativeProvider"_q] = qs(
					d.vnative_provider().value_or_empty());
				out[u"canSaveCredentials"_q] = d.is_can_save_credentials();
				out[u"passwordMissing"_q] = d.is_password_missing();
				AppendInvoiceFields(out, d.vinvoice().data());
				if (const auto info = d.vsaved_info()) {
					const auto &id = info->data();
					QJsonObject si;
					si[u"name"_q] = qs(id.vname().value_or_empty());
					si[u"phone"_q] = qs(id.vphone().value_or_empty());
					si[u"email"_q] = qs(id.vemail().value_or_empty());
					out[u"savedInfo"_q] = si;
				}
				if (const auto creds = d.vsaved_credentials()) {
					QJsonArray credArr;
					for (const auto &c : creds->v) {
						QJsonObject co;
						co[u"id"_q] = qs(c.data().vid());
						co[u"title"_q] = qs(c.data().vtitle());
						credArr.append(co);
					}
					out[u"savedCredentials"_q] = credArr;
				}
			}, [&](const MTPDpayments_paymentFormStars &d) {
				capturedSession->data().processUsers(d.vusers());
				out[u"formId"_q] = QString::number(d.vform_id().v);
				out[u"isStars"_q] = true;
				out[u"botId"_q] = QString::number(d.vbot_id().v);
				out[u"title"_q] = qs(d.vtitle());
				out[u"description"_q] = qs(d.vdescription());
				AppendInvoiceFields(out, d.vinvoice().data());
			}, [&](const MTPDpayments_paymentFormStarGift &d) {
				out[u"formId"_q] = QString::number(d.vform_id().v);
				out[u"isStars"_q] = true;
				AppendInvoiceFields(out, d.vinvoice().data());
			});
			PostJsonEvent("payment_form", ToUtf8Json(out));
		}).fail([alive, peerIdRaw, msgId, slug](const MTP::Error &error) {
			if (!*alive) {
				return;
			}
			QJsonObject out;
			out[u"peerId"_q] = QString::number(static_cast<qulonglong>(peerIdRaw));
			out[u"msgId"_q] = QString::number(msgId);
			out[u"slug"_q] = slug;
			out[u"error"_q] = error.type();
			PostJsonEvent("payment_form", ToUtf8Json(out));
		}).send();
		return;
	}

	if (action == u"validate_info"_q) {
		MTPInputInvoice invoice;
		if (!buildInvoice(invoice)) {
			EmitEconomyActionResult(
				u"validate_info"_q,
				false,
				u"INVALID_INVOICE_TARGET"_q);
			return;
		}
		const auto reqObj = obj.value(u"requestedInfo"_q).toObject();
		const auto name = reqObj.value(u"name"_q).toString();
		const auto phone = reqObj.value(u"phone"_q).toString();
		const auto email = reqObj.value(u"email"_q).toString();
		const auto addrObj = reqObj.value(u"shippingAddress"_q).toObject();
		const bool hasAddr = !addrObj.isEmpty();
		const bool saveInfo = obj.value(u"saveInfo"_q).toBool(false);
		using InfoFlag = MTPDpaymentRequestedInfo::Flag;
		const auto info = MTP_paymentRequestedInfo(
			MTP_flags((name.isEmpty() ? InfoFlag(0) : InfoFlag::f_name)
				| (phone.isEmpty() ? InfoFlag(0) : InfoFlag::f_phone)
				| (email.isEmpty() ? InfoFlag(0) : InfoFlag::f_email)
				| (hasAddr ? InfoFlag::f_shipping_address : InfoFlag(0))),
			MTP_string(name),
			MTP_string(phone),
			MTP_string(email),
			MTP_postAddress(
				MTP_string(addrObj.value(u"street1"_q).toString()),
				MTP_string(addrObj.value(u"street2"_q).toString()),
				MTP_string(addrObj.value(u"city"_q).toString()),
				MTP_string(addrObj.value(u"state"_q).toString()),
				MTP_string(addrObj.value(u"countryIso2"_q).toString()),
				MTP_string(addrObj.value(u"postCode"_q).toString())));
		using ValFlag = MTPpayments_ValidateRequestedInfo::Flag;
		_session->api().request(MTPpayments_ValidateRequestedInfo(
			MTP_flags(saveInfo ? ValFlag::f_save : ValFlag(0)),
			invoice,
			info
		)).done([alive](const MTPpayments_ValidatedRequestedInfo &result) {
			if (!*alive) {
				return;
			}
			const auto &d = result.data();
			QJsonArray shipArr;
			if (const auto opts = d.vshipping_options()) {
				for (const auto &so : opts->v) {
					const auto &sd = so.data();
					qint64 amount = 0;
					QJsonArray pricesArr;
					for (const auto &lp : sd.vprices().v) {
						const auto amt = static_cast<qint64>(
							lp.data().vamount().v);
						amount += amt;
						QJsonObject po;
						po[u"label"_q] = qs(lp.data().vlabel());
						po[u"amount"_q] = amt;
						pricesArr.append(po);
					}
					QJsonObject sop;
					sop[u"id"_q] = qs(sd.vid());
					sop[u"title"_q] = qs(sd.vtitle());
					sop[u"amount"_q] = amount;
					sop[u"prices"_q] = pricesArr;
					shipArr.append(sop);
				}
			}
			QJsonObject extra;
			extra[u"requestedInfoId"_q] = qs(d.vid().value_or_empty());
			extra[u"shippingOptions"_q] = shipArr;
			EmitEconomyActionResult(u"validate_info"_q, true, QString(), extra);
		}).fail([alive](const MTP::Error &error) {
			if (!*alive) {
				return;
			}
			EmitEconomyActionResult(u"validate_info"_q, false, error.type());
		}).send();
		return;
	}

	if (action == u"pay_stars"_q) {
		MTPInputInvoice invoice;
		if (!buildInvoice(invoice)) {
			EmitEconomyActionResult(
				u"pay_stars"_q,
				false,
				u"INVALID_INVOICE_TARGET"_q);
			return;
		}
		_session->api().request(MTPpayments_SendStarsForm(
			MTP_long(formId),
			invoice
		)).done([this, alive, capturedSession](
				const MTPpayments_PaymentResult &payResult) {
			if (!*alive || _session != capturedSession || !_session) {
				return;
			}
			payResult.match([&](const MTPDpayments_paymentResult &data) {
				capturedSession->api().applyUpdates(data.vupdates());
				capturedSession->credits().load(true);
				ScheduleHistoryEmit();
				EmitEconomyActionResult(u"pay_stars"_q, true);
			}, [&](const MTPDpayments_paymentVerificationNeeded &data) {
				QJsonObject extra;
				extra[u"url"_q] = qs(data.vurl());
				EmitEconomyActionResult(
					u"pay_stars"_q,
					false,
					u"VERIFICATION_NEEDED"_q,
					extra);
			});
		}).fail([alive](const MTP::Error &error) {
			if (!*alive) {
				return;
			}
			EmitEconomyActionResult(u"pay_stars"_q, false, error.type());
		}).send();
		return;
	}

	if (action == u"pay_form"_q) {
		MTPInputInvoice invoice;
		if (!buildInvoice(invoice)) {
			EmitEconomyActionResult(
				u"pay_form"_q,
				false,
				u"INVALID_INVOICE_TARGET"_q);
			return;
		}
		const auto reqInfoId = obj.value(u"requestedInfoId"_q).toString();
		const auto shipOptId = obj.value(u"shippingOptionId"_q).toString();
		const auto tipAmount = ParseJsonI64(obj, u"tipAmount"_q);
		const auto credentialsId = obj.value(u"credentialsId"_q).toString();
		const auto credentialsData = obj.value(u"credentialsData"_q).toString();
		const bool saveCreds = obj.value(u"saveCredentials"_q).toBool(false);
		const auto creds = !credentialsId.isEmpty()
			? MTP_inputPaymentCredentialsSaved(
				MTP_string(credentialsId),
				MTP_bytes())
			: MTP_inputPaymentCredentials(
				MTP_flags(saveCreds
					? MTPDinputPaymentCredentials::Flag::f_save
					: MTPDinputPaymentCredentials::Flag(0)),
				MTP_dataJSON(MTP_bytes(credentialsData.isEmpty()
					? QByteArray("{}")
					: credentialsData.toUtf8())));
		using SendFlag = MTPpayments_SendPaymentForm::Flag;
		_session->api().request(MTPpayments_SendPaymentForm(
			MTP_flags((reqInfoId.isEmpty() ? SendFlag(0) : SendFlag::f_requested_info_id)
				| (shipOptId.isEmpty() ? SendFlag(0) : SendFlag::f_shipping_option_id)
				| (tipAmount > 0 ? SendFlag::f_tip_amount : SendFlag(0))),
			MTP_long(formId),
			invoice,
			MTP_string(reqInfoId),
			MTP_string(shipOptId),
			creds,
			MTP_long(tipAmount)
		)).done([this, alive, capturedSession](
				const MTPpayments_PaymentResult &payResult) {
			if (!*alive || _session != capturedSession || !_session) {
				return;
			}
			payResult.match([&](const MTPDpayments_paymentResult &data) {
				capturedSession->api().applyUpdates(data.vupdates());
				ScheduleHistoryEmit();
				EmitEconomyActionResult(u"pay_form"_q, true);
			}, [&](const MTPDpayments_paymentVerificationNeeded &data) {
				QJsonObject extra;
				extra[u"url"_q] = qs(data.vurl());
				EmitEconomyActionResult(
					u"pay_form"_q,
					false,
					u"VERIFICATION_NEEDED"_q,
					extra);
			});
		}).fail([alive](const MTP::Error &error) {
			if (!*alive) {
				return;
			}
			EmitEconomyActionResult(u"pay_form"_q, false, error.type());
		}).send();
		return;
	}

	if (action == u"load_receipt"_q) {
		if (!HasValidPeerInput(peer) || msgId == 0) {
			QJsonObject out;
			out[u"peerId"_q] = QString::number(static_cast<qulonglong>(peerIdRaw));
			out[u"msgId"_q] = QString::number(msgId);
			out[u"error"_q] = u"INVALID_RECEIPT_TARGET"_q;
			PostJsonEvent("payment_receipt", ToUtf8Json(out));
			return;
		}
		_session->api().request(MTPpayments_GetPaymentReceipt(
			peer->input(),
			MTP_int(static_cast<int32_t>(msgId))
		)).done([this, alive, capturedSession, peerIdRaw, msgId](
				const MTPpayments_PaymentReceipt &result) {
			if (!*alive || _session != capturedSession || !_session) {
				return;
			}
			QJsonObject out;
			out[u"peerId"_q] = QString::number(static_cast<qulonglong>(peerIdRaw));
			out[u"msgId"_q] = QString::number(msgId);
			result.match([&](const MTPDpayments_paymentReceipt &d) {
				capturedSession->data().processUsers(d.vusers());
				out[u"isStars"_q] = false;
				out[u"date"_q] = static_cast<qint64>(d.vdate().v);
				out[u"botId"_q] = QString::number(d.vbot_id().v);
				out[u"providerId"_q] = QString::number(d.vprovider_id().v);
				out[u"title"_q] = qs(d.vtitle());
				out[u"description"_q] = qs(d.vdescription());
				out[u"currency"_q] = qs(d.vcurrency());
				out[u"totalAmount"_q] = static_cast<qint64>(
					d.vtotal_amount().v);
				out[u"tipAmount"_q] = static_cast<qint64>(
					d.vtip_amount().value_or_empty());
				out[u"credentialsTitle"_q] = qs(d.vcredentials_title());
				if (const auto sh = d.vshipping()) {
					out[u"shippingTitle"_q] = qs(sh->data().vtitle());
				}
			}, [&](const MTPDpayments_paymentReceiptStars &d) {
				capturedSession->data().processUsers(d.vusers());
				out[u"isStars"_q] = true;
				out[u"date"_q] = static_cast<qint64>(d.vdate().v);
				out[u"botId"_q] = QString::number(d.vbot_id().v);
				out[u"title"_q] = qs(d.vtitle());
				out[u"description"_q] = qs(d.vdescription());
				out[u"currency"_q] = qs(d.vcurrency());
				out[u"totalAmount"_q] = static_cast<qint64>(
					d.vtotal_amount().v);
				out[u"transactionId"_q] = qs(d.vtransaction_id());
			});
			PostJsonEvent("payment_receipt", ToUtf8Json(out));
		}).fail([alive, peerIdRaw, msgId](const MTP::Error &error) {
			if (!*alive) {
				return;
			}
			QJsonObject out;
			out[u"peerId"_q] = QString::number(static_cast<qulonglong>(peerIdRaw));
			out[u"msgId"_q] = QString::number(msgId);
			out[u"error"_q] = error.type();
			PostJsonEvent("payment_receipt", ToUtf8Json(out));
		}).send();
		return;
	}

	EmitEconomyActionResult(action, false, u"UNKNOWN_ACTION"_q);
}

void CoreBridgeController::PaidReactionAction(const std::string &jsonUtf8) {
	if (!_session) {
		return;
	}
	const auto doc = QJsonDocument::fromJson(QByteArray::fromStdString(jsonUtf8));
	const auto obj = doc.object();
	const auto action = obj.value(u"action"_q).toString();
	const auto peerIdRaw = ParseJsonU64(obj, u"peerId"_q);
	const auto msgId = ParseJsonI64(obj, u"msgId"_q);
	const auto count = std::max<int>(1, obj.value(u"count"_q).toInt(1));
	const auto privacyVal = obj.value(u"privacy"_q);
	const auto shownPeerIdRaw = ParseJsonU64(obj, u"shownPeerId"_q);

	auto *peer = ResolvePeerForBridge(_session, peerIdRaw);
	if (!HasValidPeerInput(peer) || msgId == 0) {
		EmitEconomyActionResult(
			action.isEmpty() ? u"paid_reaction"_q : action,
			false,
			peer ? u"PEER_ID_INVALID"_q : u"INVALID_TARGET"_q);
		return;
	}

	const auto privacyStr = privacyVal.isString()
		? privacyVal.toString()
		: QString();
	const bool isAnon = (privacyStr == u"anonymous"_q)
		|| (privacyVal.isBool() && privacyVal.toBool());
	const bool hasPrivacy = !privacyVal.isNull()
		&& !privacyVal.isUndefined()
		&& (!privacyVal.isString() || !privacyStr.isEmpty());

	MTPPaidReactionPrivacy privacyTL = MTP_paidReactionPrivacyDefault();
	if (isAnon) {
		privacyTL = MTP_paidReactionPrivacyAnonymous();
	} else if (privacyStr == u"peer"_q || shownPeerIdRaw != 0) {
		if (auto *shownPeer = ResolvePeerForBridge(_session, shownPeerIdRaw);
				HasValidPeerInput(shownPeer)) {
			privacyTL = MTP_paidReactionPrivacyPeer(shownPeer->input());
		}
	}

	const auto alive = _aliveToken;
	auto *capturedSession = _session;

	if (action == u"send"_q) {
		using Flag = MTPmessages_SendPaidReaction::Flag;
		const auto randomId = base::unixtime::mtproto_msg_id();
		_session->api().request(MTPmessages_SendPaidReaction(
			MTP_flags((hasPrivacy || shownPeerIdRaw != 0)
				? Flag::f_private
				: Flag(0)),
			peer->input(),
			MTP_int(static_cast<int32_t>(msgId)),
			MTP_int(count),
			MTP_long(randomId),
			privacyTL
		)).done([this, alive, capturedSession](const MTPUpdates &result) {
			if (!*alive || _session != capturedSession || !_session) {
				return;
			}
			capturedSession->api().applyUpdates(result);
			capturedSession->credits().load(true);
			ScheduleHistoryEmit();
			EmitEconomyActionResult(u"send_paid_reaction"_q, true);
		}).fail([alive](const MTP::Error &error) {
			if (!*alive) {
				return;
			}
			EmitEconomyActionResult(
				u"send_paid_reaction"_q,
				false,
				error.type());
		}).send();
		return;
	}

	if (action == u"toggle_privacy"_q) {
		_session->api().request(MTPmessages_TogglePaidReactionPrivacy(
			peer->input(),
			MTP_int(static_cast<int32_t>(msgId)),
			privacyTL
		)).done([this, alive, capturedSession](const MTPBool &) {
			if (!*alive || _session != capturedSession || !_session) {
				return;
			}
			ScheduleHistoryEmit();
			EmitEconomyActionResult(u"toggle_paid_reaction_privacy"_q, true);
		}).fail([alive](const MTP::Error &error) {
			if (!*alive) {
				return;
			}
			EmitEconomyActionResult(
				u"toggle_paid_reaction_privacy"_q,
				false,
				error.type());
		}).send();
		return;
	}

	EmitEconomyActionResult(action, false, u"UNKNOWN_ACTION"_q);
}

void CoreBridgeController::LoadMessageReactionsList(
		uint64_t peerIdRaw,
		int64_t msgId,
		const std::string &reactionEmojiUtf8,
		uint64_t reactionDocId,
		const std::string &offsetUtf8) {
	if (!_session || peerIdRaw == 0 || msgId <= 0) {
		return;
	}
	const auto peerId = PeerId(peerIdRaw);
	auto *peer = _session->data().peerLoaded(peerId);
	if (!HasValidPeerInput(peer)) {
		return;
	}
	Data::ReactionId reactionId;
	if (reactionDocId != 0) {
		reactionId = Data::ReactionId{ static_cast<DocumentId>(reactionDocId) };
	} else if (!reactionEmojiUtf8.empty()) {
		reactionId = Data::ReactionId{ QString::fromStdString(reactionEmojiUtf8) };
	}
	const auto offset = QString::fromStdString(offsetUtf8);
	using Flag = MTPmessages_GetMessageReactionsList::Flag;
	auto flags = MTPmessages_GetMessageReactionsList::Flags(0);
	if (!reactionId.empty()) {
		flags |= Flag::f_reaction;
	}
	if (!offset.isEmpty()) {
		flags |= Flag::f_offset;
	}
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	const auto filterEmoji = reactionId.emoji();
	const auto filterDocId = static_cast<qulonglong>(reactionId.custom());
	_session->api().request(MTPmessages_GetMessageReactionsList(
		MTP_flags(flags),
		peer->input(),
		MTP_int(MsgId(msgId)),
		Data::ReactionToMTP(reactionId),
		MTP_string(offset),
		MTP_int(50)
	)).done([this, alive, capturedSession, peerIdRaw, msgId,
			filterEmoji, filterDocId](
			const MTPmessages_MessageReactionsList &result) {
		if (!*alive || _session != capturedSession || !_session) {
			return;
		}
		result.match([&](const MTPDmessages_messageReactionsList &d) {
			_session->data().processUsers(d.vusers());
			_session->data().processChats(d.vchats());
			QJsonArray arr;
			for (const auto &entry : d.vreactions().v) {
				entry.match([&](const MTPDmessagePeerReaction &r) {
					const auto rPeerId = peerFromMTP(r.vpeer_id());
					auto *rPeer = _session->data().peerLoaded(rPeerId);
					const auto rid = Data::ReactionFromMTP(r.vreaction());
					if (const auto cid = rid.custom()) {
						if (auto *doc = _session->data().document(cid).get();
								doc && !doc->isNull()) {
							RegisterDoc(doc);
						}
					}
					QJsonObject o;
					o[u"peerId"_q] = QString::number(rPeerId.value);
					o[u"name"_q] = rPeer ? rPeer->name() : QString();
					o[u"username"_q] = rPeer ? rPeer->username() : QString();
					o[u"reaction"_q] = rid.emoji();
					o[u"customEmojiId"_q] = rid.custom()
						? QString::number(static_cast<qulonglong>(rid.custom()))
						: QString();
					o[u"date"_q] = static_cast<qint64>(r.vdate().v);
					o[u"isBig"_q] = r.is_big();
					o[u"isUnread"_q] = r.is_unread();
					o[u"isMy"_q] = r.is_my();
					arr.append(o);
				});
			}
			QJsonObject out;
			out[u"peerId"_q] = QString::number(
				static_cast<qulonglong>(peerIdRaw));
			out[u"msgId"_q] = static_cast<qint64>(msgId);
			out[u"reactionEmoji"_q] = filterEmoji;
			out[u"reactionDocId"_q] = filterDocId != 0
				? QJsonValue(QString::number(filterDocId))
				: QJsonValue(0);
			out[u"count"_q] = d.vcount().v;
			out[u"nextOffset"_q] = qs(d.vnext_offset().value_or_empty());
			out[u"reactions"_q] = arr;
			PostJsonEvent("message_reactions_list", ToUtf8Json(out));
		});
	}).fail([this, alive, peerIdRaw, msgId, filterEmoji, filterDocId](
			const MTP::Error &error) {
		if (!*alive) {
			return;
		}
		QJsonObject out;
		out[u"peerId"_q] = QString::number(static_cast<qulonglong>(peerIdRaw));
		out[u"msgId"_q] = static_cast<qint64>(msgId);
		out[u"reactionEmoji"_q] = filterEmoji;
		out[u"reactionDocId"_q] = filterDocId != 0
			? QJsonValue(QString::number(filterDocId))
			: QJsonValue(0);
		out[u"count"_q] = 0;
		out[u"nextOffset"_q] = QString();
		out[u"reactions"_q] = QJsonArray();
		out[u"error"_q] = error.type();
		PostJsonEvent("message_reactions_list", ToUtf8Json(out));
	}).send();
}

void CoreBridgeController::EmitAvailableEffects() {
	if (!_session) {
		return;
	}
	const auto &effects = _session->data().reactions().list(
		Data::Reactions::Type::Effects);
	QJsonArray arr;
	for (const auto &r : effects) {
		RegisterDoc(r.appearAnimation);
		RegisterDoc(r.selectAnimation);
		if (r.centerIcon && !r.centerIcon->isNull()) {
			RegisterDoc(r.centerIcon);
		}
		if (r.aroundAnimation && !r.aroundAnimation->isNull()) {
			RegisterDoc(r.aroundAnimation);
		}
		QJsonObject o;
		o[u"effectId"_q] = QString::number(
			static_cast<qulonglong>(r.id.custom()));
		o[u"emoticon"_q] = r.title;
		o[u"staticIconId"_q] = QString::number(
			static_cast<qulonglong>(r.centerIcon ? r.centerIcon->id : 0));
		o[u"effectStickerId"_q] = QString::number(
			static_cast<qulonglong>(r.selectAnimation->id));
		o[u"effectAnimationId"_q] = QString::number(
			static_cast<qulonglong>(
				r.aroundAnimation ? r.aroundAnimation->id : 0));
		o[u"isPremium"_q] = r.premium;
		arr.append(o);
	}
	QJsonObject out;
	out[u"effects"_q] = arr;
	PostJsonEvent("available_effects", ToUtf8Json(out));
}

void CoreBridgeController::LoadAvailableEffects() {
	if (!_session) {
		return;
	}
	auto &reactions = _session->data().reactions();
	reactions.refreshEffects();
	if (!_effectsSubscribed) {
		_effectsSubscribed = true;
		reactions.effectsUpdates(
		) | rpl::on_next([this] {
			EmitAvailableEffects();
		}, _sessionLifetime);
	}
	EmitAvailableEffects();
}

void CoreBridgeController::SendMessageWithEffect(
		uint64_t peerIdRaw,
		const std::string &textUtf8,
		int64_t replyToMsgId,
		uint64_t effectId) {
	if (!_session || peerIdRaw == 0) {
		return;
	}
	const auto text = QString::fromStdString(textUtf8);
	if (text.trimmed().isEmpty()) {
		return;
	}
	const auto peerId = PeerId(peerIdRaw);
	const auto history = _session->data().history(peerId);
	Api::SendAction action(history);
	action.clearDraft = true;
	action.options.silent = Core::App().settings().sendSilentByDefault();
	action.options.effectId = static_cast<EffectId>(effectId);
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
}

void CoreBridgeController::EmitSavedReactionTags(uint64_t sublistPeerIdRaw) {
	if (!_session) {
		return;
	}
	const auto &reactions = _session->data().reactions();
	const auto &tags = reactions.list(Data::Reactions::Type::MyTags);
	QJsonArray arr;
	for (const auto &r : tags) {
		if (const auto cid = r.id.custom()) {
			if (auto *doc = _session->data().document(cid).get();
					doc && !doc->isNull()) {
				RegisterDoc(doc);
			}
		}
		QJsonObject o;
		o[u"reaction"_q] = r.id.emoji();
		o[u"customEmojiId"_q] = r.id.custom()
			? QString::number(static_cast<qulonglong>(r.id.custom()))
			: QString();
		o[u"title"_q] = reactions.myTagTitle(r.id);
		o[u"count"_q] = r.count;
		arr.append(o);
	}
	QJsonObject out;
	out[u"sublistPeerId"_q] = QString::number(
		static_cast<qulonglong>(sublistPeerIdRaw));
	out[u"tags"_q] = arr;
	PostJsonEvent("saved_reaction_tags", ToUtf8Json(out));
}

void CoreBridgeController::LoadSavedReactionTags(uint64_t sublistPeerIdRaw) {
	if (!_session) {
		return;
	}
	Data::SavedSublist *sublist = nullptr;
	if (sublistPeerIdRaw != 0) {
		if (auto *peer = _session->data().peerLoaded(PeerId(sublistPeerIdRaw))) {
			sublist = _session->data().savedMessages().sublist(peer);
		}
	}
	auto &reactions = _session->data().reactions();
	if (sublist) {
		_savedSublistTagsLifetime.destroy();
		reactions.myTagsValue(
			sublist
		) | rpl::on_next([this, sublistPeerIdRaw](
				const std::vector<Data::Reaction> &tags) {
			if (!_session) {
				return;
			}
			const auto &rx = _session->data().reactions();
			QJsonArray arr;
			for (const auto &r : tags) {
				if (const auto cid = r.id.custom()) {
					if (auto *doc = _session->data().document(cid).get();
							doc && !doc->isNull()) {
						RegisterDoc(doc);
					}
				}
				QJsonObject o;
				o[u"reaction"_q] = r.id.emoji();
				o[u"customEmojiId"_q] = r.id.custom()
					? QString::number(static_cast<qulonglong>(r.id.custom()))
					: QString();
				o[u"title"_q] = rx.myTagTitle(r.id);
				o[u"count"_q] = r.count;
				arr.append(o);
			}
			QJsonObject out;
			out[u"sublistPeerId"_q] = QString::number(
				static_cast<qulonglong>(sublistPeerIdRaw));
			out[u"tags"_q] = arr;
			PostJsonEvent("saved_reaction_tags", ToUtf8Json(out));
		}, _savedSublistTagsLifetime);
		return;
	}
	reactions.refreshMyTags(nullptr);
	if (!_tagsSubscribed) {
		_tagsSubscribed = true;
		reactions.myTagsUpdates(
		) | rpl::on_next([this] {
			EmitSavedReactionTags(0);
		}, _sessionLifetime);
	}
	EmitSavedReactionTags(0);
}

void CoreBridgeController::SearchSavedByTag(
		uint64_t sublistPeerIdRaw,
		const std::string &reactionEmojiUtf8,
		uint64_t reactionDocId,
		int64_t offsetId,
		int32_t limit) {
	if (!_session) {
		return;
	}
	using Flag = MTPmessages_Search::Flag;
	auto flags = MTPmessages_Search::Flags(0);
	PeerData *savedPeer = nullptr;
	if (sublistPeerIdRaw != 0) {
		savedPeer = _session->data().peerLoaded(PeerId(sublistPeerIdRaw));
		if (HasValidPeerInput(savedPeer)) {
			flags |= Flag::f_saved_peer_id;
		} else {
			savedPeer = nullptr;
		}
	}
	Data::ReactionId reactionId;
	if (reactionDocId != 0) {
		reactionId = Data::ReactionId{ static_cast<DocumentId>(reactionDocId) };
	} else if (!reactionEmojiUtf8.empty()) {
		reactionId = Data::ReactionId{ QString::fromStdString(reactionEmojiUtf8) };
	}
	QVector<MTPReaction> savedReactions;
	if (!reactionId.empty()) {
		flags |= Flag::f_saved_reaction;
		savedReactions.push_back(Data::ReactionToMTP(reactionId));
	}
	const auto clampedLimit = std::clamp<int>(limit > 0 ? limit : 50, 1, 100);
	const auto mtpOffsetId = int(std::clamp<int64_t>(offsetId, 0, 0x3FFFFFFF));
	auto req = MTPmessages_Search(
		MTP_flags(flags),
		_session->user()->input(),
		MTP_string(),
		MTP_inputPeerEmpty(),
		savedPeer ? savedPeer->input() : MTP_inputPeerEmpty(),
		MTP_vector<MTPReaction>(savedReactions),
		MTP_int(0),
		MTP_inputMessagesFilterEmpty(),
		MTP_int(0),
		MTP_int(0),
		MTP_int(mtpOffsetId),
		MTP_int(0),
		MTP_int(clampedLimit),
		MTP_int(0),
		MTP_int(0),
		MTP_long(0));
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	const auto emojiStr = reactionId.emoji();
	const auto docIdStr = reactionId.custom()
		? QString::number(static_cast<qulonglong>(reactionId.custom()))
		: QString();
	_session->api().request(std::move(req)).done(
		[this, alive, capturedSession, sublistPeerIdRaw, emojiStr, docIdStr,
				offsetId, mtpOffsetId, clampedLimit](
				const Api::SearchRequestResult &result) {
			if (!*alive || _session != capturedSession || !_session) {
				return;
			}
			const auto self = _session->user();
			const auto parsed = Api::ParseSearchResult(
				self,
				Storage::SharedMediaType::kCount,
				MsgId(mtpOffsetId),
				Data::LoadDirection::Before,
				result);
			QJsonArray arr;
			int64_t nextOffsetId = 0;
			for (const auto &id : parsed.messageIds) {
				if (auto *item = _session->data().message(_session->userPeerId(), id)) {
					arr.append(SerializeMessage(item, _session->userPeerId()));
					nextOffsetId = static_cast<int64_t>(item->id.bare);
				}
			}
			const bool hasMore = !parsed.messageIds.empty()
				&& ((offsetId == 0 && parsed.fullCount > static_cast<int>(parsed.messageIds.size()))
					|| static_cast<int>(parsed.messageIds.size()) >= clampedLimit);
			QJsonObject out;
			out[u"sublistPeerId"_q] = QString::number(
				static_cast<qulonglong>(sublistPeerIdRaw));
			out[u"reaction"_q] = emojiStr;
			out[u"customEmojiId"_q] = docIdStr;
			out[u"offsetId"_q] = static_cast<qint64>(offsetId);
			out[u"nextOffsetId"_q] = static_cast<qint64>(nextOffsetId);
			out[u"total"_q] = parsed.fullCount;
			out[u"hasMore"_q] = hasMore;
			out[u"messages"_q] = arr;
			PostJsonEvent("saved_tag_search_result", ToUtf8Json(out));
		}).fail([this, alive, sublistPeerIdRaw, emojiStr, docIdStr, offsetId](
				const MTP::Error &error) {
			if (!*alive) {
				return;
			}
			QJsonObject out;
			out[u"sublistPeerId"_q] = QString::number(
				static_cast<qulonglong>(sublistPeerIdRaw));
			out[u"reaction"_q] = emojiStr;
			out[u"customEmojiId"_q] = docIdStr;
			out[u"offsetId"_q] = static_cast<qint64>(offsetId);
			out[u"nextOffsetId"_q] = 0;
			out[u"total"_q] = 0;
			out[u"hasMore"_q] = false;
			out[u"messages"_q] = QJsonArray();
			out[u"error"_q] = error.type();
			PostJsonEvent("saved_tag_search_result", ToUtf8Json(out));
		}).send();
}

void CoreBridgeController::MessageExtraAction(const std::string &jsonUtf8) {
	if (!_session) {
		return;
	}
	const auto doc = QJsonDocument::fromJson(
		QByteArray::fromStdString(jsonUtf8));
	if (!doc.isObject()) {
		return;
	}
	const auto obj = doc.object();
	const auto action = obj.value(u"action"_q).toString();
	if (action == u"webapp_control"_q) {
		FlutterBridge::HostWebViewControl(jsonUtf8);
		return;
	}
	if (action.startsWith(u"secret_"_q)) {
		FlutterBridge::SecretChats::HandleAction(_session, obj);
		return;
	}
	const auto alive = _aliveToken;
	auto *capturedSession = _session;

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
		auto *gifDoc = LookupDocById(static_cast<DocumentId>(docIdRaw));
		if (!gifDoc || gifDoc->isNull()) {
			emitRes(false, u"DOC_NOT_FOUND"_q);
			return;
		}
		const DocumentId gifDocId = gifDoc->id;
		_session->api().request(MTPmessages_SaveGif(
			gifDoc->mtpInput(),
			MTP_bool(!saved)
		)).done([this, alive, capturedSession, gifDocId, saved, emitRes](
				const MTPBool &) {
			if (!*alive || _session != capturedSession || !_session) {
				return;
			}
			auto &stickers = _session->data().stickers();
			auto &savedList = stickers.savedGifsRef();
			if (auto *resolvedDoc = LookupDocById(gifDocId);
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
			_session->api().updateSavedGifs();
			emitRes(true, QString());
			EmitSavedGifs();
		}).fail([alive, emitRes](const MTP::Error &error) {
			if (!*alive) {
				return;
			}
			emitRes(false, error.type());
		}).send();
		return;
	}

	if (action == u"load_read_participants"_q) {
		const auto peerIdRaw = ParseJsonU64(obj, u"peerId"_q);
		const auto msgId = obj.value(u"msgId"_q).isString()
			? obj.value(u"msgId"_q).toString().toLongLong()
			: static_cast<qint64>(obj.value(u"msgId"_q).toDouble());
		auto *peer = ResolvePeerForBridge(_session, peerIdRaw);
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
			return;
		}
		_session->api().request(MTPmessages_GetMessageReadParticipants(
			peer->input(),
			MTP_int(static_cast<int32>(msgId))
		)).done([this, alive, capturedSession, resolvedId = peer->id.value, msgId](
				const MTPVector<MTPReadParticipantDate> &result) {
			if (!*alive || _session != capturedSession || !_session) {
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
		return;
	}

	auto makeSendAction = [&](
			not_null<PeerData*> targetPeer,
			int64_t topicRaw) -> std::optional<Api::SendAction> {
		History *history = _session->data().history(targetPeer->id);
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
		auto *peer = ResolvePeerForBridge(_session, peerIdRaw);
		if (!HasValidPeerInput(peer)) {
			emitRes(false, peer ? u"PEER_ID_INVALID"_q : u"INVALID_TARGET"_q);
			return;
		}
		if (title.isEmpty()) {
			emitRes(false, u"TITLE_EMPTY"_q);
			return;
		}
		TodoListData todoData(&_session->data(), FullMsgId());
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
			return;
		}
		auto sendAction = makeSendAction(peer, topicRootIdRaw);
		if (!sendAction) {
			emitRes(false, u"TOPIC_NOT_FOUND"_q);
			return;
		}
		_session->api().todoLists().create(
			todoData,
			std::move(*sendAction),
			[this, alive, capturedSession, emitRes] {
				if (!*alive || _session != capturedSession || !_session) {
					return;
				}
				emitRes(true, QString());
				ScheduleHistoryEmit();
			},
			[alive, emitRes](const QString &error) {
				if (!*alive) {
					return;
				}
				emitRes(false, error);
			});
		return;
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
		auto *peer = ResolvePeerForBridge(_session, peerIdRaw);
		if (!HasValidPeerInput(peer)) {
			emitRes(false, peer ? u"PEER_ID_INVALID"_q : u"INVALID_TARGET"_q);
			return;
		}
		if (!latVal.isDouble() || !lonVal.isDouble()) {
			emitRes(false, u"INVALID_COORDINATES"_q);
			return;
		}
		const double lat = latVal.toDouble();
		const double lon = lonVal.toDouble();
		if (!std::isfinite(lat) || !std::isfinite(lon)
			|| lat < -90.0 || lat > 90.0 || lon < -180.0 || lon > 180.0) {
			emitRes(false, u"INVALID_COORDINATES"_q);
			return;
		}
		auto sendAction = makeSendAction(peer, topicRootIdRaw);
		if (!sendAction) {
			emitRes(false, u"TOPIC_NOT_FOUND"_q);
			return;
		}
		Api::SendLocation(std::move(*sendAction), lat, lon);
		emitRes(true, QString());
		ScheduleHistoryEmit();
		return;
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
		auto *peer = ResolvePeerForBridge(_session, peerIdRaw);
		if (!HasValidPeerInput(peer)) {
			emitRes(false, peer ? u"PEER_ID_INVALID"_q : u"INVALID_TARGET"_q);
			return;
		}
		UserData *targetUser = nullptr;
		if (targetUserIdRaw == 0
			|| targetUserIdRaw == _session->userPeerId().value
			|| targetUserIdRaw == static_cast<uint64_t>(_session->userId().bare)) {
			targetUser = _session->user();
		} else if (auto *resolved = ResolvePeerForBridge(_session, targetUserIdRaw)) {
			targetUser = resolved->asUser();
		}
		if (!targetUser) {
			emitRes(false, u"USER_NOT_FOUND"_q);
			return;
		}
		auto sendAction = makeSendAction(peer, topicRootIdRaw);
		if (!sendAction) {
			emitRes(false, u"TOPIC_NOT_FOUND"_q);
			return;
		}
		_session->api().shareContact(
			targetUser,
			std::move(*sendAction),
			[this, alive, capturedSession, emitRes](bool ok) {
				if (!*alive || _session != capturedSession || !_session) {
					return;
				}
				emitRes(ok, ok ? QString() : u"PHONE_UNAVAILABLE"_q);
				if (ok) {
					ScheduleHistoryEmit();
				}
			});
		return;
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
		auto *peer = ResolvePeerForBridge(_session, peerIdRaw);
		if (!HasValidPeerInput(peer)) {
			emitRes(false, peer ? u"PEER_ID_INVALID"_q : u"INVALID_TARGET"_q);
			return;
		}
		if (msgId <= 0) {
			if (auto *history = _session->data().historyLoaded(peer->id)) {
				msgId = history->lastKeyboardId.bare;
			}
		}
		if (msgId <= 0) {
			emitRes(false, u"MSG_ID_INVALID"_q);
			return;
		}
		QVector<MTPInputPeer> inputPeers;
		const auto appendPeer = [&](uint64_t selectedRaw) {
			auto *selected = ResolvePeerForBridge(_session, selectedRaw);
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
			return;
		}
		using Flag = MTPmessages_SendBotRequestedPeer::Flag;
		_session->api().request(MTPmessages_SendBotRequestedPeer(
			MTP_flags(Flag::f_msg_id),
			peer->input(),
			MTP_int(static_cast<int32>(msgId)),
			MTPstring(),
			MTP_int(buttonId),
			MTP_vector<MTPInputPeer>(inputPeers)
		)).done([this, alive, capturedSession, emitRes](const MTPUpdates &result) {
			if (!*alive || _session != capturedSession || !_session) {
				return;
			}
			_session->api().applyUpdates(result);
			emitRes(true, QString());
			ScheduleHistoryEmit();
		}).fail([alive, emitRes](const MTP::Error &error) {
			if (!*alive) {
				return;
			}
			emitRes(false, error.type());
		}).send();
		return;
	}

	if (action == u"unpin_all"_q) {
		const auto peerIdRaw = ParseJsonU64(obj, u"peerId"_q);
		const auto topMsgIdRaw = ParseJsonI64(obj, u"topMsgId"_q);
		auto *peer = ResolvePeerForBridge(_session, peerIdRaw);
		if (!HasValidPeerInput(peer)) {
			return;
		}
		const auto api = &_session->api();
		const auto peerId = peer->id;
		const auto topicRootId = MsgId(
			static_cast<int32>(std::max<int64_t>(0, topMsgIdRaw)));
		const auto sendRequest = [
				this,
				alive,
				capturedSession,
				api,
				peerId,
				topicRootId](auto self) -> void {
			if (!*alive || _session != capturedSession || !_session) {
				return;
			}
			auto *p = _session->data().peerLoaded(peerId);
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
					this,
					alive,
					capturedSession,
					api,
					peerId,
					topicRootId,
					self](const MTPmessages_AffectedHistory &result) {
				if (!*alive || _session != capturedSession || !_session) {
					return;
				}
				auto *loadedPeer = _session->data().peerLoaded(peerId);
				if (!loadedPeer) {
					return;
				}
				const auto offset = api->applyAffectedHistory(
					loadedPeer,
					result);
				if (offset > 0) {
					self(self);
				} else {
					if (auto *history = _session->data().historyLoaded(peerId)) {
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
		return;
	}

	if (action == u"topic_mute"_q) {
		const auto peerIdRaw = ParseJsonU64(obj, u"peerId"_q);
		const auto rootIdRaw = ParseJsonU64(obj, u"rootId"_q);
		const bool muted = obj.value(u"muted"_q).toBool(false);
		auto *peer = ResolvePeerForBridge(_session, peerIdRaw);
		auto *topic = (peer && rootIdRaw > 0)
			? peer->forumTopicFor(MsgId(static_cast<int32>(rootIdRaw)))
			: nullptr;
		if (!topic) {
			return;
		}
		Data::MuteValue mute;
		if (muted) {
			mute.forever = true;
		} else {
			mute.unmute = true;
		}
		_session->data().notifySettings().update(
			topic,
			mute,
			std::nullopt,
			std::nullopt,
			std::nullopt);
		EmitForumTopics(peer->id);
		return;
	}

	if (action == u"load_pinned_messages"_q || action == u"load_pinned"_q) {
		auto peerIdRaw = ParseJsonU64(obj, u"peerId"_q);
		if (peerIdRaw == 0 && _activePeerId) {
			peerIdRaw = _activePeerId.value;
		}
		auto topicRootIdRaw = ParseJsonI64(obj, u"topicRootId"_q);
		if (topicRootIdRaw <= 0) {
			topicRootIdRaw = ParseJsonI64(obj, u"arg1"_q);
		}
		if (peerIdRaw != 0) {
			LoadPinnedMessages(
				static_cast<int64_t>(peerIdRaw),
				std::max<int64_t>(0, topicRootIdRaw));
		}
		return;
	}

	if (action == u"load_topic_info"_q) {
		auto peerIdRaw = ParseJsonU64(obj, u"peerId"_q);
		if (peerIdRaw == 0 && _activePeerId) {
			peerIdRaw = _activePeerId.value;
		}
		auto topicRootIdRaw = ParseJsonI64(obj, u"topicRootId"_q);
		if (topicRootIdRaw <= 0) {
			topicRootIdRaw = ParseJsonI64(obj, u"arg1"_q);
		}
		if (auto *peer = ResolvePeerForBridge(_session, peerIdRaw)) {
			const auto topicRootId = MsgId(
				static_cast<int32>(std::max<int64_t>(0, topicRootIdRaw)));
			_profilePeerId = peer->id;
			_profileTopicRootId = topicRootId;
			if (auto *topic = peer->forumTopicFor(topicRootId)) {
				EnsureTopicMessageCountRequested(
					_session,
					peer,
					topic,
					alive,
					[this, alive, capturedSession, targetPeerId = peer->id, topicRootId] {
						if (*alive && _session == capturedSession && _session
							&& _profilePeerId == targetPeerId
							&& _profileTopicRootId == topicRootId) {
							if (auto *p = _session->data().peerLoaded(targetPeerId)) {
								const auto payload = ToUtf8Json(
									BuildPeerInfoObject(p, topicRootId));
								PostJsonEvent("topic_info", payload);
								PostJsonEvent("profile_info", payload);
							}
						}
					});
			}
			const auto infoObj = BuildPeerInfoObject(peer, topicRootId);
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
					base::call_delayed(delayMs, _session, [
						this,
						alive,
						capturedSession,
						targetPeerId = peer->id,
						topicRootId
					] {
						if (!*alive || _session != capturedSession || !_session) {
							return;
						}
						if (_profilePeerId == targetPeerId
							&& _profileTopicRootId == topicRootId) {
							if (auto *p = _session->data().peerLoaded(targetPeerId)) {
								const auto refreshed = ToUtf8Json(
									BuildPeerInfoObject(p, topicRootId));
								PostJsonEvent("topic_info", refreshed);
								PostJsonEvent("profile_info", refreshed);
							}
						}
					});
				}
			}
		}
		return;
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
		auto *peer = ResolvePeerForBridge(_session, peerIdRaw);
		auto *topic = (peer && rootIdRaw > 0)
			? peer->forumTopicFor(MsgId(static_cast<int32>(rootIdRaw)))
			: nullptr;
		if (!topic) {
			return;
		}
		const auto replies = topic->replies();
		const auto tillBefore = replies
			? replies->computeInboxReadTillFull()
			: MsgId(0);
		const auto lastKnown = topic->lastKnownServerMessageId();
		const auto lastItem = IsServerMsgId(lastKnown)
			? _session->data().message(peer->id, lastKnown)
			: nullptr;
		const auto hadUnknownUnread = replies && !replies->unreadCountKnown();
		FlutterBridge::AyuGrantOneShotRead(peer->id.value);
		topic->readTillEnd();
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
		EmitForumTopics(peer->id);
		return;
	}

	if (action == u"load_saved_sublist_messages"_q) {
		const auto sublistPeerIdRaw = ParseJsonU64(obj, u"sublistPeerId"_q);
		auto *sublistPeer = ResolvePeerForBridge(_session, sublistPeerIdRaw);
		if (!HasValidPeerInput(sublistPeer)) {
			return;
		}
		const auto sublistPeerId = sublistPeer->id;
		const int limit = 60;
		using Flag = MTPmessages_GetSavedHistory::Flag;
		_session->api().request(MTPmessages_GetSavedHistory(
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
		)).done([this, alive, capturedSession, sublistPeerId, limit](
				const MTPmessages_Messages &result) {
			if (!*alive || _session != capturedSession || !_session) {
				return;
			}
			const auto selfPeerId = _session->userPeerId();
			std::vector<MsgId> msgIds;
			bool hasMoreOlder = false;
			const auto collect = [&](const QVector<MTPMessage> &messages) {
				_session->data().processMessages(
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
				_session->data().processUsers(d.vusers());
				_session->data().processChats(d.vchats());
				collect(d.vmessages().v);
			}, [&](const MTPDmessages_messagesSlice &d) {
				_session->data().processUsers(d.vusers());
				_session->data().processChats(d.vchats());
				collect(d.vmessages().v);
				hasMoreOlder = (d.vmessages().v.size() >= limit);
			}, [&](const MTPDmessages_channelMessages &d) {
				_session->data().processUsers(d.vusers());
				_session->data().processChats(d.vchats());
				collect(d.vmessages().v);
				hasMoreOlder = (d.vmessages().v.size() >= limit);
			}, [](const MTPDmessages_messagesNotModified &) {});

			std::stable_sort(
				msgIds.begin(),
				msgIds.end(),
				[](MsgId a, MsgId b) { return a.bare < b.bare; });
			QJsonArray messagesArray;
			for (const auto id : msgIds) {
				if (auto *item = _session->data().message(selfPeerId, id)) {
					messagesArray.append(SerializeMessage(item, selfPeerId));
				}
			}
			QJsonObject payload;
			payload[u"peerId"_q] = QString::number(selfPeerId.value);
			payload[u"savedSublistPeerId"_q] =
				QString::number(sublistPeerId.value);
			if (auto *sp = _session->data().peerLoaded(sublistPeerId)) {
				payload[u"savedSublistTitle"_q] = sp->name();
			}
			payload[u"topicRootId"_q] = u"0"_q;
			payload[u"hasMoreOlder"_q] = hasMoreOlder;
			payload[u"hasMoreNewer"_q] = false;
			payload[u"readInboxMaxId"_q] = u"0"_q;
			payload[u"messages"_q] = messagesArray;
			PostJsonEvent("history_slice", ToUtf8Json(payload));
		}).send();
		return;
	}

	if (action == u"release_custom_emoji"_q) {
		const auto singleId = ParseJsonU64(obj, u"docId"_q);
		if (singleId != 0) {
			ReleaseCustomEmoji(static_cast<int64_t>(singleId));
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
				ReleaseCustomEmoji(static_cast<int64_t>(id));
			}
		}
		return;
	}

	if (action == u"load_peer_photos"_q) {
		const auto peerIdRaw = ParseJsonU64(obj, u"peerId"_q);
		LoadPeerPhotos(peerIdRaw);
		return;
	}

	if (action == u"delete_profile_photo"_q) {
		const auto photoIdRaw = ParseJsonU64(obj, u"photoId"_q);
		const auto photoId = static_cast<PhotoId>(photoIdRaw);
		if (!photoId) {
			return;
		}
		const auto self = _session->user();
		const auto selfRaw = static_cast<uint64_t>(self->id.value);
		if (self->userpicPhotoId() == photoId) {
			_session->api().request(MTPphotos_UpdateProfilePhoto(
				MTP_flags(0),
				MTPInputUser(),
				MTP_inputPhotoEmpty()
			)).done([this, alive, capturedSession, selfRaw, photoId](
					const MTPphotos_Photo &) {
				if (!*alive || _session != capturedSession || !_session) {
					return;
				}
				const auto me = _session->user();
				me->setPhoto(MTP_userProfilePhotoEmpty());
				_session->storage().remove(
					Storage::UserPhotosRemoveOne(peerToUser(me->id), photoId));
				_avatarViews.erase(selfRaw);
				_pendingAvatars.erase(selfRaw);
				me->updateFull();
				RequestAvatar(static_cast<int64_t>(selfRaw), 88);
				EmitSessionState();
				LoadPeerPhotos(selfRaw);
			}).send();
			return;
		}
		const auto photo = _session->data().photo(photoId);
		if (photo->isNull()) {
			return;
		}
		_session->api().request(MTPphotos_DeletePhotos(
			MTP_vector<MTPInputPhoto>(1, photo->mtpInput())
		)).done([this, alive, capturedSession, selfRaw, photoId](
				const auto &) {
			if (!*alive || _session != capturedSession || !_session) {
				return;
			}
			const auto me = _session->user();
			_session->storage().remove(
				Storage::UserPhotosRemoveOne(peerToUser(me->id), photoId));
			_avatarViews.erase(selfRaw);
			_pendingAvatars.erase(selfRaw);
			me->updateFull();
			RequestAvatar(static_cast<int64_t>(selfRaw), 88);
			LoadPeerPhotos(selfRaw);
		}).send();
		return;
	}

	if (action == u"set_main_photo"_q) {
		const auto photoIdRaw = ParseJsonU64(obj, u"photoId"_q);
		const auto photoId = static_cast<PhotoId>(photoIdRaw);
		if (!photoId) {
			return;
		}
		const auto photo = _session->data().photo(photoId);
		if (photo->isNull()) {
			return;
		}
		const auto self = _session->user();
		const auto selfRaw = static_cast<uint64_t>(self->id.value);
		_session->api().request(MTPphotos_UpdateProfilePhoto(
			MTP_flags(0),
			MTPInputUser(),
			photo->mtpInput()
		)).done([this, alive, capturedSession, selfRaw, photoId](
				const MTPphotos_Photo &result) {
			if (!*alive || _session != capturedSession || !_session) {
				return;
			}
			const auto me = _session->user();
			const auto newPhoto = _session->data().processPhoto(
				result.data().vphoto());
			_session->data().processUsers(result.data().vusers());
			_session->storage().replace(Storage::UserPhotosReplace(
				peerToUser(me->id),
				photoId,
				newPhoto->id));
			_avatarViews.erase(selfRaw);
			_pendingAvatars.erase(selfRaw);
			me->updateFull();
			RequestAvatar(static_cast<int64_t>(selfRaw), 88);
			EmitSessionState();
			LoadPeerPhotos(selfRaw);
		}).send();
		return;
	}

	if (action == u"get_collectible_info"_q) {
		auto entity = obj.value(u"arg1"_q).toString().trimmed();
		if (entity.isEmpty()) {
			entity = obj.value(u"entity"_q).toString().trimmed();
		}
		const auto ownerPeerIdRaw = ParseJsonU64(obj, u"peerId"_q);
		const auto ownerPeerIdStr = QString::number(
			static_cast<qulonglong>(ownerPeerIdRaw));
		if (entity.isEmpty()) {
			QJsonObject out;
			out[u"entity"_q] = entity;
			out[u"ownerPeerId"_q] = ownerPeerIdStr;
			out[u"error"_q] = u"INVALID_ENTITY"_q;
			PostJsonEvent("collectible_info", ToUtf8Json(out));
			return;
		}
		const auto input = entity.startsWith(u'+')
			? MTP_inputCollectiblePhone(MTP_string(entity))
			: MTP_inputCollectibleUsername(MTP_string(
				entity.startsWith(u'@') ? entity.mid(1) : entity));
		_session->api().request(MTPfragment_GetCollectibleInfo(
			input
		)).done([alive, entity, ownerPeerIdStr](
				const MTPfragment_CollectibleInfo &r) {
			if (!*alive) {
				return;
			}
			const auto &d = r.data();
			QJsonObject out;
			out[u"entity"_q] = entity;
			out[u"ownerPeerId"_q] = ownerPeerIdStr;
			out[u"purchaseDate"_q] = static_cast<qint64>(d.vpurchase_date().v);
			out[u"currency"_q] = qs(d.vcurrency());
			out[u"amount"_q] = static_cast<qint64>(d.vamount().v);
			out[u"cryptoCurrency"_q] = qs(d.vcrypto_currency());
			out[u"cryptoAmount"_q] = static_cast<qint64>(d.vcrypto_amount().v);
			out[u"url"_q] = qs(d.vurl());
			PostJsonEvent("collectible_info", ToUtf8Json(out));
		}).fail([alive, entity, ownerPeerIdStr](const MTP::Error &e) {
			if (!*alive) {
				return;
			}
			QJsonObject out;
			out[u"entity"_q] = entity;
			out[u"ownerPeerId"_q] = ownerPeerIdStr;
			out[u"error"_q] = e.type();
			PostJsonEvent("collectible_info", ToUtf8Json(out));
		}).send();
		return;
	}

	if (action == u"get_unique_gift_value_info"_q) {
		auto slug = obj.value(u"arg1"_q).toString().trimmed();
		if (slug.isEmpty()) {
			slug = obj.value(u"slug"_q).toString().trimmed();
		}
		if (slug.isEmpty()) {
			QJsonObject out;
			out[u"slug"_q] = slug;
			out[u"error"_q] = u"INVALID_SLUG"_q;
			PostJsonEvent("unique_gift_value_info", ToUtf8Json(out));
			return;
		}
		_session->api().request(MTPpayments_GetUniqueStarGiftValueInfo(
			MTP_string(slug)
		)).done([alive, slug](const MTPpayments_UniqueStarGiftValueInfo &r) {
			if (!*alive) {
				return;
			}
			const auto &d = r.data();
			QJsonObject out;
			out[u"slug"_q] = slug;
			out[u"currency"_q] = qs(d.vcurrency());
			out[u"valuePrice"_q] = static_cast<qint64>(d.vvalue().v);
			out[u"initialSaleDate"_q] = static_cast<qint64>(
				d.vinitial_sale_date().v);
			out[u"initialPriceStars"_q] = static_cast<qint64>(
				d.vinitial_sale_stars().v);
			out[u"initialSalePrice"_q] = static_cast<qint64>(
				d.vinitial_sale_price().v);
			out[u"lastSaleDate"_q] = static_cast<qint64>(
				d.vlast_sale_date().value_or_empty());
			out[u"lastSalePrice"_q] = static_cast<qint64>(
				d.vlast_sale_price().value_or_empty());
			out[u"lastSaleFragment"_q] = d.is_last_sale_on_fragment();
			out[u"minimumPrice"_q] = static_cast<qint64>(
				d.vfloor_price().value_or_empty());
			out[u"averagePrice"_q] = static_cast<qint64>(
				d.vaverage_price().value_or_empty());
			out[u"forSaleOnTelegram"_q] = static_cast<int>(
				d.vlisted_count().value_or_empty());
			out[u"forSaleOnFragment"_q] = static_cast<int>(
				d.vfragment_listed_count().value_or_empty());
			out[u"fragmentUrl"_q] = qs(
				d.vfragment_listed_url().value_or_empty());
			PostJsonEvent("unique_gift_value_info", ToUtf8Json(out));
		}).fail([alive, slug](const MTP::Error &e) {
			if (!*alive) {
				return;
			}
			QJsonObject out;
			out[u"slug"_q] = slug;
			out[u"error"_q] = e.type();
			PostJsonEvent("unique_gift_value_info", ToUtf8Json(out));
		}).send();
		return;
	}

	if (action == u"load_emoji_statuses"_q) {
		LoadEmojiStatuses();
		return;
	}

	if (action == u"search_emoji_statuses"_q) {
		const auto query = obj.value(u"query"_q).toString();
		const auto emoticon = obj.value(u"emoticon"_q).toString();
		QStringList emoticons;
		if (const auto arrVal = obj.value(u"emoticons"_q); arrVal.isArray()) {
			const auto arr = arrVal.toArray();
			emoticons.reserve(arr.size());
			for (const auto &v : arr) {
				const auto s = v.toString();
				if (!s.isEmpty()) {
					emoticons.append(s);
				}
			}
		}
		SearchEmojiStatuses(query, emoticon, emoticons);
		return;
	}

	if (action == u"toggle_custom_emoji_set"_q) {
		auto setId = ParseJsonU64(obj, u"setId"_q);
		if (setId == 0) {
			setId = ParseJsonU64(obj, u"arg1"_q);
		}
		const bool install = obj.value(u"install"_q).toBool(true);
		ToggleCustomEmojiSet(setId, install);
		return;
	}

	if (action == u"update_emoji_status"_q) {
		const auto peerIdRaw = ParseJsonU64(obj, u"peerId"_q);
		PeerData *targetPeer = (peerIdRaw != 0)
			? ResolvePeerForBridge(_session, peerIdRaw)
			: _session->user().get();
		auto arg1 = obj.value(u"arg1"_q).toString().trimmed();
		if (arg1.isEmpty()) {
			arg1 = obj.value(u"documentId"_q).toString().trimmed();
		}
		if (arg1.isEmpty()) {
			arg1 = obj.value(u"docId"_q).toString().trimmed();
		}
		auto arg2 = obj.value(u"arg2"_q).toString().trimmed();
		if (arg2.isEmpty() && obj.contains(u"until"_q)) {
			arg2 = QString::number(ParseJsonI64(obj, u"until"_q));
		}
		TimeId until = 0;
		if (!arg2.isEmpty()) {
			bool okUntil = false;
			const auto parsedUntil = arg2.toLongLong(&okUntil);
			if (okUntil && parsedUntil > 0) {
				until = static_cast<TimeId>(parsedUntil);
			}
		}
		using EFlag = MTPDemojiStatus::Flag;
		using CFlag = MTPDinputEmojiStatusCollectible::Flag;
		DocumentId docId = 0;
		uint64_t collectibleId = ParseJsonU64(obj, u"collectibleId"_q);
		bool isCollectible = (collectibleId != 0);
		if (arg1.startsWith(u"collectible:"_q)) {
			isCollectible = true;
			bool okCol = false;
			collectibleId = static_cast<uint64_t>(
				arg1.mid(12).toULongLong(&okCol));
			if (!okCol) {
				collectibleId = 0;
			}
		} else if (!isCollectible && !arg1.isEmpty() && arg1 != u"0"_q) {
			bool okDoc = false;
			docId = static_cast<DocumentId>(arg1.toULongLong(&okDoc));
			if (!okDoc) {
				docId = 0;
			}
		}
		const auto emitResult = [docId, collectibleId, until](
				bool ok,
				const QString &error,
				DocumentId resolvedDocId = 0) {
			QJsonObject out;
			out[u"ok"_q] = ok;
			out[u"error"_q] = error;
			out[u"docId"_q] = QString::number(static_cast<qulonglong>(
				resolvedDocId ? resolvedDocId : docId));
			out[u"collectibleId"_q] = QString::number(
				static_cast<qulonglong>(collectibleId));
			out[u"until"_q] = static_cast<qint64>(until);
			PostJsonEvent("emoji_status_result", ToUtf8Json(out));
		};
		if (!targetPeer || (!targetPeer->isSelf() && !targetPeer->isChannel())) {
			emitResult(false, u"UNSUPPORTED_PEER"_q);
			return;
		}
		const auto status = isCollectible
			? (collectibleId != 0
				? MTP_inputEmojiStatusCollectible(
					MTP_flags(until ? CFlag::f_until : CFlag()),
					MTP_long(collectibleId),
					MTP_int(until))
				: MTP_emojiStatusEmpty())
			: (docId != 0
				? MTP_emojiStatus(
					MTP_flags(until ? EFlag::f_until : EFlag()),
					MTP_long(docId),
					MTP_int(until))
				: MTP_emojiStatusEmpty());
		const auto targetPeerId = targetPeer->id;
		const auto onDone = [
			this,
			alive,
			capturedSession,
			targetPeerId,
			isCollectible,
			collectibleId,
			docId,
			until,
			emitResult
		]() {
			if (!*alive || _session != capturedSession || !_session) {
				return;
			}
			auto *peer = _session->data().peerLoaded(targetPeerId);
			if (!peer) {
				emitResult(false, u"PEER_NOT_FOUND"_q);
				return;
			}
			auto &statuses = _session->data().emojiStatuses();
			EmojiStatusId statusId;
			if (!isCollectible) {
				if (docId != 0) {
					statusId = EmojiStatusId{ .documentId = docId };
				}
				peer->setEmojiStatus(statusId, until);
			} else if (collectibleId == 0) {
				peer->setEmojiStatus(EmojiStatusId(), 0);
			} else {
				std::shared_ptr<Data::EmojiStatusCollectible> colPtr;
				for (const auto type : {
						Data::EmojiStatuses::Type::Collectibles,
						Data::EmojiStatuses::Type::Recent }) {
					for (const auto &entry : statuses.list(type)) {
						if (entry.collectible
								&& entry.collectible->id == collectibleId) {
							colPtr = entry.collectible;
							break;
						}
					}
					if (colPtr) {
						break;
					}
				}
				if (!colPtr) {
					if (const auto *info = statuses.collectibleInfo(collectibleId)) {
						colPtr = std::make_shared<Data::EmojiStatusCollectible>(
							*info);
					}
				}
				if (colPtr) {
					statusId = EmojiStatusId{ .collectible = std::move(colPtr) };
					peer->setEmojiStatus(statusId, until);
				} else {
					statuses.registerAutomaticClear(peer, until);
					peer->updateFull();
				}
			}
			statuses.registerAutomaticClear(peer, until);
			if (peer->isSelf()) {
				EmitSessionState();
				statuses.refreshRecentDelayed();
			}
			ScheduleDialogsEmit();
			PostJsonEvent("profile_info", ToUtf8Json(BuildPeerInfoObject(peer)));
			if (_activePeerId == peer->id) {
				EmitPeerInfo();
			}
			EmitEmojiStatuses();
			emitResult(
				true,
				QString(),
				statusId.collectible ? statusId.collectible->documentId : docId);
		};
		const auto onFail = [alive, emitResult](const MTP::Error &error) {
			if (!*alive) {
				return;
			}
			emitResult(false, error.type());
		};
		if (targetPeer->isSelf()) {
			_session->api().request(MTPaccount_UpdateEmojiStatus(
				status
			)).done(onDone).fail(onFail).send();
		} else if (auto *channel = targetPeer->asChannel();
				channel && HasValidPeerInput(channel)) {
			_session->api().request(MTPchannels_UpdateEmojiStatus(
				channel->inputChannel(),
				status
			)).done(onDone).fail(onFail).send();
		} else {
			emitResult(false, u"PEER_ID_INVALID"_q);
		}
		return;
	}

	if (action == u"mark_read_up_to"_q) {
		const auto peerIdRaw = ParseJsonU64(obj, u"peerId"_q);
		const auto msgId = ParseJsonI64(obj, u"msgId"_q);
		auto *peer = ResolvePeerForBridge(_session, peerIdRaw);
		if (!peer || msgId <= 0) {
			return;
		}
		if (auto *history = _session->data().historyLoaded(peer->id)) {
			FlutterBridge::AyuGrantOneShotRead(peer->id.value);
			_session->data().histories().readInboxTill(
				history,
				MsgId(static_cast<int32>(msgId)));
			_session->data().histories().sendPendingReadInbox(history);
			ScheduleDialogsEmit();
		}
		return;
	}

	if (action == u"mark_all_read_server"_q) {
		int count = 0;
		for (const auto &row : _session->data().chatsList()->indexed()->all()) {
			History *history = row->history();
			if (!history) {
				continue;
			}
			const bool hasUnread = (history->unreadCount() > 0)
				|| history->unreadMark();
			if (!hasUnread) {
				continue;
			}
			FlutterBridge::AyuGrantOneShotRead(history->peer->id.value);
			if (history->unreadMark()) {
				_session->data().histories().changeDialogUnreadMark(
					history,
					false);
			}
			if (const auto last = history->lastServerMessage()) {
				_session->data().histories().readInboxTill(history, last->id);
			} else if (const auto maxId = history->maxMsgId();
					IsServerMsgId(maxId)) {
				_session->data().histories().readInboxTill(history, maxId);
			}
			_session->data().histories().sendPendingReadInbox(history);
			++count;
		}
		ScheduleDialogsEmit();
		QJsonObject res;
		res[u"ok"_q] = true;
		res[u"action"_q] = u"mark_all_read_server"_q;
		res[u"count"_q] = count;
		PostJsonEvent("wave5_action_result", ToUtf8Json(res));
		return;
	}

	if (action == u"delete_own_messages"_q) {
		const auto peerIdRaw = ParseJsonU64(obj, u"peerId"_q);
		auto *peer = ResolvePeerForBridge(_session, peerIdRaw);
		if (!HasValidPeerInput(peer)) {
			return;
		}
		const auto targetPeerId = peer->id;
		if (auto *channel = peer->asChannel();
				channel && channel->isMegagroup() && channel->canDeleteMessages()) {
			_session->api().deleteAllFromParticipant(channel, _session->user());
			QJsonObject res;
			res[u"ok"_q] = true;
			res[u"action"_q] = u"delete_own_messages"_q;
			PostJsonEvent("wave5_action_result", ToUtf8Json(res));
			return;
		}
		const auto collected = std::make_shared<std::vector<MsgId>>();
		const auto removeNext = std::make_shared<Fn<void(int)>>();
		const auto requestNext = std::make_shared<Fn<void(MsgId)>>();
		const auto removeNextWeak = std::weak_ptr<Fn<void(int)>>(removeNext);
		const auto requestNextWeak = std::weak_ptr<Fn<void(MsgId)>>(requestNext);
		const auto finish = [
			this,
			alive,
			capturedSession,
			removeNextWeak,
			requestNextWeak
		](int deletedTotal) {
			crl::on_main([
				this,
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
				if (!*alive || _session != capturedSession || !_session) {
					return;
				}
				ScheduleDialogsEmit();
				QJsonObject res;
				res[u"ok"_q] = true;
				res[u"action"_q] = u"delete_own_messages"_q;
				res[u"count"_q] = deletedTotal;
				PostJsonEvent("wave5_action_result", ToUtf8Json(res));
			});
		};
		*removeNext = [
			this,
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
			if (!*alive || _session != capturedSession || !_session) {
				if (rn) {
					*rn = nullptr;
				}
				if (req) {
					*req = nullptr;
				}
				return;
			}
			auto *loadedPeer = _session->data().peerLoaded(targetPeerId);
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
				this,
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
				if (!*alive || _session != capturedSession || !_session) {
					if (rn) {
						*rn = nullptr;
					}
					if (req) {
						*req = nullptr;
					}
					return;
				}
				auto *p = _session->data().peerLoaded(targetPeerId);
				if (!p) {
					finish(index);
					return;
				}
				_session->api().applyAffectedMessages(p, result);
				if (auto *history = _session->data().historyLoaded(targetPeerId)) {
					std::vector<not_null<HistoryItem*>> remove;
					for (const auto &id : ids) {
						history->rememberDeletedMessage(id.v);
						if (const auto item = _session->data().message(targetPeerId, id.v)) {
							remove.push_back(item);
						}
					}
					if (!remove.empty()) {
						_session->data().notifyItemsAboutToBeDestroyed(remove);
						for (const auto &item : remove) {
							item->destroy();
						}
						history->requestChatListMessage();
					}
				}
				const int nextIdx = index + count;
				base::call_delayed(350, capturedSession, [
					this,
					alive,
					capturedSession,
					rn,
					req,
					nextIdx
				] {
					if (!*alive || _session != capturedSession || !_session) {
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
				this,
				alive,
				capturedSession,
				finish,
				index
			](const MTP::Error &) {
				if (!*alive || _session != capturedSession || !_session) {
					return;
				}
				finish(index);
			};
			if (auto *ch = loadedPeer->asChannel()) {
				_session->api().request(MTPchannels_DeleteMessages(
					ch->inputChannel(),
					MTP_vector<MTPint>(ids)
				)).done(onBatchDone).fail(onBatchFail).send();
			} else {
				using DFlag = MTPmessages_DeleteMessages::Flag;
				_session->api().request(MTPmessages_DeleteMessages(
					MTP_flags(DFlag::f_revoke),
					MTP_vector<MTPint>(ids)
				)).done(onBatchDone).fail(onBatchFail).send();
			}
		};
		*requestNext = [
			this,
			alive,
			capturedSession,
			targetPeerId,
			collected,
			requestNextWeak,
			removeNextWeak
		](MsgId from) {
			auto req = requestNextWeak.lock();
			auto rn = removeNextWeak.lock();
			if (!*alive || _session != capturedSession || !_session) {
				if (req) {
					*req = nullptr;
				}
				if (rn) {
					*rn = nullptr;
				}
				return;
			}
			auto *loadedPeer = _session->data().peerLoaded(targetPeerId);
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
			_session->api().request(MTPmessages_Search(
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
				this,
				alive,
				capturedSession,
				targetPeerId,
				collected,
				req,
				rn
			](const MTPmessages_Messages &result) {
				if (!*alive || _session != capturedSession || !_session) {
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
				this,
				alive,
				capturedSession,
				req,
				rn
			](const MTP::Error &) {
				if (!*alive || _session != capturedSession || !_session) {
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
		return;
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
			if (auto *p = _session->data().peerLoaded(id->itemId.peer)) {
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
		return;
	}

	if (action == u"mic_test_toggle"_q) {
		const bool enabled = obj.value(u"enabled"_q).toBool(false);
		_micTestTimer.cancel();
		_micTestTester.reset();
		_micTestDeviceId.reset();
		if (enabled) {
			_micTestDeviceId = std::make_unique<Webrtc::DeviceResolver>(
				&Core::App().mediaDevices(),
				Webrtc::DeviceType::Capture,
				Core::App().settings().captureDeviceIdValue());
			_micTestTester = std::make_unique<Webrtc::AudioInputTester>(
				_micTestDeviceId->value());
			_micTestTimer.callEach(75);
		} else {
			QJsonObject o;
			o[u"level"_q] = 0.0;
			PostJsonEvent("mic_test_level", ToUtf8Json(o));
		}
		return;
	}

	if (action == u"send_text_ex_entities"_q) {
		const auto peerIdRaw = ParseJsonU64(obj, u"peerId"_q);
		const auto textQ = obj.value(u"text"_q).toString();
		if (peerIdRaw == 0 || textQ.trimmed().isEmpty()) {
			return;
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
		const auto history = _session->data().history(peerId);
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
			: ((peerId == _activePeerId) ? _activeTopicRootId : MsgId(0));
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
			return;
		}
		_session->api().sendMessage(std::move(message));
		if (scheduleDate <= 0 && peerId == _activePeerId) {
			ScheduleHistoryEmit();
		}
		return;
	}

	if (action == u"edit_message_entities"_q) {
		const auto peerIdRaw = ParseJsonU64(obj, u"peerId"_q);
		const auto msgIdRaw = ParseJsonI64(obj, u"msgId"_q);
		const auto textQ = obj.value(u"text"_q).toString();
		if (peerIdRaw == 0 || msgIdRaw <= 0) {
			return;
		}
		const auto fullId = FullMsgId(
			PeerId(peerIdRaw),
			MsgId(static_cast<int32>(msgIdRaw)));
		auto *item = _session->data().message(fullId);
		if (!item) {
			return;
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
		const auto alive = _aliveToken;
		auto *capturedSession = _session;
		if (item->media() && item->media()->allowsEditCaption()) {
			Api::EditCaption(
				item,
				prepared,
				Api::SendOptions{},
				[this, alive, capturedSession] {
					if (*alive && _session == capturedSession && _session) {
						ScheduleHistoryEmit();
					}
				},
				nullptr);
		} else if (!textQ.trimmed().isEmpty()) {
			Api::EditTextMessage(
				item,
				prepared,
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
		return;
	}

	if (action == u"load_shared_media_topic"_q) {
		const auto peerIdRaw = ParseJsonU64(obj, u"peerId"_q);
		const auto topicRootIdRaw = ParseJsonI64(obj, u"topicRootId"_q);
		const auto kindStr = obj.value(u"kind"_q).toString(u"photos"_q);
		const auto offsetIdRaw = ParseJsonI64(obj, u"offsetId"_q);
		auto *peer = ResolvePeerForBridge(_session, peerIdRaw);
		if (!HasValidPeerInput(peer) || topicRootIdRaw <= 0) {
			return;
		}
		const auto kindUtf8 = kindStr.toStdString();
		const auto mediaType = ParseSharedMediaKind(kindUtf8);
		const auto filter = Api::PrepareSearchFilter(mediaType);
		if (filter.type() == mtpc_inputMessagesFilterEmpty) {
			return;
		}
		const int mtpOffsetId = static_cast<int>(
			std::clamp<int64_t>(offsetIdRaw, 0, 0x3FFFFFFF));
		const int mtpTopicId = static_cast<int>(
			std::clamp<int64_t>(topicRootIdRaw, 1, 0x3FFFFFFF));
		const auto peerId = peer->id;
		auto *capturedSession = _session;
		_session->api().request(MTPmessages_Search(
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
		)).done([this, alive, capturedSession, peerId, peerIdRaw, topicRootIdRaw, kindStr, mediaType, offsetIdRaw](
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
				mediaType,
				MsgId(static_cast<int32>(offsetIdRaw)),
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
			out[u"topicRootId"_q] = QString::number(topicRootIdRaw);
			out[u"kind"_q] = kindStr;
			out[u"fullCount"_q] = parsed.fullCount;
			out[u"messages"_q] = arr;
			PostJsonEvent("shared_media", ToUtf8Json(out));
		}).send();
		return;
	}

	if (action == u"import_chat_invite"_q) {
		auto hash = obj.value(u"hash"_q).toString().trimmed();
		if (hash.isEmpty()) {
			hash = obj.value(u"arg1"_q).toString().trimmed();
		}
		if (hash.isEmpty()) {
			return;
		}
		auto *capturedSession = _session;
		_session->api().request(MTPmessages_ImportChatInvite(
			MTP_string(hash)
		)).done([this, alive, capturedSession](
				const MTPmessages_ChatInviteJoinResult &result) {
			if (!*alive || _session != capturedSession || !_session) {
				return;
			}
			PeerData *joinedPeer = nullptr;
			const auto handleUpdates = [&](const MTPUpdates &updates) {
				_session->api().applyUpdates(updates);
				const auto extract = [&](const MTPVector<MTPChat> &chats) {
					if (!chats.v.isEmpty()) {
						joinedPeer = _session->data().processChats(chats);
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
				_session->data().processUsers(d.vusers());
				auto *bot = _session->data().userLoaded(UserId(d.vbot_id().v));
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
				OpenChat(static_cast<int64_t>(joinedPeer->id.value));
				ScheduleDialogsEmit();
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
		return;
	}

	if (action == u"open_telegram_url"_q) {
		auto rawUrl = obj.value(u"url"_q).toString().trimmed();
		if (rawUrl.isEmpty()) {
			rawUrl = obj.value(u"arg1"_q).toString().trimmed();
		}
		if (rawUrl.isEmpty()) {
			return;
		}
		static const QRegularExpression giftCodeRe(
			u"^(?:https?://)?(?:www\\.)?(?:telegram\\.(?:me|dog)|t\\.me)/giftcode/([a-zA-Z0-9\\_\\-]+)(?:\\?.*|#.*)?$"_q,
			QRegularExpression::CaseInsensitiveOption);
		if (const auto gm = giftCodeRe.match(rawUrl); gm.hasMatch()) {
			QJsonObject act;
			act[u"type"_q] = u"giftcode"_q;
			act[u"slug"_q] = gm.captured(1);
			PostJsonEvent("deeplink_action", ToUtf8Json(act));
			return;
		}
		const auto local = Core::TryConvertUrlToLocal(rawUrl);
		const auto emitAction = [](const QString &type, const QJsonObject &extra) {
			QJsonObject act = extra;
			act[u"type"_q] = type;
			PostJsonEvent("deeplink_action", ToUtf8Json(act));
		};
		if (!local.startsWith(u"tg://"_q, Qt::CaseInsensitive)) {
			QJsonObject extra;
			extra[u"url"_q] = local;
			if (local.contains(u"/iv?"_q, Qt::CaseInsensitive)) {
				emitAction(u"iv"_q, extra);
			} else {
				emitAction(u"external"_q, extra);
			}
			return;
		}
		const QUrl qurl(local);
		const QString host = qurl.host().toLower();
		const QUrlQuery q(qurl);
		const auto param = [&](const QString &k) {
			return q.queryItemValue(k, QUrl::FullyDecoded).trimmed();
		};
		const auto navigateToPeerTarget = [this](
				not_null<PeerData*> peer,
				int64_t postId,
				int64_t topicId,
				int64_t commentId,
				const QString &startParam,
				const QString &startApp,
				const QString &appName,
				bool openProfileOnly,
				bool isBoost) {
			if (isBoost) {
				QJsonObject extra;
				extra[u"peerId"_q] = QString::number(peer->id.value);
				extra[u"title"_q] = peer->name();
				extra[u"type"_q] = u"boost"_q;
				PostJsonEvent("deeplink_action", ToUtf8Json(extra));
				return;
			}
			if (!startApp.isEmpty() || !appName.isEmpty()) {
				QJsonObject extra;
				extra[u"type"_q] = u"mini_app"_q;
				extra[u"peerId"_q] = QString::number(peer->id.value);
				extra[u"botUsername"_q] = peer->username();
				extra[u"botTitle"_q] = peer->name();
				extra[u"startParam"_q] = startApp;
				extra[u"appName"_q] = appName;
				PostJsonEvent("deeplink_action", ToUtf8Json(extra));
				return;
			}
			int64_t effectiveTopic = topicId;
			if (effectiveTopic <= 0 && postId > 0 && peer->isForum()
					&& peer->forumTopicFor(MsgId(static_cast<int32>(postId)))) {
				effectiveTopic = postId;
			}
			if (effectiveTopic > 0) {
				QJsonObject act;
				act[u"peerId"_q] = QString::number(peer->id.value);
				act[u"topicRootId"_q] = QString::number(effectiveTopic);
				PostJsonEvent("chat_activated", ToUtf8Json(act));
				OpenForumTopic(
					static_cast<int64_t>(peer->id.value),
					effectiveTopic,
					false);
				if (postId > 0 && postId != effectiveTopic) {
					JumpToMessage(
						static_cast<int64_t>(peer->id.value),
						postId);
				}
			} else if (commentId > 0 && postId > 0) {
				OpenDiscussion(
					static_cast<int64_t>(peer->id.value),
					postId);
			} else {
				QJsonObject act;
				act[u"peerId"_q] = QString::number(peer->id.value);
				act[u"topicRootId"_q] = u"0"_q;
				PostJsonEvent("chat_activated", ToUtf8Json(act));
				if (postId > 0) {
					JumpToMessage(
						static_cast<int64_t>(peer->id.value),
						postId);
				} else {
					OpenChat(static_cast<int64_t>(peer->id.value));
				}
			}
			if (!startParam.isEmpty()) {
				QJsonObject extra;
				extra[u"type"_q] = u"bot_start"_q;
				extra[u"peerId"_q] = QString::number(peer->id.value);
				extra[u"startParam"_q] = startParam;
				PostJsonEvent("deeplink_action", ToUtf8Json(extra));
			}
			if (openProfileOnly) {
				QJsonObject extra;
				extra[u"type"_q] = u"open_profile"_q;
				extra[u"peerId"_q] = QString::number(peer->id.value);
				PostJsonEvent("deeplink_action", ToUtf8Json(extra));
			}
			ScheduleDialogsEmit();
		};
		auto *capturedSession = _session;

		if (host == u"resolve"_q) {
			const auto domain = param(u"domain"_q);
			const auto phone = param(u"phone"_q);
			const auto postId = param(u"post"_q).toLongLong();
			const auto topicId = std::max(
				param(u"topic"_q).toLongLong(),
				param(u"thread"_q).toLongLong());
			const auto commentId = param(u"comment"_q).toLongLong();
			const auto startParam = param(u"start"_q);
			const auto startApp = param(u"startapp"_q);
			const auto appName = param(u"appname"_q);
			const bool openProfileOnly = q.hasQueryItem(u"profile"_q);
			const bool isBoost = q.hasQueryItem(u"boost"_q);

			const auto handleResolved = [this, alive, capturedSession, navigateToPeerTarget, postId, topicId, commentId, startParam, startApp, appName, openProfileOnly, isBoost](
					const MTPcontacts_ResolvedPeer &res) {
				if (!*alive || _session != capturedSession || !_session) {
					return;
				}
				const auto &data = res.data();
				_session->data().processUsers(data.vusers());
				_session->data().processChats(data.vchats());
				const auto peerId = peerFromMTP(data.vpeer());
				if (auto *peer = peerId ? _session->data().peerLoaded(peerId) : nullptr) {
					navigateToPeerTarget(
						peer,
						postId,
						topicId,
						commentId,
						startParam,
						startApp,
						appName,
						openProfileOnly,
						isBoost);
				}
			};
			const auto handleFail = [alive, emitAction](const MTP::Error &error) {
				if (!*alive) {
					return;
				}
				QJsonObject extra;
				extra[u"error"_q] = error.type();
				emitAction(u"error"_q, extra);
			};
			if (!phone.isEmpty()) {
				_session->api().request(MTPcontacts_ResolvePhone(
					MTP_string(phone)
				)).done(handleResolved).fail(handleFail).send();
			} else if (!domain.isEmpty()) {
				_session->api().request(MTPcontacts_ResolveUsername(
					MTP_flags(0),
					MTP_string(domain),
					MTP_string()
				)).done(handleResolved).fail(handleFail).send();
			}
			return;
		}

		if (host == u"privatepost"_q) {
			const auto channelBare = param(u"channel"_q).toULongLong();
			const auto postId = param(u"post"_q).toLongLong();
			const auto topicId = std::max(
				param(u"topic"_q).toLongLong(),
				param(u"thread"_q).toLongLong());
			const auto commentId = param(u"comment"_q).toLongLong();
			if (channelBare == 0) {
				return;
			}
			const auto chPeerId = peerFromChannel(ChannelId(channelBare));
			if (auto *peer = _session->data().peerLoaded(chPeerId)) {
				navigateToPeerTarget(
					peer,
					postId,
					topicId,
					commentId,
					QString(),
					QString(),
					QString(),
					false,
					false);
				return;
			}
			// Requesting a private channel with access_hash 0 always fails with PEER_ID_INVALID/CHANNEL_INVALID.
			QJsonObject extra;
			extra[u"error"_q] = u"CHANNEL_NOT_ACCESSIBLE"_q;
			emitAction(u"error"_q, extra);
			return;
		}

		if (host == u"join"_q) {
			const auto hash = param(u"invite"_q);
			if (hash.isEmpty()) {
				return;
			}
			_session->api().request(MTPmessages_CheckChatInvite(
				MTP_string(hash)
			)).done([this, alive, capturedSession, hash, emitAction](
					const MTPChatInvite &result) {
				if (!*alive || _session != capturedSession || !_session) {
					return;
				}
				result.match([&](const MTPDchatInviteAlready &d) {
					const auto chat = _session->data().processChat(d.vchat());
					QJsonObject act;
					act[u"peerId"_q] = QString::number(chat->id.value);
					act[u"topicRootId"_q] = u"0"_q;
					PostJsonEvent("chat_activated", ToUtf8Json(act));
					OpenChat(static_cast<int64_t>(chat->id.value));
				}, [&](const MTPDchatInvitePeek &d) {
					const auto chat = _session->data().processChat(d.vchat());
					QJsonObject act;
					act[u"peerId"_q] = QString::number(chat->id.value);
					act[u"topicRootId"_q] = u"0"_q;
					PostJsonEvent("chat_activated", ToUtf8Json(act));
					OpenChat(static_cast<int64_t>(chat->id.value));
				}, [&](const MTPDchatInvite &d) {
					QJsonObject info;
					info[u"hash"_q] = hash;
					info[u"title"_q] = qs(d.vtitle());
					info[u"about"_q] = d.vabout()
						? qs(*d.vabout())
						: QString();
					info[u"participantsCount"_q] = d.vparticipants_count().v;
					info[u"isChannel"_q] = d.is_channel();
					info[u"isBroadcast"_q] = d.is_broadcast();
					info[u"isMegagroup"_q] = d.is_megagroup();
					info[u"isRequestNeeded"_q] = d.is_request_needed();
					info[u"isVerified"_q] = d.is_verified();
					info[u"isScam"_q] = d.is_scam();
					info[u"isFake"_q] = d.is_fake();
					PostJsonEvent("chat_invite_info", ToUtf8Json(info));
				});
			}).fail([alive, emitAction](const MTP::Error &error) {
				if (!*alive) {
					return;
				}
				QJsonObject extra;
				extra[u"error"_q] = error.type();
				emitAction(u"error"_q, extra);
			}).send();
			return;
		}

		if (host == u"addlist"_q) {
			const auto slug = param(u"slug"_q);
			if (!slug.isEmpty()) {
				QJsonObject extra;
				extra[u"slug"_q] = slug;
				emitAction(u"addlist"_q, extra);
			}
			return;
		}

		if (host == u"addstickers"_q || host == u"addemoji"_q) {
			const auto set = param(u"set"_q);
			if (!set.isEmpty()) {
				LoadStickerSetPreview(0, 0, set.toStdString());
				QJsonObject extra;
				extra[u"set"_q] = set;
				extra[u"isEmoji"_q] = (host == u"addemoji"_q);
				emitAction(u"sticker_set"_q, extra);
			}
			return;
		}

		if (host == u"nft"_q) {
			const auto slug = param(u"slug"_q);
			if (!slug.isEmpty()) {
				OpenUniqueGiftBySlugFromBridge(*this, _session, slug, _aliveToken);
			}
			return;
		}

		if (host == u"giftcode"_q) {
			const auto slug = param(u"slug"_q);
			if (!slug.isEmpty()) {
				QJsonObject extra;
				extra[u"slug"_q] = slug;
				emitAction(u"giftcode"_q, extra);
			}
			return;
		}

		if (host == u"boost"_q) {
			const auto domain = param(u"domain"_q);
			const auto channelBare = param(u"channel"_q).toULongLong();
			if (channelBare > 0) {
				const auto chPeerId = peerFromChannel(ChannelId(channelBare));
				if (auto *peer = _session->data().peerLoaded(chPeerId)) {
					navigateToPeerTarget(
						peer, 0, 0, 0, QString(), QString(), QString(), false, true);
					return;
				}
			}
			if (!domain.isEmpty()) {
				_session->api().request(MTPcontacts_ResolveUsername(
					MTP_flags(0),
					MTP_string(domain),
					MTP_string()
				)).done([alive, capturedSession, navigateToPeerTarget, emitAction, this](
						const MTPcontacts_ResolvedPeer &res) {
					if (!*alive || _session != capturedSession || !_session) {
						return;
					}
					const auto &data = res.data();
					_session->data().processUsers(data.vusers());
					_session->data().processChats(data.vchats());
					const auto peerId = peerFromMTP(data.vpeer());
					if (auto *peer = peerId ? _session->data().peerLoaded(peerId) : nullptr) {
						navigateToPeerTarget(
							peer, 0, 0, 0, QString(), QString(), QString(), false, true);
					}
				}).send();
			}
			return;
		}

		if (host == u"user"_q) {
			const auto uid = param(u"id"_q).toULongLong();
			if (uid > 0) {
				const auto peerId = peerFromUser(UserId(uid));
				if (auto *peer = _session->data().peerLoaded(peerId)) {
					navigateToPeerTarget(
						peer, 0, 0, 0, QString(), QString(), QString(), true, false);
				} else {
					QJsonObject extra;
					extra[u"error"_q] = u"USER_NOT_FOUND"_q;
					emitAction(u"error"_q, extra);
				}
			}
			return;
		}

		if (host == u"openmessage"_q) {
			const auto uid = param(u"user_id"_q).toULongLong();
			const auto cid = param(u"chat_id"_q).toULongLong();
			const auto mid = param(u"message_id"_q).toLongLong();
			PeerId targetId;
			if (cid > 0) {
				const auto chId = peerFromChannel(ChannelId(cid));
				targetId = _session->data().peerLoaded(chId)
					? chId
					: peerFromChat(ChatId(cid));
			} else if (uid > 0) {
				targetId = peerFromUser(UserId(uid));
			}
			if (targetId) {
				if (auto *peer = _session->data().peerLoaded(targetId)) {
					navigateToPeerTarget(
						peer, mid, 0, 0, QString(), QString(), QString(), false, false);
				}
			}
			return;
		}

		if (host == u"msg_url"_q) {
			QJsonObject extra;
			extra[u"url"_q] = param(u"url"_q);
			extra[u"text"_q] = param(u"text"_q);
			emitAction(u"share"_q, extra);
			return;
		}

		if (host == u"socks"_q || host == u"proxy"_q || host == u"webproxy"_q) {
			QJsonObject extra;
			extra[u"kind"_q] = host;
			extra[u"server"_q] = param(u"server"_q);
			extra[u"port"_q] = param(u"port"_q).toInt();
			extra[u"user"_q] = param(u"user"_q);
			extra[u"pass"_q] = param(u"pass"_q);
			extra[u"secret"_q] = param(u"secret"_q);
			emitAction(u"proxy"_q, extra);
			return;
		}

		if (host == u"invoice"_q) {
			QJsonObject extra;
			extra[u"slug"_q] = param(u"slug"_q);
			emitAction(u"invoice"_q, extra);
			return;
		}

		if (host == u"stargift_auction"_q) {
			QJsonObject extra;
			extra[u"slug"_q] = param(u"slug"_q);
			emitAction(u"auction"_q, extra);
			return;
		}

		if (host == u"stars"_q || host == u"stars_topup"_q) {
			emitAction(u"stars"_q, {});
			return;
		}

		if (host == u"ton"_q || host == u"grams"_q || host == u"sendgrams"_q) {
			emitAction(u"wallet"_q, {});
			return;
		}

		if (host == u"premium_offer"_q || host == u"premium_multigift"_q) {
			emitAction(u"premium"_q, {});
			return;
		}

		if (host == u"settings"_q) {
			QJsonObject extra;
			extra[u"section"_q] = qurl.path();
			emitAction(u"settings"_q, extra);
			return;
		}

		QJsonObject extra;
		extra[u"url"_q] = rawUrl;
		emitAction(u"external"_q, extra);
		return;
	}
}

void CoreBridgeController::LoadPeerPhotos(uint64_t peerIdRaw) {
	if (!_session) {
		return;
	}
	auto *peer = (peerIdRaw == 0)
		? _session->user().get()
		: ResolvePeerForBridge(_session, peerIdRaw);
	if (!HasValidPeerInput(peer)) {
		return;
	}
	const auto peerId = peer->id;
	auto enqueuePhotoBytes = [this](
			not_null<PeerData*> targetPeer,
			not_null<PhotoData*> photo,
			Data::FileOrigin origin) {
		const auto key = "peer_photo:"
			+ std::to_string(targetPeer->id.value)
			+ ":"
			+ std::to_string(static_cast<uint64>(photo->id));
		auto media = photo->createMediaView();
		media->wanted(Data::PhotoSize::Large, origin);
		if (Image *img = media->image(Data::PhotoSize::Large)) {
			const auto jpg = EncodePhotoForBridge(img->original(), true);
			if (!jpg.isEmpty()) {
				PostMediaBytesEvent(
					key,
					reinterpret_cast<const uint8_t*>(jpg.constData()),
					static_cast<size_t>(jpg.size()));
			}
		} else {
			if (_pendingPeerPhotos.size() >= 64) {
				_pendingPeerPhotos.clear();
			}
			_pendingPeerPhotos[key] = PendingPeerPhoto{
				.key = key,
				.photoId = photo->id,
				.media = std::move(media),
			};
		}
	};

	if (auto *user = peer->asUser()) {
		const auto alive = _aliveToken;
		auto *capturedSession = _session;
		_session->api().request(MTPphotos_GetUserPhotos(
			user->inputUser(),
			MTP_int(0),
			MTP_long(0),
			MTP_int(20)
		)).done([this, alive, capturedSession, peerId, enqueuePhotoBytes](
				const MTPphotos_Photos &result) {
			if (!*alive || _session != capturedSession || !_session) {
				return;
			}
			auto *p = _session->data().peerLoaded(peerId);
			auto *u = p ? p->asUser() : nullptr;
			if (!u) {
				return;
			}
			std::vector<PhotoData*> photos;
			const auto collect = [&](const MTPVector<MTPPhoto> &vec) {
				photos.reserve(vec.v.size());
				for (const auto &single : vec.v) {
					const auto ph = _session->data().processPhoto(single);
					if (!ph->isNull()) {
						photos.push_back(ph.get());
					}
				}
			};
			result.match([&](const MTPDphotos_photos &d) {
				_session->data().processUsers(d.vusers());
				collect(d.vphotos());
			}, [&](const MTPDphotos_photosSlice &d) {
				_session->data().processUsers(d.vusers());
				collect(d.vphotos());
			});
			const auto currentId = u->userpicPhotoId();
			if (!u->userpicPhotoUnknown() && u->hasPersonalPhoto() && currentId) {
				const auto ph = _session->data().photo(currentId);
				if (!ph->isNull()
						&& std::find(photos.begin(), photos.end(), ph.get())
							== photos.end()) {
					photos.insert(photos.begin(), ph.get());
				}
			}
			QJsonArray photosArr;
			for (auto *ph : photos) {
				QJsonObject po;
				po[u"photoId"_q] = QString::number(
					static_cast<qulonglong>(ph->id));
				po[u"date"_q] = static_cast<qint64>(ph->date());
				po[u"isVideo"_q] = ph->hasVideo();
				po[u"isCurrent"_q] = (ph->id == currentId);
				photosArr.append(po);
				enqueuePhotoBytes(
					u,
					ph,
					Data::FileOriginUserPhoto(peerToUser(u->id), ph->id));
			}
			QJsonObject out;
			out[u"peerId"_q] = QString::number(peerId.value);
			out[u"photos"_q] = photosArr;
			PostJsonEvent("peer_photos", ToUtf8Json(out));
		}).fail([alive, peerId](const MTP::Error &) {
			if (!*alive) {
				return;
			}
			QJsonObject out;
			out[u"peerId"_q] = QString::number(peerId.value);
			out[u"photos"_q] = QJsonArray();
			PostJsonEvent("peer_photos", ToUtf8Json(out));
		}).send();
		return;
	}

	QJsonArray photosArr;
	const auto currentId = peer->userpicPhotoId();
	if (currentId != 0) {
		const auto ph = _session->data().photo(currentId);
		QJsonObject po;
		po[u"photoId"_q] = QString::number(static_cast<qulonglong>(currentId));
		po[u"date"_q] = (!ph->isNull()) ? static_cast<qint64>(ph->date()) : qint64(0);
		po[u"isVideo"_q] = (!ph->isNull()) ? ph->hasVideo() : false;
		po[u"isCurrent"_q] = true;
		photosArr.append(po);
		if (!ph->isNull()) {
			enqueuePhotoBytes(peer, ph, Data::FileOriginPeerPhoto(peer->id));
		} else if (peer->hasUserpic()) {
			auto &av = TouchAvatarEntry(peer->id.value, peer);
			peer->loadUserpic();
			if (!Ui::PeerUserpicLoading(av.view)) {
				const auto img = PeerData::GenerateUserpicImage(peer, av.view, 256);
				const auto png = EncodeImagePng(img);
				if (!png.isEmpty()) {
					const auto key = "peer_photo:"
						+ std::to_string(peer->id.value)
						+ ":"
						+ std::to_string(static_cast<uint64>(currentId));
					PostMediaBytesEvent(
						key,
						reinterpret_cast<const uint8_t*>(png.constData()),
						static_cast<size_t>(png.size()));
				}
			}
		}
	}
	QJsonObject out;
	out[u"peerId"_q] = QString::number(peerId.value);
	out[u"photos"_q] = photosArr;
	PostJsonEvent("peer_photos", ToUtf8Json(out));
}

} // namespace FlutterBridge::detail


namespace FlutterBridge {

using detail::TryController;

void DispatchOpenChat(int64_t peerIdRaw) {
	DispatchOnQtMain([peerIdRaw] {
		if (auto *c = TryController()) {
			c->OpenChat(peerIdRaw);
		}
	});
}

void DispatchOpenForumTopic(int64_t peerIdRaw, int64_t topicRootId) {
	DispatchOnQtMain([peerIdRaw, topicRootId] {
		if (auto *c = TryController()) {
			c->OpenForumTopic(peerIdRaw, topicRootId);
		}
	});
}

void DispatchLoadOlderMessages(int64_t peerIdRaw) {
	DispatchOnQtMain([peerIdRaw] {
		if (auto *c = TryController()) {
			c->LoadOlderMessages(peerIdRaw);
		}
	});
}

void DispatchSendText(
		int64_t peerIdRaw,
		std::string textUtf8,
		int64_t replyToMsgId) {
	DispatchOnQtMain([peerIdRaw, textUtf8 = std::move(textUtf8), replyToMsgId] {
		if (auto *c = TryController()) {
			c->SendText(peerIdRaw, textUtf8, replyToMsgId);
		}
	});
}

void DispatchSendTextWithEntities(
		int64_t peerIdRaw,
		std::string textUtf8,
		std::string entitiesJsonUtf8,
		int64_t replyToMsgId) {
	DispatchOnQtMain([peerIdRaw,
			textUtf8 = std::move(textUtf8),
			entitiesJsonUtf8 = std::move(entitiesJsonUtf8),
			replyToMsgId] {
		if (auto *c = TryController()) {
			c->SendTextWithEntities(
				peerIdRaw,
				textUtf8,
				entitiesJsonUtf8,
				replyToMsgId);
		}
	});
}

void DispatchDeleteMessage(int64_t peerIdRaw, int64_t msgId, bool revoke) {
	DispatchOnQtMain([peerIdRaw, msgId, revoke] {
		if (auto *c = TryController()) {
			c->DeleteMessage(peerIdRaw, msgId, revoke);
		}
	});
}

void DispatchEditMessage(int64_t peerIdRaw, int64_t msgId, std::string textUtf8) {
	DispatchOnQtMain([peerIdRaw, msgId, textUtf8 = std::move(textUtf8)] {
		if (auto *c = TryController()) {
			c->EditMessage(peerIdRaw, msgId, textUtf8);
		}
	});
}

void DispatchForwardMessage(
		int64_t fromPeerIdRaw,
		int64_t msgId,
		int64_t toPeerIdRaw) {
	DispatchOnQtMain([fromPeerIdRaw, msgId, toPeerIdRaw] {
		if (auto *c = TryController()) {
			c->ForwardMessage(fromPeerIdRaw, msgId, toPeerIdRaw);
		}
	});
}

void DispatchPinMessage(
		int64_t peerIdRaw,
		int64_t msgId,
		bool unpin,
		bool silent) {
	DispatchOnQtMain([peerIdRaw, msgId, unpin, silent] {
		if (auto *c = TryController()) {
			c->PinMessage(peerIdRaw, msgId, unpin, silent);
		}
	});
}

void DispatchToggleReaction(
		int64_t peerIdRaw,
		int64_t msgId,
		std::string emojiUtf8) {
	DispatchOnQtMain([peerIdRaw, msgId, emojiUtf8 = std::move(emojiUtf8)] {
		if (auto *c = TryController()) {
			c->ToggleReaction(peerIdRaw, msgId, emojiUtf8);
		}
	});
}

void DispatchSearchChatMessages(
		int64_t peerIdRaw,
		std::string queryUtf8,
		int64_t offsetId) {
	DispatchOnQtMain([peerIdRaw, queryUtf8 = std::move(queryUtf8), offsetId] {
		if (auto *c = TryController()) {
			c->SearchChatMessages(peerIdRaw, queryUtf8, offsetId);
		}
	});
}

void DispatchSendTyping(int64_t peerIdRaw) {
	DispatchOnQtMain([peerIdRaw] {
		if (auto *c = TryController()) {
			c->SendTyping(peerIdRaw);
		}
	});
}

void DispatchNotifyUserActivity() {
	DispatchOnQtMain([] {
		if (auto *c = TryController()) {
			c->NotifyUserActivity();
		}
	});
}

void DispatchTranslateMessage(
		int64_t peerIdRaw,
		int64_t msgId,
		std::string toLangUtf8) {
	DispatchOnQtMain([peerIdRaw, msgId, toLangUtf8 = std::move(toLangUtf8)] {
		if (auto *c = TryController()) {
			c->TranslateMessage(peerIdRaw, msgId, toLangUtf8);
		}
	});
}

void DispatchJumpToMessage(int64_t peerIdRaw, int64_t msgId) {
	DispatchOnQtMain([peerIdRaw, msgId] {
		if (auto *c = TryController()) {
			c->JumpToMessage(peerIdRaw, msgId);
		}
	});
}

void DispatchLoadNewerMessages(int64_t peerIdRaw) {
	DispatchOnQtMain([peerIdRaw] {
		if (auto *c = TryController()) {
			c->LoadNewerMessages(peerIdRaw);
		}
	});
}

void DispatchLoadPinnedMessages(int64_t peerIdRaw) {
	DispatchOnQtMain([peerIdRaw] {
		if (auto *c = TryController()) {
			const auto effectiveTopic =
				(c->activePeerIdRaw() == static_cast<uint64_t>(peerIdRaw))
					? c->activeTopicRootIdRaw()
					: int64_t(0);
			c->LoadPinnedMessages(peerIdRaw, effectiveTopic);
		}
	});
}

void DispatchPressCallbackButton(
		int64_t peerIdRaw,
		int64_t msgId,
		std::string dataB64Utf8) {
	DispatchOnQtMain([peerIdRaw, msgId, dataB64Utf8 = std::move(dataB64Utf8)] {
		if (auto *c = TryController()) {
			c->PressCallbackButton(peerIdRaw, msgId, dataB64Utf8);
		}
	});
}

void DispatchOpenDiscussion(int64_t channelPeerIdRaw, int64_t postMsgId) {
	DispatchOnQtMain([channelPeerIdRaw, postMsgId] {
		if (auto *c = TryController()) {
			c->OpenDiscussion(channelPeerIdRaw, postMsgId);
		}
	});
}

void DispatchLoadAvailableReactions(uint64_t peerIdRaw) {
	DispatchOnQtMain([peerIdRaw] {
		if (auto *c = TryController()) {
			c->LoadAvailableReactions(peerIdRaw);
		}
	});
}

void DispatchPortRegistered() {
	DispatchOnQtMain([] {
		if (Core::IsAppLaunched()) {
			Core::App().checkStartUrls();
		}
	});
}

void DispatchMarkFolderRead(int32_t folderKind, int32_t filterId) {
	DispatchOnQtMain([folderKind, filterId] {
		if (auto *c = TryController()) {
			c->MarkFolderRead(folderKind, filterId);
		}
	});
}

void DispatchForwardMessagesBatch(
		uint64_t fromPeerIdRaw,
		std::string msgIdsCsvUtf8,
		uint64_t toPeerIdRaw,
		bool hideSender,
		std::string commentUtf8,
		int64_t topicRootId) {
	DispatchOnQtMain([fromPeerIdRaw,
			msgIdsCsvUtf8 = std::move(msgIdsCsvUtf8),
			toPeerIdRaw,
			hideSender,
			commentUtf8 = std::move(commentUtf8),
			topicRootId] {
		if (auto *c = TryController()) {
			c->ForwardMessagesBatch(
				fromPeerIdRaw,
				msgIdsCsvUtf8,
				toPeerIdRaw,
				hideSender,
				commentUtf8,
				topicRootId);
		}
	});
}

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
		int64_t topicRootId) {
	DispatchOnQtMain([peerIdRaw,
			pathsCsvUtf8 = std::move(pathsCsvUtf8),
			captionUtf8 = std::move(captionUtf8),
			asDocument,
			spoiler,
			ttlSeconds,
			hdPhoto,
			silent,
			scheduleDate,
			replyToMsgId,
			topicRootId] {
		if (auto *c = TryController()) {
			c->SendMediaAdvanced(
				peerIdRaw,
				pathsCsvUtf8,
				captionUtf8,
				asDocument,
				spoiler,
				ttlSeconds,
				hdPhoto,
				silent,
				scheduleDate,
				replyToMsgId,
				topicRootId);
		}
	});
}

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
		bool invertMedia) {
	DispatchOnQtMain([peerIdRaw,
			textUtf8 = std::move(textUtf8),
			replyToMsgId,
			topicRootId,
			quoteTextUtf8 = std::move(quoteTextUtf8),
			quoteOffset,
			silent,
			scheduleDate,
			disableWebPreview,
			invertMedia] {
		if (auto *c = TryController()) {
			c->SendMessageEx(
				peerIdRaw,
				textUtf8,
				replyToMsgId,
				topicRootId,
				quoteTextUtf8,
				quoteOffset,
				silent,
				scheduleDate,
				disableWebPreview,
				invertMedia);
		}
	});
}

void DispatchToggleTodoItem(
		uint64_t peerIdRaw,
		int64_t msgId,
		int32_t todoId,
		bool completed) {
	DispatchOnQtMain([peerIdRaw, msgId, todoId, completed] {
		if (auto *c = TryController()) {
			c->ToggleTodoItem(peerIdRaw, msgId, todoId, completed);
		}
	});
}

void DispatchLoadPollVoters(
		uint64_t peerIdRaw,
		int64_t msgId,
		std::string optionHexUtf8) {
	DispatchOnQtMain([peerIdRaw, msgId, optionHexUtf8 = std::move(optionHexUtf8)] {
		if (auto *c = TryController()) {
			c->LoadPollVoters(peerIdRaw, msgId, optionHexUtf8);
		}
	});
}

void DispatchUnlockPaidMedia(uint64_t peerIdRaw, int64_t msgId) {
	DispatchOnQtMain([peerIdRaw, msgId] {
		if (auto *c = TryController()) {
			c->UnlockPaidMedia(peerIdRaw, msgId);
		}
	});
}

void DispatchSearchChatMessagesEx(
		uint64_t peerIdRaw,
		std::string queryUtf8,
		uint64_t fromPeerIdRaw,
		int32_t minDate,
		int32_t maxDate) {
	DispatchOnQtMain([peerIdRaw,
			queryUtf8 = std::move(queryUtf8),
			fromPeerIdRaw,
			minDate,
			maxDate] {
		if (auto *c = TryController()) {
			c->SearchChatMessagesEx(
				peerIdRaw,
				queryUtf8,
				fromPeerIdRaw,
				minDate,
				maxDate);
		}
	});
}

void DispatchTranslateChat(
		uint64_t peerIdRaw,
		std::string toLangUtf8,
		bool enabled) {
	DispatchOnQtMain([peerIdRaw, toLangUtf8 = std::move(toLangUtf8), enabled] {
		if (auto *c = TryController()) {
			c->TranslateChat(peerIdRaw, toLangUtf8, enabled);
		}
	});
}

void DispatchLoadPremiumGiftOptions(int64_t peerIdRaw) {
	DispatchOnQtMain([peerIdRaw] {
		if (auto *c = TryController()) {
			c->LoadPremiumGiftOptions(peerIdRaw);
		}
	});
}

void DispatchGiftPremiumStars(
		int64_t userIdRaw,
		int32_t months,
		std::string messageUtf8) {
	DispatchOnQtMain([userIdRaw, months, messageUtf8 = std::move(messageUtf8)] {
		if (auto *c = TryController()) {
			c->GiftPremiumStars(userIdRaw, months, messageUtf8);
		}
	});
}

void DispatchGiftCodeAction(std::string slugUtf8, bool apply) {
	DispatchOnQtMain([slugUtf8 = std::move(slugUtf8), apply] {
		if (auto *c = TryController()) {
			c->GiftCodeAction(slugUtf8, apply);
		}
	});
}

void DispatchLoadGiveawayInfo(int64_t peerIdRaw, int64_t msgId) {
	DispatchOnQtMain([peerIdRaw, msgId] {
		if (auto *c = TryController()) {
			c->LoadGiveawayInfo(peerIdRaw, msgId);
		}
	});
}

void DispatchLoadStarsOptions(int64_t userIdRaw) {
	DispatchOnQtMain([userIdRaw] {
		if (auto *c = TryController()) {
			c->LoadStarsOptions(userIdRaw);
		}
	});
}

void DispatchLoadStarsRevenue(int64_t peerIdRaw, bool isTon) {
	DispatchOnQtMain([peerIdRaw, isTon] {
		if (auto *c = TryController()) {
			c->LoadStarsRevenue(peerIdRaw, isTon);
		}
	});
}

void DispatchWithdrawStarsRevenue(
		int64_t peerIdRaw,
		bool isTon,
		int64_t amount,
		std::string cloudPasswordUtf8) {
	DispatchOnQtMain([peerIdRaw,
			isTon,
			amount,
			cloudPasswordUtf8 = std::move(cloudPasswordUtf8)] {
		if (auto *c = TryController()) {
			c->WithdrawStarsRevenue(
				peerIdRaw,
				isTon,
				amount,
				cloudPasswordUtf8);
		}
	});
}

void DispatchStarsSubscriptionsAction(std::string jsonUtf8) {
	DispatchOnQtMain([jsonUtf8 = std::move(jsonUtf8)] {
		if (auto *c = TryController()) {
			c->StarsSubscriptionsAction(jsonUtf8);
		}
	});
}

void DispatchPaymentAction(std::string jsonUtf8) {
	DispatchOnQtMain([jsonUtf8 = std::move(jsonUtf8)] {
		if (auto *c = TryController()) {
			c->PaymentAction(jsonUtf8);
		}
	});
}

void DispatchPaidReactionAction(std::string jsonUtf8) {
	DispatchOnQtMain([jsonUtf8 = std::move(jsonUtf8)] {
		if (auto *c = TryController()) {
			c->PaidReactionAction(jsonUtf8);
		}
	});
}

void DispatchLoadMessageReactionsList(
		uint64_t peerIdRaw,
		int64_t msgId,
		std::string reactionEmojiUtf8,
		uint64_t reactionDocId,
		std::string offsetUtf8) {
	DispatchOnQtMain([peerIdRaw,
			msgId,
			reactionEmojiUtf8 = std::move(reactionEmojiUtf8),
			reactionDocId,
			offsetUtf8 = std::move(offsetUtf8)] {
		if (auto *c = TryController()) {
			c->LoadMessageReactionsList(
				peerIdRaw,
				msgId,
				reactionEmojiUtf8,
				reactionDocId,
				offsetUtf8);
		}
	});
}

void DispatchLoadAvailableEffects() {
	DispatchOnQtMain([] {
		if (auto *c = TryController()) {
			c->LoadAvailableEffects();
		}
	});
}

void DispatchSendMessageWithEffect(
		uint64_t peerIdRaw,
		std::string textUtf8,
		int64_t replyToMsgId,
		uint64_t effectId) {
	DispatchOnQtMain([peerIdRaw,
			textUtf8 = std::move(textUtf8),
			replyToMsgId,
			effectId] {
		if (auto *c = TryController()) {
			c->SendMessageWithEffect(
				peerIdRaw,
				textUtf8,
				replyToMsgId,
				effectId);
		}
	});
}

void DispatchLoadSavedReactionTags(uint64_t sublistPeerIdRaw) {
	DispatchOnQtMain([sublistPeerIdRaw] {
		if (auto *c = TryController()) {
			c->LoadSavedReactionTags(sublistPeerIdRaw);
		}
	});
}

void DispatchSearchSavedByTag(
		uint64_t sublistPeerIdRaw,
		std::string reactionEmojiUtf8,
		uint64_t reactionDocId,
		int64_t offsetId,
		int32_t limit) {
	DispatchOnQtMain([sublistPeerIdRaw,
			reactionEmojiUtf8 = std::move(reactionEmojiUtf8),
			reactionDocId,
			offsetId,
			limit] {
		if (auto *c = TryController()) {
			c->SearchSavedByTag(
				sublistPeerIdRaw,
				reactionEmojiUtf8,
				reactionDocId,
				offsetId,
				limit);
		}
	});
}

void DispatchMessageExtraAction(std::string jsonUtf8) {
	DispatchOnQtMain([jsonUtf8 = std::move(jsonUtf8)] {
		if (auto *c = TryController()) {
			c->MessageExtraAction(jsonUtf8);
		}
	});
}

void DispatchOpenTelegramUrl(std::string urlUtf8) {
	QJsonObject payload;
	payload[u"action"_q] = u"open_telegram_url"_q;
	payload[u"url"_q] = QString::fromStdString(urlUtf8);
	DispatchMessageExtraAction(
		QJsonDocument(payload).toJson(QJsonDocument::Compact).toStdString());
}

} // namespace FlutterBridge
