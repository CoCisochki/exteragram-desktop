#include "flutter_bridge/bridge_controller.h"
#include "flutter_bridge/bridge_frame_push.h"

#include "api/api_editing.h"
#include "base/random.h"
#include "calls/calls_emoji_fingerprint.h"
#include "data/data_forum_icons.h"
#include "data/data_msg_id.h"
#include "data/data_photo.h"
#include "data/data_photo_media.h"
#include "data/data_statistics.h"
#include "data/data_statistics_chart.h"
#include "data/data_statistics_lists.h"
#include "data/data_web_page.h"
#include "history/history.h"
#include "history/history_item.h"
#include "history/history_item_components.h"
#include "storage/storage_account.h"
#include <tgcalls/desktop_capturer/DesktopCaptureSourceManager.h>

#include <cstring>

#include "flutter_bridge/bridge_common.h"

namespace FlutterBridge::detail {

// ---------------------------------------------------------------------------
// 4B. Polls / Quizzes
// ---------------------------------------------------------------------------

void CoreBridgeController::CreatePoll(const std::string &jsonUtf8) {
	if (!_session) {
		return;
	}
	const auto doc = QJsonDocument::fromJson(QByteArray::fromStdString(jsonUtf8));
	if (!doc.isObject()) {
		return;
	}
	const auto o = doc.object();
	const auto peerIdRaw = o.value(u"peerId"_q).toString().toULongLong();
	const auto topicRootId = o.value(u"topicRootId"_q).toString().toLongLong();
	const auto question = o.value(u"question"_q).toString().trimmed();
	const auto answersArr = o.value(u"answers"_q).toArray();
	if (peerIdRaw == 0 || question.isEmpty() || answersArr.size() < 2) {
		return;
	}
	auto *peer = _session->data().peerLoaded(PeerId(peerIdRaw));
	if (!peer) {
		return;
	}
	auto history = _session->data().history(peer);
	PollData data(&_session->data(), 0);
	data.question = { question, EntitiesInText() };
	PollData::Flags flags;
	if (o.value(u"publicVotes"_q).toBool(false)) flags |= PollData::Flag::PublicVotes;
	if (o.value(u"multipleChoice"_q).toBool(false)) flags |= PollData::Flag::MultiChoice;
	if (o.value(u"quiz"_q).toBool(false)) flags |= PollData::Flag::Quiz;
	if (o.value(u"shuffle"_q).toBool(false)) flags |= PollData::Flag::ShuffleAnswers;
	data.setFlags(flags);
	data.solution = { o.value(u"solution"_q).toString().trimmed(), EntitiesInText() };
	data.closePeriod = o.value(u"closePeriod"_q).toInt(0);

	for (const auto &v : answersArr) {
		const auto ao = v.toObject();
		const auto txt = ao.value(u"text"_q).toString().trimmed();
		if (txt.isEmpty()) continue;
		PollAnswer ans;
		ans.text = { txt, EntitiesInText() };
		ans.correct = ao.value(u"correct"_q).toBool(false);
		data.answers.push_back(std::move(ans));
	}
	if (data.answers.size() < 2) {
		return;
	}

	Api::SendAction action(history);
	if (topicRootId > 0) {
		action.replyTo.messageId = FullMsgId(peer->id, MsgId(topicRootId));
		action.replyTo.topicRootId = MsgId(topicRootId);
	}
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	// Api::Polls::create invokes done/fail unconditionally without null checks.
	_session->api().polls().create(
		data,
		TextWithEntities(),
		action,
		[this, alive, capturedSession] {
			if (!*alive || _session != capturedSession || !_session) return;
			QJsonObject out;
			out[u"ok"_q] = true;
			out[u"action"_q] = u"create_poll"_q;
			PostJsonEvent("wave4_action_result", ToUtf8Json(out));
		},
		[this, alive, capturedSession](bool) {
			if (!*alive || _session != capturedSession || !_session) return;
			QJsonObject out;
			out[u"ok"_q] = false;
			out[u"action"_q] = u"create_poll"_q;
			out[u"error"_q] = u"Failed to create poll"_q;
			PostJsonEvent("wave4_action_result", ToUtf8Json(out));
		});
}

void CoreBridgeController::VotePoll(
		int64_t peerIdRaw,
		int64_t msgId,
		const std::string &optionsJsonUtf8) {
	if (!_session || peerIdRaw == 0 || msgId <= 0) {
		return;
	}
	const auto doc = QJsonDocument::fromJson(
		QByteArray::fromStdString(optionsJsonUtf8));
	std::vector<QByteArray> options;
	if (doc.isArray()) {
		for (const auto &v : doc.array()) {
			options.push_back(QByteArray::fromHex(v.toString().toLatin1()));
		}
	}
	_session->api().polls().sendVotes(
		FullMsgId(PeerId(static_cast<uint64>(peerIdRaw)), MsgId(msgId)),
		options);
}

void CoreBridgeController::ClosePoll(int64_t peerIdRaw, int64_t msgId) {
	if (!_session || peerIdRaw == 0 || msgId <= 0) {
		return;
	}
	if (auto *item = _session->data().message(
			FullMsgId(PeerId(static_cast<uint64>(peerIdRaw)), MsgId(msgId)))) {
		_session->api().polls().close(item);
	}
}

void CoreBridgeController::ReloadPoll(int64_t peerIdRaw, int64_t msgId) {
	if (!_session || peerIdRaw == 0 || msgId <= 0) {
		return;
	}
	if (auto *item = _session->data().message(
			FullMsgId(PeerId(static_cast<uint64>(peerIdRaw)), MsgId(msgId)))) {
		_session->api().polls().reloadResults(item);
	}
}

// ---------------------------------------------------------------------------
// 4B. Scheduled Messages & Cloud Drafts
// ---------------------------------------------------------------------------

void CoreBridgeController::LoadScheduled(int64_t peerIdRaw) {
	if (!_session || peerIdRaw == 0) {
		return;
	}
	const auto peerId = PeerId(static_cast<uint64>(peerIdRaw));
	auto *peer = _session->data().peerLoaded(peerId);
	if (!peer) {
		return;
	}
	auto history = _session->data().history(peer);
	if (_scheduledPeerId != peerId) {
		_scheduledLifetime.destroy();
		_scheduledPeerId = peerId;
		_session->scheduledMessages().updates(history) | rpl::on_next([this, peerId] {
			EmitScheduled(peerId);
		}, _scheduledLifetime);
	}
	EmitScheduled(peerId);
}

void CoreBridgeController::EmitScheduled(PeerId peerId) {
	if (!_session || !peerId) {
		return;
	}
	auto *peer = _session->data().peerLoaded(peerId);
	if (!peer) {
		return;
	}
	auto history = _session->data().history(peer);
	const auto slice = _session->scheduledMessages().list(history);
	QJsonArray arr;
	for (const auto &fullId : slice.ids) {
		auto *item = _session->scheduledMessages().lookupItem(fullId);
		if (!item) {
			continue;
		}
		const auto remoteId = (item->isSending() || item->hasFailed())
			? MsgId(0)
			: _session->scheduledMessages().lookupId(item);
		QJsonObject o;
		o[u"localMsgId"_q] = QString::number(item->id.bare);
		o[u"remoteMsgId"_q] = QString::number(remoteId.bare);
		o[u"date"_q] = static_cast<qint64>(item->date());
		o[u"text"_q] = item->originalText().text;
		o[u"hasMedia"_q] = (item->media() != nullptr);
		arr.append(o);
	}
	QJsonObject out;
	out[u"peerId"_q] = QString::number(peerId.value);
	out[u"messages"_q] = arr;
	PostJsonEvent("scheduled_messages", ToUtf8Json(out));
}

void CoreBridgeController::SendScheduledNow(
		int64_t peerIdRaw,
		int64_t remoteMsgId) {
	if (!_session || peerIdRaw == 0 || remoteMsgId <= 0) {
		return;
	}
	auto *peer = _session->data().peerLoaded(
		PeerId(static_cast<uint64>(peerIdRaw)));
	if (!peer || !PeerInputValid(peer)) {
		return;
	}
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	_session->api().request(MTPmessages_SendScheduledMessages(
		peer->input(),
		MTP_vector<MTPint>(1, MTP_int(remoteMsgId))
	)).done([this, alive, capturedSession, peer](const MTPUpdates &r) {
		if (!*alive || _session != capturedSession || !_session) return;
		capturedSession->api().applyUpdates(r);
		EmitScheduled(peer->id);
	}).send();
}

void CoreBridgeController::DeleteScheduled(
		int64_t peerIdRaw,
		int64_t remoteMsgId) {
	if (!_session || peerIdRaw == 0 || remoteMsgId <= 0) {
		return;
	}
	auto *peer = _session->data().peerLoaded(
		PeerId(static_cast<uint64>(peerIdRaw)));
	if (!peer || !PeerInputValid(peer)) {
		return;
	}
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	_session->api().request(MTPmessages_DeleteScheduledMessages(
		peer->input(),
		MTP_vector<MTPint>(1, MTP_int(remoteMsgId))
	)).done([this, alive, capturedSession, peer](const MTPUpdates &r) {
		if (!*alive || _session != capturedSession || !_session) return;
		capturedSession->api().applyUpdates(r);
		EmitScheduled(peer->id);
	}).send();
}

void CoreBridgeController::SendScheduledText(
		int64_t peerIdRaw,
		const std::string &textUtf8,
		int64_t scheduleDate,
		int64_t replyToMsgId) {
	if (!_session || peerIdRaw == 0) {
		return;
	}
	auto *peer = _session->data().peerLoaded(
		PeerId(static_cast<uint64>(peerIdRaw)));
	if (!peer) {
		return;
	}
	const auto rawText = QString::fromStdString(textUtf8);
	// replyToMsgId == -1 marks a JSON edit/reschedule envelope over the existing C-ABI export.
	if (replyToMsgId == -1 && rawText.startsWith(u'{')) {
		const auto doc = QJsonDocument::fromJson(rawText.toUtf8());
		if (!doc.isObject()) {
			return;
		}
		const auto obj = doc.object();
		const auto op = obj.value(u"__scheduledOp"_q).toString();
		const auto emitError = [](const QString &action, const QString &error) {
			QJsonObject res;
			res[u"ok"_q] = false;
			res[u"action"_q] = action;
			res[u"error"_q] = error;
			PostJsonEvent("wave4_action_result", ToUtf8Json(res));
		};
		const auto parseId = [](const QJsonObject &o, QStringView key) -> int64_t {
			const auto v = o.value(key);
			return v.isString()
				? v.toString().toLongLong()
				: static_cast<int64_t>(v.toInteger(0));
		};
		auto &scheduled = _session->scheduledMessages();
		const auto localIdRaw = parseId(obj, u"localMsgId"_q);
		const auto remoteIdRaw = parseId(obj, u"remoteMsgId"_q);
		HistoryItem *item = (localIdRaw > 0)
			? scheduled.lookupItem(FullMsgId(peer->id, MsgId(localIdRaw)))
			: nullptr;
		if (!item && remoteIdRaw > 0 && IsServerMsgId(MsgId(remoteIdRaw))) {
			item = scheduled.lookupItem(
				FullMsgId(peer->id, scheduled.localMessageId(MsgId(remoteIdRaw))));
		}
		if (!item || !item->isScheduled() || item->isSending() || item->hasFailed()) {
			emitError(
				(op == u"reschedule"_q) ? u"scheduled_reschedule"_q : u"scheduled_edit"_q,
				u"Scheduled message not found"_q);
			return;
		}
		Api::SendOptions options;
		options.scheduleRepeatPeriod = item->scheduleRepeatPeriod();
		options.invertCaption = item->invertMedia();
		if (op == u"reschedule"_q) {
			const auto nextDate = obj.contains(u"scheduleDate"_q)
				? parseId(obj, u"scheduleDate"_q)
				: scheduleDate;
			if (nextDate <= 0) {
				emitError(u"scheduled_reschedule"_q, u"Invalid schedule date"_q);
				return;
			}
			options.scheduled = static_cast<TimeId>(nextDate);
			Api::RescheduleMessage(item, options);
			return;
		}
		if (op == u"edit"_q) {
			const bool hasMedia = (item->media() != nullptr);
			if (hasMedia && !item->media()->allowsEditCaption()) {
				emitError(
					u"scheduled_edit"_q,
					u"Editing caption is not supported for this media type"_q);
				return;
			}
			const auto nextText = obj.value(u"text"_q).toString();
			if (!hasMedia && nextText.trimmed().isEmpty()) {
				emitError(u"scheduled_edit"_q, u"Message text cannot be empty"_q);
				return;
			}
			options.scheduled = item->date();
			TextWithEntities prepared{ nextText };
			TextUtilities::ParseEntities(
				prepared,
				TextParseLinks
					| TextParseMentions
					| TextParseHashtags
					| TextParseBotCommands
					| TextParseMultiline);
			const auto alive = _aliveToken;
			auto *capturedSession = _session;
			const auto peerId = peer->id;
			const auto onDone = [this, alive, capturedSession, peerId] {
				DispatchOnQtMain([this, alive, capturedSession, peerId] {
					if (*alive && _session == capturedSession && _session) {
						EmitScheduled(peerId);
					}
				});
			};
			const auto onFail = [emitError](const QString &error) {
				emitError(u"scheduled_edit"_q, error);
			};
			if (hasMedia) {
				Api::EditCaption(item, prepared, options, onDone, onFail);
			} else {
				Api::EditTextMessage(
					item,
					prepared,
					Data::WebPageDraft::FromItem(item),
					options,
					[onDone](mtpRequestId) { onDone(); },
					[onFail](const QString &error, mtpRequestId) { onFail(error); },
					false);
			}
			return;
		}
		return;
	}
	const auto text = rawText.trimmed();
	if (text.isEmpty() || scheduleDate <= 0) {
		return;
	}
	auto history = _session->data().history(peer);
	Api::SendAction action(history);
	action.options.scheduled = static_cast<TimeId>(scheduleDate);
	if (replyToMsgId > 0) {
		action.replyTo.messageId = FullMsgId(peer->id, MsgId(replyToMsgId));
	}
	if (peer->id == _activePeerId && _activeTopicRootId > 0 && peer->isForum()) {
		action.replyTo.topicRootId = _activeTopicRootId;
		if (!action.replyTo.messageId) {
			action.replyTo.messageId = FullMsgId(peer->id, _activeTopicRootId);
		}
	}
	Api::MessageToSend msg(action);
	msg.textWithTags = { text, TextWithTags::Tags() };
	_session->api().sendMessage(std::move(msg));
	LoadScheduled(peerIdRaw);
}

void CoreBridgeController::SaveDraft(
		int64_t peerIdRaw,
		const std::string &textUtf8,
		int64_t replyToMsgId,
		int64_t topicRootId) {
	if (!_session || peerIdRaw == 0) {
		return;
	}
	auto *peer = _session->data().peerLoaded(
		PeerId(static_cast<uint64>(peerIdRaw)));
	if (!peer) {
		return;
	}
	auto history = _session->data().history(peer);
	const auto rootId = MsgId(topicRootId > 0 ? topicRootId : 0);
	Data::Thread *thread = history;
	if (rootId > 0 && peer->isForum()) {
		if (auto *topic = peer->forumTopicFor(rootId)) {
			thread = topic;
		}
	}
	const auto text = QString::fromStdString(textUtf8);
	if (text.trimmed().isEmpty() && replyToMsgId <= 0) {
		history->clearLocalDraft(rootId, PeerId());
		history->clearCloudDraft(rootId, PeerId());
	} else {
		const auto *existing = history->localDraft(rootId, PeerId());
		if (!existing || Data::DraftIsNull(existing)) {
			existing = history->cloudDraft(rootId, PeerId());
		}
		FullReplyTo reply;
		reply.topicRootId = rootId;
		if (replyToMsgId > 0) {
			reply.messageId = FullMsgId(peer->id, MsgId(replyToMsgId));
			if (existing && existing->reply.messageId == reply.messageId) {
				reply.quote = existing->reply.quote;
				reply.quoteOffset = existing->reply.quoteOffset;
				reply.storyId = existing->reply.storyId;
				reply.todoItemId = existing->reply.todoItemId;
				reply.pollOption = existing->reply.pollOption;
				reply.richQuote = existing->reply.richQuote;
			}
		}
		auto draft = std::make_unique<Data::Draft>(
			TextWithTags{ text, TextWithTags::Tags() },
			reply,
			existing ? existing->suggest : SuggestOptions(),
			MessageCursor{
				static_cast<int>(text.size()),
				static_cast<int>(text.size()),
				static_cast<int>(text.size()),
			},
			existing ? existing->webpage : Data::WebPageDraft());
		history->setLocalDraft(std::move(draft));
	}
	_session->local().writeDrafts(history);
	_session->api().saveDraftToCloudDelayed(thread);
	EmitFoldersAndDialogs();
}

void CoreBridgeController::SendWebAppData(
		int64_t botPeerIdRaw,
		const std::string &buttonTextUtf8,
		const std::string &dataUtf8) {
	if (!_session || botPeerIdRaw == 0) {
		return;
	}
	auto *botPeer = _session->data().peerLoaded(
		PeerId(static_cast<uint64>(botPeerIdRaw)));
	auto *bot = botPeer ? botPeer->asUser() : nullptr;
	if (!bot || !PeerInputValid(bot)) {
		return;
	}
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	_session->api().request(MTPmessages_SendWebViewData(
		bot->inputUser(),
		MTP_long(base::RandomValue<uint64>()),
		MTP_string(QString::fromStdString(buttonTextUtf8)),
		MTP_bytes(QByteArray::fromStdString(dataUtf8))
	)).done([this, alive, capturedSession, botPeerIdRaw](const MTPUpdates &r) {
		if (!*alive || _session != capturedSession || !_session) return;
		capturedSession->api().applyUpdates(r);
		QJsonObject out;
		out[u"event"_q] = u"web_app_data_sent"_q;
		out[u"ok"_q] = true;
		out[u"botPeerId"_q] = QString::number(static_cast<qulonglong>(botPeerIdRaw));
		PostJsonEvent("webapp_event", ToUtf8Json(out));
	}).fail([this, alive, capturedSession, botPeerIdRaw](const MTP::Error &e) {
		if (!*alive || _session != capturedSession || !_session) return;
		QJsonObject out;
		out[u"event"_q] = u"web_app_data_sent"_q;
		out[u"ok"_q] = false;
		out[u"botPeerId"_q] = QString::number(static_cast<qulonglong>(botPeerIdRaw));
		out[u"error"_q] = e.type();
		PostJsonEvent("webapp_event", ToUtf8Json(out));
	}).send();
}

void CoreBridgeController::OpenWebAppInvoice(const std::string &slugUtf8) {
	if (!_session || slugUtf8.empty()) {
		return;
	}
	const auto slug = QString::fromStdString(slugUtf8);
	const auto invoice = MTP_inputInvoiceSlug(MTP_string(slug));
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	_session->api().request(MTPpayments_GetPaymentForm(
		MTP_flags(0),
		invoice,
		MTPDataJSON()
	)).done([this, alive, capturedSession, slug](
			const MTPpayments_PaymentForm &result) {
		if (!*alive || _session != capturedSession || !_session) return;
		QJsonObject out;
		out[u"event"_q] = u"invoice_form"_q;
		out[u"ok"_q] = true;
		out[u"slug"_q] = slug;
		const auto sumPrices = [](const QVector<MTPLabeledPrice> &prices) {
			qint64 total = 0;
			for (const auto &p : prices) {
				total += static_cast<qint64>(p.data().vamount().v);
			}
			return total;
		};
		result.match([&](const MTPDpayments_paymentForm &d) {
			out[u"isStars"_q] = false;
			out[u"formId"_q] = QString::number(d.vform_id().v);
			out[u"botId"_q] = QString::number(d.vbot_id().v);
			out[u"title"_q] = qs(d.vtitle());
			out[u"description"_q] = qs(d.vdescription());
			out[u"url"_q] = qs(d.vurl());
			const auto &inv = d.vinvoice().data();
			out[u"currency"_q] = qs(inv.vcurrency());
			out[u"amount"_q] = sumPrices(inv.vprices().v);
		}, [&](const MTPDpayments_paymentFormStars &d) {
			out[u"isStars"_q] = true;
			out[u"formId"_q] = QString::number(d.vform_id().v);
			out[u"botId"_q] = QString::number(d.vbot_id().v);
			out[u"title"_q] = qs(d.vtitle());
			out[u"description"_q] = qs(d.vdescription());
			const auto &inv = d.vinvoice().data();
			out[u"currency"_q] = qs(inv.vcurrency());
			out[u"amount"_q] = sumPrices(inv.vprices().v);
		}, [&](const MTPDpayments_paymentFormStarGift &d) {
			out[u"isStars"_q] = true;
			out[u"formId"_q] = QString::number(d.vform_id().v);
			const auto &inv = d.vinvoice().data();
			out[u"currency"_q] = qs(inv.vcurrency());
			out[u"amount"_q] = sumPrices(inv.vprices().v);
		});
		PostJsonEvent("webapp_event", ToUtf8Json(out));
	}).fail([this, alive, capturedSession, slug](const MTP::Error &e) {
		if (!*alive || _session != capturedSession || !_session) return;
		QJsonObject out;
		out[u"event"_q] = u"invoice_form"_q;
		out[u"ok"_q] = false;
		out[u"slug"_q] = slug;
		out[u"error"_q] = e.type();
		PostJsonEvent("webapp_event", ToUtf8Json(out));
	}).send();
}

} // namespace FlutterBridge::detail

