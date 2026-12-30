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

std::set<FullMsgId> gEmittedPhotoThumbPlaceholder;
std::deque<FullMsgId> gEmittedPhotoThumbPlaceholderOrder;
constexpr size_t kMaxEmittedPhotoThumbPlaceholders = 512;

void EraseEmittedPhotoThumbPlaceholder(FullMsgId fullId) {
	if (gEmittedPhotoThumbPlaceholder.erase(fullId) > 0) {
		gEmittedPhotoThumbPlaceholderOrder.erase(
			std::remove(
				gEmittedPhotoThumbPlaceholderOrder.begin(),
				gEmittedPhotoThumbPlaceholderOrder.end(),
				fullId),
			gEmittedPhotoThumbPlaceholderOrder.end());
	}
}

void RecordEmittedPhotoThumbPlaceholder(FullMsgId fullId) {
	if (gEmittedPhotoThumbPlaceholder.contains(fullId)) {
		gEmittedPhotoThumbPlaceholderOrder.erase(
			std::remove(
				gEmittedPhotoThumbPlaceholderOrder.begin(),
				gEmittedPhotoThumbPlaceholderOrder.end(),
				fullId),
			gEmittedPhotoThumbPlaceholderOrder.end());
		gEmittedPhotoThumbPlaceholderOrder.push_back(fullId);
		return;
	}
	while (gEmittedPhotoThumbPlaceholderOrder.size()
			>= kMaxEmittedPhotoThumbPlaceholders) {
		const auto evict = gEmittedPhotoThumbPlaceholderOrder.front();
		gEmittedPhotoThumbPlaceholderOrder.pop_front();
		gEmittedPhotoThumbPlaceholder.erase(evict);
	}
	gEmittedPhotoThumbPlaceholderOrder.push_back(fullId);
	gEmittedPhotoThumbPlaceholder.insert(fullId);
}

} // namespace

void ResetEmittedPhotoThumbPlaceholders() {
	gEmittedPhotoThumbPlaceholder.clear();
	gEmittedPhotoThumbPlaceholderOrder.clear();
}

PhotoData *ResolveItemPhoto(not_null<HistoryItem*> item) {
	const auto *media = item->media();
	if (!media) {
		return nullptr;
	}
	if (auto *photo = media->photo()) {
		return photo;
	}
	if (const auto *wp = media->webpage()) {
		return wp->photo;
	}
	return nullptr;
}

AvatarEntry &CoreBridgeController::TouchAvatarEntry(uint64 rawId, not_null<PeerData*> peer) {
	auto it = _avatarViews.find(rawId);
	if (it == _avatarViews.end()) {
		while (_avatarOrder.size() >= kMaxAvatarCache) {
			const auto evict = _avatarOrder.front();
			_avatarOrder.pop_front();
			_avatarViews.erase(evict);
		}
		_avatarOrder.push_back(rawId);
		it = _avatarViews.emplace(
			rawId,
			AvatarEntry{ peer->createUserpicView() }).first;
	} else {
		_avatarOrder.erase(
			std::remove(_avatarOrder.begin(), _avatarOrder.end(), rawId),
			_avatarOrder.end());
		_avatarOrder.push_back(rawId);
	}
	return it->second;
}

PhotoEntry &CoreBridgeController::TouchPhotoEntry(FullMsgId fullId, not_null<PhotoData*> photo) {
	auto it = _photoViews.find(fullId);
	if (it == _photoViews.end()) {
		while (_photoOrder.size() >= kMaxPhotoCache) {
			const auto evict = _photoOrder.front();
			_photoOrder.pop_front();
			_photoViews.erase(evict);
			_pendingPhotos.erase(evict);
			EraseEmittedPhotoThumbPlaceholder(evict);
		}
		_photoOrder.push_back(fullId);
		it = _photoViews.emplace(
			fullId,
			PhotoEntry{ photo->createMediaView(), false }).first;
	} else {
		_photoOrder.erase(
			std::remove(_photoOrder.begin(), _photoOrder.end(), fullId),
			_photoOrder.end());
		_photoOrder.push_back(fullId);
	}
	return it->second;
}

