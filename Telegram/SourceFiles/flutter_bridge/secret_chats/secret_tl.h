#pragma once

#include "base/bytes.h"

#include <cstdint>
#include <optional>
#include <string>
#include <vector>

namespace FlutterBridge::SecretChats {

inline constexpr int32_t kSecretLayer = 73;

enum class ServiceActionKind {
	None,
	SetMessageTtl,
	DeleteMessages,
	FlushHistory,
	NotifyLayer,
	Noop,
	ScreenshotMessages,
	Unknown,
};

enum class DecryptedMediaKind {
	None,
	Photo,
	Document,
	Other,
};

struct DecryptedMediaInfo {
	DecryptedMediaKind kind = DecryptedMediaKind::None;
	std::string mimeType;
	std::string fileName;
	int64_t size = 0;
	int32_t w = 0;
	int32_t h = 0;
	std::vector<uint8_t> key;
	std::vector<uint8_t> iv;
	std::string caption;
};

struct DecodedLayerMessage {
	int32_t layer = kSecretLayer;
	int32_t inSeqNo = 0;
	int32_t outSeqNo = 0;
	bool hasLayerHeader = false;
	bool isService = false;
	int64_t randomId = 0;
	int32_t ttlSeconds = 0;
	std::string text;
	int64_t replyToRandomId = 0;
	bool hasMedia = false;
	DecryptedMediaInfo media;
	ServiceActionKind actionKind = ServiceActionKind::None;
	int32_t actionInt = 0;
	std::vector<int64_t> actionRandomIds;
};

[[nodiscard]] bytes::vector EncodeTextLayer(
	int32_t inSeqNo,
	int32_t outSeqNo,
	int64_t randomId,
	int32_t ttlSeconds,
	const std::string &textUtf8,
	int64_t replyToRandomId = 0);

[[nodiscard]] bytes::vector BuildDecryptedPhotoLayer73(
	int32_t inSeqNo,
	int32_t outSeqNo,
	int64_t randomId,
	int32_t ttlSeconds,
	int32_t w,
	int32_t h,
	int32_t size,
	bytes::const_span key,
	bytes::const_span iv,
	const std::string &captionUtf8 = {},
	int64_t replyToRandomId = 0,
	bytes::const_span thumb = {},
	int32_t thumbW = 0,
	int32_t thumbH = 0);

[[nodiscard]] bytes::vector BuildDecryptedDocumentLayer73(
	int32_t inSeqNo,
	int32_t outSeqNo,
	int64_t randomId,
	int32_t ttlSeconds,
	const std::string &mimeTypeUtf8,
	const std::string &fileNameUtf8,
	int32_t size,
	bytes::const_span key,
	bytes::const_span iv,
	int32_t w = 0,
	int32_t h = 0,
	const std::string &captionUtf8 = {},
	int64_t replyToRandomId = 0,
	bytes::const_span thumb = {},
	int32_t thumbW = 0,
	int32_t thumbH = 0);

[[nodiscard]] bytes::vector EncodeServiceSetTtl(
	int32_t inSeqNo,
	int32_t outSeqNo,
	int64_t randomId,
	int32_t ttlSeconds);

[[nodiscard]] bytes::vector EncodeServiceDeleteMessages(
	int32_t inSeqNo,
	int32_t outSeqNo,
	int64_t randomId,
	const std::vector<int64_t> &randomIds);

[[nodiscard]] bytes::vector EncodeServiceFlushHistory(
	int32_t inSeqNo,
	int32_t outSeqNo,
	int64_t randomId);

[[nodiscard]] bytes::vector EncodeServiceNotifyLayer(
	int32_t inSeqNo,
	int32_t outSeqNo,
	int64_t randomId,
	int32_t layer = kSecretLayer);

[[nodiscard]] bytes::vector EncodeServiceNoop(
	int32_t inSeqNo,
	int32_t outSeqNo,
	int64_t randomId);

[[nodiscard]] bytes::vector EncodeServiceScreenshotMessages(
	int32_t inSeqNo,
	int32_t outSeqNo,
	int64_t randomId,
	const std::vector<int64_t> &randomIds);

[[nodiscard]] std::optional<DecodedLayerMessage> DecodeLayerMessage(
	bytes::const_span tlBytes);

} // namespace FlutterBridge::SecretChats