namespace FlutterBridge {

using detail::TryController;

void DispatchCreateForumTopic(
		int64_t peerIdRaw,
		std::string titleUtf8,
		int32_t colorId,
		int64_t iconEmojiId) {
	DispatchOnQtMain([peerIdRaw, titleUtf8 = std::move(titleUtf8), colorId, iconEmojiId] {
		if (auto *c = TryController()) c->CreateForumTopic(peerIdRaw, titleUtf8, colorId, iconEmojiId);
	});
}

void DispatchEditForumTopic(int64_t peerIdRaw, int64_t rootId, std::string jsonUtf8) {
	DispatchOnQtMain([peerIdRaw, rootId, jsonUtf8 = std::move(jsonUtf8)] {
		if (auto *c = TryController()) c->EditForumTopic(peerIdRaw, rootId, jsonUtf8);
	});
}

void DispatchPinForumTopic(int64_t peerIdRaw, int64_t rootId, bool pinned) {
	DispatchOnQtMain([peerIdRaw, rootId, pinned] {
		if (auto *c = TryController()) c->PinForumTopic(peerIdRaw, rootId, pinned);
	});
}

void DispatchDeleteForumTopic(int64_t peerIdRaw, int64_t rootId) {
	DispatchOnQtMain([peerIdRaw, rootId] {
		if (auto *c = TryController()) c->DeleteForumTopic(peerIdRaw, rootId);
	});
}

void DispatchLoadChatAdmin(int64_t peerIdRaw) {
	DispatchOnQtMain([peerIdRaw] {
		if (auto *c = TryController()) c->LoadChatAdmin(peerIdRaw);
	});
}

void DispatchUpdateChatAdmin(std::string jsonUtf8) {
	DispatchOnQtMain([jsonUtf8 = std::move(jsonUtf8)] {
		if (auto *c = TryController()) c->UpdateChatAdmin(jsonUtf8);
	});
}

void DispatchLoadChatParticipants(
		int64_t peerIdRaw,
		std::string filterUtf8,
		std::string queryUtf8) {
	DispatchOnQtMain([peerIdRaw, filterUtf8 = std::move(filterUtf8), queryUtf8 = std::move(queryUtf8)] {
		if (auto *c = TryController()) c->LoadChatParticipants(peerIdRaw, filterUtf8, queryUtf8);
	});
}

void DispatchCreatePoll(std::string jsonUtf8) {
	DispatchOnQtMain([jsonUtf8 = std::move(jsonUtf8)] {
		if (auto *c = TryController()) c->CreatePoll(jsonUtf8);
	});
}

void DispatchVotePoll(int64_t peerIdRaw, int64_t msgId, std::string optionsJsonUtf8) {
	DispatchOnQtMain([peerIdRaw, msgId, optionsJsonUtf8 = std::move(optionsJsonUtf8)] {
		if (auto *c = TryController()) c->VotePoll(peerIdRaw, msgId, optionsJsonUtf8);
	});
}

void DispatchClosePoll(int64_t peerIdRaw, int64_t msgId) {
	DispatchOnQtMain([peerIdRaw, msgId] {
		if (auto *c = TryController()) c->ClosePoll(peerIdRaw, msgId);
	});
}

void DispatchReloadPoll(int64_t peerIdRaw, int64_t msgId) {
	DispatchOnQtMain([peerIdRaw, msgId] {
		if (auto *c = TryController()) c->ReloadPoll(peerIdRaw, msgId);
	});
}

void DispatchLoadScheduled(int64_t peerIdRaw) {
	DispatchOnQtMain([peerIdRaw] {
		if (auto *c = TryController()) c->LoadScheduled(peerIdRaw);
	});
}

void DispatchSendScheduledNow(int64_t peerIdRaw, int64_t remoteMsgId) {
	DispatchOnQtMain([peerIdRaw, remoteMsgId] {
		if (auto *c = TryController()) c->SendScheduledNow(peerIdRaw, remoteMsgId);
	});
}

void DispatchDeleteScheduled(int64_t peerIdRaw, int64_t remoteMsgId) {
	DispatchOnQtMain([peerIdRaw, remoteMsgId] {
		if (auto *c = TryController()) c->DeleteScheduled(peerIdRaw, remoteMsgId);
	});
}

void DispatchSendScheduledText(
		int64_t peerIdRaw,
		std::string textUtf8,
		int64_t scheduleDate,
		int64_t replyToMsgId) {
	DispatchOnQtMain([peerIdRaw, textUtf8 = std::move(textUtf8), scheduleDate, replyToMsgId] {
		if (auto *c = TryController()) c->SendScheduledText(peerIdRaw, textUtf8, scheduleDate, replyToMsgId);
	});
}

void DispatchSaveDraft(
		int64_t peerIdRaw,
		std::string textUtf8,
		int64_t replyToMsgId,
		int64_t topicRootId) {
	DispatchOnQtMain([peerIdRaw, textUtf8 = std::move(textUtf8), replyToMsgId, topicRootId] {
		if (auto *c = TryController()) c->SaveDraft(peerIdRaw, textUtf8, replyToMsgId, topicRootId);
	});
}

void DispatchLoadMediaDevices() {
	DispatchOnQtMain([] {
		if (auto *c = TryController()) c->LoadMediaDevices();
	});
}

void DispatchSetMediaDevice(std::string kindUtf8, std::string deviceIdUtf8) {
	DispatchOnQtMain([kindUtf8 = std::move(kindUtf8), deviceIdUtf8 = std::move(deviceIdUtf8)] {
		if (auto *c = TryController()) c->SetMediaDevice(kindUtf8, deviceIdUtf8);
	});
}

void DispatchCallToggleCamera(bool enabled) {
	DispatchOnQtMain([enabled] {
		if (auto *c = TryController()) c->CallToggleCamera(enabled);
	});
}

void DispatchCallSetVolume(int32_t percent) {
	DispatchOnQtMain([percent] {
		if (auto *c = TryController()) c->CallSetVolume(percent);
	});
}

void DispatchJoinGroupCall(int64_t peerIdRaw) {
	DispatchOnQtMain([peerIdRaw] {
		if (auto *c = TryController()) c->JoinGroupCall(peerIdRaw);
	});
}

void DispatchGroupCallAction(std::string jsonUtf8) {
	DispatchOnQtMain([jsonUtf8 = std::move(jsonUtf8)] {
		if (auto *c = TryController()) c->GroupCallAction(jsonUtf8);
	});
}

void DispatchLoadAdminLog(
		int64_t peerIdRaw,
		std::string queryUtf8,
		int32_t filterMask,
		int64_t maxId) {
	DispatchOnQtMain([peerIdRaw, queryUtf8 = std::move(queryUtf8), filterMask, maxId] {
		if (auto *c = TryController()) {
			c->LoadAdminLog(peerIdRaw, queryUtf8, filterMask, maxId);
		}
	});
}

void DispatchLoadJoinRequests(
		int64_t peerIdRaw,
		std::string linkUtf8,
		std::string queryUtf8) {
	DispatchOnQtMain([peerIdRaw, linkUtf8 = std::move(linkUtf8), queryUtf8 = std::move(queryUtf8)] {
		if (auto *c = TryController()) {
			c->LoadJoinRequests(peerIdRaw, linkUtf8, queryUtf8);
		}
	});
}

void DispatchProcessJoinRequest(
		int64_t peerIdRaw,
		int64_t userIdRaw,
		std::string linkUtf8,
		bool approve,
		bool all) {
	DispatchOnQtMain([peerIdRaw, userIdRaw, linkUtf8 = std::move(linkUtf8), approve, all] {
		if (auto *c = TryController()) {
			c->ProcessJoinRequest(peerIdRaw, userIdRaw, linkUtf8, approve, all);
		}
	});
}

void DispatchLoadForumDefaultIcons() {
	DispatchOnQtMain([] {
		if (auto *c = TryController()) c->LoadForumDefaultIcons();
	});
}

void DispatchLoadSimilarChannels(int64_t peerIdRaw) {
	DispatchOnQtMain([peerIdRaw] {
		if (auto *c = TryController()) c->LoadSimilarChannels(peerIdRaw);
	});
}

void DispatchLoadChannelStats(int64_t peerIdRaw) {
	DispatchOnQtMain([peerIdRaw] {
		if (auto *c = TryController()) c->LoadChannelStats(peerIdRaw);
	});
}

void DispatchSendWebAppData(
		int64_t botPeerIdRaw,
		std::string buttonTextUtf8,
		std::string dataUtf8) {
	DispatchOnQtMain([botPeerIdRaw, buttonTextUtf8 = std::move(buttonTextUtf8), dataUtf8 = std::move(dataUtf8)] {
		if (auto *c = TryController()) {
			c->SendWebAppData(botPeerIdRaw, buttonTextUtf8, dataUtf8);
		}
	});
}

void DispatchOpenWebAppInvoice(std::string slugUtf8) {
	DispatchOnQtMain([slugUtf8 = std::move(slugUtf8)] {
		if (auto *c = TryController()) c->OpenWebAppInvoice(slugUtf8);
	});
}

} // namespace FlutterBridge
