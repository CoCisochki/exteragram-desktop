#include "flutter_bridge/bridge_controller.h"
#include "flutter_bridge/bridge_frame_push.h"
#include "chat_helpers/stickers_list_widget.h"
#include "data/data_emoji_statuses.h"
#include "data/stickers/data_custom_emoji.h"
#include "storage/localimageloader.h"
#include "ui/controls/tabbed_search.h"

#include <QtCore/QSet>

namespace FlutterBridge::detail {
namespace {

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

bool PeerInputValid(PeerData *peer) {
	if (!peer) {
		return false;
	}
	if (const auto *channel = peer->asChannel()) {
		return channel->accessHash() != 0
			|| (!channel->isLoaded()
				&& channel->owner().messageWithPeer(channel->id) != nullptr);
	}
	if (const auto *user = peer->asUser()) {
		return user->isSelf()
			|| user->accessHash() != 0
			|| (!user->isLoaded()
				&& user->owner().messageWithPeer(user->id) != nullptr);
	}
	return true;
}

void EmitMediaError(const char *action, const char *error) {
	QJsonObject res;
	res[u"ok"_q] = false;
	res[u"action"_q] = QString::fromLatin1(action);
	res[u"error"_q] = QString::fromLatin1(error);
	PostJsonEvent("wave5_action_result", ToUtf8Json(res));
}

} // namespace

void CoreBridgeController::SendFile(
		int64_t peerIdRaw,
		const std::string &pathUtf8,
		const std::string &captionUtf8,
		bool asPhoto,
		int64_t replyToMsgId) {
	if (!_session || peerIdRaw == 0 || pathUtf8.empty()) {
		EmitMediaError("send_file", "Invalid file or chat");
		return;
	}
	const auto path = QString::fromStdString(pathUtf8);
	if (!QFileInfo::exists(path)) {
		EmitMediaError("send_file", "File not found");
		return;
	}
	auto list = Storage::PrepareMediaList(
		QStringList{ path },
		320,
		_session->premium());
	if (list.files.empty()) {
		EmitMediaError("send_file", "Failed to prepare file");
		return;
	}
	const auto caption = QString::fromStdString(captionUtf8);
	if (!caption.trimmed().isEmpty()) {
		list.files.front().caption = TextWithTags{ caption, {} };
	}
	const auto peerId = PeerId(static_cast<uint64>(peerIdRaw));
	const auto history = _session->data().history(peerId);
	Api::SendAction action(history);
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
		EmitMediaError("send_album", "Invalid album or chat");
		return;
	}
	const auto doc = QJsonDocument::fromJson(
		QByteArray::fromStdString(pathsJsonUtf8));
	if (!doc.isArray()) {
		EmitMediaError("send_album", "Invalid album paths");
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
		EmitMediaError("send_album", "No valid files found for album");
		return;
	}
	auto list = Storage::PrepareMediaList(
		paths,
		320,
		_session->premium());
	if (list.files.empty()) {
		EmitMediaError("send_album", "Failed to prepare album");
		return;
	}
	const auto caption = QString::fromStdString(captionUtf8);
	if (!caption.trimmed().isEmpty()) {
		list.files.front().caption = TextWithTags{ caption, {} };
	}
	const auto peerId = PeerId(static_cast<uint64>(peerIdRaw));
	const auto history = _session->data().history(peerId);
	Api::SendAction action(history);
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
		EmitMediaError("download_media", "Media unavailable");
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
		EmitMediaError("save_media", "Invalid media target");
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
			auto rawName = doc->filename();
			rawName.replace(QLatin1Char('\\'), QLatin1Char('/'));
			auto name = QFileInfo(rawName).fileName();
			name.replace(QLatin1Char('/'), QLatin1Char('_'));
			name.replace(QLatin1Char('\\'), QLatin1Char('_'));
			name = name.trimmed();
			if (name.isEmpty() || name == u"."_q || name == u".."_q) {
				name = QStringLiteral("exteragram_%1%2")
					.arg(msgId)
					.arg(QString::fromStdString(ExtensionForDoc(doc, src)));
			}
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

void CoreBridgeController::SaveMediaToPath(
		int64_t peerIdRaw,
		int64_t msgId,
		const std::string &destPathUtf8) {
	const auto destPath = QString::fromStdString(destPathUtf8).trimmed();
	const auto emitResult = [&](bool ok, const QString &error) {
		QJsonObject out;
		out[u"ok"_q] = ok;
		out[u"path"_q] = destPath;
		out[u"error"_q] = error;
		PostJsonEvent("media_saved_result", ToUtf8Json(out));
	};
	if (!_session || peerIdRaw == 0 || msgId == 0 || destPath.isEmpty()) {
		emitResult(false, u"Invalid arguments"_q);
		return;
	}
	const QFileInfo dstInfo(destPath);
	if (!dstInfo.absolutePath().isEmpty()) {
		QDir().mkpath(dstInfo.absolutePath());
	}
	const auto writeBytes = [&](const QByteArray &bytes) -> bool {
		QFile out(destPath);
		if (!out.open(QIODevice::WriteOnly | QIODevice::Truncate)) {
			return false;
		}
		const auto written = out.write(bytes);
		out.close();
		return written == bytes.size();
	};
	const auto copyFile = [&](const QString &srcPath) -> bool {
		if (srcPath.isEmpty() || !QFileInfo::exists(srcPath)) {
			return false;
		}
		const auto srcCanonical = QFileInfo(srcPath).canonicalFilePath();
		const auto dstCanonical = QFileInfo(destPath).canonicalFilePath();
		if (!srcCanonical.isEmpty() && srcCanonical == dstCanonical) {
			return true;
		}
		if (QFileInfo::exists(destPath)) {
			QFile::remove(destPath);
		}
		return QFile::copy(srcPath, destPath);
	};

	const auto fullId = FullMsgId(
		PeerId(static_cast<uint64>(peerIdRaw)),
		MsgId(msgId));
	auto *item = _session->data().message(fullId);
	if (!item || !item->media()) {
		const auto deleted = FlutterBridge::AyuLoadDeletedInRange(
			static_cast<uint64_t>(peerIdRaw),
			msgId,
			msgId);
		if (!deleted.empty() && !deleted.front().mediaBlobPath.empty()) {
			const auto src = QString::fromStdString(
				deleted.front().mediaBlobPath);
			if (copyFile(src)) {
				emitResult(true, QString());
			} else {
				emitResult(false, u"Failed to copy archived media"_q);
			}
			return;
		}
		emitResult(false, u"Media not found"_q);
		return;
	}

	auto *doc = item->media()->document();
	auto *photo = item->media()->photo();
	if (!doc && !photo) {
		if (const auto *wp = item->media()->webpage()) {
			doc = wp->document;
			photo = wp->photo;
		}
	}
	if (doc && !doc->isNull()) {
		const auto src = ResolveDocLocalPath(doc);
		if (!src.isEmpty()) {
			if (copyFile(src)) {
				emitResult(true, QString());
			} else {
				emitResult(false, u"Failed to copy file to destination"_q);
			}
			return;
		}
		if (const auto view = doc->activeMediaView()) {
			const auto bytes = view->bytes();
			if (!bytes.isEmpty()) {
				if (writeBytes(bytes)) {
					emitResult(true, QString());
				} else {
					emitResult(false, u"Failed to write media bytes"_q);
				}
				return;
			}
		}
		emitResult(false, u"Media is not cached locally yet"_q);
		return;
	}
	if (photo && !photo->isNull()) {
		auto &entry = TouchPhotoEntry(fullId, photo);
		Image *img = entry.media->image(Data::PhotoSize::Large);
		if (!img) {
			img = entry.media->image(Data::PhotoSize::Small);
		}
		if (!img) {
			img = entry.media->image(Data::PhotoSize::Thumbnail);
		}
		if (img) {
			const auto jpg = EncodePhotoForBridge(img->original(), true);
			if (!jpg.isEmpty() && writeBytes(jpg)) {
				emitResult(true, QString());
			} else {
				emitResult(false, u"Failed to write photo bytes"_q);
			}
			return;
		}
		entry.media->wanted(Data::PhotoSize::Large, fullId);
		emitResult(false, u"Photo is not loaded yet"_q);
		return;
	}
	emitResult(false, u"Message has no savable media"_q);
}

void CoreBridgeController::VoicePlayPause(int64_t peerIdRaw, int64_t msgId) {
	if (!_session || peerIdRaw == 0 || msgId == 0) {
		return;
	}
	EnsurePlayerSubscribed();
	const auto fullId = FullMsgId(
		PeerId(static_cast<uint64>(peerIdRaw)),
		MsgId(msgId));
	auto *item = _session->data().message(fullId);
	if (!item || !item->media()) {
		return;
	}
	auto *doc = item->media()->document();
	if (!doc) {
		if (const auto *wp = item->media()->webpage()) {
			doc = wp->document;
		}
	}
	if (!doc
			|| (!doc->isVoiceMessage()
				&& !doc->isVideoMessage()
				&& !doc->isAudioFile())) {
		return;
	}
	const auto player = Media::Player::instance();
	player->playPause(AudioMsgId(doc, fullId));
}

void CoreBridgeController::VoiceSeek(int64_t peerIdRaw, int64_t msgId, double progress01) {
	if (!_session || peerIdRaw == 0 || msgId == 0) {
		return;
	}
	EnsurePlayerSubscribed();
	const auto fullId = FullMsgId(
		PeerId(static_cast<uint64>(peerIdRaw)),
		MsgId(msgId));
	const auto player = Media::Player::instance();
	auto type = AudioMsgId::Type::Voice;
	DocumentData *doc = nullptr;
	if (auto *item = _session->data().message(fullId)) {
		if (item->media()) {
			doc = item->media()->document();
			if (!doc && item->media()->webpage()) {
				doc = item->media()->webpage()->document;
			}
			if (doc && doc->isAudioFile()
					&& !doc->isVoiceMessage()
					&& !doc->isVideoMessage()) {
				type = AudioMsgId::Type::Song;
			}
		}
	} else if (player->current(AudioMsgId::Type::Song).contextId() == fullId) {
		type = AudioMsgId::Type::Song;
	}
	const auto current = player->current(type);
	if (current.contextId() != fullId && doc
			&& (doc->isVoiceMessage()
				|| doc->isVideoMessage()
				|| doc->isAudioFile())) {
		player->play(AudioMsgId(doc, fullId));
	}
	const auto clamped = std::clamp(progress01, 0.0, 1.0);
	player->finishSeeking(type, clamped);
}

void CoreBridgeController::PlayerSetSpeed(double speed) {
	EnsurePlayerSubscribed();
	const double clamped = std::clamp(speed, Media::kSpeedMin, Media::kSpeedMax);
	const auto player = Media::Player::instance();
	const auto type = player->getActiveType();
	auto &settings = Core::App().settings();
	if (type == AudioMsgId::Type::Song) {
		settings.setAudioPlaybackSpeed(clamped);
	} else {
		settings.setVoicePlaybackSpeed(clamped);
	}
	Core::App().saveSettingsDelayed();
	player->setPlaybackSpeed(clamped);
	const auto state = player->getState(type);
	if (state.id) {
		EmitPlayerState(state);
	}
}

void CoreBridgeController::PlayerNextPrev(int32_t delta) {
	EnsurePlayerSubscribed();
	const auto player = Media::Player::instance();
	const auto type = player->getActiveType();
	if (delta >= 0) {
		player->next(type);
	} else {
		player->previous(type);
	}
}

void CoreBridgeController::EnsurePlayerSubscribed() {
	if (_playerSubscribed) {
		return;
	}
	_playerSubscribed = true;
	const auto player = Media::Player::instance();
	player->updatedNotifier(
	) | rpl::on_next([this](const Media::Player::TrackState &state) {
		if (state.id.type() == AudioMsgId::Type::Voice
				|| state.id.type() == AudioMsgId::Type::Song) {
			EmitPlayerState(state);
		}
	}, _playerLifetime);
}

void CoreBridgeController::EmitPlayerState(
		const Media::Player::TrackState &state) {
	const auto type = state.id.type();
	auto *doc = state.id.audio();
	const auto ctx = state.id.contextId();
	const int64 freq = (state.frequency > 0)
		? state.frequency
		: Media::Player::kDefaultFrequency;
	const qint64 posMs = (state.position > 0 && state.position != Media::kTimeUnknown)
		? static_cast<qint64>((state.position * 1000) / freq)
		: 0;
	const qint64 durMs = (state.length > 0 && state.length != Media::kTimeUnknown)
		? static_cast<qint64>((state.length * 1000) / freq)
		: (doc ? static_cast<qint64>(std::max<crl::time>(0, doc->duration())) : 0);

	QString typeStr = u"voice"_q;
	QString title;
	QString performer;
	if (type == AudioMsgId::Type::Song) {
		typeStr = u"song"_q;
		if (doc) {
			if (const auto *song = doc->song()) {
				title = song->title;
				performer = song->performer;
			}
			if (title.isEmpty()) {
				title = doc->filename();
			}
		}
	} else if (doc && doc->isVideoMessage()) {
		typeStr = u"video_note"_q;
	}
	const auto &settings = Core::App().settings();
	const double speed = (type == AudioMsgId::Type::Song)
		? settings.audioPlaybackSpeed()
		: settings.voicePlaybackSpeed();
	const auto player = Media::Player::instance();
	const bool stopped = Media::Player::IsStopped(state.state);
	const bool playing = Media::Player::IsActive(state.state);
	const bool paused = Media::Player::IsPaused(state.state);

	QJsonObject ps;
	ps[u"type"_q] = typeStr;
	ps[u"active"_q] = (!stopped || playing || paused);
	ps[u"peerId"_q] = QString::number(ctx.peer.value);
	ps[u"msgId"_q] = QString::number(ctx.msg.bare);
	ps[u"docId"_q] = doc ? QString::number(doc->id) : u"0"_q;
	ps[u"title"_q] = title;
	ps[u"performer"_q] = performer;
	ps[u"isVoice"_q] = (type == AudioMsgId::Type::Voice);
	ps[u"playing"_q] = playing;
	ps[u"paused"_q] = paused;
	ps[u"stopped"_q] = stopped;
	ps[u"positionMs"_q] = posMs;
	ps[u"durationMs"_q] = durMs;
	ps[u"speed"_q] = speed;
	ps[u"canNext"_q] = player->nextAvailable(type);
	ps[u"canPrev"_q] = player->previousAvailable(type);
	PostJsonEvent("player_state", ToUtf8Json(ps));

	if (type == AudioMsgId::Type::Voice
			&& doc
			&& doc->isVideoMessage()
			&& playing
			&& _session
			&& ctx) {
		if (auto *item = _session->data().message(ctx)) {
			if (auto *streamed = player->roundVideoStreamed(item)) {
				if (streamed->player().ready()
						&& !streamed->player().videoSize().isEmpty()) {
					auto req = Media::Streaming::FrameRequest::NonStrict();
					req.requireARGB32 = true;
					QImage img = streamed->frame(req);
					streamed->markFrameShown();
					if (!img.isNull()) {
						EmitRgbaFrameUnified(
							"frame:vnote:"
								+ std::to_string(ctx.peer.value)
								+ ":"
								+ std::to_string(ctx.msg.bare),
							std::move(img),
							480,
							true);
					}
				}
			}
		}
	}
}

void CoreBridgeController::EnsureTranscribeSubscribed() {
	if (!_session || _transcribeSubscribedSession == _session) {
		return;
	}
	_transcribeLifetime.destroy();
	_transcribeSubscribedSession = _session;
	_session->data().itemResizeRequest(
	) | rpl::on_next([this](not_null<const HistoryItem*> item) {
		if (!_session) {
			return;
		}
		auto *mutableItem = const_cast<HistoryItem*>(item.get());
		const auto *media = mutableItem->media();
		const auto *doc = media ? media->document() : nullptr;
		if (!doc || (!doc->isVoiceMessage() && !doc->isVideoMessage())) {
			return;
		}
		const auto &entry = _session->api().transcribes().entry(mutableItem);
		if (!entry.shown
				&& !entry.pending
				&& !entry.failed
				&& entry.requestId == 0
				&& entry.result.isEmpty()) {
			return;
		}
		EmitTranscribeUpdate(mutableItem, entry);
	}, _transcribeLifetime);
}

void CoreBridgeController::EmitTranscribeUpdate(
		not_null<HistoryItem*> item,
		const Api::Transcribes::Entry &entry) {
	QJsonObject out;
	out[u"peerId"_q] = QString::number(item->history()->peer->id.value);
	out[u"msgId"_q] = QString::number(item->id.bare);
	out[u"text"_q] = entry.shown ? entry.result : QString();
	out[u"pending"_q] = entry.pending || (entry.requestId != 0);
	out[u"failed"_q] = entry.failed;
	out[u"shown"_q] = entry.shown;
	if (entry.failed) {
		out[u"error"_q] = entry.toolong
			? u"Voice message too long to transcribe"_q
			: u"Transcription failed"_q;
	}
	PostJsonEvent("transcribe_update", ToUtf8Json(out));
}

void CoreBridgeController::TranscribeVoice(uint64_t peerIdRaw, int64_t msgId) {
	if (!_session || peerIdRaw == 0 || msgId == 0) {
		return;
	}
	EnsureTranscribeSubscribed();
	const auto fullId = FullMsgId(
		PeerId(peerIdRaw),
		MsgId(msgId));
	auto *item = _session->data().message(fullId);
	if (!item) {
		return;
	}
	_session->api().transcribes().toggle(item);
	EmitTranscribeUpdate(item, _session->api().transcribes().entry(item));
}

void CoreBridgeController::VideoViewerOpen(
		uint64_t peerIdRaw,
		int64_t msgId,
		uint64_t docIdRaw) {
	if (!_session || (peerIdRaw == 0 && docIdRaw == 0)) {
		return;
	}
	_videoViewerLifetime.destroy();
	if (_videoViewer) {
		_videoViewer->stop();
		_videoViewer.reset();
	}
	ReleaseGpuTextureSlot("frame:vview");
	DocumentData *doc = nullptr;
	Data::FileOrigin origin;
	FullMsgId fullId;
	_videoViewerCaption.clear();
	if (peerIdRaw != 0 && msgId != 0) {
		fullId = FullMsgId(PeerId(peerIdRaw), MsgId(msgId));
		if (auto *item = _session->data().message(fullId)) {
			if (const auto *media = item->media()) {
				doc = media->document();
				if (!doc && media->webpage()) {
					doc = media->webpage()->document;
				}
			}
			_videoViewerCaption = item->originalText().text;
			origin = Data::FileOrigin(fullId);
		}
	}
	if (!doc && docIdRaw != 0) {
		doc = LookupDocById(static_cast<DocumentId>(docIdRaw));
		if (!doc) {
			doc = _session->data().document(static_cast<DocumentId>(docIdRaw));
		}
		if (doc && doc->isNull()) {
			doc = nullptr;
		}
	}
	_videoViewerPeerId = peerIdRaw;
	_videoViewerMsgId = msgId;
	if (!doc) {
		_videoViewerDocId = docIdRaw;
		_videoViewerFileName.clear();
		_videoViewerLocalPath.clear();
		_videoViewerDocDurationMs = 0;
		_videoViewerDefaultW = 0;
		_videoViewerDefaultH = 0;
		EmitVideoViewerState(true, u"Video document not found"_q);
		return;
	}
	if (!origin) {
		origin = doc->stickerOrGifOrigin();
	}
	_videoViewerDocId = static_cast<uint64_t>(doc->id);
	_videoViewerFileName = doc->filename();
	_videoViewerLocalPath = ResolveDocLocalPath(doc);
	_videoViewerDocDurationMs = std::max<crl::time>(0, doc->duration());
	_videoViewerDefaultW = doc->dimensions.width();
	_videoViewerDefaultH = doc->dimensions.height();
	_videoViewerLastStateMs = 0;

	_videoViewerOptions = Media::Streaming::PlaybackOptions{
		.mode = Media::Streaming::Mode::Both,
		.position = 0,
		.speed = std::clamp(
			Core::App().settings().videoPlaybackSpeed(),
			Media::kSpeedMin,
			Media::kSpeedMax),
		.volume = std::clamp(_videoViewerOptions.volume, 0.0, 1.0),
		.audioId = AudioMsgId(not_null<DocumentData*>(doc), fullId),
		.syncVideoByAudio = true,
		.seekable = true,
		.loop = false,
	};

	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	_videoViewer = std::make_unique<Media::Streaming::Instance>(
		not_null<DocumentData*>(doc),
		origin,
		[this, alive, capturedSession] {
			if (*alive && _session == capturedSession && _videoViewer) {
				EmitVideoViewerState(true);
			}
		});
	_videoViewer->player().updates(
	) | rpl::on_next_error([this, alive, capturedSession](
			Media::Streaming::Update &&upd) {
		if (!*alive || _session != capturedSession || !_videoViewer) {
			return;
		}
		using namespace Media::Streaming;
		v::match(upd.data, [&](const Information &) {
			EmitVideoViewerState(true);
			PumpVideoViewerFrame();
		}, [&](UpdateVideo) {
			PumpVideoViewerFrame();
			EmitVideoViewerState(false);
		}, [&](UpdateAudio) {
			EmitVideoViewerState(false);
		}, [&](PreloadedVideo) {
			EmitVideoViewerState(true);
		}, [&](PreloadedAudio) {
			EmitVideoViewerState(true);
		}, [&](WaitingForData) {
			EmitVideoViewerState(true);
		}, [](SpeedEstimate) {
		}, [](MutedByOther) {
		}, [&](Finished) {
			EmitVideoViewerState(true);
		});
	}, [this, alive, capturedSession](Media::Streaming::Error err) {
		if (!*alive || _session != capturedSession) {
			return;
		}
		QString errMsg = u"Streaming error"_q;
		switch (err) {
		case Media::Streaming::Error::OpenFailed:
			errMsg = u"Failed to open video"_q;
			break;
		case Media::Streaming::Error::LoadFailed:
			errMsg = u"Failed to load video"_q;
			break;
		case Media::Streaming::Error::InvalidData:
			errMsg = u"Invalid video data"_q;
			break;
		case Media::Streaming::Error::NotStreamable:
			errMsg = u"Video is not streamable"_q;
			break;
		}
		EmitVideoViewerState(true, errMsg);
	}, _videoViewerLifetime);

	_videoViewer->play(_videoViewerOptions);
	EmitVideoViewerState(true);
}

void CoreBridgeController::VideoViewerControl(
		const std::string &action,
		double value) {
	if (action == "close") {
		_videoViewerLifetime.destroy();
		if (_videoViewer) {
			_videoViewer->stop();
			_videoViewer.reset();
		}
		_videoViewerPeerId = 0;
		_videoViewerMsgId = 0;
		_videoViewerDocId = 0;
		_videoViewerFileName.clear();
		_videoViewerCaption.clear();
		_videoViewerLocalPath.clear();
		_videoViewerDocDurationMs = 0;
		_videoViewerDefaultW = 0;
		_videoViewerDefaultH = 0;
		ReleaseGpuTextureSlot("frame:vview");
		EmitVideoViewerState(true);
		return;
	}
	if (!_videoViewer) {
		return;
	}
	if (action == "play") {
		if (_videoViewer->paused()) {
			_videoViewer->resume();
		} else if (!_videoViewer->active()) {
			_videoViewer->play(_videoViewerOptions);
		}
		EmitVideoViewerState(true);
	} else if (action == "pause") {
		_videoViewer->pause();
		EmitVideoViewerState(true);
	} else if (action == "resume") {
		_videoViewer->resume();
		EmitVideoViewerState(true);
	} else if (action == "toggle") {
		if (_videoViewer->paused()) {
			_videoViewer->resume();
		} else if (_videoViewer->active()) {
			_videoViewer->pause();
		} else {
			_videoViewer->play(_videoViewerOptions);
		}
		EmitVideoViewerState(true);
	} else if (action == "seek_ms") {
		const bool wasPaused = _videoViewer->paused();
		_videoViewerOptions.position = std::max<crl::time>(
			0,
			static_cast<crl::time>(value));
		_videoViewer->play(_videoViewerOptions);
		if (wasPaused && _videoViewer->active()) {
			_videoViewer->pause();
		}
		EmitVideoViewerState(true);
	} else if (action == "speed") {
		const double clamped = std::clamp(
			value,
			Media::kSpeedMin,
			Media::kSpeedMax);
		_videoViewerOptions.speed = clamped;
		Core::App().settings().setVideoPlaybackSpeed(clamped);
		Core::App().saveSettingsDelayed();
		_videoViewer->setSpeed(clamped);
		EmitVideoViewerState(true);
	} else if (action == "volume") {
		const double clamped = std::clamp(value, 0.0, 1.0);
		_videoViewerOptions.volume = clamped;
		_videoViewer->setVolume(clamped);
		EmitVideoViewerState(true);
	}
}

void CoreBridgeController::PumpVideoViewerFrame() {
	if (!_videoViewer || !FlutterBridge::IsHostWindowActive()) {
		return;
	}
	const auto &player = _videoViewer->player();
	if (!player.ready()) {
		return;
	}
	const QSize videoSz = player.videoSize();
	if (videoSz.isEmpty()) {
		return;
	}
	const QSize targetSz = (videoSz.width() > 1280 || videoSz.height() > 1280)
		? videoSz.scaled(1280, 1280, Qt::KeepAspectRatio)
		: videoSz;
	Media::Streaming::FrameRequest req;
	req.resize = targetSz;
	req.outer = targetSz;
	req.requireARGB32 = true;
	req.strict = false;
	QImage img = _videoViewer->frame(req);
	_videoViewer->markFrameShown();
	if (!img.isNull()) {
		EmitRgbaFrameUnified("frame:vview", std::move(img), 1280, true);
	}
}

void CoreBridgeController::EmitVideoViewerState(
		bool force,
		const QString &error) {
	const auto now = crl::now();
	if (!force && (now - _videoViewerLastStateMs) < 100) {
		return;
	}
	_videoViewerLastStateMs = now;

	bool active = (_videoViewer != nullptr);
	bool playing = false;
	bool paused = false;
	bool buffering = false;
	bool finished = false;
	bool stopped = !active;
	qint64 positionMs = 0;
	qint64 durationMs = static_cast<qint64>(_videoViewerDocDurationMs);
	double speed = _videoViewerOptions.speed;
	double volume = _videoViewerOptions.volume;
	int width = _videoViewerDefaultW;
	int height = _videoViewerDefaultH;

	if (_videoViewer) {
		const auto &p = _videoViewer->player();
		playing = p.playing() && !p.buffering();
		paused = p.paused();
		buffering = p.buffering();
		finished = p.finished();
		stopped = !p.active();
		speed = p.speed();
		const auto vs = p.videoSize();
		if (!vs.isEmpty()) {
			width = vs.width();
			height = vs.height();
		}
		const auto st = p.prepareLegacyState();
		const int64 freq = (st.frequency > 0)
			? st.frequency
			: Media::Player::kDefaultFrequency;
		if (st.position > 0 && st.position != Media::kTimeUnknown) {
			positionMs = static_cast<qint64>((st.position * 1000) / freq);
		}
		if (st.length > 0 && st.length != Media::kTimeUnknown) {
			durationMs = static_cast<qint64>((st.length * 1000) / freq);
		}
		if (finished && durationMs > 0) {
			positionMs = durationMs;
		}
	}

	QJsonObject o;
	o[u"active"_q] = active;
	o[u"peerId"_q] = QString::number(static_cast<qulonglong>(_videoViewerPeerId));
	o[u"msgId"_q] = QString::number(_videoViewerMsgId);
	o[u"docId"_q] = QString::number(static_cast<qulonglong>(_videoViewerDocId));
	o[u"fileName"_q] = _videoViewerFileName;
	o[u"caption"_q] = _videoViewerCaption;
	o[u"localPath"_q] = _videoViewerLocalPath;
	o[u"playing"_q] = playing;
	o[u"paused"_q] = paused;
	o[u"buffering"_q] = buffering;
	o[u"finished"_q] = finished;
	o[u"stopped"_q] = stopped;
	o[u"muted"_q] = (volume <= 0.001);
	o[u"loop"_q] = _videoViewerOptions.loop;
	o[u"positionMs"_q] = positionMs;
	o[u"durationMs"_q] = durationMs;
	o[u"speed"_q] = speed;
	o[u"volume"_q] = volume;
	o[u"width"_q] = width;
	o[u"height"_q] = height;
	o[u"error"_q] = error;
	PostJsonEvent("video_viewer_state", ToUtf8Json(o));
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
		return;
	}

