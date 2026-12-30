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

void CoreBridgeController::LoadSharedMedia(
		int64_t peerIdRaw,
		const std::string &mediaKindUtf8,
		int64_t offsetId) {
	if (!_session || peerIdRaw == 0) {
		return;
	}
	auto *peer = _session->data().peerLoaded(
		PeerId(static_cast<uint64>(peerIdRaw)));
	if (!peer) {
		return;
	}
	const auto mediaType = ParseSharedMediaKind(mediaKindUtf8);
	// Immediate seed from currently loaded history slice so UI populates before server roundtrip.
	if (offsetId == 0
			&& _activeHistory
			&& _activePeerId == peer->id
			&& _activeTopicRootId == 0) {
		QJsonArray localArr;
		for (auto it = _lastSliceIds.rbegin(); it != _lastSliceIds.rend(); ++it) {
			if (auto *item = _session->data().message(*it)) {
				if (item->sharedMediaTypes().test(mediaType)) {
					localArr.append(SerializeMessage(item, peer->id));
				}
			}
		}
		if (!localArr.isEmpty()) {
			QJsonObject localOut;
			localOut[u"peerId"_q] = QString::number(static_cast<qulonglong>(peerIdRaw));
			localOut[u"kind"_q] = QString::fromStdString(mediaKindUtf8);
			localOut[u"fullCount"_q] = localArr.size();
			localOut[u"messages"_q] = localArr;
			PostJsonEvent("shared_media", ToUtf8Json(localOut));
		}
	}
	const auto filter = Api::PrepareSearchFilter(mediaType);
	if (filter.type() == mtpc_inputMessagesFilterEmpty || !PeerInputValid(peer)) {
		return;
	}
	const auto mtpOffsetId = int(std::clamp(
		offsetId,
		int64_t(0),
		int64_t(0x3FFFFFFF)));
	auto req = MTPmessages_Search(
		MTP_flags(0),
		peer->input(),
		MTP_string(),
		MTP_inputPeerEmpty(),
		MTPInputPeer(),
		MTPVector<MTPReaction>(),
		MTP_int(0),
		filter,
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
		[this, alive, capturedSession, peerId, peerIdRaw, mediaKindUtf8, mediaType, offsetId](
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
			out[u"kind"_q] = QString::fromStdString(mediaKindUtf8);
			out[u"fullCount"_q] = parsed.fullCount;
			out[u"messages"_q] = arr;
			PostJsonEvent("shared_media", ToUtf8Json(out));
		}).fail([this, alive, capturedSession, peerIdRaw, mediaKindUtf8](
				const MTP::Error &error) {
			if (!*alive || _session != capturedSession || !_session) {
				return;
			}
			QJsonObject out;
			out[u"peerId"_q] = QString::number(static_cast<qulonglong>(peerIdRaw));
			out[u"kind"_q] = QString::fromStdString(mediaKindUtf8);
			out[u"fullCount"_q] = 0;
			out[u"messages"_q] = QJsonArray();
			out[u"error"_q] = error.type();
			PostJsonEvent("shared_media", ToUtf8Json(out));
		}).send();
}

void CoreBridgeController::RequestAvatar(int64_t peerIdRaw, int32_t sizePx) {
	if (!_session || peerIdRaw == 0) {
		return;
	}
	const auto raw = static_cast<uint64>(peerIdRaw);
	auto *peer = _session->data().peerLoaded(PeerId(raw));
	if (!peer) {
		return;
	}
	const auto clampedSize = std::clamp<int>(sizePx, 24, 256);
	if (!peer->hasUserpic()) {
		_avatarViews.erase(raw);
		_pendingAvatars.erase(raw);
		QJsonObject cleared;
		cleared[u"peerId"_q] = QString::number(raw);
		PostJsonEvent("avatar_cleared", ToUtf8Json(cleared));
		return;
	}
	auto &entry = TouchAvatarEntry(raw, peer);
	peer->loadUserpic();
	if (Ui::PeerUserpicLoading(entry.view)) {
		_pendingAvatars[raw] = clampedSize;
		return;
	}
	const auto image = PeerData::GenerateUserpicImage(
		peer,
		entry.view,
		clampedSize);
	const auto png = EncodeImagePng(image);
	if (!png.isEmpty()) {
		PostMediaBytesEvent(
			"avatar:" + std::to_string(raw),
			reinterpret_cast<const uint8_t*>(png.constData()),
			static_cast<size_t>(png.size()));
	}
}