DocEntry &CoreBridgeController::TouchDocEntry(FullMsgId fullId, not_null<DocumentData*> doc) {
	auto it = _docViews.find(fullId);
	if (it == _docViews.end()) {
		while (_docOrder.size() >= kMaxDocCache) {
			const auto evict = _docOrder.front();
			_docOrder.pop_front();
			_docViews.erase(evict);
			_pendingDocs.erase(evict);
		}
		_docOrder.push_back(fullId);
		it = _docViews.emplace(
			fullId,
			DocEntry{ doc->createMediaView() }).first;
	} else {
		_docOrder.erase(
			std::remove(_docOrder.begin(), _docOrder.end(), fullId),
			_docOrder.end());
		_docOrder.push_back(fullId);
	}
	return it->second;
}

bool CoreBridgeController::EmitDocThumbnail(
		FullMsgId fullId,
		not_null<DocumentData*> doc,
		DocEntry &entry,
		bool enqueueIfMissing) {
	const auto key = "doc:"
		+ std::to_string(fullId.peer.value)
		+ ":"
		+ std::to_string(fullId.msg.bare);
	if (EmitDocThumbForDoc(key, Data::FileOrigin(fullId), doc, entry)) {
		return true;
	}
	if (enqueueIfMissing) {
		_pendingDocs.insert(fullId);
	}
	return false;
}

