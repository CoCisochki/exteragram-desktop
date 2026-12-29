#pragma once

#include "flutter_bridge/secret_chats/secret_store.h"
#include "flutter_bridge/secret_chats/secret_tl.h"

#include <QtCore/QString>

#include <cstddef>
#include <cstdint>
#include <string>
#include <vector>

class QJsonObject;

namespace Main {
class Session;
} // namespace Main

namespace FlutterBridge::SecretChats::Internal {

inline constexpr int64_t kMaxUploadMediaBytes = 16 * 1024 * 1024;
inline constexpr int64_t kMaxDownloadMediaBytes = 32 * 1024 * 1024;
inline constexpr int64_t kBigFileThreshold = 10 * 1024 * 1024;
inline constexpr size_t kMediaChunkSize = 512 * 1024;
inline constexpr size_t kAesBlock = 16;
inline constexpr size_t kFileKeySize = 32;
inline constexpr int kMaxFileMigrateRetries = 2;
inline constexpr int kMaxPhotoThumbBytes = 8 * 1024;
inline constexpr int kPhotoThumbMaxDim = 90;

struct EncryptedFileRef {
	bool present = false;
	int64_t id = 0;
	int64_t accessHash = 0;
	int64_t size = 0;
	int32_t dcId = 0;
	int32_t keyFingerprint = 0;
};

// Implemented in secret_chats_bridge.cpp.
int64_t NowUnix();
int32_t SeqOut(const SecretChatRecord &c);
int32_t SeqIn(const SecretChatRecord &c);
bool IsAlive(Main::Session *s, uint64_t gen);
int64_t ParseI64(const QJsonObject &obj, const QString &key);
int32_t ParseChatId(const QJsonObject &obj);
int32_t SentDate(const MTPmessages_SentEncryptedMessage &res);
void EmitResult(
	const QString &action,
	int32_t chatId,
	bool ok,
	const QString &error = QString(),
	int64_t randomId = 0);
void EmitChatUpdated(
	Main::Session *s,
	const SecretChatRecord &chat,
	const QString &reason,
	const SecretMessageRecord *msg = nullptr,
	const std::vector<int64_t> *removed = nullptr);

// Implemented in secret_chats_media.cpp.
int32_t ComputeFileKeyFingerprint(const uint8_t *key, const uint8_t *iv);
std::string SanitizeFileName(const std::string &raw, const std::string &fallback);
std::string UnavailableText(const std::string &caption);
void StartEncryptedMediaDownload(
	Main::Session *s,
	uint64_t gen,
	const SecretChatRecord &chat,
	int64_t rid,
	int32_t date,
	const EncryptedFileRef &encFile,
	const DecryptedMediaInfo &media);
void HandleSendMedia(
	Main::Session *s,
	uint64_t gen,
	const QString &action,
	const QJsonObject &obj);

} // namespace FlutterBridge::SecretChats::Internal
