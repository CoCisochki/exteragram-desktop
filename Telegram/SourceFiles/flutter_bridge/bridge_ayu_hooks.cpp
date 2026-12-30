#include "flutter_bridge/bridge_controller.h"

#include <QtCore/QRegularExpression>
#include <cstring>

namespace FlutterBridge::detail {

void CoreBridgeController::SetAyuSettings(const std::string &jsonUtf8) {
	const auto doc = QJsonDocument::fromJson(
		QByteArray::fromStdString(jsonUtf8));
	if (!doc.isObject()) {
		return;
	}
	const auto o = doc.object();
	FlutterBridge::AyuSettings s;
	s.saveDeletedMessages = o.value(u"saveDeletedMessages"_q).toBool(true);
	s.saveDeletedMedia = o.value(u"saveDeletedMedia"_q).toBool(true);
	s.mediaCacheAuto = o.value(u"mediaCacheAuto"_q).toBool(true);
	s.mediaCacheAutoGroups = o.value(u"mediaCacheAutoGroups"_q).toBool(true);
	s.mediaQuotaMb = std::clamp(
		o.value(u"mediaQuotaMb"_q).toInt(2048),
		256,
		16384);
	s.saveEditHistory = o.value(u"saveEditHistory"_q).toBool(true);
	s.ghostEnabled = o.value(u"ghostEnabled"_q).toBool(false);
	s.dontReadMessages = o.value(u"dontReadMessages"_q).toBool(true);
	s.readOnSendReply = o.value(u"readOnSendReply"_q).toBool(false);
	s.dontSendTyping = o.value(u"dontSendTyping"_q).toBool(true);
	s.dontSendOnline = o.value(u"dontSendOnline"_q).toBool(true);
	s.offlineAfterSend = o.value(u"offlineAfterSend"_q).toBool(true);
	s.dontReadStories = o.value(u"dontReadStories"_q).toBool(true);
	s.dontIncrementViews = o.value(u"dontIncrementViews"_q).toBool(true);
	s.streamerMode = o.value(u"streamerMode"_q).toBool(false);
	FlutterBridge::AyuUpdateSettings(s);
	if (_session) {
		_session->updates().updateOnline(Core::App().lastNonIdleTime());
	}
}

void CoreBridgeController::GetEditHistory(int64_t peerIdRaw, int64_t msgId) {
	const auto items = FlutterBridge::AyuLoadEditHistory(
		static_cast<uint64_t>(peerIdRaw),
		msgId);
	QJsonArray arr;
	for (const auto &entry : items) {
		QJsonObject o;
		o[u"editedAt"_q] = static_cast<qint64>(entry.editedAt);
		o[u"prevText"_q] = QString::fromStdString(entry.prevText);
		o[u"prevMediaLabel"_q] = QString::fromStdString(entry.prevMediaLabel);
		arr.append(o);
	}
	QJsonObject out;
	out[u"peerId"_q] = QString::number(static_cast<qulonglong>(peerIdRaw));
	out[u"msgId"_q] = QString::number(msgId);
	out[u"entries"_q] = arr;
	PostJsonEvent("edit_history", ToUtf8Json(out));
}

void CoreBridgeController::GetAyuStats() {
	const auto st = FlutterBridge::AyuGetStats();
	QJsonObject out;
	out[u"deletedCount"_q] = static_cast<qint64>(st.deletedCount);
	out[u"editCount"_q] = static_cast<qint64>(st.editCount);
	out[u"mediaCacheMb"_q] = st.mediaCacheMb;
	PostJsonEvent("ayu_stats", ToUtf8Json(out));
}

void CoreBridgeController::ClearAyuMediaCache() {
	FlutterBridge::AyuClearMediaCache();
	GetAyuStats();
	ScheduleHistoryEmit();
}

void CoreBridgeController::AyuDbAction(const std::string &jsonUtf8) {
	const auto doc = QJsonDocument::fromJson(
		QByteArray::fromStdString(jsonUtf8));
	if (!doc.isObject()) {
		return;
	}
	const auto o = doc.object();
	const auto action = o.value(u"action"_q).toString();
	const uint64_t acctId = _session ? _session->userId().bare : 0ULL;

	const auto parsePeerId = [](const QJsonValue &v) -> uint64_t {
		if (v.isString()) {
			bool ok = false;
			const auto val = v.toString().trimmed().toULongLong(&ok);
			return ok ? val : 0ULL;
		}
		const auto n = v.toInteger(0);
		return n > 0 ? static_cast<uint64_t>(n) : 0ULL;
	};
	const auto parseFilterId = [](const QJsonValue &v) -> int64_t {
		if (v.isString()) {
			bool ok = false;
			const auto val = v.toString().trimmed().toLongLong(&ok);
			return ok ? val : 0LL;
		}
		return static_cast<int64_t>(v.toInteger(0));
	};
	const auto emitPeerOverrides = [&] {
		QJsonArray arr;
		for (const auto &ov : FlutterBridge::AyuListPeerOverrides(acctId)) {
			QJsonObject entry;
			entry[u"peerId"_q] = QString::number(
				static_cast<qulonglong>(ov.peerId));
			if (_session) {
				if (const auto peer = _session->data().peerLoaded(PeerId(ov.peerId))) {
					entry[u"peerTitle"_q] = peer->name();
				}
			}
			entry[u"hidden"_q] = ov.hidden;
			entry[u"customTitle"_q] = QString::fromStdString(ov.customTitle);
			arr.append(entry);
		}
		QJsonObject out;
		out[u"overrides"_q] = arr;
		PostJsonEvent("ayu_peer_overrides", ToUtf8Json(out));
	};

	const auto emitRegexFilters = [&] {
		QJsonArray arr;
		for (const auto &entry : FlutterBridge::AyuListRegexFilters(acctId)) {
			QJsonObject item;
			item[u"id"_q] = static_cast<qint64>(entry.id);
			item[u"peerId"_q] = QString::number(
				static_cast<qulonglong>(entry.peerId));
			item[u"pattern"_q] = QString::fromStdString(entry.pattern);
			item[u"caseInsensitive"_q] = entry.caseInsensitive;
			item[u"isShadowBanUser"_q] = entry.isShadowBanUser;
			item[u"targetUserId"_q] = QString::number(
				static_cast<qulonglong>(entry.targetUserId));
			item[u"enabled"_q] = entry.enabled;
			arr.append(item);
		}
		QJsonObject out;
		out[u"filters"_q] = arr;
		PostJsonEvent("ayu_regex_filters", ToUtf8Json(out));
	};
	const auto emitSpyLog = [&](uint64_t peerId, int32_t limit) {
		QJsonArray arr;
		for (const auto &e : FlutterBridge::AyuLoadSpyLog(acctId, peerId, limit)) {
			QJsonObject item;
			item[u"id"_q] = static_cast<qint64>(e.id);
			item[u"peerId"_q] = QString::number(static_cast<qulonglong>(e.peerId));
			item[u"peerName"_q] = QString::fromStdString(e.peerName);
			item[u"online"_q] = e.online;
			item[u"ts"_q] = static_cast<qint64>(e.ts);
			arr.append(item);
		}
		QJsonObject out;
		out[u"enabled"_q] = FlutterBridge::AyuIsSpyEnabled();
		out[u"entries"_q] = arr;
		PostJsonEvent("ayu_spy_log", ToUtf8Json(out));
	};

	if (action == u"load_settings"_q) {
		const auto s = FlutterBridge::AyuGetSettings();
		QJsonObject out;
		out[u"saveDeletedMessages"_q] = s.saveDeletedMessages;
		out[u"saveDeletedMedia"_q] = s.saveDeletedMedia;
		out[u"mediaCacheAuto"_q] = s.mediaCacheAuto;
		out[u"mediaCacheAutoGroups"_q] = s.mediaCacheAutoGroups;
		out[u"mediaQuotaMb"_q] = s.mediaQuotaMb;
		out[u"saveEditHistory"_q] = s.saveEditHistory;
		out[u"ghostEnabled"_q] = s.ghostEnabled;
		out[u"dontReadMessages"_q] = s.dontReadMessages;
		out[u"readOnSendReply"_q] = s.readOnSendReply;
		out[u"dontSendTyping"_q] = s.dontSendTyping;
		out[u"dontSendOnline"_q] = s.dontSendOnline;
		out[u"offlineAfterSend"_q] = s.offlineAfterSend;
		out[u"dontReadStories"_q] = s.dontReadStories;
		out[u"dontIncrementViews"_q] = s.dontIncrementViews;
		out[u"streamerMode"_q] = s.streamerMode;
		out[u"downloadBoostLevel"_q] = FlutterBridge::AyuDownloadBoostLevel();
		out[u"spyEnabled"_q] = FlutterBridge::AyuIsSpyEnabled();
		PostJsonEvent("ayu_settings", ToUtf8Json(out));
	} else if (action == u"vacuum"_q) {
		const bool ok = FlutterBridge::AyuVacuum();
		GetAyuStats();
		QJsonObject res;
		res[u"action"_q] = action;
		res[u"ok"_q] = ok;
		res[u"error"_q] = ok ? QString() : u"Database vacuum failed"_q;
		PostJsonEvent("ayu_db_result", ToUtf8Json(res));
	} else if (action == u"export"_q) {
		const auto path = o.value(u"path"_q).toString().trimmed();
		std::string err;
		const bool ok = FlutterBridge::AyuExportDb(path.toStdString(), &err);
		QJsonObject res;
		res[u"action"_q] = action;
		res[u"ok"_q] = ok;
		res[u"path"_q] = path;
		res[u"error"_q] = QString::fromStdString(err);
		PostJsonEvent("ayu_db_result", ToUtf8Json(res));
	} else if (action == u"clear_media_cache"_q) {
		ClearAyuMediaCache();
		QJsonObject res;
		res[u"action"_q] = action;
		res[u"ok"_q] = true;
		PostJsonEvent("ayu_db_result", ToUtf8Json(res));
	} else if (action == u"list_peer_overrides"_q) {
		emitPeerOverrides();
	} else if (action == u"set_peer_override"_q) {
		const auto peerId = parsePeerId(o.value(u"peerId"_q));
		if (peerId == 0) {
			QJsonObject res;
			res[u"action"_q] = action;
			res[u"ok"_q] = false;
			res[u"error"_q] = u"Invalid peerId"_q;
			PostJsonEvent("ayu_db_result", ToUtf8Json(res));
			return;
		}
		const bool hidden = o.value(u"hidden"_q).toBool(false);
		const auto customTitle = o.contains(u"customTitle"_q)
			? o.value(u"customTitle"_q).toString().trimmed().toStdString()
			: FlutterBridge::AyuGetPeerCustomTitle(acctId, peerId);
		FlutterBridge::AyuSetPeerOverride(
			acctId,
			peerId,
			hidden,
			customTitle);
		ScheduleDialogsEmit();
		emitPeerOverrides();
		QJsonObject res;
		res[u"action"_q] = action;
		res[u"ok"_q] = true;
		PostJsonEvent("ayu_db_result", ToUtf8Json(res));
	} else if (action == u"clear_peer_override"_q) {
		const auto peerId = parsePeerId(o.value(u"peerId"_q));
		if (peerId != 0) {
			FlutterBridge::AyuClearPeerOverride(acctId, peerId);
			ScheduleDialogsEmit();
		}
		emitPeerOverrides();
		QJsonObject res;
		res[u"action"_q] = action;
		res[u"ok"_q] = (peerId != 0);
		PostJsonEvent("ayu_db_result", ToUtf8Json(res));
	} else if (action == u"set_streamer_mode"_q) {
		const bool enabled = o.value(u"enabled"_q).toBool(false);
		FlutterBridge::AyuSetStreamerMode(enabled);
		QJsonObject res;
		res[u"action"_q] = action;
		res[u"ok"_q] = true;
		res[u"streamerMode"_q] = FlutterBridge::AyuIsStreamerMode();
		PostJsonEvent("ayu_db_result", ToUtf8Json(res));
	} else if (action == u"load_regex_filters"_q) {
		emitRegexFilters();
	} else if (action == u"add_regex_filter"_q) {
		FlutterBridge::AyuRegexFilter f;
		f.accountUserId = acctId;
		f.peerId = parsePeerId(o.value(u"peerId"_q));
		const auto patternQ = o.value(u"pattern"_q).toString();
		f.pattern = patternQ.toStdString();
		f.caseInsensitive = o.value(u"caseInsensitive"_q).toBool(true);
		f.isShadowBanUser = o.value(u"isShadowBanUser"_q).toBool(false);
		f.targetUserId = parsePeerId(o.value(u"targetUserId"_q));
		f.enabled = o.value(u"enabled"_q).toBool(true);
		if (f.isShadowBanUser) {
			if (f.targetUserId == 0) {
				QJsonObject res;
				res[u"action"_q] = action;
				res[u"ok"_q] = false;
				res[u"error"_q] = u"Invalid targetUserId"_q;
				PostJsonEvent("ayu_db_result", ToUtf8Json(res));
				return;
			}
		} else {
			if (patternQ.isEmpty()) {
				QJsonObject res;
				res[u"action"_q] = action;
				res[u"ok"_q] = false;
				res[u"error"_q] = u"Pattern cannot be empty"_q;
				PostJsonEvent("ayu_db_result", ToUtf8Json(res));
				return;
			}
			const QRegularExpression re(
				patternQ,
				f.caseInsensitive
					? QRegularExpression::CaseInsensitiveOption
					: QRegularExpression::NoPatternOption);
			if (!re.isValid()) {
				QJsonObject res;
				res[u"action"_q] = action;
				res[u"ok"_q] = false;
				res[u"error"_q] = re.errorString();
				PostJsonEvent("ayu_db_result", ToUtf8Json(res));
				return;
			}
		}
		const int64_t newId = FlutterBridge::AyuAddRegexFilter(f);
		QJsonObject res;
		res[u"action"_q] = action;
		res[u"ok"_q] = (newId > 0);
		res[u"id"_q] = static_cast<qint64>(newId);
		PostJsonEvent("ayu_db_result", ToUtf8Json(res));
		emitRegexFilters();
		ScheduleHistoryEmit();
	} else if (action == u"delete_regex_filter"_q) {
		const int64_t id = parseFilterId(o.value(u"id"_q));
		const bool ok = FlutterBridge::AyuDeleteRegexFilter(id);
		QJsonObject res;
		res[u"action"_q] = action;
		res[u"ok"_q] = ok;
		res[u"id"_q] = static_cast<qint64>(id);
		PostJsonEvent("ayu_db_result", ToUtf8Json(res));
		emitRegexFilters();
		ScheduleHistoryEmit();
	} else if (action == u"toggle_regex_filter"_q) {
		const int64_t id = parseFilterId(o.value(u"id"_q));
		const std::optional<bool> enabledOpt = o.contains(u"enabled"_q)
			? std::make_optional(o.value(u"enabled"_q).toBool())
			: std::nullopt;
		const bool ok = FlutterBridge::AyuToggleRegexFilter(id, enabledOpt);
		QJsonObject res;
		res[u"action"_q] = action;
		res[u"ok"_q] = ok;
		res[u"id"_q] = static_cast<qint64>(id);
		PostJsonEvent("ayu_db_result", ToUtf8Json(res));
		emitRegexFilters();
		ScheduleHistoryEmit();
	} else if (action == u"load_spy_log"_q) {
		const uint64_t peerId = parsePeerId(o.value(u"peerId"_q));
		const int32_t limit = o.value(u"limit"_q).toInt(200);
		emitSpyLog(peerId, limit);
	} else if (action == u"clear_spy_log"_q) {
		const uint64_t peerId = parsePeerId(o.value(u"peerId"_q));
		FlutterBridge::AyuClearSpyLog(acctId, peerId);
		QJsonObject res;
		res[u"action"_q] = action;
		res[u"ok"_q] = true;
		PostJsonEvent("ayu_db_result", ToUtf8Json(res));
		emitSpyLog(0, 200);
	} else if (action == u"set_spy_enabled"_q) {
		const bool enabled = o.value(u"enabled"_q).toBool(false);
		FlutterBridge::AyuSetSpyEnabled(enabled);
		QJsonObject res;
		res[u"action"_q] = action;
		res[u"ok"_q] = true;
		res[u"spyEnabled"_q] = enabled;
		PostJsonEvent("ayu_db_result", ToUtf8Json(res));
		emitSpyLog(0, 200);
	} else if (action == u"ayu_browse_history"_q) {
		const auto kind = o.value(u"kind"_q).toString(u"all"_q).trimmed().toLower();
		const uint64_t dialogId = parsePeerId(
			o.contains(u"dialogId"_q) ? o.value(u"dialogId"_q) : o.value(u"peerId"_q));
		const auto query = o.value(u"query"_q).toString().trimmed();
		const int limit = std::clamp(o.value(u"limit"_q).toInt(50), 1, 200);
		const int offset = std::max(0, o.value(u"offset"_q).toInt(0));
		const int64_t requestId = parseFilterId(o.value(u"requestId"_q));
		auto rows = FlutterBridge::AyuBrowseHistory(
			kind.toStdString(),
			static_cast<int64_t>(dialogId),
			query.toStdString(),
			limit + 1,
			offset);
		const bool hasMore = rows.size() > static_cast<size_t>(limit);
		if (hasMore) {
			rows.resize(static_cast<size_t>(limit));
		}
		QJsonArray items;
		for (const auto &r : rows) {
			QString peerTitle;
			const uint64_t dlgUid = static_cast<uint64_t>(r.dialogId);
			if (dlgUid != 0) {
				const auto custom = FlutterBridge::AyuGetPeerCustomTitle(acctId, dlgUid);
				if (!custom.empty()) {
					peerTitle = QString::fromStdString(custom);
				} else if (_session) {
					if (const auto peer = _session->data().peerLoaded(PeerId(dlgUid))) {
						peerTitle = peer->name();
					}
				}
			}
			QString senderName = QString::fromStdString(r.fromName);
			if (senderName.isEmpty() && r.fromId != 0 && _session) {
				if (const auto peer = _session->data().peerLoaded(
						PeerId(static_cast<uint64_t>(r.fromId)))) {
					senderName = peer->name();
				}
			}
			QJsonObject item;
			item[u"dialogId"_q] = QString::number(r.dialogId);
			item[u"messageId"_q] = QString::number(r.messageId);
			item[u"fromId"_q] = QString::number(r.fromId);
			item[u"date"_q] = static_cast<qint64>(r.date);
			item[u"eventTime"_q] = static_cast<qint64>(r.eventTime);
			item[u"kind"_q] = QString::fromStdString(r.kind);
			item[u"peerTitle"_q] = peerTitle;
			item[u"senderName"_q] = senderName;
			item[u"text"_q] = QString::fromStdString(r.text);
			item[u"mediaType"_q] = QString::fromStdString(r.mediaType);
			item[u"mediaLabel"_q] = QString::fromStdString(r.mediaLabel);
			item[u"mediaHash"_q] = QString::fromStdString(r.mediaHash);
			item[u"mimeType"_q] = QString::fromStdString(r.mimeType);
			item[u"localPath"_q] = QString::fromStdString(r.localPath);
			items.append(item);
		}
		QJsonObject out;
		out[u"requestId"_q] = static_cast<qint64>(requestId);
		out[u"kind"_q] = kind;
		out[u"dialogId"_q] = QString::number(static_cast<qulonglong>(dialogId));
		out[u"query"_q] = query;
		out[u"offset"_q] = offset;
		out[u"limit"_q] = limit;
		out[u"hasMore"_q] = hasMore;
		out[u"items"_q] = items;
		PostJsonEvent("ayu_history_page", ToUtf8Json(out));
	} else if (action == u"ayu_export_archive"_q) {
		const auto path = o.value(u"path"_q).toString().trimmed();
		const auto format = o.value(u"format"_q).toString(u"json"_q).trimmed().toLower();
		const uint64_t dialogId = parsePeerId(
			o.contains(u"dialogId"_q) ? o.value(u"dialogId"_q) : o.value(u"peerId"_q));
		int count = 0;
		std::string err;
		const bool ok = FlutterBridge::AyuExportArchive(
			path.toStdString(),
			format.toStdString(),
			static_cast<int64_t>(dialogId),
			&count,
			&err);
		QJsonObject res;
		res[u"action"_q] = action;
		res[u"ok"_q] = ok;
		res[u"count"_q] = count;
		res[u"path"_q] = path;
		res[u"format"_q] = format;
		res[u"error"_q] = QString::fromStdString(err);
		PostJsonEvent("ayu_db_result", ToUtf8Json(res));
	}
}

} // namespace FlutterBridge::detail


