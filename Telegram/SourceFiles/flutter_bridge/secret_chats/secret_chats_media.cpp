#include "flutter_bridge/secret_chats/secret_chats_internal.h"

#include "apiwrap.h"
#include "core/utils.h"
#include "flutter_bridge/secret_chats/secret_crypto.h"
#include "main/main_session.h"
#include "mtproto/facade.h"
#include "mtproto/type_utils.h"

#include <QtCore/QBuffer>
#include <QtCore/QFile>
#include <QtCore/QFileInfo>
#include <QtCore/QJsonObject>
#include <QtCore/QMimeDatabase>
#include <QtGui/QImage>
#include <QtGui/QImageIOHandler>
#include <QtGui/QImageReader>

#include <openssl/crypto.h>
#include <algorithm>
#include <array>
#include <cctype>
#include <cerrno>
#include <cstring>
#include <filesystem>
#include <memory>
#include <string_view>
#include <utility>

#ifdef _WIN32
#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>
#else
#include <fcntl.h>
#include <sys/stat.h>
#include <unistd.h>
#endif // _WIN32

namespace FlutterBridge::SecretChats::Internal {
namespace {

namespace fs = std::filesystem;

constexpr int kPhotoPreScaleDim = 360;
constexpr int kPhotoFullMaxDim = 1280;
constexpr int kPhotoThumbJpegQuality = 60;

fs::path PathFromUtf8(std::string_view utf8) {
	if (utf8.empty()) return {};
	return fs::path(std::u8string_view(
		reinterpret_cast<const char8_t*>(utf8.data()), utf8.size()));
}

std::string PathToUtf8(const fs::path &p) {
	const std::u8string u8 = p.u8string();
	return std::string(reinterpret_cast<const char*>(u8.data()), u8.size());
}

std::string ComputeMd5LowerHex(const uint8_t *data, size_t len) {
	uint8_t digest[16]{};
	hashMd5(data, static_cast<uint32>(len), digest);
	static constexpr char kHex[] = "0123456789abcdef";
	std::string out;
	out.reserve(32);
	for (uint8_t b : digest) {
		out.push_back(kHex[(b >> 4) & 0x0Fu]);
		out.push_back(kHex[b & 0x0Fu]);
	}
	return out;
}

std::string SafeMediaExtension(const std::string &name, const std::string &mime, bool isPhoto) {
	const size_t dot = name.find_last_of('.');
	if (dot != std::string::npos && dot + 1 < name.size() && name.size() - dot - 1 <= 10) {
		std::string ext = name.substr(dot + 1);
		bool valid = !ext.empty();
		for (unsigned char c : ext) {
			if (!std::isalnum(c)) { valid = false; break; }
		}
		if (valid) {
			std::transform(ext.begin(), ext.end(), ext.begin(),
				[](unsigned char c) { return char(std::tolower(c)); });
			return ext;
		}
	}
	if (mime == "image/png") return "png";
	if (mime == "image/webp") return "webp";
	if (mime == "image/gif") return "gif";
	if (mime == "application/pdf") return "pdf";
	if (mime == "video/mp4") return "mp4";
	return isPhoto ? "jpg" : "bin";
}

bool WriteMediaFile0600(const fs::path &target, const uint8_t *data, size_t len) {
	std::error_code ec;
	fs::create_directories(target.parent_path(), ec);
#ifndef _WIN32
	(void)::chmod(target.parent_path().c_str(), 0700);
	fs::path tmp = target;
	tmp += ".tmp";
	const int fd = ::open(tmp.c_str(), O_WRONLY | O_CREAT | O_TRUNC, 0600);
	if (fd < 0) return false;
	(void)::fchmod(fd, 0600);
	for (size_t off = 0; off < len;) {
		const ssize_t n = ::write(fd, data + off, len - off);
		if (n <= 0) {
			if (n < 0 && errno == EINTR) continue;
			::close(fd);
			::unlink(tmp.c_str());
			return false;
		}
		off += size_t(n);
	}
	(void)::fsync(fd);
	::close(fd);
	if (::rename(tmp.c_str(), target.c_str()) != 0) {
		::unlink(tmp.c_str());
		return false;
	}
	return true;
#else
	fs::path tmp = target;
	tmp += L".tmp";
	const HANDLE h = ::CreateFileW(tmp.c_str(), GENERIC_WRITE, 0, nullptr,
		CREATE_ALWAYS, FILE_ATTRIBUTE_NORMAL, nullptr);
	if (h == INVALID_HANDLE_VALUE) return false;
	for (size_t off = 0; off < len;) {
		const DWORD chunk = static_cast<DWORD>((std::min)<size_t>(len - off, 0x40000000u));
		DWORD written = 0;
		if (!::WriteFile(h, data + off, chunk, &written, nullptr) || written == 0) {
			::CloseHandle(h);
			::DeleteFileW(tmp.c_str());
			return false;
		}
		off += static_cast<size_t>(written);
	}
	(void)::FlushFileBuffers(h);
	::CloseHandle(h);
	if (!::MoveFileExW(
			tmp.c_str(),
			target.c_str(),
			MOVEFILE_REPLACE_EXISTING | MOVEFILE_WRITE_THROUGH)) {
		::DeleteFileW(tmp.c_str());
		return false;
	}
	return true;
#endif // !_WIN32
}

fs::path BuildCacheFilePath(uint64_t accountUserId, int32_t chatId, int64_t rid,
		const std::string &name, const std::string &mime, bool isPhoto) {
	const std::string dirUtf8 = StoreMediaDirUtf8();
	if (dirUtf8.empty()) return {};
	const std::string ext = SafeMediaExtension(name, mime, isPhoto);
	const std::string fname = std::to_string(accountUserId) + "_"
		+ std::to_string(chatId) + "_"
		+ std::to_string(static_cast<uint64_t>(rid)) + "." + ext;
	return PathFromUtf8(dirUtf8) / fname;
}

void RemoveCacheBestEffort(const std::string &pathUtf8) {
	if (pathUtf8.empty()) return;
	const std::string dirUtf8 = StoreMediaDirUtf8();
	if (dirUtf8.empty()) return;
	const fs::path p = PathFromUtf8(pathUtf8).lexically_normal();
	const fs::path dir = PathFromUtf8(dirUtf8).lexically_normal();
	std::error_code ec;
#ifdef _WIN32
	const fs::path parent = p.parent_path().lexically_normal();
	const bool sameDir = fs::equivalent(parent, dir, ec);
	if (ec) {
		const std::wstring parentStr = parent.wstring();
		const std::wstring dirStr = dir.wstring();
		if (::CompareStringOrdinal(
				parentStr.c_str(),
				static_cast<int>(parentStr.size()),
				dirStr.c_str(),
				static_cast<int>(dirStr.size()),
				TRUE) != CSTR_EQUAL) {
			return;
		}
		ec.clear();
	} else if (!sameDir) {
		return;
	}
#else
	if (p.parent_path() != dir) return;
#endif // _WIN32
	(void)fs::remove(p, ec);
}

QByteArray EncodePhotoThumbnail(const QImage &src, int32_t &outW, int32_t &outH) {
	outW = 0;
	outH = 0;
	if (src.isNull()) return {};
	const QImage thumb = (src.width() > kPhotoThumbMaxDim || src.height() > kPhotoThumbMaxDim)
		? src.scaled(kPhotoThumbMaxDim, kPhotoThumbMaxDim, Qt::KeepAspectRatio, Qt::SmoothTransformation)
		: src;
	if (thumb.isNull() || thumb.width() <= 0 || thumb.height() <= 0) return {};
	QByteArray jpeg;
	QBuffer buf(&jpeg);
	if (!buf.open(QIODevice::WriteOnly) || !thumb.save(&buf, "JPEG", kPhotoThumbJpegQuality)) {
		return {};
	}
	if (jpeg.isEmpty() || jpeg.size() > kMaxPhotoThumbBytes) return {};
	outW = static_cast<int32_t>(thumb.width());
	outH = static_cast<int32_t>(thumb.height());
	return jpeg;
}

struct MediaDownloadCtx {
	uint64_t accountUserId = 0;
	int32_t chatId = 0;
	int64_t randomId = 0;
	int32_t date = 0;
	int64_t fileId = 0;
	int64_t accessHash = 0;
	int64_t expectedEncSize = 0;
	int64_t plainSize = 0;
	int32_t dcId = 0;
	int migrateRetries = 0;
	std::array<uint8_t, kFileKeySize> key{};
	std::array<uint8_t, kFileKeySize> iv{};
	std::string mediaKind;
	std::string mime;
	std::string name;
	std::string caption;
	std::vector<uint8_t> cipher;

