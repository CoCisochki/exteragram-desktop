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

#include "flutter_bridge/bridge_common.h"

namespace FlutterBridge::detail {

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
	}).fail([this, alive, capturedSession](const MTP::Error &error) {
		if (!*alive || _session != capturedSession) {
			return;
		}
		QJsonObject out;
		out[u"ok"_q] = false;
		out[u"action"_q] = u"load_premium_promo"_q;
		out[u"error"_q] = error.type();
		PostJsonEvent("wave5_action_result", ToUtf8Json(out));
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


} // namespace FlutterBridge::detail
