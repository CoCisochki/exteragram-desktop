#include "flutter_bridge/bridge_controller.h"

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
				if (const auto view = photo->activeMediaView()) {
					Image *img = view->image(Data::PhotoSize::Large);
					if (!img) {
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
		const QString &prevMediaLabel) {
	AyuRecordPreEdit(
		peerId,
		msgId,
		editedAt,
		prevText.toStdString(),
		prevMediaLabel.toStdString());
}

} // namespace FlutterBridge