	~MediaDownloadCtx() {
		OPENSSL_cleanse(key.data(), key.size());
		OPENSSL_cleanse(iv.data(), iv.size());
	}
};

void FailMediaDownload(Main::Session *s, const std::shared_ptr<MediaDownloadCtx> &ctx) {
	const std::string text = UnavailableText(ctx->caption);
	UpdateMessageMedia(ctx->chatId, ctx->randomId, {}, {}, {}, {}, 0, text, ctx->accountUserId);
	if (const auto chat = GetChat(ctx->chatId, ctx->accountUserId)) {
		EmitChatUpdated(s, *chat, u"message_media"_q);
	}
}

void DownloadNextChunk(Main::Session *s, uint64_t gen, std::shared_ptr<MediaDownloadCtx> ctx) {
	if (!IsAlive(s, gen)) return;
	const int64_t offset = static_cast<int64_t>(ctx->cipher.size());
	const auto loc = MTP_inputEncryptedFileLocation(
		MTP_long(ctx->fileId), MTP_long(ctx->accessHash));
	const int32_t targetDc = ctx->dcId > 0 ? ctx->dcId : s->mainDcId();
	s->api().request(MTPupload_GetFile(
		MTP_flags(0), loc, MTP_long(offset), MTP_int(static_cast<int32_t>(kMediaChunkSize)))
	).done([s, gen, ctx](const MTPupload_File &res) {
		if (!IsAlive(s, gen)) return;
		bool cdnRedirect = false;
		size_t got = 0;
		res.match([&](const MTPDupload_file &d) {
			const auto &bytes = d.vbytes().v;
			got = static_cast<size_t>(bytes.size());
			const size_t maxAccum = static_cast<size_t>(ctx->expectedEncSize) + kMediaChunkSize;
			if (got > 0 && ctx->cipher.size() <= maxAccum && got <= maxAccum - ctx->cipher.size()) {
				const size_t prev = ctx->cipher.size();
				ctx->cipher.resize(prev + got);
				std::memcpy(ctx->cipher.data() + prev, bytes.constData(), got);
			}
		}, [&](const MTPDupload_fileCdnRedirect &) {
			cdnRedirect = true;
		});
		if (cdnRedirect) { FailMediaDownload(s, ctx); return; }
		const bool done = (got == 0)
			|| (got < kMediaChunkSize)
			|| (static_cast<int64_t>(ctx->cipher.size()) >= ctx->expectedEncSize);
		if (!done) { DownloadNextChunk(s, gen, ctx); return; }
		if (static_cast<int64_t>(ctx->cipher.size()) < ctx->expectedEncSize
			|| ctx->expectedEncSize <= 0
			|| ctx->expectedEncSize > kMaxDownloadMediaBytes
			|| (ctx->expectedEncSize % int64_t(kAesBlock)) != 0) {
			FailMediaDownload(s, ctx);
			return;
		}
		const size_t encLen = static_cast<size_t>(ctx->expectedEncSize);
		std::vector<uint8_t> plain(encLen);
		MTP::aesIgeDecryptRaw(ctx->cipher.data(), plain.data(), static_cast<uint32>(encLen),
			ctx->key.data(), ctx->iv.data());
		const size_t outLen = (ctx->plainSize > 0 && ctx->plainSize <= ctx->expectedEncSize)
			? static_cast<size_t>(ctx->plainSize)
			: (ctx->plainSize == 0 ? 0 : encLen);
		const fs::path cachePath = BuildCacheFilePath(
			ctx->accountUserId, ctx->chatId, ctx->randomId, ctx->name, ctx->mime, ctx->mediaKind == "photo");
		const bool saved = !cachePath.empty() && WriteMediaFile0600(cachePath, plain.data(), outLen);
		OPENSSL_cleanse(plain.data(), plain.size());
		if (!saved) { FailMediaDownload(s, ctx); return; }
		const std::string savedUtf8 = PathToUtf8(cachePath);
		if (!UpdateMessageMedia(ctx->chatId, ctx->randomId, ctx->mediaKind, savedUtf8,
				ctx->mime, ctx->name, static_cast<int64_t>(outLen), ctx->caption, ctx->accountUserId)) {
			RemoveCacheBestEffort(savedUtf8);
			return;
		}
		if (const auto chat = GetChat(ctx->chatId, ctx->accountUserId)) {
			EmitChatUpdated(s, *chat, u"message_media"_q);
		}
	}).fail([s, gen, ctx](const MTP::Error &error) {
		if (!IsAlive(s, gen)) return;
		const QString type = error.type();
		if (type.startsWith(u"FILE_MIGRATE_"_q) && ctx->migrateRetries < kMaxFileMigrateRetries) {
			bool ok = false;
			const int32_t nextDc = type.mid(13).toInt(&ok);
			if (ok && nextDc > 0) {
				ctx->dcId = nextDc;
				ctx->migrateRetries += 1;
				DownloadNextChunk(s, gen, ctx);
				return;
			}
		}
		FailMediaDownload(s, ctx);
	}).toDC(MTP::downloadDcId(targetDc, 0)).send();
}

struct MediaUploadCtx {
	QString action;
	int32_t chatId = 0;
	int64_t randomId = 0;
	int64_t fileId = 0;
	int64_t replyTo = 0;
	bool silent = false;
	bool isPhoto = false;
	bool useBig = false;
	int32_t w = 0;
	int32_t h = 0;
	int32_t thumbW = 0;
	int32_t thumbH = 0;
	int32_t plainSize = 0;
	int32_t partsCount = 0;
	int32_t nextPart = 0;
	int32_t keyFingerprint = 0;
	std::array<uint8_t, kFileKeySize> key{};
	std::array<uint8_t, kFileKeySize> iv{};
	std::vector<uint8_t> thumbBytes;
	std::string md5Hex;
	std::string mime;
	std::string name;
	std::string caption;
	std::string cachePathUtf8;
	bool committed = false;
	std::vector<uint8_t> cipher;

