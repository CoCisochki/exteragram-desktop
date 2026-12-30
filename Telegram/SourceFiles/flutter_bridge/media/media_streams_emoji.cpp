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

void CoreBridgeController::StartMediaStream(
		const std::string &streamKey,
		int64_t peerIdRaw,
		int64_t msgId,
		int64_t docIdRaw,
		int32_t targetSizePx,
		bool loop) {
	if (!_session || streamKey.empty()) {
		return;
	}
	StopMediaStream(streamKey);
	while (_mediaStreamOrder.size() >= kMaxMediaStreams) {
		const auto evict = _mediaStreamOrder.front();
		StopMediaStream(evict);
	}

	auto entry = std::make_unique<MediaStreamEntry>();
	entry->key = streamKey;
	entry->peerId = peerIdRaw;
	entry->msgId = msgId;
	entry->docId = docIdRaw;
	entry->targetSize = std::clamp(targetSizePx, 48, 720);
	entry->loop = loop;
	entry->timer = std::make_unique<base::Timer>([this, streamKey] {
		TickMediaStream(streamKey);
	});

	DocumentData *doc = nullptr;
	Data::FileOrigin origin;
	if (peerIdRaw != 0 && msgId != 0) {
		const auto fullId = FullMsgId(
			PeerId(static_cast<uint64>(peerIdRaw)),
			MsgId(msgId));
		origin = Data::FileOrigin(fullId);
		if (auto *item = _session->data().message(fullId)) {
			if (item->media()) {
				doc = item->media()->document();
			}
		}
	}
	if (docIdRaw != 0) {
		if (auto *byId = LookupDocById(static_cast<DocumentId>(docIdRaw))) {
			doc = byId;
		}
	}
	if (doc && (peerIdRaw == 0 || !origin)) {
		origin = doc->stickerOrGifOrigin();
	}

	if (doc) {
		entry->media = doc->createMediaView();
		entry->origin = origin;
		if (doc->dimensions.width() > 0 && doc->dimensions.height() > 0) {
			entry->sourceDimensions = doc->dimensions;
		}
		if (TryCreateStreamGenerator(*entry, doc)) {
			_mediaStreamOrder.push_back(streamKey);
			_mediaStreams.emplace(streamKey, std::move(entry));
			TickMediaStream(streamKey);
			return;
		}
		// Download asset into cache / memory and await completion.
		const auto fp = ResolveDocLocalPath(doc);
		if (fp.isEmpty() && !doc->loading()) {
			const auto useDisk = (doc->size > 2LL * 1024LL * 1024LL);
			const auto dst = useDisk ? DocCachePathFor(doc) : QString();
			if (!dst.isEmpty()) {
				QDir().mkpath(QFileInfo(dst).absolutePath());
			}
			doc->save(origin, dst, LoadFromCloudOrLocal, false);
		}
		if (!doc->loading() && TryCreateStreamGenerator(*entry, doc)) {
			_mediaStreamOrder.push_back(streamKey);
			_mediaStreams.emplace(streamKey, std::move(entry));
			TickMediaStream(streamKey);
			return;
		}
		const bool hasSource = (entry->media && !entry->media->bytes().isEmpty())
			|| !ResolveDocLocalPath(doc).isEmpty();
		if (!doc->loading() && !hasSource) {
			QJsonObject err;
			err[u"streamKey"_q] = QString::fromStdString(streamKey);
			err[u"docId"_q] = QString::number(doc->id);
			err[u"error"_q] = u"Failed to load media stream"_q;
			PostJsonEvent("media_stream_error", ToUtf8Json(err));
			return;
		}
		_pendingStreamInit.insert(streamKey);
		_mediaStreamOrder.push_back(streamKey);
		_mediaStreams.emplace(streamKey, std::move(entry));
		return;
	}

	// Bundled Qt resource fallback for interactive dice animations while the
	// server dice pack finishes downloading or when offline.
	if (peerIdRaw == 0
			&& msgId == 0
			&& streamKey.rfind("dice_res:", 0) == 0) {
		QString resKey = QString::fromStdString(streamKey.substr(9));
		const auto colonIdx = resKey.indexOf(':');
		if (colonIdx >= 0) {
			resKey = resKey.left(colonIdx);
		}
		static const QSet<QString> kAllowedDiceRes = {
			u"dice_idle"_q,
			u"dice_6"_q,
			u"dart_idle"_q,
			u"bball_idle"_q,
			u"fball_idle"_q,
			u"slot_pull"_q,
			u"winners"_q,
		};
		if (kAllowedDiceRes.contains(resKey)) {
			const auto resPath = QStringLiteral(":/gui/animations/dice/%1.tgs").arg(resKey);
			QFile f(resPath);
			if (f.open(QIODevice::ReadOnly)) {
				const auto bytes = Lottie::ReadContent(f.readAll(), resPath);
				if (!bytes.isEmpty()) {
					entry->generator =
						std::make_unique<Lottie::FrameGenerator>(bytes);
					if (entry->generator) {
						_mediaStreamOrder.push_back(streamKey);
						_mediaStreams.emplace(streamKey, std::move(entry));
						TickMediaStream(streamKey);
						return;
					}
				}
			}
		}
	}

	// Fallback for deleted animated stickers / videos archived in ayu_media/.
	if (peerIdRaw != 0 && msgId > 0) {
		const auto deleted = FlutterBridge::AyuLoadDeletedInRange(
			static_cast<uint64_t>(peerIdRaw),
			msgId,
			msgId);
		if (!deleted.empty() && !deleted.front().mediaBlobPath.empty()) {
			const auto path = QString::fromStdString(
				deleted.front().mediaBlobPath);
			if (QFileInfo::exists(path)) {
				if (deleted.front().mediaType == "sticker_tgs") {
					QFile f(path);
					if (f.open(QIODevice::ReadOnly)) {
						const auto bytes = Lottie::ReadContent(
							f.readAll(),
							path);
						if (!bytes.isEmpty()) {
							entry->generator =
								std::make_unique<Lottie::FrameGenerator>(
									bytes);
						}
					}
				} else {
					entry->generator =
						std::make_unique<FFmpeg::FrameGenerator>(path);
				}
				if (entry->generator) {
					_mediaStreamOrder.push_back(streamKey);
					_mediaStreams.emplace(streamKey, std::move(entry));
					TickMediaStream(streamKey);
					return;
				}
			}
		}
	}
}

