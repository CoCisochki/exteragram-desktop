#include "flutter_bridge/bridge_controller.h"
#include "flutter_bridge/bridge_frame_push.h"
#include "flutter_bridge/secret_chats/secret_chats_bridge.h"

#include "chat_helpers/stickers_dice_pack.h"
#include "chat_helpers/stickers_gift_box_pack.h"
#include "data/data_auto_download.h"
#include "data/data_birthday.h"
#include "data/data_message_reactions.h"
#include "data/data_saved_music.h"
#include "export/export_controller.h"
#include "main/main_session_settings.h"
#include "ui/controls/tabbed_search.h"
#include "ui/widgets/fields/input_field.h"
#include "window/window_controller.h"
#include "flutter_bridge/core/core_internal.h"

namespace FlutterBridge::detail {

Storage::SharedMediaType ParseSharedMediaKind(const std::string &kind) {
	if (kind == "photos") {
		return Storage::SharedMediaType::Photo;
	} else if (kind == "videos") {
		return Storage::SharedMediaType::Video;
	} else if (kind == "media") {
		return Storage::SharedMediaType::PhotoVideo;
	} else if (kind == "music") {
		return Storage::SharedMediaType::MusicFile;
	} else if (kind == "gifs") {
		return Storage::SharedMediaType::GIF;
	} else if (kind == "files") {
		return Storage::SharedMediaType::File;
	} else if (kind == "links") {
		return Storage::SharedMediaType::Link;
	} else if (kind == "voice") {
		return Storage::SharedMediaType::RoundVoiceFile;
	} else if (kind == "polls") {
		return Storage::SharedMediaType::Poll;
	}
	return Storage::SharedMediaType::Photo;
}

int64_t SteadyNowUs() {
	using namespace std::chrono;
	return duration_cast<microseconds>(
		steady_clock::now().time_since_epoch()).count();
}

std::string ToUtf8Json(const QJsonObject &obj) {
	return QJsonDocument(obj).toJson(QJsonDocument::Compact).toStdString();
}

QString PeerKindString(not_null<PeerData*> peer) {
	if (peer->isBot()) {
		return u"bot"_q;
	} else if (peer->isChannel() && !peer->isMegagroup()) {
		return u"channel"_q;
	} else if (peer->isChat() || peer->isMegagroup()) {
		return u"group"_q;
	}
	return u"user"_q;
}

QString PeerInitials(const QString &name) {
	const auto parts = name.trimmed().split(' ', Qt::SkipEmptyParts);
	if (parts.isEmpty()) {
		return u"?"_q;
	}
	if (parts.size() == 1) {
		return parts.front().left(1).toUpper();
	}
	return (parts.front().left(1) + parts.back().left(1)).toUpper();
}

QString DocCachePathFor(not_null<DocumentData*> doc) {
	const auto baseDir = QString::fromStdString(
		FlutterBridge::AyuDownloadCacheDir());
	if (baseDir.isEmpty()) {
		return {};
	}
	QString name = doc->filename().trimmed();
	if (name.isEmpty()) {
		if (const auto *sticker = doc->sticker()) {
			name = sticker->isLottie()
				? u"sticker.tgs"_q
				: (sticker->isWebm() ? u"sticker.webm"_q : u"sticker.webp"_q);
		} else if (doc->isVoiceMessage()) {
			name = u"voice.ogg"_q;
		} else if (doc->isGifv()) {
			name = u"animation.mp4"_q;
		} else if (doc->isVideoMessage()) {
			name = u"round.mp4"_q;
		} else if (doc->isVideoFile()) {
			name = u"video.mp4"_q;
		} else {
			name = u"file.bin"_q;
		}
	}
	name.replace(QLatin1Char('/'), QLatin1Char('_'));
	name.replace(QLatin1Char('\\'), QLatin1Char('_'));
	return baseDir
		+ QLatin1Char('/')
		+ QString::number(static_cast<qulonglong>(doc->id))
		+ QLatin1Char('_')
		+ name;
}

namespace {

std::unordered_map<DocumentId, QString> gDocLocalPathCache;

} // namespace

QString ResolveDocLocalPath(not_null<DocumentData*> doc) {
	if (const auto it = gDocLocalPathCache.find(doc->id);
			it != gDocLocalPathCache.end()) {
		return it->second;
	}
	QString resolved;
	const auto fp = doc->filepath(true);
	if (!fp.isEmpty() && QFileInfo::exists(fp)) {
		resolved = fp;
	} else {
		const auto cached = DocCachePathFor(doc);
		if (!cached.isEmpty() && QFileInfo::exists(cached)) {
			resolved = cached;
		}
	}
	if (gDocLocalPathCache.size() >= 4096) {
		gDocLocalPathCache.clear();
	}
	gDocLocalPathCache.emplace(doc->id, resolved);
	return resolved;
}

void InvalidateDocLocalPath(DocumentId docId) {
	if (docId == 0) {
		gDocLocalPathCache.clear();
	} else {
		gDocLocalPathCache.erase(docId);
	}
}

std::string ExtensionForDoc(not_null<DocumentData*> doc, const QString &path) {
	const QFileInfo fi(path);
	if (!fi.suffix().isEmpty()) {
		return "." + fi.suffix().toStdString();
	}
	if (const auto *sticker = doc->sticker()) {
		return sticker->isLottie()
			? ".tgs"
			: (sticker->isWebm() ? ".webm" : ".webp");
	}
	if (doc->isVoiceMessage()) {
		return ".ogg";
	}
	if (doc->isGifv() || doc->isVideoFile() || doc->isVideoMessage()) {
		return ".mp4";
	}
	return ".bin";
}

QString FormatDuration(crl::time ms) {
	const auto totalSec = std::max<int64>(0, ms / 1000);
	const auto mins = totalSec / 60;
	const auto secs = totalSec % 60;
	return QStringLiteral("%1:%2")
		.arg(mins)
		.arg(secs, 2, 10, QLatin1Char('0'));
}

QString ConnectionStateString(Main::Session *session) {
	if (!session) {
		return u"unauthorized"_q;
	}
	const auto state = session->account().mtp().dcstate(0);
	if (state == MTP::ConnectedState) {
		return u"connected"_q;
	} else if (state == MTP::ConnectingState) {
		return u"connecting"_q;
	} else if (state == MTP::DisconnectedState) {
		return u"disconnected"_q;
	}
	return u"waiting"_q;
}

QString EntityTypeString(EntityType type) {
	switch (type) {
	case EntityType::Bold:
	case EntityType::Semibold: return u"bold"_q;
	case EntityType::Italic: return u"italic"_q;
	case EntityType::Underline: return u"underline"_q;
	case EntityType::StrikeOut: return u"strike"_q;
	case EntityType::Code: return u"code"_q;
	case EntityType::Pre: return u"pre"_q;
	case EntityType::Blockquote: return u"blockquote"_q;
	case EntityType::Spoiler: return u"spoiler"_q;
	case EntityType::Url: return u"url"_q;
	case EntityType::CustomUrl: return u"custom_url"_q;
	case EntityType::Mention: return u"mention"_q;
	case EntityType::MentionName: return u"mention_name"_q;
	case EntityType::Hashtag: return u"hashtag"_q;
	case EntityType::Cashtag: return u"cashtag"_q;
	case EntityType::BotCommand: return u"bot_command"_q;
	case EntityType::Email: return u"email"_q;
	case EntityType::Phone: return u"phone"_q;
	case EntityType::BankCard: return u"bank_card"_q;
	case EntityType::TonAddress: return u"ton_address"_q;
	case EntityType::FormattedDate: return u"formatted_date"_q;
	case EntityType::CustomEmoji: return u"custom_emoji"_q;
	default: return {};
	}
}

QByteArray EncodeImagePng(const QImage &image) {
	if (image.isNull()) {
		return {};
	}
	QByteArray bytes;
	QBuffer buffer(&bytes);
	buffer.open(QIODevice::WriteOnly);
	image.save(&buffer, "PNG");
	return bytes;
}

QByteArray EncodeImageJpeg(const QImage &image) {
	if (image.isNull()) {
		return {};
	}
	QByteArray bytes;
	QBuffer buffer(&bytes);
	buffer.open(QIODevice::WriteOnly);
	image.save(&buffer, "JPEG", 92);
	return bytes;
}

QByteArray EncodePhotoForBridge(const QImage &image, bool fullSize) {
	if (image.isNull()) {
		return {};
	}
	if (!fullSize && (image.width() > 960 || image.height() > 960)) {
		const auto scaled = image.scaled(
			960,
			960,
			Qt::KeepAspectRatio,
			Qt::SmoothTransformation);
		return EncodeImageJpeg(scaled);
	}
	return EncodeImageJpeg(image);
}

bool ParseBoolValue(const std::string &value) {
	return value == "1" || value == "true" || value == "yes";
}

} // namespace FlutterBridge::detail

