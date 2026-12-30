#pragma once

#include "flutter_bridge/bridge_common.h"

namespace FlutterBridge::detail {

struct SerializedMessageMedia {
	QString mediaType = u"none"_q;
	int mediaW = 0;
	int mediaH = 0;
	QString mediaLabel;
	QString fileName;
	qint64 fileSize = 0;
	QString mimeType;
	qint64 durationMs = 0;
	QJsonArray waveformArr;
	double downloadProgress = 0.0;
	bool isDownloading = false;
	QString localFilePath;
	QString webpageUrl;
	QString webpageTitle;
	QString webpageSite;
	QString webpageDescription;
	QString webPageThumbDocId = u"0"_q;
	bool webPageHasPhoto = false;
	bool webPageHasIv = false;
	QString audioTitle;
	QString audioPerformer;
	qint64 audioDuration = 0;
	QString docIdStr = u"0"_q;
	QString transcribedText;
	bool transcribePending = false;
	bool mediaSpoiler = false;
	int dcId = 0;
	QString stickerSetId;
	QString stickerSetAccessHash;
	QString stickerSetShortName;
	QString contactUserId;
	QString contactFirstName;
	QString contactLastName;
	QString contactName;
	QString contactPhone;
	std::optional<double> locationLat;
	std::optional<double> locationLon;
	QString venueTitle;
	QString venueAddress;
	int callDuration = 0;
	bool callIsVideo = false;
	QString callReason;
};

struct ExtraActionContext {
	Main::Session *const *session = nullptr;
	Main::Session *capturedSession = nullptr;
	std::shared_ptr<bool> alive;
	PeerId *activePeerId = nullptr;
	MsgId *activeTopicRootId = nullptr;
	PeerId *profilePeerId = nullptr;
	MsgId *profileTopicRootId = nullptr;
	std::unordered_map<uint64, AvatarEntry> *avatarViews = nullptr;
	std::unordered_map<uint64, int32_t> *pendingAvatars = nullptr;
	std::unique_ptr<Webrtc::DeviceResolver> *micTestDeviceId = nullptr;
	std::unique_ptr<Webrtc::AudioInputTester> *micTestTester = nullptr;
	base::Timer *micTestTimer = nullptr;
};

EntitiesInText ParseBridgeEntities(
	const QString &text,
	const QString &entitiesJsonQ);
QString ButtonColorString(HistoryMessageMarkupButton::Color color);
void AppendButtonVisual(
	QJsonObject &bObj,
	const HistoryMessageMarkupButton &btn,
	Main::Session *session,
	CoreBridgeController *ctrl);

void EmitEconomyActionResult(
	const QString &action,
	bool ok,
	const QString &error = QString(),
	const QJsonObject &extra = QJsonObject());
uint64_t ParseJsonU64(const QJsonObject &obj, const QString &key);
int64_t ParseJsonI64(const QJsonObject &obj, const QString &key);
PeerData *ResolvePeerForBridge(
	not_null<Main::Session*> session,
	uint64_t peerIdRaw);
void AppendInvoiceFields(QJsonObject &out, const MTPDinvoice &inv);

void SerializeMessageMedia(
	CoreBridgeController &ctrl,
	Main::Session *session,
	base::Timer &stickerRefreshTimer,
	int &diceRefreshAttempts,
	not_null<HistoryItem*> item,
	not_null<PeerData*> peer,
	not_null<PeerData*> sender,
	QJsonObject &mObj,
	SerializedMessageMedia &media);

bool HandleExtraChatAction(
	CoreBridgeController &ctrl,
	const QJsonObject &obj,
	const QString &action,
	const ExtraActionContext &ctx);
bool HandleExtraProfileStatusAction(
	CoreBridgeController &ctrl,
	const QJsonObject &obj,
	const QString &action,
	const ExtraActionContext &ctx);
bool HandleExtraMiscAction(
	CoreBridgeController &ctrl,
	const QJsonObject &obj,
	const QString &action,
	const ExtraActionContext &ctx);
bool HandleExtraOpenTelegramUrl(
	CoreBridgeController &ctrl,
	const QJsonObject &obj,
	const QString &action,
	const ExtraActionContext &ctx);

} // namespace FlutterBridge::detail