namespace FlutterBridge {

using detail::EncodePhotoForBridge;
using detail::EntityTypeString;
using detail::ExtensionForDoc;
using detail::ResolveDocLocalPath;
using detail::TryController;

void DispatchSetAyuSettings(std::string jsonUtf8) {
	DispatchOnQtMain([jsonUtf8 = std::move(jsonUtf8)] {
		if (auto *c = TryController()) {
			c->SetAyuSettings(jsonUtf8);
		}
	});
}

void DispatchGetEditHistory(int64_t peerIdRaw, int64_t msgId) {
	DispatchOnQtMain([peerIdRaw, msgId] {
		if (auto *c = TryController()) {
			c->GetEditHistory(peerIdRaw, msgId);
		}
	});
}

void DispatchGetAyuStats() {
	DispatchOnQtMain([] {
		if (auto *c = TryController()) {
			c->GetAyuStats();
		}
	});
}

void DispatchClearAyuMediaCache() {
	DispatchOnQtMain([] {
		if (auto *c = TryController()) {
			c->ClearAyuMediaCache();
		}
	});
}

void DispatchAyuDbAction(std::string jsonUtf8) {
	DispatchOnQtMain([jsonUtf8 = std::move(jsonUtf8)] {
		if (auto *c = TryController()) {
			c->AyuDbAction(jsonUtf8);
		}
	});
}

void AyuSnapshotDeletedItem(not_null<HistoryItem*> item) {
	if (item->isService() || item->isLocal() || !item->isRegular()) {
		return;
	}
	AyuDeletedMessage rec;
	rec.accountUserId = item->history()->session().userId().bare;
	rec.peerId = item->history()->peer->id.value;
	rec.msgId = item->id.bare;
	rec.topicId = item->topicRootId().bare;
	rec.replyToMsgId = item->replyTo().messageId.msg.bare;
	rec.groupedId = static_cast<int64_t>(item->groupId().value);
	if (const auto *fwd = item->Get<HistoryMessageForwarded>()) {
		if (fwd->originalSender) {
			rec.fwdFromName = fwd->originalSender->name().toStdString();
		} else if (fwd->originalHiddenSenderInfo) {
			rec.fwdFromName = fwd->originalHiddenSenderInfo->name.toStdString();
		}
	}
	const auto sender = item->from();
	rec.fromId = sender->id.value;
	rec.fromName = sender->name().toStdString();
	rec.fromColorIndex = static_cast<int32_t>(sender->colorIndex());
	rec.date = static_cast<int64_t>(item->date());
	rec.isOut = item->out();
	const auto &tw = item->originalText();
	rec.text = tw.text.toStdString();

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
		eObj[u"data"_q] = entity.data();
		entArr.append(eObj);
	}
	rec.entitiesJson = QJsonDocument(entArr).toJson(QJsonDocument::Compact).toStdString();
	rec.mediaType = "none";

