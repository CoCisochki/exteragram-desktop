#include "flutter_bridge/bridge_controller.h"
#include "storage/localimageloader.h"

namespace FlutterBridge::detail {

void CoreBridgeController::SendFile(
		int64_t peerIdRaw,
		const std::string &pathUtf8,
		const std::string &captionUtf8,
		bool asPhoto,
		int64_t replyToMsgId) {
	if (!_session || peerIdRaw == 0 || pathUtf8.empty()) {
		return;
	}
	const auto path = QString::fromStdString(pathUtf8);
	if (!QFileInfo::exists(path)) {
		return;
	}
	auto list = Storage::PrepareMediaList(
		QStringList{ path },
		320,
		_session->premium());
	if (list.files.empty()) {
		return;
	}
	const auto caption = QString::fromStdString(captionUtf8);
	if (!caption.trimmed().isEmpty()) {
		list.files.front().caption = TextWithTags{ caption, {} };
	}
	const auto peerId = PeerId(static_cast<uint64>(peerIdRaw));
	const auto history = _session->data().history(peerId);
	Api::SendAction action(history);
	if (replyToMsgId > 0 || _activeTopicRootId > 0) {
		action.replyTo = FullReplyTo{
			.messageId = FullMsgId(
				peerId,
				replyToMsgId > 0 ? MsgId(replyToMsgId) : _activeTopicRootId),
			.topicRootId = _activeTopicRootId,
		};
	}
	const auto album = (list.files.size() > 1)
		? std::make_shared<SendingAlbum>()
		: nullptr;
	_session->api().sendFiles(
		std::move(list),
		asPhoto ? SendMediaType::Photo : SendMediaType::File,
		album,
		std::move(action));
}

void CoreBridgeController::SendAlbum(
		int64_t peerIdRaw,
		const std::string &pathsJsonUtf8,
		const std::string &captionUtf8,
		bool asPhoto,
		int64_t replyToMsgId) {
	if (!_session || peerIdRaw == 0 || pathsJsonUtf8.empty()) {
		return;
	}
	const auto doc = QJsonDocument::fromJson(
		QByteArray::fromStdString(pathsJsonUtf8));
	if (!doc.isArray()) {
		return;
	}
	QStringList paths;
	for (const auto &v : doc.array()) {
		const auto p = v.toString().trimmed();
		if (!p.isEmpty() && QFileInfo::exists(p)) {
			paths.append(p);
			if (paths.size() >= 10) {
				break;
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
	const auto caption = QString::fromStdString(captionUtf8);
	if (!caption.trimmed().isEmpty()) {
		list.files.front().caption = TextWithTags{ caption, {} };
	}
	const auto peerId = PeerId(static_cast<uint64>(peerIdRaw));
	const auto history = _session->data().history(peerId);
	Api::SendAction action(history);
	if (replyToMsgId > 0 || _activeTopicRootId > 0) {
		action.replyTo = FullReplyTo{
			.messageId = FullMsgId(
				peerId,
				replyToMsgId > 0 ? MsgId(replyToMsgId) : _activeTopicRootId),
			.topicRootId = _activeTopicRootId,
		};
	}
	const auto album = (list.files.size() > 1)
		? std::make_shared<SendingAlbum>()
		: nullptr;
	_session->api().sendFiles(
		std::move(list),
		asPhoto ? SendMediaType::Photo : SendMediaType::File,
		album,
		std::move(action));
}

void CoreBridgeController::RequestSticker(int64_t peerIdRaw, int64_t msgId) {
	if (!_session || peerIdRaw == 0 || msgId <= 0) {
		return;
	}
	const auto fullId = FullMsgId(
		PeerId(static_cast<uint64>(peerIdRaw)),
		MsgId(msgId));
	auto *item = _session->data().message(fullId);
	if (!item || !item->media() || !item->media()->document()) {
		const auto deleted = FlutterBridge::AyuLoadDeletedInRange(
			static_cast<uint64_t>(peerIdRaw),
			msgId,
			msgId);
		if (!deleted.empty() && !deleted.front().mediaBlobPath.empty()) {
			const auto blobPath = QString::fromStdString(
				deleted.front().mediaBlobPath);
			QFile f(blobPath);
			if (f.open(QIODevice::ReadOnly)) {
				const QByteArray bytes = f.readAll();
				QByteArray outBytes;
				if (deleted.front().mediaType == "sticker_tgs") {
					const auto frame = Lottie::ReadThumbnail(
						Lottie::ReadContent(bytes, blobPath));
					outBytes = EncodeImagePng(frame);
				} else if (!bytes.isEmpty()) {
					QImage img;
					if (img.loadFromData(bytes)) {
						outBytes = EncodeImagePng(img);
					} else {
						outBytes = bytes;
					}
				}
				if (!outBytes.isEmpty()) {
					const auto key = "doc:"
						+ std::to_string(static_cast<uint64>(peerIdRaw))
						+ ":"
						+ std::to_string(msgId);
					PostMediaBytesEvent(
						key,
						reinterpret_cast<const uint8_t*>(outBytes.constData()),
						static_cast<size_t>(outBytes.size()));
				}
			}
		}
		return;
	}
	auto *doc = item->media()->document();
	auto &entry = TouchDocEntry(fullId, doc);
	EmitDocThumbnail(fullId, doc, entry, true);
}

void CoreBridgeController::DownloadMedia(int64_t peerIdRaw, int64_t msgId) {
	if (!_session || peerIdRaw == 0 || msgId <= 0) {
		return;
	}
	const auto fullId = FullMsgId(
		PeerId(static_cast<uint64>(peerIdRaw)),
		MsgId(msgId));
	auto *item = _session->data().message(fullId);
	if (!item || !item->media()) {
		return;
	}
	if (auto *doc = item->media()->document()) {
		if (!ResolveDocLocalPath(doc).isEmpty()) {
			ScheduleHistoryEmit();
			return;
		}
		const auto dst = DocCachePathFor(doc);
		if (!dst.isEmpty()) {
			QDir().mkpath(QFileInfo(dst).absolutePath());
		}
		TouchDocEntry(fullId, doc);
		if (!doc->loading()) {
			doc->save(
				Data::FileOrigin(fullId),
				dst,
				LoadFromCloudOrLocal,
				false);
		}
		_activeDownloads.insert(fullId);
		ScheduleHistoryEmit();
	} else if (item->media()->photo()) {
		RequestPhoto(peerIdRaw, msgId, true);
	}
}

void CoreBridgeController::SaveMediaToDownloads(int64_t peerIdRaw, int64_t msgId) {
	if (!_session || peerIdRaw == 0 || msgId <= 0) {
		return;
	}
	const auto fullId = FullMsgId(
		PeerId(static_cast<uint64>(peerIdRaw)),
		MsgId(msgId));
	QString downloads = QStandardPaths::writableLocation(
		QStandardPaths::DownloadLocation);
	if (downloads.isEmpty()) {
		downloads = QDir::homePath() + u"/Downloads"_q;
	}
	QDir().mkpath(downloads);

	QString savedPath;
	auto *item = _session->data().message(fullId);
	if (!item || !item->media()) {
		const auto deleted = FlutterBridge::AyuLoadDeletedInRange(
			static_cast<uint64_t>(peerIdRaw),
			msgId,
			msgId);
		if (!deleted.empty() && !deleted.front().mediaBlobPath.empty()) {
			const auto src = QString::fromStdString(
				deleted.front().mediaBlobPath);
			if (QFileInfo::exists(src)) {
				const QFileInfo sfi(src);
				auto label = QString::fromStdString(
					deleted.front().mediaLabel).trimmed();
				label.replace(QLatin1Char('/'), QLatin1Char('_'));
				label.replace(QLatin1Char('\\'), QLatin1Char('_'));
				QString name = label;
				if (name.isEmpty() || name == u"Photo"_q || name == u"Media"_q) {
					name = QStringLiteral("exteragram_%1.%2")
						.arg(msgId)
						.arg(sfi.suffix().isEmpty()
							? u"bin"_q
							: sfi.suffix());
				} else if (!name.contains(QLatin1Char('.'))
						&& !sfi.suffix().isEmpty()) {
					name += QLatin1Char('.') + sfi.suffix();
				}
				auto dst = downloads + u"/"_q + name;
				if (QFileInfo::exists(dst)) {
					dst = downloads + u"/%1_%2"_q.arg(msgId).arg(name);
				}
				if (QFile::copy(src, dst)) {
					savedPath = dst;
				}
			}
		}
	} else if (auto *doc = item->media()->document()) {
		const auto src = ResolveDocLocalPath(doc);
		if (!src.isEmpty()) {
			const auto name = doc->filename().isEmpty()
				? QStringLiteral("exteragram_%1%2")
					.arg(msgId)
					.arg(QString::fromStdString(ExtensionForDoc(doc, src)))
				: doc->filename();
			auto dst = downloads + u"/"_q + name;
			if (QFileInfo::exists(dst)) {
				dst = downloads + u"/%1_%2"_q.arg(msgId).arg(name);
			}
			if (QFile::copy(src, dst)) {
				savedPath = dst;
			}
		} else {
			const auto cacheDst = DocCachePathFor(doc);
			if (!cacheDst.isEmpty()) {
				QDir().mkpath(QFileInfo(cacheDst).absolutePath());
			}
			TouchDocEntry(fullId, doc);
			if (!doc->loading()) {
				doc->save(
					Data::FileOrigin(fullId),
					cacheDst,
					LoadFromCloudOrLocal,
					false);
			}
			_activeDownloads.insert(fullId);
			_pendingSaveDownloads.insert(fullId);
		}
	} else if (auto *photo = item->media()->photo()) {
		auto &entry = TouchPhotoEntry(fullId, photo);
		entry.media->wanted(Data::PhotoSize::Large, fullId);
		if (Image *img = entry.media->image(Data::PhotoSize::Large)) {
			const auto jpg = EncodePhotoForBridge(img->original(), true);
			if (!jpg.isEmpty()) {
				const auto dst = downloads
					+ QStringLiteral("/exteragram_photo_%1_%2.jpg")
						.arg(static_cast<qulonglong>(peerIdRaw))
						.arg(msgId);
				QFile out(dst);
				if (out.open(QIODevice::WriteOnly)) {
					out.write(jpg);
					out.close();
					savedPath = dst;
				}
			}
		} else {
			_pendingPhotos[fullId] = true;
			_pendingSavePhotos.insert(fullId);
		}
	}
	if (!savedPath.isEmpty()) {
		QJsonObject obj;
		obj[u"peerId"_q] = QString::number(static_cast<qulonglong>(peerIdRaw));
		obj[u"msgId"_q] = QString::number(msgId);
		obj[u"path"_q] = savedPath;
		PostJsonEvent("media_saved", ToUtf8Json(obj));
	}
}

void CoreBridgeController::VoicePlayPause(int64_t peerIdRaw, int64_t msgId) {
	if (!_session || peerIdRaw == 0 || msgId <= 0) {
		return;
	}
	const auto fullId = FullMsgId(
		PeerId(static_cast<uint64>(peerIdRaw)),
		MsgId(msgId));
	auto *item = _session->data().message(fullId);
	if (!item || !item->media() || !item->media()->document()) {
		return;
	}
	auto *doc = item->media()->document();
	if (!doc->isVoiceMessage()) {
		return;
	}
	const auto player = Media::Player::instance();
	player->playPause(AudioMsgId(doc, fullId));
}

void CoreBridgeController::VoiceSeek(int64_t peerIdRaw, int64_t msgId, double progress01) {
	if (!_session || peerIdRaw == 0 || msgId <= 0) {
		return;
	}
	const auto fullId = FullMsgId(
		PeerId(static_cast<uint64>(peerIdRaw)),
		MsgId(msgId));
	const auto player = Media::Player::instance();
	const auto current = player->current(AudioMsgId::Type::Voice);
	if (current.contextId() != fullId) {
		if (auto *item = _session->data().message(fullId)) {
			if (item->media() && item->media()->document()
					&& item->media()->document()->isVoiceMessage()) {
				player->play(AudioMsgId(item->media()->document(), fullId));
			}
		}
	}
	const auto clamped = std::clamp(progress01, 0.0, 1.0);
	player->finishSeeking(AudioMsgId::Type::Voice, clamped);
}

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
	if (offsetId == 0 && _activeHistory && _activePeerId == peer->id) {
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
	if (filter.type() == mtpc_inputMessagesFilterEmpty) {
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
	if (replyToMsgId > 0 || _activeTopicRootId > 0) {
		action.replyTo = FullReplyTo{
			.messageId = FullMsgId(
				peerId,
				replyToMsgId > 0 ? MsgId(replyToMsgId) : _activeTopicRootId),
			.topicRootId = _activeTopicRootId,
		};
	}
	Api::MessageToSend message(action);
	message.textWithTags = { emoji, {} };
	Api::SendDice(message);
}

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
		_pendingStreamInit.insert(streamKey);
		_mediaStreamOrder.push_back(streamKey);
		_mediaStreams.emplace(streamKey, std::move(entry));
		return;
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
	const auto clamped = std::clamp(sizePx, 16, 128);
	const auto tag = (clamped <= 28)
		? Data::CustomEmojiManager::SizeTag::Normal
		: Data::CustomEmojiManager::SizeTag::Large;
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
			clamped);
	};
	auto it = _customEmojiEntries.find(docId);
	if (it == _customEmojiEntries.end()) {
		while (_customEmojiOrder.size() >= kMaxCustomEmojiCache) {
			const auto evict = _customEmojiOrder.front();
			_customEmojiOrder.pop_front();
			_customEmojiEntries.erase(evict);
		}
		auto entry = std::make_unique<CustomEmojiEntry>();
		entry->sizePx = clamped;
		entry->sizeTag = tag;
		entry->emoji = makeEmoji();
		_customEmojiOrder.push_back(docId);
		_customEmojiEntries.emplace(docId, std::move(entry));
	} else {
		it->second->sizePx = clamped;
		if (it->second->sizeTag != tag || !it->second->emoji) {
			it->second->sizeTag = tag;
			it->second->emoji = makeEmoji();
		}
	}
	PaintCustomEmoji(docId);
}

void CoreBridgeController::VoiceRecordStart(int64_t peerIdRaw) {
	if (!_session) {
		return;
	}
	const auto cap = Media::Capture::instance();
	if (!cap->available()) {
		cap->check();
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
	cap->updated(
	) | rpl::on_next_error([this, alive](const Media::Capture::Update &upd) {
		if (!*alive) {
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
	}, [this, alive](const Media::Capture::Error &) {
		if (!*alive) {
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
		if (replyToMsgId > 0 || _activeTopicRootId > 0) {
			action.replyTo = FullReplyTo{
				.messageId = FullMsgId(
					peerId,
					replyToMsgId > 0 ? MsgId(replyToMsgId) : _activeTopicRootId),
				.topicRootId = _activeTopicRootId,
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
	if (!item || !item->media() || !item->media()->photo()) {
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
	auto *photo = item->media()->photo();
	auto &entry = TouchPhotoEntry(fullId, photo);
	// Always fetch Large so chat bubbles are sharp; use Thumbnail only as placeholder.
	entry.media->wanted(Data::PhotoSize::Large, fullId);
	if (fullSize) {
		entry.fullRequested = true;
	}

	Image *img = entry.media->image(Data::PhotoSize::Large);
	if (!img) {
		img = entry.media->image(Data::PhotoSize::Thumbnail);
		_pendingPhotos[fullId] = fullSize;
	}
	if (img) {
		const auto jpg = EncodePhotoForBridge(img->original(), fullSize);
		if (!jpg.isEmpty()) {
			const auto key = "photo:"
				+ std::to_string(static_cast<uint64>(peerIdRaw))
				+ ":"
				+ std::to_string(msgId);
			PostMediaBytesEvent(
				key,
				reinterpret_cast<const uint8_t*>(jpg.constData()),
				static_cast<size_t>(jpg.size()));
		}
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
	const auto peerId = PeerId(static_cast<uint64>(peerIdRaw));
	const auto history = _session->data().history(peerId);
	Api::SendAction action(history);
	action.options.silent = Core::App().settings().sendSilentByDefault();
	if (replyToMsgId > 0 || _activeTopicRootId > 0) {
		action.replyTo = FullReplyTo{
			.messageId = FullMsgId(
				peerId,
				replyToMsgId > 0 ? MsgId(replyToMsgId) : _activeTopicRootId),
			.topicRootId = _activeTopicRootId,
		};
	}
	Api::SendExistingDocument(Api::MessageToSend(action), doc);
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
			if (Image *img = entry.media->getStickerLarge()) {
				outBytes = EncodeImagePng(img->original());
			} else {
				doc->save(effectiveOrigin, QString());
				if (Image *thumb = entry.media->thumbnail()) {
					outBytes = EncodeImagePng(thumb->original());
				}
			}
		} else if (sticker->isLottie()) {
			entry.media->goodThumbnailWanted();
			if (Image *good = entry.media->goodThumbnail()) {
				outBytes = EncodeImagePng(good->original());
			} else {
				const auto bytes = entry.media->bytes();
				const auto fp = ResolveDocLocalPath(doc);
				if (!bytes.isEmpty() || !fp.isEmpty()) {
					const auto frame = Lottie::ReadThumbnail(
						Lottie::ReadContent(bytes, fp));
					outBytes = EncodeImagePng(frame);
				}
				if (outBytes.isEmpty()) {
					doc->save(effectiveOrigin, QString());
				}
			}
		} else {
			entry.media->goodThumbnailWanted();
			if (Image *good = entry.media->goodThumbnail()) {
				outBytes = EncodeImagePng(good->original());
			} else {
				entry.media->thumbnailWanted(effectiveOrigin);
				if (Image *thumb = entry.media->thumbnail()) {
					outBytes = EncodeImagePng(thumb->original());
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
	if (auto factory = Data::DocumentIconFrameGenerator(entry.media)) {
		entry.generator = factory();
		if (entry.generator) {
			return true;
		}
	}
	const auto fp = ResolveDocLocalPath(doc);
	if (!fp.isEmpty()) {
		if (const auto *sticker = doc->sticker();
				sticker && sticker->isLottie()) {
			QFile f(fp);
			if (f.open(QIODevice::ReadOnly)) {
				const auto bytes = Lottie::ReadContent(f.readAll(), fp);
				if (!bytes.isEmpty()) {
					entry.generator =
						std::make_unique<Lottie::FrameGenerator>(bytes);
					return true;
				}
			}
		} else if (doc->isGifv()
				|| doc->isVideoFile()
				|| doc->isVideoMessage()
				|| (doc->sticker() && doc->sticker()->isWebm())) {
			entry.generator = std::make_unique<FFmpeg::FrameGenerator>(fp);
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
	if (!FlutterBridge::IsHostWindowActive()) {
		if (entry.timer) {
			entry.timer->callOnce(250);
		}
		return;
	}
	const QSize targetSize(entry.targetSize, entry.targetSize);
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
	QImage img = frame.image;
	if (img.format() != QImage::Format_RGBA8888) {
		img = img.convertToFormat(QImage::Format_RGBA8888);
	}
	const uint32_t w = static_cast<uint32_t>(img.width());
	const uint32_t h = static_cast<uint32_t>(img.height());
	if (w > 0 && h > 0) {
		QByteArray payload;
		const size_t rowBytes = static_cast<size_t>(w) * 4;
		payload.resize(8 + static_cast<int>(rowBytes * h));
		auto *hdr = reinterpret_cast<uint32_t*>(payload.data());
		hdr[0] = w;
		hdr[1] = h;
		auto *dst = reinterpret_cast<uint8_t*>(payload.data() + 8);
		for (uint32_t y = 0; y < h; ++y) {
			std::memcpy(
				dst + y * rowBytes,
				img.constScanLine(static_cast<int>(y)),
				rowBytes);
		}
		PostMediaBytesEvent(
			"frame:" + streamKey,
			reinterpret_cast<const uint8_t*>(payload.constData()),
			static_cast<size_t>(payload.size()));
	}
	entry.storage = std::move(frame.image);
	if (frame.last) {
		if (!entry.loop) {
			return;
		}
		entry.generator->jumpToStart();
	}
	const crl::time delay = std::clamp<crl::time>(
		(frame.duration > 0) ? frame.duration : 33,
		33,
		250);
	if (entry.timer) {
		entry.timer->callOnce(delay);
	}
}

void CoreBridgeController::PaintCustomEmoji(DocumentId docId) {
	auto it = _customEmojiEntries.find(docId);
	if (it == _customEmojiEntries.end() || !it->second || !it->second->emoji) {
		return;
	}
	auto &entry = *it->second;
	const int dpr = std::max(1, style::DevicePixelRatio());
	const int sz = std::clamp(entry.sizePx, 16, 128);
	const int bufPx = sz * dpr;
	QImage img(bufPx, bufPx, QImage::Format_RGBA8888_Premultiplied);
	img.setDevicePixelRatio(dpr);
	img.fill(Qt::transparent);
	{
		QPainter p(&img);
		p.setRenderHint(QPainter::Antialiasing);
		p.setRenderHint(QPainter::SmoothPixmapTransform);
		Ui::Text::CustomEmoji::Context ctx{
			.textColor = QColor(255, 255, 255),
			.size = QSize(sz, sz),
			.now = crl::now(),
			.scale = 1.0,
			.position = QPoint(0, 0),
			.paused = !FlutterBridge::IsHostWindowActive(),
		};
		ctx.internal.forceFirstFrame = false;
		// paint() initiates async loader initialization if not yet ready().
		entry.emoji->paint(p, ctx);
	}
	if (!entry.emoji->ready()) {
		return;
	}
	if (img.format() != QImage::Format_RGBA8888) {
		img = img.convertToFormat(QImage::Format_RGBA8888);
	}
	const uint32_t w = static_cast<uint32_t>(img.width());
	const uint32_t h = static_cast<uint32_t>(img.height());
	if (w == 0 || h == 0) {
		return;
	}
	QByteArray payload;
	const size_t rowBytes = static_cast<size_t>(w) * 4;
	payload.resize(8 + static_cast<int>(rowBytes * h));
	auto *hdr = reinterpret_cast<uint32_t*>(payload.data());
	hdr[0] = w;
	hdr[1] = h;
	auto *dst = reinterpret_cast<uint8_t*>(payload.data() + 8);
	for (uint32_t y = 0; y < h; ++y) {
		std::memcpy(
			dst + y * rowBytes,
			img.constScanLine(static_cast<int>(y)),
			rowBytes);
	}
	PostMediaBytesEvent(
		"cemoji_frame:" + std::to_string(static_cast<uint64>(docId)),
		reinterpret_cast<const uint8_t*>(payload.constData()),
		static_cast<size_t>(payload.size()));
}

void CoreBridgeController::ResumeCustomEmojis() {
	if (!_session || !FlutterBridge::IsHostWindowActive()) {
		return;
	}
	for (const auto docId : _customEmojiOrder) {
		PaintCustomEmoji(docId);
	}
}

void CoreBridgeController::EmitStickerSets() {
	if (!_session) {
		return;
	}
	const auto &stickers = _session->data().stickers();
	const auto &order = stickers.setsOrder();
	const auto &sets = stickers.sets();
	QJsonArray setsArr;
	int emittedSets = 0;
	bool requestedAny = false;
	for (const auto setId : order) {
		if (emittedSets >= 40) {
			break;
		}
		const auto it = sets.find(setId);
		if (it == sets.end() || !it->second) {
			continue;
		}
		const auto *set = it->second.get();
		if (set->flags & Data::StickersSetFlag::NotLoaded) {
			_session->api().scheduleStickerSetRequest(
				set->id,
				set->accessHash);
			requestedAny = true;
			continue;
		}
		if (set->stickers.isEmpty()) {
			continue;
		}
		QJsonArray itemsArr;
		int stickerCount = 0;
		for (const auto *doc : set->stickers) {
			if (!doc || stickerCount >= 120) {
				break;
			}
			const auto *st = doc->sticker();
			QJsonObject sObj;
			sObj[u"docId"_q] = QString::number(doc->id);
			sObj[u"emoji"_q] = st ? st->alt : QString();
			sObj[u"w"_q] = doc->dimensions.width();
			sObj[u"h"_q] = doc->dimensions.height();
			sObj[u"isLottie"_q] = st ? st->isLottie() : false;
			sObj[u"isWebm"_q] = st ? st->isWebm() : false;
			itemsArr.append(sObj);
			stickerCount++;
		}
		if (itemsArr.isEmpty()) {
			continue;
		}
		const auto *thumbDoc = set->lookupThumbnailDocument();
		const auto thumbId = thumbDoc
			? thumbDoc->id
			: set->stickers.front()->id;
		QJsonObject setObj;
		setObj[u"id"_q] = QString::number(set->id);
		setObj[u"title"_q] = set->title;
		setObj[u"shortName"_q] = set->shortName;
		setObj[u"thumbDocId"_q] = QString::number(thumbId);
		setObj[u"stickers"_q] = itemsArr;
		setsArr.append(setObj);
		emittedSets++;
	}
	if (requestedAny) {
		_session->api().requestStickerSets();
	}
	QJsonObject out;
	out[u"sets"_q] = setsArr;
	PostJsonEvent("sticker_sets", ToUtf8Json(out));
}

void CoreBridgeController::EmitCustomEmojiSets() {
	if (!_session) {
		return;
	}
	const auto &stickers = _session->data().stickers();
	const auto &sets = stickers.sets();
	std::vector<uint64> candidateIds;
	std::unordered_set<uint64> seenIds;
	const auto appendOrder = [&](const Data::StickersSetsOrder &order) {
		for (const auto setId : order) {
			if (seenIds.insert(setId).second) {
				candidateIds.push_back(setId);
			}
		}
	};
	appendOrder(stickers.emojiSetsOrder());
	appendOrder(stickers.featuredEmojiSetsOrder());
	for (const auto &[setId, setPtr] : sets) {
		if (setPtr && (setPtr->flags & Data::StickersSetFlag::Emoji)) {
			if (seenIds.insert(setId).second) {
				candidateIds.push_back(setId);
			}
		}
	}
	if (stickers.featuredEmojiSetsOrder().empty()) {
		_session->api().updateCustomEmoji();
	}

	QJsonArray setsArr;
	int emittedSets = 0;
	bool requestedAny = false;
	for (const auto setId : candidateIds) {
		if (emittedSets >= 80) {
			break;
		}
		const auto it = sets.find(setId);
		if (it == sets.end() || !it->second) {
			continue;
		}
		const auto *set = it->second.get();
		if (set->flags & Data::StickersSetFlag::NotLoaded) {
			_session->api().scheduleStickerSetRequest(
				set->id,
				set->accessHash);
			requestedAny = true;
			continue;
		}
		if (set->stickers.isEmpty()) {
			continue;
		}
		QJsonArray itemsArr;
		int count = 0;
		for (const auto *doc : set->stickers) {
			if (!doc || count >= 120) {
				break;
			}
			const auto *st = doc->sticker();
			QJsonObject eObj;
			eObj[u"docId"_q] = QString::number(doc->id);
			eObj[u"emoji"_q] = st ? st->alt : QString();
			itemsArr.append(eObj);
			count++;
		}
		if (itemsArr.isEmpty()) {
			continue;
		}
		const auto *thumbDoc = set->lookupThumbnailDocument();
		const auto thumbId = thumbDoc
			? thumbDoc->id
			: set->stickers.front()->id;
		QJsonObject setObj;
		setObj[u"id"_q] = QString::number(set->id);
		setObj[u"title"_q] = set->title;
		setObj[u"shortName"_q] = set->shortName;
		setObj[u"thumbDocId"_q] = QString::number(thumbId);
		setObj[u"items"_q] = itemsArr;
		setsArr.append(setObj);
		emittedSets++;
	}
	if (requestedAny) {
		_session->api().requestStickerSets();
	}
	QJsonObject out;
	out[u"sets"_q] = setsArr;
	PostJsonEvent("custom_emoji_sets", ToUtf8Json(out));
}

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
	const auto inputPeer = targetPeer
		? targetPeer->input()
		: MTP_inputPeerEmpty();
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
	using SendFlag = MTPmessages_SendInlineBotResult::Flag;
	auto flags = MTPmessages_SendInlineBotResult::Flags(SendFlag::f_hide_via);
	FullReplyTo replyTo;
	if (replyToMsgId > 0 || _activeTopicRootId > 0) {
		flags |= SendFlag::f_reply_to;
		replyTo.messageId = FullMsgId(
			peerId,
			replyToMsgId > 0 ? MsgId(replyToMsgId) : _activeTopicRootId);
		replyTo.topicRootId = _activeTopicRootId;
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
		}
		_photoOrder.push_back(fullId);
		it = _photoViews.emplace(
			fullId,
			PhotoEntry{ photo->createMediaView(), false }).first;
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
	constexpr int kMaxItemsPerFlush = 4;
	int processed = 0;
	bool anyMadeProgress = false;

	if (!_pendingAvatars.empty() && processed < kMaxItemsPerFlush) {
		std::vector<std::pair<uint64, int32_t>> snapshot(
			_pendingAvatars.begin(),
			_pendingAvatars.end());
		_pendingAvatars.clear();
		for (size_t i = 0; i < snapshot.size(); ++i) {
			const auto raw = snapshot[i].first;
			const auto sizePx = snapshot[i].second;
			if (processed >= kMaxItemsPerFlush) {
				_pendingAvatars[raw] = sizePx;
				continue;
			}
			RequestAvatar(static_cast<int64_t>(raw), sizePx);
			if (_pendingAvatars.find(raw) == _pendingAvatars.end()) {
				anyMadeProgress = true;
				processed++;
			}
		}
	}
	if (!_pendingPhotos.empty() && processed < kMaxItemsPerFlush) {
		std::vector<std::pair<FullMsgId, bool>> unready;
		while (!_pendingPhotos.empty() && processed < kMaxItemsPerFlush) {
			auto qIt = _pendingPhotos.begin();
			const FullMsgId fullId = qIt->first;
			const bool fullSize = qIt->second;
			_pendingPhotos.erase(qIt);
			auto *item = _session->data().message(fullId);
			if (!item || !item->media() || !item->media()->photo()) {
				continue;
			}
			auto it = _photoViews.find(fullId);
			if (it == _photoViews.end()) {
				continue;
			}
			if (Image *img = it->second.media->image(Data::PhotoSize::Large)) {
				const bool needArchive = (_autoCachePending.erase(fullId) > 0);
				const QByteArray fullJpg = (needArchive || fullSize)
					? EncodePhotoForBridge(img->original(), true)
					: QByteArray();
				if (needArchive && !fullJpg.isEmpty()) {
					FlutterBridge::AyuArchiveMediaBytes(
						static_cast<int64_t>(item->media()->photo()->id),
						reinterpret_cast<const uint8_t*>(fullJpg.constData()),
						static_cast<size_t>(fullJpg.size()),
						".jpg");
				}
				if (_pendingSavePhotos.erase(fullId) > 0) {
					SaveMediaToDownloads(
						static_cast<int64_t>(fullId.peer.value),
						fullId.msg.bare);
				}
				const QByteArray jpg = fullSize
					? fullJpg
					: EncodePhotoForBridge(img->original(), false);
				if (!jpg.isEmpty()) {
					const auto key = "photo:"
						+ std::to_string(fullId.peer.value)
						+ ":"
						+ std::to_string(fullId.msg.bare);
					PostMediaBytesEvent(
						key,
						reinterpret_cast<const uint8_t*>(jpg.constData()),
						static_cast<size_t>(jpg.size()));
				}
				anyMadeProgress = true;
				processed++;
			} else {
				unready.emplace_back(fullId, fullSize);
			}
		}
		for (const auto &[fullId, fullSize] : unready) {
			_pendingPhotos[fullId] = fullSize;
		}
	}
	if (!_pendingDocs.empty() && processed < kMaxItemsPerFlush) {
		std::vector<FullMsgId> unready;
		while (!_pendingDocs.empty() && processed < kMaxItemsPerFlush) {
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
				processed++;
			} else {
				unready.push_back(fullId);
			}
		}
		for (const auto &fullId : unready) {
			_pendingDocs.insert(fullId);
		}
	}
	if (!_pendingStoryMedia.empty() && processed < kMaxItemsPerFlush) {
		std::vector<std::pair<std::string, FullStoryId>> unready;
		while (!_pendingStoryMedia.empty() && processed < kMaxItemsPerFlush) {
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
					processed++;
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
					processed++;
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
	if (!_pendingPickerDocs.empty() && processed < kMaxItemsPerFlush) {
		std::vector<DocumentId> unready;
		while (!_pendingPickerDocs.empty() && processed < kMaxItemsPerFlush) {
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
				processed++;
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
			if (doc && !doc->loading() && TryCreateStreamGenerator(entry, doc)) {
				const auto key = *it;
				it = _pendingStreamInit.erase(it);
				TickMediaStream(key);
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
	if (anyMadeProgress && processed >= kMaxItemsPerFlush && !_flushMediaTimer.isActive()) {
		const bool hasMoreReady = !_pendingAvatars.empty()
			|| !_pendingPhotos.empty()
			|| !_pendingDocs.empty()
			|| !_pendingStoryMedia.empty()
			|| !_pendingPickerDocs.empty();
		if (hasMoreReady) {
			_flushMediaTimer.callOnce(0);
		}
	}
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

} // namespace FlutterBridge
