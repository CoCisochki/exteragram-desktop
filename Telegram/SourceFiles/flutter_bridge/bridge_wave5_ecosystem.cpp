#include "flutter_bridge/bridge_controller.h"

#include "base/openssl_help.h"
#include "core/file_utilities.h"
#include "data/components/gift_auctions.h"
#include "data/data_user_wallet_card.h"
#include "export/export_controller.h"
#include "export/export_settings.h"
#include "export/output/export_output_abstract.h"
#include "iv/iv_data.h"
#include "iv/iv_rich_page.h"
#include "lang/lang_keys.h"
#include "main/main_app_config.h"
#include "mtproto/mtproto_config.h"
#include "ui/chat/chat_style.h"
#include "wallet/wallet_address.h"
#include "wallet/wallet_collectible_record.h"
#include "wallet/wallet_key_protection.h"
#include "wallet/wallet_onramp.h"
#include "wallet/wallet_own_card.h"
#include "wallet/wallet_panel.h"
#include "wallet/wallet_rates.h"
#include "wallet/wallet_session.h"
#include "wallet/wallet_session_deposit.h"
#include "wallet/wallet_session_served.h"
#include "wallet/wallet_session_staking.h"
#include "wallet/wallet_ton_connect.h"
#include "wallet/wallet_ton_connect_emulation.h"
#include "wallet/wallet_ton_connect_link.h"
#include "wallet/wallet_unlock.h"
#include "wallet/wallet_vault.h"

#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QLocale>
#include <QRegularExpression>
#include <QStandardPaths>
#include <QTextStream>

#include <cmath>
#include <exception>

namespace FlutterBridge::detail {

namespace {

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

bool IsSessionActive(Main::Session *session) {
	if (!session) {
		return false;
	}
	auto &domain = Core::App().domain();
	return domain.started() && domain.active().maybeSession() == session;
}

std::optional<int64_t> ParseExactInt64(const QJsonValue &v) {
	if (v.isString()) {
		bool ok = false;
		const auto n = v.toString().trimmed().toLongLong(&ok);
		return ok ? std::optional<int64_t>(static_cast<int64_t>(n)) : std::nullopt;
	}
	if (v.isDouble()) {
		const double d = v.toDouble();
		constexpr double kMaxExact = 9007199254740991.0; // 2^53 - 1
		if (!std::isfinite(d) || std::floor(d) != d || d < -kMaxExact || d > kMaxExact) {
			return std::nullopt;
		}
		return static_cast<int64_t>(d);
	}
	return std::nullopt;
}

MTPMessagesFilter SearchFilterFromTab(const std::string &tab) {
	if (tab == "media") {
		return MTP_inputMessagesFilterPhotoVideo();
	} else if (tab == "photos") {
		return MTP_inputMessagesFilterPhotos();
	} else if (tab == "videos") {
		return MTP_inputMessagesFilterVideo();
	} else if (tab == "files") {
		return MTP_inputMessagesFilterDocument();
	} else if (tab == "links") {
		return MTP_inputMessagesFilterUrl();
	} else if (tab == "music") {
		return MTP_inputMessagesFilterMusic();
	} else if (tab == "voice") {
		return MTP_inputMessagesFilterRoundVoice();
	} else if (tab == "polls") {
		return MTP_inputMessagesFilterPoll();
	}
	return MTP_inputMessagesFilterEmpty();
}

QString ExportMediaLabel(const MTPMessageMedia &media) {
	return media.match([](const MTPDmessageMediaPhoto &) {
		return u"photo"_q;
	}, [](const MTPDmessageMediaDocument &) {
		return u"document"_q;
	}, [](const MTPDmessageMediaWebPage &) {
		return u"webpage"_q;
	}, [](const MTPDmessageMediaPoll &) {
		return u"poll"_q;
	}, [](const MTPDmessageMediaGeo &) {
		return u"location"_q;
	}, [](const MTPDmessageMediaContact &) {
		return u"contact"_q;
	}, [](const MTPDmessageMediaDice &) {
		return u"dice"_q;
	}, [](const auto &) {
		return QString();
	});
}

QString SanitizeFilenameSlug(const QString &raw) {
	QString s = raw.trimmed();
	static const QRegularExpression kUnsafe(u"[^a-zA-Z0-9_-]+"_q);
	s.replace(kUnsafe, u"_"_q);
	s = s.left(40);
	while (s.startsWith('_')) s.remove(0, 1);
	while (s.endsWith('_')) s.chop(1);
	return s.isEmpty() ? u"chat"_q : s;
}

int ParseFloodWaitSeconds(const QString &errorType) {
	if (!errorType.startsWith(u"FLOOD_WAIT_"_q)) {
		return 0;
	}
	bool ok = false;
	const int secs = errorType.mid(11).toInt(&ok);
	return ok ? std::clamp(secs, 1, 60) : 5;
}

struct ExportEntry {
	int64_t id = 0;
	int64_t date = 0;
	QString sender;
	QString text;
	QString mediaType;
};

struct ExportJobState {
	PeerId peerId;
	QString peerTitle;
	QString format;
	int32_t limit = 500;
	int32_t offsetId = 0;
	int32_t totalEstimate = 0;
	std::vector<ExportEntry> entries;
};

void ExtractThemeHex(
		const std::string &themeJsonUtf8,
		std::string &outHeaderHex,
		std::string &outBgHex) {
	outHeaderHex = "#17212b";
	outBgHex = "#17212b";
	const auto doc = QJsonDocument::fromJson(
		QByteArray::fromStdString(themeJsonUtf8));
	if (!doc.isObject()) {
		return;
	}
	const auto o = doc.object();
	const auto header = o.value(u"header_bg_color"_q).toString().toStdString();
	const auto bg = o.value(u"bg_color"_q).toString().toStdString();
	if (header.size() == 7 && header[0] == '#') {
		outHeaderHex = header;
	}
	if (bg.size() == 7 && bg[0] == '#') {
		outBgHex = bg;
	}
}

bool WriteExportFile(const ExportJobState &job, QString &outPath, QString &outError) {
	QString baseDir = QStandardPaths::writableLocation(
		QStandardPaths::DownloadLocation);
	if (baseDir.isEmpty()) {
		baseDir = QDir::homePath() + u"/Downloads"_q;
	}
	if (!QDir().mkpath(baseDir)) {
		outError = u"Failed to create Downloads directory"_q;
		return false;
	}
	const auto slug = SanitizeFilenameSlug(job.peerTitle);
	const auto ts = QDateTime::currentDateTime().toString(u"yyyyMMdd_HHmmss"_q);
	const bool isHtml = (job.format == u"html"_q);
	const auto fileName = QStringLiteral("exteraGram_export_%1_%2.%3")
		.arg(slug, ts, isHtml ? u"html"_q : u"json"_q);
	outPath = baseDir + u"/"_q + fileName;

	QFile f(outPath);
	if (!f.open(QIODevice::WriteOnly | QIODevice::Truncate | QIODevice::Text)) {
		outError = u"Cannot write export file: "_q + f.errorString();
		return false;
	}

	// Entries were fetched newest-first; emit chronologically.
	if (isHtml) {
		QTextStream tsOut(&f);
		tsOut.setEncoding(QStringConverter::Utf8);
		tsOut << "<!DOCTYPE html><html><head><meta charset=\"utf-8\">"
			<< "<title>" << job.peerTitle.toHtmlEscaped() << " — Chat Export</title>"
			<< "<style>body{font-family:system-ui,-apple-system,sans-serif;background:#10141b;color:#e6edf5;"
			<< "max-width:860px;margin:0 auto;padding:24px;line-height:1.45;}"
			<< "h1{font-size:20px;margin:0 0 18px;}"
			<< ".msg{padding:10px 14px;margin:8px 0;background:#19202b;border-radius:12px;}"
			<< ".meta{font-size:12px;color:#8a99ad;margin-bottom:4px;}"
			<< ".sender{color:#6ab3f3;font-weight:600;margin-right:8px;}"
			<< ".media{display:inline-block;padding:1px 6px;border-radius:6px;background:#243244;"
			<< "color:#8ec5fc;font-size:11px;margin-left:6px;}"
			<< ".text{white-space:pre-wrap;word-break:break-word;}</style></head><body>"
			<< "<h1>" << job.peerTitle.toHtmlEscaped() << "</h1>";
		for (auto it = job.entries.rbegin(); it != job.entries.rend(); ++it) {
			const auto dt = QDateTime::fromSecsSinceEpoch(it->date)
				.toString(u"yyyy-MM-dd HH:mm:ss"_q);
			tsOut << "<div class=\"msg\"><div class=\"meta\">"
				<< "<span class=\"sender\">" << it->sender.toHtmlEscaped() << "</span>"
				<< "<span>" << dt << "</span>";
			if (!it->mediaType.isEmpty()) {
				tsOut << "<span class=\"media\">" << it->mediaType.toHtmlEscaped() << "</span>";
			}
			tsOut << "</div><div class=\"text\">"
				<< it->text.toHtmlEscaped() << "</div></div>";
		}
		tsOut << "</body></html>\n";
	} else {
		QJsonArray msgs;
		for (auto it = job.entries.rbegin(); it != job.entries.rend(); ++it) {
			QJsonObject mo;
			mo[u"id"_q] = static_cast<qint64>(it->id);
			mo[u"date"_q] = static_cast<qint64>(it->date);
			mo[u"dateIso"_q] = QDateTime::fromSecsSinceEpoch(it->date)
				.toString(Qt::ISODate);
			mo[u"sender"_q] = it->sender;
			mo[u"text"_q] = it->text;
			if (!it->mediaType.isEmpty()) {
				mo[u"mediaType"_q] = it->mediaType;
			}
			msgs.append(mo);
		}
		QJsonObject root;
		root[u"peerId"_q] = QString::number(job.peerId.value);
		root[u"title"_q] = job.peerTitle;
		root[u"exportedAt"_q] = QDateTime::currentDateTimeUtc().toString(Qt::ISODate);
		root[u"count"_q] = static_cast<int>(job.entries.size());
		root[u"messages"_q] = msgs;
		f.write(QJsonDocument(root).toJson(QJsonDocument::Indented));
	}
	f.close();
	return true;
}

QString SerializeSavedStarGiftId(const Data::SavedStarGift &gift) {
	if (gift.manageId) {
		if (gift.manageId.isUser()) {
			return u"u:%1"_q.arg(gift.manageId.userMessageId().bare);
		}
		if (auto *chat = gift.manageId.chat()) {
			return u"c:%1:%2"_q
				.arg(chat->id.value)
				.arg(gift.manageId.chatSavedId());
		}
	}
	if (gift.info.unique && !gift.info.unique->slug.isEmpty()) {
		return u"s:%1"_q.arg(gift.info.unique->slug);
	}
	return QString();
}

std::optional<MTPInputSavedStarGift> ParseInputSavedStarGift(
		not_null<Main::Session*> session,
		const QString &savedId) {
	if (savedId.startsWith(u"u:"_q)) {
		bool ok = false;
		const auto msgId = savedId.mid(2).toLongLong(&ok);
		if (ok && msgId > 0) {
			return MTP_inputSavedStarGiftUser(
				MTP_int(static_cast<int32>(msgId)));
		}
	} else if (savedId.startsWith(u"c:"_q)) {
		const auto parts = savedId.mid(2).split(u':');
		if (parts.size() == 2) {
			bool okPeer = false;
			bool okSaved = false;
			const auto peerVal = parts[0].toULongLong(&okPeer);
			const auto chatSavedId = parts[1].toULongLong(&okSaved);
			if (okPeer && okSaved) {
				if (auto *chatPeer = session->data().peerLoaded(PeerId(peerVal));
						PeerInputValid(chatPeer)) {
					return MTP_inputSavedStarGiftChat(
						chatPeer->input(),
						MTP_long(chatSavedId));
				}
			}
		}
	} else if (savedId.startsWith(u"s:"_q)) {
		const auto slug = savedId.mid(2);
		if (!slug.isEmpty()) {
			return MTP_inputSavedStarGiftSlug(MTP_string(slug));
		}
	}
	return std::nullopt;
}

QString WalletPresenceString(Wallet::Presence p) {
	switch (p) {
	case Wallet::Presence::Unknown: return u"unknown"_q;
	case Wallet::Presence::Provisioning: return u"provisioning"_q;
	case Wallet::Presence::Missing: return u"missing"_q;
	case Wallet::Presence::Unavailable: return u"unavailable"_q;
	case Wallet::Presence::AddressUnreadable: return u"address_unreadable"_q;
	case Wallet::Presence::Ready: return u"ready"_q;
	}
	return u"unknown"_q;
}

QString WalletCustodyModeString(Wallet::DeviceMode mode) {
	switch (mode) {
	case Wallet::DeviceMode::Unknown: return u"unknown"_q;
	case Wallet::DeviceMode::Full: return u"full"_q;
	case Wallet::DeviceMode::ReadOnlyRestorable: return u"read_only_restorable"_q;
	case Wallet::DeviceMode::ReadOnlyNotRestorable: return u"read_only_not_restorable"_q;
	}
	return u"unknown"_q;
}

QString WalletTransferKindString(Wallet::TransferItem::Kind k) {
	using Kind = Wallet::TransferItem::Kind;
	switch (k) {
	case Kind::Transfer: return u"transfer"_q;
	case Kind::Collectible: return u"collectible"_q;
	case Kind::Onramp: return u"onramp"_q;
	case Kind::PeerTransfer: return u"peer_transfer"_q;
	case Kind::KeyChange: return u"key_change"_q;
	}
	return u"transfer"_q;
}

QString WalletTransferStatusString(Wallet::TransferItem::Status s) {
	using Status = Wallet::TransferItem::Status;
	switch (s) {
	case Status::Success: return u"success"_q;
	case Status::Failure: return u"failure"_q;
	case Status::Pending: return u"pending"_q;
	}
	return u"pending"_q;
}

QString WalletNftKindString(Gram::NftKind k) {
	switch (k) {
	case Gram::NftKind::TelegramGift: return u"telegram_gift"_q;
	case Gram::NftKind::TelegramNumber: return u"telegram_number"_q;
	case Gram::NftKind::TelegramUsername: return u"telegram_username"_q;
	case Gram::NftKind::Generic: return u"generic"_q;
	}
	return u"generic"_q;
}

QString WalletTonConnectStatusString(Wallet::TonConnectSessionStatus s) {
	using Status = Wallet::TonConnectSessionStatus;
	switch (s) {
	case Status::Pending: return u"pending"_q;
	case Status::Active: return u"active"_q;
	case Status::Closing: return u"closing"_q;
	case Status::Closed: return u"closed"_q;
	}
	return u"pending"_q;
}

QString WalletSendErrorString(Wallet::SendError err) {
	using Error = Wallet::SendError;
	switch (err) {
	case Error::None: return QString();
	case Error::InvalidRequest: return u"InvalidRequest"_q;
	case Error::AmountTooSmall: return u"AmountTooSmall"_q;
	case Error::CommentTooLong: return u"CommentTooLong"_q;
	case Error::CommentEncryptionUnavailable: return u"CommentEncryptionUnavailable"_q;
	case Error::InsufficientBalance: return u"InsufficientBalance"_q;
	case Error::InsufficientFees: return u"InsufficientFees"_q;
	case Error::PreviousUnresolved: return u"PreviousUnresolved"_q;
	case Error::AlreadySending: return u"AlreadySending"_q;
	case Error::SigningUnavailable: return u"SigningUnavailable"_q;
	case Error::Locked: return u"Locked"_q;
	case Error::Failed: return u"Failed"_q;
	case Error::Rejected: return u"Rejected"_q;
	case Error::DataInvalid: return u"DataInvalid"_q;
	case Error::KeyMismatch: return u"KeyMismatch"_q;
	case Error::KeyChanged: return u"KeyChanged"_q;
	case Error::QuoteExpired: return u"QuoteExpired"_q;
	case Error::LinkExpired: return u"LinkExpired"_q;
	case Error::CollectibleUnavailable: return u"CollectibleUnavailable"_q;
	case Error::CollectibleRejected: return u"CollectibleRejected"_q;
	case Error::Silent: return u"Silent"_q;
	case Error::SubmissionUnknown: return u"SubmissionUnknown"_q;
	case Error::NoWallet: return u"NoWallet"_q;
	case Error::WalletNotReady: return u"WalletNotReady"_q;
	case Error::UnsupportedSendMode: return u"UnsupportedSendMode"_q;
	}
	return u"Failed"_q;
}

struct PendingTonConnectEntry {
	Wallet::TonConnectSessionId sessionId = 0;
	MsgId msgId;
	QString idString;
	QString appName;
	QString appUrl;
	QString domain;
	QString kindString;
	QString traceId;
	TimeId expires = 0;
	int64_t amountNano = 0;
	int64_t feeNano = 0;
	QString feeError;
	QJsonArray emulationActions;
	Wallet::TonConnectAppRequest request;
	std::shared_ptr<const Wallet::PreparedSend> prepared;
};

struct WalletBridgeState {
	Wallet::Session *subscribedWallet = nullptr;
	bool walletEventsSubscribed = false;
	rpl::lifetime walletLifetime;
	rpl::lifetime previewLifetime;
	rpl::lifetime stakingLifetime;
	std::unique_ptr<QObject> guard;
	uint64 previewOwner = 0;
	std::shared_ptr<const Wallet::PreparedSend> lastPrepared;
	QString lastDestination;
	int64_t lastAmountNano = 0;
	QString lastComment;
	std::vector<PendingTonConnectEntry> pendingTonConnect;
	base::flat_set<QString> tonConnectInFlight;
	bool pendingRefreshInFlight = false;
	bool pendingRefreshQueued = false;
	uint64 pendingRefreshGen = 0;
};

WalletBridgeState &WalletState() {
	static WalletBridgeState state;
	if (!state.guard) {
		state.guard = std::make_unique<QObject>();
	}
	return state;
}

void ResetWalletBridgeFor(Wallet::Session *wallet) {
	auto &ws = WalletState();
	if (wallet && ws.subscribedWallet != wallet) {
		return;
	}
	ws.walletLifetime.destroy();
	ws.previewLifetime.destroy();
	ws.stakingLifetime.destroy();
	ws.previewOwner = 0;
	ws.lastPrepared.reset();
	ws.lastDestination.clear();
	ws.lastAmountNano = 0;
	ws.lastComment.clear();
	ws.pendingTonConnect.clear();
	ws.tonConnectInFlight.clear();
	ws.pendingRefreshInFlight = false;
	ws.pendingRefreshQueued = false;
	ws.pendingRefreshGen++;
	ws.walletEventsSubscribed = false;
	ws.subscribedWallet = nullptr;
	ws.guard.reset();
}

} // namespace

void ResetWalletBridgeStateImpl() {
	ResetWalletBridgeFor(nullptr);
}

namespace {

uint64 EnsureWalletPreviewOwner(
		not_null<Main::Session*> session,
		Wallet::Session &wallet) {
	auto &ws = WalletState();
	if (ws.subscribedWallet != &wallet) {
		ResetWalletBridgeFor(nullptr);
		ws.subscribedWallet = &wallet;
		session->lifetime().add([wPtr = &wallet] {
			ResetWalletBridgeFor(wPtr);
		});
	}
	if (!ws.previewOwner) {
		ws.previewLifetime.destroy();
		ws.previewOwner = wallet.createPreviewOwner(ws.previewLifetime);
	}
	return ws.previewOwner;
}

QString TonConnectActionKindString(Wallet::TonConnectActionKind k) {
	using Kind = Wallet::TonConnectActionKind;
	switch (k) {
	case Kind::Withdraw: return u"withdraw"_q;
	case Kind::Deposit: return u"deposit"_q;
	case Kind::Transfer: return u"transfer"_q;
	case Kind::Excess: return u"excess"_q;
	case Kind::CallContract: return u"call_contract"_q;
	case Kind::DeployContract: return u"deploy_contract"_q;
	case Kind::Unknown: return u"unknown"_q;
	}
	return u"unknown"_q;
}

QString TonConnectActionSideString(Wallet::TonConnectActionSide s) {
	using Side = Wallet::TonConnectActionSide;
	switch (s) {
	case Side::None: return u"none"_q;
	case Side::Incoming: return u"incoming"_q;
	case Side::Outgoing: return u"outgoing"_q;
	}
	return u"none"_q;
}

QString TonConnectRequestKindString(Wallet::TonConnectRequestKind k) {
	using Kind = Wallet::TonConnectRequestKind;
	switch (k) {
	case Kind::SendTransaction: return u"send_transaction"_q;
	case Kind::SignData: return u"sign_data"_q;
	case Kind::Disconnect: return u"disconnect"_q;
	case Kind::Invalid: return u"invalid"_q;
	case Kind::Unsupported: return u"unsupported"_q;
	}
	return u"unsupported"_q;
}

QJsonArray SerializeEmulationActions(const Wallet::TonConnectEmulation &emu) {
	QJsonArray arr;
	for (const auto &a : emu.actions) {
		QJsonObject o;
		o[u"kind"_q] = TonConnectActionKindString(a.kind);
		o[u"side"_q] = TonConnectActionSideString(a.side);
		if (a.amountNano) {
			o[u"amountNano"_q] = QString::number(static_cast<qint64>(*a.amountNano));
		}
		if (!a.counterparty.isEmpty()) {
			o[u"counterparty"_q] = a.counterparty;
		}
		arr.append(o);
	}
	return arr;
}

void RefreshPendingTonConnectRequests(
		not_null<Main::Session*> session,
		const std::shared_ptr<bool> &alive,
		Fn<void()> onUpdated) {
	auto &ws = WalletState();
	auto &wallet = session->wallet();
	if (ws.pendingRefreshInFlight) {
		ws.pendingRefreshQueued = true;
		return;
	}
	std::vector<Wallet::TonConnectSessionInfo> activeSessions;
	for (const auto &[id, info] : wallet.tonConnect().sessions()) {
		if (Wallet::TonConnectSessionConnected(info)) {
			activeSessions.push_back(info);
		}
	}
	if (activeSessions.empty()) {
		if (!ws.pendingTonConnect.empty()) {
			ws.pendingTonConnect.clear();
			if (onUpdated) onUpdated();
		}
		return;
	}
	ws.pendingRefreshInFlight = true;
	const auto gen = ++ws.pendingRefreshGen;
	const auto remaining = std::make_shared<int>(int(activeSessions.size()));
	const auto collected = std::make_shared<std::vector<PendingTonConnectEntry>>();
	const auto finishOne = [alive, session, gen, remaining, collected, onUpdated]() {
		if (!*alive || !IsSessionActive(session.get())) return;
		auto &st = WalletState();
		if (st.pendingRefreshGen != gen) return;
		if (--(*remaining) > 0) return;
		st.pendingRefreshInFlight = false;
		st.pendingTonConnect = std::move(*collected);
		const bool rerun = std::exchange(st.pendingRefreshQueued, false);
		if (onUpdated) onUpdated();
		if (rerun) {
			RefreshPendingTonConnectRequests(session, alive, onUpdated);
		}
	};
	const auto now = base::unixtime::now();
	for (const auto &sInfo : activeSessions) {
		using Flag = MTPwallet_TonConnectGetPending::Flag;
		session->api().request(MTPwallet_TonConnectGetPending(
			MTP_flags(Flag::f_session_id),
			MTPstring(),
			MTP_long(sInfo.id)
		)).done([alive, session, gen, sInfo, now, collected, finishOne](
				const MTPwallet_TonConnectPending &result) {
			if (!*alive || !IsSessionActive(session.get()) || WalletState().pendingRefreshGen != gen) return;
			const auto &data = result.data();
			const auto &reqs = data.vrequests().v;
			struct PendingReqRaw {
				MsgId msgId;
				QByteArray body;
				QString topic;
				QString traceId;
				TimeId expires = 0;
			};
			std::vector<PendingReqRaw> validReqs;
			for (const auto &r : reqs) {
				const auto &f = r.data();
				if (f.vexpires().v > now) {
					validReqs.push_back(PendingReqRaw{
						.msgId = MsgId(f.vmsg_id().v),
						.body = f.vbody().v,
						.topic = f.vtopic() ? qs(*f.vtopic()) : u"send_transaction"_q,
						.traceId = qs(f.vtrace_id().value_or_empty()),
						.expires = f.vexpires().v,
					});
				}
			}
			if (validReqs.empty()) {
				finishOne();
				return;
			}
			auto &wallet = session->wallet();
			const auto subLeft = std::make_shared<int>(int(validReqs.size()));
			const auto subDone = [finishOne, subLeft]() {
				if (--(*subLeft) <= 0) {
					finishOne();
				}
			};
			const auto processWithKey = [alive, session, gen, sInfo, validReqs, collected, subDone](
					const Wallet::TonConnectKey &key) {
				if (!*alive || !IsSessionActive(session.get()) || WalletState().pendingRefreshGen != gen) return;
				if (!key) {
					for (const auto &f : validReqs) {
						PendingTonConnectEntry entry;
						entry.sessionId = sInfo.id;
						entry.msgId = f.msgId;
						entry.idString = QString::number(f.msgId.bare);
						entry.appName = sInfo.manifest ? sInfo.manifest->name : QString();
						entry.appUrl = sInfo.manifest ? sInfo.manifest->url : QString();
						entry.domain = Wallet::TonConnectHost(entry.appUrl);
						entry.kindString = f.topic;
						entry.traceId = f.traceId;
						entry.expires = f.expires;
						collected->push_back(std::move(entry));
						subDone();
					}
					return;
				}
				auto &w = session->wallet();
				const auto owner = EnsureWalletPreviewOwner(session, w);
				for (const auto &f : validReqs) {
					const auto msgId = f.msgId;
					const auto traceId = f.traceId;
					const auto expires = f.expires;
					w.decryptTonConnectRequest(
						key,
						f.body,
						[alive, session, gen, sInfo, msgId, traceId, expires, owner, collected, subDone](
								Wallet::TonConnectAppRequest req) {
							if (!*alive || !IsSessionActive(session.get()) || WalletState().pendingRefreshGen != gen) return;
							PendingTonConnectEntry entry;
							entry.sessionId = sInfo.id;
							entry.msgId = msgId;
							entry.idString = QString::number(msgId.bare);
							entry.appName = sInfo.manifest ? sInfo.manifest->name : QString();
							entry.appUrl = sInfo.manifest ? sInfo.manifest->url : QString();
							entry.domain = Wallet::TonConnectHost(entry.appUrl);
							entry.kindString = TonConnectRequestKindString(req.kind);
							entry.traceId = traceId;
							entry.expires = expires;
							entry.request = req;
							if (req.kind == Wallet::TonConnectRequestKind::SendTransaction && req.transfer) {
								entry.amountNano = req.transfer->totalNano;
								auto entryPtr = std::make_shared<PendingTonConnectEntry>(std::move(entry));
								session->wallet().estimateTonConnect(
									owner,
									req.transfer,
									[alive, session, gen, entryPtr, collected, subDone](Wallet::FeeResult feeRes) {
										if (!*alive || !IsSessionActive(session.get()) || WalletState().pendingRefreshGen != gen) return;
										if (feeRes.error == Wallet::SendError::None) {
											entryPtr->feeNano = feeRes.feeNano;
											entryPtr->prepared = std::move(feeRes.prepared);
										} else {
											entryPtr->feeError = WalletSendErrorString(feeRes.error);
										}
										if (feeRes.emulation) {
											entryPtr->emulationActions = SerializeEmulationActions(*feeRes.emulation);
										}
										collected->push_back(std::move(*entryPtr));
										subDone();
									});
							} else {
								collected->push_back(std::move(entry));
								subDone();
							}
						},
						[subDone]() {
							subDone();
						});
				}
			};
			if (const auto cached = wallet.tonConnect().key(sInfo.id)) {
				processWithKey(cached);
			} else if (Wallet::VaultUnlockSilent(session)) {
				wallet.tonConnect().acquireSilentKey(
					sInfo.id,
					[processWithKey](Wallet::TonConnectKeyResult kr) {
						processWithKey(kr.key);
					});
			} else {
				processWithKey(Wallet::TonConnectKey{});
			}
		}).fail([finishOne](const MTP::Error &) {
			finishOne();
		}).send();
	}
}

struct BridgeVaultUnlockJob {
	Wallet::VaultWrap wrap;
	Wallet::SecureBytes passcode;
	std::optional<Wallet::SecureBytes> key;

