#include "flutter_bridge/secret_chats/secret_tl.h"

#include "flutter_bridge/secret_chats/secret_crypto.h"

#include <openssl/crypto.h>
#include <cstring>

namespace FlutterBridge::SecretChats {
namespace {

constexpr uint32_t kCtorVector = 0x1cb5c415u;
constexpr uint32_t kCtorLayer = 0x1be31789u;
constexpr uint32_t kCtorMsg73 = 0x91cc4674u;
constexpr uint32_t kCtorMsg46 = 0x36b091deu;
constexpr uint32_t kCtorMsg17 = 0x204d3878u;
constexpr uint32_t kCtorService = 0x73164160u;
constexpr uint32_t kCtorMediaEmpty = 0x089f5c4au;
constexpr uint32_t kCtorMediaPhoto73 = 0xf1fa8d78u;
constexpr uint32_t kCtorMediaPhotoLegacy = 0x32798a8cu;
constexpr uint32_t kCtorMediaDocument73 = 0x7afe8ae2u;
constexpr uint32_t kCtorMediaDocumentLegacy = 0xb095434bu;

constexpr uint32_t kCtorAttrFilename = 0x15590068u;
constexpr uint32_t kCtorAttrImageSize = 0x6c37c15cu;
constexpr uint32_t kCtorAttrAnimated = 0x11b58939u;
constexpr uint32_t kCtorAttrHasStickers = 0x9801d2f7u;
constexpr uint32_t kCtorAttrAudio17 = 0x051448e5u;
constexpr uint32_t kCtorAttrAudio45 = 0xded218e0u;
constexpr uint32_t kCtorAttrAudio = 0x9852f9c6u;
constexpr uint32_t kCtorAttrVideo23 = 0x5910cccbu;
constexpr uint32_t kCtorAttrVideo66 = 0x0ef02ce6u;
constexpr uint32_t kCtorAttrSticker23 = 0xfb0a5727u;
constexpr uint32_t kCtorAttrSticker45 = 0x3a556302u;
constexpr uint32_t kCtorAttrSticker = 0x6319d612u;

constexpr uint32_t kCtorStickerSetEmpty = 0xffb62b95u;
constexpr uint32_t kCtorStickerSetId = 0x9de7a269u;
constexpr uint32_t kCtorStickerSetShortName = 0x861cc8a0u;
constexpr uint32_t kCtorStickerSetDice = 0xe67f520eu;
constexpr uint32_t kCtorMaskCoords = 0xaed6dbb2u;
constexpr size_t kSecretMediaKeySize = 32;

constexpr uint32_t kActSetTtl = 0xa1733aecu;
constexpr uint32_t kActDelete = 0x65614304u;
constexpr uint32_t kActFlush = 0x6719e45cu;
constexpr uint32_t kActNotifyLayer = 0xf3048883u;
constexpr uint32_t kActNoop = 0xa82fdd63u;
constexpr uint32_t kActScreenshot = 0x8ac1f475u;

constexpr uint32_t kFlagReply = 1u << 3;
constexpr uint32_t kFlagEntities = 1u << 7;
constexpr uint32_t kFlagMedia = 1u << 9;
constexpr uint32_t kFlagViaBot = 1u << 11;
constexpr uint32_t kFlagGrouped = 1u << 17;

constexpr size_t kMaxTlBytes = 4 * 1024 * 1024;
constexpr uint32_t kMaxVecCount = 1024;

class TlWriter final {
public:
	void u32(uint32_t v) {
		for (int i = 0; i < 4; ++i) _b.push_back(gsl::byte((v >> (i * 8)) & 0xFFu));
	}
	void i32(int32_t v) { u32(static_cast<uint32_t>(v)); }
	void i64(int64_t v) {
		const auto u = static_cast<uint64_t>(v);
		u32(uint32_t(u));
		u32(uint32_t(u >> 32));
	}
	void bytes(const uint8_t *d, size_t n) {
		const size_t h = (n <= 253) ? 1 : 4;
		if (n <= 253) {
			_b.push_back(gsl::byte(n));
		} else {
			_b.push_back(gsl::byte(0xFEu));
			_b.push_back(gsl::byte(n & 0xFFu));
			_b.push_back(gsl::byte((n >> 8) & 0xFFu));
			_b.push_back(gsl::byte((n >> 16) & 0xFFu));
		}
		if (n && d) {
			const size_t off = _b.size();
			_b.resize(off + n);
			std::memcpy(_b.data() + off, d, n);
		}
		const size_t pad = (4 - ((h + n) % 4)) % 4;
		for (size_t i = 0; i < pad; ++i) _b.push_back(gsl::byte{});
	}
	void str(const std::string &s) {
		bytes(reinterpret_cast<const uint8_t*>(s.data()), s.size());
	}
	void i64Vec(const std::vector<int64_t> &ids) {
		u32(kCtorVector);
		i32(int32_t(ids.size()));
		for (const auto id : ids) i64(id);
	}
	bytes::vector take() { return std::move(_b); }

private:
	bytes::vector _b;
};

class TlReader final {
public:
	explicit TlReader(bytes::const_span s)
		: _d(reinterpret_cast<const uint8_t*>(s.data())), _n(s.size()) {}