void CoreBridgeController::FlushPendingMedia() {
	if (!_session) {
		return;
	}
	constexpr int kMaxAvatarsPerFlush = 10;
	constexpr int kMaxDocThumbsPerFlush = 8;
	constexpr int kMaxPhotosPerFlush = 6;
	bool anyMadeProgress = false;

	if (!_pendingAvatars.empty()) {
		std::vector<std::pair<uint64, int32_t>> snapshot(
			_pendingAvatars.begin(),
			_pendingAvatars.end());
		_pendingAvatars.clear();
		int avatarsProcessed = 0;
		for (size_t i = 0; i < snapshot.size(); ++i) {
			const auto raw = snapshot[i].first;
			const auto sizePx = snapshot[i].second;
			if (avatarsProcessed >= kMaxAvatarsPerFlush) {
				_pendingAvatars[raw] = sizePx;
				continue;
			}
			auto *peer = _session->data().peerLoaded(PeerId(raw));
			if (!peer || !peer->hasUserpic()) {
				_avatarViews.erase(raw);
				continue;
			}
			RequestAvatar(static_cast<int64_t>(raw), sizePx);
			if (_pendingAvatars.find(raw) == _pendingAvatars.end()) {
				anyMadeProgress = true;
				avatarsProcessed++;
			}
		}
	}
	if (!_pendingPhotos.empty()) {
		int photosProcessed = 0;
		std::vector<std::pair<FullMsgId, bool>> unready;
		while (!_pendingPhotos.empty()) {
			auto qIt = _pendingPhotos.begin();
			const FullMsgId fullId = qIt->first;
			const bool fullSize = qIt->second;
			if (photosProcessed >= kMaxPhotosPerFlush) {
				break;
			}
			_pendingPhotos.erase(qIt);
			auto *item = _session->data().message(fullId);
			auto *photo = item ? ResolveItemPhoto(item) : nullptr;
			if (!item || !photo || photo->isNull() || photo->cancelled()) {
				EraseEmittedPhotoThumbPlaceholder(fullId);
				_pendingSavePhotos.erase(fullId);
				_autoCachePending.erase(fullId);
				continue;
			}
			auto it = _photoViews.find(fullId);
			if (it == _photoViews.end()) {
				EraseEmittedPhotoThumbPlaceholder(fullId);
				continue;
			}
			const bool needArchive = _autoCachePending.contains(fullId);
			const bool needSave = _pendingSavePhotos.contains(fullId);
			const bool wantLarge = fullSize
				|| it->second.fullRequested
				|| needArchive
				|| needSave;
			const bool canLoadLarge = photo->hasExact(Data::PhotoSize::Large)
				&& !photo->failed(Data::PhotoSize::Large)
				&& !photo->cancelled();
			const bool waitingForLarge = !wantLarge
				&& canLoadLarge
				&& photo->loading(Data::PhotoSize::Large);
			Image *img = it->second.media->image(Data::PhotoSize::Large);
			const bool isLarge = (img != nullptr);
			bool isThumbPlaceholder = false;
			if (!img && !wantLarge) {
				if (!waitingForLarge) {
					img = it->second.media->image(Data::PhotoSize::Thumbnail);
					if (!img && !photo->loading()) {
						img = it->second.media->image(Data::PhotoSize::Small);
					}
				} else if (!gEmittedPhotoThumbPlaceholder.contains(fullId)) {
					if (Image *thumb = it->second.media->image(Data::PhotoSize::Thumbnail)) {
						img = thumb;
						isThumbPlaceholder = true;
						RecordEmittedPhotoThumbPlaceholder(fullId);
					}
				}
			}
			if (img) {
				if (!isThumbPlaceholder) {
					EraseEmittedPhotoThumbPlaceholder(fullId);
					_autoCachePending.erase(fullId);
				}
				const QByteArray fullJpg = (!isThumbPlaceholder && (needArchive || fullSize))
					? EncodePhotoForBridge(img->original(), true)
					: QByteArray();
				if (!isThumbPlaceholder && needArchive && !fullJpg.isEmpty()) {
					FlutterBridge::AyuArchiveMediaBytes(
						static_cast<int64_t>(photo->id),
						reinterpret_cast<const uint8_t*>(fullJpg.constData()),
						static_cast<size_t>(fullJpg.size()),
						".jpg");
				}
				if (!isThumbPlaceholder && _pendingSavePhotos.erase(fullId) > 0) {
					SaveMediaToDownloads(
						static_cast<int64_t>(fullId.peer.value),
						fullId.msg.bare);
				}
				const QByteArray jpg = (!isThumbPlaceholder && fullSize)
					? fullJpg
					: EncodePhotoForBridge(img->original(), false);
				if (!jpg.isEmpty()) {
					const auto key = std::string(isLarge ? "photo_full:" : "photo:")
						+ std::to_string(fullId.peer.value)
						+ ":"
						+ std::to_string(fullId.msg.bare);
					PostMediaBytesEvent(
						key,
						reinterpret_cast<const uint8_t*>(jpg.constData()),
						static_cast<size_t>(jpg.size()));
				}
				anyMadeProgress = true;
				photosProcessed++;
				if (isThumbPlaceholder) {
					unready.emplace_back(fullId, fullSize);
				}
			} else if (wantLarge && photo->failed(Data::PhotoSize::Large)) {
				_pendingSavePhotos.erase(fullId);
				_autoCachePending.erase(fullId);
				EraseEmittedPhotoThumbPlaceholder(fullId);
			} else if (wantLarge
					|| waitingForLarge
					|| photo->loading(Data::PhotoSize::Thumbnail)
					|| photo->loading(Data::PhotoSize::Small)) {
				unready.emplace_back(fullId, fullSize);
			} else {
				EraseEmittedPhotoThumbPlaceholder(fullId);
			}
		}
		for (const auto &[fullId, fullSize] : unready) {
			_pendingPhotos[fullId] = fullSize;
		}
	}
	if (!_pendingDocs.empty()) {
		int docsProcessed = 0;
		std::vector<FullMsgId> unready;
		while (!_pendingDocs.empty() && docsProcessed < kMaxDocThumbsPerFlush) {
			auto qIt = _pendingDocs.begin();
			const FullMsgId fullId = *qIt;
			_pendingDocs.erase(qIt);
			auto *item = _session->data().message(fullId);
			if (!item || !item->media() || !item->media()->document()) {
				continue;
			}
			auto *doc = item->media()->document();
			if (doc->isNull()
					|| (!doc->sticker()
						&& !doc->hasThumbnail()
						&& !doc->isGifv()
						&& !doc->isVideoFile()
						&& !doc->isVideoMessage())
					|| ((doc->thumbnailFailed() || doc->cancelled())
						&& !doc->loading())) {
				continue;
			}
			auto it = _docViews.find(fullId);
			if (it == _docViews.end()) {
				continue;
			}
			if (EmitDocThumbnail(
					fullId,
					doc,
					it->second,
					false)) {
				anyMadeProgress = true;
				docsProcessed++;
			} else {
				unready.push_back(fullId);
			}
		}
		for (const auto &fullId : unready) {
			_pendingDocs.insert(fullId);
		}
	}
	if (!_pendingStoryMedia.empty()) {
		int storyProcessed = 0;
		std::vector<std::pair<std::string, FullStoryId>> unready;
		while (!_pendingStoryMedia.empty()
				&& storyProcessed < kMaxPhotosPerFlush) {
			auto qIt = _pendingStoryMedia.begin();
			const std::string key = qIt->first;
			const FullStoryId fullId = qIt->second;
			_pendingStoryMedia.erase(qIt);
			const auto looked = _session->data().stories().lookup(fullId);
			if (!looked) {
				continue;
			}
			const auto story = *looked;
			if (story->photo()) {
				auto it = _storyPhotoViews.find(key);
				if (it == _storyPhotoViews.end() || !it->second) {
					continue;
				}
				const auto *img = it->second->image(Data::PhotoSize::Large)
					? it->second->image(Data::PhotoSize::Large)
					: it->second->image(Data::PhotoSize::Small);
				if (img) {
					const auto bytes = EncodePhotoForBridge(img->original(), true);
					if (!bytes.isEmpty()) {
						PostMediaBytesEvent(
							key,
							reinterpret_cast<const uint8_t*>(bytes.constData()),
							static_cast<size_t>(bytes.size()));
					}
					anyMadeProgress = true;
					storyProcessed++;
				} else {
					unready.emplace_back(key, fullId);
				}
			} else if (story->document()) {
				auto it = _storyDocViews.find(key);
				if (it == _storyDocViews.end() || !it->second) {
					continue;
				}
				if (const auto *img = it->second->thumbnail()) {
					const auto bytes = EncodePhotoForBridge(img->original(), true);
					if (!bytes.isEmpty()) {
						PostMediaBytesEvent(
							key,
							reinterpret_cast<const uint8_t*>(bytes.constData()),
							static_cast<size_t>(bytes.size()));
					}
					anyMadeProgress = true;
					storyProcessed++;
				} else {
					unready.emplace_back(key, fullId);
				}
			}
		}
		for (const auto &[key, fullId] : unready) {
			_pendingStoryMedia[key] = fullId;
		}
	}
	if (!_activeDownloads.empty()) {
		bool anyFinished = false;
		for (auto it = _activeDownloads.begin(); it != _activeDownloads.end();) {
			auto *item = _session->data().message(*it);
			if (!item || !item->media() || !item->media()->document()) {
				it = _activeDownloads.erase(it);
				continue;
			}
			if (!item->media()->document()->loading()) {
				anyFinished = true;
				it = _activeDownloads.erase(it);
			} else {
				++it;
			}
		}
		if (anyFinished) {
			ScheduleHistoryEmit();
		}
	}
	if (!_pendingPickerDocs.empty()) {
		int pickerProcessed = 0;
		std::vector<DocumentId> unready;
		while (!_pendingPickerDocs.empty()
				&& pickerProcessed < kMaxDocThumbsPerFlush) {
			auto qIt = _pendingPickerDocs.begin();
			const DocumentId docId = *qIt;
			_pendingPickerDocs.erase(qIt);
			auto it = _pickerDocViews.find(docId);
			if (it == _pickerDocViews.end()) {
				continue;
			}
			auto *doc = LookupDocById(docId);
			if (!doc
					|| doc->isNull()
					|| (!doc->sticker()
						&& !doc->hasThumbnail()
						&& !doc->isGifv()
						&& !doc->isVideoFile()
						&& !doc->isVideoMessage())
					|| ((doc->thumbnailFailed() || doc->cancelled())
						&& !doc->loading())) {
				continue;
			}
			if (!EmitDocThumbForDoc(
					"docid:" + std::to_string(static_cast<uint64>(docId)),
					Data::FileOrigin(),
					doc,
					it->second)) {
				unready.push_back(docId);
			} else {
				anyMadeProgress = true;
				pickerProcessed++;
			}
		}
		for (const auto docId : unready) {
			_pendingPickerDocs.insert(docId);
		}
	}
	if (!_pendingStreamInit.empty()) {
		for (auto it = _pendingStreamInit.begin();
				it != _pendingStreamInit.end();) {
			auto stIt = _mediaStreams.find(*it);
			if (stIt == _mediaStreams.end() || !stIt->second) {
				it = _pendingStreamInit.erase(it);
				continue;
			}
			auto &entry = *stIt->second;
			DocumentData *doc = (entry.docId != 0)
				? LookupDocById(static_cast<DocumentId>(entry.docId))
				: nullptr;
			if (!doc && entry.peerId != 0 && entry.msgId > 0) {
				if (auto *item = _session->data().message(
						FullMsgId(
							PeerId(static_cast<uint64>(entry.peerId)),
							MsgId(entry.msgId)))) {
					if (item->media()) {
						doc = item->media()->document();
					}
				}
			}
			if (doc && !doc->loading()) {
				if (TryCreateStreamGenerator(entry, doc)) {
					const auto key = *it;
					it = _pendingStreamInit.erase(it);
					TickMediaStream(key);
					continue;
				}
				const bool hasSource = (entry.media && !entry.media->bytes().isEmpty())
					|| !ResolveDocLocalPath(doc).isEmpty();
				if (!hasSource) {
					const auto key = *it;
					QJsonObject err;
					err[u"streamKey"_q] = QString::fromStdString(key);
					err[u"docId"_q] = QString::number(doc->id);
					err[u"error"_q] = u"Failed to load media stream"_q;
					PostJsonEvent("media_stream_error", ToUtf8Json(err));
					it = _pendingStreamInit.erase(it);
					StopMediaStream(key);
					continue;
				}
			} else if (!doc) {
				const auto key = *it;
				QJsonObject err;
				err[u"streamKey"_q] = QString::fromStdString(key);
				err[u"error"_q] = u"Media document unavailable"_q;
				PostJsonEvent("media_stream_error", ToUtf8Json(err));
				it = _pendingStreamInit.erase(it);
				StopMediaStream(key);
				continue;
			}
			++it;
		}
	}
	if (!_autoCachePending.empty()) {
		for (auto it = _autoCachePending.begin(); it != _autoCachePending.end();) {
			auto *item = _session->data().message(*it);
			if (!item || !item->media()) {
				it = _autoCachePending.erase(it);
				continue;
			}
			if (auto *doc = item->media()->document()) {
				const auto resolved = ResolveDocLocalPath(doc);
				if (!resolved.isEmpty() && !doc->loading()) {
					FlutterBridge::AyuArchiveMediaFile(
						static_cast<int64_t>(doc->id),
						resolved.toStdString(),
						ExtensionForDoc(doc, resolved));
					it = _autoCachePending.erase(it);
					continue;
				} else if (!doc->loading()) {
					it = _autoCachePending.erase(it);
					continue;
				}
			}
			++it;
		}
	}
	if (!_pendingSaveDownloads.empty()) {
		auto saves = std::move(_pendingSaveDownloads);
		_pendingSaveDownloads.clear();
		for (const auto &fullId : saves) {
			auto *item = _session->data().message(fullId);
			if (!item || !item->media() || !item->media()->document()) {
				continue;
			}
			auto *doc = item->media()->document();
			if (!ResolveDocLocalPath(doc).isEmpty() && !doc->loading()) {
				SaveMediaToDownloads(
					static_cast<int64_t>(fullId.peer.value),
					fullId.msg.bare);
			} else if (doc->loading()) {
				_pendingSaveDownloads.insert(fullId);
			}
		}
	}
	if (!_pendingPeerPhotos.empty()) {
		int peerPhotosProcessed = 0;
		std::vector<std::string> doneKeys;
		for (auto &[key, pending] : _pendingPeerPhotos) {
			if (peerPhotosProcessed >= kMaxPhotosPerFlush) {
				break;
			}
			if (!pending.media) {
				doneKeys.push_back(key);
				continue;
			}
			if (Image *img = pending.media->image(Data::PhotoSize::Large)) {
				const auto jpg = EncodePhotoForBridge(img->original(), true);
				if (!jpg.isEmpty()) {
					PostMediaBytesEvent(
						key,
						reinterpret_cast<const uint8_t*>(jpg.constData()),
						static_cast<size_t>(jpg.size()));
				}
				doneKeys.push_back(key);
				anyMadeProgress = true;
				peerPhotosProcessed++;
			}
		}
		for (const auto &k : doneKeys) {
			_pendingPeerPhotos.erase(k);
		}
	}
	const bool hasMorePending = !_pendingAvatars.empty()
		|| !_pendingPhotos.empty()
		|| !_pendingDocs.empty()
		|| !_pendingStoryMedia.empty()
		|| !_pendingPickerDocs.empty()
		|| !_pendingPeerPhotos.empty();
	if (anyMadeProgress && hasMorePending) {
		_flushMediaTimer.callOnce(20);
	}
}