	void run() {
		auto utf8 = QByteArray(
			reinterpret_cast<const char*>(passcode.span().data()),
			passcode.size());
		const auto cleanse = gsl::finally([&] {
			if (!utf8.isEmpty()) {
				OPENSSL_cleanse(utf8.data(), utf8.size());
			}
			passcode.clear();
		});
		if (const auto wrapKey = Wallet::DeriveVaultWrapKey(wrap, utf8)) {
			key = Wallet::UnwrapVaultKey(wrap, *wrapKey);
		}
	}
};

void ResolveCloudPassword(
		not_null<Main::Session*> session,
		const std::shared_ptr<bool> &alive,
		const QString &password,
		Fn<void(std::optional<Core::CloudPasswordResult>)> done,
		Fn<void(QString)> fail) {
	if (password.isEmpty()) {
		done(std::nullopt);
		return;
	}
	const auto compute = [password, done, fail](const Core::CloudPasswordState &st) {
		if (!st.hasPassword || !st.mtp.request) {
			done(std::nullopt);
			return;
		}
		auto utf8 = password.toUtf8();
		const auto cleanse = gsl::finally([&] {
			if (!utf8.isEmpty()) {
				OPENSSL_cleanse(utf8.data(), utf8.size());
			}
		});
		const auto hash = Core::ComputeCloudPasswordHash(
			st.mtp.request.algo,
			bytes::make_span(utf8));
		auto check = Core::ComputeCloudPasswordCheck(st.mtp.request, hash);
		if (!check) {
			fail(u"PASSWORD_CHECK_FAILED"_q);
			return;
		}
		done(std::move(check));
	};
	if (const auto cur = session->api().cloudPassword().stateCurrent(); cur && cur->mtp.request) {
		compute(*cur);
		return;
	}
	session->api().cloudPassword().reload([alive, session, compute, fail](
			std::optional<Core::CloudPasswordState> st) {
		if (!*alive || !IsSessionActive(session.get())) return;
		if (!st) {
			fail(u"PASSWORD_STATE_UNAVAILABLE"_q);
			return;
		}
		compute(*st);
	});
}

Wallet::CustodyInstaller MakeHeadlessCustodyInstaller(
		not_null<Main::Session*> session,
		const std::shared_ptr<bool> &alive,
		const QString &passcode,
		Wallet::VaultAuthorization existingGrant = nullptr) {
	return [session, alive, passcode, existingGrant](Wallet::CustodyInstallRequest request) {
		if (!*alive || !IsSessionActive(session.get())) {
			request.ready({});
			return;
		}
		auto &vault = session->wallet().vault();
		const auto reading = vault.reading();
		const auto live = (reading.state == Wallet::KeyringReading::State::Read)
			&& vault.hasLiveEntries(reading.keyring);

		auto armNew = [&vault, session, passcode, ready = request.ready]() mutable {
			auto prepared = passcode.isEmpty()
				? Wallet::PrepareVaultOpenWrap()
				: Wallet::PrepareVaultPasscodeWrap(passcode.toUtf8());
			if (!prepared) {
				ready({});
				return;
			}
			auto grant = std::make_shared<Wallet::VaultGrant>(
				vault.arm(session->uniqueId(), std::move(*prepared)));
			if (!grant->valid()) {
				ready({});
				return;
			}
			ready({ .grant = std::move(grant) });
		};

		if (!live) {
			armNew();
			return;
		}
		if (vault.unusable()) {
			if (!request.resetUnusableVault) {
				request.ready({});
				return;
			}
			request.resetUnusableVault(std::nullopt, [alive, session, passcode, ready = request.ready](
					Wallet::CustodyResetResult res) mutable {
				if (!*alive || !IsSessionActive(session.get()) || res != Wallet::CustodyResetResult::Done) {
					ready({});
					return;
				}
				auto &v = session->wallet().vault();
				auto prepared = passcode.isEmpty()
					? Wallet::PrepareVaultOpenWrap()
					: Wallet::PrepareVaultPasscodeWrap(passcode.toUtf8());
				if (!prepared) {
					ready({});
					return;
				}
				auto grant = std::make_shared<Wallet::VaultGrant>(
					v.arm(session->uniqueId(), std::move(*prepared)));
				ready({ .grant = grant->valid() ? std::move(grant) : nullptr });
			});
			return;
		}
		if (reading.keyring.wrap.kind == Wallet::VaultKind::Open) {
			armNew();
			return;
		}
		if (existingGrant && existingGrant->valid()) {
			request.ready({ .grant = existingGrant });
			return;
		}
		if (vault.retained()) {
			auto grant = std::make_shared<Wallet::VaultGrant>(
				vault.grant(session->uniqueId()));
			request.ready({ .grant = grant->valid() ? std::move(grant) : nullptr });
			return;
		}
		if (passcode.isEmpty()) {
			request.ready({});
			return;
		}
		const auto epoch = vault.clearEpoch();
		Storage::DeriveOnWorker(
			BridgeVaultUnlockJob{
				.wrap = reading.keyring.wrap,
				.passcode = Wallet::SecureBytes(passcode.toUtf8()),
			},
			[alive, session, epoch, ready = request.ready](BridgeVaultUnlockJob &&job) mutable {
				if (!*alive || !IsSessionActive(session.get())) {
					ready({});
					return;
				}
				auto &v = session->wallet().vault();
				if (!job.key || !v.current(session->uniqueId(), epoch)
					|| !v.unlockWith(std::move(*job.key), epoch)) {
					ready({});
					return;
				}
				auto grant = std::make_shared<Wallet::VaultGrant>(
					v.grant(session->uniqueId()));
				ready({ .grant = grant->valid() ? std::move(grant) : nullptr });
			});
	};
}

void AcquireHeadlessKeyAuth(
		not_null<Main::Session*> session,
		const std::shared_ptr<bool> &alive,
		const QString &passcode,
		bool mayInstall,
		Fn<void(Wallet::KeyAuthorization)> done,
		Fn<void(QString)> fail) {
	if (Wallet::VaultUnlockSilent(session)) {
		if (auto grant = Wallet::AcquireSilentVaultUnlock(session)) {
			Wallet::KeyAuthorization auth;
			auth.grant = std::move(grant);
			if (mayInstall) {
				auth.install = MakeHeadlessCustodyInstaller(
					session,
					alive,
					passcode,
					auth.grant);
			}
			done(std::move(auth));
			return;
		}
	}
	auto &vault = session->wallet().vault();
	const auto reading = vault.reading();
	if (mayInstall && (!vault.hasLiveEntries() || vault.unusable()
			|| reading.state == Wallet::KeyringReading::State::Absent)) {
		done(Wallet::KeyAuthorization{
			.install = MakeHeadlessCustodyInstaller(session, alive, passcode),
		});
		return;
	}
	if (reading.state == Wallet::KeyringReading::State::Read
		&& reading.keyring.wrap.kind == Wallet::VaultKind::Passcode) {
		if (passcode.isEmpty()) {
			fail(u"VAULT_LOCKED"_q);
			return;
		}
		const auto epoch = vault.clearEpoch();
		Storage::DeriveOnWorker(
			BridgeVaultUnlockJob{
				.wrap = reading.keyring.wrap,
				.passcode = Wallet::SecureBytes(passcode.toUtf8()),
			},
			[alive, session, epoch, mayInstall, passcode, done, fail](
					BridgeVaultUnlockJob &&job) {
				if (!*alive || !IsSessionActive(session.get())) return;
				auto &v = session->wallet().vault();
				if (!job.key || !v.current(session->uniqueId(), epoch)
					|| !v.unlockWith(std::move(*job.key), epoch)) {
					fail(u"WRONG_PASSCODE"_q);
					return;
				}
				auto grant = std::make_shared<Wallet::VaultGrant>(
					v.grant(session->uniqueId()));
				if (!grant->valid()) {
					fail(u"VAULT_LOCKED"_q);
					return;
				}
				Wallet::KeyAuthorization auth;
				auth.grant = std::move(grant);
				if (mayInstall) {
					auth.install = MakeHeadlessCustodyInstaller(
						session,
						alive,
						passcode,
						auth.grant);
				}
				done(std::move(auth));
			});
		return;
	}
	fail(u"VAULT_UNAVAILABLE"_q);
}

void SerializeStarGiftFields(
		CoreBridgeController &ctrl,
		not_null<Main::Session*> session,
		const Data::StarGift &info,
		const Data::SavedStarGift *saved,
		QJsonObject &o,
		PeerData *targetPeer = nullptr) {
	const auto rarityLabel = [](const Data::UniqueGiftAttribute &attr) {
		switch (attr.rarityType()) {
		case Data::UniqueGiftRarity::Uncommon: return u"Uncommon"_q;
		case Data::UniqueGiftRarity::Rare: return u"Rare"_q;
		case Data::UniqueGiftRarity::Epic: return u"Epic"_q;
		case Data::UniqueGiftRarity::Legendary: return u"Legendary"_q;
		case Data::UniqueGiftRarity::Default: break;
		}
		const int permille = attr.rarityPermille();
		return (permille > 0)
			? (QString::number(
				permille / 10.0,
				'f',
				(permille % 10 == 0) ? 0 : 1) + u"%"_q)
			: u"< 0.1%"_q;
	};
	DocumentData *doc = info.document.get();
	if (doc) {
		ctrl.RegisterDoc(doc);
	}
	o[u"id"_q] = QString::number(static_cast<qulonglong>(info.id));
	o[u"docId"_q] = doc
		? QString::number(static_cast<qulonglong>(doc->id))
		: u"0"_q;
	o[u"stars"_q] = static_cast<qint64>(info.stars);
	o[u"convertStars"_q] = static_cast<qint64>(
		saved ? saved->starsConverted : info.starsConverted);
	o[u"upgradeStars"_q] = static_cast<qint64>(info.starsToUpgrade);
	o[u"limited"_q] = (info.limitedCount > 0);
	o[u"soldOut"_q] = static_cast<bool>(info.soldOut);
	o[u"birthday"_q] = static_cast<bool>(info.birthday);
	o[u"requirePremium"_q] = static_cast<bool>(info.requirePremium);
	o[u"limitedCount"_q] = info.limitedCount;
	o[u"limitedLeft"_q] = info.limitedLeft;
	o[u"availabilityRemains"_q] = info.limitedLeft;
	o[u"availabilityIssued"_q] = std::max(0, info.limitedCount - info.limitedLeft);
	o[u"availabilityTotal"_q] = info.limitedCount;
	o[u"resellCount"_q] = info.resellCount;
	o[u"resellMinStars"_q] = static_cast<qint64>(info.starsResellMin);
	o[u"auctionSlug"_q] = info.auctionSlug;
	o[u"auctionStartDate"_q] = static_cast<qint64>(info.auctionStartDate);
	o[u"isAuction"_q] = info.auction();

	const bool isUnique = (info.unique != nullptr);
	o[u"isUnique"_q] = isUnique;
	if (const auto &unique = info.unique) {
		DocumentData *modelDoc = unique->model.document.get();
		DocumentData *patternDoc = unique->pattern.document.get();
		if (modelDoc && !modelDoc->isNull()) {
			ctrl.RegisterDoc(modelDoc);
		} else {
			modelDoc = nullptr;
		}
		if (patternDoc && !patternDoc->isNull()) {
			ctrl.RegisterDoc(patternDoc);
		} else {
			patternDoc = nullptr;
		}
		o[u"modelDocId"_q] = modelDoc
			? QString::number(static_cast<qulonglong>(modelDoc->id))
			: u"0"_q;
		o[u"patternDocId"_q] = patternDoc
			? QString::number(static_cast<qulonglong>(patternDoc->id))
			: u"0"_q;
		o[u"uniqueId"_q] = QString::number(static_cast<qulonglong>(unique->id));
		o[u"title"_q] = unique->title;
		o[u"number"_q] = unique->number;
		o[u"num"_q] = unique->number;
		o[u"slug"_q] = unique->slug;
		o[u"backdropCenter"_q] = static_cast<qint64>(unique->backdrop.centerColor.rgba());
		o[u"backdropEdge"_q] = static_cast<qint64>(unique->backdrop.edgeColor.rgba());
		o[u"backdropPattern"_q] = static_cast<qint64>(unique->backdrop.patternColor.rgba());
		o[u"backdropText"_q] = static_cast<qint64>(unique->backdrop.textColor.rgba());
		o[u"modelName"_q] = unique->model.name;
		o[u"modelRarity"_q] = unique->model.rarityValue;
		o[u"modelRarityLabel"_q] = rarityLabel(unique->model);
		o[u"patternName"_q] = unique->pattern.name;
		o[u"patternRarity"_q] = unique->pattern.rarityValue;
		o[u"patternRarityLabel"_q] = rarityLabel(unique->pattern);
		o[u"backdropName"_q] = unique->backdrop.name;
		o[u"backdropRarity"_q] = unique->backdrop.rarityValue;
		o[u"backdropRarityLabel"_q] = rarityLabel(unique->backdrop);
		o[u"backdropCenterColor"_q] = static_cast<qint64>(unique->backdrop.centerColor.rgba());
		o[u"backdropEdgeColor"_q] = static_cast<qint64>(unique->backdrop.edgeColor.rgba());
		o[u"ownerPeerId"_q] = unique->ownerId
			? QString::number(static_cast<qulonglong>(unique->ownerId.value))
			: u"0"_q;
		o[u"ownerName"_q] = unique->ownerName;
		o[u"ownerAddress"_q] = unique->ownerAddress;
		o[u"giftAddress"_q] = unique->giftAddress;
		o[u"resaleStars"_q] = static_cast<qint64>(unique->starsForResale);
		o[u"resaleNanoTon"_q] = QString::number(static_cast<qint64>(unique->nanoTonForResale));
		o[u"transferStars"_q] = static_cast<qint64>(unique->starsForTransfer);
		o[u"canExportAt"_q] = static_cast<qint64>(unique->exportAt);
		o[u"canTransferAt"_q] = static_cast<qint64>(unique->canTransferAt);
		o[u"canResellAt"_q] = static_cast<qint64>(unique->canResellAt);
		o[u"canCraftAt"_q] = static_cast<qint64>(unique->canCraftAt);
		o[u"craftChancePermille"_q] = unique->craftChancePermille;
		o[u"crafted"_q] = unique->crafted;
		o[u"burned"_q] = unique->burned;
		o[u"starsMinOffer"_q] = static_cast<qint64>(unique->starsMinOffer);
		o[u"nanoTonMinOffer"_q] = QString::number(static_cast<qint64>(unique->nanoTonMinOffer));
		o[u"valueCurrency"_q] = unique->value ? unique->value->currency : QString();
		o[u"valueAmount"_q] = static_cast<qint64>(
			unique->value ? unique->value->valuePrice : 0);
		o[u"valueFloorAmount"_q] = static_cast<qint64>(
			unique->value ? unique->value->minimumPrice : 0);
		o[u"valueAverageAmount"_q] = static_cast<qint64>(
			unique->value ? unique->value->averagePrice : 0);
		const bool tonOnly = static_cast<bool>(info.resellTonOnly)
			|| unique->onlyAcceptTon;
		o[u"onlyAcceptTon"_q] = unique->onlyAcceptTon;
		o[u"resaleTonOnly"_q] = tonOnly;
		o[u"resellTonOnly"_q] = tonOnly;
		o[u"onchainSale"_q] = unique->onchainSale;
		bool worn = false;
		{
			PeerData *wornPeer = targetPeer ? targetPeer : session->user().get();
			const auto status = wornPeer->emojiStatusId();
			if (status.collectible && status.collectible->id == unique->id) {
				worn = true;
			}
			if (const auto &c = wornPeer->colorCollectible();
					c && c->collectibleId == unique->id) {
				worn = true;
			}
			if (const auto &cp = wornPeer->colorProfileCollectible();
					cp && cp->collectibleId == unique->id) {
				worn = true;
			}
		}
		o[u"worn"_q] = worn;
		{
			PeerData *wornPeer = targetPeer ? targetPeer : session->user().get();
			const auto status = wornPeer->emojiStatusId();
			o[u"wornInStatus"_q] = static_cast<bool>(
				status.collectible && status.collectible->id == unique->id);
		}
	} else {
		o[u"modelDocId"_q] = u"0"_q;
		o[u"patternDocId"_q] = u"0"_q;
		o[u"worn"_q] = false;
		o[u"wornInStatus"_q] = false;
		o[u"resaleTonOnly"_q] = static_cast<bool>(info.resellTonOnly);
		o[u"resellTonOnly"_q] = static_cast<bool>(info.resellTonOnly);
		o[u"uniqueId"_q] = QString();
		o[u"title"_q] = info.resellTitle.isEmpty()
			? (saved ? u"Star Gift"_q : QString())
			: info.resellTitle;
		o[u"number"_q] = 0;
		o[u"num"_q] = saved ? saved->giftNum : 0;
		o[u"slug"_q] = QString();
		o[u"modelName"_q] = QString();
		o[u"modelRarity"_q] = 0;
		o[u"modelRarityLabel"_q] = QString();
		o[u"patternName"_q] = QString();
		o[u"patternRarity"_q] = 0;
		o[u"patternRarityLabel"_q] = QString();
		o[u"backdropName"_q] = QString();
		o[u"backdropRarity"_q] = 0;
		o[u"backdropRarityLabel"_q] = QString();
		o[u"backdropCenterColor"_q] = 0;
		o[u"backdropEdgeColor"_q] = 0;
		o[u"ownerPeerId"_q] = u"0"_q;
		o[u"ownerName"_q] = QString();
		o[u"ownerAddress"_q] = QString();
		o[u"giftAddress"_q] = QString();
		o[u"resaleStars"_q] = -1;
		o[u"resaleNanoTon"_q] = u"-1"_q;
		o[u"transferStars"_q] = -1;
		o[u"canExportAt"_q] = 0;
		o[u"canTransferAt"_q] = 0;
		o[u"canResellAt"_q] = 0;
		o[u"canCraftAt"_q] = 0;
		o[u"craftChancePermille"_q] = 0;
		o[u"crafted"_q] = false;
		o[u"burned"_q] = false;
		o[u"starsMinOffer"_q] = -1;
		o[u"nanoTonMinOffer"_q] = u"0"_q;
		o[u"valueCurrency"_q] = QString();
		o[u"valueAmount"_q] = 0;
		o[u"valueFloorAmount"_q] = 0;
		o[u"valueAverageAmount"_q] = 0;
		if (const auto &bg = info.background) {
			o[u"backdropCenter"_q] = static_cast<qint64>(bg->center.rgba());
			o[u"backdropEdge"_q] = static_cast<qint64>(bg->edge.rgba());
			o[u"backdropPattern"_q] = static_cast<qint64>(bg->edge.rgba());
			o[u"backdropText"_q] = static_cast<qint64>(bg->text.rgba());
		} else {
			o[u"backdropCenter"_q] = 0;
			o[u"backdropEdge"_q] = 0;
			o[u"backdropPattern"_q] = 0;
			o[u"backdropText"_q] = 0;
		}
	}

	QJsonArray colIds;
	if (saved) {
		for (const int cid : saved->collectionIds) {
			colIds.append(cid);
		}
		o[u"savedId"_q] = SerializeSavedStarGiftId(*saved);
		o[u"message"_q] = saved->message.text;
		o[u"date"_q] = static_cast<qint64>(saved->date);
		o[u"anonymous"_q] = saved->anonymous;
		o[u"pinned"_q] = saved->pinned;
		o[u"upgradable"_q] = saved->upgradable;
		o[u"canUpgrade"_q] = saved->upgradable;
		o[u"hidden"_q] = saved->hidden;
		o[u"refunded"_q] = saved->refunded;
		const auto convertPeriodMax =
			session->appConfig().stargiftConvertPeriodMax();
		const auto convertExpiresAt = (saved->starsConverted > 0 && saved->date > 0)
			? (static_cast<int64_t>(saved->date)
				+ static_cast<int64_t>(convertPeriodMax))
			: int64_t(0);
		const bool withinConvertPeriod = (saved->date <= 0)
			|| (convertPeriodMax <= 0)
			|| (static_cast<int64_t>(base::unixtime::now()) < convertExpiresAt);
		o[u"converted"_q] = false;
		o[u"canConvert"_q] = (saved->starsConverted > 0)
			&& !info.unique
			&& !saved->refunded
			&& withinConvertPeriod;
		o[u"convertPeriodMax"_q] = static_cast<qint64>(convertPeriodMax);
		o[u"convertExpiresAt"_q] = static_cast<qint64>(convertExpiresAt);
		o[u"saved"_q] = !saved->hidden;
		o[u"canSave"_q] = saved->hidden;
		QString fromName = u"Anonymous"_q;
		QString fromPeerId = u"0"_q;
		if (!saved->anonymous && saved->fromId) {
			fromPeerId = QString::number(
				static_cast<qulonglong>(saved->fromId.value));
			if (auto *fromPeer = session->data().peerLoaded(saved->fromId)) {
				fromName = fromPeer->name();
			}
		}
		o[u"fromName"_q] = fromName;
		o[u"fromPeerId"_q] = fromPeerId;
	} else {
		o[u"fromPeerId"_q] = u"0"_q;
	}
	o[u"collectionIds"_q] = colIds;
}

void SubmitStarGiftStarsInvoice(
		not_null<Main::Session*> session,
		const std::shared_ptr<bool> &alive,
		const MTPInputInvoice &invoice,
		Fn<void(bool ok, const QString &error)> done) {
	session->api().request(MTPpayments_GetPaymentForm(
		MTP_flags(0),
		invoice,
		MTPDataJSON()
	)).done([alive, session, invoice, done](const MTPpayments_PaymentForm &result) {
		if (!*alive || !IsSessionActive(session.get())) return;
		int64 formId = 0;
		bool hasForm = false;
		result.match([&](const MTPDpayments_paymentFormStarGift &data) {
			formId = data.vform_id().v;
			hasForm = true;
		}, [&](const MTPDpayments_paymentFormStars &data) {
			formId = data.vform_id().v;
			hasForm = true;
		}, [](const MTPDpayments_paymentForm &) {});
		if (!hasForm) {
			done(false, u"UNEXPECTED_PAYMENT_FORM"_q);
			return;
		}
		session->api().request(MTPpayments_SendStarsForm(
			MTP_long(formId),
			invoice
		)).done([alive, session, done](const MTPpayments_PaymentResult &payResult) {
			if (!*alive || !IsSessionActive(session.get())) return;
			payResult.match([&](const MTPDpayments_paymentResult &data) {
				session->api().applyUpdates(data.vupdates());
				session->credits().load(true);
				done(true, QString());
			}, [&](const MTPDpayments_paymentVerificationNeeded &) {
				done(false, u"VERIFICATION_NEEDED"_q);
			});
		}).fail([alive, session, done](const MTP::Error &error) {
			if (!*alive || !IsSessionActive(session.get())) return;
			done(false, error.type());
		}).send();
	}).fail([alive, session, done](const MTP::Error &error) {
		if (!*alive || !IsSessionActive(session.get())) return;
		done(false, error.type());
	}).send();
}

void ResolveWalletDestination(
		Wallet::Session &wallet,
		const QString &destination,
		Fn<void(QString resolvedAddress, bool bounce)> done,
		Fn<void(QString error)> fail) {
	const auto trimmedDest = destination.trimmed();
	if (trimmedDest.isEmpty()) {
		fail(u"InvalidAddress"_q);
		return;
	}
	if (const auto parsed = Wallet::ParseAddress(trimmedDest)) {
		if (parsed->testnet) {
			fail(u"TestnetUnsupported"_q);
			return;
		}
		done(parsed->raw, parsed->bounceable);
		return;
	}
	wallet.resolveDnsName(
		trimmedDest,
		[done = std::move(done), fail](std::optional<QString> resolved) {
			if (!resolved || resolved->trimmed().isEmpty()) {
				fail(u"AddressNotFound"_q);
				return;
			}
			const auto parsed = Wallet::ParseAddress(*resolved);
			if (!parsed || parsed->testnet) {
				fail(u"InvalidAddress"_q);
				return;
			}
			done(parsed->raw, parsed->bounceable);
		},
		[fail = std::move(fail)](Wallet::DnsLookupError err) {
			fail(err == Wallet::DnsLookupError::Busy
				? u"DnsBusy"_q
				: u"DnsLookupFailed"_q);
		});
}

void EmitUnavailableWalletState() {
	QJsonObject ownCard;
	ownCard[u"background"_q] = QString();
	ownCard[u"stickers"_q] = QJsonArray();
	QJsonObject out;
	out[u"available"_q] = false;
	out[u"status"_q] = u"unavailable"_q;
	out[u"presence"_q] = u"unavailable"_q;
	out[u"custodyMode"_q] = u"unknown"_q;
	out[u"signingReady"_q] = false;
	out[u"ready"_q] = false;
	out[u"locked"_q] = false;
	out[u"vaultUnlocked"_q] = false;
	out[u"addressRaw"_q] = QString();
	out[u"addressFriendly"_q] = QString();
	out[u"balanceNano"_q] = u"0"_q;
	out[u"fiatCurrency"_q] = QString();
	out[u"fiatRate"_q] = 0.0;
	out[u"backupEnabled"_q] = false;
	out[u"canExportPhrase"_q] = false;
	out[u"canEnableBackup"_q] = false;
	out[u"historyHasNext"_q] = false;
	out[u"collectiblesHasNext"_q] = false;
	out[u"ownCard"_q] = ownCard;
	out[u"transfers"_q] = QJsonArray();
	out[u"collectibles"_q] = QJsonArray();
	out[u"tonConnectSessions"_q] = QJsonArray();
	out[u"pendingTonConnect"_q] = QJsonArray();
	PostJsonEvent("wallet_state", ToUtf8Json(out));
}

} // namespace

void OpenUniqueGiftBySlugFromBridge(
		CoreBridgeController &ctrl,
		not_null<Main::Session*> session,
		const QString &slug,
		const std::shared_ptr<bool> &alive) {
	if (slug.isEmpty()) {
		return;
	}
	CoreBridgeController *ctrlPtr = &ctrl;
	session->api().request(MTPpayments_GetUniqueStarGift(
		MTP_string(slug)
	)).done([ctrlPtr, session, alive, slug](
			const MTPpayments_UniqueStarGift &result) {
		if (!*alive || !IsSessionActive(session.get())) {
			return;
		}
		const auto &data = result.data();
		session->data().processUsers(data.vusers());
		session->data().processChats(data.vchats());
		if (const auto gift = Api::FromTL(session, data.vgift())) {
			QJsonObject o;
			SerializeStarGiftFields(*ctrlPtr, session, *gift, nullptr, o);
			o[u"slug"_q] = slug;
			QJsonObject out;
			out[u"slug"_q] = slug;
			out[u"gift"_q] = o;
			out[u"error"_q] = QString();
			PostJsonEvent("deeplink_unique_gift", ToUtf8Json(out));
		}
	}).fail([session, alive, slug](const MTP::Error &error) {
		if (!*alive || !IsSessionActive(session.get())) {
			return;
		}
		QJsonObject out;
		out[u"slug"_q] = slug;
		out[u"error"_q] = error.type();
		PostJsonEvent("deeplink_unique_gift", ToUtf8Json(out));
	}).send();
}

// ---------------------------------------------------------------------------
// 5A. Telegram Premium, Stars, Star Gifts & Boosts
// ---------------------------------------------------------------------------

QJsonObject CoreBridgeController::SerializeCreditsHistoryEntry(
		const Data::CreditsHistoryEntry &e) {
	using PeerType = Data::CreditsHistoryEntry::PeerType;
	QString peerTypeStr;
	QString peerTypeLabel;
	switch (e.peerType) {
	case PeerType::Peer:
		peerTypeStr = u"peer"_q;
		break;
	case PeerType::AppStore:
		peerTypeStr = u"app_store"_q;
		peerTypeLabel = u"App Store"_q;
		break;
	case PeerType::PlayMarket:
		peerTypeStr = u"play_market"_q;
		peerTypeLabel = u"Google Play"_q;
		break;
	case PeerType::Fragment:
		peerTypeStr = u"fragment"_q;
		peerTypeLabel = u"Fragment"_q;
		break;
	case PeerType::PremiumBot:
		peerTypeStr = u"premium_bot"_q;
		peerTypeLabel = u"PremiumBot"_q;
		break;
	case PeerType::Ads:
		peerTypeStr = u"ads"_q;
		peerTypeLabel = u"Telegram Ads"_q;
		break;
	case PeerType::API:
		peerTypeStr = u"api"_q;
		peerTypeLabel = u"Telegram API"_q;
		break;
	case PeerType::Unsupported:
		peerTypeStr = u"unsupported"_q;
		break;
	}

	QString peerTitle;
	if (_session && e.barePeerId != 0) {
		if (auto *p = _session->data().peerLoaded(PeerId(e.barePeerId))) {
			peerTitle = p->name();
		}
	}
	if (peerTitle.isEmpty()) {
		peerTitle = peerTypeLabel;
	}

	if (_session && e.bareGiftStickerId != 0) {
		if (auto *doc = _session->data().document(e.bareGiftStickerId).get();
				doc && !doc->isNull()) {
			RegisterDoc(doc);
		}
	}

	QString txKind = u"generic"_q;
	if (e.giftOffer) {
		txKind = u"gift_offer"_q;
	} else if (e.giftResale) {
		txKind = u"gift_resale"_q;
	} else if (e.giftUpgraded) {
		txKind = u"gift_upgraded"_q;
	} else if (e.stargift) {
		txKind = u"stargift"_q;
	} else if (e.reaction) {
		txKind = u"reaction"_q;
	} else if (e.paidMessagesCount > 0) {
		txKind = u"paid_messages"_q;
	} else if (e.subscriptionUntil.isValid()) {
		txKind = u"subscription"_q;
	} else if (e.gift) {
		txKind = u"gift"_q;
	} else if (e.peerType == PeerType::Fragment
			|| e.peerType == PeerType::AppStore
			|| e.peerType == PeerType::PlayMarket
			|| e.peerType == PeerType::PremiumBot) {
		txKind = u"topup"_q;
	}

	QJsonObject t;
	t[u"id"_q] = e.id;
	t[u"title"_q] = e.title.isEmpty()
		? (!peerTitle.isEmpty()
			? peerTitle
			: (e.gift ? u"Gift"_q : (e.stargift ? u"Star Gift"_q : u"Transaction"_q)))
		: e.title;
	t[u"description"_q] = e.description.text;
	t[u"date"_q] = static_cast<qint64>(e.date.toSecsSinceEpoch());
	t[u"amount"_q] = static_cast<qint64>(e.credits.whole());
	t[u"amountNano"_q] = QString::number(static_cast<qint64>(e.credits.nano()));
	t[u"isTon"_q] = e.credits.ton();
	t[u"in"_q] = static_cast<bool>(e.in);
	t[u"refunded"_q] = static_cast<bool>(e.refunded);
	t[u"pending"_q] = static_cast<bool>(e.pending);
	t[u"failed"_q] = static_cast<bool>(e.failed);
	t[u"peerId"_q] = QString::number(static_cast<qulonglong>(e.barePeerId));
	t[u"actorId"_q] = QString::number(static_cast<qulonglong>(e.bareActorId));
	t[u"peerTitle"_q] = peerTitle;
	t[u"peerType"_q] = peerTypeStr;
	t[u"giftStickerDocId"_q] = QString::number(
		static_cast<qulonglong>(e.bareGiftStickerId));
	t[u"msgId"_q] = QString::number(static_cast<qulonglong>(e.bareMsgId));
	t[u"txKind"_q] = txKind;
	t[u"uniqueGiftTitle"_q] = e.uniqueGift ? e.uniqueGift->title : QString();
	t[u"uniqueGiftNumber"_q] = e.uniqueGift ? e.uniqueGift->number : 0;
	t[u"paidMessagesCount"_q] = e.paidMessagesCount;
	t[u"subscriptionUntil"_q] = e.subscriptionUntil.isValid()
		? static_cast<qint64>(e.subscriptionUntil.toSecsSinceEpoch())
		: 0;
	return t;
}

void CoreBridgeController::LoadPremiumStars() {
	if (!_session) {
		return;
	}
	auto *capturedSession = _session;
	const auto alive = _aliveToken;
	const auto self = _session->user();

	_premiumLifetime.destroy();
	auto &premium = _session->api().premium();
	premium.reload();
	_session->credits().load(true);

	struct OptionExtra {
		int64_t amount = 0;
		QString storeProduct;
	};
	auto extraOpts = std::make_shared<std::unordered_map<int, OptionExtra>>();

	const auto emitState = [this, alive, capturedSession, extraOpts](
			const QString &statusText,
			const Data::CreditsStatusSlice *historySlice,
			bool hasBalanceOverride,
			int64_t balanceWhole,
			int64_t balanceNano) {
		if (!*alive || _session != capturedSession || !_session) {
			return;
		}
		auto &prem = _session->api().premium();
		const auto cached = _session->credits().balance();
		const int64_t whole = hasBalanceOverride ? balanceWhole : cached.whole();
		const int64_t nano = hasBalanceOverride ? balanceNano : cached.nano();

		QJsonObject out;
		out[u"isPremium"_q] = _session->premium();
		out[u"statusText"_q] = statusText;
		out[u"monthlyAmount"_q] = static_cast<qint64>(prem.monthlyAmount());
		out[u"monthlyCurrency"_q] = prem.monthlyCurrency();
		out[u"starsBalance"_q] = static_cast<qint64>(whole);
		out[u"starsBalanceNano"_q] = static_cast<qint64>(nano);
		out[u"statsEnabled"_q] = _session->credits().statsEnabled();
		out[u"usdRate"_q] = _session->appConfig().starsWithdrawRate() / 100.0;

		QJsonArray optsArr;
		for (const auto &opt : prem.subscriptionOptions()) {
			QJsonObject o;
			o[u"months"_q] = opt.months;
			o[u"duration"_q] = opt.duration;
			o[u"discount"_q] = opt.discount;
			o[u"costPerMonth"_q] = opt.costPerMonth;
			o[u"costNoDiscount"_q] = opt.costNoDiscount;
			o[u"costPerYear"_q] = opt.costPerYear;
			o[u"currency"_q] = opt.currency;
			o[u"total"_q] = opt.total;
			o[u"botUrl"_q] = opt.botUrl;
			if (const auto it = extraOpts->find(opt.months);
					it != extraOpts->end()) {
				o[u"amount"_q] = static_cast<qint64>(it->second.amount);
				o[u"storeProduct"_q] = it->second.storeProduct;
			} else {
				o[u"amount"_q] = static_cast<qint64>(0);
				o[u"storeProduct"_q] = QString();
			}
			optsArr.append(o);
		}
		out[u"options"_q] = optsArr;

		QJsonArray txArr;
		if (historySlice) {
			for (const auto &entry : historySlice->list) {
				txArr.append(SerializeCreditsHistoryEntry(entry));
			}
		}
		out[u"transactions"_q] = txArr;
		PostJsonEvent("premium_stars_state", ToUtf8Json(out));
	};

	auto latestStatus = std::make_shared<QString>();
	auto latestHistory = std::make_shared<Data::CreditsStatusSlice>();
	auto hasHistory = std::make_shared<bool>(false);
	auto hasBalance = std::make_shared<bool>(false);
	auto balWhole = std::make_shared<int64_t>(0);
	auto balNano = std::make_shared<int64_t>(0);

	emitState({}, nullptr, false, 0, 0);

	_session->api().request(MTPhelp_GetPremiumPromo(
	)).done([=](const MTPhelp_PremiumPromo &result) {
		if (!*alive || _session != capturedSession || !_session) return;
		const auto &data = result.data();
		capturedSession->data().processUsers(data.vusers());
		for (const auto &option : data.vperiod_options().v) {
			const auto &od = option.data();
			(*extraOpts)[od.vmonths().v] = OptionExtra{
				.amount = od.vamount().v,
				.storeProduct = qs(od.vstore_product().value_or_empty()),
			};
		}
		emitState(*latestStatus, *hasHistory ? latestHistory.get() : nullptr,
			*hasBalance, *balWhole, *balNano);
	}).send();

	premium.statusTextValue() | rpl::on_next([=](const TextWithEntities &text) {
		if (!*alive || _session != capturedSession || !_session) return;
		*latestStatus = text.text;
		emitState(*latestStatus, *hasHistory ? latestHistory.get() : nullptr,
			*hasBalance, *balWhole, *balNano);
	}, _premiumLifetime);

	_creditsStatus = std::make_unique<Api::CreditsStatus>(self);
	_creditsStatus->request({}, [=](Data::CreditsStatusSlice slice) {
		if (!*alive || _session != capturedSession || !_session) return;
		*hasBalance = true;
		*balWhole = slice.balance.whole();
		*balNano = slice.balance.nano();
		if (!slice.list.empty() && !*hasHistory) {
			*latestHistory = slice;
			*hasHistory = true;
		}
		emitState(*latestStatus, *hasHistory ? latestHistory.get() : nullptr,
			*hasBalance, *balWhole, *balNano);
	});

	_creditsHistory = std::make_unique<Api::CreditsHistory>(self, true, true, false);
	_creditsHistory->request({}, [=](Data::CreditsStatusSlice slice) {
		if (!*alive || _session != capturedSession || !_session) return;
		*latestHistory = std::move(slice);
		*hasHistory = true;
		emitState(*latestStatus, latestHistory.get(),
			*hasBalance, *balWhole, *balNano);
	}, 40);
}

void CoreBridgeController::LoadStarsTransactions(
		const std::string &filterUtf8,
		const std::string &offsetUtf8) {
	if (!_session) {
		return;
	}
	const auto filter = QString::fromStdString(filterUtf8).trimmed().toLower();
	const QString normalizedFilter = (filter == u"in"_q || filter == u"out"_q)
		? filter
		: u"all"_q;
	const bool inFlag = (normalizedFilter != u"out"_q);
	const bool outFlag = (normalizedFilter != u"in"_q);
	const auto offset = QString::fromStdString(offsetUtf8);

	auto *capturedSession = _session;
	const auto alive = _aliveToken;
	_starsTxHistory = std::make_unique<Api::CreditsHistory>(
		_session->user(),
		inFlag,
		outFlag,
		false);
	auto *historyRaw = _starsTxHistory.get();
	_starsTxHistory->request(
		offset,
		[this, alive, capturedSession, historyRaw, normalizedFilter, offset](
				Data::CreditsStatusSlice slice) {
			if (!*alive
					|| _session != capturedSession
					|| !_session
					|| _starsTxHistory.get() != historyRaw) {
				return;
			}
			QJsonArray txArr;
			for (const auto &entry : slice.list) {
				txArr.append(SerializeCreditsHistoryEntry(entry));
			}
			QJsonObject out;
			out[u"filter"_q] = normalizedFilter;
			out[u"offset"_q] = offset;
			out[u"nextOffset"_q] = slice.token;
			out[u"allLoaded"_q] = slice.allLoaded;
			out[u"transactions"_q] = txArr;
			PostJsonEvent("stars_transactions_page", ToUtf8Json(out));
		},
		40);
}

void CoreBridgeController::LoadAffiliatePrograms(
		const std::string &modeUtf8,
		const std::string &offsetUtf8) {
	if (!_session) {
		return;
	}
	const auto modeRaw = QString::fromStdString(modeUtf8).trimmed().toLower();
	const bool isConnected = (modeRaw == u"connected"_q);
	const QString mode = isConnected ? u"connected"_q : u"suggested"_q;
	const auto offset = QString::fromStdString(offsetUtf8);
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	const auto selfInput = _session->user()->input();

	if (isConnected) {
		using Flag = MTPpayments_GetConnectedStarRefBots::Flag;
		int32_t offsetDate = 0;
		QString offsetLink;
		if (!offset.isEmpty()) {
			const auto sep = offset.indexOf(QLatin1Char(':'));
			bool okDate = false;
			if (sep > 0) {
				const auto parsedDate = offset.left(sep).toInt(&okDate);
				if (okDate && parsedDate > 0) {
					offsetDate = parsedDate;
					offsetLink = offset.mid(sep + 1);
				} else {
					offsetLink = offset;
				}
			} else {
				offsetLink = offset;
			}
		}
		const auto flags = (offsetDate > 0 ? Flag::f_offset_date : Flag(0))
			| (!offsetLink.isEmpty() ? Flag::f_offset_link : Flag(0));
		_session->api().request(MTPpayments_GetConnectedStarRefBots(
			MTP_flags(flags),
			selfInput,
			MTP_int(offsetDate),
			MTP_string(offsetLink),
			MTP_int(30)
		)).done([this, alive, capturedSession, mode](
				const MTPpayments_ConnectedStarRefBots &result) {
			if (!*alive || _session != capturedSession || !_session) {
				return;
			}
			const auto &data = result.data();
			capturedSession->data().processUsers(data.vusers());
			QJsonArray arr;
			int32_t lastDate = 0;
			QString lastUrl;
			for (const auto &bot : data.vconnected_bots().v) {
				const auto &b = bot.data();
				const auto botPeerId = peerFromUser(UserId(b.vbot_id().v));
				auto *botPeer = capturedSession->data().peerLoaded(botPeerId);
				lastDate = b.vdate().v;
				lastUrl = qs(b.vurl());
				QJsonObject o;
				o[u"botId"_q] = QString::number(
					static_cast<qulonglong>(botPeerId.value));
				o[u"botName"_q] = botPeer ? botPeer->name() : QString();
				o[u"botUsername"_q] = botPeer ? botPeer->username() : QString();
				o[u"commissionPermille"_q] = b.vcommission_permille().v;
				o[u"durationMonths"_q] = b.vduration_months().value_or_empty();
				o[u"dailyRevenuePerUser"_q] = 0.0;
				o[u"url"_q] = lastUrl;
				o[u"participants"_q] = static_cast<qint64>(b.vparticipants().v);
				o[u"revenue"_q] = static_cast<qint64>(b.vrevenue().v);
				arr.append(o);
			}
			QString nextOffset;
			if (data.vconnected_bots().v.size() >= 30 && !lastUrl.isEmpty()) {
				nextOffset = (lastDate > 0)
					? QStringLiteral("%1:%2").arg(lastDate).arg(lastUrl)
					: lastUrl;
			}
			QJsonObject out;
			out[u"mode"_q] = mode;
			out[u"count"_q] = data.vcount().v;
			out[u"nextOffset"_q] = nextOffset;
			out[u"programs"_q] = arr;
			PostJsonEvent("stars_affiliate_programs", ToUtf8Json(out));
		}).fail([this, alive, capturedSession, mode](const MTP::Error &error) {
			if (!*alive || _session != capturedSession || !_session) return;
			QJsonObject out;
			out[u"mode"_q] = mode;
			out[u"count"_q] = 0;
			out[u"nextOffset"_q] = QString();
			out[u"programs"_q] = QJsonArray();
			out[u"error"_q] = error.type();
			PostJsonEvent("stars_affiliate_programs", ToUtf8Json(out));
		}).send();
		return;
	}

	_session->api().request(MTPpayments_GetSuggestedStarRefBots(
		MTP_flags(MTPpayments_GetSuggestedStarRefBots::Flags(0)),
		selfInput,
		MTP_string(offset),
		MTP_int(30)
	)).done([this, alive, capturedSession, mode](
			const MTPpayments_SuggestedStarRefBots &result) {
		if (!*alive || _session != capturedSession || !_session) {
			return;
		}
		const auto &data = result.data();
		capturedSession->data().processUsers(data.vusers());
		QJsonArray arr;
		for (const auto &prog : data.vsuggested_bots().v) {
			const auto &p = prog.data();
			const auto botPeerId = peerFromUser(UserId(p.vbot_id().v));
			auto *botPeer = capturedSession->data().peerLoaded(botPeerId);
			QJsonObject o;
			o[u"botId"_q] = QString::number(
				static_cast<qulonglong>(botPeerId.value));
			o[u"botName"_q] = botPeer ? botPeer->name() : QString();
			o[u"botUsername"_q] = botPeer ? botPeer->username() : QString();
			o[u"commissionPermille"_q] = p.vcommission_permille().v;
			o[u"durationMonths"_q] = p.vduration_months().value_or_empty();
			o[u"dailyRevenuePerUser"_q] =
				CreditsAmountFromTL(p.vdaily_revenue_per_user()).value();
			o[u"url"_q] = QString();
			o[u"participants"_q] = static_cast<qint64>(0);
			o[u"revenue"_q] = static_cast<qint64>(0);
			arr.append(o);
		}
		QJsonObject out;
		out[u"mode"_q] = mode;
		out[u"count"_q] = data.vcount().v;
		out[u"nextOffset"_q] = qs(data.vnext_offset().value_or_empty());
		out[u"programs"_q] = arr;
		PostJsonEvent("stars_affiliate_programs", ToUtf8Json(out));
	}).fail([this, alive, capturedSession, mode](const MTP::Error &error) {
		if (!*alive || _session != capturedSession || !_session) return;
		QJsonObject out;
		out[u"mode"_q] = mode;
		out[u"count"_q] = 0;
		out[u"nextOffset"_q] = QString();
		out[u"programs"_q] = QJsonArray();
		out[u"error"_q] = error.type();
		PostJsonEvent("stars_affiliate_programs", ToUtf8Json(out));
	}).send();
}

void CoreBridgeController::LoadStarGifts(int64_t peerIdRaw) {
	LoadStarGiftsPaged(
		(peerIdRaw == 0) ? 0ULL : static_cast<uint64_t>(peerIdRaw),
		std::string(),
		0,
		0);
}

void CoreBridgeController::LoadStarGiftsPaged(
		uint64_t peerIdRaw,
		const std::string &offsetUtf8,
		int32_t collectionId,
		int32_t sortFlags) {
	if (!_session) {
		return;
	}
	const auto offset = QString::fromStdString(offsetUtf8);
	const bool isAppend = !offset.isEmpty();
	auto *peer = (peerIdRaw == 0)
		? static_cast<PeerData*>(_session->user())
		: _session->data().peerLoaded(PeerId(peerIdRaw));
	const auto peerId = peer ? peer->id : PeerId(peerIdRaw);
	if (!peer || !PeerInputValid(peer)) {
		QJsonObject out;
		out[u"peerId"_q] = QString::number(peerId.value);
		out[u"count"_q] = 0;
		out[u"nextOffset"_q] = QString();
		out[u"append"_q] = isAppend;
		out[u"gifts"_q] = QJsonArray();
		out[u"error"_q] = peer ? u"INVALID_PEER_INPUT"_q : u"PEER_NOT_FOUND"_q;
		PostJsonEvent("star_gifts", ToUtf8Json(out));
		return;
	}
	using Flag = MTPpayments_GetSavedStarGifts::Flag;
	const auto kAllowedFlags =
		Flag::f_exclude_unsaved
		| Flag::f_exclude_saved
		| Flag::f_exclude_unlimited
		| Flag::f_exclude_unique
		| Flag::f_sort_by_value
		| Flag::f_exclude_upgradable
		| Flag::f_exclude_unupgradable
		| Flag::f_peer_color_available
		| Flag::f_exclude_hosted;
	auto flags = MTPpayments_GetSavedStarGifts::Flags::from_raw(
		static_cast<uint32_t>(sortFlags)) & kAllowedFlags;
	if (collectionId > 0) {
		flags |= Flag::f_collection_id;
	}
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	_session->api().request(MTPpayments_GetSavedStarGifts(
		MTP_flags(flags),
		peer->input(),
		MTP_int(collectionId > 0 ? collectionId : 0),
		MTP_string(offset),
		MTP_int(40)
	)).done([this, alive, capturedSession, peer, isAppend](
			const MTPpayments_SavedStarGifts &result) {
		if (!*alive || _session != capturedSession || !_session) return;
		const auto &data = result.data();
		capturedSession->data().processUsers(data.vusers());
		capturedSession->data().processChats(data.vchats());

		QJsonArray arr;
		for (const auto &tlGift : data.vgifts().v) {
			const auto parsed = Api::FromTL(peer, tlGift);
			if (!parsed) continue;
			QJsonObject o;
			SerializeStarGiftFields(
				*this,
				capturedSession,
				parsed->info,
				&(*parsed),
				o,
				peer);
			arr.append(o);
		}
		QJsonObject out;
		out[u"peerId"_q] = QString::number(peer->id.value);
		out[u"count"_q] = data.vcount().v;
		out[u"nextOffset"_q] = qs(data.vnext_offset().value_or_empty());
		out[u"append"_q] = isAppend;
		out[u"gifts"_q] = arr;
		PostJsonEvent("star_gifts", ToUtf8Json(out));
	}).fail([this, alive, capturedSession, peerId, isAppend](const MTP::Error &error) {
		if (!*alive || _session != capturedSession || !_session) return;
		QJsonObject out;
		out[u"peerId"_q] = QString::number(peerId.value);
		out[u"count"_q] = 0;
		out[u"nextOffset"_q] = QString();
		out[u"append"_q] = isAppend;
		out[u"gifts"_q] = QJsonArray();
		out[u"error"_q] = error.type();
		PostJsonEvent("star_gifts", ToUtf8Json(out));
	}).send();
}

void CoreBridgeController::LoadStarGiftCatalog() {
	if (!_session) {
		return;
	}
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	_session->api().request(MTPpayments_GetStarGifts(
		MTP_int(0)
	)).done([this, alive, capturedSession](const MTPpayments_StarGifts &result) {
		if (!*alive || _session != capturedSession || !_session) return;
		const auto &appCfg = capturedSession->appConfig();
		const auto resaleStarsMin = appCfg.giftResaleStarsMin();
		const auto resaleStarsMax = appCfg.giftResaleStarsMax();
		const auto resaleNanoTonMin = static_cast<qint64>(
			appCfg.giftResaleNanoTonMin());
		const auto resaleNanoTonMax = static_cast<qint64>(
			appCfg.giftResaleNanoTonMax());
		const auto resaleStarsThousandths = appCfg.giftResaleStarsThousandths();
		const auto resaleNanoTonThousandths = appCfg.giftResaleNanoTonThousandths();
		const auto convertPeriodMax = static_cast<qint64>(
			appCfg.stargiftConvertPeriodMax());
		const auto thisLevelStars = static_cast<qint64>(
			capturedSession->user()->starsRating().thisLevelStars);
		QJsonArray arr;
		result.match([&](const MTPDpayments_starGifts &data) {
			capturedSession->data().processUsers(data.vusers());
			capturedSession->data().processChats(data.vchats());
			for (const auto &tlGift : data.vgifts().v) {
				const auto parsed = Api::FromTL(capturedSession, tlGift);
				if (!parsed) continue;
				QJsonObject o;
				SerializeStarGiftFields(*this, capturedSession, *parsed, nullptr, o);
				o[u"resaleStarsMin"_q] = resaleStarsMin;
				o[u"resaleStarsMax"_q] = resaleStarsMax;
				o[u"resaleNanoTonMin"_q] = QString::number(resaleNanoTonMin);
				o[u"resaleNanoTonMax"_q] = QString::number(resaleNanoTonMax);
				o[u"resaleStarsThousandths"_q] = resaleStarsThousandths;
				o[u"resaleNanoTonThousandths"_q] = resaleNanoTonThousandths;
				o[u"convertPeriodMax"_q] = convertPeriodMax;
				arr.append(o);
			}
		}, [](const MTPDpayments_starGiftsNotModified &) {});

		QJsonObject out;
		out[u"starsRatingThisLevelStars"_q] = thisLevelStars;
		out[u"resaleStarsMin"_q] = resaleStarsMin;
		out[u"resaleStarsMax"_q] = resaleStarsMax;
		out[u"resaleNanoTonMin"_q] = QString::number(resaleNanoTonMin);
		out[u"resaleNanoTonMax"_q] = QString::number(resaleNanoTonMax);
		out[u"resaleStarsThousandths"_q] = resaleStarsThousandths;
		out[u"resaleNanoTonThousandths"_q] = resaleNanoTonThousandths;
		out[u"convertPeriodMax"_q] = convertPeriodMax;
		out[u"gifts"_q] = arr;
		PostJsonEvent("star_gift_catalog", ToUtf8Json(out));
	}).fail([this, alive, capturedSession](const MTP::Error &error) {
		if (!*alive || _session != capturedSession || !_session) return;
		QJsonObject out;
		out[u"gifts"_q] = QJsonArray();
		out[u"error"_q] = error.type();
		PostJsonEvent("star_gift_catalog", ToUtf8Json(out));
	}).send();
}

void CoreBridgeController::SendStarGift(
		uint64_t peerIdRaw,
		uint64_t giftId,
		const std::string &message,
		bool hideName,
		bool includeUpgrade) {
	if (!_session) {
		return;
	}
	const auto emitSent = [peerIdRaw, giftId](
			bool ok,
			const QString &err = QString()) {
		QJsonObject out;
		out[u"ok"_q] = ok;
		out[u"peerId"_q] = QString::number(static_cast<qulonglong>(peerIdRaw));
		out[u"giftId"_q] = QString::number(static_cast<qulonglong>(giftId));
		if (!err.isEmpty()) {
			out[u"error"_q] = err;
		}
		PostJsonEvent("star_gift_sent", ToUtf8Json(out));
	};

	auto *peer = (peerIdRaw == 0)
		? static_cast<PeerData*>(_session->user())
		: _session->data().peerLoaded(PeerId(peerIdRaw));
	if (!peer || !PeerInputValid(peer)) {
		emitSent(false, peer ? u"INVALID_PEER_INPUT"_q : u"PEER_NOT_FOUND"_q);
		return;
	}

	const auto msgQ = QString::fromStdString(message);
	using Flag = MTPDinputInvoiceStarGift::Flag;
	const auto flags = (hideName ? Flag::f_hide_name : Flag(0))
		| (msgQ.isEmpty() ? Flag(0) : Flag::f_message)
		| (includeUpgrade ? Flag::f_include_upgrade : Flag(0));
	const auto invoice = MTP_inputInvoiceStarGift(
		MTP_flags(flags),
		peer->input(),
		MTP_long(giftId),
		MTP_textWithEntities(
			MTP_string(msgQ),
			MTP_vector<MTPMessageEntity>()));

	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	const auto resolvedPeerId = peer->id.value;
	_session->api().request(MTPpayments_GetPaymentForm(
		MTP_flags(0),
		invoice,
		MTPDataJSON()
	)).done([this, alive, capturedSession, resolvedPeerId, giftId, invoice](
			const MTPpayments_PaymentForm &result) {
		if (!*alive || _session != capturedSession || !_session) return;
		const auto emitDone = [resolvedPeerId, giftId](
				bool ok,
				const QString &err = QString()) {
			QJsonObject out;
			out[u"ok"_q] = ok;
			out[u"peerId"_q] = QString::number(static_cast<qulonglong>(resolvedPeerId));
			out[u"giftId"_q] = QString::number(static_cast<qulonglong>(giftId));
			if (!err.isEmpty()) {
				out[u"error"_q] = err;
			}
			PostJsonEvent("star_gift_sent", ToUtf8Json(out));
		};
		int64 formId = 0;
		bool hasForm = false;
		result.match([&](const MTPDpayments_paymentFormStarGift &data) {
			formId = data.vform_id().v;
			hasForm = true;
		}, [&](const MTPDpayments_paymentFormStars &data) {
			formId = data.vform_id().v;
			hasForm = true;
		}, [](const MTPDpayments_paymentForm &) {});
		if (!hasForm) {
			emitDone(false, u"UNEXPECTED_PAYMENT_FORM"_q);
			return;
		}
		capturedSession->api().request(MTPpayments_SendStarsForm(
			MTP_long(formId),
			invoice
		)).done([this, alive, capturedSession, emitDone](
				const MTPpayments_PaymentResult &payResult) {
			if (!*alive || _session != capturedSession || !_session) return;
			payResult.match([&](const MTPDpayments_paymentResult &data) {
				capturedSession->api().applyUpdates(data.vupdates());
				capturedSession->credits().load(true);
				emitDone(true);
			}, [&](const MTPDpayments_paymentVerificationNeeded &) {
				emitDone(false, u"VERIFICATION_NEEDED"_q);
			});
		}).fail([this, alive, capturedSession, emitDone](const MTP::Error &error) {
			if (!*alive || _session != capturedSession || !_session) return;
			emitDone(false, error.type());
		}).send();
	}).fail([this, alive, capturedSession, resolvedPeerId, giftId](const MTP::Error &error) {
		if (!*alive || _session != capturedSession || !_session) return;
		QJsonObject out;
		out[u"ok"_q] = false;
		out[u"peerId"_q] = QString::number(static_cast<qulonglong>(resolvedPeerId));
		out[u"giftId"_q] = QString::number(static_cast<qulonglong>(giftId));
		out[u"error"_q] = error.type();
		PostJsonEvent("star_gift_sent", ToUtf8Json(out));
	}).send();
}

void CoreBridgeController::ManageStarGift(
		uint64_t peerIdRaw,
		const std::string &savedId,
		const std::string &action) {
	if (!_session) {
		return;
	}
	auto *peer = (peerIdRaw == 0)
		? static_cast<PeerData*>(_session->user())
		: _session->data().peerLoaded(PeerId(peerIdRaw));
	const auto targetPeerIdRaw = peer ? peer->id.value : peerIdRaw;
	const auto savedIdQ = QString::fromStdString(savedId);
	const auto actionQ = QString::fromStdString(action);
	const auto alive = _aliveToken;
	auto *capturedSession = _session;

	const auto emitManaged = [this, alive, capturedSession, targetPeerIdRaw, savedIdQ, actionQ](
			bool ok,
			const QString &err = QString()) {
		if (!*alive || _session != capturedSession || !_session) return;
		QJsonObject out;
		out[u"ok"_q] = ok;
		if (!err.isEmpty()) {
			out[u"error"_q] = err;
		}
		out[u"peerId"_q] = QString::number(static_cast<qulonglong>(targetPeerIdRaw));
		out[u"savedId"_q] = savedIdQ;
		out[u"action"_q] = actionQ;
		PostJsonEvent("star_gift_managed", ToUtf8Json(out));
		if (ok && _session == capturedSession && _session) {
			LoadStarGifts(static_cast<int64_t>(targetPeerIdRaw));
		}
	};

	const auto inputGift = ParseInputSavedStarGift(_session, savedIdQ);
	if (!inputGift) {
		emitManaged(false, u"INVALID_SAVED_ID"_q);
		return;
	}

	if (action == "save" || action == "unsave") {
		using Flag = MTPpayments_SaveStarGift::Flag;
		const auto flags = (action == "unsave") ? Flag::f_unsave : Flag(0);
		_session->api().request(MTPpayments_SaveStarGift(
			MTP_flags(flags),
			*inputGift
		)).done([emitManaged](const MTPBool &) {
			emitManaged(true);
		}).fail([emitManaged](const MTP::Error &error) {
			emitManaged(false, error.type());
		}).send();
	} else if (action == "convert") {
		if (const auto userMsgId = ParseInputSavedStarGift(_session, savedIdQ);
				userMsgId && savedIdQ.startsWith(u"u:"_q)) {
			const auto rawId = MsgId(savedIdQ.mid(2).toLongLong());
			if (rawId > 0) {
				if (auto *item = _session->data().message(
						_session->userPeerId(),
						rawId)) {
					const auto periodMax =
						_session->appConfig().stargiftConvertPeriodMax();
					if (periodMax > 0
							&& item->date() > 0
							&& (static_cast<int64_t>(base::unixtime::now())
								>= static_cast<int64_t>(item->date())
									+ static_cast<int64_t>(periodMax))) {
						emitManaged(false, u"STARGIFT_CONVERT_EXPIRED"_q);
						return;
					}
				}
			}
		}
		_session->api().request(MTPpayments_ConvertStarGift(
			*inputGift
		)).done([this, alive, capturedSession, emitManaged](const MTPBool &) {
			if (!*alive || _session != capturedSession || !_session) return;
			capturedSession->credits().load(true);
			emitManaged(true);
		}).fail([emitManaged](const MTP::Error &error) {
			emitManaged(false, error.type());
		}).send();
	} else if (action == "pin" || action == "unpin") {
		if (!peer || !PeerInputValid(peer)) {
			emitManaged(false, peer ? u"INVALID_PEER_INPUT"_q : u"PEER_NOT_FOUND"_q);
			return;
		}
		const bool pin = (action == "pin");
		const auto peerId = peer->id;
		constexpr int kMaxPinPages = 20;
		auto collected = std::make_shared<QVector<MTPInputSavedStarGift>>();
		auto fetchPage = std::make_shared<std::function<void(QString, int)>>();
		*fetchPage = [this, alive, capturedSession, peerId, savedIdQ,
				inputGift = *inputGift, pin, emitManaged, collected,
				weakFetch = std::weak_ptr<std::function<void(QString, int)>>(fetchPage)](
				QString offset,
				int page) {
			if (!*alive || _session != capturedSession || !_session) return;
			auto selfFetch = weakFetch.lock();
			if (!selfFetch) return;
			auto *loadedPeer = capturedSession->data().peerLoaded(peerId);
			if (!PeerInputValid(loadedPeer)) {
				emitManaged(false, u"INVALID_PEER_INPUT"_q);
				return;
			}
			capturedSession->api().request(MTPpayments_GetSavedStarGifts(
				MTP_flags(MTPpayments_GetSavedStarGifts::Flags(0)),
				loadedPeer->input(),
				MTP_int(0),
				MTP_string(offset),
				MTP_int(40)
			)).done([this, alive, capturedSession, peerId, savedIdQ, inputGift,
					pin, emitManaged, collected, selfFetch, page](
					const MTPpayments_SavedStarGifts &result) {
				if (!*alive || _session != capturedSession || !_session) return;
				auto *p = capturedSession->data().peerLoaded(peerId);
				if (!PeerInputValid(p)) {
					emitManaged(false, u"INVALID_PEER_INPUT"_q);
					return;
				}
				const auto &data = result.data();
				capturedSession->data().processUsers(data.vusers());
				capturedSession->data().processChats(data.vchats());
				for (const auto &tlGift : data.vgifts().v) {
					const auto parsed = Api::FromTL(p, tlGift);
					if (!parsed || !parsed->pinned) continue;
					if (SerializeSavedStarGiftId(*parsed) == savedIdQ) continue;
					collected->push_back(Api::InputSavedStarGiftId(
						parsed->manageId,
						parsed->info.unique));
				}
				const auto nextOffset = qs(data.vnext_offset().value_or_empty());
				if (!nextOffset.isEmpty()
						&& !data.vgifts().v.isEmpty()
						&& page + 1 < kMaxPinPages) {
					(*selfFetch)(nextOffset, page + 1);
					return;
				}
				auto inputs = std::move(*collected);
				if (pin) {
					const int limit = capturedSession->appConfig().pinnedGiftsLimit();
					if (limit > 0 && inputs.size() >= limit) {
						inputs.resize(limit - 1);
					}
					inputs.push_back(inputGift);
				}
				capturedSession->api().request(MTPpayments_ToggleStarGiftsPinnedToTop(
					p->input(),
					MTP_vector<MTPInputSavedStarGift>(std::move(inputs))
				)).done([emitManaged](const MTPBool &) {
					emitManaged(true);
				}).fail([emitManaged](const MTP::Error &error) {
					emitManaged(false, error.type());
				}).send();
			}).fail([emitManaged](const MTP::Error &error) {
				emitManaged(false, error.type());
			}).send();
		};
		(*fetchPage)(QString(), 0);
	} else {
		emitManaged(false, u"UNKNOWN_ACTION"_q);
	}
}

void CoreBridgeController::LoadResaleStarGifts(
		uint64_t giftId,
		const std::string &sortModeUtf8,
		bool starsOnly,
		bool tonOnly,
		const std::string &offsetUtf8) {
	if (!_session) {
		return;
	}
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	using Flag = MTPpayments_GetResaleStarGifts::Flag;
	using Flags = MTPpayments_GetResaleStarGifts::Flags;
	auto flags = Flags(0);
	if (sortModeUtf8 == "price") {
		flags |= Flag::f_sort_by_price;
	} else if (sortModeUtf8 == "num" || sortModeUtf8 == "number") {
		flags |= Flag::f_sort_by_num;
	}
	if (starsOnly) {
		flags |= Flag::f_stars_only;
	}
	if (tonOnly) {
		flags |= Flag::f_ton_only;
	}
	_session->api().request(MTPpayments_GetResaleStarGifts(
		MTP_flags(flags),
		MTP_long(0),
		MTP_long(giftId),
		MTPVector<MTPStarGiftAttributeId>(),
		MTP_string(QString::fromStdString(offsetUtf8)),
		MTP_int(30)
	)).done([this, alive, capturedSession, giftId](
			const MTPpayments_ResaleStarGifts &result) {
		if (!*alive || _session != capturedSession || !_session) return;
		const auto &data = result.data();
		capturedSession->data().processUsers(data.vusers());
		capturedSession->data().processChats(data.vchats());

		QJsonArray arr;
		for (const auto &tlGift : data.vgifts().v) {
			const auto parsed = Api::FromTL(capturedSession, tlGift);
			if (!parsed) continue;
			QJsonObject o;
			SerializeStarGiftFields(*this, capturedSession, *parsed, nullptr, o);
			arr.append(o);
		}
		QJsonObject out;
		out[u"giftId"_q] = QString::number(static_cast<qulonglong>(giftId));
		out[u"count"_q] = data.vcount().v;
		out[u"nextOffset"_q] = qs(data.vnext_offset().value_or_empty());
		out[u"gifts"_q] = arr;
		PostJsonEvent("resale_star_gifts", ToUtf8Json(out));
	}).fail([this, alive, capturedSession, giftId](const MTP::Error &error) {
		if (!*alive || _session != capturedSession || !_session) return;
		QJsonObject out;
		out[u"giftId"_q] = QString::number(static_cast<qulonglong>(giftId));
		out[u"count"_q] = 0;
		out[u"nextOffset"_q] = QString();
		out[u"gifts"_q] = QJsonArray();
		out[u"error"_q] = error.type();
		PostJsonEvent("resale_star_gifts", ToUtf8Json(out));
	}).send();
}

void CoreBridgeController::BuyResaleStarGift(
		const std::string &slugUtf8,
		int64_t toPeerIdRaw,
		bool payTon,
		const std::string &messageUtf8,
		bool showName) {
	if (!_session) {
		return;
	}
	const auto slugQ = QString::fromStdString(slugUtf8);
	const auto msgQ = QString::fromStdString(messageUtf8);
	auto *peer = (toPeerIdRaw == 0)
		? static_cast<PeerData*>(_session->user())
		: _session->data().peerLoaded(PeerId(static_cast<uint64>(toPeerIdRaw)));
	const auto resolvedPeerId = peer ? peer->id.value : static_cast<uint64>(toPeerIdRaw);
	const auto emitDone = [slugQ, resolvedPeerId](bool ok, const QString &err) {
		QJsonObject out;
		out[u"action"_q] = u"buy_resale"_q;
		out[u"ok"_q] = ok;
		out[u"slug"_q] = slugQ;
		out[u"peerId"_q] = QString::number(static_cast<qulonglong>(resolvedPeerId));
		if (!err.isEmpty()) {
			out[u"error"_q] = err;
		}
		PostJsonEvent("star_gift_action_result", ToUtf8Json(out));
	};
	if (!peer || !PeerInputValid(peer)) {
		emitDone(false, peer ? u"INVALID_PEER_INPUT"_q : u"PEER_NOT_FOUND"_q);
		return;
	}
	using Flag = MTPDinputInvoiceStarGiftResale::Flag;
	const auto flags = (payTon ? Flag::f_ton : Flag(0))
		| (showName ? Flag::f_show_name : Flag(0))
		| (msgQ.isEmpty() ? Flag(0) : Flag::f_message);
	const auto invoice = MTP_inputInvoiceStarGiftResale(
		MTP_flags(flags),
		MTP_string(slugQ),
		peer->input(),
		MTP_textWithEntities(
			MTP_string(msgQ),
			MTP_vector<MTPMessageEntity>()));
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	SubmitStarGiftStarsInvoice(
		_session,
		alive,
		invoice,
		[this, alive, capturedSession, resolvedPeerId, emitDone](bool ok, const QString &err) {
			if (!*alive || _session != capturedSession || !_session) return;
			emitDone(ok, err);
			if (ok) {
				LoadStarGifts(static_cast<int64_t>(resolvedPeerId));
			}
		});
}

void CoreBridgeController::UpdateStarGiftPrice(
		const std::string &savedIdUtf8,
		int64_t amount,
		bool isTon) {
	if (!_session) {
		return;
	}
	const auto savedIdQ = QString::fromStdString(savedIdUtf8);
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	const auto emitDone = [this, alive, capturedSession, savedIdQ, amount, isTon](
			bool ok,
			const QString &err) {
		if (!*alive || _session != capturedSession || !_session) return;
		QJsonObject out;
		out[u"action"_q] = u"update_price"_q;
		out[u"ok"_q] = ok;
		out[u"savedId"_q] = savedIdQ;
		out[u"amount"_q] = static_cast<qint64>(amount);
		out[u"isTon"_q] = isTon;
		out[u"unlisted"_q] = (amount <= 0);
		if (capturedSession) {
			out[u"peerId"_q] = QString::number(
				static_cast<qulonglong>(capturedSession->userPeerId().value));
		}
		if (!err.isEmpty()) {
			out[u"error"_q] = err;
		}
		PostJsonEvent("star_gift_action_result", ToUtf8Json(out));
		if (ok && _session == capturedSession && _session) {
			LoadStarGifts(0);
		}
	};
	const auto inputGift = ParseInputSavedStarGift(_session, savedIdQ);
	if (!inputGift) {
		emitDone(false, u"INVALID_SAVED_ID"_q);
		return;
	}
	const auto price = (amount <= 0)
		? MTP_starsAmount(MTP_long(0), MTP_int(0))
		: isTon
		? MTP_starsTonAmount(MTP_long(amount))
		: MTP_starsAmount(MTP_long(amount), MTP_int(0));
	_session->api().request(MTPpayments_UpdateStarGiftPrice(
		*inputGift,
		price
	)).done([this, alive, capturedSession, emitDone](const MTPUpdates &result) {
		if (!*alive || _session != capturedSession || !_session) return;
		capturedSession->api().applyUpdates(result);
		emitDone(true, QString());
	}).fail([emitDone](const MTP::Error &error) {
		emitDone(false, error.type());
	}).send();
}

void CoreBridgeController::LoadStarGiftUpgradePreview(uint64_t giftId) {
	if (!_session) {
		return;
	}
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	_session->api().request(MTPpayments_GetStarGiftUpgradePreview(
		MTP_long(giftId)
	)).done([this, alive, capturedSession, giftId](
			const MTPpayments_StarGiftUpgradePreview &result) {
		if (!*alive || _session != capturedSession || !_session) return;
		const auto &data = result.data();
		QJsonArray models;
		QJsonArray patterns;
		QJsonArray backdrops;
		for (const auto &attr : data.vsample_attributes().v) {
			attr.match([&](const MTPDstarGiftAttributeModel &d) {
				const auto m = Api::FromTL(capturedSession, d);
				RegisterDoc(m.document);
				if (ResolveDocLocalPath(m.document).isEmpty() && !m.document->loading()) {
					m.document->save(m.document->stickerOrGifOrigin(), QString(), LoadFromCloudOrLocal, true);
				}
				QJsonObject o;
				o[u"name"_q] = m.name;
				o[u"rarity"_q] = m.rarityValue;
				o[u"docId"_q] = QString::number(static_cast<qulonglong>(m.document->id));
				models.append(o);
			}, [&](const MTPDstarGiftAttributePattern &d) {
				const auto p = Api::FromTL(capturedSession, d);
				RegisterDoc(p.document);
				if (ResolveDocLocalPath(p.document).isEmpty() && !p.document->loading()) {
					p.document->save(p.document->stickerOrGifOrigin(), QString(), LoadFromCloudOrLocal, true);
				}
				QJsonObject o;
				o[u"name"_q] = p.name;
				o[u"rarity"_q] = p.rarityValue;
				o[u"docId"_q] = QString::number(static_cast<qulonglong>(p.document->id));
				patterns.append(o);
			}, [&](const MTPDstarGiftAttributeBackdrop &d) {
				const auto b = Api::FromTL(d);
				QJsonObject o;
				o[u"id"_q] = b.id;
				o[u"name"_q] = b.name;
				o[u"rarity"_q] = b.rarityValue;
				o[u"centerColor"_q] = static_cast<qint64>(b.centerColor.rgba());
				o[u"edgeColor"_q] = static_cast<qint64>(b.edgeColor.rgba());
				o[u"patternColor"_q] = static_cast<qint64>(b.patternColor.rgba());
				o[u"textColor"_q] = static_cast<qint64>(b.textColor.rgba());
				backdrops.append(o);
			}, [](const auto &) {});
		}
		const auto mapPrices = [](const MTPVector<MTPStarGiftUpgradePrice> &list) {
			QJsonArray arr;
			for (const auto &p : list.v) {
				QJsonObject po;
				po[u"date"_q] = static_cast<qint64>(p.data().vdate().v);
				po[u"upgradeStars"_q] = static_cast<qint64>(p.data().vupgrade_stars().v);
				arr.append(po);
			}
			return arr;
		};
		QJsonObject out;
		out[u"giftId"_q] = QString::number(static_cast<qulonglong>(giftId));
		out[u"models"_q] = models;
		out[u"patterns"_q] = patterns;
		out[u"backdrops"_q] = backdrops;
		out[u"prices"_q] = mapPrices(data.vprices());
		out[u"nextPrices"_q] = mapPrices(data.vnext_prices());
		PostJsonEvent("star_gift_upgrade_preview", ToUtf8Json(out));
	}).fail([this, alive, capturedSession, giftId](const MTP::Error &error) {
		if (!*alive || _session != capturedSession || !_session) return;
		QJsonObject out;
		out[u"giftId"_q] = QString::number(static_cast<qulonglong>(giftId));
		out[u"error"_q] = error.type();
		PostJsonEvent("star_gift_upgrade_preview", ToUtf8Json(out));
	}).send();
}

void CoreBridgeController::UpgradeStarGift(
		const std::string &savedIdUtf8,
		bool keepOriginalDetails,
		bool payStars) {
	if (!_session) {
		return;
	}
	const auto savedIdQ = QString::fromStdString(savedIdUtf8);
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	const auto emitDone = [this, alive, capturedSession, savedIdQ](
			bool ok,
			const QString &err) {
		if (!*alive || _session != capturedSession || !_session) return;
		QJsonObject out;
		out[u"action"_q] = u"upgrade"_q;
		out[u"ok"_q] = ok;
		out[u"savedId"_q] = savedIdQ;
		if (capturedSession) {
			out[u"peerId"_q] = QString::number(
				static_cast<qulonglong>(capturedSession->userPeerId().value));
		}
		if (!err.isEmpty()) {
			out[u"error"_q] = err;
		}
		PostJsonEvent("star_gift_action_result", ToUtf8Json(out));
		if (ok && _session == capturedSession && _session) {
			LoadStarGifts(0);
		}
	};
	const auto inputGift = ParseInputSavedStarGift(_session, savedIdQ);
	if (!inputGift) {
		emitDone(false, u"INVALID_SAVED_ID"_q);
		return;
	}
	if (!payStars) {
		using Flag = MTPpayments_UpgradeStarGift::Flag;
		_session->api().request(MTPpayments_UpgradeStarGift(
			MTP_flags(keepOriginalDetails ? Flag::f_keep_original_details : Flag(0)),
			*inputGift
		)).done([this, alive, capturedSession, emitDone](const MTPUpdates &result) {
			if (!*alive || _session != capturedSession || !_session) return;
			capturedSession->api().applyUpdates(result);
			emitDone(true, QString());
		}).fail([emitDone](const MTP::Error &error) {
			emitDone(false, error.type());
		}).send();
		return;
	}
	using Flag = MTPDinputInvoiceStarGiftUpgrade::Flag;
	const auto invoice = MTP_inputInvoiceStarGiftUpgrade(
		MTP_flags(keepOriginalDetails ? Flag::f_keep_original_details : Flag(0)),
		*inputGift);
	SubmitStarGiftStarsInvoice(_session, alive, invoice, emitDone);
}

void CoreBridgeController::TransferStarGift(
		const std::string &savedIdUtf8,
		int64_t toPeerIdRaw,
		bool payStars) {
	if (!_session) {
		return;
	}
	const auto savedIdQ = QString::fromStdString(savedIdUtf8);
	auto *peer = (toPeerIdRaw == 0)
		? static_cast<PeerData*>(_session->user())
		: _session->data().peerLoaded(PeerId(static_cast<uint64>(toPeerIdRaw)));
	const auto resolvedPeerId = peer ? peer->id.value : static_cast<uint64>(toPeerIdRaw);
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	const auto emitDone = [this, alive, capturedSession, savedIdQ, resolvedPeerId](
			bool ok,
			const QString &err) {
		if (!*alive || _session != capturedSession || !_session) return;
		QJsonObject out;
		out[u"action"_q] = u"transfer"_q;
		out[u"ok"_q] = ok;
		out[u"savedId"_q] = savedIdQ;
		out[u"toPeerId"_q] = QString::number(static_cast<qulonglong>(resolvedPeerId));
		if (capturedSession) {
			out[u"peerId"_q] = QString::number(
				static_cast<qulonglong>(capturedSession->userPeerId().value));
		}
		if (!err.isEmpty()) {
			out[u"error"_q] = err;
		}
		PostJsonEvent("star_gift_action_result", ToUtf8Json(out));
		if (ok && _session == capturedSession && _session) {
			LoadStarGifts(0);
		}
	};
	if (!peer || !PeerInputValid(peer)) {
		emitDone(false, peer ? u"INVALID_PEER_INPUT"_q : u"PEER_NOT_FOUND"_q);
		return;
	}
	const auto inputGift = ParseInputSavedStarGift(_session, savedIdQ);
	if (!inputGift) {
		emitDone(false, u"INVALID_SAVED_ID"_q);
		return;
	}
	if (!payStars) {
		_session->api().request(MTPpayments_TransferStarGift(
			*inputGift,
			peer->input()
		)).done([this, alive, capturedSession, emitDone](const MTPUpdates &result) {
			if (!*alive || _session != capturedSession || !_session) return;
			capturedSession->api().applyUpdates(result);
			emitDone(true, QString());
		}).fail([emitDone](const MTP::Error &error) {
			emitDone(false, error.type());
		}).send();
		return;
	}
	const auto invoice = MTP_inputInvoiceStarGiftTransfer(
		*inputGift,
		peer->input());
	SubmitStarGiftStarsInvoice(_session, alive, invoice, emitDone);
}

void CoreBridgeController::StarGiftAuction(const std::string &jsonUtf8) {
	if (!_session) {
		return;
	}
	const auto doc = QJsonDocument::fromJson(QByteArray::fromStdString(jsonUtf8));
	const auto o = doc.isObject() ? doc.object() : QJsonObject();
	const auto action = o.value(u"action"_q).toString();
	const auto alive = _aliveToken;
	auto *capturedSession = _session;

	const auto serializeState = [this, capturedSession](
			const Data::GiftAuctionState &st,
			uint64 giftId) {
		QJsonObject out;
		out[u"giftId"_q] = QString::number(static_cast<qulonglong>(
			st.gift ? st.gift->id : giftId));
		if (st.gift) {
			QJsonObject go;
			SerializeStarGiftFields(*this, capturedSession, *st.gift, nullptr, go);
			out[u"gift"_q] = go;
			out[u"docId"_q] = go.value(u"docId"_q).toString();
			out[u"title"_q] = go.value(u"title"_q).toString();
			const auto slug = (st.gift->unique && !st.gift->unique->slug.isEmpty())
				? st.gift->unique->slug
				: st.gift->auctionSlug;
			out[u"slug"_q] = slug;
		} else {
			out[u"docId"_q] = u"0"_q;
			out[u"title"_q] = QString();
			out[u"slug"_q] = QString();
		}
		out[u"startDate"_q] = static_cast<qint64>(st.startDate);
		out[u"endDate"_q] = static_cast<qint64>(st.endDate);
		out[u"nextRoundAt"_q] = static_cast<qint64>(st.nextRoundAt);
		out[u"roundEndDate"_q] = static_cast<qint64>(st.nextRoundAt);
		out[u"currentRound"_q] = st.currentRound;
		out[u"round"_q] = st.currentRound;
		out[u"totalRounds"_q] = st.totalRounds;
		out[u"giftsLeft"_q] = st.giftsLeft;
		out[u"minBidAmount"_q] = static_cast<qint64>(st.minBidAmount);
		out[u"minBidStars"_q] = static_cast<qint64>(st.minBidAmount);
		out[u"averagePrice"_q] = static_cast<qint64>(st.averagePrice);
		out[u"active"_q] = !st.finished();
		out[u"finished"_q] = st.finished();
		out[u"isFinished"_q] = st.finished();
		out[u"version"_q] = st.version;
		out[u"myPosition"_q] = Data::MyAuctionPosition(st);
		out[u"myBidStars"_q] = static_cast<qint64>(st.my.bid);
		out[u"acquiredCount"_q] = st.my.gotCount;

		QJsonObject my;
		my[u"bid"_q] = static_cast<qint64>(st.my.bid);
		my[u"minBidAmount"_q] = static_cast<qint64>(st.my.minBidAmount);
		my[u"date"_q] = static_cast<qint64>(st.my.date);
		my[u"gotCount"_q] = st.my.gotCount;
		my[u"returned"_q] = st.my.returned;
		my[u"toPeerId"_q] = st.my.to
			? QString::number(static_cast<qulonglong>(st.my.to->id.value))
			: QString();
		out[u"my"_q] = my;

		QJsonArray levels;
		for (const auto &lvl : st.bidLevels) {
			levels.append(static_cast<qint64>(lvl.amount));
		}
		out[u"bidLevels"_q] = levels;

		QJsonArray topBids;
		for (size_t i = 0; i < st.topBidders.size(); ++i) {
			const auto u = st.topBidders[i];
			int64 amount = 0;
			TimeId date = 0;
			const int pos = static_cast<int>(i) + 1;
			for (const auto &lvl : st.bidLevels) {
				if (lvl.position == pos) {
					amount = lvl.amount;
					date = lvl.date;
					break;
				}
			}
			if (amount == 0 && i < st.bidLevels.size()) {
				amount = st.bidLevels[i].amount;
				date = st.bidLevels[i].date;
			}
			QJsonObject bo;
			bo[u"position"_q] = pos;
			bo[u"peerId"_q] = QString::number(static_cast<qulonglong>(u->id.value));
			bo[u"peerName"_q] = u->name();
			bo[u"amountStars"_q] = static_cast<qint64>(amount);
			bo[u"date"_q] = static_cast<qint64>(date);
			bo[u"isSelf"_q] = u->isSelf();
			topBids.append(bo);
		}
		out[u"topBids"_q] = topBids;
		return out;
	};

	if (action == u"load_active"_q || action.isEmpty()) {
		_session->api().request(MTPpayments_GetStarGiftActiveAuctions(
			MTP_long(0)
		)).done([this, alive, capturedSession](
				const MTPpayments_StarGiftActiveAuctions &result) {
			if (!*alive || _session != capturedSession || !_session) return;
			QJsonArray arr;
			result.match([&](const MTPDpayments_starGiftActiveAuctions &data) {
				capturedSession->data().processUsers(data.vusers());
				capturedSession->data().processChats(data.vchats());
				for (const auto &auc : data.vauctions().v) {
					const auto &ad = auc.data();
					auto gift = Api::FromTL(capturedSession, ad.vgift());
					if (!gift) continue;
					QJsonObject item;
					QJsonObject go;
					SerializeStarGiftFields(*this, capturedSession, *gift, nullptr, go);
					item[u"gift"_q] = go;
					item[u"giftId"_q] = QString::number(static_cast<qulonglong>(gift->id));
					item[u"docId"_q] = go.value(u"docId"_q).toString();
					item[u"title"_q] = go.value(u"title"_q).toString();
					item[u"slug"_q] = (gift->unique && !gift->unique->slug.isEmpty())
						? gift->unique->slug
						: gift->auctionSlug;
					ad.vstate().match([&](const MTPDstarGiftAuctionState &s) {
						item[u"startDate"_q] = static_cast<qint64>(s.vstart_date().v);
						item[u"endDate"_q] = static_cast<qint64>(s.vend_date().v);
						item[u"minBidAmount"_q] = static_cast<qint64>(s.vmin_bid_amount().v);
						item[u"minBidStars"_q] = static_cast<qint64>(s.vmin_bid_amount().v);
						item[u"nextRoundAt"_q] = static_cast<qint64>(s.vnext_round_at().v);
						item[u"roundEndDate"_q] = static_cast<qint64>(s.vnext_round_at().v);
						item[u"currentRound"_q] = s.vcurrent_round().v;
						item[u"round"_q] = s.vcurrent_round().v;
						item[u"totalRounds"_q] = s.vtotal_rounds().v;
						item[u"giftsLeft"_q] = s.vgifts_left().v;
						item[u"active"_q] = true;
						item[u"finished"_q] = false;
						item[u"isFinished"_q] = false;
						QJsonArray lvls;
						for (const auto &lvl : s.vbid_levels().v) {
							lvls.append(static_cast<qint64>(lvl.data().vamount().v));
						}
						item[u"bidLevels"_q] = lvls;
						QJsonArray topBids;
						const auto &bidders = s.vtop_bidders().v;
						const auto &lvlVec = s.vbid_levels().v;
						for (int i = 0; i < bidders.size(); ++i) {
							const auto uid = UserId(bidders[i].v);
							auto *u = capturedSession->data().userLoaded(uid);
							const int pos = i + 1;
							qint64 amt = 0;
							qint64 dt = 0;
							for (const auto &lvl : lvlVec) {
								if (lvl.data().vpos().v == pos) {
									amt = static_cast<qint64>(lvl.data().vamount().v);
									dt = static_cast<qint64>(lvl.data().vdate().v);
									break;
								}
							}
							if (amt == 0 && i < lvlVec.size()) {
								amt = static_cast<qint64>(lvlVec[i].data().vamount().v);
								dt = static_cast<qint64>(lvlVec[i].data().vdate().v);
							}
							QJsonObject bo;
							bo[u"position"_q] = pos;
							bo[u"peerId"_q] = QString::number(
								static_cast<qulonglong>(peerFromUser(uid).value));
							bo[u"peerName"_q] = u ? u->name() : QString();
							bo[u"amountStars"_q] = amt;
							bo[u"date"_q] = dt;
							bo[u"isSelf"_q] = (u && u->isSelf());
							topBids.append(bo);
						}
						item[u"topBids"_q] = topBids;
					}, [&](const MTPDstarGiftAuctionStateFinished &s) {
						item[u"startDate"_q] = static_cast<qint64>(s.vstart_date().v);
						item[u"endDate"_q] = static_cast<qint64>(s.vend_date().v);
						item[u"averagePrice"_q] = static_cast<qint64>(s.vaverage_price().v);
						item[u"active"_q] = false;
						item[u"finished"_q] = true;
						item[u"isFinished"_q] = true;
					}, [](const MTPDstarGiftAuctionStateNotModified &) {});
					const auto &us = ad.vuser_state().data();
					const auto myBid = static_cast<qint64>(us.vbid_amount().value_or_empty());
					item[u"myBid"_q] = myBid;
					item[u"myBidStars"_q] = myBid;
					item[u"myGotCount"_q] = us.vacquired_count().v;
					item[u"acquiredCount"_q] = us.vacquired_count().v;
					arr.append(item);
				}
			}, [](const MTPDpayments_starGiftActiveAuctionsNotModified &) {});
			QJsonObject out;
			out[u"auctions"_q] = arr;
			PostJsonEvent("star_gift_auctions", ToUtf8Json(out));
		}).fail([this, alive, capturedSession](const MTP::Error &error) {
			if (!*alive || _session != capturedSession || !_session) return;
			QJsonObject out;
			out[u"auctions"_q] = QJsonArray();
			out[u"error"_q] = error.type();
			PostJsonEvent("star_gift_auctions", ToUtf8Json(out));
		}).send();
	} else if (action == u"load_state"_q || action == u"state"_q) {
		const auto giftId = o.value(u"giftId"_q).toString().toULongLong();
		const auto slug = o.value(u"slug"_q).toString();
		const auto subscribeId = [this, alive, capturedSession, serializeState](uint64 resolvedId) {
			if (!*alive || _session != capturedSession || !_session) return;
			_giftAuctionLifetime.destroy();
			_session->giftAuctions().state(
				resolvedId
			) | rpl::on_next([this, alive, capturedSession, resolvedId, serializeState](
					const Data::GiftAuctionState &st) {
				if (!*alive || _session != capturedSession || !_session) return;
				PostJsonEvent(
					"star_gift_auction_state",
					ToUtf8Json(serializeState(st, resolvedId)));
			}, _giftAuctionLifetime);
		};
		if (giftId != 0) {
			subscribeId(giftId);
		} else if (!slug.isEmpty()) {
			_session->giftAuctions().resolveSlug(slug, subscribeId);
		} else {
			QJsonObject out;
			out[u"error"_q] = u"MISSING_GIFT_ID_OR_SLUG"_q;
			PostJsonEvent("star_gift_auction_state", ToUtf8Json(out));
		}
	} else if (action == u"bid"_q) {
		const auto giftId = o.value(u"giftId"_q).toString().toULongLong();
		const auto parsedAmount = ParseExactInt64(o.value(u"amount"_q));
		const int64_t amount = parsedAmount.value_or(0);
		const auto emitBid = [giftId, amount](bool ok, const QString &err) {
			QJsonObject out;
			out[u"action"_q] = u"auction_bid"_q;
			out[u"ok"_q] = ok;
			out[u"giftId"_q] = QString::number(static_cast<qulonglong>(giftId));
			out[u"amount"_q] = static_cast<qint64>(amount);
			if (!err.isEmpty()) out[u"error"_q] = err;
			PostJsonEvent("star_gift_action_result", ToUtf8Json(out));
		};
		int64_t peerIdRaw = 0;
		if (o.contains(u"peerId"_q)) {
			const auto peerVal = o.value(u"peerId"_q);
			if (!peerVal.isNull() && !peerVal.isUndefined()) {
				const auto parsedPeer = ParseExactInt64(peerVal);
				if (!parsedPeer || *parsedPeer < 0) {
					emitBid(false, u"INVALID_PEER_ID"_q);
					return;
				}
				peerIdRaw = *parsedPeer;
			}
		}
		const auto msg = o.value(u"message"_q).toString();
		const bool hideName = o.value(u"hideName"_q).toBool(false);
		const bool updateBid = o.value(u"updateBid"_q).toBool(false);
		auto *peer = (peerIdRaw == 0)
			? static_cast<PeerData*>(_session->user())
			: _session->data().peerLoaded(PeerId(static_cast<uint64>(peerIdRaw)));
		if (!giftId || amount <= 0 || !peer) {
			emitBid(false, u"INVALID_BID_PARAMS"_q);
			return;
		}
		const bool passDetails = !updateBid || !msg.isEmpty() || hideName;
		if (passDetails && !PeerInputValid(peer)) {
			emitBid(false, u"INVALID_PEER_INPUT"_q);
			return;
		}
		using Flag = MTPDinputInvoiceStarGiftAuctionBid::Flag;
		const auto invoice = MTP_inputInvoiceStarGiftAuctionBid(
			MTP_flags((updateBid ? Flag::f_update_bid : Flag(0))
				| (passDetails ? Flag::f_peer : Flag(0))
				| (!msg.isEmpty() ? Flag::f_message : Flag(0))
				| (hideName ? Flag::f_hide_name : Flag(0))),
			passDetails ? peer->input() : MTP_inputPeerEmpty(),
			MTP_long(giftId),
			MTP_long(amount),
			MTP_textWithEntities(MTP_string(msg), MTP_vector<MTPMessageEntity>()));
		SubmitStarGiftStarsInvoice(_session, alive, invoice, emitBid);
	} else if (action == u"acquired"_q) {
		const auto giftId = o.value(u"giftId"_q).toString().toULongLong();
		_session->giftAuctions().requestAcquired(
			giftId,
			[this, alive, capturedSession, giftId](std::vector<Data::GiftAcquired> list) {
				if (!*alive || _session != capturedSession || !_session) return;
				QJsonArray arr;
				for (const auto &g : list) {
					QJsonObject go;
					go[u"peerId"_q] = QString::number(static_cast<qulonglong>(g.to->id.value));
					go[u"peerName"_q] = g.to->name();
					go[u"message"_q] = g.message.text;
					go[u"date"_q] = static_cast<qint64>(g.date);
					go[u"bidAmount"_q] = static_cast<qint64>(g.bidAmount);
					go[u"round"_q] = g.round;
					go[u"number"_q] = g.number;
					go[u"position"_q] = g.position;
					go[u"nameHidden"_q] = g.nameHidden;
					arr.append(go);
				}
				QJsonObject out;
				out[u"giftId"_q] = QString::number(static_cast<qulonglong>(giftId));
				out[u"gifts"_q] = arr;
				PostJsonEvent("star_gift_auction_acquired", ToUtf8Json(out));
			});
	}
}

void CoreBridgeController::StarGiftOffer(const std::string &jsonUtf8) {
	if (!_session) {
		return;
	}
	const auto doc = QJsonDocument::fromJson(QByteArray::fromStdString(jsonUtf8));
	const auto o = doc.isObject() ? doc.object() : QJsonObject();
	const auto action = o.value(u"action"_q).toString();
	const auto alive = _aliveToken;
	auto *capturedSession = _session;

	const auto offerSlug = o.value(u"slug"_q).toString();
	const int64_t offerPeerIdRaw = o.contains(u"peerId"_q)
		? ParseExactInt64(o.value(u"peerId"_q)).value_or(0)
		: 0;
	const auto emitOffer = [this, alive, capturedSession, action, offerSlug, offerPeerIdRaw](bool ok, const QString &err) {
		if (!*alive || _session != capturedSession || !_session) return;
		QJsonObject out;
		out[u"ok"_q] = ok;
		out[u"action"_q] = u"offer_"_q + action;
		if (!offerSlug.isEmpty()) out[u"slug"_q] = offerSlug;
		if (offerPeerIdRaw != 0) {
			out[u"peerId"_q] = QString::number(static_cast<qulonglong>(offerPeerIdRaw));
		}
		if (!err.isEmpty()) out[u"error"_q] = err;
		PostJsonEvent("star_gift_action_result", ToUtf8Json(out));
	};

	if (action == u"send"_q) {
		const int64_t peerIdRaw = o.contains(u"peerId"_q)
			? ParseExactInt64(o.value(u"peerId"_q)).value_or(0)
			: 0;
		const auto slug = o.value(u"slug"_q).toString();
		const auto parsedAmount = ParseExactInt64(o.value(u"amount"_q));
		const int64_t amount = parsedAmount.value_or(0);
		const bool isTon = o.value(u"isTon"_q).toBool(false);
		const int32_t duration = o.value(u"duration"_q).toInt(86400);
		const auto parsedAllow = o.contains(u"allowPaidStars"_q)
			? ParseExactInt64(o.value(u"allowPaidStars"_q))
			: std::optional<int64_t>(0);
		const int64_t allowPaidStars = parsedAllow.value_or(-1);
		auto *peer = _session->data().peerLoaded(
			PeerId(static_cast<uint64>(peerIdRaw)));
		if (!peer || !PeerInputValid(peer) || slug.isEmpty() || !parsedAmount || amount <= 0
				|| duration <= 0 || !parsedAllow || allowPaidStars < 0) {
			emitOffer(false, u"INVALID_OFFER_PARAMS"_q);
			return;
		}
		using Flag = MTPpayments_SendStarGiftOffer::Flag;
		_session->api().request(MTPpayments_SendStarGiftOffer(
			MTP_flags(allowPaidStars > 0 ? Flag::f_allow_paid_stars : Flag(0)),
			peer->input(),
			MTP_string(slug),
			isTon
				? MTP_starsTonAmount(MTP_long(amount))
				: MTP_starsAmount(MTP_long(amount), MTP_int(0)),
			MTP_int(duration),
			MTP_long(base::RandomValue<uint64>()),
			MTP_long(allowPaidStars)
		)).done([this, alive, capturedSession, emitOffer](const MTPUpdates &result) {
			if (!*alive || _session != capturedSession || !_session) return;
			capturedSession->api().applyUpdates(result);
			emitOffer(true, QString());
		}).fail([emitOffer](const MTP::Error &error) {
			emitOffer(false, error.type());
		}).send();
	} else if (action == u"accept"_q || action == u"decline"_q || action == u"resolve"_q) {
		const int32_t offerMsgId = o.value(u"offerMsgId"_q).toInt();
		const bool accept = (action == u"accept"_q)
			|| (action == u"resolve"_q && o.value(u"accept"_q).toBool(true));
		if (offerMsgId <= 0) {
			emitOffer(false, u"INVALID_OFFER_MSG_ID"_q);
			return;
		}
		using Flag = MTPpayments_ResolveStarGiftOffer::Flag;
		_session->api().request(MTPpayments_ResolveStarGiftOffer(
			MTP_flags(accept ? Flag(0) : Flag::f_decline),
			MTP_int(offerMsgId)
		)).done([this, alive, capturedSession, emitOffer](const MTPUpdates &result) {
			if (!*alive || _session != capturedSession || !_session) return;
			capturedSession->api().applyUpdates(result);
			emitOffer(true, QString());
		}).fail([emitOffer](const MTP::Error &error) {
			emitOffer(false, error.type());
		}).send();
	} else {
		emitOffer(false, u"UNKNOWN_ACTION"_q);
	}
}

void CoreBridgeController::StarGiftCraft(const std::string &jsonUtf8) {
	if (!_session) {
		return;
	}
	const auto doc = QJsonDocument::fromJson(QByteArray::fromStdString(jsonUtf8));
	const auto o = doc.isObject() ? doc.object() : QJsonObject();
	const auto action = o.value(u"action"_q).toString();
	const auto alive = _aliveToken;
	auto *capturedSession = _session;

	if (action == u"load"_q || action == u"list"_q) {
		const auto giftId = o.value(u"giftId"_q).toString().toULongLong();
		const auto offset = o.value(u"offset"_q).toString();
		_session->api().request(MTPpayments_GetCraftStarGifts(
			MTP_long(giftId),
			MTP_string(offset),
			MTP_int(50)
		)).done([this, alive, capturedSession, giftId](
				const MTPpayments_SavedStarGifts &result) {
			if (!*alive || _session != capturedSession || !_session) return;
			const auto &data = result.data();
			capturedSession->data().processUsers(data.vusers());
			capturedSession->data().processChats(data.vchats());
			QJsonArray arr;
			for (const auto &tlGift : data.vgifts().v) {
				const auto parsed = Api::FromTL(capturedSession->user(), tlGift);
				if (!parsed) continue;
				QJsonObject go;
				SerializeStarGiftFields(*this, capturedSession, parsed->info, &(*parsed), go);
				arr.append(go);
			}
			QJsonObject out;
			out[u"giftId"_q] = QString::number(static_cast<qulonglong>(giftId));
			out[u"count"_q] = data.vcount().v;
			out[u"nextOffset"_q] = qs(data.vnext_offset().value_or_empty());
			out[u"gifts"_q] = arr;
			PostJsonEvent("star_gift_craft_eligible", ToUtf8Json(out));
		}).fail([this, alive, capturedSession, giftId](const MTP::Error &error) {
			if (!*alive || _session != capturedSession || !_session) return;
			QJsonObject out;
			out[u"giftId"_q] = QString::number(static_cast<qulonglong>(giftId));
			out[u"gifts"_q] = QJsonArray();
			out[u"error"_q] = error.type();
			PostJsonEvent("star_gift_craft_eligible", ToUtf8Json(out));
		}).send();
	} else if (action == u"craft"_q) {
		const auto ids = o.value(u"savedIds"_q).toArray();
		QVector<MTPInputSavedStarGift> inputs;
		bool invalidId = false;
		for (const auto &v : ids) {
			const auto str = v.toString();
			if (!v.isString() || str.isEmpty()) {
				invalidId = true;
				break;
			}
			if (const auto parsed = ParseInputSavedStarGift(_session, str)) {
				inputs.push_back(*parsed);
			} else {
				invalidId = true;
				break;
			}
		}
		const auto emitCraft = [this, alive, capturedSession](bool ok, const QString &err) {
			if (!*alive || _session != capturedSession || !_session) return;
			QJsonObject out;
			out[u"action"_q] = u"craft"_q;
			out[u"ok"_q] = ok;
			if (capturedSession) {
				out[u"peerId"_q] = QString::number(
					static_cast<qulonglong>(capturedSession->userPeerId().value));
			}
			if (!err.isEmpty()) out[u"error"_q] = err;
			PostJsonEvent("star_gift_action_result", ToUtf8Json(out));
			if (ok && _session == capturedSession && _session) {
				LoadStarGifts(0);
			}
		};
		if (invalidId || inputs.isEmpty()) {
			emitCraft(false, u"INVALID_SAVED_IDS"_q);
			return;
		}
		_session->api().request(MTPpayments_CraftStarGift(
			MTP_vector<MTPInputSavedStarGift>(std::move(inputs))
		)).done([this, alive, capturedSession, emitCraft](const MTPUpdates &result) {
			if (!*alive || _session != capturedSession || !_session) return;
			capturedSession->api().applyUpdates(result);
			emitCraft(true, QString());
		}).fail([emitCraft](const MTP::Error &error) {
			emitCraft(false, error.type());
		}).send();
	}
}

void CoreBridgeController::StarGiftCollections(const std::string &jsonUtf8) {
	if (!_session) {
		return;
	}
	const auto doc = QJsonDocument::fromJson(QByteArray::fromStdString(jsonUtf8));
	const auto o = doc.isObject() ? doc.object() : QJsonObject();
	const auto action = o.value(u"action"_q).toString();
	int64_t peerIdRaw = 0;
	bool invalidPeerId = false;
	if (o.contains(u"peerId"_q)) {
		const auto peerVal = o.value(u"peerId"_q);
		if (!peerVal.isNull() && !peerVal.isUndefined()) {
			const auto parsedPeer = ParseExactInt64(peerVal);
			if (!parsedPeer || *parsedPeer < 0) {
				invalidPeerId = true;
			} else {
				peerIdRaw = *parsedPeer;
			}
		}
	}
	auto *peer = (!invalidPeerId && peerIdRaw == 0)
		? static_cast<PeerData*>(_session->user())
		: (!invalidPeerId
			? _session->data().peerLoaded(PeerId(static_cast<uint64>(peerIdRaw)))
			: nullptr);
	const auto resolvedPeerId = peer ? peer->id.value : static_cast<uint64>(peerIdRaw);
	const auto alive = _aliveToken;
	auto *capturedSession = _session;

	const auto serializeCollection = [this, capturedSession](const MTPStarGiftCollection &col) {
		const auto &d = col.data();
		QJsonObject co;
		co[u"id"_q] = d.vcollection_id().v;
		co[u"title"_q] = qs(d.vtitle());
		co[u"count"_q] = d.vgifts_count().v;
		co[u"hash"_q] = QString::number(static_cast<qulonglong>(d.vhash().v));
		if (const auto icon = d.vicon()) {
			const auto docPtr = capturedSession->data().processDocument(*icon);
			RegisterDoc(docPtr);
			if (ResolveDocLocalPath(docPtr).isEmpty() && !docPtr->loading()) {
				docPtr->save(docPtr->stickerOrGifOrigin(), QString(), LoadFromCloudOrLocal, true);
			}
			co[u"docId"_q] = QString::number(static_cast<qulonglong>(docPtr->id));
		} else {
			co[u"docId"_q] = u"0"_q;
		}
		return co;
	};
	const int32_t colIdArg = o.value(u"collectionId"_q).toInt();
	const auto emitResult = [this, alive, capturedSession, action, resolvedPeerId, colIdArg](
			bool ok,
			const QString &err,
			const QJsonObject &col = QJsonObject()) {
		if (!*alive || _session != capturedSession || !_session) return;
		QJsonObject out;
		out[u"ok"_q] = ok;
		out[u"action"_q] = u"collection_"_q + action;
		out[u"peerId"_q] = QString::number(static_cast<qulonglong>(resolvedPeerId));
		if (col.contains(u"id"_q)) {
			out[u"collectionId"_q] = col.value(u"id"_q).toInt();
		} else if (colIdArg != 0) {
			out[u"collectionId"_q] = colIdArg;
		}
		if (!col.isEmpty()) out[u"collection"_q] = col;
		if (!err.isEmpty()) out[u"error"_q] = err;
		PostJsonEvent("star_gift_action_result", ToUtf8Json(out));
	};
	if (invalidPeerId) {
		emitResult(false, u"INVALID_PEER_ID"_q);
		return;
	}
	if (!peer || !PeerInputValid(peer)) {
		emitResult(false, peer ? u"INVALID_PEER_INPUT"_q : u"PEER_NOT_FOUND"_q);
		return;
	}
	const auto parseIds = [this](const QJsonArray &arr)
			-> std::optional<QVector<MTPInputSavedStarGift>> {
		QVector<MTPInputSavedStarGift> out;
		for (const auto &v : arr) {
			const auto str = v.toString();
			if (!v.isString() || str.isEmpty()) {
				return std::nullopt;
			}
			if (const auto g = ParseInputSavedStarGift(_session, str)) {
				out.push_back(*g);
			} else {
				return std::nullopt;
			}
		}
		return out;
	};

	if (action == u"load"_q || action == u"list"_q || action.isEmpty()) {
		_session->api().request(MTPpayments_GetStarGiftCollections(
			peer->input(),
			MTP_long(0)
		)).done([this, alive, capturedSession, resolvedPeerId, serializeCollection](
				const MTPpayments_StarGiftCollections &result) {
			if (!*alive || _session != capturedSession || !_session) return;
			QJsonArray arr;
			result.match([&](const MTPDpayments_starGiftCollections &d) {
				for (const auto &c : d.vcollections().v) {
					arr.append(serializeCollection(c));
				}
			}, [](const MTPDpayments_starGiftCollectionsNotModified &) {});
			QJsonObject out;
			out[u"peerId"_q] = QString::number(static_cast<qulonglong>(resolvedPeerId));
			out[u"collections"_q] = arr;
			PostJsonEvent("star_gift_collections", ToUtf8Json(out));
		}).fail([this, alive, capturedSession, resolvedPeerId](const MTP::Error &error) {
			if (!*alive || _session != capturedSession || !_session) return;
			QJsonObject out;
			out[u"peerId"_q] = QString::number(static_cast<qulonglong>(resolvedPeerId));
			out[u"collections"_q] = QJsonArray();
			out[u"error"_q] = error.type();
			PostJsonEvent("star_gift_collections", ToUtf8Json(out));
		}).send();
	} else if (action == u"create"_q) {
		const auto title = o.value(u"title"_q).toString();
		auto ids = parseIds(o.value(u"savedIds"_q).toArray());
		if (!ids) {
			emitResult(false, u"INVALID_SAVED_IDS"_q);
			return;
		}
		_session->api().request(MTPpayments_CreateStarGiftCollection(
			peer->input(),
			MTP_string(title),
			MTP_vector<MTPInputSavedStarGift>(std::move(*ids))
		)).done([this, alive, capturedSession, emitResult, serializeCollection](const MTPStarGiftCollection &res) {
			if (!*alive || _session != capturedSession || !_session) return;
			emitResult(true, QString(), serializeCollection(res));
		}).fail([emitResult](const MTP::Error &error) {
			emitResult(false, error.type());
		}).send();
	} else if (action == u"update"_q) {
		const int32_t colId = o.value(u"collectionId"_q).toInt();
		using Flag = MTPpayments_UpdateStarGiftCollection::Flag;
		using Flags = MTPpayments_UpdateStarGiftCollection::Flags;
		auto flags = Flags(0);
		const auto hasTitle = o.contains(u"title"_q);
		const auto title = o.value(u"title"_q).toString();
		if (hasTitle) flags |= Flag::f_title;
		auto delIds = parseIds(o.value(u"deleteSavedIds"_q).toArray());
		auto addIds = parseIds(o.value(u"addSavedIds"_q).toArray());
		auto orderIds = parseIds(o.value(u"orderSavedIds"_q).toArray());
		if (!delIds || !addIds || !orderIds) {
			emitResult(false, u"INVALID_SAVED_IDS"_q);
			return;
		}
		if (!delIds->isEmpty()) flags |= Flag::f_delete_stargift;
		if (!addIds->isEmpty()) flags |= Flag::f_add_stargift;
		if (!orderIds->isEmpty()) flags |= Flag::f_order;
		if (flags == Flags(0)) {
			emitResult(false, u"NO_FIELDS_TO_UPDATE"_q);
			return;
		}
		_session->api().request(MTPpayments_UpdateStarGiftCollection(
			MTP_flags(flags),
			peer->input(),
			MTP_int(colId),
			MTP_string(title),
			MTP_vector<MTPInputSavedStarGift>(std::move(*delIds)),
			MTP_vector<MTPInputSavedStarGift>(std::move(*addIds)),
			MTP_vector<MTPInputSavedStarGift>(std::move(*orderIds))
		)).done([this, alive, capturedSession, emitResult, serializeCollection](const MTPStarGiftCollection &res) {
			if (!*alive || _session != capturedSession || !_session) return;
			emitResult(true, QString(), serializeCollection(res));
		}).fail([emitResult](const MTP::Error &error) {
			emitResult(false, error.type());
		}).send();
	} else if (action == u"delete"_q) {
		const int32_t colId = o.value(u"collectionId"_q).toInt();
		_session->api().request(MTPpayments_DeleteStarGiftCollection(
			peer->input(),
			MTP_int(colId)
		)).done([emitResult](const MTPBool &) {
			emitResult(true, QString());
		}).fail([emitResult](const MTP::Error &error) {
			emitResult(false, error.type());
		}).send();
	} else if (action == u"reorder"_q) {
		QVector<MTPint> order;
		for (const auto &v : o.value(u"order"_q).toArray()) {
			order.push_back(MTP_int(v.toInt()));
		}
		_session->api().request(MTPpayments_ReorderStarGiftCollections(
			peer->input(),
			MTP_vector<MTPint>(std::move(order))
		)).done([emitResult](const MTPBool &) {
			emitResult(true, QString());
		}).fail([emitResult](const MTP::Error &error) {
			emitResult(false, error.type());
		}).send();
	} else {
		emitResult(false, u"UNKNOWN_ACTION"_q);
	}
}

void CoreBridgeController::WearStarGift(
		uint64_t collectibleId,
		const std::string &modeUtf8) {
	if (!_session) {
		return;
	}
	const auto modeQ = QString::fromStdString(modeUtf8);
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	const auto emitWorn = [this, alive, capturedSession, collectibleId, modeQ](
			bool ok,
			const QString &err) {
		if (!*alive || _session != capturedSession || !_session) return;
		QJsonObject out;
		out[u"action"_q] = u"wear"_q;
		out[u"ok"_q] = ok;
		out[u"collectibleId"_q] = QString::number(static_cast<qulonglong>(collectibleId));
		out[u"mode"_q] = modeQ;
		if (capturedSession) {
			out[u"peerId"_q] = QString::number(
				static_cast<qulonglong>(capturedSession->userPeerId().value));
		}
		if (!err.isEmpty()) out[u"error"_q] = err;
		PostJsonEvent("star_gift_action_result", ToUtf8Json(out));
		if (ok && _session == capturedSession && _session) {
			LoadStarGifts(0);
		}
	};

	const auto applyWornStatus = [this, alive, capturedSession, collectibleId] {
		if (!*alive || _session != capturedSession || !_session) {
			return;
		}
		const auto self = _session->user();
		auto &statuses = _session->data().emojiStatuses();
		if (collectibleId == 0) {
			self->setEmojiStatus(EmojiStatusId(), 0);
		} else {
			std::shared_ptr<Data::EmojiStatusCollectible> colPtr;
			for (const auto type : {
					Data::EmojiStatuses::Type::Collectibles,
					Data::EmojiStatuses::Type::Recent }) {
				for (const auto &entry : statuses.list(type)) {
					if (entry.collectible
							&& entry.collectible->id == collectibleId) {
						colPtr = entry.collectible;
						break;
					}
				}
				if (colPtr) {
					break;
				}
			}
			if (!colPtr) {
				if (const auto *info = statuses.collectibleInfo(collectibleId)) {
					colPtr = std::make_shared<Data::EmojiStatusCollectible>(*info);
				}
			}
			if (colPtr) {
				self->setEmojiStatus(
					EmojiStatusId{ .collectible = std::move(colPtr) },
					0);
			} else {
				self->updateFull();
			}
		}
		statuses.refreshRecentDelayed();
		EmitSessionState();
		ScheduleDialogsEmit();
		PostJsonEvent("profile_info", ToUtf8Json(BuildPeerInfoObject(self)));
		if (_activePeerId == self->id) {
			EmitPeerInfo();
		}
		EmitEmojiStatuses();
	};

	if (modeUtf8 == "emoji_status" || modeUtf8 == "status" || modeUtf8.empty()) {
		const auto status = collectibleId
			? MTP_inputEmojiStatusCollectible(
				MTP_flags(0),
				MTP_long(collectibleId),
				MTP_int(0))
			: MTP_emojiStatusEmpty();
		_session->api().request(MTPaccount_UpdateEmojiStatus(
			status
		)).done([this, alive, capturedSession, applyWornStatus, emitWorn](const MTPBool &) {
			if (!*alive || _session != capturedSession || !_session) return;
			_session->user()->updateFull();
			applyWornStatus();
			emitWorn(true, QString());
		}).fail([emitWorn](const MTP::Error &error) {
			emitWorn(false, error.type());
		}).send();
	} else if (modeUtf8 == "peer_color" || modeUtf8 == "color"
			|| modeUtf8 == "profile_color" || modeUtf8 == "profile") {
		using Flag = MTPaccount_UpdateColor::Flag;
		const bool forProfile = (modeUtf8 == "profile_color" || modeUtf8 == "profile");
		const auto flags = (forProfile ? Flag::f_for_profile : Flag(0))
			| (collectibleId ? Flag::f_color : Flag(0));
		const auto color = collectibleId
			? MTP_inputPeerColorCollectible(MTP_long(collectibleId))
			: MTP_peerColor(MTP_flags(0), MTP_int(0), MTP_long(0));
		_session->api().request(MTPaccount_UpdateColor(
			MTP_flags(flags),
			color
		)).done([this, alive, capturedSession, emitWorn](const MTPBool &) {
			if (!*alive || _session != capturedSession || !_session) return;
			_session->user()->updateFull();
			emitWorn(true, QString());
		}).fail([emitWorn](const MTP::Error &error) {
			emitWorn(false, error.type());
		}).send();
	} else if (modeUtf8 == "both") {
		const auto status = collectibleId
			? MTP_inputEmojiStatusCollectible(
				MTP_flags(0),
				MTP_long(collectibleId),
				MTP_int(0))
			: MTP_emojiStatusEmpty();
		const auto color = collectibleId
			? MTP_inputPeerColorCollectible(MTP_long(collectibleId))
			: MTP_peerColor(MTP_flags(0), MTP_int(0), MTP_long(0));
		using Flag = MTPaccount_UpdateColor::Flag;
		_session->api().request(MTPaccount_UpdateEmojiStatus(
			status
		)).done([this, alive, capturedSession, collectibleId, color, applyWornStatus, emitWorn](
				const MTPBool &) {
			applyWornStatus();
			if (!*alive || _session != capturedSession || !_session) return;
			capturedSession->api().request(MTPaccount_UpdateColor(
				MTP_flags(collectibleId ? Flag::f_color : Flag(0)),
				color
			)).done([this, alive, capturedSession, emitWorn](const MTPBool &) {
				if (*alive && _session == capturedSession && _session) {
					_session->user()->updateFull();
				}
				emitWorn(true, QString());
			}).fail([emitWorn](const MTP::Error &error) {
				emitWorn(false, error.type());
			}).send();
		}).fail([emitWorn](const MTP::Error &error) {
			emitWorn(false, error.type());
		}).send();
	} else {
		emitWorn(false, u"UNKNOWN_MODE"_q);
	}
}

void CoreBridgeController::LoadBoosts(int64_t peerIdRaw) {
	if (!_session || peerIdRaw == 0) {
		return;
	}
	auto *peer = _session->data().peerLoaded(
		PeerId(static_cast<uint64>(peerIdRaw)));
	if (!peer || !peer->isChannel() || !PeerInputValid(peer)) {
		QJsonObject out;
		out[u"peerId"_q] = QString::number(static_cast<qulonglong>(peerIdRaw));
		out[u"error"_q] = (peer && peer->isChannel())
			? u"INVALID_PEER_INPUT"_q
			: u"Boosts are only available for supergroups and channels."_q;
		PostJsonEvent("boosts_state", ToUtf8Json(out));
		return;
	}
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	_session->api().request(MTPpremium_GetBoostsStatus(
		peer->input()
	)).done([this, alive, capturedSession, peer](
			const MTPpremium_BoostsStatus &statusResult) {
		if (!*alive || _session != capturedSession || !_session) return;
		const auto &sd = statusResult.data();
		const int level = sd.vlevel().v;
		const int boosts = sd.vboosts().v;
		const int currentLevelBoosts = sd.vcurrent_level_boosts().v;
		const int nextLevelBoosts = sd.vnext_level_boosts().value_or_empty();
		const QString boostUrl = qs(sd.vboost_url());
		const int mySlotsCount = sd.vmy_boost_slots()
			? static_cast<int>(sd.vmy_boost_slots()->v.size())
			: 0;

		const auto peerId = peer->id;
		const auto peerTitle = peer->name();
		const auto emitBoostsState = [this, alive, capturedSession, peerId,
				peerTitle, level, boosts, currentLevelBoosts, nextLevelBoosts,
				boostUrl, mySlotsCount](
				QJsonArray slotsArr,
				QJsonArray boostersArr) {
			if (!*alive || _session != capturedSession || !_session) return;
			QJsonObject out;
			out[u"peerId"_q] = QString::number(peerId.value);
			out[u"peerTitle"_q] = peerTitle;
			out[u"level"_q] = level;
			out[u"boosts"_q] = boosts;
			out[u"currentLevelBoosts"_q] = currentLevelBoosts;
			out[u"nextLevelBoosts"_q] = nextLevelBoosts;
			out[u"myBoostsHere"_q] = mySlotsCount;
			out[u"boostUrl"_q] = boostUrl;
			out[u"slots"_q] = slotsArr;
			out[u"boosters"_q] = boostersArr;
			PostJsonEvent("boosts_state", ToUtf8Json(out));
		};
		const auto fetchBoostersAndEmit = [this, alive, capturedSession, peerId,
				emitBoostsState](QJsonArray slotsArr) {
			if (!*alive || _session != capturedSession || !_session) return;
			auto *loadedPeer = capturedSession->data().peerLoaded(peerId);
			if (!loadedPeer || !loadedPeer->isChannel() || !PeerInputValid(loadedPeer)) {
				emitBoostsState(slotsArr, QJsonArray());
				return;
			}
			capturedSession->api().request(MTPpremium_GetBoostsList(
				MTP_flags(0),
				loadedPeer->input(),
				MTP_string(""),
				MTP_int(30)
			)).done([this, alive, capturedSession, emitBoostsState, slotsArr](
					const MTPpremium_BoostsList &listResult) {
				if (!*alive || _session != capturedSession || !_session) return;
				const auto &ld = listResult.data();
				capturedSession->data().processUsers(ld.vusers());
				QJsonArray boostersArr;
				for (const auto &boost : ld.vboosts().v) {
					const auto &b = boost.data();
					const auto uid = UserId(b.vuser_id().value_or_empty());
					QString name;
					if (uid) {
						if (auto *u = capturedSession->data().userLoaded(uid)) {
							name = u->name();
						}
					}
					QJsonObject bo;
					bo[u"userId"_q] = QString::number(
						static_cast<qulonglong>(uid ? peerFromUser(uid).value : 0));
					bo[u"name"_q] = name;
					bo[u"date"_q] = static_cast<qint64>(b.vdate().v);
					bo[u"expires"_q] = static_cast<qint64>(b.vexpires().v);
					bo[u"multiplier"_q] = b.vmultiplier().value_or_empty();
					bo[u"isGift"_q] = b.is_gift();
					bo[u"isGiveaway"_q] = b.is_giveaway();
					bo[u"stars"_q] = static_cast<qint64>(
						b.vstars().value_or_empty());
					boostersArr.append(bo);
				}
				emitBoostsState(slotsArr, boostersArr);
			}).fail([emitBoostsState, slotsArr](const MTP::Error &) {
				emitBoostsState(slotsArr, QJsonArray());
			}).send();
		};

		capturedSession->api().request(MTPpremium_GetMyBoosts(
		)).done([this, alive, capturedSession, peerId, fetchBoostersAndEmit](
				const MTPpremium_MyBoosts &myResult) {
			if (!*alive || _session != capturedSession || !_session) return;
			const auto &md = myResult.data();
			capturedSession->data().processUsers(md.vusers());
			capturedSession->data().processChats(md.vchats());
			const auto now = base::unixtime::now();
			QJsonArray slotsArr;
			for (const auto &my : md.vmy_boosts().v) {
				const auto &b = my.data();
				const auto assignedPeerId = b.vpeer()
					? peerFromMTP(*b.vpeer())
					: PeerId();
				const auto cooldown = b.vcooldown_until_date().value_or(0);
				QString assignedName;
				if (assignedPeerId) {
					if (auto *ap = capturedSession->data().peerLoaded(assignedPeerId)) {
						assignedName = ap->name();
					}
				}
				QJsonObject so;
				so[u"slot"_q] = b.vslot().v;
				so[u"peerId"_q] = QString::number(assignedPeerId.value);
				so[u"peerName"_q] = assignedName;
				so[u"isHere"_q] = (assignedPeerId == peerId);
				so[u"isFree"_q] = (!assignedPeerId && cooldown <= now);
				so[u"expires"_q] = static_cast<qint64>(b.vexpires().v);
				so[u"cooldownUntil"_q] = static_cast<qint64>(cooldown);
				slotsArr.append(so);
			}
			fetchBoostersAndEmit(slotsArr);
		}).fail([fetchBoostersAndEmit](const MTP::Error &) {
			fetchBoostersAndEmit(QJsonArray());
		}).send();
	}).fail([this, alive, capturedSession, peerIdRaw](const MTP::Error &error) {
		if (!*alive || _session != capturedSession || !_session) return;
		QJsonObject out;
		out[u"peerId"_q] = QString::number(static_cast<qulonglong>(peerIdRaw));
		out[u"error"_q] = error.type();
		PostJsonEvent("boosts_state", ToUtf8Json(out));
	}).send();
}

void CoreBridgeController::ApplyBoost(
		int64_t peerIdRaw,
		const std::string &slotsJsonUtf8) {
	if (!_session || peerIdRaw == 0) {
		return;
	}
	auto *peer = _session->data().peerLoaded(
		PeerId(static_cast<uint64>(peerIdRaw)));
	if (!peer || !peer->isChannel() || !PeerInputValid(peer)) {
		QJsonObject out;
		out[u"peerId"_q] = QString::number(static_cast<qulonglong>(peerIdRaw));
		out[u"error"_q] = (peer && peer->isChannel())
			? u"INVALID_PEER_INPUT"_q
			: u"Boosts are only available for supergroups and channels."_q;
		PostJsonEvent("boosts_state", ToUtf8Json(out));
		return;
	}
	const auto doc = QJsonDocument::fromJson(
		QByteArray::fromStdString(slotsJsonUtf8));
	QVector<MTPint> mtpSlots;
	if (doc.isArray()) {
		for (const auto &v : doc.array()) {
			if (v.isDouble()) {
				mtpSlots.push_back(MTP_int(v.toInt()));
			}
		}
	}
	if (mtpSlots.isEmpty()) {
		return;
	}
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	_session->api().request(MTPpremium_ApplyBoost(
		MTP_flags(MTPpremium_ApplyBoost::Flag::f_slots),
		MTP_vector<MTPint>(std::move(mtpSlots)),
		peer->input()
	)).done([this, alive, capturedSession, peerIdRaw](const MTPpremium_MyBoosts &) {
		if (!*alive || _session != capturedSession || !_session) return;
		QJsonObject res;
		res[u"ok"_q] = true;
		res[u"action"_q] = u"apply_boost"_q;
		PostJsonEvent("wave5_action_result", ToUtf8Json(res));
		LoadBoosts(peerIdRaw);
	}).fail([this, alive, capturedSession](const MTP::Error &error) {
		if (!*alive || _session != capturedSession || !_session) return;
		QJsonObject res;
		res[u"ok"_q] = false;
		res[u"action"_q] = u"apply_boost"_q;
		res[u"error"_q] = error.type();
		PostJsonEvent("wave5_action_result", ToUtf8Json(res));
	}).send();
}

// ---------------------------------------------------------------------------
// 5B. Tabbed Global Search & Chat Export
// ---------------------------------------------------------------------------

void CoreBridgeController::GlobalSearchTabbed(
		const std::string &tabUtf8,
		const std::string &queryUtf8,
		int32_t offsetRate,
		int64_t offsetPeerIdRaw,
		int64_t offsetId) {
	if (!_session) {
		return;
	}
	const auto query = QString::fromStdString(queryUtf8).trimmed();
	const auto tab = tabUtf8.empty() ? std::string("all") : tabUtf8;
	if (tab == "all" && query.isEmpty()) {
		QJsonObject empty;
		empty[u"tab"_q] = QString::fromStdString(tab);
		empty[u"query"_q] = query;
		empty[u"append"_q] = false;
		empty[u"hasMore"_q] = false;
		empty[u"nextRate"_q] = 0;
		empty[u"nextOffsetPeerId"_q] = u"0"_q;
		empty[u"nextOffsetId"_q] = u"0"_q;
		empty[u"items"_q] = QJsonArray();
		PostJsonEvent("global_search_tabbed_results", ToUtf8Json(empty));
		return;
	}
	const bool isAppend = (offsetId > 0 || offsetRate > 0);
	const auto alive = _aliveToken;
	auto *capturedSession = _session;

	if (tab == "channels" || tab == "apps") {
		if (query.isEmpty()) {
			QJsonObject empty;
			empty[u"tab"_q] = QString::fromStdString(tab);
			empty[u"query"_q] = query;
			empty[u"append"_q] = false;
			empty[u"hasMore"_q] = false;
			empty[u"nextRate"_q] = 0;
			empty[u"nextOffsetPeerId"_q] = u"0"_q;
			empty[u"nextOffsetId"_q] = u"0"_q;
			empty[u"items"_q] = QJsonArray();
			PostJsonEvent("global_search_tabbed_results", ToUtf8Json(empty));
			return;
		}
		const bool wantApps = (tab == "apps");
		auto appendMatchingPeer = [wantApps](
				not_null<PeerData*> peer,
				std::set<uint64> &seen,
				QJsonArray &items) {
			if (!seen.insert(peer->id.value).second) {
				return;
			}
			if (wantApps) {
				auto *user = peer->asUser();
				if (!user || !user->isBot() || !user->botInfo || !user->botInfo->hasMainApp) {
					return;
				}
				QJsonObject item;
				item[u"peerId"_q] = QString::number(peer->id.value);
				item[u"peerTitle"_q] = user->name();
				const auto uname = user->username();
				item[u"senderName"_q] = uname.isEmpty() ? QString() : (u"@"_q + uname);
				item[u"colorIndex"_q] = static_cast<int>(peer->colorIndex());
				item[u"initials"_q] = PeerInitials(user->name());
				item[u"hasAvatar"_q] = user->hasUserpic();
				item[u"msgId"_q] = u"0"_q;
				item[u"date"_q] = 0;
				item[u"text"_q] = user->about().left(140);
				item[u"mediaType"_q] = u"app"_q;
				items.append(item);
			} else {
				auto *ch = peer->asChannel();
				if (!ch || ch->isMegagroup()) {
					return;
				}
				QJsonObject item;
				item[u"peerId"_q] = QString::number(peer->id.value);
				item[u"peerTitle"_q] = ch->name();
				const auto uname = ch->username();
				const int members = ch->membersCount();
				QString sub = uname.isEmpty() ? QString() : (u"@"_q + uname);
				if (members > 0) {
					const QString memStr = QLocale(QLocale::English)
						.toString(members)
						.replace(QLatin1Char(','), QLatin1Char(' '));
					sub = sub.isEmpty()
						? QStringLiteral("%1 subscribers").arg(memStr)
						: QStringLiteral("%1 · %2 subscribers").arg(sub, memStr);
				}
				item[u"senderName"_q] = sub;
				item[u"colorIndex"_q] = static_cast<int>(peer->colorIndex());
				item[u"initials"_q] = PeerInitials(ch->name());
				item[u"hasAvatar"_q] = ch->hasUserpic();
				item[u"msgId"_q] = u"0"_q;
				item[u"date"_q] = members;
				item[u"text"_q] = ch->about().left(140);
				item[u"isForum"_q] = ch->isForum();
				item[u"mediaType"_q] = u"channel"_q;
				items.append(item);
			}
		};

		_session->api().request(MTPcontacts_Search(
			MTP_flags(0),
			MTP_string(query),
			MTP_int(40)
		)).done([alive, capturedSession, this, tab, query, appendMatchingPeer](
				const MTPcontacts_Found &result) {
			if (!*alive || _session != capturedSession || !_session) return;
			const auto &data = result.data();
			capturedSession->data().processUsers(data.vusers());
			capturedSession->data().processChats(data.vchats());
			std::set<uint64> seen;
			QJsonArray items;
			for (const auto &row : capturedSession->data().chatsList()->indexed()->all()) {
				if (auto *h = row->history()) {
					const auto peer = h->peer;
					if (peer->name().contains(query, Qt::CaseInsensitive)
							|| peer->username().contains(query, Qt::CaseInsensitive)) {
						appendMatchingPeer(peer, seen, items);
					}
				}
			}
			for (const auto &mtpPeer : data.vmy_results().v) {
				if (auto *p = capturedSession->data().peerLoaded(peerFromMTP(mtpPeer))) {
					appendMatchingPeer(p, seen, items);
				}
			}
			for (const auto &mtpPeer : data.vresults().v) {
				if (auto *p = capturedSession->data().peerLoaded(peerFromMTP(mtpPeer))) {
					appendMatchingPeer(p, seen, items);
				}
			}
			QJsonObject out;
			out[u"tab"_q] = QString::fromStdString(tab);
			out[u"query"_q] = query;
			out[u"append"_q] = false;
			out[u"hasMore"_q] = false;
			out[u"nextRate"_q] = 0;
			out[u"nextOffsetPeerId"_q] = u"0"_q;
			out[u"nextOffsetId"_q] = u"0"_q;
			out[u"items"_q] = items;
			PostJsonEvent("global_search_tabbed_results", ToUtf8Json(out));
		}).fail([this, alive, capturedSession, tab, query](const MTP::Error &error) {
			if (!*alive || _session != capturedSession || !_session) return;
			QJsonObject out;
			out[u"tab"_q] = QString::fromStdString(tab);
			out[u"query"_q] = query;
			out[u"append"_q] = false;
			out[u"hasMore"_q] = false;
			out[u"items"_q] = QJsonArray();
			out[u"error"_q] = error.type();
			PostJsonEvent("global_search_tabbed_results", ToUtf8Json(out));
		}).send();
		return;
	}

	MTPInputPeer offsetPeer = MTP_inputPeerEmpty();
	if (offsetPeerIdRaw != 0) {
		if (auto *op = _session->data().peerLoaded(
				PeerId(static_cast<uint64>(offsetPeerIdRaw)));
				PeerInputValid(op)) {
			offsetPeer = op->input();
		}
	}

	const auto onMessagesDone = [this, alive, capturedSession, tab, query, isAppend](
			const MTPmessages_Messages &result) {
		if (!*alive || _session != capturedSession || !_session) return;
		const QVector<MTPMessage> *msgs = nullptr;
		int32_t nextRate = 0;
		bool hasMore = false;
		result.match([&](const MTPDmessages_messages &d) {
			capturedSession->data().processUsers(d.vusers());
			capturedSession->data().processChats(d.vchats());
			msgs = &d.vmessages().v;
		}, [&](const MTPDmessages_messagesSlice &d) {
			capturedSession->data().processUsers(d.vusers());
			capturedSession->data().processChats(d.vchats());
			msgs = &d.vmessages().v;
			nextRate = d.vnext_rate().value_or_empty();
			hasMore = (d.vmessages().v.size() >= 40);
		}, [&](const MTPDmessages_channelMessages &d) {
			capturedSession->data().processUsers(d.vusers());
			capturedSession->data().processChats(d.vchats());
			msgs = &d.vmessages().v;
			hasMore = (d.vmessages().v.size() >= 40);
		}, [](const MTPDmessages_messagesNotModified &) {});

		QJsonArray items;
		PeerId lastPeerId;
		int64_t lastMsgId = 0;
		if (msgs) {
			for (const auto &tlMsg : *msgs) {
				tlMsg.match([&](const MTPDmessage &m) {
					const auto peerId = peerFromMTP(m.vpeer_id());
					const auto fromId = m.vfrom_id()
						? peerFromMTP(*m.vfrom_id())
						: peerId;
					auto *chatPeer = capturedSession->data().peerLoaded(peerId);
					auto *fromPeer = capturedSession->data().peerLoaded(fromId);
					const auto msgId = static_cast<int64_t>(m.vid().v);
					lastPeerId = peerId;
					lastMsgId = msgId;

					QString mediaType;
					if (const auto media = m.vmedia()) {
						mediaType = ExportMediaLabel(*media);
					}
					QJsonObject item;
					item[u"peerId"_q] = QString::number(peerId.value);
					item[u"peerTitle"_q] = chatPeer ? chatPeer->name() : u"Chat"_q;
					item[u"isForum"_q] = chatPeer ? chatPeer->isForum() : false;
					item[u"senderName"_q] = fromPeer ? fromPeer->name() : QString();
					item[u"colorIndex"_q] = chatPeer ? static_cast<int>(chatPeer->colorIndex()) : 0;
					item[u"initials"_q] = chatPeer ? PeerInitials(chatPeer->name()) : u"?"_q;
					item[u"hasAvatar"_q] = chatPeer ? chatPeer->hasUserpic() : false;
					item[u"msgId"_q] = QString::number(msgId);
					item[u"date"_q] = static_cast<qint64>(m.vdate().v);
					item[u"text"_q] = qs(m.vmessage());
					item[u"mediaType"_q] = mediaType;
					items.append(item);
				}, [](const auto &) {});
			}
		}

		QJsonObject out;
		out[u"tab"_q] = QString::fromStdString(tab);
		out[u"query"_q] = query;
		out[u"append"_q] = isAppend;
		out[u"hasMore"_q] = hasMore && lastMsgId > 0;
		out[u"nextRate"_q] = nextRate;
		out[u"nextOffsetPeerId"_q] = QString::number(lastPeerId.value);
		out[u"nextOffsetId"_q] = QString::number(lastMsgId);
		out[u"items"_q] = items;
		PostJsonEvent("global_search_tabbed_results", ToUtf8Json(out));
	};
	const auto onMessagesFail = [this, alive, capturedSession, tab, query, isAppend](
			const MTP::Error &error) {
		if (!*alive || _session != capturedSession || !_session) return;
		QJsonObject out;
		out[u"tab"_q] = QString::fromStdString(tab);
		out[u"query"_q] = query;
		out[u"append"_q] = isAppend;
		out[u"hasMore"_q] = false;
		out[u"items"_q] = QJsonArray();
		out[u"error"_q] = error.type();
		PostJsonEvent("global_search_tabbed_results", ToUtf8Json(out));
	};

	if (tab == "posts") {
		if (query.isEmpty()) {
			QJsonObject empty;
			empty[u"tab"_q] = u"posts"_q;
			empty[u"query"_q] = query;
			empty[u"append"_q] = false;
			empty[u"hasMore"_q] = false;
			empty[u"nextRate"_q] = 0;
			empty[u"nextOffsetPeerId"_q] = u"0"_q;
			empty[u"nextOffsetId"_q] = u"0"_q;
			empty[u"items"_q] = QJsonArray();
			PostJsonEvent("global_search_tabbed_results", ToUtf8Json(empty));
			return;
		}
		using Flag = MTPchannels_SearchPosts::Flag;
		_session->api().request(MTPchannels_SearchPosts(
			MTP_flags(Flag::f_query),
			MTP_string(),
			MTP_string(query),
			MTP_int(offsetRate),
			offsetPeer,
			MTP_int(offsetId),
			MTP_int(40),
			MTP_long(0)
		)).done(onMessagesDone).fail(onMessagesFail).send();
		return;
	}

	_session->api().request(MTPmessages_SearchGlobal(
		MTP_flags(MTPmessages_SearchGlobal::Flags(0)), // Omit f_folder_id to search all chats including archive.
		MTP_int(0),
		MTPInputChannel(),
		MTP_string(query),
		SearchFilterFromTab(tab),
		MTP_int(0),
		MTP_int(0),
		MTP_int(offsetRate),
		offsetPeer,
		MTP_int(offsetId),
		MTP_int(40)
	)).done(onMessagesDone).fail(onMessagesFail).send();
}

void CoreBridgeController::CancelExportChat() {
	_exportCancel = true;
	_exportActive = false;
	_exportGen++;
	_exportTimer.cancel();
	_exportTimer.setCallback(nullptr);
	QJsonObject out;
	out[u"state"_q] = u"cancelled"_q;
	out[u"fetched"_q] = 0;
	out[u"total"_q] = 0;
	out[u"path"_q] = QString();
	PostJsonEvent("chat_export_progress", ToUtf8Json(out));
}

void CoreBridgeController::ExportChat(
		int64_t peerIdRaw,
		const std::string &formatUtf8,
		int32_t limit) {
	if (!_session || peerIdRaw == 0) {
		return;
	}
	auto *peer = _session->data().peerLoaded(
		PeerId(static_cast<uint64>(peerIdRaw)));
	if (!peer) {
		return;
	}
	_exportTimer.cancel();
	_exportTimer.setCallback(nullptr);
	_exportCancel = false;
	_exportActive = true;
	const uint64_t gen = ++_exportGen;

	auto job = std::make_shared<ExportJobState>();
	job->peerId = peer->id;
	job->peerTitle = peer->name();
	job->format = (formatUtf8 == "html") ? u"html"_q : u"json"_q;
	job->limit = std::clamp(limit > 0 ? limit : 500, 1, 20000);

	const auto alive = _aliveToken;
	auto *capturedSession = _session;

	auto stepFn = std::make_shared<std::function<void()>>();
	const auto finish = [this, alive, capturedSession, gen, job](
			const QString &state,
			const QString &path,
			const QString &err) {
		if (!*alive || _session != capturedSession || _exportGen != gen) {
			return;
		}
		_exportActive = false;
		QJsonObject out;
		out[u"peerId"_q] = QString::number(job->peerId.value);
		out[u"state"_q] = state;
		out[u"fetched"_q] = static_cast<int>(job->entries.size());
		out[u"total"_q] = std::max(job->totalEstimate, static_cast<int>(job->entries.size()));
		out[u"path"_q] = path;
		if (!err.isEmpty()) out[u"error"_q] = err;
		PostJsonEvent("chat_export_progress", ToUtf8Json(out));
	};

	*stepFn = [this, alive, capturedSession, gen, job, peer, finish,
			weakStep = std::weak_ptr<std::function<void()>>(stepFn)]() {
		if (!*alive || _session != capturedSession || !_session
				|| _exportGen != gen || _exportCancel) {
			return;
		}
		const auto stepPtr = weakStep.lock();
		if (!stepPtr) {
			return;
		}
		auto *loadedPeer = capturedSession->data().peerLoaded(job->peerId);
		if (!PeerInputValid(loadedPeer)) {
			finish(u"error"_q, QString(), u"INVALID_PEER_INPUT"_q);
			return;
		}
		const int remaining = job->limit - static_cast<int>(job->entries.size());
		if (remaining <= 0) {
			QString outPath, err;
			const bool ok = WriteExportFile(*job, outPath, err);
			finish(ok ? u"done"_q : u"error"_q, ok ? outPath : QString(), err);
			return;
		}
		const int batchSize = std::min(100, remaining);
		capturedSession->api().request(MTPmessages_GetHistory(
			loadedPeer->input(),
			MTP_int(job->offsetId),
			MTP_int(0),
			MTP_int(0),
			MTP_int(batchSize),
			MTP_int(0),
			MTP_int(0),
			MTP_long(0)
		)).done([this, alive, capturedSession, gen, job, stepPtr, finish](
				const MTPmessages_Messages &result) {
			if (!*alive || _session != capturedSession || !_session
					|| _exportGen != gen || _exportCancel) {
				return;
			}
			const QVector<MTPMessage> *msgs = nullptr;
			result.match([&](const MTPDmessages_messages &d) {
				capturedSession->data().processUsers(d.vusers());
				capturedSession->data().processChats(d.vchats());
				msgs = &d.vmessages().v;
				job->totalEstimate = std::min(job->limit, static_cast<int>(d.vmessages().v.size()));
			}, [&](const MTPDmessages_messagesSlice &d) {
				capturedSession->data().processUsers(d.vusers());
				capturedSession->data().processChats(d.vchats());
				msgs = &d.vmessages().v;
				job->totalEstimate = std::min(job->limit, d.vcount().v);
			}, [&](const MTPDmessages_channelMessages &d) {
				capturedSession->data().processUsers(d.vusers());
				capturedSession->data().processChats(d.vchats());
				msgs = &d.vmessages().v;
				job->totalEstimate = std::min(job->limit, d.vcount().v);
			}, [](const MTPDmessages_messagesNotModified &) {});

			int32_t minId = job->offsetId;
			if (msgs) {
				for (const auto &tlMsg : *msgs) {
					tlMsg.match([&](const MTPDmessage &m) {
						const int32_t id = m.vid().v;
						if (minId == 0 || id < minId) {
							minId = id;
						}
						ExportEntry e;
						e.id = id;
						e.date = static_cast<int64_t>(m.vdate().v);
						const auto fromId = m.vfrom_id()
							? peerFromMTP(*m.vfrom_id())
							: job->peerId;
						if (auto *fp = capturedSession->data().peerLoaded(fromId)) {
							e.sender = fp->name();
						} else {
							e.sender = job->peerTitle;
						}
						e.text = qs(m.vmessage());
						if (const auto media = m.vmedia()) {
							e.mediaType = ExportMediaLabel(*media);
						}
						job->entries.push_back(std::move(e));
					}, [&](const MTPDmessageService &ms) {
						const int32_t id = ms.vid().v;
						if (minId == 0 || id < minId) {
							minId = id;
						}
					}, [](const MTPDmessageEmpty &) {});
				}
			}

			QJsonObject prog;
			prog[u"peerId"_q] = QString::number(job->peerId.value);
			prog[u"state"_q] = u"running"_q;
			prog[u"fetched"_q] = static_cast<int>(job->entries.size());
			prog[u"total"_q] = std::max(job->totalEstimate, static_cast<int>(job->entries.size()));
			prog[u"path"_q] = QString();
			PostJsonEvent("chat_export_progress", ToUtf8Json(prog));

			if (!msgs || msgs->isEmpty() || minId == job->offsetId
					|| static_cast<int>(job->entries.size()) >= job->limit) {
				QString outPath, err;
				const bool ok = WriteExportFile(*job, outPath, err);
				finish(ok ? u"done"_q : u"error"_q, ok ? outPath : QString(), err);
				return;
			}
			job->offsetId = minId;
			_exportTimer.setCallback([stepPtr] { (*stepPtr)(); });
			_exportTimer.callOnce(120);
		}).fail([this, alive, capturedSession, gen, stepPtr, finish](const MTP::Error &error) {
			if (!*alive || _session != capturedSession || !_session
					|| _exportGen != gen || _exportCancel) {
				return;
			}
			const int waitSecs = ParseFloodWaitSeconds(error.type());
			if (waitSecs > 0) {
				_exportTimer.setCallback([stepPtr] { (*stepPtr)(); });
				_exportTimer.callOnce(waitSecs * 1000);
				return;
			}
			finish(u"error"_q, QString(), error.type());
		}).send();
	};

	QJsonObject started;
	started[u"peerId"_q] = QString::number(job->peerId.value);
	started[u"state"_q] = u"running"_q;
	started[u"fetched"_q] = 0;
	started[u"total"_q] = job->limit;
	started[u"path"_q] = QString();
	PostJsonEvent("chat_export_progress", ToUtf8Json(started));
	(*stepFn)();
}

// ---------------------------------------------------------------------------
// 5C. Mini Apps / WebApps (native WebKitGTK window)
// ---------------------------------------------------------------------------

void CoreBridgeController::OpenWebApp(
		int64_t botPeerIdRaw,
		int64_t chatPeerIdRaw,
		const std::string &urlUtf8,
		const std::string &startParamUtf8,
		const std::string &themeParamsJsonUtf8) {
	if (!_session || botPeerIdRaw == 0) {
		return;
	}
	auto *botPeer = _session->data().peerLoaded(
		PeerId(static_cast<uint64>(botPeerIdRaw)));
	auto *bot = botPeer ? botPeer->asUser() : nullptr;
	if (!bot || !bot->isBot() || !PeerInputValid(bot)) {
		QJsonObject res;
		res[u"ok"_q] = false;
		res[u"action"_q] = u"open_webapp"_q;
		res[u"error"_q] = u"INVALID_BOT_PEER"_q;
		PostJsonEvent("wave5_action_result", ToUtf8Json(res));
		return;
	}
	auto *chatPeer = chatPeerIdRaw != 0
		? _session->data().peerLoaded(PeerId(static_cast<uint64>(chatPeerIdRaw)))
		: botPeer;
	if (!chatPeer || !PeerInputValid(chatPeer)) {
		QJsonObject res;
		res[u"ok"_q] = false;
		res[u"action"_q] = u"open_webapp"_q;
		res[u"error"_q] = u"INVALID_CHAT_PEER"_q;
		PostJsonEvent("wave5_action_result", ToUtf8Json(res));
		return;
	}
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	const auto title = bot->name().toStdString();
	std::string headerHex, bgHex;
	ExtractThemeHex(themeParamsJsonUtf8, headerHex, bgHex);
	const auto themeBytes = QByteArray::fromStdString(
		themeParamsJsonUtf8.empty() ? "{}" : themeParamsJsonUtf8);
	const auto urlBytes = QByteArray::fromStdString(urlUtf8);
	const auto startParam = QString::fromStdString(startParamUtf8);

	if (chatPeer) {
		using Flag = MTPmessages_RequestWebView::Flag;
		MTPmessages_RequestWebView::Flags flags = Flag::f_theme_params;
		if (!urlBytes.isEmpty()) flags |= Flag::f_url;
		if (!startParam.isEmpty()) flags |= Flag::f_start_param;
		_session->api().request(MTPmessages_RequestWebView(
			MTP_flags(flags),
			chatPeer->input(),
			bot->inputUser(),
			MTP_bytes(urlBytes),
			MTP_string(startParam),
			MTP_dataJSON(MTP_bytes(themeBytes)),
			MTP_string("tdesktop"),
			MTPInputReplyTo(),
			MTP_inputPeerEmpty()
		)).done([this, alive, capturedSession, title, headerHex, bgHex](
				const MTPWebViewResult &result) {
			if (!*alive || _session != capturedSession || !_session) return;
			const auto webUrl = qs(result.data().vurl()).toStdString();
			HostOpenWebAppWindow(title, webUrl, headerHex, bgHex);
		}).fail([this, alive, capturedSession](const MTP::Error &error) {
			if (!*alive || _session != capturedSession || !_session) return;
			QJsonObject res;
			res[u"ok"_q] = false;
			res[u"action"_q] = u"open_webapp"_q;
			res[u"error"_q] = error.type();
			PostJsonEvent("wave5_action_result", ToUtf8Json(res));
		}).send();
	} else {
		using Flag = MTPmessages_RequestSimpleWebView::Flag;
		MTPmessages_RequestSimpleWebView::Flags flags = Flag::f_theme_params;
		if (!urlBytes.isEmpty()) flags |= Flag::f_url;
		if (!startParam.isEmpty()) flags |= Flag::f_start_param;
		_session->api().request(MTPmessages_RequestSimpleWebView(
			MTP_flags(flags),
			bot->inputUser(),
			MTP_bytes(urlBytes),
			MTP_string(startParam),
			MTP_dataJSON(MTP_bytes(themeBytes)),
			MTP_string("tdesktop")
		)).done([this, alive, capturedSession, title, headerHex, bgHex](
				const MTPWebViewResult &result) {
			if (!*alive || _session != capturedSession || !_session) return;
			const auto webUrl = qs(result.data().vurl()).toStdString();
			HostOpenWebAppWindow(title, webUrl, headerHex, bgHex);
		}).fail([this, alive, capturedSession](const MTP::Error &error) {
			if (!*alive || _session != capturedSession || !_session) return;
			QJsonObject res;
			res[u"ok"_q] = false;
			res[u"action"_q] = u"open_webapp"_q;
			res[u"error"_q] = error.type();
			PostJsonEvent("wave5_action_result", ToUtf8Json(res));
		}).send();
	}
}

void CoreBridgeController::OpenMainWebApp(
		int64_t botPeerIdRaw,
		int64_t chatPeerIdRaw,
		const std::string &startParamUtf8,
		const std::string &themeParamsJsonUtf8) {
	if (!_session) {
		return;
	}
	const auto emitError = [](const char *err) {
		QJsonObject res;
		res[u"ok"_q] = false;
		res[u"action"_q] = u"open_main_webapp"_q;
		res[u"error"_q] = QString::fromLatin1(err);
		PostJsonEvent("wave5_action_result", ToUtf8Json(res));
	};
	if (botPeerIdRaw == 0) {
		emitError("INVALID_BOT_PEER");
		return;
	}
	auto *botPeer = _session->data().peerLoaded(
		PeerId(static_cast<uint64>(botPeerIdRaw)));
	auto *bot = botPeer ? botPeer->asUser() : nullptr;
	if (!bot || !bot->isBot() || !PeerInputValid(bot)) {
		emitError("INVALID_BOT_PEER");
		return;
	}
	auto *chatPeer = chatPeerIdRaw != 0
		? _session->data().peerLoaded(PeerId(static_cast<uint64>(chatPeerIdRaw)))
		: botPeer;
	if (!chatPeer || !PeerInputValid(chatPeer)) {
		emitError("INVALID_CHAT_PEER");
		return;
	}
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	const auto title = bot->name().toStdString();
	std::string headerHex, bgHex;
	ExtractThemeHex(themeParamsJsonUtf8, headerHex, bgHex);
	const auto themeBytes = QByteArray::fromStdString(
		themeParamsJsonUtf8.empty() ? "{}" : themeParamsJsonUtf8);
	const auto startParam = QString::fromStdString(startParamUtf8);

	using Flag = MTPmessages_RequestMainWebView::Flag;
	MTPmessages_RequestMainWebView::Flags flags = Flag::f_theme_params;
	if (!startParam.isEmpty()) flags |= Flag::f_start_param;
	_session->api().request(MTPmessages_RequestMainWebView(
		MTP_flags(flags),
		chatPeer->input(),
		bot->inputUser(),
		MTP_string(startParam),
		MTP_dataJSON(MTP_bytes(themeBytes)),
		MTP_string("tdesktop")
	)).done([this, alive, capturedSession, title, headerHex, bgHex](
			const MTPWebViewResult &result) {
		if (!*alive || _session != capturedSession || !_session) return;
		const auto webUrl = qs(result.data().vurl()).toStdString();
		HostOpenWebAppWindow(title, webUrl, headerHex, bgHex);
	}).fail([this, alive, capturedSession](const MTP::Error &error) {
		if (!*alive || _session != capturedSession || !_session) return;
		QJsonObject res;
		res[u"ok"_q] = false;
		res[u"action"_q] = u"open_main_webapp"_q;
		res[u"error"_q] = error.type();
		PostJsonEvent("wave5_action_result", ToUtf8Json(res));
	}).send();
}

// ---------------------------------------------------------------------------
// 5D. TON / Gram Wallet
// ---------------------------------------------------------------------------

void CoreBridgeController::LoadWalletState() {
	if (!_session) {
		return;
	}
	try {
	const bool available = Wallet::Available(_session);
	if (!available) {
		EmitUnavailableWalletState();
		return;
	}

	auto &w = _session->wallet();
	w.ensureLoaded();
	w.refreshState();
	w.tonConnect().ensureLoaded();

	const auto alive = _aliveToken;
	auto *capturedSession = _session;

	const auto emitState = [this, alive, capturedSession]() {
		if (!*alive || _session != capturedSession || !_session) {
			return;
		}
		try {
		auto &wallet = _session->wallet();
		const auto rate = wallet.rates().current();
		const auto custody = wallet.deviceCustodyState();
		const auto caps = wallet.capabilities();
		const auto presence = wallet.presence();
		const auto statusStr = WalletPresenceString(presence);
		const auto reading = wallet.vault().reading();
		const bool hasVaultLock = (reading.state == Wallet::KeyringReading::State::Read)
			&& wallet.vault().hasLiveEntries(reading.keyring)
			&& (reading.keyring.wrap.kind != Wallet::VaultKind::Open);
		const bool vaultUnlocked = !wallet.vault().unusable()
			&& (wallet.vault().unlocked() || wallet.vault().retained() || !hasVaultLock);
		const bool locked = wallet.vault().unusable()
			|| (hasVaultLock && !wallet.vault().unlocked() && !wallet.vault().retained());

		const auto addressRaw = wallet.address().value_or(QString());
		const auto addressFriendly = (!addressRaw.isEmpty()
				&& presence == Wallet::Presence::Ready)
			? wallet.addressFriendly(false)
			: QString();

		QJsonObject out;
		out[u"available"_q] = Wallet::Available(_session);
		out[u"status"_q] = statusStr;
		out[u"presence"_q] = statusStr;
		out[u"custodyMode"_q] = WalletCustodyModeString(custody.mode);
		out[u"signingReady"_q] = wallet.signingReady();
		out[u"ready"_q] = (presence == Wallet::Presence::Ready);
		out[u"locked"_q] = locked;
		out[u"vaultUnlocked"_q] = vaultUnlocked;
		out[u"address"_q] = addressFriendly;
		out[u"addressRaw"_q] = addressRaw;
		out[u"addressFriendly"_q] = addressFriendly;
		out[u"balanceNano"_q] = QString::number(static_cast<qint64>(wallet.balanceNano()));
		out[u"fiatCurrency"_q] = rate.currency;
		out[u"fiatRate"_q] = rate.perGram;
		out[u"backupEnabled"_q] = caps.backupEnabled;
		out[u"canExportPhrase"_q] = caps.canExportPhrase;
		out[u"canEnableBackup"_q] = caps.canEnableBackup;
		out[u"historyHasNext"_q] = wallet.historyHasNext();
		out[u"collectiblesHasNext"_q] = wallet.collectiblesHasNext();

		const auto cardState = wallet.ownCard().shown();
		QJsonArray cardStickers;
		for (const auto &st : cardState.stickers) {
			QJsonObject so;
			so[u"address"_q] = st.address;
			so[u"x"_q] = st.area.geometry.x();
			so[u"y"_q] = st.area.geometry.y();
			so[u"width"_q] = st.area.geometry.width();
			so[u"height"_q] = st.area.geometry.height();
			so[u"rotation"_q] = st.area.rotation;
			so[u"radius"_q] = st.area.radius;
			so[u"giftId"_q] = st.gift
				? QString::number(static_cast<qulonglong>(st.gift->id))
				: u"0"_q;
			if (st.gift) {
				DocumentData *doc = st.gift->document.get();
				RegisterDoc(doc);
				so[u"docId"_q] = QString::number(static_cast<qulonglong>(doc->id));
			}
			cardStickers.append(so);
		}
		QJsonObject ownCard;
		ownCard[u"address"_q] = addressFriendly;
		ownCard[u"balanceNano"_q] = QString::number(static_cast<qint64>(wallet.balanceNano()));
		ownCard[u"background"_q] = cardState.background;
		ownCard[u"backgroundAddress"_q] = cardState.background;
		ownCard[u"stickers"_q] = cardStickers;
		out[u"ownCard"_q] = ownCard;

		QJsonArray transfersArr;
		for (const auto &item : wallet.history()) {
			QJsonObject ho;
			const auto dateVal = static_cast<qint64>(item.date.value_or(0));
			const auto nftNameVal = item.collectibleRecord
				? item.collectibleRecord->name
				: item.collectible;
			ho[u"id"_q] = item.id;
			ho[u"hash"_q] = QString::fromLatin1(item.externalHashNorm.toHex());
			ho[u"date"_q] = dateVal;
			ho[u"timestamp"_q] = dateVal;
			ho[u"amountNano"_q] = QString::number(static_cast<qint64>(item.amountNano));
			ho[u"feeNano"_q] = QString::number(static_cast<qint64>(item.feeNano.value_or(0)));
			ho[u"counterparty"_q] = item.counterparty;
			ho[u"counterpartyName"_q] = item.counterpartyName;
			ho[u"peerAddress"_q] = item.counterparty;
			ho[u"peerName"_q] = item.counterpartyName;
			ho[u"comment"_q] = item.comment;
			ho[u"incoming"_q] = item.incoming;
			ho[u"isIncoming"_q] = item.incoming;
			ho[u"pending"_q] = (item.status == Wallet::TransferItem::Status::Pending);
			ho[u"failed"_q] = (item.status == Wallet::TransferItem::Status::Failure);
			ho[u"isNft"_q] = (item.kind == Wallet::TransferItem::Kind::Collectible);
			ho[u"nftAddress"_q] = item.collectible;
			ho[u"nftName"_q] = nftNameVal;
			ho[u"nftTitle"_q] = nftNameVal;
			ho[u"isGiftMove"_q] = (item.giftMove != Wallet::TransferGiftMove::None);
			transfersArr.append(ho);
		}
		out[u"transfers"_q] = transfersArr;

		QJsonArray collectiblesArr;
		for (const auto &c : wallet.collectibles()) {
			QJsonObject co;
			co[u"address"_q] = c.address;
			QString displayName = c.name;
			if (displayName.isEmpty() && c.gift && c.gift->unique) {
				displayName = Data::UniqueGiftName(*c.gift->unique);
			} else if (displayName.isEmpty()) {
				displayName = c.domain;
			}
			co[u"title"_q] = displayName;
			co[u"collectionTitle"_q] = c.collectionName;
			const auto imgUrl = c.imageSmall
				? QString::fromUtf8(c.imageSmall->url)
				: (c.image ? QString::fromUtf8(c.image->url) : QString());
			co[u"imageUrl"_q] = imgUrl;
			co[u"previewUrl"_q] = imgUrl;
			co[u"slug"_q] = (c.gift && c.gift->unique)
				? c.gift->unique->slug
				: QString();
			co[u"isGift"_q] = (c.kind == Gram::NftKind::TelegramGift || c.gift != nullptr);
			co[u"giftId"_q] = c.gift
				? QString::number(static_cast<qulonglong>(c.gift->id))
				: QString();
			co[u"onSale"_q] = c.onSale;
			DocumentData *doc = c.gift ? c.gift->document.get() : nullptr;
			if (doc) {
				RegisterDoc(doc);
				if (ResolveDocLocalPath(doc).isEmpty() && !doc->loading()) {
					doc->save(
						doc->stickerOrGifOrigin(),
						QString(),
						LoadFromCloudOrLocal,
						true);
				}
				co[u"docId"_q] = QString::number(static_cast<qulonglong>(doc->id));
			} else {
				co[u"docId"_q] = u"0"_q;
			}
			collectiblesArr.append(co);
		}
		out[u"collectibles"_q] = collectiblesArr;

		QJsonArray tcArr;
		for (const auto &[id, s] : wallet.tonConnect().sessions()) {
			QJsonObject to;
			to[u"id"_q] = QString::number(static_cast<qulonglong>(id));
			to[u"appName"_q] = s.manifest ? s.manifest->name : QString();
			to[u"appUrl"_q] = s.manifest ? s.manifest->url : QString();
			to[u"iconUrl"_q] = s.manifest
				? QString::fromUtf8(s.manifest->icon.url())
				: QString();
			to[u"connectedAt"_q] = static_cast<qint64>(s.date);
			to[u"status"_q] = WalletTonConnectStatusString(s.status);
			tcArr.append(to);
		}
		out[u"tonConnectSessions"_q] = tcArr;

		QJsonArray pendingArr;
		for (const auto &p : WalletState().pendingTonConnect) {
			QJsonObject po;
			po[u"id"_q] = p.idString;
			po[u"appName"_q] = p.appName;
			po[u"appUrl"_q] = p.appUrl;
			po[u"kind"_q] = p.kindString;
			po[u"domain"_q] = p.domain;
			po[u"amountNano"_q] = QString::number(static_cast<qint64>(p.amountNano));
			po[u"feeNano"_q] = QString::number(static_cast<qint64>(p.feeNano));
			if (!p.feeError.isEmpty()) {
				po[u"feeError"_q] = p.feeError;
			}
			po[u"emulationActions"_q] = p.emulationActions;
			pendingArr.append(po);
		}
		out[u"pendingTonConnect"_q] = pendingArr;

		PostJsonEvent("wallet_state", ToUtf8Json(out));
		} catch (const std::exception &e) {
			LOG(("Wallet Bridge Error: emitState failed: %1"
				).arg(QString::fromUtf8(e.what())));
			EmitUnavailableWalletState();
		} catch (...) {
			LOG(("Wallet Bridge Error: emitState failed: unknown exception"));
			EmitUnavailableWalletState();
		}
	};

	auto &ws = WalletState();
	if (ws.subscribedWallet != &w) {
		ResetWalletBridgeFor(nullptr);
		ws.subscribedWallet = &w;
		capturedSession->lifetime().add([wPtr = &w] {
			ResetWalletBridgeFor(wPtr);
		});
	}
	if (!ws.walletEventsSubscribed) {
		ws.walletEventsSubscribed = true;
		w.balanceNanoValue() | rpl::skip(1) | rpl::on_next([emitState](int64) {
			emitState();
		}, ws.walletLifetime);
		w.presenceValue() | rpl::skip(1) | rpl::on_next([emitState](Wallet::Presence) {
			emitState();
		}, ws.walletLifetime);
		w.signingReadyValue() | rpl::skip(1) | rpl::on_next([emitState](bool) {
			emitState();
		}, ws.walletLifetime);
		w.capabilitiesValue() | rpl::skip(1) | rpl::on_next([emitState](Wallet::WalletCapabilities) {
			emitState();
		}, ws.walletLifetime);
		w.deviceCustodyStateValue() | rpl::skip(1) | rpl::on_next([emitState](Wallet::DeviceCustodyState) {
			emitState();
		}, ws.walletLifetime);
		w.vault().protectionChanges() | rpl::on_next([emitState] {
			emitState();
		}, ws.walletLifetime);
		w.vault().granted() | rpl::on_next([emitState] {
			emitState();
		}, ws.walletLifetime);
		w.ownCard().shownValue() | rpl::skip(1) | rpl::on_next([emitState](Wallet::OwnCardState) {
			emitState();
		}, ws.walletLifetime);
		w.historyUpdates() | rpl::on_next([emitState] {
			emitState();
		}, ws.walletLifetime);
		w.collectiblesUpdates() | rpl::on_next([emitState] {
			emitState();
		}, ws.walletLifetime);
		w.tonConnect().updates() | rpl::on_next([this, alive, capturedSession, emitState](Wallet::TonConnectSessionId) {
			if (!*alive || _session != capturedSession || !_session) return;
			emitState();
			RefreshPendingTonConnectRequests(capturedSession, alive, emitState);
		}, ws.walletLifetime);
		w.rates().value() | rpl::skip(1) | rpl::on_next([emitState](Wallet::FiatRate) {
			emitState();
		}, ws.walletLifetime);
		capturedSession->data().newItemAdded(
		) | rpl::on_next([this, alive, capturedSession, emitState](not_null<HistoryItem*> item) {
			if (!*alive || _session != capturedSession || !_session) return;
			if (item->history()->peer->id == PeerData::kServiceNotificationsId
					&& item->Get<HistoryServiceTonConnectRequest>()) {
				RefreshPendingTonConnectRequests(capturedSession, alive, emitState);
			}
		}, ws.walletLifetime);
	}

	emitState();
	RefreshPendingTonConnectRequests(capturedSession, alive, emitState);
	} catch (const std::exception &e) {
		LOG(("Wallet Bridge Error: LoadWalletState failed: %1"
			).arg(QString::fromUtf8(e.what())));
		EmitUnavailableWalletState();
	} catch (...) {
		LOG(("Wallet Bridge Error: LoadWalletState failed: unknown exception"));
		EmitUnavailableWalletState();
	}
}

void CoreBridgeController::WalletAction(const std::string &jsonUtf8) {
	if (!_session) {
		return;
	}
	const auto doc = QJsonDocument::fromJson(QByteArray::fromStdString(jsonUtf8));
	const auto o = doc.isObject() ? doc.object() : QJsonObject();
	const auto action = o.value(u"action"_q).toString();
	const auto alive = _aliveToken;
	auto *capturedSession = _session;

	const auto emitResult = [this, alive, capturedSession, action](
			bool ok,
			const QString &error = QString(),
			QJsonObject extra = QJsonObject()) {
		if (!*alive || _session != capturedSession || !_session) return;
		extra[u"ok"_q] = ok;
		extra[u"action"_q] = action;
		if (!error.isEmpty()) {
			extra[u"error"_q] = error;
		}
		PostJsonEvent("wallet_action_result", ToUtf8Json(extra));
	};

	try {
	if (!Wallet::Available(_session) && action != u"wordlist_suggest"_q) {
		emitResult(false, u"WALLET_UNAVAILABLE"_q);
		return;
	}

	auto &w = _session->wallet();
	const auto passcode = o.value(u"passcode"_q).toString();
	const auto cloudPwdStr = o.value(u"cloudPassword"_q).toString();

	const auto parseWords = [&]() {
		std::vector<QString> words;
		const auto arr = o.value(u"words"_q).toArray();
		if (!arr.isEmpty()) {
			for (const auto &v : arr) {
				const auto s = v.toString().trimmed();
				if (!s.isEmpty()) words.push_back(s);
			}
		} else {
			const auto phrase = o.value(u"phrase"_q).toString().trimmed();
			for (const auto &part : phrase.split(QRegularExpression(u"\\s+"_q), Qt::SkipEmptyParts)) {
				words.push_back(part);
			}
		}
		return words;
	};

	if (action == u"refresh"_q) {
		w.ensureLoaded();
		w.refreshState();
		w.refreshHistory();
		w.tonConnect().refreshSessions();
		LoadWalletState();
		emitResult(true);
	} else if (action == u"load_more_history"_q) {
		w.loadMoreHistory();
		emitResult(true);
	} else if (action == u"load_more_collectibles"_q) {
		w.loadMoreCollectibles();
		emitResult(true);
	} else if (action == u"set_currency"_q) {
		const auto cur = (o.contains(u"currency"_q)
			? o.value(u"currency"_q).toString()
			: o.value(u"code"_q).toString()).trimmed();
		if (cur.isEmpty()) {
			emitResult(false, u"INVALID_CURRENCY"_q);
			return;
		}
		w.rates().setCurrency(cur);
		LoadWalletState();
		emitResult(true);
	} else if (action == u"wordlist_suggest"_q) {
		const auto prefix = o.value(u"prefix"_q).toString().trimmed();
		const int limit = std::clamp(o.value(u"limit"_q).toInt(8), 1, 32);
		const auto list = Wallet::WordlistSuggestions(prefix, limit);
		QJsonArray arr;
		for (const auto &word : list) {
			arr.append(word);
		}
		QJsonObject extra;
		extra[u"prefix"_q] = prefix;
		extra[u"suggestions"_q] = arr;
		PostJsonEvent("wallet_wordlist", ToUtf8Json(extra));
		emitResult(true, QString(), extra);
	} else if (action == u"create_new"_q) {
		ResolveCloudPassword(
			_session,
			alive,
			cloudPwdStr,
			[this, alive, capturedSession, emitResult](
					std::optional<Core::CloudPasswordResult> pwd) {
				if (!*alive || _session != capturedSession || !_session) return;
				auto &wallet = _session->wallet();
				if (wallet.presence() == Wallet::Presence::Ready) {
					wallet.replaceWithNew(
						std::move(pwd),
						[this, alive, capturedSession, emitResult](Wallet::CustodyOutcome outcome) {
							if (!*alive || _session != capturedSession || !_session) return;
							const bool writeFailed = (outcome == Wallet::CustodyOutcome::WriteFailed);
							QJsonObject ex;
							ex[u"writeFailed"_q] = writeFailed;
							emitResult(
								outcome == Wallet::CustodyOutcome::Installed,
								writeFailed
									? u"WRITE_FAILED"_q
									: (outcome == Wallet::CustodyOutcome::Cancelled ? u"CANCELLED"_q : QString()),
								ex);
							LoadWalletState();
						},
						[emitResult](const QString &err) { emitResult(false, err); });
				} else if (wallet.presence() == Wallet::Presence::Missing) {
					if (wallet.custodyBusy()) {
						emitResult(false, u"REPLACE_BUSY"_q);
						return;
					}
					using Flag = MTPwallet_replaceWallet::Flag;
					const auto checked = pwd && *pwd;
					capturedSession->api().request(MTPwallet_ReplaceWallet(
						MTP_flags(checked ? Flag::f_password : Flag(0)),
						MTP_inputWalletNew(),
						checked ? pwd->result : MTP_inputCheckPasswordEmpty()
					)).handleFloodErrors().done([this, alive, capturedSession, emitResult](
							const MTPWalletState &state) {
						if (!*alive || _session != capturedSession || !_session) return;
						const auto update = MTP_updateWalletState(state);
						capturedSession->wallet().applyUpdate(update.c_updateWalletState());
						QJsonObject ex;
						ex[u"created"_q] = true;
						ex[u"writeFailed"_q] = false;
						emitResult(true, QString(), ex);
						LoadWalletState();
					}).fail([this, alive, capturedSession, emitResult](
							const MTP::Error &error) {
						if (!*alive || _session != capturedSession || !_session) return;
						emitResult(false, error.type());
					}).send();
				} else {
					emitResult(false, u"WALLET_NOT_READY"_q);
				}
			},
			[emitResult](QString err) { emitResult(false, err); });
	} else if (action == u"import_seed"_q) {
		auto words = parseWords();
		if (words.empty()) {
			emitResult(false, u"EMPTY_PHRASE"_q);
			return;
		}
		ResolveCloudPassword(
			_session,
			alive,
			cloudPwdStr,
			[this, alive, capturedSession, words = std::move(words), passcode, emitResult](
					std::optional<Core::CloudPasswordResult> pwd) mutable {
				if (!*alive || _session != capturedSession || !_session) return;
				Wallet::KeyAuthorization auth{
					.install = MakeHeadlessCustodyInstaller(_session, alive, passcode),
				};
				_session->wallet().replaceWithImported(
					std::move(auth),
					std::move(words),
					std::move(pwd),
					[this, alive, capturedSession, emitResult](Wallet::CustodyOutcome outcome) {
						if (!*alive || _session != capturedSession || !_session) return;
						if (outcome == Wallet::CustodyOutcome::Cancelled) {
							emitResult(false, u"CANCELLED"_q);
							return;
						}
						const bool writeFailed = (outcome == Wallet::CustodyOutcome::WriteFailed);
						QJsonObject ex;
						ex[u"writeFailed"_q] = writeFailed;
						emitResult(
							outcome == Wallet::CustodyOutcome::Installed,
							writeFailed ? u"WRITE_FAILED"_q : QString(),
							ex);
						LoadWalletState();
					},
					[emitResult](const QString &err) { emitResult(false, err); });
			},
			[emitResult](QString err) { emitResult(false, err); });
	} else if (action == u"restore_phrase"_q) {
		auto words = parseWords();
		if (words.empty()) {
			emitResult(false, u"EMPTY_PHRASE"_q);
			return;
		}
		AcquireHeadlessKeyAuth(
			_session,
			alive,
			passcode,
			true,
			[this, alive, capturedSession, words = std::move(words), emitResult](
					Wallet::KeyAuthorization auth) mutable {
				if (!*alive || _session != capturedSession || !_session) return;
				_session->wallet().restoreFromPhrase(
					std::move(auth),
					std::move(words),
					[this, alive, capturedSession, emitResult]() {
						if (!*alive || _session != capturedSession || !_session) return;
						emitResult(true);
						LoadWalletState();
					},
					[emitResult](const QString &err) { emitResult(false, err); });
			},
			[emitResult](QString err) { emitResult(false, err); });
	} else if (action == u"restore_backup"_q) {
		ResolveCloudPassword(
			_session,
			alive,
			cloudPwdStr,
			[this, alive, capturedSession, passcode, emitResult](
					std::optional<Core::CloudPasswordResult> pwd) mutable {
				if (!*alive || _session != capturedSession || !_session) return;
				AcquireHeadlessKeyAuth(
					_session,
					alive,
					passcode,
					true,
					[this, alive, capturedSession, pwd = std::move(pwd), emitResult](
							Wallet::KeyAuthorization auth) mutable {
						if (!*alive || _session != capturedSession || !_session) return;
						_session->wallet().restoreFromBackup(
							std::move(auth),
							std::move(pwd),
							[this, alive, capturedSession, emitResult]() {
								if (!*alive || _session != capturedSession || !_session) return;
								emitResult(true);
								LoadWalletState();
							},
							[emitResult](const QString &err) { emitResult(false, err); });
					},
					[emitResult](QString err) { emitResult(false, err); });
			},
			[emitResult](QString err) { emitResult(false, err); });
	} else if (action == u"reveal_phrase"_q) {
		ResolveCloudPassword(
			_session,
			alive,
			cloudPwdStr,
			[this, alive, capturedSession, passcode, emitResult](
					std::optional<Core::CloudPasswordResult> pwd) mutable {
				if (!*alive || _session != capturedSession || !_session) return;
				AcquireHeadlessKeyAuth(
					_session,
					alive,
					passcode,
					false,
					[this, alive, capturedSession, pwd = std::move(pwd), emitResult](
							Wallet::KeyAuthorization auth) mutable {
						if (!*alive || _session != capturedSession || !_session) return;
						_session->wallet().revealPhrase(
							std::move(auth),
							std::move(pwd),
							[this, alive, capturedSession, emitResult](
									std::vector<QString> words,
									Wallet::CustodyOutcome) {
								if (!*alive || _session != capturedSession || !_session) return;
								QJsonArray arr;
								for (const auto &word : words) arr.append(word);
								QJsonObject ex;
								ex[u"words"_q] = arr;
								PostJsonEvent("wallet_phrase", ToUtf8Json(ex));
								emitResult(true, QString(), ex);
							},
							[emitResult](const QString &err) { emitResult(false, err); });
					},
					[emitResult](QString err) { emitResult(false, err); });
			},
			[emitResult](QString err) { emitResult(false, err); });
	} else if (action == u"enable_backup"_q) {
		AcquireHeadlessKeyAuth(
			_session,
			alive,
			passcode,
			false,
			[this, alive, capturedSession, emitResult](Wallet::KeyAuthorization auth) {
				if (!*alive || _session != capturedSession || !_session) return;
				_session->wallet().enableBackup(
					std::move(auth),
					[this, alive, capturedSession, emitResult]() {
						if (!*alive || _session != capturedSession || !_session) return;
						emitResult(true);
						LoadWalletState();
					},
					[emitResult](const QString &err) { emitResult(false, err); });
			},
			[emitResult](QString err) { emitResult(false, err); });
	} else if (action == u"disable_backup"_q) {
		ResolveCloudPassword(
			_session,
			alive,
			cloudPwdStr,
			[this, alive, capturedSession, emitResult](
					std::optional<Core::CloudPasswordResult> pwd) {
				if (!*alive || _session != capturedSession || !_session) return;
				_session->wallet().disableBackup(
					std::move(pwd),
					[this, alive, capturedSession, emitResult]() {
						if (!*alive || _session != capturedSession || !_session) return;
						emitResult(true);
						LoadWalletState();
					},
					[emitResult](const QString &err) { emitResult(false, err); });
			},
			[emitResult](QString err) { emitResult(false, err); });
	} else if (action == u"unlock_vault"_q) {
		const bool remember = o.value(u"remember"_q).toBool(true);
		auto &vault = w.vault();
		const auto reading = vault.reading();
		if (reading.state == Wallet::KeyringReading::State::Read
				&& reading.keyring.wrap.kind == Wallet::VaultKind::Open) {
			const bool ok = vault.unlockOpen();
			if (ok) vault.setRetention(remember);
			LoadWalletState();
			emitResult(ok, ok ? QString() : u"UNLOCK_FAILED"_q);
			return;
		}
		if (reading.state != Wallet::KeyringReading::State::Read
				|| reading.keyring.wrap.kind != Wallet::VaultKind::Passcode) {
			emitResult(false, u"VAULT_UNAVAILABLE"_q);
			return;
		}
		if (passcode.isEmpty()) {
			emitResult(false, u"PASSCODE_REQUIRED"_q);
			return;
		}
		const auto epoch = vault.clearEpoch();
		Storage::DeriveOnWorker(
			BridgeVaultUnlockJob{
				.wrap = reading.keyring.wrap,
				.passcode = Wallet::SecureBytes(passcode.toUtf8()),
			},
			[this, alive, capturedSession, epoch, remember, emitResult](
					BridgeVaultUnlockJob &&job) {
				if (!*alive || _session != capturedSession || !_session) return;
				auto &v = _session->wallet().vault();
				if (!job.key || !v.current(_session->uniqueId(), epoch)
						|| !v.unlockWith(std::move(*job.key), epoch)) {
					emitResult(false, u"WRONG_PASSCODE"_q);
					return;
				}
				v.setRetention(remember);
				LoadWalletState();
				emitResult(true);
			});
	} else if (action == u"change_passcode"_q) {
		const auto oldPass = o.contains(u"oldPasscode"_q)
			? o.value(u"oldPasscode"_q).toString()
			: (o.contains(u"current"_q)
				? o.value(u"current"_q).toString()
				: o.value(u"currentPasscode"_q).toString());
		const auto newPass = o.contains(u"newPasscode"_q)
			? o.value(u"newPasscode"_q).toString()
			: o.value(u"updated"_q).toString();
		auto &vault = w.vault();
		auto &local = _session->domain().local();
		const auto reading = vault.reading();

		if (local.hasPasscode() && !oldPass.isEmpty() && !newPass.isEmpty()) {
			Wallet::ChangeLocalPasscode(
				WalletState().guard.get(),
				Wallet::SecureBytes(oldPass.toUtf8()),
				newPass.toUtf8(),
				[this, alive, capturedSession, emitResult](Wallet::LocalPasscodeChangeResult res) {
					if (!*alive || _session != capturedSession || !_session) return;
					const bool ok = (res == Wallet::LocalPasscodeChangeResult::Done);
					emitResult(ok, ok ? QString() : u"PASSCODE_CHANGE_FAILED"_q);
					if (ok) LoadWalletState();
				});
			return;
		}
		if (reading.state != Wallet::KeyringReading::State::Read) {
			emitResult(false, u"VAULT_UNAVAILABLE"_q);
			return;
		}
		const auto rotateWithKey = [this, alive, capturedSession, newPass, emitResult](
				Wallet::VaultGrant grant,
				quint32 epoch) {
			if (!*alive || _session != capturedSession || !_session) return;
			auto &v = _session->wallet().vault();
			auto latest = v.reading();
			if (latest.state != Wallet::KeyringReading::State::Read) {
				emitResult(false, u"VAULT_UNAVAILABLE"_q);
				return;
			}
			const auto live = v.liveKeyring(std::move(latest.keyring));
			auto key = v.keyForRead(_session->uniqueId(), epoch);
			if (!live.entries.empty() && !key) {
				emitResult(false, u"VAULT_LOCKED"_q);
				return;
			}
			auto prepared = newPass.isEmpty()
				? Wallet::PrepareVaultOpenWrap()
				: Wallet::PrepareVaultPasscodeWrap(newPass.toUtf8());
			if (!prepared) {
				emitResult(false, u"WRAP_PREPARE_FAILED"_q);
				return;
			}
			const auto rotation = Wallet::RotateDeviceKeyring(
				live,
				key ? std::move(*key) : Wallet::SecureBytes(),
				*prepared);
			if (!rotation || !Wallet::WriteDeviceKeyring(
					_session->domain().local(),
					rotation->keyring)) {
				emitResult(false, u"KEYRING_WRITE_FAILED"_q);
				return;
			}
			v.clear();
			v.notifyProtectionChanged();
			if (newPass.isEmpty()) {
				Wallet::DropUnusedPasscode();
			}
			LoadWalletState();
			emitResult(true);
		};
		if (reading.keyring.wrap.kind == Wallet::VaultKind::Open && !newPass.isEmpty()) {
			const auto epoch = vault.clearEpoch();
			if (!vault.unlockOpen()) {
				emitResult(false, u"VAULT_UNAVAILABLE"_q);
				return;
			}
			rotateWithKey(vault.grant(_session->uniqueId()), epoch);
		} else if (reading.keyring.wrap.kind == Wallet::VaultKind::Passcode && !oldPass.isEmpty()) {
			const auto epoch = vault.clearEpoch();
			Storage::DeriveOnWorker(
				BridgeVaultUnlockJob{
					.wrap = reading.keyring.wrap,
					.passcode = Wallet::SecureBytes(oldPass.toUtf8()),
				},
				[alive, capturedSession, this, epoch, rotateWithKey, emitResult](
						BridgeVaultUnlockJob &&job) {
					if (!*alive || _session != capturedSession || !_session) return;
					auto &v = _session->wallet().vault();
					if (!job.key || !v.current(_session->uniqueId(), epoch)
							|| !v.unlockWith(std::move(*job.key), epoch)) {
						emitResult(false, u"WRONG_PASSCODE"_q);
						return;
					}
					rotateWithKey(v.grant(_session->uniqueId()), epoch);
				});
		} else {
			emitResult(false, u"INVALID_PASSCODE_ARGS"_q);
		}
	} else if (action == u"reset_custody"_q) {
		w.resetCustodyAfterForgottenPasscode(
			[this, alive, capturedSession, emitResult](Wallet::CustodyResetResult res) {
				if (!*alive || _session != capturedSession || !_session) return;
				const bool ok = (res == Wallet::CustodyResetResult::Done);
				emitResult(
					ok,
					ok ? QString()
						: (res == Wallet::CustodyResetResult::Refused
							? u"REFUSED"_q
							: u"FAILED"_q));
				if (ok) LoadWalletState();
			});
	} else if (action == u"send_nft"_q) {
		const auto nftAddr = o.contains(u"address"_q)
			? o.value(u"address"_q).toString()
			: o.value(u"collectible"_q).toString();
		const auto dest = o.value(u"destination"_q).toString().trimmed();
		const auto comment = o.value(u"comment"_q).toString();
		if (nftAddr.isEmpty() || dest.isEmpty()) {
			emitResult(false, u"INVALID_NFT_SEND_ARGS"_q);
			return;
		}
		ResolveWalletDestination(
			w,
			dest,
			[this, alive, capturedSession, nftAddr, comment, passcode, emitResult](
					QString resolvedAddr,
					bool bounce) {
				if (!*alive || _session != capturedSession || !_session) return;
				AcquireHeadlessKeyAuth(
					_session,
					alive,
					passcode,
					false,
					[this, alive, capturedSession, nftAddr, resolvedAddr, bounce, comment, emitResult](
							Wallet::KeyAuthorization auth) {
						if (!*alive || _session != capturedSession || !_session) return;
						auto &wallet = _session->wallet();
						const auto owner = EnsureWalletPreviewOwner(_session, wallet);
						Wallet::SendArgs args;
						args.destination = resolvedAddr;
						args.collectible = nftAddr;
						args.amountNano = Wallet::CollectibleTransferAttachedNanos();
						args.comment = Wallet::SendComment{ .text = comment, .isPublic = true };
						args.bounce = bounce;
						wallet.estimateFee(
							auth,
							owner,
							args,
							[this, alive, capturedSession, auth, emitResult](Wallet::FeeResult res) mutable {
								if (!*alive || _session != capturedSession || !_session) return;
								if (res.error != Wallet::SendError::None || !res.prepared) {
									emitResult(false, WalletSendErrorString(res.error));
									return;
								}
								_session->wallet().send(
									std::move(auth),
									std::move(res.prepared),
									[this, alive, capturedSession, emitResult](Wallet::SendError err) {
										if (!*alive || _session != capturedSession || !_session) return;
										const bool pending = (err == Wallet::SendError::SubmissionUnknown);
										const bool ok = (err == Wallet::SendError::None) || pending;
										QJsonObject ex;
										ex[u"pending"_q] = pending;
										emitResult(ok, WalletSendErrorString(err), ex);
									});
							});
					},
					[emitResult](QString err) { emitResult(false, err); });
			},
			[emitResult](QString err) { emitResult(false, err); });
	} else if (action == u"move_gift_to_telegram"_q) {
		const auto nftAddr = o.contains(u"address"_q)
			? o.value(u"address"_q).toString()
			: o.value(u"collectible"_q).toString();
		auto slug = o.value(u"slug"_q).toString();
		if (slug.isEmpty() && !nftAddr.isEmpty()) {
			const auto canonNft = Wallet::CanonicalAddress(nftAddr);
			if (!canonNft.isEmpty()) {
				for (const auto &c : w.collectibles()) {
					if (!c.address.isEmpty()
							&& Wallet::CanonicalAddress(c.address) == canonNft
							&& c.gift && c.gift->unique) {
						slug = c.gift->unique->slug;
						break;
					}
				}
			}
		}
		if (nftAddr.isEmpty() || slug.isEmpty()) {
			emitResult(false, u"INVALID_GIFT_MOVE_ARGS"_q);
			return;
		}
		Wallet::RequestGiftDeposit(
			_session,
			nftAddr,
			slug,
			[this, alive, capturedSession, passcode, emitResult](Wallet::GiftDeposit deposit) {
				if (!*alive || _session != capturedSession || !_session) return;
				if (deposit.error != Wallet::GiftDepositError::None) {
					emitResult(false, deposit.type.isEmpty() ? u"DEPOSIT_FAILED"_q : deposit.type);
					return;
				}
				AcquireHeadlessKeyAuth(
					_session,
					alive,
					passcode,
					false,
					[this, alive, capturedSession, args = std::move(deposit.args), emitResult](
							Wallet::KeyAuthorization auth) {
						if (!*alive || _session != capturedSession || !_session) return;
						auto &wallet = _session->wallet();
						const auto owner = EnsureWalletPreviewOwner(_session, wallet);
						wallet.estimateFee(
							auth,
							owner,
							args,
							[this, alive, capturedSession, auth, emitResult](Wallet::FeeResult res) mutable {
								if (!*alive || _session != capturedSession || !_session) return;
								if (res.error != Wallet::SendError::None || !res.prepared) {
									emitResult(false, WalletSendErrorString(res.error));
									return;
								}
								_session->wallet().send(
									std::move(auth),
									std::move(res.prepared),
									[this, alive, capturedSession, emitResult](Wallet::SendError err) {
										if (!*alive || _session != capturedSession || !_session) return;
										const bool pending = (err == Wallet::SendError::SubmissionUnknown);
										const bool ok = (err == Wallet::SendError::None) || pending;
										QJsonObject ex;
										ex[u"pending"_q] = pending;
										emitResult(ok, WalletSendErrorString(err), ex);
									});
							});
					},
					[emitResult](QString err) { emitResult(false, err); });
			});
	} else if (action == u"load_staking"_q) {
		w.requestStakingInfo([this, alive, capturedSession, emitResult](std::optional<Wallet::StakingInfo> info) {
			if (!*alive || _session != capturedSession || !_session) return;
			QJsonObject ex;
			ex[u"available"_q] = info.has_value();
			if (info) {
				ex[u"stakedNano"_q] = QString::number(static_cast<qint64>(info->stakedNano));
				ex[u"availableNano"_q] = QString::number(static_cast<qint64>(info->availableNano));
				ex[u"pendingNano"_q] = QString::number(static_cast<qint64>(info->pendingNano));
				ex[u"yearlyNano"_q] = QString::number(static_cast<qint64>(info->yearlyNano));
				ex[u"apr"_q] = info->apr;
				ex[u"roundClosesAt"_q] = static_cast<qint64>(info->roundClosesAt);
				ex[u"halted"_q] = info->halted;
				ex[u"depositsClosed"_q] = info->depositsClosed;
			}
			PostJsonEvent("wallet_staking", ToUtf8Json(ex));
			emitResult(info.has_value(), info ? QString() : u"STAKING_UNAVAILABLE"_q, ex);
		});
	} else if (action == u"stake"_q || action == u"unstake"_q) {
		const auto kind = (action == u"stake"_q)
			? Wallet::StakingKind::Stake
			: Wallet::StakingKind::Unstake;
		const bool all = o.value(u"all"_q).toBool(false);
		const auto parsedAmount = o.contains(u"amountNano"_q)
			? ParseExactInt64(o.value(u"amountNano"_q))
			: std::optional<int64_t>(0);
		if (!all && (!parsedAmount || *parsedAmount <= 0)) {
			emitResult(false, u"INVALID_AMOUNT"_q);
			return;
		}
		const int64_t amountNano = all ? 0 : *parsedAmount;
		auto &ws = WalletState();
		ws.stakingLifetime = w.requestStakingTransfer(
			kind,
			amountNano,
			all,
			[this, alive, capturedSession, passcode, emitResult](Wallet::ServedOperation op) {
				if (!*alive || _session != capturedSession || !_session) return;
				auto &wallet = _session->wallet();
				const auto owner = EnsureWalletPreviewOwner(_session, wallet);
				wallet.estimateServed(
					owner,
					op,
					[this, alive, capturedSession, passcode, emitResult](Wallet::FeeResult res) {
						if (!*alive || _session != capturedSession || !_session) return;
						if (res.error != Wallet::SendError::None || !res.prepared) {
							emitResult(false, WalletSendErrorString(res.error));
							return;
						}
						AcquireHeadlessKeyAuth(
							_session,
							alive,
							passcode,
							false,
							[this, alive, capturedSession, prepared = std::move(res.prepared), emitResult](
									Wallet::KeyAuthorization auth) mutable {
								if (!*alive || _session != capturedSession || !_session) return;
								_session->wallet().sendServed(
									std::move(auth),
									std::move(prepared),
									[this, alive, capturedSession, emitResult](Wallet::ServedResult sr) {
										if (!*alive || _session != capturedSession || !_session) return;
										const bool ok = (sr.outcome == Wallet::ServedOutcome::Accepted
											|| sr.outcome == Wallet::ServedOutcome::Uncertain);
										QJsonObject ex;
										ex[u"gasless"_q] = sr.gasless;
										ex[u"messageHash"_q] = QString::fromLatin1(sr.messageHash.toHex());
										emitResult(ok, sr.errorType, ex);
									});
							},
							[emitResult](QString err) { emitResult(false, err); });
					});
			},
			[emitResult](const MTP::Error &err) { emitResult(false, err.type()); });
	} else if (action == u"request_onramp"_q) {
		auto addr = o.value(u"address"_q).toString();
		if (addr.isEmpty()
				&& w.presence() == Wallet::Presence::Ready
				&& w.address().has_value()
				&& !w.address()->isEmpty()) {
			addr = w.addressFriendly(false);
		}
		auto cur = o.contains(u"currency"_q)
			? o.value(u"currency"_q).toString()
			: o.value(u"baseCurrency"_q).toString();
		if (cur.isEmpty()) cur = w.rates().current().currency;
		w.onramp().requestSessionUrl(addr, cur, [this, alive, capturedSession, emitResult](QString url) {
			if (!*alive || _session != capturedSession || !_session) return;
			QJsonObject ex;
			ex[u"url"_q] = url;
			PostJsonEvent("wallet_onramp_url", ToUtf8Json(ex));
			emitResult(!url.isEmpty(), url.isEmpty() ? u"ONRAMP_UNAVAILABLE"_q : QString(), ex);
		});
	} else if (action == u"save_card"_q) {
		Wallet::OwnCardState desired;
		desired.background = o.contains(u"background"_q)
			? o.value(u"background"_q).toString()
			: o.value(u"backgroundAddress"_q).toString();
		const auto &collectibles = w.collectibles();
		const auto &existingStickers = w.ownCard().shown().stickers;
		int stringIdx = 0;
		for (const auto &v : o.value(u"stickers"_q).toArray()) {
			const auto isMap = v.isObject();
			const auto so = isMap ? v.toObject() : QJsonObject();
			const auto addr = isMap ? so.value(u"address"_q).toString() : v.toString();
			if (addr.isEmpty()) continue;
			const auto canonAddr = Wallet::CanonicalAddress(addr);
			if (canonAddr.isEmpty()) continue;
			std::shared_ptr<const Data::StarGift> foundGift;
			for (const auto &c : collectibles) {
				if (!c.address.isEmpty()
						&& Wallet::CanonicalAddress(c.address) == canonAddr) {
					foundGift = c.gift;
					break;
				}
			}
			if (!foundGift) continue;
			Data::WalletCardSticker st;
			st.address = addr;
			st.gift = std::move(foundGift);
			if (isMap) {
				st.area.geometry = QRectF(
					so.value(u"x"_q).toDouble(),
					so.value(u"y"_q).toDouble(),
					so.value(u"width"_q).toDouble(0.2),
					so.value(u"height"_q).toDouble(0.2));
				st.area.rotation = so.value(u"rotation"_q).toDouble();
				st.area.radius = so.value(u"radius"_q).toDouble();
			} else {
				bool reused = false;
				for (const auto &ex : existingStickers) {
					if (!ex.address.isEmpty()
							&& Wallet::CanonicalAddress(ex.address) == canonAddr) {
						st.area = ex.area;
						reused = true;
						break;
					}
				}
				if (!reused) {
					st.area.geometry = QRectF(
						0.15 + (stringIdx % 3) * 0.25,
						0.20 + (stringIdx / 3) * 0.25,
						0.2,
						0.2);
				}
				++stringIdx;
			}
			desired.stickers.push_back(std::move(st));
		}
		const auto change = w.ownCard().save(std::move(desired));
		const bool ok = (change == Wallet::OwnCardChange::Applied
			|| change == Wallet::OwnCardChange::Unchanged);
		const auto err = (change == Wallet::OwnCardChange::NotReady)
			? u"CARD_NOT_READY"_q
			: (change == Wallet::OwnCardChange::Limit)
			? u"CARD_STICKER_LIMIT"_q
			: (change == Wallet::OwnCardChange::Invalid)
			? u"CARD_INVALID"_q
			: QString();
		emitResult(ok, err);
		if (ok) LoadWalletState();
	} else if (action == u"tonconnect_connect"_q) {
		const auto url = o.contains(u"url"_q)
			? o.value(u"url"_q).toString()
			: o.value(u"link"_q).toString();
		const auto link = Wallet::ParseTonConnectLink(url);
		if (!link || link->kind != Wallet::TonConnectLinkKind::Connect) {
			emitResult(false, u"INVALID_TONCONNECT_LINK"_q);
			return;
		}
		_session->api().request(MTPwallet_TonConnectCreateSession(
			MTP_string(link->clientId),
			MTP_string(link->manifestUrl)
		)).done([this, alive, capturedSession, link = *link, passcode, emitResult](
				const MTPTonConnectSession &sessionRes) {
			if (!*alive || _session != capturedSession || !_session) return;
			auto info = Wallet::TonConnect::Parse(sessionRes);
			const auto sessionId = info.id;
			_session->wallet().tonConnect().applyCreated(sessionRes);
			AcquireHeadlessKeyAuth(
				_session,
				alive,
				passcode,
				false,
				[this, alive, capturedSession, sessionId, link, emitResult](
						Wallet::KeyAuthorization auth) {
					if (!*alive || _session != capturedSession || !_session) return;
					_session->wallet().tonConnect().acquireKeyWith(
						sessionId,
						auth,
						[this, alive, capturedSession, sessionId, link, auth, emitResult](
								Wallet::TonConnectKeyResult kr) {
							if (!*alive || _session != capturedSession || !_session) return;
							if (!kr.key || kr.error != Wallet::TonConnectKeyError::None) {
								emitResult(false, u"TONCONNECT_KEY_FAILED"_q);
								return;
							}
							const auto key = kr.key;
							_session->api().request(MTPwallet_TonConnectRegisterKey(
								MTP_long(sessionId),
								MTP_string(key.clientId)
							)).done([this, alive, capturedSession, sessionId, link, key, auth, emitResult](
									const MTPwallet_TonConnectChallenge &ch) {
								if (!*alive || _session != capturedSession || !_session) return;
								auto &wallet = _session->wallet();
								const auto *sInfo = wallet.tonConnect().session(sessionId);
								const auto domain = (sInfo && sInfo->manifest)
									? Wallet::TonConnectHost(sInfo->manifest->url)
									: Wallet::TonConnectHost(link.manifestUrl);
								const auto addr = wallet.address().value_or(QString());
								wallet.prepareTonConnectEvent(
									auth,
									key,
									{
										.challenge = ch.data().vchallenge().v,
										.eventId = ch.data().vevent_id().v,
										.address = addr,
										.proofDomain = domain,
										.proofPayload = link.proofPayload,
									},
									[this, alive, capturedSession, sessionId, link, emitResult](
											Wallet::TonConnectReply reply) {
										if (!*alive || _session != capturedSession || !_session) return;
										using Flag = MTPwallet_TonConnectSubmitConnectResult::Flag;
										_session->api().request(MTPwallet_TonConnectSubmitConnectResult(
											MTP_flags(link.traceId.isEmpty() ? Flag(0) : Flag::f_trace_id),
											MTP_long(sessionId),
											MTP_bytes(reply.challengeAnswer),
											MTP_bytes(reply.body),
											MTP_string(link.traceId)
										)).done([this, alive, capturedSession, emitResult](const MTPBool &ok) {
											if (!*alive || _session != capturedSession || !_session) return;
											_session->wallet().tonConnect().refreshSessions();
											LoadWalletState();
											emitResult(mtpIsTrue(ok), mtpIsTrue(ok) ? QString() : u"CONNECT_FAILED"_q);
										}).fail([emitResult](const MTP::Error &err) {
											emitResult(false, err.type());
										}).send();
									},
									[emitResult](Wallet::TonConnectKeyError) {
										emitResult(false, u"TONCONNECT_PREPARE_FAILED"_q);
									});
							}).fail([emitResult](const MTP::Error &err) {
								emitResult(false, err.type());
							}).send();
						});
				},
				[emitResult](QString err) { emitResult(false, err); });
		}).fail([emitResult](const MTP::Error &err) {
			emitResult(false, err.type());
		}).send();
	} else if (action == u"tonconnect_disconnect"_q) {
		const auto idVal = o.contains(u"sessionId"_q)
			? o.value(u"sessionId"_q)
			: o.value(u"id"_q);
		Wallet::TonConnectSessionId sid = 0;
		if (idVal.isString()) {
			bool ok = false;
			const auto parsed = idVal.toString().trimmed().toULongLong(&ok);
			if (ok) {
				sid = static_cast<Wallet::TonConnectSessionId>(parsed);
			}
		} else if (const auto parsed = ParseExactInt64(idVal); parsed && *parsed > 0) {
			sid = static_cast<Wallet::TonConnectSessionId>(*parsed);
		}
		if (!sid) {
			emitResult(false, u"INVALID_SESSION_ID"_q);
			return;
		}
		w.tonConnect().closeAnswered(sid);
		LoadWalletState();
		emitResult(true);
	} else if (action == u"tonconnect_approve"_q || action == u"tonconnect_reject"_q) {
		const auto reqIdStr = o.contains(u"id"_q)
			? o.value(u"id"_q).toString()
			: o.value(u"requestId"_q).toString();
		auto &ws = WalletState();
		auto &pending = ws.pendingTonConnect;
		auto it = ranges::find_if(pending, [&](const PendingTonConnectEntry &e) {
			return e.idString == reqIdStr;
		});
		if (it == pending.end()) {
			emitResult(false, u"PENDING_REQUEST_NOT_FOUND"_q);
			return;
		}
		const auto entry = *it;
		if (entry.expires <= base::unixtime::now()) {
			pending.erase(it);
			LoadWalletState();
			emitResult(false, u"REQUEST_EXPIRED"_q);
			return;
		}
		if (ws.tonConnectInFlight.contains(entry.idString)) {
			emitResult(false, u"REQUEST_IN_FLIGHT"_q);
			return;
		}
		ws.tonConnectInFlight.insert(entry.idString);
		const auto finishResult = [this, alive, capturedSession, idStr = entry.idString, emitResult](
				bool ok,
				const QString &error = QString(),
				QJsonObject extra = QJsonObject()) {
			if (!*alive || _session != capturedSession || !_session) return;
			WalletState().tonConnectInFlight.remove(idStr);
			emitResult(ok, error, std::move(extra));
		};
		const bool approve = (action == u"tonconnect_approve"_q);
		AcquireHeadlessKeyAuth(
			_session,
			alive,
			passcode,
			false,
			[this, alive, capturedSession, entry, approve, finishResult](
					Wallet::KeyAuthorization auth) {
				if (!*alive || _session != capturedSession || !_session) return;
				_session->wallet().tonConnect().acquireKeyWith(
					entry.sessionId,
					auth,
					[this, alive, capturedSession, entry, approve, auth, finishResult](
							Wallet::TonConnectKeyResult kr) {
						if (!*alive || _session != capturedSession || !_session) return;
						if (!kr.key || kr.error != Wallet::TonConnectKeyError::None) {
							finishResult(false, u"TONCONNECT_KEY_FAILED"_q);
							return;
						}
						const auto key = kr.key;
						auto &wallet = capturedSession->wallet();

						const auto claimAndSubmit = [this, alive, capturedSession, entry, key, finishResult](
								bool declined,
								QByteArray finalBody,
								Fn<void(Fn<void(const QByteArray &, bool, const QString &)>)> asyncProduceBody = nullptr) {
							if (!*alive || _session != capturedSession || !_session) return;
							capturedSession->api().request(MTPwallet_TonConnectRegisterKey(
								MTP_long(entry.sessionId),
								MTP_string(key.clientId)
							)).done([this, alive, capturedSession, entry, key, declined, finalBody, asyncProduceBody, finishResult](
									const MTPwallet_TonConnectChallenge &ch) {
								if (!*alive || _session != capturedSession || !_session) return;
								capturedSession->wallet().answerTonConnectChallenge(
									key,
									ch.data().vchallenge().v,
									[this, alive, capturedSession, entry, declined, finalBody, asyncProduceBody, finishResult](
											QByteArray answer) {
										if (!*alive || _session != capturedSession || !_session) return;
										using CFlag = MTPwallet_TonConnectClaimRequest::Flag;
										capturedSession->api().request(MTPwallet_TonConnectClaimRequest(
											MTP_flags(CFlag::f_challenge_answer
												| (declined ? CFlag::f_declined : CFlag(0))),
											MTP_long(entry.sessionId),
											MTP_int(entry.msgId.bare),
											MTP_string(entry.request.id),
											MTP_bytes(answer)
										)).done([this, alive, capturedSession, entry, finalBody, asyncProduceBody, finishResult](
												const MTPBool &claimed) {
											if (!*alive || _session != capturedSession || !_session) return;
											if (!mtpIsTrue(claimed)) {
												finishResult(false, u"TONCONNECT_CLAIM_REFUSED"_q);
												return;
											}
											const auto submitBody = [this, alive, capturedSession, entry, finishResult](
													const QByteArray &bodyToSend,
													bool txOk,
													const QString &txError) {
												if (!*alive || _session != capturedSession || !_session) return;
												using SFlag = MTPwallet_TonConnectSubmitResponse::Flag;
												capturedSession->api().request(MTPwallet_TonConnectSubmitResponse(
													MTP_flags(entry.traceId.isEmpty() ? SFlag(0) : SFlag::f_trace_id),
													MTP_long(entry.sessionId),
													MTP_int(entry.msgId.bare),
													MTP_bytes(bodyToSend),
													MTP_string(entry.traceId)
												)).done([this, alive, capturedSession, entry, txOk, txError, finishResult](const MTPBool &ok) {
													if (!*alive || _session != capturedSession || !_session) return;
													const bool sent = mtpIsTrue(ok);
													if (sent) {
														auto &pending = WalletState().pendingTonConnect;
														pending.erase(
															std::remove_if(
																pending.begin(),
																pending.end(),
																[&](const PendingTonConnectEntry &e) {
																	return e.idString == entry.idString;
																}),
															pending.end());
													}
													LoadWalletState();
													if (!txOk) {
														finishResult(false, txError.isEmpty() ? u"SEND_FAILED"_q : txError);
													} else if (!txError.isEmpty()) {
														QJsonObject ex;
														ex[u"pending"_q] = true;
														finishResult(sent, txError, ex);
													} else {
														finishResult(sent, sent ? QString() : u"SUBMIT_FAILED"_q);
													}
												}).fail([finishResult](const MTP::Error &err) {
													finishResult(false, err.type());
												}).send();
											};
											if (asyncProduceBody) {
												asyncProduceBody(submitBody);
											} else {
												submitBody(finalBody, true, QString());
											}
										}).fail([finishResult](const MTP::Error &err) {
											finishResult(false, err.type());
										}).send();
									},
									[finishResult]() { finishResult(false, u"CHALLENGE_FAILED"_q); });
							}).fail([finishResult](const MTP::Error &err) {
								finishResult(false, err.type());
							}).send();
						};

						if (!approve) {
							wallet.encryptTonConnectResponse(
								key,
								entry.request.id,
								{ .error = Wallet::TonConnectError::UserDeclined },
								[claimAndSubmit](QByteArray body) {
									claimAndSubmit(true, std::move(body));
								},
								[finishResult]() { finishResult(false, u"ENCRYPT_FAILED"_q); });
						} else if (entry.request.kind == Wallet::TonConnectRequestKind::SignData
								&& entry.request.signData) {
							wallet.signTonConnectData(
								auth,
								key,
								entry.request.id,
								entry.request.signData,
								entry.domain,
								[claimAndSubmit](Wallet::TonConnectSignature sig) {
									claimAndSubmit(false, std::move(sig.body));
								},
								[finishResult](Wallet::TonConnectKeyError) {
									finishResult(false, u"SIGN_DATA_FAILED"_q);
								});
						} else if (entry.request.kind == Wallet::TonConnectRequestKind::SendTransaction
								&& entry.prepared) {
							const auto preRefusal = wallet.sendRefusal(entry.prepared, auth);
							if (preRefusal != Wallet::SendError::None) {
								finishResult(false, WalletSendErrorString(preRefusal));
								return;
							}
							wallet.encryptTonConnectResponse(
								key,
								entry.request.id,
								{ .error = Wallet::TonConnectError::Unknown },
								[this, alive, capturedSession, entry, key, auth, claimAndSubmit, finishResult](
										QByteArray notSentBody) {
									if (!*alive || _session != capturedSession || !_session) return;
									claimAndSubmit(false, QByteArray(), [this, alive, capturedSession, entry, key, auth, notSentBody, finishResult](
											Fn<void(const QByteArray &, bool, const QString &)> submitBody) {
										if (!*alive || _session != capturedSession || !_session) return;
										const auto refusal = capturedSession->wallet().sendRefusal(entry.prepared, auth);
										if (refusal != Wallet::SendError::None) {
											submitBody(notSentBody, false, WalletSendErrorString(refusal));
											return;
										}
										Wallet::TonConnectSendLink link{
											.operationId = QStringLiteral("tc_%1_%2")
												.arg(entry.sessionId)
												.arg(entry.msgId.bare)
												.toStdString(),
											.handoff = [](const QString &) { return true; },
										};
										capturedSession->wallet().sendTonConnect(
											auth,
											entry.prepared,
											std::move(link),
											[this, alive, capturedSession, entry, key, notSentBody, submitBody, finishResult](
													Wallet::TonConnectSendResult res) {
												if (!*alive || _session != capturedSession || !_session) return;
												const bool submissionUnknownWithBoc =
													(res.error == Wallet::SendError::SubmissionUnknown)
													&& !res.signedBoc.isEmpty();
												if (res.signedBoc.isEmpty()
														|| (res.error != Wallet::SendError::None
															&& !submissionUnknownWithBoc)) {
													submitBody(
														notSentBody,
														false,
														res.error != Wallet::SendError::None
															? WalletSendErrorString(res.error)
															: u"EMPTY_SIGNED_BOC"_q);
													return;
												}
												capturedSession->wallet().encryptTonConnectResponse(
													key,
													entry.request.id,
													{ .signedBoc = res.signedBoc },
													[submitBody, submissionUnknownWithBoc](QByteArray body) {
														submitBody(
															body,
															true,
															submissionUnknownWithBoc
																? WalletSendErrorString(Wallet::SendError::SubmissionUnknown)
																: QString());
													},
													[submitBody, notSentBody, submissionUnknownWithBoc, finishResult]() {
														if (submissionUnknownWithBoc) {
															QJsonObject ex;
															ex[u"pending"_q] = true;
															finishResult(
																false,
																WalletSendErrorString(Wallet::SendError::SubmissionUnknown),
																ex);
															return;
														}
														submitBody(notSentBody, false, u"ENCRYPT_FAILED"_q);
													});
											});
									});
								},
								[finishResult]() { finishResult(false, u"ENCRYPT_FAILED"_q); });
						} else {
							finishResult(false, u"UNSUPPORTED_OR_UNPREPARED_REQUEST"_q);
						}
					});
			},
			[finishResult](QString err) { finishResult(false, err); });
	} else {
		emitResult(false, u"UNKNOWN_ACTION"_q);
	}
	} catch (const std::exception &e) {
		LOG(("Wallet Bridge Error: WalletAction(%1) failed: %2"
			).arg(action, QString::fromUtf8(e.what())));
		emitResult(false, QString::fromUtf8(e.what()));
	} catch (...) {
		LOG(("Wallet Bridge Error: WalletAction(%1) failed: unknown exception"
			).arg(action));
		emitResult(false, u"INTERNAL_ERROR"_q);
	}
}

void CoreBridgeController::WalletEstimateFee(
		const std::string &destination,
		int64_t amountNano,
		const std::string &comment) {
	if (!_session) {
		return;
	}
	const auto destQ = QString::fromStdString(destination).trimmed();
	const auto commentQ = QString::fromStdString(comment);
	const auto emitFee = [destQ, amountNano](
			bool ok,
			int64_t feeNano,
			bool needsUnlock,
			const QString &err) {
		QJsonObject out;
		out[u"ok"_q] = ok;
		out[u"feeNano"_q] = QString::number(static_cast<qint64>(feeNano));
		out[u"needsUnlock"_q] = needsUnlock;
		if (!err.isEmpty()) {
			out[u"error"_q] = err;
		}
		out[u"destination"_q] = destQ;
		out[u"amountNano"_q] = QString::number(static_cast<qint64>(amountNano));
		PostJsonEvent("wallet_fee_estimate", ToUtf8Json(out));
	};

	try {
	if (!Wallet::Available(_session)) {
		emitFee(false, 0, false, u"WalletUnavailable"_q);
		return;
	}
	if (amountNano <= 0) {
		emitFee(false, 0, false, u"AmountTooSmall"_q);
		return;
	}

	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	auto &w = _session->wallet();
	ResolveWalletDestination(
		w,
		destQ,
		[this, alive, capturedSession, destQ, amountNano, commentQ, emitFee](
				QString resolvedAddress,
				bool bounce) {
			if (!*alive || _session != capturedSession || !_session) return;
			auto &wallet = _session->wallet();
			const auto owner = EnsureWalletPreviewOwner(_session, wallet);
			Wallet::KeyAuthorization auth;
			if (Wallet::VaultUnlockSilent(_session)) {
				auth.grant = Wallet::AcquireSilentVaultUnlock(_session);
			}
			Wallet::SendArgs args;
			args.destination = resolvedAddress;
			args.amountNano = amountNano;
			args.comment = Wallet::SendComment{
				.text = commentQ,
				.isPublic = true,
			};
			args.bounce = bounce;
			wallet.estimateFee(
				std::move(auth),
				owner,
				args,
				[this, alive, capturedSession, destQ, amountNano, commentQ, emitFee](
						Wallet::FeeResult res) {
					if (!*alive || _session != capturedSession || !_session) return;
					if (res.error != Wallet::SendError::None || !res.prepared) {
						emitFee(
							false,
							res.feeNano,
							res.error == Wallet::SendError::Locked,
							res.error != Wallet::SendError::None
								? WalletSendErrorString(res.error)
								: u"Failed"_q);
						return;
					}
					auto &ws = WalletState();
					ws.lastPrepared = std::move(res.prepared);
					ws.lastDestination = destQ;
					ws.lastAmountNano = amountNano;
					ws.lastComment = commentQ;
					emitFee(true, res.feeNano, false, QString());
				});
		},
		[this, alive, capturedSession, emitFee](QString err) {
			if (!*alive || _session != capturedSession || !_session) return;
			emitFee(false, 0, false, err);
		});
	} catch (const std::exception &e) {
		LOG(("Wallet Bridge Error: WalletEstimateFee failed: %1"
			).arg(QString::fromUtf8(e.what())));
		emitFee(false, 0, false, QString::fromUtf8(e.what()));
	} catch (...) {
		LOG(("Wallet Bridge Error: WalletEstimateFee failed: unknown exception"));
		emitFee(false, 0, false, u"InternalError"_q);
	}
}

void CoreBridgeController::WalletSend(
		const std::string &destination,
		int64_t amountNano,
		const std::string &comment) {
	if (!_session) {
		return;
	}
	const auto destQ = QString::fromStdString(destination).trimmed();
	const auto commentQ = QString::fromStdString(comment);
	const auto emitSend = [destQ, amountNano](
			bool ok,
			bool pending,
			bool needsUnlock,
			const QString &err) {
		QJsonObject out;
		out[u"ok"_q] = ok;
		out[u"pending"_q] = pending;
		out[u"needsUnlock"_q] = needsUnlock;
		if (!err.isEmpty()) {
			out[u"error"_q] = err;
		}
		out[u"destination"_q] = destQ;
		out[u"amountNano"_q] = QString::number(static_cast<qint64>(amountNano));
		PostJsonEvent("wallet_send_result", ToUtf8Json(out));
	};

	try {
	if (!Wallet::Available(_session)) {
		emitSend(false, false, false, u"WalletUnavailable"_q);
		return;
	}
	if (amountNano <= 0) {
		emitSend(false, false, false, u"AmountTooSmall"_q);
		return;
	}
	if (!Wallet::VaultUnlockSilent(_session)) {
		emitSend(false, false, true, u"VaultLocked"_q);
		return;
	}
	auto grant = Wallet::AcquireSilentVaultUnlock(_session);
	if (!grant) {
		emitSend(false, false, true, u"VaultLocked"_q);
		return;
	}
	Wallet::KeyAuthorization auth{ .grant = std::move(grant) };

	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	auto &w = _session->wallet();

	const auto executeSend = [this, alive, capturedSession, emitSend](
			Wallet::KeyAuthorization sendAuth,
			std::shared_ptr<const Wallet::PreparedSend> prepared) {
		if (!*alive || _session != capturedSession || !_session) return;
		_session->wallet().send(
			std::move(sendAuth),
			std::move(prepared),
			[this, alive, capturedSession, emitSend](Wallet::SendError err) {
				if (!*alive || _session != capturedSession || !_session) return;
				const bool pending = (err == Wallet::SendError::SubmissionUnknown);
				const bool ok = (err == Wallet::SendError::None) || pending;
				emitSend(
					ok,
					pending,
					err == Wallet::SendError::Locked,
					WalletSendErrorString(err));
			});
	};

	auto &ws = WalletState();
	if (ws.lastPrepared
			&& ws.lastDestination == destQ
			&& ws.lastAmountNano == amountNano
			&& ws.lastComment == commentQ
			&& w.sendRefusal(ws.lastPrepared, auth) == Wallet::SendError::None) {
		auto prepared = base::take(ws.lastPrepared);
		executeSend(std::move(auth), std::move(prepared));
		return;
	}

	ResolveWalletDestination(
		w,
		destQ,
		[this, alive, capturedSession, auth = std::move(auth),
				amountNano, commentQ, emitSend, executeSend](
				QString resolvedAddress,
				bool bounce) mutable {
			if (!*alive || _session != capturedSession || !_session) return;
			auto &wallet = _session->wallet();
			const auto owner = EnsureWalletPreviewOwner(_session, wallet);
			Wallet::SendArgs args;
			args.destination = resolvedAddress;
			args.amountNano = amountNano;
			args.comment = Wallet::SendComment{
				.text = commentQ,
				.isPublic = true,
			};
			args.bounce = bounce;
			wallet.estimateFee(
				auth,
				owner,
				args,
				[alive, capturedSession, this, auth = std::move(auth),
						emitSend, executeSend](Wallet::FeeResult res) mutable {
					if (!*alive || _session != capturedSession || !_session) return;
					if (res.error != Wallet::SendError::None || !res.prepared) {
						emitSend(
							false,
							false,
							res.error == Wallet::SendError::Locked,
							res.error != Wallet::SendError::None
								? WalletSendErrorString(res.error)
								: u"Failed"_q);
						return;
					}
					executeSend(std::move(auth), std::move(res.prepared));
				});
		},
		[this, alive, capturedSession, emitSend](QString err) {
			if (!*alive || _session != capturedSession || !_session) return;
			emitSend(false, false, false, err);
		});
	} catch (const std::exception &e) {
		LOG(("Wallet Bridge Error: WalletSend failed: %1"
			).arg(QString::fromUtf8(e.what())));
		emitSend(false, false, false, QString::fromUtf8(e.what()));
	} catch (...) {
		LOG(("Wallet Bridge Error: WalletSend failed: unknown exception"));
		emitSend(false, false, false, u"InternalError"_q);
	}
}

void CoreBridgeController::OpenNativeWallet() {
	if (!_session) {
		return;
	}
	Wallet::ShowWallet(_session);
}

namespace {

QString IvBlockKindString(Iv::RichPage::BlockKind kind) {
	using Kind = Iv::RichPage::BlockKind;
	switch (kind) {
	case Kind::Unsupported: return u"unsupported"_q;
	case Kind::Heading: return u"heading"_q;
	case Kind::Paragraph: return u"paragraph"_q;
	case Kind::Footer: return u"footer"_q;
	case Kind::Thinking: return u"thinking"_q;
	case Kind::AuthorDate: return u"author_date"_q;
	case Kind::Code: return u"code"_q;
	case Kind::Divider: return u"divider"_q;
	case Kind::Anchor: return u"anchor"_q;
	case Kind::ButtonRow: return u"button_row"_q;
	case Kind::List: return u"list"_q;
	case Kind::Quote: return u"quote"_q;
	case Kind::Photo: return u"photo"_q;
	case Kind::Video: return u"video"_q;
	case Kind::Embed: return u"embed"_q;
	case Kind::EmbedPost: return u"embed_post"_q;
	case Kind::GroupedMedia: return u"grouped_media"_q;
	case Kind::Channel: return u"channel"_q;
	case Kind::Audio: return u"audio"_q;
	case Kind::File: return u"file"_q;
	case Kind::Math: return u"math"_q;
	case Kind::Table: return u"table"_q;
	case Kind::Details: return u"details"_q;
	case Kind::RelatedArticles: return u"related_articles"_q;
	case Kind::Map: return u"map"_q;
	}
	return u"unsupported"_q;
}

QJsonArray SerializeRichEntities(const EntitiesInText &entities) {
	QJsonArray arr;
	for (const auto &entity : entities) {
		const auto typeStr = EntityTypeString(entity.type());
		if (typeStr.isEmpty()) {
			continue;
		}
		QJsonObject e;
		e[u"type"_q] = typeStr;
		e[u"offset"_q] = entity.offset();
		e[u"length"_q] = entity.length();
		if (!entity.data().isEmpty()) {
			e[u"data"_q] = entity.data();
		}
		arr.append(e);
	}
	return arr;
}

QJsonObject SerializeIvBlock(
		CoreBridgeController &ctrl,
		const Iv::RichPage::Block &block,
		int depth) {
	QJsonObject obj;
	obj[u"kind"_q] = IvBlockKindString(block.kind);
	if (!block.text.text.text.isEmpty()) {
		obj[u"text"_q] = block.text.text.text;
		const auto ents = SerializeRichEntities(block.text.text.entities);
		if (!ents.isEmpty()) {
			obj[u"entities"_q] = ents;
		}
	}
	if (!block.caption.text.text.isEmpty()) {
		obj[u"caption"_q] = block.caption.text.text;
		const auto capEnts = SerializeRichEntities(block.caption.text.entities);
		if (!capEnts.isEmpty()) {
			obj[u"captionEntities"_q] = capEnts;
		}
	}
	const auto anchor = !block.anchorId.isEmpty()
		? block.anchorId
		: block.text.anchorId;
	if (!anchor.isEmpty()) {
		obj[u"anchor"_q] = anchor;
	}
	if (block.headingLevel > 0) {
		obj[u"headingLevel"_q] = block.headingLevel;
	}
	if (!block.language.isEmpty()) {
		obj[u"language"_q] = block.language;
	}
	if (!block.formula.isEmpty()) {
		obj[u"formula"_q] = block.formula;
	}
	if (!block.url.isEmpty()) {
		obj[u"url"_q] = block.url;
	}
	if (!block.html.isEmpty()) {
		obj[u"html"_q] = QString::fromUtf8(block.html);
	}
	if (!block.author.isEmpty()) {
		obj[u"author"_q] = block.author;
	}
	if (!block.username.isEmpty()) {
		obj[u"username"_q] = block.username;
	}
	if (!block.channelTitle.isEmpty()) {
		obj[u"channelTitle"_q] = block.channelTitle;
	}
	if (!block.audioTitle.isEmpty()) {
		obj[u"audioTitle"_q] = block.audioTitle;
	}
	if (!block.audioPerformer.isEmpty()) {
		obj[u"audioPerformer"_q] = block.audioPerformer;
	}
	if (block.audioDuration > 0) {
		obj[u"audioDuration"_q] = block.audioDuration;
	}
	if (!block.fileName.isEmpty()) {
		obj[u"fileName"_q] = block.fileName;
	}
	if (block.date > 0) {
		obj[u"date"_q] = static_cast<qint64>(block.date);
	}
	if (block.width > 0) {
		obj[u"width"_q] = block.width;
	}
	if (block.height > 0) {
		obj[u"height"_q] = block.height;
	}
	if (block.photo) {
		obj[u"photoId"_q] = QString::number(static_cast<qulonglong>(block.photo->id));
	} else if (block.photoId != 0) {
		obj[u"photoId"_q] = QString::number(static_cast<qulonglong>(block.photoId));
	}
	if (block.document) {
		ctrl.RegisterDoc(block.document);
		obj[u"docId"_q] = QString::number(static_cast<qulonglong>(block.document->id));
	} else if (block.documentId != 0) {
		obj[u"docId"_q] = QString::number(static_cast<qulonglong>(block.documentId));
	}
	if (block.channelId != 0) {
		obj[u"channelId"_q] = QString::number(static_cast<qulonglong>(block.channelId));
	}
	if (block.kind == Iv::RichPage::BlockKind::Details) {
		obj[u"open"_q] = block.open;
	}
	if (block.kind == Iv::RichPage::BlockKind::List) {
		obj[u"ordered"_q] = (block.listKind == Iv::RichPage::ListKind::Ordered);
	}
	if (block.kind == Iv::RichPage::BlockKind::Map) {
		obj[u"latitude"_q] = block.latitude;
		obj[u"longitude"_q] = block.longitude;
		obj[u"zoom"_q] = block.zoom;
	}
	if (block.spoiler) {
		obj[u"spoiler"_q] = true;
	}
	if (block.autoplay) {
		obj[u"autoplay"_q] = true;
	}
	if (block.loop) {
		obj[u"loop"_q] = true;
	}
	if (depth < 16 && !block.blocks.empty()) {
		QJsonArray sub;
		for (const auto &child : block.blocks) {
			sub.append(SerializeIvBlock(ctrl, child, depth + 1));
		}
		obj[u"subBlocks"_q] = sub;
	}
	if (depth < 16 && !block.listItems.empty()) {
		QJsonArray listArr;
		for (const auto &li : block.listItems) {
			QJsonObject lo;
			lo[u"text"_q] = li.text.text.text;
			const auto ents = SerializeRichEntities(li.text.text.entities);
			if (!ents.isEmpty()) {
				lo[u"entities"_q] = ents;
			}
			if (!li.anchorId.isEmpty()) {
				lo[u"anchor"_q] = li.anchorId;
			}
			if (li.number.hasRawText()) {
				lo[u"number"_q] = li.number.rawText();
			}
			if (li.taskState == Iv::RichPage::TaskState::Checked) {
				lo[u"checked"_q] = true;
			} else if (li.taskState == Iv::RichPage::TaskState::Unchecked) {
				lo[u"checked"_q] = false;
			}
			if (!li.blocks.empty()) {
				QJsonArray sub;
				for (const auto &child : li.blocks) {
					sub.append(SerializeIvBlock(ctrl, child, depth + 1));
				}
				lo[u"subBlocks"_q] = sub;
			}
			listArr.append(lo);
		}
		obj[u"listItems"_q] = listArr;
	}
	if (!block.tableRows.empty()) {
		QJsonArray rowsArr;
		for (const auto &row : block.tableRows) {
			QJsonArray cellsArr;
			for (const auto &cell : row.cells) {
				QJsonObject co;
				co[u"text"_q] = cell.text.text.text;
				const auto ents = SerializeRichEntities(cell.text.text.entities);
				if (!ents.isEmpty()) {
					co[u"entities"_q] = ents;
				}
				co[u"header"_q] = cell.header;
				if (cell.colspan != 1) {
					co[u"colspan"_q] = cell.colspan;
				}
				if (cell.rowspan != 1) {
					co[u"rowspan"_q] = cell.rowspan;
				}
				cellsArr.append(co);
			}
			rowsArr.append(cellsArr);
		}
		obj[u"rows"_q] = rowsArr;
	}
	if (!block.mediaItems.empty()) {
		QJsonArray mediaArr;
		for (const auto &mi : block.mediaItems) {
			QJsonObject mo;
			mo[u"kind"_q] = IvBlockKindString(mi.kind);
			if (mi.photo) {
				mo[u"photoId"_q] = QString::number(static_cast<qulonglong>(mi.photo->id));
			} else if (mi.photoId != 0) {
				mo[u"photoId"_q] = QString::number(static_cast<qulonglong>(mi.photoId));
			}
			if (mi.document) {
				ctrl.RegisterDoc(mi.document);
				mo[u"docId"_q] = QString::number(static_cast<qulonglong>(mi.document->id));
			} else if (mi.documentId != 0) {
				mo[u"docId"_q] = QString::number(static_cast<qulonglong>(mi.documentId));
			}
			mo[u"width"_q] = mi.width;
			mo[u"height"_q] = mi.height;
			if (mi.spoiler) mo[u"spoiler"_q] = true;
			if (mi.autoplay) mo[u"autoplay"_q] = true;
			if (mi.loop) mo[u"loop"_q] = true;
			mediaArr.append(mo);
		}
		obj[u"mediaItems"_q] = mediaArr;
	}
	if (!block.relatedArticles.empty()) {
		QJsonArray relArr;
		for (const auto &art : block.relatedArticles) {
			QJsonObject ao;
			ao[u"url"_q] = art.url;
			ao[u"title"_q] = art.title;
			ao[u"description"_q] = art.description;
			ao[u"author"_q] = art.author;
			if (art.publishedDate > 0) {
				ao[u"publishedDate"_q] = static_cast<qint64>(art.publishedDate);
			}
			if (art.photo) {
				ao[u"photoId"_q] = QString::number(static_cast<qulonglong>(art.photo->id));
			} else if (art.photoId != 0) {
				ao[u"photoId"_q] = QString::number(static_cast<qulonglong>(art.photoId));
			}
			relArr.append(ao);
		}
		obj[u"articles"_q] = relArr;
	}
	if (!block.buttons.empty()) {
		QJsonArray btnArr;
		for (const auto &btn : block.buttons) {
			QJsonObject bo;
			bo[u"text"_q] = !btn.text.text.text.isEmpty()
				? btn.text.text.text
				: btn.button.text;
			if (!btn.button.data.isEmpty()) {
				bo[u"data"_q] = QString::fromUtf8(btn.button.data);
			}
			btnArr.append(bo);
		}
		obj[u"buttons"_q] = btnArr;
	}
	return obj;
}

void EmitInstantViewFromRichPage(
		CoreBridgeController &ctrl,
		const QString &url,
		const QString &siteName,
		const QString &title,
		int32_t hash,
		const Iv::RichPage &page) {
	QJsonArray blocks;
	for (const auto &b : page.blocks) {
		blocks.append(SerializeIvBlock(ctrl, b, 0));
	}
	QJsonObject out;
	out[u"ok"_q] = true;
	out[u"url"_q] = page.url.isEmpty() ? url : page.url;
	out[u"siteName"_q] = siteName;
	out[u"title"_q] = title;
	out[u"hash"_q] = static_cast<qint64>(hash);
	out[u"rtl"_q] = page.rtl;
	out[u"views"_q] = page.views;
	out[u"partial"_q] = page.part;
	out[u"blocks"_q] = blocks;
	PostJsonEvent("instant_view", ToUtf8Json(out));
}

QString ExportStepString(Export::ProcessingState::Step step) {
	using Step = Export::ProcessingState::Step;
	switch (step) {
	case Step::Initializing: return u"initializing"_q;
	case Step::DialogsList: return u"dialogs_list"_q;
	case Step::PersonalInfo: return u"personal_info"_q;
	case Step::Userpics: return u"userpics"_q;
	case Step::Stories: return u"stories"_q;
	case Step::ProfileMusic: return u"profile_music"_q;
	case Step::Contacts: return u"contacts"_q;
	case Step::Sessions: return u"sessions"_q;
	case Step::OtherData: return u"other_data"_q;
	case Step::Dialogs: return u"dialogs"_q;
	case Step::Topic: return u"topic"_q;
	}
	return u"initializing"_q;
}

QString ExportEntityString(Export::ProcessingState::EntityType type) {
	using E = Export::ProcessingState::EntityType;
	switch (type) {
	case E::Chat: return u"chat"_q;
	case E::SavedMessages: return u"saved_messages"_q;
	case E::RepliesMessages: return u"replies_messages"_q;
	case E::VerifyCodes: return u"verify_codes"_q;
	case E::Topic: return u"topic"_q;
	case E::Other: return u"other"_q;
	}
	return u"other"_q;
}

void EmitExportControllerState(const Export::State &state) {
	QJsonObject out;
	v::match(state, [&](v::null_t) {
		out[u"state"_q] = u"idle"_q;
	}, [&](const Export::PasswordCheckState &s) {
		out[u"state"_q] = u"password_check"_q;
		out[u"requesting"_q] = s.requesting;
		out[u"hasPassword"_q] = s.hasPassword;
		out[u"checked"_q] = s.checked;
		out[u"hint"_q] = s.hint;
	}, [&](const Export::ProcessingState &s) {
		out[u"state"_q] = u"processing"_q;
		out[u"step"_q] = ExportStepString(s.step);
		out[u"substepsPassed"_q] = s.substepsPassed;
		out[u"substepsNow"_q] = s.substepsNow;
		out[u"substepsTotal"_q] = s.substepsTotal;
		out[u"entityType"_q] = ExportEntityString(s.entityType);
		out[u"entityName"_q] = s.entityName;
		out[u"entityIndex"_q] = s.entityIndex;
		out[u"entityCount"_q] = s.entityCount;
		out[u"itemIndex"_q] = s.itemIndex;
		out[u"itemCount"_q] = s.itemCount;
		out[u"bytesRandomId"_q] = QString::number(
			static_cast<qulonglong>(s.bytesRandomId));
		out[u"bytesName"_q] = s.bytesName;
		out[u"bytesLoaded"_q] = static_cast<qint64>(s.bytesLoaded);
		out[u"bytesCount"_q] = static_cast<qint64>(s.bytesCount);
	}, [&](const Export::ApiErrorState &s) {
		out[u"state"_q] = u"api_error"_q;
		out[u"error"_q] = s.data.type();
	}, [&](const Export::OutputErrorState &s) {
		out[u"state"_q] = u"output_error"_q;
		out[u"path"_q] = s.path;
	}, [&](const Export::CancelledState &) {
		out[u"state"_q] = u"cancelled"_q;
	}, [&](const Export::FinishedState &s) {
		out[u"state"_q] = u"finished"_q;
		out[u"path"_q] = s.path;
		out[u"filesCount"_q] = s.filesCount;
		out[u"bytesCount"_q] = static_cast<qint64>(s.bytesCount);
		out[u"totalBytes"_q] = static_cast<qint64>(s.bytesCount);
	});
	PostJsonEvent("export_progress", ToUtf8Json(out));
}

} // namespace

void CoreBridgeController::LoadInstantView(
		const std::string &urlUtf8,
		int64_t hash) {
	const auto qUrl = QString::fromStdString(urlUtf8).trimmed();
	if (!_session || qUrl.isEmpty()) {
		QJsonObject err;
		err[u"ok"_q] = false;
		err[u"url"_q] = qUrl;
		err[u"error"_q] = u"invalid_url"_q;
		PostJsonEvent("instant_view", ToUtf8Json(err));
		return;
	}
	if (_ivReqId) {
		_session->api().request(base::take(_ivReqId)).cancel();
	}
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	_ivReqId = _session->api().request(MTPmessages_GetWebPage(
		MTP_string(qUrl),
		MTP_int(static_cast<int32>(hash))
	)).done([this, alive, capturedSession, qUrl, hash](
			const MTPmessages_WebPage &result) {
		if (!*alive || _session != capturedSession || !_session) {
			return;
		}
		_ivReqId = 0;
		const auto &data = result.data();
		_session->data().processUsers(data.vusers());
		_session->data().processChats(data.vchats());
		const auto &mtp = data.vwebpage();
		if (mtp.type() == mtpc_webPageNotModified) {
			if (hash != 0) {
				// Re-fetch with hash=0 if the client has no local RichPage cache.
				LoadInstantView(qUrl.toStdString(), 0);
			} else {
				QJsonObject err;
				err[u"ok"_q] = false;
				err[u"url"_q] = qUrl;
				err[u"error"_q] = u"no_instant_view"_q;
				PostJsonEvent("instant_view", ToUtf8Json(err));
			}
			return;
		}
		const auto page = _session->data().processWebpage(mtp);
		std::shared_ptr<const Iv::RichPage> rich;
		QString siteName = page->displayedSiteName();
		QString title = page->title;
		int32_t pageHash = 0;
		if (page->iv && page->iv->richPage()) {
			rich = page->iv->richPage();
			pageHash = page->iv->hash();
			if (!page->iv->name().isEmpty()) {
				siteName = page->iv->name();
			}
		} else if (mtp.type() == mtpc_webPage) {
			const auto &wp = mtp.c_webPage();
			pageHash = wp.vhash().v;
			if (wp.vcached_page()) {
				rich = Iv::ParseRichPage(_session, wp);
			}
		}
		if (!rich) {
			QJsonObject err;
			err[u"ok"_q] = false;
			err[u"url"_q] = qUrl;
			err[u"error"_q] = u"no_instant_view"_q;
			PostJsonEvent("instant_view", ToUtf8Json(err));
			return;
		}
		EmitInstantViewFromRichPage(
			*this,
			qUrl,
			siteName,
			title,
			pageHash,
			*rich);
	}).fail([this, alive, capturedSession, qUrl](const MTP::Error &error) {
		if (!*alive || _session != capturedSession || !_session) {
			return;
		}
		_ivReqId = 0;
		QJsonObject err;
		err[u"ok"_q] = false;
		err[u"url"_q] = qUrl;
		err[u"error"_q] = error.type();
		PostJsonEvent("instant_view", ToUtf8Json(err));
	}).send();
}

void CoreBridgeController::ExportAction(const std::string &jsonUtf8) {
	if (!_session) {
		return;
	}
	const auto doc = QJsonDocument::fromJson(
		QByteArray::fromStdString(jsonUtf8));
	if (!doc.isObject()) {
		return;
	}
	const auto o = doc.object();
	const auto action = o.value(u"action"_q).toString();
	if (action == u"status"_q) {
		if (!_exportController) {
			QJsonObject idle;
			idle[u"state"_q] = u"idle"_q;
			PostJsonEvent("export_progress", ToUtf8Json(idle));
		}
		return;
	}
	if (action == u"reset"_q) {
		_exportLifetime.destroy();
		if (_exportController) {
			_exportController->cancelExportFast();
			_exportController.reset();
		}
		QJsonObject idle;
		idle[u"state"_q] = u"idle"_q;
		PostJsonEvent("export_progress", ToUtf8Json(idle));
		return;
	}
	if (action == u"skip"_q) {
		if (_exportController) {
			uint64 randomId = 0;
			const auto v = o.value(u"bytesRandomId"_q);
			if (v.isString()) {
				randomId = v.toString().toULongLong();
			} else {
				randomId = static_cast<uint64>(v.toInteger());
			}
			_exportController->skipFile(randomId);
		}
		return;
	}
	if (action == u"cancel"_q) {
		if (_exportController) {
			_exportController->cancelExportFast();
		}
		return;
	}
	if (action != u"start"_q) {
		return;
	}

	const bool fullAccount = o.value(u"fullAccount"_q).toBool(false);
	const auto peerIdRaw = o.value(u"peerId"_q).toString().toULongLong();
	auto inputPeer = MTP_inputPeerEmpty();
	if (!fullAccount) {
		if (peerIdRaw != 0) {
			if (auto *peer = _session->data().peerLoaded(PeerId(peerIdRaw));
					PeerInputValid(peer)) {
				inputPeer = peer->input();
			} else {
				QJsonObject err;
				err[u"state"_q] = u"api_error"_q;
				err[u"error"_q] = u"PEER_NOT_FOUND"_q;
				PostJsonEvent("export_progress", ToUtf8Json(err));
				return;
			}
		} else {
			QJsonObject err;
			err[u"state"_q] = u"api_error"_q;
			err[u"error"_q] = u"PEER_NOT_FOUND"_q;
			PostJsonEvent("export_progress", ToUtf8Json(err));
			return;
		}
	}

	Export::Settings settings;
	const auto fmt = o.value(u"format"_q).toString(u"html"_q).toLower();
	if (fmt == u"json"_q) {
		settings.format = Export::Output::Format::Json;
	} else if (fmt == u"both"_q) {
		settings.format = Export::Output::Format::HtmlAndJson;
	} else {
		settings.format = Export::Output::Format::Html;
	}

	const auto path = o.value(u"path"_q).toString().trimmed();
	const auto defaultPath = File::DefaultDownloadPath(_session);
	if (path.isEmpty()) {
		settings.path = defaultPath;
		settings.forceSubPath = true;
	} else {
		settings.path = path;
		settings.forceSubPath = (path == defaultPath);
	}

	const auto typesMask = static_cast<uint32>(o.value(u"typesMask"_q).toInt(0));
	if (typesMask != 0) {
		settings.types = Export::Settings::Types::from_raw(typesMask);
		settings.fullChats = (settings.types
			& (Export::Settings::Type::PersonalChats
				| Export::Settings::Type::BotChats
				| Export::Settings::Type::PrivateGroups
				| Export::Settings::Type::PrivateChannels))
			| Export::Settings::DefaultFullChats();
	} else if (fullAccount) {
		settings.types = Export::Settings::DefaultTypes();
		settings.fullChats = Export::Settings::DefaultFullChats();
	}

	if (o.contains(u"mediaMask"_q)) {
		const auto mediaMask = static_cast<uint32>(
			o.value(u"mediaMask"_q).toInt(0));
		settings.media.types = Export::MediaSettings::Types::from_raw(mediaMask);
	}
	const int limitMb = o.value(u"mediaSizeLimitMb"_q).toInt(8);
	if (limitMb <= 0) {
		settings.media.sizeLimit = int64(4000) * 1024 * 1024;
	} else {
		settings.media.sizeLimit = int64(std::clamp(limitMb, 1, 4000)) * 1024 * 1024;
	}

	settings.singlePeer = inputPeer;
	if (settings.onlySinglePeer()) {
		settings.singlePeerFrom = static_cast<TimeId>(
			std::max<qint64>(0, o.value(u"fromDate"_q).toInteger(0)));
		settings.singlePeerTill = static_cast<TimeId>(
			std::max<qint64>(0, o.value(u"tillDate"_q).toInteger(0)));
	}

	Export::Environment env;
	env.internalLinksDomain = _session->serverConfig().internalLinksDomain;
	env.aboutTelegram = tr::lng_export_about_telegram(tr::now).toUtf8();
	env.aboutContacts = tr::lng_export_about_contacts(tr::now).toUtf8();
	env.aboutFrequent = tr::lng_export_about_frequent(tr::now).toUtf8();
	env.aboutSessions = tr::lng_export_about_sessions(tr::now).toUtf8();
	env.aboutWebSessions = tr::lng_export_about_web_sessions(tr::now).toUtf8();
	env.aboutChats = tr::lng_export_about_chats(tr::now).toUtf8();
	env.aboutLeftChats = tr::lng_export_about_left_chats(tr::now).toUtf8();

	_exportLifetime.destroy();
	if (_exportController) {
		_exportController->cancelExportFast();
		_exportController.reset();
	}
	_exportController = std::make_unique<Export::Controller>(
		QPointer<MTP::Instance>(&_session->account().mtp()),
		inputPeer);
	_exportController->state(
	) | rpl::on_next([](const Export::State &state) {
		EmitExportControllerState(state);
	}, _exportLifetime);
	_exportController->startExport(settings, env);
}

void CoreBridgeController::PasteClipboardRich() {
	FlutterBridge::HostPasteClipboardRich();
}

void CoreBridgeController::PickSavePath(
		int64_t requestId,
		const std::string &suggestedNameUtf8) {
	FlutterBridge::HostPickSavePath(requestId, suggestedNameUtf8);
}

void CoreBridgeController::ReadTextFile(
		int64_t requestId,
		const std::string &pathUtf8) {
	const auto qPath = QString::fromStdString(pathUtf8);
	QJsonObject out;
	out[u"requestId"_q] = static_cast<qint64>(requestId);
	out[u"path"_q] = qPath;
	if (qPath.isEmpty()) {
		out[u"ok"_q] = false;
		out[u"content"_q] = QString();
		out[u"error"_q] = u"Empty path"_q;
		PostJsonEvent("text_file_loaded", ToUtf8Json(out));
		return;
	}
	QFile file(qPath);
	if (!file.open(QIODevice::ReadOnly)) {
		out[u"ok"_q] = false;
		out[u"content"_q] = QString();
		out[u"error"_q] = file.errorString();
		PostJsonEvent("text_file_loaded", ToUtf8Json(out));
		return;
	}
	constexpr qint64 kMaxReadBytes = 2 * 1024 * 1024;
	const auto bytes = file.read(kMaxReadBytes + 1);
	if (bytes.size() > kMaxReadBytes) {
		out[u"ok"_q] = false;
		out[u"content"_q] = QString();
		out[u"error"_q] = u"File exceeds 2 MB limit"_q;
		PostJsonEvent("text_file_loaded", ToUtf8Json(out));
		return;
	}
	out[u"ok"_q] = true;
	out[u"content"_q] = QString::fromUtf8(bytes);
	PostJsonEvent("text_file_loaded", ToUtf8Json(out));
}

void CoreBridgeController::WriteTextFile(
		int64_t requestId,
		const std::string &pathUtf8,
		const std::string &contentUtf8) {
	const auto qPath = QString::fromStdString(pathUtf8);
	QJsonObject out;
	out[u"requestId"_q] = static_cast<qint64>(requestId);
	out[u"path"_q] = qPath;
	if (qPath.isEmpty()) {
		out[u"ok"_q] = false;
		out[u"error"_q] = u"Empty path"_q;
		PostJsonEvent("text_file_saved", ToUtf8Json(out));
		return;
	}
	QFileInfo fi(qPath);
	if (!fi.dir().exists()) {
		fi.dir().mkpath(u"."_q);
	}
	QFile file(qPath);
	if (!file.open(QIODevice::WriteOnly | QIODevice::Truncate)) {
		out[u"ok"_q] = false;
		out[u"error"_q] = file.errorString();
		PostJsonEvent("text_file_saved", ToUtf8Json(out));
		return;
	}
	const auto data = QByteArray::fromStdString(contentUtf8);
	const auto written = file.write(data);
	const bool ok = (written == data.size()) && file.flush();
	out[u"ok"_q] = ok;
	if (!ok) {
		out[u"error"_q] = file.errorString();
	}
	PostJsonEvent("text_file_saved", ToUtf8Json(out));
}

} // namespace FlutterBridge::detail