void CoreBridgeController::StopMediaStream(const std::string &streamKey) {
	_pendingStreamInit.erase(streamKey);
	if (auto it = _mediaStreams.find(streamKey); it != _mediaStreams.end()) {
		if (it->second && it->second->timer) {
			it->second->timer->cancel();
		}
		_mediaStreams.erase(it);
		ReleaseGpuTextureSlot("frame:" + streamKey);
	}
	_mediaStreamOrder.erase(
		std::remove(
			_mediaStreamOrder.begin(),
			_mediaStreamOrder.end(),
			streamKey),
		_mediaStreamOrder.end());
}

void CoreBridgeController::RequestCustomEmoji(int64_t docIdRaw, int32_t sizePx) {
	if (!_session || docIdRaw == 0) {
		return;
	}
	const auto docId = static_cast<DocumentId>(docIdRaw);
	(void)sizePx;
	const int dpr = std::max(1, style::DevicePixelRatio());
	// Always use SizeTag::Isolated with sizeOverride=0 so Flutter and Qt agree
	// on Data::FrameSizeFromTag(tag) and never inherit a smaller cached Large frame.
	const auto tag = Data::CustomEmojiManager::SizeTag::Isolated;
	const int bufPx = std::max(16 * dpr, Data::FrameSizeFromTag(tag));
	const int logicalSize = std::max(16, bufPx / dpr);
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	auto makeEmoji = [&] {
		return _session->data().customEmojiManager().create(
			docId,
			[this, alive, capturedSession, docId] {
				if (*alive && _session == capturedSession && _session) {
					PaintCustomEmoji(docId);
				}
			},
			tag,
			0);
	};
	auto it = _customEmojiEntries.find(docId);
	if (it == _customEmojiEntries.end()) {
		while (_customEmojiOrder.size() >= kMaxCustomEmojiCache) {
			const auto evict = _customEmojiOrder.front();
			_customEmojiOrder.pop_front();
			_customEmojiEntries.erase(evict);
		}
		auto entry = std::make_unique<CustomEmojiEntry>();
		entry->sizePx = logicalSize;
		entry->sizeTag = tag;
		entry->forceFirstFrame = true;
		entry->emoji = makeEmoji();
		_customEmojiOrder.push_back(docId);
		_customEmojiEntries.emplace(docId, std::move(entry));
	} else {
		_customEmojiOrder.erase(
			std::remove(_customEmojiOrder.begin(), _customEmojiOrder.end(), docId),
			_customEmojiOrder.end());
		_customEmojiOrder.push_back(docId);
		it->second->sizePx = logicalSize;
		if (it->second->sizeTag != tag || !it->second->emoji) {
			it->second->sizeTag = tag;
			it->second->forceFirstFrame = true;
			it->second->emoji = makeEmoji();
		}
	}
	PaintCustomEmoji(docId);
}