void CoreBridgeController::LoadStickerSetPreview(
		uint64_t setId,
		uint64_t accessHash,
		const std::string &shortNameUtf8) {
	const auto shortName = QString::fromStdString(shortNameUtf8).trimmed();
	if (!_session || (setId == 0 && shortName.isEmpty())) {
		QJsonObject out;
		out[u"setId"_q] = QString::number(static_cast<qulonglong>(setId));
		out[u"shortName"_q] = shortName;
		out[u"error"_q] = u"Invalid sticker set"_q;
		PostJsonEvent("sticker_set_preview", ToUtf8Json(out));
		return;
	}
	const auto inputSet = !shortName.isEmpty()
		? MTP_inputStickerSetShortName(MTP_string(shortName))
		: MTP_inputStickerSetID(MTP_long(setId), MTP_long(accessHash));
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	_session->api().request(MTPmessages_GetStickerSet(
		inputSet,
		MTP_int(0)
	)).done([this, alive, capturedSession, setId, shortName](
			const MTPmessages_StickerSet &result) {
		if (!*alive || _session != capturedSession || !_session) {
			return;
		}
		result.match([&](const MTPDmessages_stickerSet &d) {
			_session->data().stickers().feedSetFull(d);
			const auto &s = d.vset().c_stickerSet();
			std::unordered_map<DocumentId, QString> emojiByDoc;
			for (const auto &mtpPack : d.vpacks().v) {
				const auto &pack = mtpPack.c_stickerPack();
				const auto emojiStr = qs(pack.vemoticon());
				for (const auto &docIdVal : pack.vdocuments().v) {
					emojiByDoc.try_emplace(
						static_cast<DocumentId>(docIdVal.v),
						emojiStr);
				}
			}
			bool hasAnimated = false;
			bool hasVideo = false;
			QJsonArray stickersArr;
			for (const auto &mtpDoc : d.vdocuments().v) {
				const auto doc = _session->data().processDocument(mtpDoc);
				RegisterDoc(doc);
				const auto *st = doc->sticker();
				if (!st) {
					continue;
				}
				if (st->isLottie()) {
					hasAnimated = true;
				}
				if (st->isWebm()) {
					hasVideo = true;
				}
				const auto it = emojiByDoc.find(doc->id);
				const auto emojiStr = (it != emojiByDoc.end() && !it->second.isEmpty())
					? it->second
					: st->alt;
				QJsonObject sObj;
				sObj[u"docId"_q] = QString::number(doc->id);
				sObj[u"emoji"_q] = emojiStr;
				sObj[u"isAnimated"_q] = st->isLottie();
				sObj[u"isVideo"_q] = st->isWebm();
				sObj[u"width"_q] = doc->dimensions.width();
				sObj[u"height"_q] = doc->dimensions.height();
				stickersArr.append(sObj);
			}
			QJsonObject out;
			out[u"setId"_q] = QString::number(
				static_cast<qulonglong>(s.vid().v));
			out[u"accessHash"_q] = QString::number(
				static_cast<qulonglong>(s.vaccess_hash().v));
			out[u"shortName"_q] = qs(s.vshort_name());
			out[u"title"_q] = qs(s.vtitle());
			out[u"count"_q] = s.vcount().v;
			out[u"installed"_q] = s.vinstalled_date().has_value();
			out[u"archived"_q] = s.is_archived();
			out[u"official"_q] = s.is_official();
			out[u"isEmoji"_q] = s.is_emojis();
			out[u"animated"_q] = hasAnimated;
			out[u"video"_q] = hasVideo;
			out[u"stickers"_q] = stickersArr;
			PostJsonEvent("sticker_set_preview", ToUtf8Json(out));
		}, [&](const MTPDmessages_stickerSetNotModified &) {
			QJsonObject out;
			out[u"setId"_q] = QString::number(static_cast<qulonglong>(setId));
			out[u"shortName"_q] = shortName;
			out[u"error"_q] = u"Sticker set not modified"_q;
			PostJsonEvent("sticker_set_preview", ToUtf8Json(out));
		});
	}).fail([this, alive, setId, shortName](const MTP::Error &error) {
		if (!*alive) {
			return;
		}
		QJsonObject out;
		out[u"setId"_q] = QString::number(static_cast<qulonglong>(setId));
		out[u"shortName"_q] = shortName;
		out[u"error"_q] = error.type();
		PostJsonEvent("sticker_set_preview", ToUtf8Json(out));
	}).send();
}

