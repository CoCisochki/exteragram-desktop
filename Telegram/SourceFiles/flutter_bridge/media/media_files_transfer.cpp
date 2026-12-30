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

void EmitMediaError(const char *action, const char *error) {
	QJsonObject res;
	res[u"ok"_q] = false;
	res[u"action"_q] = QString::fromLatin1(action);
	res[u"error"_q] = QString::fromLatin1(error);
	PostJsonEvent("wave5_action_result", ToUtf8Json(res));
}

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
