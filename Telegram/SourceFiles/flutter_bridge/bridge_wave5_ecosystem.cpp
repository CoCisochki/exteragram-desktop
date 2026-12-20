#include "flutter_bridge/bridge_controller.h"

#include "main/main_app_config.h"
#include "wallet/wallet_address.h"
#include "wallet/wallet_collectible_record.h"
#include "wallet/wallet_panel.h"
#include "wallet/wallet_rates.h"
#include "wallet/wallet_session.h"
#include "wallet/wallet_ton_connect.h"
#include "wallet/wallet_unlock.h"

#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QRegularExpression>
#include <QStandardPaths>
#include <QTextStream>

namespace FlutterBridge::detail {

namespace {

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
				if (auto *chatPeer = session->data().peerLoaded(PeerId(peerVal))) {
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

struct WalletBridgeState {
	Wallet::Session *subscribedWallet = nullptr;
	rpl::lifetime walletLifetime;
	rpl::lifetime previewLifetime;
	uint64 previewOwner = 0;
	std::shared_ptr<const Wallet::PreparedSend> lastPrepared;
	QString lastDestination;
	int64_t lastAmountNano = 0;
	QString lastComment;
};

WalletBridgeState &WalletState() {
	static WalletBridgeState state;
	return state;
}

void ResetWalletBridgeFor(Wallet::Session *wallet) {
	auto &ws = WalletState();
	if (wallet && ws.subscribedWallet != wallet) {
		return;
	}
	ws.walletLifetime.destroy();
	ws.previewLifetime.destroy();
	ws.previewOwner = 0;
	ws.lastPrepared.reset();
	ws.lastDestination.clear();
	ws.lastAmountNano = 0;
	ws.lastComment.clear();
	ws.subscribedWallet = nullptr;
}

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

void ResolveWalletDestination(
		Wallet::Session &wallet,
		const QString &destination,
		Fn<void(QString resolvedAddress, bool bounce)> done,
		Fn<void(QString error)> fail) {
	if (destination.isEmpty()) {
		fail(u"InvalidAddress"_q);
		return;
	}
	if (const auto parsed = Wallet::ParseAddress(destination)) {
		if (parsed->testnet) {
			fail(u"TestnetUnsupported"_q);
			return;
		}
		done(parsed->raw, parsed->bounceable);
		return;
	}
	wallet.resolveDnsName(
		destination,
		[done = std::move(done), fail](std::optional<QString> resolved) {
			if (!resolved) {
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

} // namespace

// ---------------------------------------------------------------------------
// 5A. Telegram Premium, Stars, Star Gifts & Boosts
// ---------------------------------------------------------------------------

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

	const auto emitState = [this, alive, capturedSession](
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
		out[u"usdRate"_q] = _session->appConfig().starsWithdrawRate() / 100.0;

		QJsonArray optsArr;
		for (const auto &opt : prem.subscriptionOptions()) {
			QJsonObject o;
			o[u"months"_q] = opt.months;
			o[u"duration"_q] = opt.duration;
			o[u"discount"_q] = opt.discount;
			o[u"costPerMonth"_q] = opt.costPerMonth;
			o[u"costNoDiscount"_q] = opt.costNoDiscount;
			o[u"currency"_q] = opt.currency;
			o[u"total"_q] = opt.total;
			o[u"botUrl"_q] = opt.botUrl;
			optsArr.append(o);
		}
		out[u"options"_q] = optsArr;

		QJsonArray txArr;
		if (historySlice) {
			for (const auto &entry : historySlice->list) {
				QJsonObject t;
				t[u"id"_q] = entry.id;
				t[u"title"_q] = entry.title.isEmpty()
					? (entry.gift ? u"Gift"_q : (entry.stargift ? u"Star Gift"_q : u"Transaction"_q))
					: entry.title;
				t[u"description"_q] = entry.description.text;
				t[u"date"_q] = static_cast<qint64>(entry.date.toSecsSinceEpoch());
				t[u"amount"_q] = static_cast<qint64>(entry.credits.whole());
				t[u"in"_q] = static_cast<bool>(entry.in);
				t[u"refunded"_q] = static_cast<bool>(entry.refunded);
				t[u"pending"_q] = static_cast<bool>(entry.pending);
				t[u"failed"_q] = static_cast<bool>(entry.failed);
				txArr.append(t);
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

	premium.statusTextValue() | rpl::on_next([=](const TextWithEntities &text) {
		if (!*alive || _session != capturedSession) return;
		*latestStatus = text.text;
		emitState(*latestStatus, *hasHistory ? latestHistory.get() : nullptr,
			*hasBalance, *balWhole, *balNano);
	}, _premiumLifetime);

	_creditsStatus = std::make_unique<Api::CreditsStatus>(self);
	_creditsStatus->request({}, [=](Data::CreditsStatusSlice slice) {
		if (!*alive || _session != capturedSession) return;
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
		if (!*alive || _session != capturedSession) return;
		*latestHistory = std::move(slice);
		*hasHistory = true;
		emitState(*latestStatus, latestHistory.get(),
			*hasBalance, *balWhole, *balNano);
	}, 40);
}

void CoreBridgeController::LoadStarGifts(int64_t peerIdRaw) {
	if (!_session) {
		return;
	}
	auto *peer = (peerIdRaw == 0)
		? static_cast<PeerData*>(_session->user())
		: _session->data().peerLoaded(PeerId(static_cast<uint64>(peerIdRaw)));
	const auto peerId = peer
		? peer->id
		: PeerId(static_cast<uint64>(peerIdRaw));
	if (!peer) {
		QJsonObject out;
		out[u"peerId"_q] = QString::number(peerId.value);
		out[u"count"_q] = 0;
		out[u"gifts"_q] = QJsonArray();
		out[u"error"_q] = u"PEER_NOT_FOUND"_q;
		PostJsonEvent("star_gifts", ToUtf8Json(out));
		return;
	}
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	_session->api().request(MTPpayments_GetSavedStarGifts(
		MTP_flags(MTPpayments_GetSavedStarGifts::Flags(0)),
		peer->input(),
		MTP_int(0),
		MTP_string(QString()),
		MTP_int(40)
	)).done([this, alive, capturedSession, peer](
			const MTPpayments_SavedStarGifts &result) {
		if (!*alive || _session != capturedSession || !_session) return;
		const auto &data = result.data();
		capturedSession->data().processUsers(data.vusers());
		capturedSession->data().processChats(data.vchats());

		QJsonArray arr;
		for (const auto &tlGift : data.vgifts().v) {
			const auto parsed = Api::FromTL(peer, tlGift);
			if (!parsed) continue;
			const auto doc = parsed->info.document;
			RegisterDoc(doc);
			if (ResolveDocLocalPath(doc).isEmpty() && !doc->loading()) {
				doc->save(
					doc->stickerOrGifOrigin(),
					QString(),
					LoadFromCloudOrLocal,
					true);
			}
			QJsonObject o;
			o[u"id"_q] = QString::number(static_cast<qulonglong>(parsed->info.id));
			o[u"savedId"_q] = SerializeSavedStarGiftId(*parsed);
			o[u"docId"_q] = QString::number(static_cast<qulonglong>(doc->id));
			o[u"stars"_q] = static_cast<qint64>(parsed->info.stars);
			o[u"convertStars"_q] = static_cast<qint64>(parsed->starsConverted);
			o[u"message"_q] = parsed->message.text;
			o[u"date"_q] = static_cast<qint64>(parsed->date);
			o[u"anonymous"_q] = parsed->anonymous;
			o[u"pinned"_q] = parsed->pinned;
			o[u"upgradable"_q] = parsed->upgradable;
			o[u"canUpgrade"_q] = parsed->upgradable;
			o[u"hidden"_q] = parsed->hidden;
			o[u"refunded"_q] = parsed->refunded;
			o[u"converted"_q] = (parsed->starsConverted > 0);
			o[u"canConvert"_q] = (parsed->starsConverted > 0);
			o[u"saved"_q] = !parsed->hidden;
			o[u"canSave"_q] = parsed->hidden;
			o[u"limitedCount"_q] = parsed->info.limitedCount;
			o[u"limitedLeft"_q] = parsed->info.limitedLeft;
			const bool isUnique = (parsed->info.unique != nullptr);
			o[u"isUnique"_q] = isUnique;
			if (const auto &unique = parsed->info.unique) {
				o[u"title"_q] = unique->title;
				o[u"number"_q] = unique->number;
				o[u"slug"_q] = unique->slug;
				o[u"backdropCenter"_q] = static_cast<qint64>(unique->backdrop.centerColor.rgba());
				o[u"backdropEdge"_q] = static_cast<qint64>(unique->backdrop.edgeColor.rgba());
				o[u"backdropPattern"_q] = static_cast<qint64>(unique->backdrop.patternColor.rgba());
				o[u"backdropText"_q] = static_cast<qint64>(unique->backdrop.textColor.rgba());
			} else if (const auto &bg = parsed->info.background) {
				o[u"title"_q] = u"Star Gift"_q;
				o[u"number"_q] = 0;
				o[u"slug"_q] = QString();
				o[u"backdropCenter"_q] = static_cast<qint64>(bg->center.rgba());
				o[u"backdropEdge"_q] = static_cast<qint64>(bg->edge.rgba());
				o[u"backdropPattern"_q] = static_cast<qint64>(bg->edge.rgba());
				o[u"backdropText"_q] = static_cast<qint64>(bg->text.rgba());
			} else {
				o[u"title"_q] = u"Star Gift"_q;
				o[u"number"_q] = 0;
				o[u"slug"_q] = QString();
				o[u"backdropCenter"_q] = 0;
				o[u"backdropEdge"_q] = 0;
				o[u"backdropPattern"_q] = 0;
				o[u"backdropText"_q] = 0;
			}
			QString fromName = u"Anonymous"_q;
			if (!parsed->anonymous && parsed->fromId) {
				if (auto *fromPeer = capturedSession->data().peerLoaded(parsed->fromId)) {
					fromName = fromPeer->name();
				}
			}
			o[u"fromName"_q] = fromName;
			arr.append(o);
		}
		QJsonObject out;
		out[u"peerId"_q] = QString::number(peer->id.value);
		out[u"count"_q] = data.vcount().v;
		out[u"gifts"_q] = arr;
		PostJsonEvent("star_gifts", ToUtf8Json(out));
	}).fail([this, alive, peerId](const MTP::Error &error) {
		if (!*alive) return;
		QJsonObject out;
		out[u"peerId"_q] = QString::number(peerId.value);
		out[u"count"_q] = 0;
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
		QJsonArray arr;
		result.match([&](const MTPDpayments_starGifts &data) {
			capturedSession->data().processUsers(data.vusers());
			capturedSession->data().processChats(data.vchats());
			for (const auto &tlGift : data.vgifts().v) {
				const auto parsed = Api::FromTL(capturedSession, tlGift);
				if (!parsed) continue;
				DocumentData *doc = parsed->document.get();
				if (doc) {
					RegisterDoc(doc);
					if (ResolveDocLocalPath(doc).isEmpty() && !doc->loading()) {
						doc->save(
							doc->stickerOrGifOrigin(),
							QString(),
							LoadFromCloudOrLocal,
							true);
					}
				}
				QJsonObject o;
				o[u"id"_q] = QString::number(static_cast<qulonglong>(parsed->id));
				o[u"docId"_q] = doc
					? QString::number(static_cast<qulonglong>(doc->id))
					: u"0"_q;
				o[u"stars"_q] = static_cast<qint64>(parsed->stars);
				o[u"convertStars"_q] = static_cast<qint64>(parsed->starsConverted);
				o[u"upgradeStars"_q] = static_cast<qint64>(parsed->starsToUpgrade);
				o[u"limited"_q] = (parsed->limitedCount > 0);
				o[u"soldOut"_q] = static_cast<bool>(parsed->soldOut);
				o[u"birthday"_q] = static_cast<bool>(parsed->birthday);
				o[u"requirePremium"_q] = static_cast<bool>(parsed->requirePremium);
				o[u"availabilityRemains"_q] = parsed->limitedLeft;
				o[u"availabilityTotal"_q] = parsed->limitedCount;
				o[u"title"_q] = parsed->resellTitle;
				arr.append(o);
			}
		}, [](const MTPDpayments_starGiftsNotModified &) {});

		QJsonObject out;
		out[u"gifts"_q] = arr;
		PostJsonEvent("star_gift_catalog", ToUtf8Json(out));
	}).fail([this, alive](const MTP::Error &error) {
		if (!*alive) return;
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
	if (!peer) {
		emitSent(false, u"PEER_NOT_FOUND"_q);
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
		}).fail([alive, emitDone](const MTP::Error &error) {
			if (!*alive) return;
			emitDone(false, error.type());
		}).send();
	}).fail([alive, resolvedPeerId, giftId](const MTP::Error &error) {
		if (!*alive) return;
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
		if (!*alive) return;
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
		_session->api().request(MTPpayments_ConvertStarGift(
			*inputGift
		)).done([alive, capturedSession, emitManaged](const MTPBool &) {
			if (*alive && capturedSession) {
				capturedSession->credits().load(true);
			}
			emitManaged(true);
		}).fail([emitManaged](const MTP::Error &error) {
			emitManaged(false, error.type());
		}).send();
	} else if (action == "pin" || action == "unpin") {
		if (!peer) {
			emitManaged(false, u"PEER_NOT_FOUND"_q);
			return;
		}
		const bool pin = (action == "pin");
		_session->api().request(MTPpayments_GetSavedStarGifts(
			MTP_flags(MTPpayments_GetSavedStarGifts::Flags(0)),
			peer->input(),
			MTP_int(0),
			MTP_string(QString()),
			MTP_int(40)
		)).done([alive, capturedSession, peer, savedIdQ, inputGift = *inputGift, pin, emitManaged](
				const MTPpayments_SavedStarGifts &result) {
			if (!*alive || !capturedSession) return;
			const auto &data = result.data();
			capturedSession->data().processUsers(data.vusers());
			capturedSession->data().processChats(data.vchats());

			QVector<MTPInputSavedStarGift> inputs;
			for (const auto &tlGift : data.vgifts().v) {
				const auto parsed = Api::FromTL(peer, tlGift);
				if (!parsed || !parsed->pinned) continue;
				if (SerializeSavedStarGiftId(*parsed) == savedIdQ) continue;
				inputs.push_back(Api::InputSavedStarGiftId(
					parsed->manageId,
					parsed->info.unique));
			}
			if (pin) {
				const int limit = capturedSession->appConfig().pinnedGiftsLimit();
				if (limit > 0 && inputs.size() >= limit) {
					inputs.resize(limit - 1);
				}
				inputs.push_back(inputGift);
			}
			capturedSession->api().request(MTPpayments_ToggleStarGiftsPinnedToTop(
				peer->input(),
				MTP_vector<MTPInputSavedStarGift>(std::move(inputs))
			)).done([emitManaged](const MTPBool &) {
				emitManaged(true);
			}).fail([emitManaged](const MTP::Error &error) {
				emitManaged(false, error.type());
			}).send();
		}).fail([emitManaged](const MTP::Error &error) {
			emitManaged(false, error.type());
		}).send();
	} else {
		emitManaged(false, u"UNKNOWN_ACTION"_q);
	}
}

void CoreBridgeController::LoadBoosts(int64_t peerIdRaw) {
	if (!_session || peerIdRaw == 0) {
		return;
	}
	auto *peer = _session->data().peerLoaded(
		PeerId(static_cast<uint64>(peerIdRaw)));
	if (!peer || !peer->isChannel()) {
		QJsonObject out;
		out[u"peerId"_q] = QString::number(static_cast<qulonglong>(peerIdRaw));
		out[u"error"_q] = u"Boosts are only available for supergroups and channels."_q;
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

		capturedSession->api().request(MTPpremium_GetMyBoosts(
		)).done([this, alive, capturedSession, peer, level, boosts,
				currentLevelBoosts, nextLevelBoosts, boostUrl, mySlotsCount](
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
				so[u"isHere"_q] = (assignedPeerId == peer->id);
				so[u"isFree"_q] = (!assignedPeerId && cooldown <= now);
				so[u"expires"_q] = static_cast<qint64>(b.vexpires().v);
				so[u"cooldownUntil"_q] = static_cast<qint64>(cooldown);
				slotsArr.append(so);
			}
			QJsonObject out;
			out[u"peerId"_q] = QString::number(peer->id.value);
			out[u"peerTitle"_q] = peer->name();
			out[u"level"_q] = level;
			out[u"boosts"_q] = boosts;
			out[u"currentLevelBoosts"_q] = currentLevelBoosts;
			out[u"nextLevelBoosts"_q] = nextLevelBoosts;
			out[u"myBoostsHere"_q] = mySlotsCount;
			out[u"boostUrl"_q] = boostUrl;
			out[u"slots"_q] = slotsArr;
			PostJsonEvent("boosts_state", ToUtf8Json(out));
		}).fail([this, alive, capturedSession, peer, level, boosts,
				currentLevelBoosts, nextLevelBoosts, boostUrl, mySlotsCount](const MTP::Error &) {
			if (!*alive || _session != capturedSession || !_session) return;
			QJsonObject out;
			out[u"peerId"_q] = QString::number(peer->id.value);
			out[u"peerTitle"_q] = peer->name();
			out[u"level"_q] = level;
			out[u"boosts"_q] = boosts;
			out[u"currentLevelBoosts"_q] = currentLevelBoosts;
			out[u"nextLevelBoosts"_q] = nextLevelBoosts;
			out[u"myBoostsHere"_q] = mySlotsCount;
			out[u"boostUrl"_q] = boostUrl;
			out[u"slots"_q] = QJsonArray();
			PostJsonEvent("boosts_state", ToUtf8Json(out));
		}).send();
	}).fail([this, alive, peerIdRaw](const MTP::Error &error) {
		if (!*alive) return;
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
	if (!peer || !peer->isChannel()) {
		QJsonObject out;
		out[u"peerId"_q] = QString::number(static_cast<qulonglong>(peerIdRaw));
		out[u"error"_q] = u"Boosts are only available for supergroups and channels."_q;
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
	}).fail([this, alive](const MTP::Error &error) {
		if (!*alive) return;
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
	MTPInputPeer offsetPeer = MTP_inputPeerEmpty();
	if (offsetPeerIdRaw != 0) {
		if (auto *op = _session->data().peerLoaded(
				PeerId(static_cast<uint64>(offsetPeerIdRaw)))) {
			offsetPeer = op->input();
		}
	}
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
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
	)).done([this, alive, capturedSession, tab, query, isAppend](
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
	}).fail([this, alive, tab, query, isAppend](const MTP::Error &error) {
		if (!*alive) return;
		QJsonObject out;
		out[u"tab"_q] = QString::fromStdString(tab);
		out[u"query"_q] = query;
		out[u"append"_q] = isAppend;
		out[u"hasMore"_q] = false;
		out[u"items"_q] = QJsonArray();
		out[u"error"_q] = error.type();
		PostJsonEvent("global_search_tabbed_results", ToUtf8Json(out));
	}).send();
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
		const int remaining = job->limit - static_cast<int>(job->entries.size());
		if (remaining <= 0) {
			QString outPath, err;
			const bool ok = WriteExportFile(*job, outPath, err);
			finish(ok ? u"done"_q : u"error"_q, ok ? outPath : QString(), err);
			return;
		}
		const int batchSize = std::min(100, remaining);
		capturedSession->api().request(MTPmessages_GetHistory(
			peer->input(),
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

			int added = 0;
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
						++added;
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

			if (added == 0 || minId == job->offsetId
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
	if (!bot || !bot->isBot()) {
		return;
	}
	auto *chatPeer = chatPeerIdRaw != 0
		? _session->data().peerLoaded(PeerId(static_cast<uint64>(chatPeerIdRaw)))
		: botPeer;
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
		}).fail([this, alive](const MTP::Error &error) {
			if (!*alive) return;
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
		}).fail([this, alive](const MTP::Error &error) {
			if (!*alive) return;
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
	if (!_session || botPeerIdRaw == 0) {
		return;
	}
	auto *botPeer = _session->data().peerLoaded(
		PeerId(static_cast<uint64>(botPeerIdRaw)));
	auto *bot = botPeer ? botPeer->asUser() : nullptr;
	if (!bot || !bot->isBot()) {
		return;
	}
	auto *chatPeer = chatPeerIdRaw != 0
		? _session->data().peerLoaded(PeerId(static_cast<uint64>(chatPeerIdRaw)))
		: botPeer;
	if (!chatPeer) {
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
	}).fail([this, alive](const MTP::Error &error) {
		if (!*alive) return;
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
	const bool available = Wallet::Available(_session);
	if (!available) {
		QJsonObject out;
		out[u"available"_q] = false;
		out[u"presence"_q] = u"unavailable"_q;
		out[u"custodyMode"_q] = u"unknown"_q;
		out[u"signingReady"_q] = false;
		out[u"address"_q] = QString();
		out[u"addressFriendly"_q] = QString();
		out[u"balanceNano"_q] = 0;
		out[u"fiatCurrency"_q] = QString();
		out[u"fiatRate"_q] = 0.0;
		out[u"history"_q] = QJsonArray();
		out[u"collectibles"_q] = QJsonArray();
		out[u"tonConnectSessions"_q] = QJsonArray();
		PostJsonEvent("wallet_state", ToUtf8Json(out));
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
		auto &wallet = _session->wallet();
		const auto rate = wallet.rates().current();
		const auto custody = wallet.deviceCustodyState();

		QJsonObject out;
		out[u"available"_q] = Wallet::Available(_session);
		out[u"presence"_q] = WalletPresenceString(wallet.presence());
		out[u"custodyMode"_q] = WalletCustodyModeString(custody.mode);
		out[u"signingReady"_q] = wallet.signingReady();
		out[u"address"_q] = wallet.address().value_or(QString());
		out[u"addressFriendly"_q] = wallet.addressFriendly(false);
		out[u"balanceNano"_q] = static_cast<qint64>(wallet.balanceNano());
		out[u"fiatCurrency"_q] = rate.currency;
		out[u"fiatRate"_q] = rate.perGram;

		QJsonArray historyArr;
		for (const auto &item : wallet.history()) {
			QJsonObject ho;
			ho[u"id"_q] = item.id;
			ho[u"kind"_q] = WalletTransferKindString(item.kind);
			ho[u"incoming"_q] = item.incoming;
			ho[u"counterparty"_q] = item.counterparty;
			ho[u"counterpartyName"_q] = item.counterpartyName;
			ho[u"amountNano"_q] = static_cast<qint64>(item.amountNano);
			ho[u"feeNano"_q] = static_cast<qint64>(item.feeNano.value_or(0));
			ho[u"comment"_q] = item.comment;
			ho[u"date"_q] = static_cast<qint64>(item.date.value_or(0));
			ho[u"status"_q] = WalletTransferStatusString(item.status);
			historyArr.append(ho);
		}
		out[u"history"_q] = historyArr;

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
			co[u"name"_q] = displayName;
			co[u"collectionName"_q] = c.collectionName;
			co[u"kind"_q] = WalletNftKindString(c.kind);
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
			to[u"name"_q] = s.manifest ? s.manifest->name : QString();
			to[u"url"_q] = s.manifest ? s.manifest->url : QString();
			to[u"date"_q] = static_cast<qint64>(s.date);
			to[u"status"_q] = WalletTonConnectStatusString(s.status);
			tcArr.append(to);
		}
		out[u"tonConnectSessions"_q] = tcArr;

		PostJsonEvent("wallet_state", ToUtf8Json(out));
	};

	auto &ws = WalletState();
	if (ws.subscribedWallet != &w) {
		ResetWalletBridgeFor(nullptr);
		ws.subscribedWallet = &w;
		capturedSession->lifetime().add([wPtr = &w] {
			ResetWalletBridgeFor(wPtr);
		});
		w.balanceNanoValue() | rpl::skip(1) | rpl::on_next([emitState](int64) {
			emitState();
		}, ws.walletLifetime);
		w.presenceValue() | rpl::skip(1) | rpl::on_next([emitState](Wallet::Presence) {
			emitState();
		}, ws.walletLifetime);
		w.signingReadyValue() | rpl::skip(1) | rpl::on_next([emitState](bool) {
			emitState();
		}, ws.walletLifetime);
		w.historyUpdates() | rpl::on_next([emitState] {
			emitState();
		}, ws.walletLifetime);
		w.collectiblesUpdates() | rpl::on_next([emitState] {
			emitState();
		}, ws.walletLifetime);
		w.tonConnect().updates() | rpl::on_next([emitState](Wallet::TonConnectSessionId) {
			emitState();
		}, ws.walletLifetime);
		w.rates().value() | rpl::skip(1) | rpl::on_next([emitState](Wallet::FiatRate) {
			emitState();
		}, ws.walletLifetime);
	}

	emitState();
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
		out[u"feeNano"_q] = static_cast<qint64>(feeNano);
		out[u"needsUnlock"_q] = needsUnlock;
		if (!err.isEmpty()) {
			out[u"error"_q] = err;
		}
		out[u"destination"_q] = destQ;
		out[u"amountNano"_q] = static_cast<qint64>(amountNano);
		PostJsonEvent("wallet_fee_estimate", ToUtf8Json(out));
	};

	if (!Wallet::Available(_session)) {
		emitFee(false, 0, false, u"WalletUnavailable"_q);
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
		[alive, emitFee](QString err) {
			if (!*alive) return;
			emitFee(false, 0, false, err);
		});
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
		out[u"amountNano"_q] = static_cast<qint64>(amountNano);
		PostJsonEvent("wallet_send_result", ToUtf8Json(out));
	};

	if (!Wallet::Available(_session)) {
		emitSend(false, false, false, u"WalletUnavailable"_q);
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
		[alive, emitSend](QString err) {
			if (!*alive) return;
			emitSend(false, false, false, err);
		});
}

void CoreBridgeController::OpenNativeWallet() {
	if (!_session) {
		return;
	}
	Wallet::ShowWallet(_session);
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

} // namespace FlutterBridge