	~MediaUploadCtx() {
		OPENSSL_cleanse(key.data(), key.size());
		OPENSSL_cleanse(iv.data(), iv.size());
		if (!committed && !cachePathUtf8.empty()) {
			RemoveCacheBestEffort(cachePathUtf8);
		}
	}
};

void FinalizeMediaUpload(Main::Session *s, uint64_t gen, const std::shared_ptr<MediaUploadCtx> &ctx) {
	if (!IsAlive(s, gen)) {
		RemoveCacheBestEffort(ctx->cachePathUtf8);
		return;
	}
	const uint64_t acctId = s->userId().bare;
	const auto chatOpt = GetChat(ctx->chatId, acctId);
	if (!chatOpt || !chatOpt->hasAuthKey || chatOpt->state != "ready") {
		RemoveCacheBestEffort(ctx->cachePathUtf8);
		EmitResult(ctx->action, ctx->chatId, false, u"CHAT_NOT_READY"_q, ctx->randomId);
		return;
	}
	auto chat = *chatOpt;
	chat.accountUserId = acctId;
	const bytes::const_span keySpan(reinterpret_cast<const gsl::byte*>(ctx->key.data()), ctx->key.size());
	const bytes::const_span ivSpan(reinterpret_cast<const gsl::byte*>(ctx->iv.data()), ctx->iv.size());
	const bytes::const_span thumbSpan = ctx->thumbBytes.empty()
		? bytes::const_span()
		: bytes::const_span(reinterpret_cast<const gsl::byte*>(ctx->thumbBytes.data()), ctx->thumbBytes.size());
	// Encrypt before reserving out_seq_no so local encryption failure leaves no gap.
	const bytes::vector plainTl = ctx->isPhoto
		? BuildDecryptedPhotoLayer73(SeqIn(chat), SeqOut(chat), ctx->randomId, chat.ttlSeconds,
			ctx->w, ctx->h, ctx->plainSize, keySpan, ivSpan, ctx->caption, ctx->replyTo,
			thumbSpan, ctx->thumbW, ctx->thumbH)
		: BuildDecryptedDocumentLayer73(SeqIn(chat), SeqOut(chat), ctx->randomId, chat.ttlSeconds,
			ctx->mime, ctx->name, ctx->plainSize, keySpan, ivSpan, ctx->w, ctx->h, ctx->caption, ctx->replyTo);
	const auto wire = EncryptPayload(chat.authKey, chat.isAdmin, plainTl);
	if (wire.empty()) {
		RemoveCacheBestEffort(ctx->cachePathUtf8);
		EmitResult(ctx->action, ctx->chatId, false, u"ENCRYPT_FAILED"_q, ctx->randomId);
		return;
	}
	if (!ReserveOutSeqNo(ctx->chatId, acctId)) {
		RemoveCacheBestEffort(ctx->cachePathUtf8);
		EmitResult(ctx->action, ctx->chatId, false, u"SEQ_RESERVE_FAILED"_q, ctx->randomId);
		return;
	}
	const MTPInputEncryptedFile inputFile = ctx->useBig
		? MTP_inputEncryptedFileBigUploaded(MTP_long(ctx->fileId), MTP_int(ctx->partsCount), MTP_int(ctx->keyFingerprint))
		: MTP_inputEncryptedFileUploaded(MTP_long(ctx->fileId), MTP_int(ctx->partsCount),
			MTP_string(QString::fromStdString(ctx->md5Hex)), MTP_int(ctx->keyFingerprint));
	using Flag = MTPmessages_SendEncryptedFile::Flag;
	s->api().request(MTPmessages_SendEncryptedFile(
		MTP_flags(ctx->silent ? Flag::f_silent : Flag(0)),
		MTP_inputEncryptedChat(MTP_int(chat.chatId), MTP_long(chat.accessHash)),
		MTP_long(ctx->randomId), MTP_bytes(wire), inputFile)
	).done([s, gen, ctx, chat, acctId](const MTPmessages_SentEncryptedMessage &res) {
		if (!IsAlive(s, gen)) {
			RemoveCacheBestEffort(ctx->cachePathUtf8);
			return;
		}
		const int32_t date = SentDate(res);
		auto cur = GetChat(ctx->chatId, acctId).value_or(chat);
		cur.updatedAt = std::max<int64_t>(cur.updatedAt, date);
		UpsertChat(cur);
		SecretMessageRecord m;
		m.randomId = ctx->randomId; m.chatId = ctx->chatId; m.fromSelf = true;
		m.text = ctx->caption; m.replyToRandomId = ctx->replyTo; m.date = date;
		m.ttlSeconds = cur.ttlSeconds; m.mediaKind = ctx->isPhoto ? "photo" : "file";
		m.mediaPath = ctx->cachePathUtf8; m.mediaMime = ctx->mime;
		m.mediaName = ctx->name; m.mediaSize = ctx->plainSize;
		ctx->committed = InsertMessage(m);
		EmitChatUpdated(s, cur, u"message"_q, &m);
		EmitResult(ctx->action, ctx->chatId, true, QString(), ctx->randomId);
	}).fail([s, gen, ctx](const MTP::Error &error) {
		RemoveCacheBestEffort(ctx->cachePathUtf8);
		if (!IsAlive(s, gen)) return;
		EmitResult(ctx->action, ctx->chatId, false, error.type(), ctx->randomId);
	}).send();
}

void UploadNextMediaPart(Main::Session *s, uint64_t gen, std::shared_ptr<MediaUploadCtx> ctx) {
	if (!IsAlive(s, gen)) {
		RemoveCacheBestEffort(ctx->cachePathUtf8);
		return;
	}
	if (ctx->nextPart >= ctx->partsCount) {
		FinalizeMediaUpload(s, gen, ctx);
		return;
	}
	const int32_t part = ctx->nextPart;
	const size_t offset = static_cast<size_t>(part) * kMediaChunkSize;
	const size_t chunkLen = std::min(kMediaChunkSize, ctx->cipher.size() - offset);
	bytes::vector chunk(chunkLen);
	std::memcpy(chunk.data(), ctx->cipher.data() + offset, chunkLen);
	auto onDone = [s, gen, ctx](const MTPBool &ok) {
		if (!IsAlive(s, gen)) {
			RemoveCacheBestEffort(ctx->cachePathUtf8);
			return;
		}
		if (!mtpIsTrue(ok)) {
			RemoveCacheBestEffort(ctx->cachePathUtf8);
			EmitResult(ctx->action, ctx->chatId, false, u"UPLOAD_PART_REJECTED"_q, ctx->randomId);
			return;
		}
		ctx->nextPart += 1;
		UploadNextMediaPart(s, gen, ctx);
	};
	auto onFail = [s, gen, ctx](const MTP::Error &error) {
		RemoveCacheBestEffort(ctx->cachePathUtf8);
		if (!IsAlive(s, gen)) return;
		EmitResult(ctx->action, ctx->chatId, false, error.type(), ctx->randomId);
	};
	if (ctx->useBig) {
		s->api().request(MTPupload_SaveBigFilePart(
			MTP_long(ctx->fileId), MTP_int(part), MTP_int(ctx->partsCount), MTP_bytes(chunk))
		).done(std::move(onDone)).fail(std::move(onFail)).send();
	} else {
		s->api().request(MTPupload_SaveFilePart(
			MTP_long(ctx->fileId), MTP_int(part), MTP_bytes(chunk))
		).done(std::move(onDone)).fail(std::move(onFail)).send();
	}
}

} // namespace

int32_t ComputeFileKeyFingerprint(const uint8_t *key, const uint8_t *iv) {
	uint8_t combined[kFileKeySize * 2];
	std::memcpy(combined, key, kFileKeySize);
	std::memcpy(combined + kFileKeySize, iv, kFileKeySize);
	uint8_t digest[16]{};
	hashMd5(combined, sizeof(combined), digest);
	OPENSSL_cleanse(combined, sizeof(combined));
	const uint32_t fp = uint32_t(digest[0] ^ digest[4])
		| (uint32_t(digest[1] ^ digest[5]) << 8)
		| (uint32_t(digest[2] ^ digest[6]) << 16)
		| (uint32_t(digest[3] ^ digest[7]) << 24);
	return static_cast<int32_t>(fp);
}

std::string SanitizeFileName(const std::string &raw, const std::string &fallback) {
	const size_t slash = raw.find_last_of("/\\");
	std::string base = (slash == std::string::npos) ? raw : raw.substr(slash + 1);
	std::string clean;
	clean.reserve(std::min<size_t>(base.size(), 120));
	for (unsigned char ch : base) {
		if (ch < 0x20 || ch == '/' || ch == '\\' || ch == ':' || ch == '*'
			|| ch == '?' || ch == '"' || ch == '<' || ch == '>' || ch == '|') {
			clean.push_back('_');
		} else {
			clean.push_back(static_cast<char>(ch));
		}
	}
	if (clean.size() > 120) {
		size_t cut = 120;
		while (cut > 0 && (static_cast<unsigned char>(clean[cut]) & 0xC0u) == 0x80u) --cut;
		clean.resize(cut);
	}
	if (clean.empty() || clean == "." || clean == "..") return fallback;
	return clean;
}

std::string UnavailableText(const std::string &caption) {
	static constexpr const char *kTag = "[Encrypted media unavailable]";
	return caption.empty() ? std::string(kTag) : (caption + "\n" + kTag);
}

void StartEncryptedMediaDownload(
		Main::Session *s, uint64_t gen, const SecretChatRecord &chat,
		int64_t rid, int32_t date, const EncryptedFileRef &encFile, const DecryptedMediaInfo &media) {
	if (!s || media.key.size() != kFileKeySize || media.iv.size() != kFileKeySize
		|| encFile.size <= 0 || encFile.size > kMaxDownloadMediaBytes
		|| (encFile.size % int64_t(kAesBlock)) != 0
		|| media.size < 0 || media.size > encFile.size) {
		return;
	}
	auto ctx = std::make_shared<MediaDownloadCtx>();
	ctx->accountUserId = chat.accountUserId ? chat.accountUserId : s->userId().bare;
	ctx->chatId = chat.chatId; ctx->randomId = rid; ctx->date = date;
	ctx->fileId = encFile.id; ctx->accessHash = encFile.accessHash;
	ctx->expectedEncSize = encFile.size; ctx->plainSize = media.size;
	ctx->dcId = encFile.dcId;
	std::memcpy(ctx->key.data(), media.key.data(), kFileKeySize);
	std::memcpy(ctx->iv.data(), media.iv.data(), kFileKeySize);
	ctx->mediaKind = (media.kind == DecryptedMediaKind::Photo) ? "photo" : "file";
	ctx->mime = media.mimeType.empty()
		? (ctx->mediaKind == "photo" ? "image/jpeg" : "application/octet-stream")
		: media.mimeType;
	ctx->name = SanitizeFileName(media.fileName, ctx->mediaKind == "photo" ? "photo.jpg" : "file");
	ctx->caption = media.caption;
	ctx->cipher.reserve(static_cast<size_t>(encFile.size));
	DownloadNextChunk(s, gen, std::move(ctx));
}

void HandleSendMedia(Main::Session *s, uint64_t gen, const QString &action, const QJsonObject &obj) {
	const int32_t chatId = ParseChatId(obj);
	const QString path = obj.value(u"path"_q).toString().trimmed();
	const std::string caption = obj.value(u"caption"_q).toString().toStdString();
	const int64_t replyTo = ParseI64(obj, u"replyToRandomId"_q);
	const bool silent = obj.value(u"silent"_q).toBool(false);
	const auto chatOpt = GetChat(chatId, s ? s->userId().bare : 0ULL);
	if (!chatOpt || !chatOpt->hasAuthKey || chatOpt->state != "ready") {
		EmitResult(action, chatId, false, u"CHAT_NOT_READY"_q);
		return;
	}
	if (path.isEmpty()) { EmitResult(action, chatId, false, u"EMPTY_PATH"_q); return; }
	const QFileInfo fi(path);
	if (!fi.exists() || !fi.isFile() || !fi.isReadable()) {
		EmitResult(action, chatId, false, u"FILE_NOT_FOUND"_q);
		return;
	}
	const qint64 rawSize = fi.size();
	if (rawSize <= 0) { EmitResult(action, chatId, false, u"EMPTY_FILE"_q); return; }
	if (rawSize > kMaxUploadMediaBytes) {
		EmitResult(action, chatId, false, u"FILE_TOO_LARGE"_q);
		return;
	}
	QFile f(path);
	if (!f.open(QIODevice::ReadOnly)) {
		EmitResult(action, chatId, false, u"FILE_OPEN_FAILED"_q);
		return;
	}
	size_t plainSize = static_cast<size_t>(rawSize);
	size_t pad = (kAesBlock - (plainSize % kAesBlock)) % kAesBlock;
	std::vector<uint8_t> padded(plainSize + pad);
	const qint64 nRead = f.read(reinterpret_cast<char*>(padded.data()), rawSize);
	f.close();
	if (nRead != rawSize) {
		OPENSSL_cleanse(padded.data(), padded.size());
		EmitResult(action, chatId, false, u"FILE_READ_FAILED"_q);
		return;
	}

	const QString mimeQ = QMimeDatabase().mimeTypeForFile(fi).name();
	std::string mime = mimeQ.isEmpty() ? std::string("application/octet-stream") : mimeQ.toStdString();
	std::string name = SanitizeFileName(fi.fileName().toStdString(), "file");
	const QString extLower = fi.suffix().toLower();
	const bool isJpeg = (extLower == u"jpg"_q || extLower == u"jpeg"_q || mimeQ == u"image/jpeg"_q);
	const bool rasterExt = (isJpeg
		|| extLower == u"png"_q || extLower == u"webp"_q || extLower == u"bmp"_q);
	bool isPhoto = obj.contains(u"asPhoto"_q) ? obj.value(u"asPhoto"_q).toBool(false) : rasterExt;
	int32_t w = 0, h = 0;
	QByteArray thumbJpeg;
	int32_t thumbW = 0, thumbH = 0;
	if (isPhoto) {
		QImageReader reader(path);
		reader.setAutoTransform(true);
		const QSize sz = reader.size();
		if (sz.isValid() && sz.width() > 0 && sz.height() > 0) {
			w = static_cast<int32_t>(sz.width());
			h = static_cast<int32_t>(sz.height());
			if (reader.transformation() & QImageIOHandler::TransformationRotate90) {
				std::swap(w, h);
			}
			// Pre-scale thumbnail separately so non-JPEG photos stay capped at 1280px instead of 360px.
			const int maxDim = isJpeg ? kPhotoPreScaleDim : kPhotoFullMaxDim;
			if (sz.width() > maxDim || sz.height() > maxDim) {
				const QSize preScale = sz.scaled(maxDim, maxDim, Qt::KeepAspectRatio);
				if (preScale.width() > 0 && preScale.height() > 0) {
					reader.setScaledSize(preScale);
				}
			}
			const QImage decoded = reader.read();
			if (decoded.isNull()) {
				isPhoto = false;
			} else {
				const QImage thumbSrc = (decoded.width() > kPhotoPreScaleDim || decoded.height() > kPhotoPreScaleDim)
					? decoded.scaled(kPhotoPreScaleDim, kPhotoPreScaleDim, Qt::KeepAspectRatio, Qt::SmoothTransformation)
					: decoded;
				thumbJpeg = EncodePhotoThumbnail(thumbSrc, thumbW, thumbH);
				if (!isJpeg) {
					QByteArray jpegBytes;
					QBuffer buf(&jpegBytes);
					if (buf.open(QIODevice::WriteOnly)
							&& decoded.save(&buf, "JPEG", 88)
							&& !jpegBytes.isEmpty()
							&& jpegBytes.size() <= kMaxUploadMediaBytes) {
						OPENSSL_cleanse(padded.data(), padded.size());
						plainSize = static_cast<size_t>(jpegBytes.size());
						pad = (kAesBlock - (plainSize % kAesBlock)) % kAesBlock;
						padded.assign(plainSize + pad, 0);
						std::memcpy(padded.data(), jpegBytes.constData(), plainSize);
						w = static_cast<int32_t>(decoded.width());
						h = static_cast<int32_t>(decoded.height());
						mime = "image/jpeg";
						const QString baseName = fi.completeBaseName().isEmpty()
							? u"photo"_q
							: fi.completeBaseName();
						name = SanitizeFileName((baseName + u".jpg"_q).toStdString(), "photo.jpg");
					} else {
						isPhoto = false;
					}
				}
			}
		} else {
			isPhoto = false;
		}
	}
	if (pad > 0) {
		RandomBytes(bytes::make_span(reinterpret_cast<gsl::byte*>(padded.data() + plainSize), pad));
	}

	auto ctx = std::make_shared<MediaUploadCtx>();
	ctx->action = action; ctx->chatId = chatId; ctx->randomId = RandomInt64();
	ctx->fileId = RandomInt64(); ctx->replyTo = replyTo; ctx->silent = silent;
	ctx->isPhoto = isPhoto; ctx->w = w; ctx->h = h;
	ctx->thumbW = thumbW; ctx->thumbH = thumbH;
	if (!thumbJpeg.isEmpty()) {
		ctx->thumbBytes.assign(
			reinterpret_cast<const uint8_t*>(thumbJpeg.constData()),
			reinterpret_cast<const uint8_t*>(thumbJpeg.constData()) + thumbJpeg.size());
	}
	ctx->plainSize = static_cast<int32_t>(plainSize);
	ctx->mime = mime; ctx->name = isPhoto ? SanitizeFileName(name, "photo.jpg") : name;
	ctx->caption = caption;

	const uint64_t acctId = chatOpt->accountUserId
		? chatOpt->accountUserId
		: (s ? s->userId().bare : 0ULL);
	const fs::path cachePath = BuildCacheFilePath(
		acctId, chatId, ctx->randomId, ctx->name, ctx->mime, isPhoto);
	if (cachePath.empty() || !WriteMediaFile0600(cachePath, padded.data(), plainSize)) {
		OPENSSL_cleanse(padded.data(), padded.size());
		EmitResult(action, chatId, false, u"CACHE_WRITE_FAILED"_q);
		return;
	}
	ctx->cachePathUtf8 = PathToUtf8(cachePath);

	RandomBytes(bytes::make_span(reinterpret_cast<gsl::byte*>(ctx->key.data()), ctx->key.size()));
	RandomBytes(bytes::make_span(reinterpret_cast<gsl::byte*>(ctx->iv.data()), ctx->iv.size()));
	ctx->keyFingerprint = ComputeFileKeyFingerprint(ctx->key.data(), ctx->iv.data());
	ctx->cipher.resize(padded.size());
	MTP::aesIgeEncryptRaw(padded.data(), ctx->cipher.data(), static_cast<uint32>(padded.size()),
		ctx->key.data(), ctx->iv.data());
	OPENSSL_cleanse(padded.data(), padded.size());

	ctx->useBig = ctx->cipher.size() > static_cast<size_t>(kBigFileThreshold);
	ctx->partsCount = static_cast<int32_t>((ctx->cipher.size() + kMediaChunkSize - 1) / kMediaChunkSize);
	if (!ctx->useBig) ctx->md5Hex = ComputeMd5LowerHex(ctx->cipher.data(), ctx->cipher.size());
	UploadNextMediaPart(s, gen, std::move(ctx));
}

} // namespace FlutterBridge::SecretChats::Internal