	if (const auto *media = item->media()) {
		if (auto *photo = media->photo()) {
			rec.mediaType = "photo";
			rec.mediaLabel = "Photo";
			if (AyuShouldSaveDeletedMedia()) {
				auto view = photo->activeMediaView();
				if (!view) {
					view = photo->createMediaView();
				}
				Image *img = view ? view->image(Data::PhotoSize::Large) : nullptr;
				if (!img && view) {
					img = view->image(Data::PhotoSize::Thumbnail);
				}
				if (img) {
					const QByteArray jpg = EncodePhotoForBridge(img->original(), true);
					if (!jpg.isEmpty()) {
						rec.mediaBlobPath = AyuArchiveMediaBytes(
							static_cast<int64_t>(photo->id),
							reinterpret_cast<const uint8_t*>(jpg.constData()),
							static_cast<size_t>(jpg.size()),
							".jpg");
					}
				} else {
					const auto largeKey = photo->location(Data::PhotoSize::Large).file().cacheKey();
					const auto thumbKey = photo->location(Data::PhotoSize::Thumbnail).file().cacheKey();
					if (largeKey || thumbKey) {
						const auto weakSession = base::make_weak(&photo->owner().session());
						const auto photoId = static_cast<int64_t>(photo->id);
						const auto archiveCached = [rec, photoId](const QByteArray &bytes) {
							if (bytes.isEmpty()) {
								return false;
							}
							const char *ext = ".jpg";
							if (bytes.size() >= 8
									&& std::memcmp(bytes.constData(), "\x89PNG\r\n\x1a\n", 8) == 0) {
								ext = ".png";
							} else if (bytes.size() >= 12
									&& std::memcmp(bytes.constData(), "RIFF", 4) == 0
									&& std::memcmp(bytes.constData() + 8, "WEBP", 4) == 0) {
								ext = ".webp";
							}
							const auto path = AyuArchiveMediaBytes(
								photoId,
								reinterpret_cast<const uint8_t*>(bytes.constData()),
								static_cast<size_t>(bytes.size()),
								ext);
							if (path.empty()) {
								return false;
							}
							auto updated = rec;
							updated.mediaBlobPath = path;
							AyuRecordDeletedMessage(updated);
							return true;
						};
						if (largeKey) {
							photo->owner().cache().get(
								largeKey,
								[weakSession, thumbKey, archiveCached](QByteArray bytes) mutable {
									if (archiveCached(std::move(bytes)) || !thumbKey) {
										return;
									}
									crl::on_main(weakSession, [weakSession, thumbKey, archiveCached = std::move(archiveCached)]() mutable {
										if (!weakSession) {
											return;
										}
										weakSession->data().cache().get(
											thumbKey,
											[archiveCached = std::move(archiveCached)](QByteArray tb) mutable {
												(void)archiveCached(std::move(tb));
											});
									});
								});
						} else {
							photo->owner().cache().get(
								thumbKey,
								[archiveCached](QByteArray tb) mutable {
									(void)archiveCached(std::move(tb));
								});
						}
					}
				}
			}
		} else if (auto *doc = media->document()) {
			const auto fn = doc->filename();
			rec.mediaLabel = fn.isEmpty() ? "Media" : fn.toStdString();
			if (const auto *sticker = doc->sticker()) {
				if (sticker->isLottie()) {
					rec.mediaType = "sticker_tgs";
				} else if (sticker->isWebm()) {
					rec.mediaType = "sticker_webm";
				} else {
					rec.mediaType = "sticker_webp";
				}
			} else if (doc->isVoiceMessage()) {
				rec.mediaType = "voice";
			} else if (doc->isVideoMessage()) {
				rec.mediaType = "video_note";
			} else if (doc->isGifv()) {
				rec.mediaType = "gif";
			} else if (doc->isVideoFile()) {
				rec.mediaType = "video";
			} else {
				rec.mediaType = "document";
			}
			if (AyuShouldSaveDeletedMedia()) {
				const auto fp = ResolveDocLocalPath(doc);
				if (!fp.isEmpty()) {
					rec.mediaBlobPath = AyuArchiveMediaFile(
						static_cast<int64_t>(doc->id),
						fp.toStdString(),
						ExtensionForDoc(doc, fp));
				} else if (const auto view = doc->activeMediaView()) {
					const auto bytes = view->bytes();
					if (!bytes.isEmpty()) {
						rec.mediaBlobPath = AyuArchiveMediaBytes(
							static_cast<int64_t>(doc->id),
							reinterpret_cast<const uint8_t*>(bytes.constData()),
							static_cast<size_t>(bytes.size()),
							ExtensionForDoc(doc, doc->filename()));
					}
				}
			}
		}
	}
	AyuRecordDeletedMessage(rec);
}

void AyuSnapshotPreEdit(
		uint64_t peerId,
		int64_t msgId,
		int64_t editedAt,
		const QString &prevText,
		const QString &prevMediaLabel,
		uint64_t accountUserId) {
	AyuRecordPreEdit(
		peerId,
		msgId,
		editedAt,
		prevText.toStdString(),
		prevMediaLabel.toStdString(),
		accountUserId);
}

} // namespace FlutterBridge
