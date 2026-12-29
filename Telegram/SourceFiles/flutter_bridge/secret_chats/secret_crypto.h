#pragma once

#include "base/bytes.h"
#include "mtproto/mtproto_auth_key.h"

#include <array>
#include <cstdint>
#include <optional>
#include <string>
#include <vector>

namespace FlutterBridge::SecretChats {

inline constexpr size_t kLocalKeySize = 32;
inline constexpr size_t kMsgKeySize = 16;
inline constexpr size_t kKeyFingerprintSize = 8;
inline constexpr size_t kDhRandomSize = 256;

struct DhKeyResult {
	bytes::vector publicKey;
	bytes::vector randomPower;
};

[[nodiscard]] bool ValidateDhParams(
	bytes::const_span primeBytes,
	int32_t g);

[[nodiscard]] DhKeyResult GenerateDhKeyPair(
	int32_t g,
	bytes::const_span primeBytes,
	bytes::const_span serverRandomSeed);

[[nodiscard]] bool ComputeSharedAuthKey(
	bytes::const_span peerGaOrGb,
	bytes::const_span randomPower,
	bytes::const_span primeBytes,
	MTP::AuthKey::Data &outKey);

[[nodiscard]] int64_t ComputeKeyFingerprint(
	const MTP::AuthKey::Data &authKey);

[[nodiscard]] std::string VisualFingerprintHex(
	const MTP::AuthKey::Data &authKey,
	bytes::const_span gA);

void RandomBytes(bytes::span dst);
[[nodiscard]] int64_t RandomInt64();
[[nodiscard]] int32_t RandomInt32();

// MTProto 2.0 E2E Secret Chat payload encryption:
// wire = int64_le(key_fingerprint) || msg_key(16) || aes_ige_ciphertext.
[[nodiscard]] bytes::vector EncryptPayload(
	const MTP::AuthKey::Data &authKey,
	bool isAdmin,
	bytes::const_span plainTlPayload);

[[nodiscard]] std::optional<bytes::vector> DecryptPayload(
	const MTP::AuthKey::Data &authKey,
	bool isAdmin,
	bytes::const_span wireBytes,
	int64_t *outKeyFingerprint = nullptr);

// Authenticated local at-rest encryption (AES-256-IGE + SHA-256 MAC):
// blob = iv(32) || mac(16) || aes_ige_ciphertext.
[[nodiscard]] std::vector<uint8_t> EncryptLocal(
	const std::array<uint8_t, kLocalKeySize> &localKey,
	const uint8_t *data,
	size_t len);

[[nodiscard]] std::optional<std::vector<uint8_t>> DecryptLocal(
	const std::array<uint8_t, kLocalKeySize> &localKey,
	const uint8_t *blob,
	size_t blobLen);

} // namespace FlutterBridge::SecretChats
