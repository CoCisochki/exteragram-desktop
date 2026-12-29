#include "flutter_bridge/secret_chats/secret_crypto.h"

#include "base/openssl_help.h"
#include "mtproto/mtproto_dh_utils.h"

#include <openssl/crypto.h>
#include <cstring>

namespace FlutterBridge::SecretChats {
namespace {

constexpr size_t kAesBlock = 16;
constexpr size_t kAesIv = 32; // AES-IGE requires a 2-block IV.
constexpr size_t kLocalMac = 16;
constexpr size_t kLocalHdr = kAesIv + kLocalMac;
constexpr size_t kMaxPlainTl = 16 * 1024 * 1024;
constexpr size_t kMaxPad = 1024;

inline void PutU32Le(uint8_t *d, uint32_t v) { d[0]=v; d[1]=v>>8; d[2]=v>>16; d[3]=v>>24; }
inline uint32_t GetU32Le(const uint8_t *s) {
	return uint32_t(s[0])|(uint32_t(s[1])<<8)|(uint32_t(s[2])<<16)|(uint32_t(s[3])<<24);
}
inline void PutI64Le(uint8_t *d, int64_t v) {
	for (size_t i = 0; i < 8; ++i) d[i] = uint8_t(uint64_t(v) >> (i * 8));
}
inline int64_t GetI64Le(const uint8_t *s) {
	uint64_t u = 0; for (size_t i = 0; i < 8; ++i) u |= uint64_t(s[i]) << (i * 8);
	return static_cast<int64_t>(u);
}

void DeriveAesKeyIv(
		const MTP::AuthKey::Data &key, const uint8_t *msgKey, size_t x,
		std::array<uint8_t, 32> &outKey, std::array<uint8_t, 32> &outIv) {
	bytes::array<52> a, b; bytes::array<32> shaA, shaB;
	std::memcpy(a.data(), msgKey, 16); std::memcpy(a.data() + 16, key.data() + x, 36);
	openssl::Sha256To(shaA, a);
	std::memcpy(b.data(), key.data() + 40 + x, 36); std::memcpy(b.data() + 36, msgKey, 16);
	openssl::Sha256To(shaB, b);
	std::memcpy(outKey.data(), shaA.data(), 8);
	std::memcpy(outKey.data() + 8, shaB.data() + 8, 16);
	std::memcpy(outKey.data() + 24, shaA.data() + 24, 8);
	std::memcpy(outIv.data(), shaB.data(), 8);
	std::memcpy(outIv.data() + 8, shaA.data() + 8, 16);
	std::memcpy(outIv.data() + 24, shaB.data() + 24, 8);
	OPENSSL_cleanse(a.data(), a.size()); OPENSSL_cleanse(b.data(), b.size());
	OPENSSL_cleanse(shaA.data(), shaA.size()); OPENSSL_cleanse(shaB.data(), shaB.size());
}

void Sha256WithPrefix(
		const uint8_t *prefix, size_t prefixLen, const uint8_t *body, size_t bodyLen,
		bytes::array<32> &out) {
	bytes::vector buf(prefixLen + bodyLen);
	std::memcpy(buf.data(), prefix, prefixLen);
	if (bodyLen) std::memcpy(buf.data() + prefixLen, body, bodyLen);
	openssl::Sha256To(out, buf);
	OPENSSL_cleanse(buf.data(), buf.size());
}

void LocalMac(
		const std::array<uint8_t, kLocalKeySize> &k, const uint8_t *iv,
		const uint8_t *in, size_t n, bytes::array<32> &out) {
	bytes::vector buf(kLocalKeySize + kAesIv + n);
	std::memcpy(buf.data(), k.data(), kLocalKeySize);
	std::memcpy(buf.data() + kLocalKeySize, iv, kAesIv);
	if (n) std::memcpy(buf.data() + kLocalKeySize + kAesIv, in, n);
	openssl::Sha256To(out, buf);
	OPENSSL_cleanse(buf.data(), buf.size());
}

} // namespace

bool ValidateDhParams(bytes::const_span primeBytes, int32_t g) {
	return !primeBytes.empty() && g > 1 && MTP::IsPrimeAndGood(primeBytes, g);
}

DhKeyResult GenerateDhKeyPair(
		int32_t g,
		bytes::const_span primeBytes,
		bytes::const_span serverRandomSeed) {
	if (serverRandomSeed.size() != MTP::ModExpFirst::kRandomPowerSize
		|| primeBytes.empty() || g <= 1) {
		return {};
	}
	auto res = MTP::CreateModExp(g, primeBytes, serverRandomSeed);
	return { std::move(res.modexp), std::move(res.randomPower) };
}

bool ComputeSharedAuthKey(
		bytes::const_span peerGaOrGb,
		bytes::const_span randomPower,
		bytes::const_span primeBytes,
		MTP::AuthKey::Data &outKey) {
	if (peerGaOrGb.empty() || randomPower.empty() || primeBytes.empty()) {
		return false;
	}
	auto computed = MTP::CreateAuthKey(peerGaOrGb, randomPower, primeBytes);
	const bool ok = !computed.empty() && computed.size() <= MTP::AuthKey::kSize;
	if (ok) MTP::AuthKey::FillData(outKey, computed);
	if (!computed.empty()) OPENSSL_cleanse(computed.data(), computed.size());
	return ok;
}

int64_t ComputeKeyFingerprint(const MTP::AuthKey::Data &authKey) {
	const auto h = openssl::Sha1(authKey);
	return GetI64Le(reinterpret_cast<const uint8_t*>(h.data()) + 12);
}

std::string VisualFingerprintHex(
		const MTP::AuthKey::Data &authKey,
		bytes::const_span gA) {
	bytes::array<32> d;
	Sha256WithPrefix(
		reinterpret_cast<const uint8_t*>(authKey.data()), authKey.size(),
		reinterpret_cast<const uint8_t*>(gA.data()), gA.size(), d);
	static constexpr char kHex[] = "0123456789abcdef";
	std::string out;
	out.reserve(64);
	for (const auto b : d) {
		const auto v = static_cast<uint8_t>(b);
		out.push_back(kHex[(v >> 4) & 0x0Fu]);
		out.push_back(kHex[v & 0x0Fu]);
	}
	return out;
}

void RandomBytes(bytes::span dst) { if (!dst.empty()) bytes::set_random(dst); }
int64_t RandomInt64() {
	bytes::array<8> r; bytes::set_random(r);
	return GetI64Le(reinterpret_cast<const uint8_t*>(r.data()));
}
int32_t RandomInt32() {
	bytes::array<4> r; bytes::set_random(r);
	return static_cast<int32_t>(GetU32Le(reinterpret_cast<const uint8_t*>(r.data())));
}

bytes::vector EncryptPayload(
		const MTP::AuthKey::Data &authKey,
		bool isAdmin,
		bytes::const_span plainTlPayload) {
	if (plainTlPayload.empty() || plainTlPayload.size() > kMaxPlainTl
		|| (plainTlPayload.size() % 4) != 0) {
		return {};
	}
	const size_t baseLen = 4 + plainTlPayload.size();
	size_t pad = (kAesBlock - (baseLen % kAesBlock)) % kAesBlock;
	if (pad < 12) pad += kAesBlock;
	bytes::vector inner(baseLen + pad);
	PutU32Le(reinterpret_cast<uint8_t*>(inner.data()), uint32_t(plainTlPayload.size()));
	std::memcpy(inner.data() + 4, plainTlPayload.data(), plainTlPayload.size());
	bytes::set_random(bytes::make_span(inner).subspan(baseLen, pad));

	const size_t x = isAdmin ? 0 : 8;
	bytes::array<32> msgKeyLarge;
	Sha256WithPrefix(
		reinterpret_cast<const uint8_t*>(authKey.data()) + 88 + x, 32,
		reinterpret_cast<const uint8_t*>(inner.data()), inner.size(), msgKeyLarge);
	const auto *msgKey = reinterpret_cast<const uint8_t*>(msgKeyLarge.data()) + 8;

	std::array<uint8_t, 32> aesKey{}, aesIv{};
	DeriveAesKeyIv(authKey, msgKey, x, aesKey, aesIv);
	bytes::vector wire(kKeyFingerprintSize + kMsgKeySize + inner.size());
	PutI64Le(reinterpret_cast<uint8_t*>(wire.data()), ComputeKeyFingerprint(authKey));
	std::memcpy(wire.data() + kKeyFingerprintSize, msgKey, kMsgKeySize);
	MTP::aesIgeEncryptRaw(
		inner.data(), wire.data() + kKeyFingerprintSize + kMsgKeySize,
		uint32_t(inner.size()), aesKey.data(), aesIv.data());

	OPENSSL_cleanse(inner.data(), inner.size()); OPENSSL_cleanse(msgKeyLarge.data(), msgKeyLarge.size());
	OPENSSL_cleanse(aesKey.data(), aesKey.size()); OPENSSL_cleanse(aesIv.data(), aesIv.size());
	return wire;
}

std::optional<bytes::vector> DecryptPayload(
		const MTP::AuthKey::Data &authKey, bool isAdmin, bytes::const_span wireBytes, int64_t *outKeyFingerprint) {
	constexpr size_t kHdr = kKeyFingerprintSize + kMsgKeySize;
	if (wireBytes.size() < kHdr + kAesBlock || ((wireBytes.size() - kHdr) % kAesBlock) != 0) {
		return std::nullopt;
	}
	const auto *raw = reinterpret_cast<const uint8_t*>(wireBytes.data());
	if (outKeyFingerprint) *outKeyFingerprint = GetI64Le(raw);
	uint8_t expFp[8];
	PutI64Le(expFp, ComputeKeyFingerprint(authKey));
	if (CRYPTO_memcmp(raw, expFp, 8) != 0) return std::nullopt;

	const uint8_t *msgKey = raw + kKeyFingerprintSize;
	const size_t x = isAdmin ? 8 : 0;
	const size_t cipherLen = wireBytes.size() - kHdr;
	std::array<uint8_t, 32> aesKey{}, aesIv{};
	DeriveAesKeyIv(authKey, msgKey, x, aesKey, aesIv);
	bytes::vector plain(cipherLen);
	MTP::aesIgeDecryptRaw(raw + kHdr, plain.data(), uint32_t(cipherLen), aesKey.data(), aesIv.data());

	bytes::array<32> expLarge;
	Sha256WithPrefix(
		reinterpret_cast<const uint8_t*>(authKey.data()) + 88 + x, 32,
		reinterpret_cast<const uint8_t*>(plain.data()), plain.size(), expLarge);
	std::optional<bytes::vector> out;
	if (CRYPTO_memcmp(expLarge.data() + 8, msgKey, kMsgKeySize) == 0 && plain.size() >= 16) {
		const uint32_t len = GetU32Le(reinterpret_cast<const uint8_t*>(plain.data()));
		if (len >= 4 && len <= plain.size() - 16 && (len % 4) == 0
			&& (plain.size() - 4 - len) <= kMaxPad) {
			bytes::vector payload(len);
			std::memcpy(payload.data(), plain.data() + 4, len);
			out = std::move(payload);
		}
	}
	OPENSSL_cleanse(plain.data(), plain.size()); OPENSSL_cleanse(expLarge.data(), expLarge.size());
	OPENSSL_cleanse(aesKey.data(), aesKey.size()); OPENSSL_cleanse(aesIv.data(), aesIv.size());
	return out;
}

std::vector<uint8_t> EncryptLocal(
		const std::array<uint8_t, kLocalKeySize> &localKey, const uint8_t *data, size_t len) {
	const size_t baseLen = 4 + len;
	const size_t rem = baseLen % kAesBlock;
	const size_t pad = rem ? (kAesBlock - rem) : 0;
	std::vector<uint8_t> inner(baseLen + pad, 0);
	PutU32Le(inner.data(), uint32_t(len));
	if (len && data) std::memcpy(inner.data() + 4, data, len);
	if (pad) bytes::set_random(bytes::make_span(reinterpret_cast<gsl::byte*>(inner.data() + baseLen), pad));
	std::array<uint8_t, kAesIv> iv{};
	bytes::set_random(bytes::make_span(reinterpret_cast<gsl::byte*>(iv.data()), iv.size()));
	bytes::array<32> mac;
	LocalMac(localKey, iv.data(), inner.data(), inner.size(), mac);
	std::vector<uint8_t> out(kLocalHdr + inner.size());
	std::memcpy(out.data(), iv.data(), kAesIv);
	std::memcpy(out.data() + kAesIv, mac.data(), kLocalMac);
	MTP::aesIgeEncryptRaw(inner.data(), out.data() + kLocalHdr, uint32_t(inner.size()), localKey.data(), iv.data());
	OPENSSL_cleanse(inner.data(), inner.size()); OPENSSL_cleanse(mac.data(), mac.size());
	return out;
}

std::optional<std::vector<uint8_t>> DecryptLocal(
		const std::array<uint8_t, kLocalKeySize> &localKey, const uint8_t *blob, size_t blobLen) {
	if (!blob || blobLen < kLocalHdr + kAesBlock || ((blobLen - kLocalHdr) % kAesBlock) != 0) {
		return std::nullopt;
	}
	const size_t cipherLen = blobLen - kLocalHdr;
	std::vector<uint8_t> inner(cipherLen);
	MTP::aesIgeDecryptRaw(blob + kLocalHdr, inner.data(), uint32_t(cipherLen), localKey.data(), blob);
	bytes::array<32> exp;
	LocalMac(localKey, blob, inner.data(), inner.size(), exp);
	std::optional<std::vector<uint8_t>> out;
	if (CRYPTO_memcmp(exp.data(), blob + kAesIv, kLocalMac) == 0 && inner.size() >= 4) {
		const uint32_t len = GetU32Le(inner.data());
		if (len <= inner.size() - 4) out.emplace(inner.begin() + 4, inner.begin() + 4 + len);
	}
	OPENSSL_cleanse(inner.data(), inner.size()); OPENSSL_cleanse(exp.data(), exp.size());
	return out;
}

} // namespace FlutterBridge::SecretChats
