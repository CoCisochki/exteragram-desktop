#include "flutter_bridge/bridge_controller.h"

#include "chat_helpers/stickers_dice_pack.h"
#include "chat_helpers/stickers_gift_box_pack.h"
#include "data/data_message_reactions.h"
#include "data/data_todo_list.h"

namespace FlutterBridge::detail {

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
	if (_activePeerId == peerId
		&& _activeTopicRootId == 0
		&& !_isCommentThread
		&& _historyAroundId == 0
		&& _activeHistory != nullptr) {
		EmitPeerInfo();
		EmitHistorySlice();
		return;
	}
	_activePeerId = peerId;
	_activeTopicRootId = 0;
	_isCommentThread = false;
	_historyAroundId = 0;
	_pendingJumpNotifyId = 0;
	_historyLimitAfter = 10;
	_activeHistory = _session->data().history(peerId);
	_historyLimitBefore = kInitialHistoryLimit;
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
	_activePeerId = peerId;
	_activeTopicRootId = topicId;
	_isCommentThread = isCommentThread;
	_historyAroundId = 0;
	_pendingJumpNotifyId = 0;
	_historyLimitAfter = 10;
	_activeHistory = _session->data().history(peerId);
	_historyLimitBefore = kInitialHistoryLimit;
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

void CoreBridgeController::LoadPinnedMessages(int64_t peerIdRaw) {
	if (!_session || peerIdRaw == 0) {
		return;
	}
	const auto peerId = PeerId(static_cast<uint64>(peerIdRaw));
	auto *peer = _session->data().peerLoaded(peerId);
	if (!peer) {
		return;
	}
	auto req = MTPmessages_Search(
		MTP_flags(0),
		peer->input(),
		MTP_string(),
		MTP_inputPeerEmpty(),
		MTPInputPeer(),
		MTPVector<MTPReaction>(),
		MTP_int(0),
		MTP_inputMessagesFilterPinned(),
		MTP_int(0),
		MTP_int(0),
		MTP_int(0),
		MTP_int(0),
		MTP_int(30),
		MTP_int(0),
		MTP_int(0),
		MTP_long(0));
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	_session->api().request(std::move(req)).done(
		[this, alive, capturedSession, peerId, peerIdRaw](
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
	if (!peer) {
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
	if (!peer) {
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
	if (replyToMsgId > 0 || _activeTopicRootId > 0) {
		action.replyTo = FullReplyTo{
			.messageId = FullMsgId(
				peerId,
				replyToMsgId > 0 ? MsgId(replyToMsgId) : _activeTopicRootId),
			.topicRootId = _activeTopicRootId,
		};
	}
	Api::MessageToSend message(action);
	message.textWithTags = { text, {} };
	if (Api::SendDice(message)) {
		return;
	}
	_session->api().sendMessage(std::move(message));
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
	EntitiesInText entities;
	if (!entitiesJsonUtf8.empty() && entitiesJsonUtf8 != "[]") {
		const auto doc = QJsonDocument::fromJson(
			QByteArray::fromStdString(entitiesJsonUtf8));
		if (doc.isArray()) {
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
				} else if (typeStr == u"custom_url"_q) {
					etype = EntityType::CustomUrl;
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
		}
	}
	if (entities.empty()) {
		SendText(peerIdRaw, textUtf8, replyToMsgId);
		return;
	}
	const auto peerId = PeerId(static_cast<uint64>(peerIdRaw));
	const auto history = _session->data().history(peerId);
	Api::SendAction action(history);
	action.clearDraft = true;
	action.options.silent = Core::App().settings().sendSilentByDefault();
	if (replyToMsgId > 0 || _activeTopicRootId > 0) {
		action.replyTo = FullReplyTo{
			.messageId = FullMsgId(
				peerId,
				replyToMsgId > 0 ? MsgId(replyToMsgId) : _activeTopicRootId),
			.topicRootId = _activeTopicRootId,
		};
	}
	Api::MessageToSend message(action);
	message.textWithTags = TextWithTags{
		text,
		TextUtilities::ConvertEntitiesToTextTags(entities),
	};
	_session->api().sendMessage(std::move(message));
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
		return;
	}
	const auto text = QString::fromStdString(textUtf8);
	if (text.trimmed().isEmpty()) {
		return;
	}
	const auto fullId = FullMsgId(
		PeerId(static_cast<uint64>(peerIdRaw)),
		MsgId(msgId));
	auto *item = _session->data().message(fullId);
	if (!item) {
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

void CoreBridgeController::ForwardMessage(
		int64_t fromPeerIdRaw,
		int64_t msgId,
		int64_t toPeerIdRaw) {
	if (!_session || fromPeerIdRaw == 0 || msgId <= 0 || toPeerIdRaw == 0) {
		return;
	}
	const auto fromId = FullMsgId(
		PeerId(static_cast<uint64>(fromPeerIdRaw)),
		MsgId(msgId));
	auto *item = _session->data().message(fromId);
	if (!item) {
		return;
	}
	const auto targetHistory = _session->data().history(
		PeerId(static_cast<uint64>(toPeerIdRaw)));
	_session->api().forwardMessages(
		Data::ResolvedForwardDraft{
			.items = HistoryItemsList{ item },
			.options = Data::ForwardOptions::PreserveInfo,
		},
		Api::SendAction(targetHistory));
}

void CoreBridgeController::ForwardMessagesBatch(
		uint64_t fromPeerIdRaw,
		const std::string &msgIdsCsv,
		uint64_t toPeerIdRaw,
		bool hideSender,
		const std::string &comment) {
	if (!_session || fromPeerIdRaw == 0 || toPeerIdRaw == 0) {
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

	const auto commentText = QString::fromStdString(comment).trimmed();
	if (!commentText.isEmpty()) {
		Api::SendAction commentAction(targetHistory);
		commentAction.options.silent = Core::App().settings().sendSilentByDefault();
		Api::MessageToSend msg(commentAction);
		msg.textWithTags = { commentText, {} };
		_session->api().sendMessage(std::move(msg));
	}

	Api::SendAction fwdAction(targetHistory);
	fwdAction.options.silent = Core::App().settings().sendSilentByDefault();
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
	if (!peer) {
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
	if (reactions.list(Data::Reactions::Type::Top).empty()) {
		reactions.refreshTop();
	}
	if (reactions.list(Data::Reactions::Type::Recent).empty()) {
		reactions.refreshRecent();
	}

	std::optional<Data::AllowedReactions> allowed;
	if (peerIdRaw != 0) {
		if (auto *peer = _session->data().peerLoaded(PeerId(peerIdRaw))) {
			if (const auto *channel = peer->asChannel()) {
				allowed = channel->allowedReactions();
			} else if (const auto *chat = peer->asChat()) {
				allowed = chat->allowedReactions();
			}
		}
	}

	const auto isAllowed = [&](const Data::ReactionId &id) -> bool {
		if (id.empty() || id.paid()) {
			return false;
		}
		if (!allowed || allowed->type == Data::AllowedReactionsType::All) {
			return true;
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
			fav && !fav->id.empty() && !fav->id.paid()) {
		defaultVal = serialize(*fav);
	} else {
		const auto favId = reactions.favoriteId();
		if (!favId.empty() && !favId.paid()) {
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
	if (!peer) {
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
	if (!item) {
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
				) | rpl::on_next([this](Data::MessagesSlice &&slice) {
					_lastSliceIds = std::move(slice.ids);
					_hasMoreOlder = slice.skippedBefore.value_or(0) > 0;
					_hasMoreNewer = slice.skippedAfter.value_or(0) > 0;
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
		_historyTimer.callOnce(40);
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
	mObj[u"date"_q] = static_cast<qint64>(item->date());
	const auto *edited = item->Get<HistoryMessageEdited>();
	mObj[u"editDate"_q] = static_cast<qint64>(edited ? edited->date : 0);
	mObj[u"isOut"_q] = item->out();
	const auto history = item->history();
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
		mObj[u"replyToMsgId"_q] = QString::number(replyId.bare);
		if (replied) {
			mObj[u"replyToAuthor"_q] = replied->from()->name();
			mObj[u"replyToPreview"_q] = !replyQuoteText.isEmpty()
				? replyQuoteText.left(120)
				: replied->notificationText().text.left(120);
			mObj[u"replyHasPhoto"_q] =
				(replied->media() && replied->media()->photo() != nullptr);
		} else {
			mObj[u"replyToAuthor"_q] = u"Quote"_q;
			mObj[u"replyToPreview"_q] = replyQuoteText.left(120);
			mObj[u"replyHasPhoto"_q] = false;
		}
	} else {
		mObj[u"replyToMsgId"_q] = u"0"_q;
	}
	mObj[u"replyQuote"_q] = replyQuoteText;

	// Reactions
	QJsonArray reactArr;
	for (const auto &reaction : item->reactions()) {
		QJsonObject rObj;
		rObj[u"emoji"_q] = reaction.id.paid()
			? u"*"_q
			: reaction.id.emoji();
		rObj[u"customId"_q] = QString::number(reaction.id.custom());
		rObj[u"count"_q] = reaction.count;
		rObj[u"chosen"_q] = reaction.my;
		reactArr.append(rObj);
	}
	mObj[u"reactions"_q] = reactArr;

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
	QString audioTitle;
	QString audioPerformer;
	qint64 audioDuration = 0;
	QString docIdStr = u"0"_q;
	QString transcribedText;
	bool transcribePending = false;
	bool mediaSpoiler = false;
	QString contactName;
	QString contactPhone;
	QString venueTitle;
	QString venueAddress;
	int callDuration = 0;
	bool callIsVideo = false;
	QString callReason;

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
		} else if (auto *doc = media->document()) {
			RegisterDoc(doc);
			docIdStr = QString::number(doc->id);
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
			contactName = (contact->firstName + u" "_q + contact->lastName).trimmed();
			contactPhone = contact->phoneNumber;
			if (mediaLabel.isEmpty()) {
				mediaLabel = contactName.isEmpty() ? u"Contact"_q : contactName;
			}
		} else if (media->location()) {
			if (mediaType == u"none"_q) {
				mediaType = u"location"_q;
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
				if (missingAny && !_stickerRefreshTimer.isActive()) {
					_stickerRefreshTimer.callOnce(600);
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
					if (!_stickerRefreshTimer.isActive()) {
						_stickerRefreshTimer.callOnce(600);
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
				gObj[u"backdropCenter"_q] = static_cast<qint64>(
					unique->backdrop.centerColor.rgba());
				gObj[u"backdropEdge"_q] = static_cast<qint64>(
					unique->backdrop.edgeColor.rgba());
				gObj[u"backdropPattern"_q] = static_cast<qint64>(
					unique->backdrop.patternColor.rgba());
				gObj[u"backdropText"_q] = static_cast<qint64>(
					unique->backdrop.textColor.rgba());
				gObj[u"modelName"_q] = unique->model.name;
				gObj[u"patternName"_q] = unique->pattern.name;
				gObj[u"backdropName"_q] = unique->backdrop.name;
				gObj[u"ownerName"_q] = unique->ownerName;
			} else {
				gObj[u"backdropCenter"_q] = 0;
				gObj[u"backdropEdge"_q] = 0;
				gObj[u"backdropPattern"_q] = 0;
				gObj[u"backdropText"_q] = 0;
				gObj[u"modelName"_q] = QString();
				gObj[u"patternName"_q] = QString();
				gObj[u"backdropName"_q] = QString();
				gObj[u"ownerName"_q] = QString();
			}
			mObj[u"gift"_q] = gObj;
		}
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
	mObj[u"docId"_q] = docIdStr;
	mObj[u"audioTitle"_q] = audioTitle;
	mObj[u"audioPerformer"_q] = audioPerformer;
	mObj[u"duration"_q] = audioDuration;
	mObj[u"mediaSpoiler"_q] = mediaSpoiler;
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
	payload[u"readInboxMaxId"_q] = _activeHistory
		? QString::number(_activeHistory->inboxReadTillId().bare)
		: u"0"_q;
	QJsonArray rkRows;
	if (_session && _activeHistory && _activeHistory->lastKeyboardId > 0) {
		if (auto *kbItem = _session->data().message(
				_activeHistory->peer->id,
				_activeHistory->lastKeyboardId)) {
			if (const auto *kb = kbItem->Get<HistoryMessageReplyMarkup>()) {
				if (!(kb->data.flags & ReplyMarkupFlag::Inline)
					&& !(kb->data.flags & ReplyMarkupFlag::None)) {
					for (const auto &row : kb->data.rows) {
						QJsonArray rArr;
						for (const auto &btn : row) {
							if (!btn.text.isEmpty()) {
								rArr.append(btn.text);
							}
						}
						if (!rArr.isEmpty()) {
							rkRows.append(rArr);
						}
					}
				}
			}
		}
	}
	payload[u"replyKeyboard"_q] = rkRows;
	if (_activeHistory) {
		const auto *draft = _activeHistory->localDraft(
			_activeTopicRootId,
			PeerId());
		if (!draft) {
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
			const auto ecIt = editCountMap.find(bare);
			const int32_t editCount = (ecIt != editCountMap.end())
				? ecIt->second
				: 0;
			merged.push_back(MergedMsg{
				bare,
				SerializeMessage(item, _activePeerId, editCount),
			});
		}
	}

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
		: _activeTopicRootId;
	if (replyToMsgId != 0 || effectiveTopic != 0) {
		action.replyTo = FullReplyTo{
			.messageId = FullMsgId(
				peerId,
				(replyToMsgId != 0) ? MsgId(replyToMsgId) : effectiveTopic),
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
		: _activeTopicRootId;
	const auto quoteQ = QString::fromStdString(quoteText);
	if (replyToMsgId != 0 || effectiveTopic != 0 || !quoteQ.isEmpty()) {
		action.replyTo = FullReplyTo{
			.messageId = FullMsgId(
				peerId,
				(replyToMsgId != 0) ? MsgId(replyToMsgId) : effectiveTopic),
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
	if (!item || !item->isRegular()) {
		return;
	}
	const auto optionBytes = QByteArray::fromHex(
		QByteArray::fromStdString(optionHex));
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
	if (!item) {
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
	if (!peer) {
		return;
	}
	const auto q = QString::fromStdString(query).trimmed();
	PeerData *fromPeer = (fromPeerIdRaw != 0)
		? _session->data().peerLoaded(PeerId(fromPeerIdRaw))
		: nullptr;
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
			c->LoadPinnedMessages(peerIdRaw);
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

void DispatchForwardMessagesBatch(
		uint64_t fromPeerIdRaw,
		std::string msgIdsCsvUtf8,
		uint64_t toPeerIdRaw,
		bool hideSender,
		std::string commentUtf8) {
	DispatchOnQtMain([fromPeerIdRaw,
			msgIdsCsvUtf8 = std::move(msgIdsCsvUtf8),
			toPeerIdRaw,
			hideSender,
			commentUtf8 = std::move(commentUtf8)] {
		if (auto *c = TryController()) {
			c->ForwardMessagesBatch(
				fromPeerIdRaw,
				msgIdsCsvUtf8,
				toPeerIdRaw,
				hideSender,
				commentUtf8);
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

} // namespace FlutterBridge
