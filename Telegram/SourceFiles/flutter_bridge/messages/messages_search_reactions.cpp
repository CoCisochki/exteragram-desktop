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

} // namespace FlutterBridge::detail