void CoreBridgeController::LoadStickers() {
	if (!_session) {
		return;
	}
	_pickerPreloaded = true;
	_session->api().updateStickers();
	_session->api().updateCustomEmoji();
	_session->api().updateSavedGifs();
	EmitStickerSets();
	EmitCustomEmojiSets();
	EmitSavedGifs();

	auto trending = _session->appConfig().get<std::vector<QString>>(
		u"gif_search_emojies"_q,
		{});
	if (trending.empty()) {
		trending = {
			u"👍"_q,
			u"😘"_q,
			u"😍"_q,
			u"😡"_q,
			u"🥳"_q,
			u"😂"_q,
			u"😮"_q,
			u"🙄"_q,
			u"😎"_q,
			u"👎"_q,
		};
	}
	QJsonArray arr;
	for (const auto &e : trending) {
		if (!e.trimmed().isEmpty()) {
			arr.append(e.trimmed());
		}
	}
	QJsonObject out;
	out[u"emojis"_q] = arr;
	PostJsonEvent("gif_trending_emojis", ToUtf8Json(out));
}

void CoreBridgeController::RequestDocThumb(int64_t docIdRaw) {
	if (!_session || docIdRaw == 0) {
		return;
	}
	const auto docId = static_cast<DocumentId>(docIdRaw);
	auto *doc = LookupDocById(docId);
	if (!doc) {
		return;
	}
	auto &entry = TouchPickerDocEntry(docId, doc);
	if (EmitDocThumbForDoc(
			"docid:" + std::to_string(static_cast<uint64>(docId)),
			Data::FileOrigin(),
			doc,
			entry)) {
		return;
	}
	_pendingPickerDocs.insert(docId);
}

void CoreBridgeController::SendSticker(
		int64_t peerIdRaw,
		int64_t docIdRaw,
		int64_t replyToMsgId) {
	SendExistingDoc(peerIdRaw, docIdRaw, replyToMsgId);
}

void CoreBridgeController::SendGif(
		int64_t peerIdRaw,
		int64_t docIdRaw,
		int64_t replyToMsgId) {
	SendExistingDoc(peerIdRaw, docIdRaw, replyToMsgId);
}

void CoreBridgeController::SendDice(
		int64_t peerIdRaw,
		const std::string &emojiUtf8,
		int64_t replyToMsgId) {
	if (!_session || peerIdRaw == 0) {
		return;
	}
	const auto emoji = QString::fromStdString(emojiUtf8).trimmed();
	if (emoji.isEmpty()) {
		return;
	}
	const auto peerId = PeerId(static_cast<uint64>(peerIdRaw));
	const auto history = _session->data().history(peerId);
	Api::SendAction action(history);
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
	message.textWithTags = { emoji, {} };
	Api::SendDice(message);
}