DocEntry &CoreBridgeController::TouchPickerDocEntry(
		DocumentId docId,
		not_null<DocumentData*> doc) {
	auto it = _pickerDocViews.find(docId);
	if (it == _pickerDocViews.end()) {
		while (_pickerDocOrder.size() >= kMaxPickerDocCache) {
			const auto evict = _pickerDocOrder.front();
			_pickerDocOrder.pop_front();
			_pickerDocViews.erase(evict);
			_pendingPickerDocs.erase(evict);
		}
		_pickerDocOrder.push_back(docId);
		it = _pickerDocViews.emplace(
			docId,
			DocEntry{ doc->createMediaView() }).first;
	} else {
		_pickerDocOrder.erase(
			std::remove(_pickerDocOrder.begin(), _pickerDocOrder.end(), docId),
			_pickerDocOrder.end());
		_pickerDocOrder.push_back(docId);
	}
	return it->second;
}

bool CoreBridgeController::EmitDocThumbForDoc(
		const std::string &key,
		Data::FileOrigin origin,
		not_null<DocumentData*> doc,
		DocEntry &entry) {
	const auto effectiveOrigin = origin
		? origin
		: doc->stickerOrGifOrigin();
	QByteArray outBytes;
	const auto *sticker = doc->sticker();
	if (sticker) {
		if (sticker->isStatic()) {
			entry.media->thumbnailWanted(effectiveOrigin);
			if (Image *img = entry.media->getStickerLarge()) {
				outBytes = EncodeImagePng(img->original());
			} else if (Image *thumb = entry.media->thumbnail()) {
				outBytes = EncodeImagePng(thumb->original());
			} else {
				const auto bytes = entry.media->bytes();
				const auto fp = ResolveDocLocalPath(doc);
				if (!bytes.isEmpty()) {
					QImage decoded;
					if (decoded.loadFromData(bytes)) {
						outBytes = EncodeImagePng(decoded);
					}
				} else if (!fp.isEmpty()) {
					QImage decoded(fp);
					if (!decoded.isNull()) {
						outBytes = EncodeImagePng(decoded);
					}
				} else if (!doc->loading()) {
					doc->save(effectiveOrigin, QString());
				}
			}
		} else if (sticker->isLottie()) {
			entry.media->goodThumbnailWanted();
			entry.media->thumbnailWanted(effectiveOrigin);
			const auto bytes = entry.media->bytes();
			const auto fp = ResolveDocLocalPath(doc);
			if (!bytes.isEmpty() || !fp.isEmpty()) {
				const auto frame = Lottie::ReadThumbnail(
					Lottie::ReadContent(bytes, fp));
				outBytes = EncodeImagePng(frame);
			}
			if (outBytes.isEmpty()) {
				if (Image *good = entry.media->goodThumbnail()) {
					outBytes = EncodeImagePng(good->original());
				} else if (Image *thumb = entry.media->thumbnail()) {
					outBytes = EncodeImagePng(thumb->original());
				} else if (!doc->loading()) {
					doc->save(effectiveOrigin, QString());
				}
			}
		} else {
			entry.media->goodThumbnailWanted();
			entry.media->thumbnailWanted(effectiveOrigin);
			if (Image *good = entry.media->goodThumbnail()) {
				outBytes = EncodeImagePng(good->original());
			} else if (Image *thumb = entry.media->thumbnail()) {
				outBytes = EncodeImagePng(thumb->original());
			} else {
				const auto bytes = entry.media->bytes();
				const auto fp = ResolveDocLocalPath(doc);
				if (!fp.isEmpty() || !bytes.isEmpty()) {
					std::unique_ptr<FFmpeg::FrameGenerator> gen;
					if (!fp.isEmpty()) {
						gen = std::make_unique<FFmpeg::FrameGenerator>(fp);
					} else {
						gen = std::make_unique<FFmpeg::FrameGenerator>(bytes);
					}
					if (gen) {
						auto frame = gen->renderNext(
							QImage(),
							QSize(256, 256),
							Qt::KeepAspectRatio);
						if (!frame.image.isNull()) {
							outBytes = EncodeImagePng(frame.image);
						}
					}
				} else if (!doc->loading()
						&& (!doc->hasThumbnail() || doc->thumbnailFailed())) {
					doc->save(effectiveOrigin, QString());
				}
			}
		}
	} else if (doc->isGifv() || doc->isVideoFile() || doc->isVideoMessage()) {
		entry.media->goodThumbnailWanted();
		if (Image *good = entry.media->goodThumbnail()) {
			outBytes = EncodePhotoForBridge(good->original(), false);
		} else {
			entry.media->thumbnailWanted(effectiveOrigin);
			if (Image *thumb = entry.media->thumbnail()) {
				outBytes = EncodePhotoForBridge(thumb->original(), false);
			}
		}
	} else if (doc->hasThumbnail()) {
		entry.media->thumbnailWanted(effectiveOrigin);
		if (Image *thumb = entry.media->thumbnail()) {
			outBytes = EncodePhotoForBridge(thumb->original(), false);
		}
	}
	if (!outBytes.isEmpty()) {
		PostMediaBytesEvent(
			key,
			reinterpret_cast<const uint8_t*>(outBytes.constData()),
			static_cast<size_t>(outBytes.size()));
		return true;
	}
	return false;
}