	bool u32(uint32_t &out) {
		if (_n - _p < 4) return false;
		out = uint32_t(_d[_p]) | (uint32_t(_d[_p + 1]) << 8)
			| (uint32_t(_d[_p + 2]) << 16) | (uint32_t(_d[_p + 3]) << 24);
		_p += 4;
		return true;
	}
	bool i32(int32_t &out) {
		uint32_t v = 0;
		if (!u32(v)) return false;
		out = static_cast<int32_t>(v);
		return true;
	}
	bool i64(int64_t &out) {
		uint32_t lo = 0, hi = 0;
		if (!u32(lo) || !u32(hi)) return false;
		out = static_cast<int64_t>(uint64_t(lo) | (uint64_t(hi) << 32));
		return true;
	}
	bool bytes(std::string &out) {
		if (_n - _p < 1) return false;
		const uint8_t f = _d[_p];
		size_t len = 0, hdr = 1;
		if (f <= 253) {
			len = f;
		} else if (f == 254 && _n - _p >= 4) {
			len = size_t(_d[_p + 1]) | (size_t(_d[_p + 2]) << 8) | (size_t(_d[_p + 3]) << 16);
			hdr = 4;
		} else {
			return false;
		}
		if (len > kMaxTlBytes) return false;
		const size_t pad = (4 - ((hdr + len) % 4)) % 4;
		if (_n - _p < hdr + len + pad) return false;
		out.assign(reinterpret_cast<const char*>(_d + _p + hdr), len);
		_p += hdr + len + pad;
		return true;
	}
	bool skipBytes() { std::string t; return bytes(t); }
	bool skipRaw(size_t count) {
		if (_n - _p < count) return false;
		_p += count;
		return true;
	}
	bool secretBytes(std::vector<uint8_t> &out) {
		std::string t;
		if (!bytes(t)) return false;
		out.assign(reinterpret_cast<const uint8_t*>(t.data()),
			reinterpret_cast<const uint8_t*>(t.data()) + t.size());
		if (!t.empty()) OPENSSL_cleanse(t.data(), t.size());
		return true;
	}
	bool skipInputStickerSet() {
		uint32_t c = 0;
		if (!u32(c)) return false;
		switch (c) {
		case kCtorStickerSetEmpty: return true;
		case kCtorStickerSetId: return skipRaw(16);
		case kCtorStickerSetShortName:
		case kCtorStickerSetDice: return skipBytes();
		case 0x028703c8u: case 0x0cde3739u: case 0xc88b3b02u: case 0x04c4d4ceu:
		case 0x29d0f5eeu: case 0x44c1f8e9u: case 0x49748553u: case 0x1cf671a0u:
			return true;
		default: return false;
		}
	}
	bool skipMaskCoords() {
		uint32_t c = 0;
		return u32(c) && c == kCtorMaskCoords && skipRaw(28);
	}
	bool readDocAttributes(DecryptedMediaInfo &media) {
		uint32_t ctor = 0;
		int32_t cnt = 0;
		if (!u32(ctor) || ctor != kCtorVector || !i32(cnt)) return false;
		if (cnt < 0 || uint32_t(cnt) > kMaxVecCount) return false;
		for (int32_t i = 0; i < cnt; ++i) {
			uint32_t ac = 0;
			if (!u32(ac)) return false;
			switch (ac) {
			case kCtorAttrFilename:
				if (!bytes(media.fileName)) return false;
				break;
			case kCtorAttrImageSize:
				if (!i32(media.w) || !i32(media.h)) return false;
				break;
			case kCtorAttrAnimated:
			case kCtorAttrHasStickers:
			case kCtorAttrSticker23:
				break;
			case kCtorAttrAudio17: {
				int32_t dur = 0;
				if (!i32(dur)) return false;
			} break;
			case kCtorAttrAudio45: {
				int32_t dur = 0;
				if (!i32(dur) || !skipBytes() || !skipBytes()) return false;
			} break;
			case kCtorAttrAudio: {
				uint32_t f = 0;
				int32_t dur = 0;
				if (!u32(f) || !i32(dur)) return false;
				if ((f & 1u) && !skipBytes()) return false;
				if ((f & 2u) && !skipBytes()) return false;
				if ((f & 4u) && !skipBytes()) return false;
			} break;
			case kCtorAttrVideo23: {
				int32_t dur = 0;
				if (!i32(dur) || !i32(media.w) || !i32(media.h)) return false;
			} break;
			case kCtorAttrVideo66: {
				uint32_t f = 0;
				int32_t dur = 0;
				if (!u32(f) || !i32(dur) || !i32(media.w) || !i32(media.h)) return false;
			} break;
			case kCtorAttrSticker45:
				if (!skipBytes() || !skipInputStickerSet()) return false;
				break;
			case kCtorAttrSticker: {
				uint32_t f = 0;
				if (!u32(f) || !skipBytes() || !skipInputStickerSet()) return false;
				if ((f & 1u) && !skipMaskCoords()) return false;
			} break;
			default:
				return false;
			}
		}
		return true;
	}