void CoreBridgeController::VoiceRecordStart(int64_t peerIdRaw) {
	if (!_session) {
		return;
	}
	const auto cap = Media::Capture::instance();
	if (!cap->available()) {
		cap->check();
	}
	if (!cap->available()) {
		QJsonObject o;
		o[u"recording"_q] = false;
		o[u"level"_q] = 0.0;
		o[u"durationMs"_q] = 0;
		o[u"error"_q] = u"Microphone unavailable"_q;
		PostJsonEvent("voice_record_level", ToUtf8Json(o));
		return;
	}
	_captureLifetime.destroy();
	if (cap->started()) {
		cap->stop();
	}
	_captureStartMs = crl::now();
	_captureLastEmitMs = 0;

	if (peerIdRaw != 0
			&& !FlutterBridge::AyuShouldSuppressTyping()) {
		if (auto *history = _session->data().historyLoaded(
				PeerId(static_cast<uint64>(peerIdRaw)))) {
			_session->sendProgressManager().update(
				history,
				Api::SendProgressType::RecordVoice);
		}
	}

	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	cap->updated(
	) | rpl::on_next_error([this, alive, capturedSession](const Media::Capture::Update &upd) {
		if (!*alive || _session != capturedSession || !_session) {
			return;
		}
		const auto now = crl::now();
		if (now - _captureLastEmitMs < 80 && !upd.finished) {
			return;
		}
		_captureLastEmitMs = now;
		QJsonObject o;
		o[u"recording"_q] = !upd.finished;
		o[u"level"_q] = std::clamp(
			static_cast<double>(upd.level) / 32768.0,
			0.0,
			1.0);
		o[u"durationMs"_q] = static_cast<qint64>(
			std::max<crl::time>(0, now - _captureStartMs));
		PostJsonEvent("voice_record_level", ToUtf8Json(o));
	}, [this, alive, capturedSession](const Media::Capture::Error &) {
		if (!*alive || _session != capturedSession || !_session) {
			return;
		}
		QJsonObject o;
		o[u"recording"_q] = false;
		o[u"level"_q] = 0.0;
		o[u"durationMs"_q] = 0;
		o[u"error"_q] = u"Microphone capture failed"_q;
		PostJsonEvent("voice_record_level", ToUtf8Json(o));
	}, _captureLifetime);

	cap->start();
}

void CoreBridgeController::VoiceRecordStop(
		int64_t peerIdRaw,
		int64_t replyToMsgId,
		bool sendNow) {
	const auto cap = Media::Capture::instance();
	if (!sendNow || !_session || peerIdRaw == 0) {
		_captureLifetime.destroy();
		if (cap->started()) {
			cap->stop();
		}
		QJsonObject o;
		o[u"recording"_q] = false;
		o[u"level"_q] = 0.0;
		o[u"durationMs"_q] = 0;
		PostJsonEvent("voice_record_level", ToUtf8Json(o));
		return;
	}
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	cap->stop([this, alive, capturedSession, peerIdRaw, replyToMsgId](
			Media::Capture::Result &&result) {
		_captureLifetime.destroy();
		QJsonObject o;
		o[u"recording"_q] = false;
		o[u"level"_q] = 0.0;
		o[u"durationMs"_q] = 0;
		PostJsonEvent("voice_record_level", ToUtf8Json(o));

		if (!*alive || _session != capturedSession || !_session) {
			return;
		}
		if (result.bytes.isEmpty() || result.duration < 300) {
			return;
		}
		const auto peerId = PeerId(static_cast<uint64>(peerIdRaw));
		const auto history = _session->data().history(peerId);
		Api::SendAction action(history);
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
		_session->api().sendVoiceMessage(
			std::move(result.bytes),
			std::move(result.waveform),
			result.duration,
			false,
			nullptr,
			std::move(action));
	});
}