void CoreBridgeController::ToggleStickerSetInstalled(
		uint64_t setId,
		uint64_t accessHash,
		bool install) {
	if (!_session || setId == 0) {
		QJsonObject out;
		out[u"setId"_q] = QString::number(static_cast<qulonglong>(setId));
		out[u"installed"_q] = install;
		out[u"ok"_q] = false;
		out[u"error"_q] = u"Invalid sticker set"_q;
		PostJsonEvent("sticker_set_install_result", ToUtf8Json(out));
		return;
	}
	const auto inputSet = MTP_inputStickerSetID(
		MTP_long(setId),
		MTP_long(accessHash));
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	if (install) {
		_session->api().request(MTPmessages_InstallStickerSet(
			inputSet,
			MTP_bool(false)
		)).done([this, alive, capturedSession, setId, accessHash](
				const MTPmessages_StickerSetInstallResult &result) {
			if (!*alive || _session != capturedSession || !_session) {
				return;
			}
			auto &stickers = _session->data().stickers();
			stickers.installLocally(setId);
			const auto it = stickers.sets().find(setId);
			if (it == stickers.sets().end() || it->second->stickers.empty()) {
				_session->api().scheduleStickerSetRequest(setId, accessHash);
				_session->api().requestStickerSets();
			}
			result.match([&](const MTPDmessages_stickerSetInstallResultArchive &d) {
				stickers.applyArchivedResult(d);
			}, [](const MTPDmessages_stickerSetInstallResultSuccess &) {
			});
			EmitStickerSets();
			QJsonObject out;
			out[u"setId"_q] = QString::number(static_cast<qulonglong>(setId));
			out[u"installed"_q] = true;
			out[u"ok"_q] = true;
			PostJsonEvent("sticker_set_install_result", ToUtf8Json(out));
		}).fail([this, alive, setId](const MTP::Error &error) {
			if (!*alive) {
				return;
			}
			QJsonObject out;
			out[u"setId"_q] = QString::number(static_cast<qulonglong>(setId));
			out[u"installed"_q] = true;
			out[u"ok"_q] = false;
			out[u"error"_q] = error.type();
			PostJsonEvent("sticker_set_install_result", ToUtf8Json(out));
		}).send();
	} else {
		_session->api().request(MTPmessages_UninstallStickerSet(
			inputSet
		)).done([this, alive, capturedSession, setId](const MTPBool &) {
			if (!*alive || _session != capturedSession || !_session) {
				return;
			}
			auto &stickers = _session->data().stickers();
			if (const auto it = stickers.sets().find(setId);
					it != stickers.sets().end() && it->second) {
				stickers.removeFromInstalled(
					it->second->type(),
					Data::StickersSetsOrder{ setId },
					Data::Stickers::Removal::Uninstall);
			}
			_session->api().updateStickers();
			EmitStickerSets();
			QJsonObject out;
			out[u"setId"_q] = QString::number(static_cast<qulonglong>(setId));
			out[u"installed"_q] = false;
			out[u"ok"_q] = true;
			PostJsonEvent("sticker_set_install_result", ToUtf8Json(out));
		}).fail([this, alive, setId](const MTP::Error &error) {
			if (!*alive) {
				return;
			}
			QJsonObject out;
			out[u"setId"_q] = QString::number(static_cast<qulonglong>(setId));
			out[u"installed"_q] = false;
			out[u"ok"_q] = false;
			out[u"error"_q] = error.type();
			PostJsonEvent("sticker_set_install_result", ToUtf8Json(out));
		}).send();
	}
}