namespace FlutterBridge {

using detail::TryController;

void DispatchLoadPremiumStars() {
	DispatchOnQtMain([] {
		if (auto *c = TryController()) c->LoadPremiumStars();
	});
}

void DispatchLoadStarGifts(int64_t peerIdRaw) {
	DispatchOnQtMain([peerIdRaw] {
		if (auto *c = TryController()) c->LoadStarGifts(peerIdRaw);
	});
}

void DispatchLoadStarGiftsPaged(
		uint64_t peerIdRaw,
		std::string offsetUtf8,
		int32_t collectionId,
		int32_t sortFlags) {
	DispatchOnQtMain([
			peerIdRaw,
			offsetUtf8 = std::move(offsetUtf8),
			collectionId,
			sortFlags] {
		if (auto *c = TryController()) {
			c->LoadStarGiftsPaged(peerIdRaw, offsetUtf8, collectionId, sortFlags);
		}
	});
}

void DispatchLoadBoosts(int64_t peerIdRaw) {
	DispatchOnQtMain([peerIdRaw] {
		if (auto *c = TryController()) c->LoadBoosts(peerIdRaw);
	});
}

void DispatchApplyBoost(int64_t peerIdRaw, std::string slotsJsonUtf8) {
	DispatchOnQtMain([peerIdRaw, slotsJsonUtf8 = std::move(slotsJsonUtf8)] {
		if (auto *c = TryController()) c->ApplyBoost(peerIdRaw, slotsJsonUtf8);
	});
}

void DispatchGlobalSearchTabbed(
		std::string tabUtf8,
		std::string queryUtf8,
		int32_t offsetRate,
		int64_t offsetPeerIdRaw,
		int64_t offsetId) {
	DispatchOnQtMain([tabUtf8 = std::move(tabUtf8), queryUtf8 = std::move(queryUtf8),
			offsetRate, offsetPeerIdRaw, offsetId] {
		if (auto *c = TryController()) {
			c->GlobalSearchTabbed(tabUtf8, queryUtf8, offsetRate, offsetPeerIdRaw, offsetId);
		}
	});
}

void DispatchExportChat(
		int64_t peerIdRaw,
		std::string formatUtf8,
		int32_t limit) {
	DispatchOnQtMain([peerIdRaw, formatUtf8 = std::move(formatUtf8), limit] {
		if (auto *c = TryController()) c->ExportChat(peerIdRaw, formatUtf8, limit);
	});
}

void DispatchCancelExportChat() {
	DispatchOnQtMain([] {
		if (auto *c = TryController()) c->CancelExportChat();
	});
}

void DispatchOpenWebApp(
		int64_t botPeerIdRaw,
		int64_t chatPeerIdRaw,
		std::string urlUtf8,
		std::string startParamUtf8,
		std::string themeParamsJsonUtf8) {
	DispatchOnQtMain([botPeerIdRaw, chatPeerIdRaw, urlUtf8 = std::move(urlUtf8),
			startParamUtf8 = std::move(startParamUtf8),
			themeParamsJsonUtf8 = std::move(themeParamsJsonUtf8)] {
		if (auto *c = TryController()) {
			c->OpenWebApp(botPeerIdRaw, chatPeerIdRaw, urlUtf8, startParamUtf8, themeParamsJsonUtf8);
		}
	});
}

void DispatchOpenMainWebApp(
		int64_t botPeerIdRaw,
		int64_t chatPeerIdRaw,
		std::string startParamUtf8,
		std::string themeParamsJsonUtf8) {
	DispatchOnQtMain([botPeerIdRaw, chatPeerIdRaw, startParamUtf8 = std::move(startParamUtf8),
			themeParamsJsonUtf8 = std::move(themeParamsJsonUtf8)] {
		if (auto *c = TryController()) {
			c->OpenMainWebApp(botPeerIdRaw, chatPeerIdRaw, startParamUtf8, themeParamsJsonUtf8);
		}
	});
}

void DispatchWalletAction(std::string jsonUtf8) {
	DispatchOnQtMain([jsonUtf8 = std::move(jsonUtf8)] {
		if (auto *c = TryController()) c->WalletAction(jsonUtf8);
	});
}

void DispatchLoadResaleStarGifts(
		uint64_t giftId,
		std::string sortModeUtf8,
		bool starsOnly,
		bool tonOnly,
		std::string offsetUtf8) {
	DispatchOnQtMain([giftId, sortModeUtf8 = std::move(sortModeUtf8),
			starsOnly, tonOnly, offsetUtf8 = std::move(offsetUtf8)] {
		if (auto *c = TryController()) {
			c->LoadResaleStarGifts(giftId, sortModeUtf8, starsOnly, tonOnly, offsetUtf8);
		}
	});
}

void DispatchBuyResaleStarGift(
		std::string slugUtf8,
		int64_t toPeerIdRaw,
		bool payTon,
		std::string messageUtf8,
		bool showName) {
	DispatchOnQtMain([slugUtf8 = std::move(slugUtf8), toPeerIdRaw, payTon,
			messageUtf8 = std::move(messageUtf8), showName] {
		if (auto *c = TryController()) {
			c->BuyResaleStarGift(slugUtf8, toPeerIdRaw, payTon, messageUtf8, showName);
		}
	});
}

void DispatchUpdateStarGiftPrice(
		std::string savedIdUtf8,
		int64_t amount,
		bool isTon) {
	DispatchOnQtMain([savedIdUtf8 = std::move(savedIdUtf8), amount, isTon] {
		if (auto *c = TryController()) {
			c->UpdateStarGiftPrice(savedIdUtf8, amount, isTon);
		}
	});
}

void DispatchLoadStarGiftUpgradePreview(uint64_t giftId) {
	DispatchOnQtMain([giftId] {
		if (auto *c = TryController()) c->LoadStarGiftUpgradePreview(giftId);
	});
}

void DispatchUpgradeStarGift(
		std::string savedIdUtf8,
		bool keepOriginalDetails,
		bool payStars) {
	DispatchOnQtMain([savedIdUtf8 = std::move(savedIdUtf8), keepOriginalDetails, payStars] {
		if (auto *c = TryController()) {
			c->UpgradeStarGift(savedIdUtf8, keepOriginalDetails, payStars);
		}
	});
}

void DispatchTransferStarGift(
		std::string savedIdUtf8,
		int64_t toPeerIdRaw,
		bool payStars) {
	DispatchOnQtMain([savedIdUtf8 = std::move(savedIdUtf8), toPeerIdRaw, payStars] {
		if (auto *c = TryController()) {
			c->TransferStarGift(savedIdUtf8, toPeerIdRaw, payStars);
		}
	});
}

void DispatchStarGiftAuction(std::string jsonUtf8) {
	DispatchOnQtMain([jsonUtf8 = std::move(jsonUtf8)] {
		if (auto *c = TryController()) c->StarGiftAuction(jsonUtf8);
	});
}

void DispatchStarGiftOffer(std::string jsonUtf8) {
	DispatchOnQtMain([jsonUtf8 = std::move(jsonUtf8)] {
		if (auto *c = TryController()) c->StarGiftOffer(jsonUtf8);
	});
}

void DispatchStarGiftCraft(std::string jsonUtf8) {
	DispatchOnQtMain([jsonUtf8 = std::move(jsonUtf8)] {
		if (auto *c = TryController()) c->StarGiftCraft(jsonUtf8);
	});
}

void DispatchStarGiftCollections(std::string jsonUtf8) {
	DispatchOnQtMain([jsonUtf8 = std::move(jsonUtf8)] {
		if (auto *c = TryController()) c->StarGiftCollections(jsonUtf8);
	});
}

void DispatchWearStarGift(uint64_t collectibleId, std::string modeUtf8) {
	DispatchOnQtMain([collectibleId, modeUtf8 = std::move(modeUtf8)] {
		if (auto *c = TryController()) c->WearStarGift(collectibleId, modeUtf8);
	});
}

void DispatchLoadInstantView(std::string urlUtf8, int64_t hash) {
	DispatchOnQtMain([urlUtf8 = std::move(urlUtf8), hash] {
		if (auto *c = TryController()) c->LoadInstantView(urlUtf8, hash);
	});
}

void DispatchExportAction(std::string jsonUtf8) {
	DispatchOnQtMain([jsonUtf8 = std::move(jsonUtf8)] {
		if (auto *c = TryController()) c->ExportAction(jsonUtf8);
	});
}

void DispatchPasteClipboardRich() {
	DispatchOnQtMain([] {
		if (auto *c = TryController()) c->PasteClipboardRich();
	});
}

void DispatchPickSavePath(
		int64_t requestId,
		std::string suggestedNameUtf8) {
	DispatchOnQtMain([requestId, suggestedNameUtf8 = std::move(suggestedNameUtf8)] {
		if (auto *c = TryController()) {
			c->PickSavePath(requestId, suggestedNameUtf8);
		}
	});
}

void DispatchReadTextFile(int64_t requestId, std::string pathUtf8) {
	DispatchOnQtMain([requestId, pathUtf8 = std::move(pathUtf8)] {
		if (auto *c = TryController()) c->ReadTextFile(requestId, pathUtf8);
	});
}

void DispatchWriteTextFile(
		int64_t requestId,
		std::string pathUtf8,
		std::string contentUtf8) {
	DispatchOnQtMain([requestId, pathUtf8 = std::move(pathUtf8),
			contentUtf8 = std::move(contentUtf8)] {
		if (auto *c = TryController()) {
			c->WriteTextFile(requestId, pathUtf8, contentUtf8);
		}
	});
}

void DispatchLoadStarsTransactions(
		std::string filterUtf8,
		std::string offsetUtf8) {
	DispatchOnQtMain([filterUtf8 = std::move(filterUtf8),
			offsetUtf8 = std::move(offsetUtf8)] {
		if (auto *c = TryController()) {
			c->LoadStarsTransactions(filterUtf8, offsetUtf8);
		}
	});
}

void DispatchLoadAffiliatePrograms(
		std::string modeUtf8,
		std::string offsetUtf8) {
	DispatchOnQtMain([modeUtf8 = std::move(modeUtf8),
			offsetUtf8 = std::move(offsetUtf8)] {
		if (auto *c = TryController()) {
			c->LoadAffiliatePrograms(modeUtf8, offsetUtf8);
		}
	});
}

void ResetWalletBridgeState() {
	detail::ResetWalletBridgeStateImpl();
}

} // namespace FlutterBridge