void CoreBridgeController::RequestPhoto(int64_t peerIdRaw, int64_t msgId, bool fullSize) {
	if (!_session || peerIdRaw == 0 || msgId == 0) {
		return;
	}
	const auto fullId = FullMsgId(
		PeerId(static_cast<uint64>(peerIdRaw)),
		MsgId(msgId));
	auto *item = _session->data().message(fullId);
	auto *photo = item ? ResolveItemPhoto(item) : nullptr;
	if (!item || !photo) {
		const auto deleted = FlutterBridge::AyuLoadDeletedInRange(
			static_cast<uint64_t>(peerIdRaw),
			msgId,
			msgId);
		if (!deleted.empty() && !deleted.front().mediaBlobPath.empty()) {
			QFile f(QString::fromStdString(deleted.front().mediaBlobPath));
			if (f.open(QIODevice::ReadOnly)) {
				const QByteArray bytes = f.readAll();
				if (!bytes.isEmpty()) {
					const auto key = "photo:"
						+ std::to_string(static_cast<uint64>(peerIdRaw))
						+ ":"
						+ std::to_string(msgId);
					PostMediaBytesEvent(
						key,
						reinterpret_cast<const uint8_t*>(bytes.constData()),
						static_cast<size_t>(bytes.size()));
				}
			}
		}
		return;
	}
	auto &entry = TouchPhotoEntry(fullId, photo);
	if (fullSize) {
		entry.fullRequested = true;
		entry.media->wanted(Data::PhotoSize::Large, fullId);
		Image *img = entry.media->image(Data::PhotoSize::Large);
		const bool isLarge = (img != nullptr);
		if (!img) {
			img = entry.media->image(Data::PhotoSize::Thumbnail);
			if (!img) {
				img = entry.media->image(Data::PhotoSize::Small);
			}
			if (!img) {
				img = entry.media->thumbnailInline();
			}
			_pendingPhotos[fullId] = true;
		}
		if (img) {
			const auto jpg = EncodePhotoForBridge(img->original(), true);
			if (!jpg.isEmpty()) {
				const auto key = std::string(isLarge ? "photo_full:" : "photo:")
					+ std::to_string(static_cast<uint64>(peerIdRaw))
					+ ":"
					+ std::to_string(msgId);
				PostMediaBytesEvent(
					key,
					reinterpret_cast<const uint8_t*>(jpg.constData()),
					static_cast<size_t>(jpg.size()));
			}
		}
		return;
	}

	// Fast path for chat bubble thumbnails: reuse Large if cached, otherwise
	// serve Thumbnail/Small/inline immediately as a placeholder and upgrade to
	// Large in the background (matching tdesktop's photo upgrade path).
	const auto suffix = std::to_string(static_cast<uint64>(peerIdRaw))
		+ ":"
		+ std::to_string(msgId);
	const auto key = "photo:" + suffix;
	const auto fullKey = "photo_full:" + suffix;
	if (Image *img = entry.media->image(Data::PhotoSize::Large)) {
		const auto jpg = EncodePhotoForBridge(img->original(), false);
		if (!jpg.isEmpty()) {
			PostMediaBytesEvent(
				fullKey,
				reinterpret_cast<const uint8_t*>(jpg.constData()),
				static_cast<size_t>(jpg.size()));
		}
		return;
	}
	Image *placeholder = entry.media->image(Data::PhotoSize::Thumbnail);
	if (!placeholder) {
		placeholder = entry.media->image(Data::PhotoSize::Small);
	}
	if (!placeholder) {
		placeholder = entry.media->thumbnailInline();
	}
	if (placeholder) {
		const auto jpg = EncodePhotoForBridge(placeholder->original(), false);
		if (!jpg.isEmpty()) {
			PostMediaBytesEvent(
				key,
				reinterpret_cast<const uint8_t*>(jpg.constData()),
				static_cast<size_t>(jpg.size()));
		}
	}
	const bool canLoadLarge = photo->hasExact(Data::PhotoSize::Large)
		&& !photo->failed(Data::PhotoSize::Large)
		&& !photo->cancelled();
	if (canLoadLarge) {
		entry.media->wanted(Data::PhotoSize::Large, fullId);
		if (Image *img = entry.media->image(Data::PhotoSize::Large)) {
			const auto jpg = EncodePhotoForBridge(img->original(), false);
			if (!jpg.isEmpty()) {
				PostMediaBytesEvent(
					fullKey,
					reinterpret_cast<const uint8_t*>(jpg.constData()),
					static_cast<size_t>(jpg.size()));
			}
			return;
		}
		if (photo->loading(Data::PhotoSize::Large)) {
			_pendingPhotos.try_emplace(fullId, false);
			return;
		}
	}
	if (!entry.media->image(Data::PhotoSize::Thumbnail)) {
		entry.media->wanted(Data::PhotoSize::Thumbnail, fullId);
		if (!entry.media->image(Data::PhotoSize::Small)) {
			entry.media->wanted(Data::PhotoSize::Small, fullId);
		}
		_pendingPhotos.try_emplace(fullId, false);
	}
}

void CoreBridgeController::SendExistingDoc(
		int64_t peerIdRaw,
		int64_t docIdRaw,
		int64_t replyToMsgId) {
	if (!_session || peerIdRaw == 0 || docIdRaw == 0) {
		return;
	}
	auto doc = _session->data().document(static_cast<DocumentId>(docIdRaw));
	if (doc->isNull()) {
		return;
	}
	const auto peerId = PeerId(static_cast<uint64>(peerIdRaw));
	const auto history = _session->data().history(peerId);
	Api::SendAction action(history);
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
	Api::SendExistingDocument(Api::MessageToSend(action), doc);
}

} // namespace FlutterBridge::detail