bool CoreBridgeController::TryCreateStreamGenerator(
		MediaStreamEntry &entry,
		not_null<DocumentData*> doc) {
	if (doc->dimensions.width() > 0 && doc->dimensions.height() > 0) {
		entry.sourceDimensions = doc->dimensions;
	}
	if (auto factory = Data::DocumentIconFrameGenerator(entry.media)) {
		entry.generator = factory();
		if (entry.generator) {
			return true;
		}
	}
	const auto memBytes = entry.media ? entry.media->bytes() : QByteArray();
	const auto fp = ResolveDocLocalPath(doc);
	if (const auto *sticker = doc->sticker(); sticker && sticker->isLottie()) {
		if (!memBytes.isEmpty()) {
			const auto bytes = Lottie::ReadContent(memBytes, fp);
			if (!bytes.isEmpty()) {
				entry.generator =
					std::make_unique<Lottie::FrameGenerator>(bytes);
				return true;
			}
		} else if (!fp.isEmpty()) {
			QFile f(fp);
			if (f.open(QIODevice::ReadOnly)) {
				const auto bytes = Lottie::ReadContent(f.readAll(), fp);
				if (!bytes.isEmpty()) {
					entry.generator =
						std::make_unique<Lottie::FrameGenerator>(bytes);
					return true;
				}
			}
		}
	} else if (doc->isGifv()
			|| doc->isVideoFile()
			|| doc->isVideoMessage()
			|| (doc->sticker() && doc->sticker()->isWebm())) {
		if (!fp.isEmpty()) {
			entry.generator = std::make_unique<FFmpeg::FrameGenerator>(fp);
			return true;
		} else if (!memBytes.isEmpty()) {
			entry.generator =
				std::make_unique<FFmpeg::FrameGenerator>(memBytes);
			return true;
		}
	}
	return false;
}