void CoreBridgeController::SearchStickerSets(const std::string &queryUtf8) {
	const auto query = QString::fromStdString(queryUtf8).trimmed();
	if (!_session || query.isEmpty()) {
		QJsonObject out;
		out[u"query"_q] = query;
		out[u"sets"_q] = QJsonArray();
		PostJsonEvent("sticker_sets_search_result", ToUtf8Json(out));
		return;
	}
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	_session->api().request(MTPmessages_SearchStickerSets(
		MTP_flags(0),
		MTP_string(query),
		MTP_long(0)
	)).done([this, alive, capturedSession, query](
			const MTPmessages_FoundStickerSets &result) {
		if (!*alive || _session != capturedSession || !_session) {
			return;
		}
		QJsonArray setsArr;
		result.match([&](const MTPDmessages_foundStickerSets &d) {
			auto &stickers = _session->data().stickers();
			for (const auto &covered : d.vsets().v) {
				const auto set = stickers.feedSet(covered);
				for (auto *doc : set->covers) {
					if (doc) {
						RegisterDoc(doc);
					}
				}
				for (auto *doc : set->stickers) {
					if (doc) {
						RegisterDoc(doc);
					}
				}
				auto *thumbDoc = set->lookupThumbnailDocument();
				if (thumbDoc) {
					RegisterDoc(thumbDoc);
				}
				QJsonObject sObj;
				sObj[u"setId"_q] = QString::number(set->id);
				sObj[u"accessHash"_q] = QString::number(set->accessHash);
				sObj[u"shortName"_q] = set->shortName;
				sObj[u"title"_q] = set->title;
				sObj[u"count"_q] = set->count;
				sObj[u"installed"_q] = bool(
					(set->flags & Data::StickersSetFlag::Installed)
					|| (set->installDate != 0));
				sObj[u"isEmoji"_q] = bool(
					set->flags & Data::StickersSetFlag::Emoji);
				sObj[u"thumbDocId"_q] = thumbDoc
					? QString::number(thumbDoc->id)
					: QString();
				setsArr.append(sObj);
			}
		}, [&](const MTPDmessages_foundStickerSetsNotModified &) {
		});
		QJsonObject out;
		out[u"query"_q] = query;
		out[u"sets"_q] = setsArr;
		PostJsonEvent("sticker_sets_search_result", ToUtf8Json(out));
	}).fail([this, alive, query](const MTP::Error &error) {
		if (!*alive) {
			return;
		}
		QJsonObject out;
		out[u"query"_q] = query;
		out[u"sets"_q] = QJsonArray();
		out[u"error"_q] = error.type();
		PostJsonEvent("sticker_sets_search_result", ToUtf8Json(out));
	}).send();
}