namespace FlutterBridge {

using detail::TryController;

void DispatchRequestAvatar(int64_t peerIdRaw, int32_t sizePx) {
	DispatchOnQtMain([peerIdRaw, sizePx] {
		if (auto *c = TryController()) {
			c->RequestAvatar(peerIdRaw, sizePx);
		}
	});
}

void DispatchRequestPhoto(int64_t peerIdRaw, int64_t msgId, bool fullSize) {
	DispatchOnQtMain([peerIdRaw, msgId, fullSize] {
		if (auto *c = TryController()) {
			c->RequestPhoto(peerIdRaw, msgId, fullSize);
		}
	});
}

void DispatchSendFile(
		int64_t peerIdRaw,
		std::string pathUtf8,
		std::string captionUtf8,
		bool asPhoto,
		int64_t replyToMsgId) {
	DispatchOnQtMain([peerIdRaw,
			pathUtf8 = std::move(pathUtf8),
			captionUtf8 = std::move(captionUtf8),
			asPhoto,
			replyToMsgId] {
		if (auto *c = TryController()) {
			c->SendFile(peerIdRaw, pathUtf8, captionUtf8, asPhoto, replyToMsgId);
		}
	});
}

void DispatchRequestSticker(int64_t peerIdRaw, int64_t msgId) {
	DispatchOnQtMain([peerIdRaw, msgId] {
		if (auto *c = TryController()) {
			c->RequestSticker(peerIdRaw, msgId);
		}
	});
}

void DispatchDownloadMedia(int64_t peerIdRaw, int64_t msgId) {
	DispatchOnQtMain([peerIdRaw, msgId] {
		if (auto *c = TryController()) {
			c->DownloadMedia(peerIdRaw, msgId);
		}
	});
}

void DispatchSaveMediaToDownloads(int64_t peerIdRaw, int64_t msgId) {
	DispatchOnQtMain([peerIdRaw, msgId] {
		if (auto *c = TryController()) {
			c->SaveMediaToDownloads(peerIdRaw, msgId);
		}
	});
}

void DispatchVoicePlayPause(int64_t peerIdRaw, int64_t msgId) {
	DispatchOnQtMain([peerIdRaw, msgId] {
		if (auto *c = TryController()) {
			c->VoicePlayPause(peerIdRaw, msgId);
		}
	});
}

void DispatchVoiceSeek(int64_t peerIdRaw, int64_t msgId, double progress01) {
	DispatchOnQtMain([peerIdRaw, msgId, progress01] {
		if (auto *c = TryController()) {
			c->VoiceSeek(peerIdRaw, msgId, progress01);
		}
	});
}

void DispatchLoadSharedMedia(
		int64_t peerIdRaw,
		std::string mediaKindUtf8,
		int64_t offsetId) {
	DispatchOnQtMain([peerIdRaw,
			mediaKindUtf8 = std::move(mediaKindUtf8),
			offsetId] {
		if (auto *c = TryController()) {
			c->LoadSharedMedia(peerIdRaw, mediaKindUtf8, offsetId);
		}
	});
}

void DispatchLoadStickers() {
	DispatchOnQtMain([] {
		if (auto *c = TryController()) {
			c->LoadStickers();
		}
	});
}

void DispatchRequestDocThumb(int64_t docId) {
	DispatchOnQtMain([docId] {
		if (auto *c = TryController()) {
			c->RequestDocThumb(docId);
		}
	});
}

void DispatchSendSticker(int64_t peerIdRaw, int64_t docId, int64_t replyToMsgId) {
	DispatchOnQtMain([peerIdRaw, docId, replyToMsgId] {
		if (auto *c = TryController()) {
			c->SendSticker(peerIdRaw, docId, replyToMsgId);
		}
	});
}

void DispatchSendGif(int64_t peerIdRaw, int64_t docId, int64_t replyToMsgId) {
	DispatchOnQtMain([peerIdRaw, docId, replyToMsgId] {
		if (auto *c = TryController()) {
			c->SendGif(peerIdRaw, docId, replyToMsgId);
		}
	});
}

void DispatchSendDice(
		int64_t peerIdRaw,
		std::string emojiUtf8,
		int64_t replyToMsgId) {
	DispatchOnQtMain([peerIdRaw, emojiUtf8 = std::move(emojiUtf8), replyToMsgId] {
		if (auto *c = TryController()) {
			c->SendDice(peerIdRaw, emojiUtf8, replyToMsgId);
		}
	});
}

void DispatchStartMediaStream(
		std::string streamKeyUtf8,
		int64_t peerIdRaw,
		int64_t msgId,
		int64_t docId,
		int32_t targetSizePx,
		bool loop) {
	DispatchOnQtMain([streamKeyUtf8 = std::move(streamKeyUtf8),
			peerIdRaw,
			msgId,
			docId,
			targetSizePx,
			loop] {
		if (auto *c = TryController()) {
			c->StartMediaStream(
				streamKeyUtf8,
				peerIdRaw,
				msgId,
				docId,
				targetSizePx,
				loop);
		}
	});
}

void DispatchStopMediaStream(std::string streamKeyUtf8) {
	DispatchOnQtMain([streamKeyUtf8 = std::move(streamKeyUtf8)] {
		if (auto *c = TryController()) {
			c->StopMediaStream(streamKeyUtf8);
		}
	});
}

void DispatchRequestCustomEmoji(int64_t docId, int32_t sizePx) {
	DispatchOnQtMain([docId, sizePx] {
		if (auto *c = TryController()) {
			c->RequestCustomEmoji(docId, sizePx);
		}
	});
}

void DispatchSearchGifs(
		std::string queryUtf8,
		std::string offsetUtf8,
		int64_t peerIdRaw) {
	DispatchOnQtMain([queryUtf8 = std::move(queryUtf8),
			offsetUtf8 = std::move(offsetUtf8),
			peerIdRaw] {
		if (auto *c = TryController()) {
			c->SearchGifs(queryUtf8, offsetUtf8, peerIdRaw);
		}
	});
}

void DispatchSendInlineGif(
		int64_t peerIdRaw,
		std::string queryIdUtf8,
		std::string resultIdUtf8,
		int64_t replyToMsgId) {
	DispatchOnQtMain([peerIdRaw,
			queryIdUtf8 = std::move(queryIdUtf8),
			resultIdUtf8 = std::move(resultIdUtf8),
			replyToMsgId] {
		if (auto *c = TryController()) {
			c->SendInlineGif(peerIdRaw, queryIdUtf8, resultIdUtf8, replyToMsgId);
		}
	});
}

void DispatchSendAlbum(
		int64_t peerIdRaw,
		std::string pathsJsonUtf8,
		std::string captionUtf8,
		bool asPhoto,
		int64_t replyToMsgId) {
	DispatchOnQtMain([peerIdRaw,
			pathsJsonUtf8 = std::move(pathsJsonUtf8),
			captionUtf8 = std::move(captionUtf8),
			asPhoto,
			replyToMsgId] {
		if (auto *c = TryController()) {
			c->SendAlbum(
				peerIdRaw,
				pathsJsonUtf8,
				captionUtf8,
				asPhoto,
				replyToMsgId);
		}
	});
}

void DispatchVoiceRecordStart(int64_t peerIdRaw) {
	DispatchOnQtMain([peerIdRaw] {
		if (auto *c = TryController()) {
			c->VoiceRecordStart(peerIdRaw);
		}
	});
}

void DispatchVoiceRecordStop(
		int64_t peerIdRaw,
		int64_t replyToMsgId,
		bool sendNow) {
	DispatchOnQtMain([peerIdRaw, replyToMsgId, sendNow] {
		if (auto *c = TryController()) {
			c->VoiceRecordStop(peerIdRaw, replyToMsgId, sendNow);
		}
	});
}

void DispatchResumeCustomEmojis() {
	DispatchOnQtMain([] {
		if (auto *c = TryController()) {
			c->ResumeCustomEmojis();
		}
	});
}

void DispatchVideoViewerOpen(
		uint64_t peerIdRaw,
		int64_t msgId,
		uint64_t docIdRaw) {
	DispatchOnQtMain([peerIdRaw, msgId, docIdRaw] {
		if (auto *c = TryController()) {
			c->VideoViewerOpen(peerIdRaw, msgId, docIdRaw);
		}
	});
}

void DispatchVideoViewerControl(std::string actionUtf8, double value) {
	DispatchOnQtMain([actionUtf8 = std::move(actionUtf8), value] {
		if (auto *c = TryController()) {
			c->VideoViewerControl(actionUtf8, value);
		}
	});
}

void DispatchPlayerSetSpeed(double speed) {
	DispatchOnQtMain([speed] {
		if (auto *c = TryController()) {
			c->PlayerSetSpeed(speed);
		}
	});
}

void DispatchPlayerNextPrev(int32_t delta) {
	DispatchOnQtMain([delta] {
		if (auto *c = TryController()) {
			c->PlayerNextPrev(delta);
		}
	});
}

void DispatchTranscribeVoice(uint64_t peerIdRaw, int64_t msgId) {
	DispatchOnQtMain([peerIdRaw, msgId] {
		if (auto *c = TryController()) {
			c->TranscribeVoice(peerIdRaw, msgId);
		}
	});
}

void DispatchQueryInlineBot(
		uint64_t peerIdRaw,
		std::string botUsernameUtf8,
		std::string queryUtf8,
		std::string offsetUtf8) {
	DispatchOnQtMain([peerIdRaw,
			botUsernameUtf8 = std::move(botUsernameUtf8),
			queryUtf8 = std::move(queryUtf8),
			offsetUtf8 = std::move(offsetUtf8)] {
		if (auto *c = TryController()) {
			c->QueryInlineBot(
				peerIdRaw,
				botUsernameUtf8,
				queryUtf8,
				offsetUtf8);
		}
	});
}

void DispatchSendInlineResult(
		uint64_t peerIdRaw,
		uint64_t botIdRaw,
		uint64_t queryIdRaw,
		std::string resultIdUtf8,
		int64_t replyToMsgId,
		int64_t topicRootId) {
	DispatchOnQtMain([peerIdRaw,
			botIdRaw,
			queryIdRaw,
			resultIdUtf8 = std::move(resultIdUtf8),
			replyToMsgId,
			topicRootId] {
		if (auto *c = TryController()) {
			c->SendInlineResult(
				peerIdRaw,
				botIdRaw,
				queryIdRaw,
				resultIdUtf8,
				replyToMsgId,
				topicRootId);
		}
	});
}

void DispatchLoadStickerSetPreview(
		uint64_t setId,
		uint64_t accessHash,
		std::string shortNameUtf8) {
	DispatchOnQtMain([setId, accessHash, shortNameUtf8 = std::move(shortNameUtf8)] {
		if (auto *c = TryController()) {
			c->LoadStickerSetPreview(setId, accessHash, shortNameUtf8);
		}
	});
}

void DispatchToggleStickerSetInstalled(
		uint64_t setId,
		uint64_t accessHash,
		bool install) {
	DispatchOnQtMain([setId, accessHash, install] {
		if (auto *c = TryController()) {
			c->ToggleStickerSetInstalled(setId, accessHash, install);
		}
	});
}

void DispatchSearchStickerSets(std::string queryUtf8) {
	DispatchOnQtMain([queryUtf8 = std::move(queryUtf8)] {
		if (auto *c = TryController()) {
			c->SearchStickerSets(queryUtf8);
		}
	});
}

void DispatchToggleFavedSticker(uint64_t docId, bool fave) {
	DispatchOnQtMain([docId, fave] {
		if (auto *c = TryController()) {
			c->ToggleFavedSticker(docId, fave);
		}
	});
}

void DispatchSaveMediaBatch(
		uint64_t peerIdRaw,
		std::string msgIdsCsvUtf8,
		std::string destDirUtf8) {
	DispatchOnQtMain([peerIdRaw,
			msgIdsCsvUtf8 = std::move(msgIdsCsvUtf8),
			destDirUtf8 = std::move(destDirUtf8)] {
		if (auto *c = TryController()) {
			c->SaveMediaBatch(peerIdRaw, msgIdsCsvUtf8, destDirUtf8);
		}
	});
}

int64_t ActiveTopicRootIdRaw() {
	const auto *c = detail::TryController();
	return c ? c->activeTopicRootIdRaw() : 0;
}

} // namespace FlutterBridge