	// Fast path for chat bubble thumbnails: reuse Large/Thumbnail if cached,
	// otherwise serve Small/inline immediately and fetch Thumbnail (not Large).
	if (Image *img = entry.media->image(Data::PhotoSize::Large)) {
		const auto jpg = EncodePhotoForBridge(img->original(), false);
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
		return;
	}
	if (Image *thumb = entry.media->image(Data::PhotoSize::Thumbnail)) {
		const auto jpg = EncodePhotoForBridge(thumb->original(), false);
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
		return;
	}
	entry.media->wanted(Data::PhotoSize::Thumbnail, fullId);
	if (Image *small = entry.media->image(Data::PhotoSize::Small)) {
		const auto jpg = EncodePhotoForBridge(small->original(), false);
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
	} else {
		entry.media->wanted(Data::PhotoSize::Small, fullId);
		if (Image *inl = entry.media->thumbnailInline()) {
			const auto jpg = EncodePhotoForBridge(inl->original(), false);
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
	_pendingPhotos.try_emplace(fullId, false);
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
		33,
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
			&& (nowMs - entry.lastPaintMs) < 33) {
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

void CoreBridgeController::EmitStickerSets() {
	if (!_session) {
		return;
	}
	const auto &stickers = _session->data().stickers();
	const auto &order = stickers.setsOrder();
	const auto &sets = stickers.sets();
	auto serializeStickerDoc = [&](not_null<DocumentData*> doc) {
		RegisterDoc(doc);
		const auto *st = doc->sticker();
		QJsonObject sObj;
		sObj[u"docId"_q] = QString::number(doc->id);
		sObj[u"emoji"_q] = st ? st->alt : QString();
		sObj[u"w"_q] = doc->dimensions.width();
		sObj[u"h"_q] = doc->dimensions.height();
		sObj[u"isLottie"_q] = st ? st->isLottie() : false;
		sObj[u"isWebm"_q] = st ? st->isWebm() : false;
		return sObj;
	};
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
		for (auto *doc : set->stickers) {
			if (!doc || stickerCount >= 120) {
				break;
			}
			itemsArr.append(serializeStickerDoc(doc));
			stickerCount++;
		}
		if (itemsArr.isEmpty()) {
			continue;
		}
		auto *thumbDoc = set->lookupThumbnailDocument();
		if (thumbDoc) {
			RegisterDoc(thumbDoc);
		}
		const auto thumbId = thumbDoc
			? thumbDoc->id
			: set->stickers.front()->id;
		QJsonObject setObj;
		setObj[u"id"_q] = QString::number(set->id);
		setObj[u"accessHash"_q] = QString::number(set->accessHash);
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
	QJsonArray favedArr;
	if (const auto fit = sets.find(Data::Stickers::FavedSetId);
			fit != sets.end() && fit->second) {
		for (auto *doc : fit->second->stickers) {
			if (!doc || favedArr.size() >= 120) {
				continue;
			}
			favedArr.append(serializeStickerDoc(doc));
		}
	}
	QJsonArray recentArr;
	std::unordered_set<DocumentId> recentSeen;
	for (const auto &entry : stickers.getRecentPack()) {
		if (auto *doc = entry.first; doc && recentSeen.insert(doc->id).second) {
			if (recentArr.size() >= 120) {
				break;
			}
			recentArr.append(serializeStickerDoc(doc));
		}
	}
	if (const auto rit = sets.find(Data::Stickers::CloudRecentSetId);
			rit != sets.end() && rit->second) {
		for (auto *doc : rit->second->stickers) {
			if (doc && recentSeen.insert(doc->id).second) {
				if (recentArr.size() >= 120) {
					break;
				}
				recentArr.append(serializeStickerDoc(doc));
			}
		}
	}
	QJsonObject out;
	out[u"sets"_q] = setsArr;
	out[u"favedStickers"_q] = favedArr;
	out[u"recentStickers"_q] = recentArr;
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
	if (stickers.featuredEmojiSetsOrder().empty()) {
		_session->api().updateCustomEmoji();
	}

	const auto coloredSetId =
		_session->data().customEmojiManager().coloredSetId();
	QJsonArray setsArr;
	constexpr int kMaxEmittedSets = 120;
	constexpr int kMaxEagerSetFetches = 24;
	int emittedSets = 0;
	int requestedCount = 0;
	bool requestedAny = false;
	for (const auto setId : candidateIds) {
		if (emittedSets >= kMaxEmittedSets) {
			break;
		}
		if (setId >= Data::Stickers::MegagroupSetId
				|| (coloredSetId != 0 && setId == coloredSetId)) {
			continue;
		}
		const auto it = sets.find(setId);
		if (it == sets.end() || !it->second) {
			continue;
		}
		const auto *set = it->second.get();
		if ((set->flags & Data::StickersSetFlag::ChannelStatus)
				|| set->title.trimmed().isEmpty()) {
			continue;
		}
		if (set->flags & Data::StickersSetFlag::NotLoaded) {
			// Avoid eagerly pulling every unloaded pack into Data::Stickers on open.
			if (requestedCount < kMaxEagerSetFetches) {
				_session->api().scheduleStickerSetRequest(
					set->id,
					set->accessHash);
				requestedCount++;
				requestedAny = true;
			}
			continue;
		}
		if (set->stickers.isEmpty()) {
			continue;
		}
		QJsonArray itemsArr;
		int count = 0;
		DocumentId firstStickerId = 0;
		for (const auto *doc : set->stickers) {
			if (!doc || doc->isNull() || count >= 200) {
				continue;
			}
			const auto *st = doc->sticker();
			if (!st) {
				continue;
			}
			if (firstStickerId == 0) {
				firstStickerId = doc->id;
			}
			QJsonObject eObj;
			eObj[u"docId"_q] = QString::number(doc->id);
			eObj[u"emoji"_q] = st->alt;
			eObj[u"isColored"_q] = doc->emojiUsesTextColor();
			itemsArr.append(eObj);
			count++;
		}
		if (itemsArr.isEmpty() || firstStickerId == 0) {
			continue;
		}
		const auto *thumbDoc = set->lookupThumbnailDocument();
		const auto thumbId = (thumbDoc
				&& !thumbDoc->isNull()
				&& ranges::contains(set->stickers, thumbDoc))
			? thumbDoc->id
			: firstStickerId;
		QJsonObject setObj;
		setObj[u"id"_q] = QString::number(set->id);
		setObj[u"accessHash"_q] = QString::number(
			static_cast<qulonglong>(set->accessHash));
		setObj[u"title"_q] = set->title;
		setObj[u"shortName"_q] = set->shortName;
		setObj[u"thumbDocId"_q] = QString::number(thumbId);
		setObj[u"isInstalled"_q] = static_cast<bool>(
			set->flags & Data::StickersSetFlag::Installed);
		setObj[u"isFeatured"_q] = static_cast<bool>(
			set->flags & Data::StickersSetFlag::Featured);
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

void CoreBridgeController::LoadEmojiStatuses() {
	if (!_session) {
		return;
	}
	_pickerPreloaded = true;
	auto &statuses = _session->data().emojiStatuses();
	statuses.refreshRecent();
	statuses.refreshDefault();
	statuses.refreshColored();
	statuses.refreshCollectibles();
	statuses.requestStatusGroups();
	EmitCustomEmojiSets();
	EmitEmojiStatuses();
}

void CoreBridgeController::EmitEmojiStatuses() {
	if (!_session) {
		return;
	}
	static Main::Session *sRequestedSession = nullptr;
	static std::unordered_set<DocumentId> sRequestedDocIds;
	if (sRequestedSession != _session) {
		sRequestedSession = _session;
		sRequestedDocIds.clear();
	}
	auto &statuses = _session->data().emojiStatuses();
	std::vector<DocumentId> missingDocIds;
	const auto queueMissing = [&](DocumentId docId) {
		if (docId != 0 && sRequestedDocIds.insert(docId).second) {
			missingDocIds.push_back(docId);
		}
	};
	const auto fillCollectibleFields = [&](
			QJsonObject &obj,
			const Data::EmojiStatusCollectible *col) {
		obj[u"collectibleId"_q] = QString::number(
			static_cast<qulonglong>(col->id));
		obj[u"title"_q] = col->title;
		obj[u"slug"_q] = col->slug;
		obj[u"patternDocId"_q] = QString::number(
			static_cast<qulonglong>(col->patternDocumentId));
		obj[u"centerColor"_q] = static_cast<qint64>(col->centerColor.rgba());
		obj[u"edgeColor"_q] = static_cast<qint64>(col->edgeColor.rgba());
		obj[u"patternColor"_q] = static_cast<qint64>(col->patternColor.rgba());
		obj[u"textColor"_q] = static_cast<qint64>(col->textColor.rgba());
		if (col->patternDocumentId != 0) {
			if (auto *pDoc = _session->data().document(
					col->patternDocumentId).get();
					pDoc && !pDoc->isNull()) {
				RegisterDoc(pDoc);
			}
		}
	};
	const auto makeItem = [&](
			DocumentId docId,
			bool forceColored,
			bool includeCollectibleZero,
			const Data::EmojiStatusCollectible *col) -> std::optional<QJsonObject> {
		if (docId == 0) {
			return std::nullopt;
		}
		auto *doc = _session->data().document(docId).get();
		if (!doc || doc->isNull()) {
			queueMissing(docId);
			return std::nullopt;
		}
		RegisterDoc(doc);
		const auto *st = doc->sticker();
		QJsonObject item;
		item[u"docId"_q] = QString::number(static_cast<qulonglong>(docId));
		item[u"emoji"_q] = st ? st->alt : QString();
		item[u"isColored"_q] = forceColored ? true : doc->emojiUsesTextColor();
		if (col) {
			fillCollectibleFields(item, col);
		} else if (includeCollectibleZero) {
			item[u"collectibleId"_q] = u"0"_q;
		}
		return item;
	};

	QJsonArray coloredArr;
	for (const auto &status : statuses.list(Data::EmojiStatuses::Type::Colored)) {
		if (const auto item = makeItem(status.documentId, true, false, nullptr)) {
			coloredArr.append(*item);
		}
	}

	QJsonArray recentArr;
	for (const auto &status : statuses.list(Data::EmojiStatuses::Type::Recent)) {
		const auto *col = status.collectible.get();
		if (col) {
			if (const auto *info = statuses.collectibleInfo(col->id)) {
				col = info;
			}
		}
		const auto docId = col ? col->documentId : status.documentId;
		if (const auto item = makeItem(docId, false, true, col)) {
			recentArr.append(*item);
		}
	}

	QJsonArray defaultArr;
	for (const auto &status : statuses.list(Data::EmojiStatuses::Type::Default)) {
		if (const auto item = makeItem(status.documentId, false, false, nullptr)) {
			defaultArr.append(*item);
		}
	}

	QJsonArray collectiblesArr;
	for (const auto &status : statuses.list(
			Data::EmojiStatuses::Type::Collectibles)) {
		const auto *col = status.collectible.get();
		if (col) {
			if (const auto *info = statuses.collectibleInfo(col->id)) {
				col = info;
			}
		}
		if (!col) {
			continue;
		}
		if (const auto item = makeItem(col->documentId, false, false, col)) {
			collectiblesArr.append(*item);
		}
	}

	for (const auto &gVal : _cachedStatusGroupsJson) {
		const auto gObj = gVal.toObject();
		bool okId = false;
		const auto gid = static_cast<DocumentId>(
			gObj.value(u"iconDocId"_q).toString().toULongLong(&okId));
		if (!okId || gid == 0) {
			continue;
		}
		auto *gDoc = _session->data().document(gid).get();
		if (!gDoc || gDoc->isNull()) {
			queueMissing(gid);
		} else {
			RegisterDoc(gDoc);
		}
	}

	if (!missingDocIds.empty()) {
		const auto alive = _aliveToken;
		auto *capturedSession = _session;
		constexpr size_t kBatchLimit = 100;
		for (size_t offset = 0; offset < missingDocIds.size(); offset += kBatchLimit) {
			const size_t end = std::min(missingDocIds.size(), offset + kBatchLimit);
			QVector<MTPlong> batch;
			std::vector<DocumentId> batchIds;
			batch.reserve(static_cast<int>(end - offset));
			batchIds.reserve(end - offset);
			for (size_t i = offset; i < end; ++i) {
				batch.push_back(MTP_long(missingDocIds[i]));
				batchIds.push_back(missingDocIds[i]);
			}
			_session->api().request(MTPmessages_GetCustomEmojiDocuments(
				MTP_vector<MTPlong>(batch)
			)).done([this, alive, capturedSession](
					const MTPVector<MTPDocument> &result) {
				if (!*alive || _session != capturedSession || !_session) {
					return;
				}
				for (const auto &entry : result.v) {
					auto doc = _session->data().processDocument(entry);
					if (!doc->isNull()) {
						RegisterDoc(doc);
					}
				}
				EmitEmojiStatuses();
			}).fail([alive, capturedSession, batchIds = std::move(batchIds)](
					const MTP::Error &) {
				if (!*alive || sRequestedSession != capturedSession) {
					return;
				}
				for (const auto id : batchIds) {
					sRequestedDocIds.erase(id);
				}
			}).send();
		}
	}

	QJsonObject out;
	out[u"colored"_q] = coloredArr;
	out[u"recent"_q] = recentArr;
	out[u"default"_q] = defaultArr;
	out[u"collectibles"_q] = collectiblesArr;
	out[u"groups"_q] = _cachedStatusGroupsJson;
	out[u"selfStatusUntil"_q] = static_cast<qint64>(
		statuses.automaticClearAt(_session->user()));
	PostJsonEvent("emoji_statuses", ToUtf8Json(out));
}

void CoreBridgeController::SearchEmojiStatuses(
		const QString &query,
		const QString &emoticon,
		const QStringList &emoticons) {
	if (!_session) {
		return;
	}
	if (_emojiStatusSearchReqId) {
		_session->api().request(base::take(_emojiStatusSearchReqId)).cancel();
	}
	const auto q = query.trimmed();
	const auto emo = emoticon.trimmed();
	const auto expectedKey = q + u"\n"_q + emo;
	_emojiStatusSearchQuery = expectedKey;

	QSet<QString> targetEmoticons;
	QSet<EmojiPtr> targetEmojiPtrs;
	const auto addEmoticon = [&](const QString &raw) {
		const auto trimmed = raw.trimmed();
		if (trimmed.isEmpty()) {
			return;
		}
		targetEmoticons.insert(trimmed);
		if (const auto e = Ui::Emoji::Find(trimmed)) {
			targetEmojiPtrs.insert(e);
		}
	};
	addEmoticon(emo);
	for (const auto &entry : emoticons) {
		addEmoticon(entry);
	}
	if (q.isEmpty() && targetEmoticons.isEmpty()) {
		QJsonObject out;
		out[u"query"_q] = q;
		out[u"emoticon"_q] = emo;
		out[u"items"_q] = QJsonArray();
		PostJsonEvent("emoji_status_search_results", ToUtf8Json(out));
		return;
	}

	const auto qEmoji = !q.isEmpty() ? Ui::Emoji::Find(q) : nullptr;
	const auto &stickers = _session->data().stickers();
	const auto &sets = stickers.sets();
	std::vector<uint64> candidateSetIds;
	std::unordered_set<uint64> seenSetIds;
	const auto appendSetOrder = [&](const Data::StickersSetsOrder &order) {
		for (const auto setId : order) {
			if (seenSetIds.insert(setId).second) {
				candidateSetIds.push_back(setId);
			}
		}
	};
	appendSetOrder(stickers.emojiSetsOrder());
	appendSetOrder(stickers.featuredEmojiSetsOrder());
	for (const auto &[setId, setPtr] : sets) {
		if (setPtr && (setPtr->flags & Data::StickersSetFlag::Emoji)) {
			if (seenSetIds.insert(setId).second) {
				candidateSetIds.push_back(setId);
			}
		}
	}

	QJsonArray itemsArr;
	std::unordered_set<DocumentId> seenDocIds;
	for (const auto setId : candidateSetIds) {
		if (itemsArr.size() >= 120) {
			break;
		}
		const auto it = sets.find(setId);
		if (it == sets.end() || !it->second) {
			continue;
		}
		const auto *set = it->second.get();
		if ((set->flags & Data::StickersSetFlag::NotLoaded)
				|| set->stickers.isEmpty()) {
			continue;
		}
		const bool setMatchesQuery = !q.isEmpty()
			&& (set->title.contains(q, Qt::CaseInsensitive)
				|| set->shortName.contains(q, Qt::CaseInsensitive));
		for (const auto *doc : set->stickers) {
			if (itemsArr.size() >= 120) {
				break;
			}
			if (!doc || doc->isNull()) {
				continue;
			}
			const auto *st = doc->sticker();
			const auto alt = st ? st->alt : QString();
			const auto stEmoji = !alt.isEmpty() ? Ui::Emoji::Find(alt) : nullptr;
			const bool queryMatch = !q.isEmpty()
				&& (setMatchesQuery
					|| (!alt.isEmpty()
						&& (alt.contains(q, Qt::CaseInsensitive)
							|| (qEmoji && stEmoji && stEmoji == qEmoji))));
			const bool emoticonMatch = !targetEmoticons.isEmpty()
				&& !alt.isEmpty()
				&& (targetEmoticons.contains(alt)
					|| (stEmoji && targetEmojiPtrs.contains(stEmoji)));
			if (!queryMatch && !emoticonMatch) {
				continue;
			}
			if (!seenDocIds.insert(doc->id).second) {
				continue;
			}
			RegisterDoc(const_cast<DocumentData*>(doc));
			QJsonObject item;
			item[u"docId"_q] = QString::number(static_cast<qulonglong>(doc->id));
			item[u"emoji"_q] = alt;
			item[u"isColored"_q] = doc->emojiUsesTextColor();
			itemsArr.append(item);
		}
	}

	QJsonObject immediateOut;
	immediateOut[u"query"_q] = q;
	immediateOut[u"emoticon"_q] = emo;
	immediateOut[u"items"_q] = itemsArr;
	PostJsonEvent("emoji_status_search_results", ToUtf8Json(immediateOut));

	if (q.isEmpty() && emo.isEmpty()) {
		return;
	}
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	using Flag = MTPmessages_SearchStickers::Flag;
	_emojiStatusSearchReqId = _session->api().request(MTPmessages_SearchStickers(
		MTP_flags(Flag::f_emojis),
		MTP_string(q),
		MTP_string(emo),
		MTP_vector<MTPstring>(ChatHelpers::SearchStickersLangCodes()),
		MTP_int(0),
		MTP_int(80),
		MTP_long(0)
	)).done([
		this,
		alive,
		capturedSession,
		q,
		emo,
		expectedKey,
		mergedItems = std::move(itemsArr),
		seenDocIds = std::move(seenDocIds)
	](const MTPmessages_FoundStickers &result) mutable {
		if (!*alive || _session != capturedSession || !_session) {
			return;
		}
		if (_emojiStatusSearchQuery != expectedKey) {
			return;
		}
		_emojiStatusSearchReqId = 0;
		result.match([&](const MTPDmessages_foundStickers &data) {
			for (const auto &sticker : data.vstickers().v) {
				const auto doc = _session->data().processDocument(sticker);
				if (doc->isNull() || !seenDocIds.insert(doc->id).second) {
					continue;
				}
				RegisterDoc(doc);
				const auto *st = doc->sticker();
				QJsonObject item;
				item[u"docId"_q] = QString::number(
					static_cast<qulonglong>(doc->id));
				item[u"emoji"_q] = st ? st->alt : QString();
				item[u"isColored"_q] = doc->emojiUsesTextColor();
				mergedItems.append(item);
			}
		}, [](const MTPDmessages_foundStickersNotModified &) {
		});
		QJsonObject out;
		out[u"query"_q] = q;
		out[u"emoticon"_q] = emo;
		out[u"items"_q] = mergedItems;
		PostJsonEvent("emoji_status_search_results", ToUtf8Json(out));
	}).fail([this, alive, capturedSession, expectedKey](const MTP::Error &) {
		if (!*alive || _session != capturedSession || !_session) {
			return;
		}
		if (_emojiStatusSearchQuery == expectedKey) {
			_emojiStatusSearchReqId = 0;
		}
	}).handleAllErrors().send();
}

void CoreBridgeController::ToggleCustomEmojiSet(uint64_t setId, bool install) {
	const auto emitResult = [setId, install](bool ok, const QString &error) {
		QJsonObject out;
		out[u"setId"_q] = QString::number(static_cast<qulonglong>(setId));
		out[u"installed"_q] = install;
		out[u"ok"_q] = ok;
		if (!error.isEmpty()) {
			out[u"error"_q] = error;
		}
		PostJsonEvent("sticker_set_install_result", ToUtf8Json(out));
	};
	if (!_session || setId == 0) {
		emitResult(false, u"Invalid custom emoji set"_q);
		return;
	}
	const auto &sets = _session->data().stickers().sets();
	const auto it = sets.find(setId);
	if (it == sets.end() || !it->second) {
		emitResult(false, u"Custom emoji set not found"_q);
		return;
	}
	const uint64_t accessHash = it->second->accessHash;
	const auto inputSet = MTP_inputStickerSetID(
		MTP_long(setId),
		MTP_long(accessHash));
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	if (install) {
		_session->api().request(MTPmessages_InstallStickerSet(
			inputSet,
			MTP_bool(false)
		)).done([this, alive, capturedSession, setId, accessHash, emitResult](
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
			EmitCustomEmojiSets();
			emitResult(true, QString());
		}).fail([alive, emitResult](const MTP::Error &error) {
			if (!*alive) {
				return;
			}
			emitResult(false, error.type());
		}).send();
	} else {
		_session->api().request(MTPmessages_UninstallStickerSet(
			inputSet
		)).done([this, alive, capturedSession, setId, emitResult](
				const MTPBool &) {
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
			_session->api().updateCustomEmoji();
			EmitCustomEmojiSets();
			emitResult(true, QString());
		}).fail([alive, emitResult](const MTP::Error &error) {
			if (!*alive) {
				return;
			}
			emitResult(false, error.type());
		}).send();
	}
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
				continue;
			}
			auto it = _photoViews.find(fullId);
			if (it == _photoViews.end()) {
				continue;
			}
			const bool needArchive = _autoCachePending.contains(fullId);
			const bool needSave = _pendingSavePhotos.contains(fullId);
			const bool wantLarge = fullSize
				|| it->second.fullRequested
				|| needArchive
				|| needSave;
			Image *img = it->second.media->image(Data::PhotoSize::Large);
			if (!img && !wantLarge) {
				img = it->second.media->image(Data::PhotoSize::Thumbnail);
				if (!img && !photo->loading()) {
					img = it->second.media->image(Data::PhotoSize::Small);
				}
			}
			if (img) {
				_autoCachePending.erase(fullId);
				const QByteArray fullJpg = (needArchive || fullSize)
					? EncodePhotoForBridge(img->original(), true)
					: QByteArray();
				if (needArchive && !fullJpg.isEmpty()) {
					FlutterBridge::AyuArchiveMediaBytes(
						static_cast<int64_t>(photo->id),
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
				photosProcessed++;
			} else {
				unready.emplace_back(fullId, fullSize);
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
	}).send();
}

void CoreBridgeController::SaveMediaBatch(
		uint64_t peerIdRaw,
		const std::string &msgIdsCsv,
		const std::string &destDirUtf8) {
	const auto destDir = QString::fromStdString(destDirUtf8).trimmed();
	const auto emitResult = [&](int savedCount, int failedCount, const QJsonArray &paths) {
		QJsonObject out;
		out[u"peerId"_q] = QString::number(static_cast<qulonglong>(peerIdRaw));
		out[u"destDir"_q] = destDir;
		out[u"saved"_q] = savedCount;
		out[u"failed"_q] = failedCount;
		out[u"paths"_q] = paths;
		PostJsonEvent("save_media_batch_result", ToUtf8Json(out));
	};
	if (!_session || peerIdRaw == 0 || destDir.isEmpty()) {
		emitResult(0, 0, QJsonArray());
		return;
	}
	std::vector<int64_t> msgIds;
	for (const auto &part : QString::fromStdString(msgIdsCsv).split(
			QLatin1Char(','),
			Qt::SkipEmptyParts)) {
		bool ok = false;
		const auto id = part.trimmed().toLongLong(&ok);
		if (ok && id > 0) {
			msgIds.push_back(id);
			if (msgIds.size() >= 100) {
				break;
			}
		}
	}
	if (msgIds.empty()) {
		emitResult(0, 0, QJsonArray());
		return;
	}
	QDir().mkpath(destDir);
	const auto makeUniqueDest = [&](QString rawName, int64_t msgId) {
		rawName.replace(QLatin1Char('/'), QLatin1Char('_'));
		rawName.replace(QLatin1Char('\\'), QLatin1Char('_'));
		rawName = rawName.trimmed();
		if (rawName.isEmpty()) {
			rawName = QStringLiteral("media_%1.bin").arg(msgId);
		}
		auto candidate = destDir + QLatin1Char('/') + rawName;
		if (!QFileInfo::exists(candidate)) {
			return candidate;
		}
		const QFileInfo fi(rawName);
		const auto base = fi.completeBaseName();
		const auto ext = fi.suffix().isEmpty()
			? QString()
			: (QLatin1Char('.') + fi.suffix());
		candidate = destDir
			+ QLatin1Char('/')
			+ base
			+ QLatin1Char('_')
			+ QString::number(msgId)
			+ ext;
		int idx = 1;
		while (QFileInfo::exists(candidate)) {
			candidate = destDir
				+ QLatin1Char('/')
				+ base
				+ QLatin1Char('_')
				+ QString::number(msgId)
				+ QLatin1Char('_')
				+ QString::number(idx++)
				+ ext;
		}
		return candidate;
	};
	const auto writeBytes = [&](const QString &dst, const QByteArray &bytes) {
		QFile out(dst);
		if (!out.open(QIODevice::WriteOnly | QIODevice::Truncate)) {
			return false;
		}
		const auto written = out.write(bytes);
		out.close();
		return written == bytes.size();
	};

	int savedCount = 0;
	int failedCount = 0;
	QJsonArray pathsArr;
	for (const auto msgId : msgIds) {
		const auto fullId = FullMsgId(PeerId(peerIdRaw), MsgId(msgId));
		auto *item = _session->data().message(fullId);
		if (!item || !item->media()) {
			const auto deleted = FlutterBridge::AyuLoadDeletedInRange(
				peerIdRaw,
				msgId,
				msgId);
			if (!deleted.empty() && !deleted.front().mediaBlobPath.empty()) {
				const auto src = QString::fromStdString(
					deleted.front().mediaBlobPath);
				if (QFileInfo::exists(src)) {
					const QFileInfo sfi(src);
					const auto dst = makeUniqueDest(
						sfi.fileName(),
						msgId);
					if (QFile::copy(src, dst)) {
						savedCount++;
						pathsArr.append(dst);
						continue;
					}
				}
			}
			failedCount++;
			continue;
		}
		auto *doc = item->media()->document();
		auto *photo = item->media()->photo();
		if (!doc && !photo) {
			if (const auto *wp = item->media()->webpage()) {
				doc = wp->document;
				photo = wp->photo;
			}
		}
		if (doc && !doc->isNull()) {
			const auto src = ResolveDocLocalPath(doc);
			auto rawName = doc->filename().trimmed();
			if (rawName.isEmpty()) {
				rawName = QStringLiteral("doc_%1%2")
					.arg(doc->id)
					.arg(QString::fromStdString(ExtensionForDoc(doc, src)));
			}
			const auto dst = makeUniqueDest(rawName, msgId);
			if (!src.isEmpty() && QFileInfo::exists(src)) {
				if (QFile::copy(src, dst)) {
					savedCount++;
					pathsArr.append(dst);
					continue;
				}
			} else if (const auto view = doc->activeMediaView()) {
				const auto bytes = view->bytes();
				if (!bytes.isEmpty() && writeBytes(dst, bytes)) {
					savedCount++;
					pathsArr.append(dst);
					continue;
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
			}
			failedCount++;
		} else if (photo && !photo->isNull()) {
			auto &entry = TouchPhotoEntry(fullId, photo);
			Image *img = entry.media->image(Data::PhotoSize::Large);
			if (!img) {
				img = entry.media->image(Data::PhotoSize::Small);
			}
			if (!img) {
				img = entry.media->image(Data::PhotoSize::Thumbnail);
			}
			if (img) {
				const auto jpg = EncodePhotoForBridge(img->original(), true);
				const auto dst = makeUniqueDest(
					QStringLiteral("photo_%1.jpg").arg(photo->id),
					msgId);
				if (!jpg.isEmpty() && writeBytes(dst, jpg)) {
					savedCount++;
					pathsArr.append(dst);
					continue;
				}
			} else {
				entry.media->wanted(Data::PhotoSize::Large, fullId);
			}
			failedCount++;
		} else {
			failedCount++;
		}
	}
	emitResult(savedCount, failedCount, pathsArr);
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