namespace FlutterBridge {

using namespace detail;

void DispatchRequestInitialState() {
	DispatchOnQtMain([] {
		if (auto *c = TryController()) {
			c->RequestInitialState();
		}
	});
}

void DispatchSetCoreSetting(std::string keyUtf8, std::string valueUtf8) {
	DispatchOnQtMain([keyUtf8 = std::move(keyUtf8), valueUtf8 = std::move(valueUtf8)] {
		if (auto *c = TryController()) {
			c->SetCoreSetting(keyUtf8, valueUtf8);
		}
	});
}

void DispatchLoadAccounts() {
	DispatchOnQtMain([] {
		if (auto *c = TryController()) {
			c->LoadAccounts();
		}
	});
}

void DispatchSwitchAccount(int32_t index) {
	DispatchOnQtMain([index] {
		if (auto *c = TryController()) {
			c->SwitchAccount(index);
		}
	});
}

void DispatchEncodeQr(std::string textUtf8) {
	DispatchOnQtMain([textUtf8 = std::move(textUtf8)] {
		if (auto *c = TryController()) {
			c->EncodeQr(QString::fromStdString(textUtf8));
		}
	});
}

void DispatchLoadStarGiftCatalog() {
	DispatchOnQtMain([] {
		if (auto *c = TryController()) {
			c->LoadStarGiftCatalog();
		}
	});
}

void DispatchSendStarGift(
		uint64_t peerIdRaw,
		uint64_t giftId,
		std::string messageUtf8,
		bool hideName,
		bool includeUpgrade) {
	DispatchOnQtMain([peerIdRaw, giftId, messageUtf8 = std::move(messageUtf8),
			hideName, includeUpgrade] {
		if (auto *c = TryController()) {
			c->SendStarGift(
				peerIdRaw,
				giftId,
				messageUtf8,
				hideName,
				includeUpgrade);
		}
	});
}

void DispatchManageStarGift(
		uint64_t peerIdRaw,
		std::string savedIdUtf8,
		std::string actionUtf8) {
	DispatchOnQtMain([peerIdRaw, savedIdUtf8 = std::move(savedIdUtf8),
			actionUtf8 = std::move(actionUtf8)] {
		if (auto *c = TryController()) {
			c->ManageStarGift(peerIdRaw, savedIdUtf8, actionUtf8);
		}
	});
}

void DispatchLoadWalletState() {
	DispatchOnQtMain([] {
		if (auto *c = TryController()) {
			c->LoadWalletState();
		}
	});
}

void DispatchWalletEstimateFee(
		std::string destinationUtf8,
		int64_t amountNano,
		std::string commentUtf8) {
	DispatchOnQtMain([destinationUtf8 = std::move(destinationUtf8),
			amountNano, commentUtf8 = std::move(commentUtf8)] {
		if (auto *c = TryController()) {
			c->WalletEstimateFee(destinationUtf8, amountNano, commentUtf8);
		}
	});
}

void DispatchWalletSend(
		std::string destinationUtf8,
		int64_t amountNano,
		std::string commentUtf8) {
	DispatchOnQtMain([destinationUtf8 = std::move(destinationUtf8),
			amountNano, commentUtf8 = std::move(commentUtf8)] {
		if (auto *c = TryController()) {
			c->WalletSend(destinationUtf8, amountNano, commentUtf8);
		}
	});
}

void DispatchOpenNativeWallet() {
	DispatchOnQtMain([] {
		if (auto *c = TryController()) {
			c->OpenNativeWallet();
		}
	});
}

void DispatchPinDialogInFolder(
		uint64_t peerIdRaw,
		int32_t filterId,
		bool pinned) {
	DispatchOnQtMain([peerIdRaw, filterId, pinned] {
		if (auto *c = TryController()) {
			c->PinDialogInFolder(peerIdRaw, filterId, pinned);
		}
	});
}

void DispatchReorderFolders(std::string idsCsv) {
	DispatchOnQtMain([idsCsv = std::move(idsCsv)] {
		if (auto *c = TryController()) {
			c->ReorderFolders(idsCsv);
		}
	});
}

void DispatchExportFolderLink(int32_t filterId, std::string title) {
	DispatchOnQtMain([filterId, title = std::move(title)] {
		if (auto *c = TryController()) {
			c->ExportFolderLink(filterId, title);
		}
	});
}

void DispatchCheckFolderLink(std::string slug) {
	DispatchOnQtMain([slug = std::move(slug)] {
		if (auto *c = TryController()) {
			c->CheckFolderLink(slug);
		}
	});
}

void DispatchJoinFolderLink(std::string slug) {
	DispatchOnQtMain([slug = std::move(slug)] {
		if (auto *c = TryController()) {
			c->JoinFolderLink(slug);
		}
	});
}

void DispatchLoadSavedSublists() {
	DispatchOnQtMain([] {
		if (auto *c = TryController()) {
			c->LoadSavedSublists();
		}
	});
}

void DispatchSetArchiveAndMute(bool enabled) {
	DispatchOnQtMain([enabled] {
		if (auto *c = TryController()) {
			c->SetArchiveAndMute(enabled);
		}
	});
}

uint64_t ActivePeerIdRaw() {
	if (detail::gBridgeShuttingDown.load(std::memory_order_acquire)
			|| !detail::gController) {
		return 0;
	}
	return detail::gController->activePeerIdRaw();
}

bool ShouldHideHostOnClose() {
	const auto mode = Core::App().settings().workMode();
	return (mode == Core::Settings::WorkMode::WindowAndTray)
		|| (mode == Core::Settings::WorkMode::TrayOnly);
}

void DispatchOpenChatTarget(
		int64_t peerIdRaw,
		int64_t topicRootId,
		int64_t msgId) {
	DispatchOnQtMain([peerIdRaw, topicRootId, msgId] {
		if (auto *c = TryController()) {
			if (topicRootId > 0) {
				c->OpenForumTopic(peerIdRaw, topicRootId);
			} else if (msgId > 0) {
				c->JumpToMessage(peerIdRaw, msgId);
			} else {
				c->OpenChat(peerIdRaw);
			}
			QJsonObject out;
			out[u"peerId"_q] = QString::number(
				static_cast<qulonglong>(peerIdRaw));
			out[u"topicRootId"_q] = QString::number(topicRootId);
			out[u"msgId"_q] = QString::number(msgId);
			PostJsonEvent("open_chat_target", detail::ToUtf8Json(out));
		}
	});
}

void DispatchStorageAction(std::string jsonUtf8) {
	DispatchOnQtMain([jsonUtf8 = std::move(jsonUtf8)] {
		if (auto *c = TryController()) {
			c->StorageAction(jsonUtf8);
		}
	});
}

void DispatchProxyAction(std::string jsonUtf8) {
	DispatchOnQtMain([jsonUtf8 = std::move(jsonUtf8)] {
		if (auto *c = TryController()) {
			c->ProxyAction(jsonUtf8);
		}
	});
}

void DispatchSetAutoLock(int32_t seconds) {
	DispatchOnQtMain([seconds] {
		if (auto *c = TryController()) {
			c->SetAutoLock(seconds);
		}
	});
}

void DispatchCloudPasswordExtra(std::string jsonUtf8) {
	DispatchOnQtMain([jsonUtf8 = std::move(jsonUtf8)] {
		if (auto *c = TryController()) {
			c->CloudPasswordExtra(jsonUtf8);
		}
	});
}

void DispatchLoadWebsites() {
	DispatchOnQtMain([] {
		if (auto *c = TryController()) {
			c->LoadWebsites();
		}
	});
}

void DispatchTerminateWebsite(uint64_t hash, bool blockBot) {
	DispatchOnQtMain([hash, blockBot] {
		if (auto *c = TryController()) {
			c->TerminateWebsite(hash, blockBot);
		}
	});
}

void DispatchSensitiveContentAction(int32_t action, bool enabled) {
	DispatchOnQtMain([action, enabled] {
		if (auto *c = TryController()) {
			c->SensitiveContentAction(action, enabled);
		}
	});
}

void DispatchGlobalPrivacyAction(std::string jsonUtf8) {
	DispatchOnQtMain([jsonUtf8 = std::move(jsonUtf8)] {
		if (auto *c = TryController()) {
			c->GlobalPrivacyAction(jsonUtf8);
		}
	});
}

void DispatchPasskeysAction(std::string jsonUtf8) {
	DispatchOnQtMain([jsonUtf8 = std::move(jsonUtf8)] {
		if (auto *c = TryController()) {
			c->PasskeysAction(jsonUtf8);
		}
	});
}

void DispatchBusinessAction(std::string jsonUtf8) {
	DispatchOnQtMain([jsonUtf8 = std::move(jsonUtf8)] {
		if (auto *c = TryController()) {
			c->BusinessAction(jsonUtf8);
		}
	});
}

void DispatchSpellcheckAction(std::string jsonUtf8) {
	DispatchOnQtMain([jsonUtf8 = std::move(jsonUtf8)] {
		if (auto *c = TryController()) {
			c->SpellcheckAction(jsonUtf8);
		}
	});
}

void DispatchHotkeysAction(std::string jsonUtf8) {
	DispatchOnQtMain([jsonUtf8 = std::move(jsonUtf8)] {
		if (auto *c = TryController()) {
			c->HotkeysAction(jsonUtf8);
		}
	});
}

void DispatchSetDownloadBoost(int32_t level) {
	DispatchOnQtMain([level] {
		if (auto *c = TryController()) {
			c->SetDownloadBoost(level);
		}
	});
}

void DispatchSaveMediaToPath(
		int64_t peerIdRaw,
		int64_t msgId,
		std::string destPathUtf8) {
	DispatchOnQtMain([peerIdRaw, msgId, destPathUtf8 = std::move(destPathUtf8)] {
		if (auto *c = TryController()) {
			c->SaveMediaToPath(peerIdRaw, msgId, destPathUtf8);
		}
	});
}

} // namespace FlutterBridge