void CoreBridgeController::ToggleFavedSticker(uint64_t docId, bool fave) {
	if (!_session || docId == 0) {
		return;
	}
	auto *doc = LookupDocById(static_cast<DocumentId>(docId));
	if (!doc || !doc->sticker()) {
		return;
	}
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	_session->api().request(MTPmessages_FaveSticker(
		doc->mtpInput(),
		MTP_bool(!fave)
	)).done([this, alive, capturedSession, docId, fave](const MTPBool &) {
		if (!*alive || _session != capturedSession || !_session) {
			return;
		}
		if (auto *loadedDoc = LookupDocById(static_cast<DocumentId>(docId))) {
			_session->data().stickers().setFaved(nullptr, loadedDoc, fave);
		}
		_session->api().refreshFavedStickers();
		_session->api().requestStickerSets();
		EmitStickerSets();
	}).fail([this, alive, capturedSession, docId, fave](const MTP::Error &error) {
		if (!*alive || _session != capturedSession || !_session) {
			return;
		}
		QJsonObject out;
		out[u"ok"_q] = false;
		out[u"docId"_q] = QString::number(docId);
		out[u"fave"_q] = fave;
		out[u"error"_q] = error.type();
		PostJsonEvent("sticker_set_result", ToUtf8Json(out));
	}).send();
}

} // namespace FlutterBridge::detail