void CoreBridgeController::TickMediaStream(const std::string &streamKey) {
	auto it = _mediaStreams.find(streamKey);
	if (it == _mediaStreams.end() || !it->second || !it->second->generator) {
		return;
	}
	auto &entry = *it->second;
	if (entry.emittedFirstFrame && !FlutterBridge::IsHostWindowActive()) {
		if (entry.timer) {
			entry.timer->callOnce(250);
		}
		return;
	}
	const QSize targetSize = (entry.sourceDimensions.width() > 0
			&& entry.sourceDimensions.height() > 0)
		? entry.sourceDimensions
			.scaled(entry.targetSize, entry.targetSize, Qt::KeepAspectRatio)
			.expandedTo(QSize(2, 2))
		: QSize(entry.targetSize, entry.targetSize);
	auto frame = entry.generator->renderNext(
		std::move(entry.storage),
		targetSize,
		Qt::KeepAspectRatio);
	if (frame.image.isNull() && frame.last && entry.loop) {
		entry.generator->jumpToStart();
		frame = entry.generator->renderNext(
			std::move(frame.image),
			targetSize,
			Qt::KeepAspectRatio);
	}
	if (frame.image.isNull()) {
		return;
	}
	EmitRgbaFrameUnified("frame:" + streamKey, frame.image, 0, true);
	entry.emittedFirstFrame = true;
	entry.storage = std::move(frame.image);
	if (frame.last) {
		if (!entry.loop) {
			return;
		}
		entry.generator->jumpToStart();
	}
	const crl::time delay = std::clamp<crl::time>(
		(frame.duration > 0) ? frame.duration : 33,
		16,
		250);
	if (entry.timer) {
		entry.timer->callOnce(delay);
	}
}

void CoreBridgeController::ReleaseCustomEmoji(int64_t docIdRaw) {
	if (docIdRaw == 0) {
		return;
	}
	const auto docId = static_cast<DocumentId>(docIdRaw);
	_customEmojiEntries.erase(docId);
	_customEmojiOrder.erase(
		std::remove(_customEmojiOrder.begin(), _customEmojiOrder.end(), docId),
		_customEmojiOrder.end());
	_customEmojiResumeQueue.erase(
		std::remove(
			_customEmojiResumeQueue.begin(),
			_customEmojiResumeQueue.end(),
			docId),
		_customEmojiResumeQueue.end());
}