	bool i64Vec(std::vector<int64_t> &out) {
		uint32_t ctor = 0;
		int32_t cnt = 0;
		if (!u32(ctor) || ctor != kCtorVector || !i32(cnt)) return false;
		if (cnt < 0 || uint32_t(cnt) > kMaxVecCount || _n - _p < size_t(cnt) * 8) return false;
		out.clear();
		out.reserve(size_t(cnt));
		for (int32_t i = 0; i < cnt; ++i) {
			int64_t v = 0;
			if (!i64(v)) return false;
			out.push_back(v);
		}
		return true;
	}

	bool skipEntities() {
		uint32_t ctor = 0;
		int32_t cnt = 0;
		if (!u32(ctor) || ctor != kCtorVector || !i32(cnt)) return false;
		if (cnt < 0 || uint32_t(cnt) > kMaxVecCount) return false;
		for (int32_t i = 0; i < cnt; ++i) {
			uint32_t ec = 0; int32_t off = 0, len = 0;
			if (!u32(ec) || !i32(off) || !i32(len)) return false;
			switch (ec) {
			case 0xbb92ba95u: case 0xfa04579du: case 0x6f635b0du: case 0x6cef8ac7u:
			case 0x6ed02538u: case 0x64e475c2u: case 0xbd610bc9u: case 0x826f8b60u:
			case 0x28a20571u: case 0x9b69e34bu: case 0x4c5b8c9du: case 0x9c4e7e8bu:
			case 0xbf0693d4u: case 0x02061a6bu: case 0x32ca960fu: break;
			case 0x73924be0u: case 0x76a6d327u:
				if (!skipBytes()) return false;
				break;
			case 0x352dca58u: { int32_t uid = 0; if (!i32(uid)) return false; } break;
			case 0xc8bda9e7u: { int64_t did = 0; if (!i64(did)) return false; } break;
			default: return false;
			}
		}
		return true;
	}

private:
	const uint8_t *_d = nullptr;
	size_t _n = 0;
	size_t _p = 0;
};

void WriteLayer(TlWriter &w, int32_t inSeq, int32_t outSeq) {
	bytes::array<15> rnd;
	RandomBytes(rnd);
	w.u32(kCtorLayer);
	w.bytes(reinterpret_cast<const uint8_t*>(rnd.data()), rnd.size());
	w.i32(kSecretLayer);
	w.i32(inSeq);
	w.i32(outSeq);
}

bytes::vector StartService(int32_t inSeq, int32_t outSeq, int64_t rid, uint32_t actCtor, TlWriter &w) {
	WriteLayer(w, inSeq, outSeq);
	w.u32(kCtorService);
	w.i64(rid);
	w.u32(actCtor);
	return {};
}

bool DecodeService(TlReader &r, DecodedLayerMessage &out) {
	out.isService = true;
	uint32_t ac = 0;
	if (!r.u32(ac)) return false;
	switch (ac) {
	case kActSetTtl: out.actionKind = ServiceActionKind::SetMessageTtl; return r.i32(out.actionInt);
	case kActDelete: out.actionKind = ServiceActionKind::DeleteMessages; return r.i64Vec(out.actionRandomIds);
	case kActFlush: out.actionKind = ServiceActionKind::FlushHistory; return true;
	case kActNotifyLayer: out.actionKind = ServiceActionKind::NotifyLayer; return r.i32(out.actionInt);
	case kActNoop: out.actionKind = ServiceActionKind::Noop; return true;
	case kActScreenshot: out.actionKind = ServiceActionKind::ScreenshotMessages; return r.i64Vec(out.actionRandomIds);
	default: out.actionKind = ServiceActionKind::Unknown; return true;
	}
}

bool DecodeMedia(TlReader &r, DecryptedMediaInfo &media, bool &stopAfterMedia) {
	stopAfterMedia = false;
	uint32_t mc = 0;
	if (!r.u32(mc)) return false;
	if (mc == kCtorMediaEmpty) {
		media.kind = DecryptedMediaKind::None;
		return true;
	}
	int32_t tw = 0, th = 0, sz = 0;
	if (mc == kCtorMediaPhoto73 || mc == kCtorMediaPhotoLegacy) {
		if (!r.skipBytes() || !r.i32(tw) || !r.i32(th)
			|| !r.i32(media.w) || !r.i32(media.h) || !r.i32(sz)
			|| !r.secretBytes(media.key) || !r.secretBytes(media.iv)) {
			return false;
		}
		if (mc == kCtorMediaPhoto73 && !r.bytes(media.caption)) return false;
		if (sz < 0) return false;
		media.kind = DecryptedMediaKind::Photo;
		media.size = sz;
		media.mimeType = "image/jpeg";
		return true;
	}
	if (mc == kCtorMediaDocument73 || mc == kCtorMediaDocumentLegacy) {
		if (!r.skipBytes() || !r.i32(tw) || !r.i32(th)) return false;
		if (mc == kCtorMediaDocumentLegacy && !r.bytes(media.fileName)) return false;
		if (!r.bytes(media.mimeType) || !r.i32(sz)
			|| !r.secretBytes(media.key) || !r.secretBytes(media.iv)) {
			return false;
		}
		if (sz < 0) return false;
		media.kind = DecryptedMediaKind::Document;
		media.size = sz;
		if (mc == kCtorMediaDocument73) {
			if (!r.readDocAttributes(media) || !r.bytes(media.caption)) {
				// Preserve parsed key/iv/mime/name even if an unknown attribute prevents reading caption.
				stopAfterMedia = true;
			}
		}
		return true;
	}
	media.kind = DecryptedMediaKind::Other;
	stopAfterMedia = true;
	return true;
}

bool DecodeFlagged(TlReader &r, bool allowGrouped, DecodedLayerMessage &out) {
	uint32_t flags = 0;
	if (!r.u32(flags) || !r.i64(out.randomId) || !r.i32(out.ttlSeconds) || !r.bytes(out.text)) {
		return false;
	}
	if (flags & kFlagMedia) {
		bool stopAfterMedia = false;
		if (!DecodeMedia(r, out.media, stopAfterMedia)) return false;
		out.hasMedia = (out.media.kind != DecryptedMediaKind::None);
		if (out.text.empty() && !out.media.caption.empty()) out.text = out.media.caption;
		if (stopAfterMedia) return true;
	}
	if ((flags & kFlagEntities) && !r.skipEntities()) return true;
	if ((flags & kFlagViaBot) && !r.skipBytes()) return true;
	if ((flags & kFlagReply) && !r.i64(out.replyToRandomId)) return false;
	if (allowGrouped && (flags & kFlagGrouped)) { int64_t g = 0; (void)r.i64(g); }
	return true;
}

} // namespace

bytes::vector EncodeTextLayer(
		int32_t inSeqNo, int32_t outSeqNo, int64_t randomId,
		int32_t ttlSeconds, const std::string &textUtf8, int64_t replyToRandomId) {
	TlWriter w;
	WriteLayer(w, inSeqNo, outSeqNo);
	w.u32(kCtorMsg73);
	const uint32_t flags = replyToRandomId ? kFlagReply : 0u;
	w.u32(flags);
	w.i64(randomId);
	w.i32(ttlSeconds);
	w.str(textUtf8);
	if (flags & kFlagReply) w.i64(replyToRandomId);
	return w.take();
}

bytes::vector BuildDecryptedPhotoLayer73(
		int32_t inSeqNo, int32_t outSeqNo, int64_t randomId, int32_t ttlSeconds,
		int32_t w, int32_t h, int32_t size, bytes::const_span key, bytes::const_span iv,
		const std::string &captionUtf8, int64_t replyToRandomId,
		bytes::const_span thumb, int32_t thumbW, int32_t thumbH) {
	if (key.size() != kSecretMediaKeySize || iv.size() != kSecretMediaKeySize
		|| size < 0 || thumb.size() > 0xFFFFFFu) {
		return {};
	}
	TlWriter wr;
	WriteLayer(wr, inSeqNo, outSeqNo);
	wr.u32(kCtorMsg73);
	const uint32_t flags = kFlagMedia | (replyToRandomId ? kFlagReply : 0u);
	wr.u32(flags);
	wr.i64(randomId);
	wr.i32(ttlSeconds);
	wr.str({});
	wr.u32(kCtorMediaPhoto73);
	wr.bytes(reinterpret_cast<const uint8_t*>(thumb.data()), thumb.size());
	wr.i32(thumbW);
	wr.i32(thumbH);
	wr.i32(w);
	wr.i32(h);
	wr.i32(size);
	wr.bytes(reinterpret_cast<const uint8_t*>(key.data()), key.size());
	wr.bytes(reinterpret_cast<const uint8_t*>(iv.data()), iv.size());
	wr.str(captionUtf8);
	if (flags & kFlagReply) wr.i64(replyToRandomId);
	return wr.take();
}

bytes::vector BuildDecryptedDocumentLayer73(
		int32_t inSeqNo, int32_t outSeqNo, int64_t randomId, int32_t ttlSeconds,
		const std::string &mimeTypeUtf8, const std::string &fileNameUtf8, int32_t size,
		bytes::const_span key, bytes::const_span iv, int32_t w, int32_t h,
		const std::string &captionUtf8, int64_t replyToRandomId,
		bytes::const_span thumb, int32_t thumbW, int32_t thumbH) {
	if (key.size() != kSecretMediaKeySize || iv.size() != kSecretMediaKeySize
		|| size < 0 || thumb.size() > 0xFFFFFFu) {
		return {};
	}
	TlWriter wr;
	WriteLayer(wr, inSeqNo, outSeqNo);
	wr.u32(kCtorMsg73);
	const uint32_t flags = kFlagMedia | (replyToRandomId ? kFlagReply : 0u);
	wr.u32(flags);
	wr.i64(randomId);
	wr.i32(ttlSeconds);
	wr.str({});
	wr.u32(kCtorMediaDocument73);
	wr.bytes(reinterpret_cast<const uint8_t*>(thumb.data()), thumb.size());
	wr.i32(thumbW);
	wr.i32(thumbH);
	wr.str(mimeTypeUtf8.empty() ? std::string("application/octet-stream") : mimeTypeUtf8);
	wr.i32(size);
	wr.bytes(reinterpret_cast<const uint8_t*>(key.data()), key.size());
	wr.bytes(reinterpret_cast<const uint8_t*>(iv.data()), iv.size());
	const int32_t attrCount = (!fileNameUtf8.empty() ? 1 : 0) + ((w > 0 && h > 0) ? 1 : 0);
	wr.u32(kCtorVector);
	wr.i32(attrCount);
	if (!fileNameUtf8.empty()) {
		wr.u32(kCtorAttrFilename);
		wr.str(fileNameUtf8);
	}
	if (w > 0 && h > 0) {
		wr.u32(kCtorAttrImageSize);
		wr.i32(w);
		wr.i32(h);
	}
	wr.str(captionUtf8);
	if (flags & kFlagReply) wr.i64(replyToRandomId);
	return wr.take();
}

bytes::vector EncodeServiceSetTtl(int32_t inSeqNo, int32_t outSeqNo, int64_t randomId, int32_t ttlSeconds) {
	TlWriter w;
	(void)StartService(inSeqNo, outSeqNo, randomId, kActSetTtl, w);
	w.i32(ttlSeconds);
	return w.take();
}

bytes::vector EncodeServiceDeleteMessages(
		int32_t inSeqNo, int32_t outSeqNo, int64_t randomId, const std::vector<int64_t> &randomIds) {
	TlWriter w;
	(void)StartService(inSeqNo, outSeqNo, randomId, kActDelete, w);
	w.i64Vec(randomIds);
	return w.take();
}

bytes::vector EncodeServiceFlushHistory(int32_t inSeqNo, int32_t outSeqNo, int64_t randomId) {
	TlWriter w;
	(void)StartService(inSeqNo, outSeqNo, randomId, kActFlush, w);
	return w.take();
}

bytes::vector EncodeServiceNotifyLayer(int32_t inSeqNo, int32_t outSeqNo, int64_t randomId, int32_t layer) {
	TlWriter w;
	(void)StartService(inSeqNo, outSeqNo, randomId, kActNotifyLayer, w);
	w.i32(layer);
	return w.take();
}

bytes::vector EncodeServiceNoop(int32_t inSeqNo, int32_t outSeqNo, int64_t randomId) {
	TlWriter w;
	(void)StartService(inSeqNo, outSeqNo, randomId, kActNoop, w);
	return w.take();
}

bytes::vector EncodeServiceScreenshotMessages(
		int32_t inSeqNo, int32_t outSeqNo, int64_t randomId, const std::vector<int64_t> &randomIds) {
	TlWriter w;
	(void)StartService(inSeqNo, outSeqNo, randomId, kActScreenshot, w);
	w.i64Vec(randomIds);
	return w.take();
}

std::optional<DecodedLayerMessage> DecodeLayerMessage(bytes::const_span tlBytes) {
	TlReader r(tlBytes);
	uint32_t ctor = 0;
	if (!r.u32(ctor)) return std::nullopt;
	DecodedLayerMessage out;
	if (ctor == kCtorLayer) {
		out.hasLayerHeader = true;
		if (!r.skipBytes() || !r.i32(out.layer) || !r.i32(out.inSeqNo)
			|| !r.i32(out.outSeqNo) || !r.u32(ctor)) {
			return std::nullopt;
		}
	}
	bool ok = false;
	switch (ctor) {
	case kCtorMsg73: ok = DecodeFlagged(r, true, out); break;
	case kCtorMsg46: ok = DecodeFlagged(r, false, out); break;
	case kCtorMsg17:
		ok = r.i64(out.randomId) && r.i32(out.ttlSeconds) && r.bytes(out.text);
		if (ok) {
			bool stopAfterMedia = false;
			if (DecodeMedia(r, out.media, stopAfterMedia)) {
				out.hasMedia = (out.media.kind != DecryptedMediaKind::None);
				if (out.text.empty() && !out.media.caption.empty()) out.text = out.media.caption;
			}
		}
		break;
	case kCtorService: ok = r.i64(out.randomId) && DecodeService(r, out); break;
	default: return std::nullopt;
	}
	return ok ? std::optional<DecodedLayerMessage>(std::move(out)) : std::nullopt;
}

} // namespace FlutterBridge::SecretChats
