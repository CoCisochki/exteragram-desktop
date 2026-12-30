#include "flutter_bridge/bridge_controller.h"
#include "flutter_bridge/bridge_common.h"
#include "flutter_bridge/bridge_frame_push.h"
#include "flutter_bridge/media/media_internal.h"
#include "chat_helpers/stickers_list_widget.h"
#include "data/data_emoji_statuses.h"
#include "data/stickers/data_custom_emoji.h"
#include "storage/localimageloader.h"
#include "ui/controls/tabbed_search.h"

#include <QtCore/QSet>

namespace FlutterBridge::detail {

namespace {

void ExtractWebDocInfo(
		const MTPWebDocument &wd,
		QString &urlOut,
		int &wOut,
		int &hOut,
		int &durationOut) {
	const auto parseAttrs = [&](const MTPVector<MTPDocumentAttribute> &attrs) {
		for (const auto &attr : attrs.v) {
			attr.match([&](const MTPDdocumentAttributeImageSize &sz) {
				if (wOut == 0) {
					wOut = sz.vw().v;
					hOut = sz.vh().v;
				}
			}, [&](const MTPDdocumentAttributeVideo &vid) {
				if (wOut == 0) {
					wOut = vid.vw().v;
					hOut = vid.vh().v;
				}
				if (durationOut == 0) {
					durationOut = static_cast<int>(vid.vduration().v);
				}
			}, [](const auto &) {});
		}
	};
	wd.match([&](const MTPDwebDocument &d) {
		if (urlOut.isEmpty()) {
			urlOut = qs(d.vurl());
		}
		parseAttrs(d.vattributes());
	}, [&](const MTPDwebDocumentNoProxy &d) {
		if (urlOut.isEmpty()) {
			urlOut = qs(d.vurl());
		}
		parseAttrs(d.vattributes());
	});
}

} // namespace

void CoreBridgeController::SearchGifs(
		const std::string &queryUtf8,
		const std::string &offsetUtf8,
		int64_t peerIdRaw) {
	if (!_session) {
		return;
	}
	const auto q = QString::fromStdString(queryUtf8).trimmed();
	const auto offset = QString::fromStdString(offsetUtf8);
	if (q.isEmpty()) {
		if (_gifSearchReqId) {
			_session->api().request(base::take(_gifSearchReqId)).cancel();
		}
		QJsonObject out;
		out[u"query"_q] = QString();
		out[u"queryId"_q] = QString();
		out[u"nextOffset"_q] = QString();
		out[u"results"_q] = QJsonArray();
		PostJsonEvent("gif_search_results", ToUtf8Json(out));
		return;
	}
	const auto targetPeerId = (peerIdRaw != 0)
		? PeerId(static_cast<uint64>(peerIdRaw))
		: _activePeerId;
	if (!_gifBotUser) {
		_pendingGifQuery = q;
		_pendingGifOffset = offset;
		_pendingGifPeerId = targetPeerId;
		if (_gifSearchReqId) {
			return;
		}
		auto username = _session->serverConfig().gifSearchUsername;
		if (username.isEmpty()) {
			username = u"gif"_q;
		}
		const auto alive = _aliveToken;
		auto *capturedSession = _session;
		_gifSearchReqId = _session->api().request(MTPcontacts_ResolveUsername(
			MTP_flags(0),
			MTP_string(username),
			MTP_string()
		)).done([this, alive, capturedSession](
				const MTPcontacts_ResolvedPeer &result) {
			if (!*alive || _session != capturedSession || !_session) {
				return;
			}
			_gifSearchReqId = 0;
			const auto &data = result.data();
			_session->data().processUsers(data.vusers());
			_session->data().processChats(data.vchats());
			if (const auto peer = _session->data().peerLoaded(
					peerFromMTP(data.vpeer()))) {
				if (const auto user = peer->asUser()) {
					_gifBotUser = user;
				}
			}
			if (_gifBotUser && !_pendingGifQuery.isEmpty()) {
				const auto pq = base::take(_pendingGifQuery);
				const auto po = base::take(_pendingGifOffset);
				const auto pp = base::take(_pendingGifPeerId);
				SearchGifs(
					pq.toStdString(),
					po.toStdString(),
					static_cast<int64_t>(pp.value));
			}
		}).fail([this, alive, capturedSession] {
			if (*alive && _session == capturedSession) {
				_gifSearchReqId = 0;
				const auto pq = base::take(_pendingGifQuery);
				_pendingGifOffset.clear();
				_pendingGifPeerId = PeerId();
				QJsonObject out;
				out[u"query"_q] = pq;
				out[u"queryId"_q] = QString();
				out[u"nextOffset"_q] = QString();
				out[u"results"_q] = QJsonArray();
				PostJsonEvent("gif_search_results", ToUtf8Json(out));
			}
		}).send();
		return;
	}
	if (_gifSearchReqId) {
		_session->api().request(base::take(_gifSearchReqId)).cancel();
	}
	auto *targetPeer = targetPeerId
		? _session->data().peerLoaded(targetPeerId)
		: nullptr;
	const auto inputPeer = PeerInputValid(targetPeer)
		? targetPeer->input()
		: MTP_inputPeerEmpty();
	if (!PeerInputValid(_gifBotUser)) {
		QJsonObject out;
		out[u"query"_q] = q;
		out[u"queryId"_q] = QString();
		out[u"nextOffset"_q] = QString();
		out[u"results"_q] = QJsonArray();
		PostJsonEvent("gif_search_results", ToUtf8Json(out));
		return;
	}
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	_gifSearchReqId = _session->api().request(MTPmessages_GetInlineBotResults(
		MTP_flags(0),
		_gifBotUser->inputUser(),
		inputPeer,
		MTPInputGeoPoint(),
		MTP_string(q),
		MTP_string(offset)
	)).done([this, alive, capturedSession, q](
			const MTPmessages_BotResults &result) {
		if (!*alive || _session != capturedSession || !_session) {
			return;
		}
		_gifSearchReqId = 0;
		QJsonArray items;
		QString queryIdStr;
		QString nextOffsetStr;
		if (result.type() == mtpc_messages_botResults) {
			const auto &d = result.c_messages_botResults();
			_session->data().processUsers(d.vusers());
			queryIdStr = QString::number(d.vquery_id().v);
			nextOffsetStr = qs(d.vnext_offset().value_or_empty());
			for (const auto &res : d.vresults().v) {
				res.match([&](const MTPDbotInlineMediaResult &mediaRes) {
					if (const auto docOpt = mediaRes.vdocument()) {
						const auto doc = _session->data().processDocument(
							*docOpt);
						if (!doc->isNull()) {
							RegisterDoc(doc);
							QJsonObject o;
							o[u"id"_q] = qs(mediaRes.vid());
							o[u"queryId"_q] = queryIdStr;
							o[u"docId"_q] = QString::number(doc->id);
							o[u"w"_q] = doc->dimensions.width();
							o[u"h"_q] = doc->dimensions.height();
							o[u"mimeType"_q] = doc->mimeString();
							items.append(o);
						}
					}
				}, [&](const auto &) {});
			}
		}
		QJsonObject out;
		out[u"query"_q] = q;
		out[u"queryId"_q] = queryIdStr;
		out[u"nextOffset"_q] = nextOffsetStr;
		out[u"results"_q] = items;
		PostJsonEvent("gif_search_results", ToUtf8Json(out));
	}).fail([this, alive, capturedSession, q] {
		if (!*alive || _session != capturedSession) {
			return;
		}
		_gifSearchReqId = 0;
		QJsonObject out;
		out[u"query"_q] = q;
		out[u"queryId"_q] = QString();
		out[u"nextOffset"_q] = QString();
		out[u"results"_q] = QJsonArray();
		PostJsonEvent("gif_search_results", ToUtf8Json(out));
	}).send();
}

void CoreBridgeController::SendInlineGif(
		int64_t peerIdRaw,
		const std::string &queryIdUtf8,
		const std::string &resultIdUtf8,
		int64_t replyToMsgId) {
	if (!_session || peerIdRaw == 0 || queryIdUtf8.empty() || resultIdUtf8.empty()) {
		return;
	}
	bool ok = false;
	const auto queryId = QString::fromStdString(queryIdUtf8).toLongLong(&ok);
	if (!ok || queryId == 0) {
		return;
	}
	const auto peerId = PeerId(static_cast<uint64>(peerIdRaw));
	const auto history = _session->data().history(peerId);
	auto *peer = history->peer.get();
	if (!PeerInputValid(peer)) {
		EmitMediaError("send_inline_gif", "Invalid chat peer");
		return;
	}
	using SendFlag = MTPmessages_SendInlineBotResult::Flag;
	auto flags = MTPmessages_SendInlineBotResult::Flags(SendFlag::f_hide_via);
	FullReplyTo replyTo;
	const auto topicRoot = (peerId == _activePeerId)
		? _activeTopicRootId
		: MsgId(0);
	if (replyToMsgId > 0 || topicRoot > 0) {
		flags |= SendFlag::f_reply_to;
		replyTo.messageId = FullMsgId(
			peerId,
			replyToMsgId > 0 ? MsgId(replyToMsgId) : topicRoot);
		replyTo.topicRootId = topicRoot;
	}
	if (Core::App().settings().sendSilentByDefault()) {
		flags |= SendFlag::f_silent;
	}
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	_session->api().request(MTPmessages_SendInlineBotResult(
		MTP_flags(flags),
		peer->input(),
		Data::ReplyToForMTP(history, replyTo),
		MTP_long(base::RandomValue<uint64>()),
		MTP_long(queryId),
		MTP_string(QString::fromStdString(resultIdUtf8)),
		MTP_int(0),
		MTP_inputPeerEmpty(),
		MTPInputQuickReplyShortcut(),
		MTP_long(0)
	)).done([this, alive, capturedSession](const MTPUpdates &result) {
		if (*alive && _session == capturedSession && _session) {
			_session->api().applyUpdates(result);
			ScheduleHistoryEmit();
		}
	}).send();
}

void CoreBridgeController::EmitInlineBotEmpty(
		uint64_t peerIdRaw,
		const QString &botUsername,
		const QString &error) {
	QJsonObject out;
	out[u"peerId"_q] = QString::number(static_cast<qulonglong>(peerIdRaw));
	out[u"botId"_q] = u"0"_q;
	out[u"botUsername"_q] = botUsername;
	out[u"queryId"_q] = u"0"_q;
	out[u"nextOffset"_q] = QString();
	out[u"isGallery"_q] = false;
	out[u"switchPmText"_q] = QString();
	out[u"switchPmParam"_q] = QString();
	out[u"results"_q] = QJsonArray();
	if (!error.isEmpty()) {
		out[u"error"_q] = error;
	}
	PostJsonEvent("inline_bot_results", ToUtf8Json(out));
}

void CoreBridgeController::QueryInlineBot(
		uint64_t peerIdRaw,
		const std::string &botUsername,
		const std::string &query,
		const std::string &offset) {
	if (!_session) {
		return;
	}
	auto cleanUsername = QString::fromStdString(botUsername).trimmed();
	while (cleanUsername.startsWith(QLatin1Char('@'))) {
		cleanUsername.remove(0, 1);
	}
	if (cleanUsername.isEmpty()) {
		EmitInlineBotEmpty(peerIdRaw, QString());
		return;
	}
	if (_inlineBotReqId) {
		_session->api().request(base::take(_inlineBotReqId)).cancel();
	}
	if (auto *peer = _session->data().peerByUsername(cleanUsername)) {
		if (auto *botUser = peer->asUser(); botUser && botUser->isBot()) {
			SendInlineBotQuery(peerIdRaw, botUser, cleanUsername, query, offset);
			return;
		}
		EmitInlineBotEmpty(peerIdRaw, cleanUsername, u"Not a bot"_q);
		return;
	}
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	_inlineBotReqId = _session->api().request(MTPcontacts_ResolveUsername(
		MTP_flags(0),
		MTP_string(cleanUsername),
		MTP_string()
	)).done([this, alive, capturedSession, peerIdRaw, cleanUsername, query, offset](
			const MTPcontacts_ResolvedPeer &result) {
		if (!*alive || _session != capturedSession || !_session) {
			return;
		}
		_inlineBotReqId = 0;
		const auto &data = result.data();
		_session->data().processUsers(data.vusers());
		_session->data().processChats(data.vchats());
		auto *peer = _session->data().peerLoaded(peerFromMTP(data.vpeer()));
		auto *botUser = peer ? peer->asUser() : nullptr;
		if (!botUser || !botUser->isBot()) {
			EmitInlineBotEmpty(peerIdRaw, cleanUsername, u"Bot not found"_q);
			return;
		}
		SendInlineBotQuery(peerIdRaw, botUser, cleanUsername, query, offset);
	}).fail([this, alive, capturedSession, peerIdRaw, cleanUsername](
			const MTP::Error &error) {
		if (!*alive || _session != capturedSession) {
			return;
		}
		_inlineBotReqId = 0;
		EmitInlineBotEmpty(peerIdRaw, cleanUsername, error.type());
	}).send();
}

void CoreBridgeController::SendInlineBotQuery(
		uint64_t peerIdRaw,
		not_null<UserData*> botUser,
		const QString &botUsername,
		const std::string &query,
		const std::string &offset) {
	if (!_session) {
		return;
	}
	if (_inlineBotReqId) {
		_session->api().request(base::take(_inlineBotReqId)).cancel();
	}
	auto *targetPeer = (peerIdRaw != 0)
		? _session->data().peerLoaded(PeerId(peerIdRaw))
		: nullptr;
	const auto inputPeer = PeerInputValid(targetPeer)
		? targetPeer->input()
		: MTP_inputPeerEmpty();
	const auto q = QString::fromStdString(query);
	const auto off = QString::fromStdString(offset);
	if (!PeerInputValid(botUser.get())) {
		EmitInlineBotEmpty(peerIdRaw, botUsername, u"INVALID_BOT_INPUT"_q);
		return;
	}
	const auto botIdRaw = static_cast<uint64_t>(botUser->id.value);
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	_inlineBotReqId = _session->api().request(MTPmessages_GetInlineBotResults(
		MTP_flags(0),
		botUser->inputUser(),
		inputPeer,
		MTPInputGeoPoint(),
		MTP_string(q),
		MTP_string(off)
	)).done([this, alive, capturedSession, peerIdRaw, botIdRaw, botUsername, q](
			const MTPmessages_BotResults &result) {
		if (!*alive || _session != capturedSession || !_session) {
			return;
		}
		_inlineBotReqId = 0;
		_inlineBotResults.clear();

		QJsonArray resultsArr;
		uint64 queryId = 0;
		QString nextOffset;
		bool isGallery = false;
		QString switchPmText;
		QString switchPmParam;

		if (result.type() == mtpc_messages_botResults) {
			const auto &d = result.c_messages_botResults();
			_session->data().processUsers(d.vusers());
			queryId = d.vquery_id().v;
			nextOffset = qs(d.vnext_offset().value_or_empty());
			isGallery = d.is_gallery();
			if (const auto switchPm = d.vswitch_pm()) {
				switchPmText = qs(switchPm->data().vtext());
				switchPmParam = qs(switchPm->data().vstart_param());
			}
			for (const auto &res : d.vresults().v) {
				auto parsed = InlineBots::Result::Create(_session, queryId, res);
				QString id;
				QString type;
				QString title;
				QString description;
				QString url;
				QString thumbUrl;
				QString sendText;
				int width = 0;
				int height = 0;
				int duration = 0;

				res.match([&](const MTPDbotInlineResult &r) {
					id = qs(r.vid());
					type = qs(r.vtype());
					title = r.vtitle() ? qs(*r.vtitle()) : QString();
					description = r.vdescription()
						? qs(*r.vdescription())
						: QString();
					url = r.vurl() ? qs(*r.vurl()) : QString();
					if (const auto thumb = r.vthumb()) {
						ExtractWebDocInfo(*thumb, thumbUrl, width, height, duration);
					}
					if (const auto content = r.vcontent()) {
						ExtractWebDocInfo(*content, thumbUrl, width, height, duration);
					}
					r.vsend_message().match([&](const MTPDbotInlineMessageText &m) {
						sendText = qs(m.vmessage());
					}, [&](const MTPDbotInlineMessageMediaAuto &m) {
						sendText = qs(m.vmessage());
					}, [&](const MTPDbotInlineMessageMediaWebPage &m) {
						sendText = qs(m.vmessage());
					}, [&](const auto &) {});
				}, [&](const MTPDbotInlineMediaResult &r) {
					id = qs(r.vid());
					type = qs(r.vtype());
					title = r.vtitle() ? qs(*r.vtitle()) : QString();
					description = r.vdescription()
						? qs(*r.vdescription())
						: QString();
					if (const auto pOpt = r.vphoto()) {
						const auto photo = _session->data().processPhoto(*pOpt);
						if (!photo->isNull()) {
							width = photo->width();
							height = photo->height();
						}
					}
					r.vsend_message().match([&](const MTPDbotInlineMessageText &m) {
						sendText = qs(m.vmessage());
					}, [&](const MTPDbotInlineMessageMediaAuto &m) {
						sendText = qs(m.vmessage());
					}, [&](const MTPDbotInlineMessageMediaWebPage &m) {
						sendText = qs(m.vmessage());
					}, [&](const auto &) {});
				});

				DocumentData *doc = parsed ? parsed->document() : nullptr;
				if (parsed) {
					if (title.isEmpty()) {
						title = parsed->getLayoutTitle();
					}
					if (description.isEmpty()) {
						description = parsed->getLayoutDescription();
					}
					if (url.isEmpty()) {
						url = parsed->contentUrl();
					}
					_inlineBotResults.push_back(std::move(parsed));
				}
				if (doc && !doc->isNull()) {
					RegisterDoc(doc);
					auto &entry = TouchPickerDocEntry(doc->id, doc);
					if (!EmitDocThumbForDoc(
							"docid:" + std::to_string(static_cast<uint64>(doc->id)),
							Data::FileOrigin(),
							doc,
							entry)) {
						_pendingPickerDocs.insert(doc->id);
					}
					if (width == 0 && doc->dimensions.width() > 0) {
						width = doc->dimensions.width();
						height = doc->dimensions.height();
					}
					if (duration == 0 && doc->duration() > 0) {
						duration = static_cast<int>(doc->duration() / 1000);
					}
				}

				QJsonObject itemObj;
				itemObj[u"id"_q] = id;
				itemObj[u"type"_q] = type;
				itemObj[u"title"_q] = title;
				itemObj[u"description"_q] = description;
				itemObj[u"url"_q] = url;
				itemObj[u"thumbUrl"_q] = thumbUrl;
				itemObj[u"sendText"_q] = sendText;
				itemObj[u"docId"_q] = doc
					? QString::number(doc->id)
					: u"0"_q;
				itemObj[u"width"_q] = width;
				itemObj[u"height"_q] = height;
				itemObj[u"duration"_q] = duration;
				resultsArr.append(itemObj);
			}
		}

		QJsonObject out;
		out[u"peerId"_q] = QString::number(static_cast<qulonglong>(peerIdRaw));
		out[u"botId"_q] = QString::number(static_cast<qulonglong>(botIdRaw));
		out[u"botUsername"_q] = botUsername;
		out[u"queryId"_q] = QString::number(static_cast<qulonglong>(queryId));
		out[u"query"_q] = q;
		out[u"nextOffset"_q] = nextOffset;
		out[u"isGallery"_q] = isGallery;
		out[u"switchPmText"_q] = switchPmText;
		out[u"switchPmParam"_q] = switchPmParam;
		out[u"results"_q] = resultsArr;
		PostJsonEvent("inline_bot_results", ToUtf8Json(out));
	}).fail([this, alive, capturedSession, peerIdRaw, botUsername](
			const MTP::Error &error) {
		if (!*alive || _session != capturedSession) {
			return;
		}
		_inlineBotReqId = 0;
		EmitInlineBotEmpty(peerIdRaw, botUsername, error.type());
	}).send();
}

void CoreBridgeController::SendInlineResult(
		uint64_t peerIdRaw,
		uint64_t botIdRaw,
		uint64_t queryIdRaw,
		const std::string &resultId,
		int64_t replyToMsgId,
		int64_t topicRootId) {
	Q_UNUSED(botIdRaw);
	if (!_session || peerIdRaw == 0 || queryIdRaw == 0 || resultId.empty()) {
		return;
	}
	const auto peerId = PeerId(peerIdRaw);
	const auto history = _session->data().history(peerId);
	auto *peer = history->peer.get();
	if (!PeerInputValid(peer)) {
		EmitMediaError("send_inline_result", "Invalid chat peer");
		return;
	}
	using SendFlag = MTPmessages_SendInlineBotResult::Flag;
	auto flags = MTPmessages_SendInlineBotResult::Flags(0);
	FullReplyTo replyTo;
	const auto effectiveTopic = (topicRootId != 0)
		? MsgId(topicRootId)
		: ((peerId == _activePeerId) ? _activeTopicRootId : MsgId(0));
	if (replyToMsgId != 0 || effectiveTopic != 0) {
		flags |= SendFlag::f_reply_to;
		replyTo.messageId = FullMsgId(
			peerId,
			(replyToMsgId != 0) ? MsgId(replyToMsgId) : effectiveTopic);
		replyTo.topicRootId = effectiveTopic;
	}
	if (Core::App().settings().sendSilentByDefault()) {
		flags |= SendFlag::f_silent;
	}
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	_session->api().request(MTPmessages_SendInlineBotResult(
		MTP_flags(flags),
		peer->input(),
		Data::ReplyToForMTP(history, replyTo),
		MTP_long(base::RandomValue<uint64>()),
		MTP_long(static_cast<int64>(queryIdRaw)),
		MTP_string(QString::fromStdString(resultId)),
		MTP_int(0),
		MTP_inputPeerEmpty(),
		MTPInputQuickReplyShortcut(),
		MTP_long(0)
	)).done([this, alive, capturedSession](const MTPUpdates &result) {
		if (*alive && _session == capturedSession && _session) {
			_session->api().applyUpdates(result);
			ScheduleHistoryEmit();
		}
	}).send();
}

void CoreBridgeController::EmitSavedGifs() {
	if (!_session) {
		return;
	}
	const auto &gifs = _session->data().stickers().savedGifs();
	QJsonArray arr;
	int count = 0;
	for (const auto *doc : gifs) {
		if (!doc || count >= 80) {
			break;
		}
		RegisterDoc(const_cast<DocumentData*>(doc));
		QJsonObject o;
		o[u"docId"_q] = QString::number(doc->id);
		o[u"w"_q] = doc->dimensions.width();
		o[u"h"_q] = doc->dimensions.height();
		o[u"mimeType"_q] = doc->mimeString();
		arr.append(o);
		count++;
	}
	QJsonObject out;
	out[u"gifs"_q] = arr;
	PostJsonEvent("saved_gifs", ToUtf8Json(out));
}

} // namespace FlutterBridge::detail