void CoreBridgeController::PaintCustomEmoji(DocumentId docId) {
	if (!_session) {
		return;
	}
	auto it = _customEmojiEntries.find(docId);
	if (it == _customEmojiEntries.end() || !it->second || !it->second->emoji) {
		return;
	}
	auto &entry = *it->second;
	if (!entry.forceFirstFrame && !FlutterBridge::IsHostWindowActive()) {
		return;
	}
	const crl::time nowMs = crl::now();
	if (!entry.forceFirstFrame
			&& entry.lastPaintMs > 0
			&& (nowMs - entry.lastPaintMs) < 16) {
		return;
	}
	const int dpr = std::max(1, style::DevicePixelRatio());
	const int rawBufPx = std::max(16 * dpr, Data::FrameSizeFromTag(entry.sizeTag));
	// Round up so actualLogical * dpr == bufPx without truncating painted output.
	const int bufPx = ((rawBufPx + dpr - 1) / dpr) * dpr;
	const int actualLogical = std::max(16, bufPx / dpr);
	if (_customEmojiScratch.width() != bufPx
			|| _customEmojiScratch.height() != bufPx
			|| _customEmojiScratch.format()
				!= QImage::Format_RGBA8888_Premultiplied) {
		_customEmojiScratch = QImage(
			bufPx,
			bufPx,
			QImage::Format_RGBA8888_Premultiplied);
	}
	_customEmojiScratch.setDevicePixelRatio(dpr);
	_customEmojiScratch.fill(Qt::transparent);
	{
		QPainter p(&_customEmojiScratch);
		p.setRenderHint(QPainter::Antialiasing);
		p.setRenderHint(QPainter::SmoothPixmapTransform);
		Ui::Text::CustomEmoji::Context ctx{
			.textColor = QColor(255, 255, 255),
			.size = QSize(actualLogical, actualLogical),
			.now = nowMs,
			.scale = 1.0,
			.position = QPoint(0, 0),
			.paused = !FlutterBridge::IsHostWindowActive(),
		};
		ctx.internal.forceFirstFrame = entry.forceFirstFrame;
		// paint() initiates async loader initialization if not yet ready().
		entry.emoji->paint(p, ctx);
	}
	if (!entry.emoji->ready()) {
		return;
	}
	bool hasVisiblePixel = false;
	for (int y = 0; y < _customEmojiScratch.height() && !hasVisiblePixel; ++y) {
		const auto *row = reinterpret_cast<const uint32_t*>(
			_customEmojiScratch.constScanLine(y));
		for (int x = 0; x < _customEmojiScratch.width(); ++x) {
			if ((row[x] & 0xFF000000u) != 0) {
				hasVisiblePixel = true;
				break;
			}
		}
	}
	if (!hasVisiblePixel) {
		return;
	}
	entry.forceFirstFrame = false;
	entry.lastPaintMs = nowMs;
	bool colored = false;
	if (auto *doc = _session->data().document(docId).get();
			doc && !doc->isNull()) {
		colored = doc->emojiUsesTextColor();
	}
	// Pass by copy (not move) so EmitRgbaFrameUnified returns refcount to 1
	// and the backing buffer stays reusable across frames.
	EmitRgbaFrameUnified(
		"cemoji_frame:"
			+ std::to_string(static_cast<uint64>(docId))
			+ (colored ? ":1" : ":0"),
		_customEmojiScratch,
		0,
		false);
}

void CoreBridgeController::DrainCustomEmojiResumeQueue() {
	if (!_session || !FlutterBridge::IsHostWindowActive()) {
		_customEmojiResumeQueue.clear();
		return;
	}
	constexpr size_t kMaxRepaintsPerTick = 16;
	size_t painted = 0;
	while (!_customEmojiResumeQueue.empty() && painted < kMaxRepaintsPerTick) {
		const auto docId = _customEmojiResumeQueue.front();
		_customEmojiResumeQueue.pop_front();
		if (_customEmojiEntries.find(docId) == _customEmojiEntries.end()) {
			continue;
		}
		PaintCustomEmoji(docId);
		++painted;
	}
	if (!_customEmojiResumeQueue.empty()) {
		if (!_customEmojiResumeTimer) {
			_customEmojiResumeTimer = std::make_unique<base::Timer>([this] {
				DrainCustomEmojiResumeQueue();
			});
		}
		_customEmojiResumeTimer->callOnce(16);
	}
}

void CoreBridgeController::ResumeCustomEmojis() {
	if (!_session || !FlutterBridge::IsHostWindowActive()) {
		return;
	}
	_customEmojiResumeQueue = _customEmojiOrder;
	if (_customEmojiResumeTimer) {
		_customEmojiResumeTimer->cancel();
	}
	DrainCustomEmojiResumeQueue();
}

} // namespace FlutterBridge::detail
