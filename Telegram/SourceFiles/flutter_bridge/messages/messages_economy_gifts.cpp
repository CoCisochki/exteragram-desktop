#include "flutter_bridge/messages/messages_internal.h"
#include "flutter_bridge/bridge_controller.h"
#include "flutter_bridge/secret_chats/secret_chats_bridge.h"

#include "api/api_editing.h"
#include "api/api_statistics_data_deserialize.h"
#include "base/call_delayed.h"
#include "chat_helpers/stickers_dice_pack.h"
#include "chat_helpers/stickers_gift_box_pack.h"
#include "core/local_url_handlers.h"
#include "data/data_auto_download.h"
#include "data/data_download_manager.h"
#include "data/data_message_reactions.h"
#include "data/data_saved_messages.h"
#include "data/data_statistics.h"
#include "data/data_statistics_chart.h"
#include "data/data_todo_list.h"
#include "history/history_unread_things.h"
#include "main/main_session_settings.h"

#include <QtCore/QFileInfo>
#include <QtCore/QRegularExpression>
#include <QtCore/QUrl>
#include <QtCore/QUrlQuery>
#include <cmath>

namespace FlutterBridge::detail {

namespace {

UserData *ResolveUserForBridge(
		not_null<Main::Session*> session,
		int64_t userIdRaw) {
	if (userIdRaw == 0) {
		return nullptr;
	}
	const auto raw = static_cast<uint64>(userIdRaw);
	if (auto *u = session->data().userLoaded(UserId(raw))) {
		return u;
	}
	if (auto *p = session->data().peerLoaded(PeerId(raw))) {
		return p->asUser();
	}
	return nullptr;
}

QString RevenueLineHexColor(const Data::StatisticalChart::Line &line) {
	if (line.color.isValid()) {
		return line.color.name(QColor::HexRgb);
	}
	if (line.colorKey == u"BLUE"_q) return u"#4CA4F5"_q;
	if (line.colorKey == u"GREEN"_q) return u"#66C97E"_q;
	if (line.colorKey == u"RED"_q) return u"#E06C75"_q;
	if (line.colorKey == u"GOLDEN"_q) return u"#E5C07B"_q;
	if (line.colorKey == u"LIGHTBLUE"_q) return u"#56B6C2"_q;
	if (line.colorKey == u"LIGHTGREEN"_q) return u"#98C379"_q;
	if (line.colorKey == u"ORANGE"_q) return u"#F0934D"_q;
	if (line.colorKey == u"INDIGO"_q) return u"#6C7BFF"_q;
	if (line.colorKey == u"PURPLE"_q) return u"#B388EB"_q;
	if (line.colorKey == u"CYAN"_q) return u"#4ECDC4"_q;
	return QString();
}

QJsonObject SerializeRevenueGraph(
		const Data::StatisticalGraph &g,
		const QString &id,
		const QString &title) {
	QJsonObject o;
	o[u"id"_q] = id;
	o[u"title"_q] = title;
	o[u"type"_q] = u"line"_q;
	o[u"isPercentage"_q] = g.chart.hasPercentages;
	o[u"isStacked"_q] = false;
	o[u"hasZoom"_q] = !g.zoomToken.isEmpty();
	if (!g.error.isEmpty()) {
		o[u"error"_q] = g.error;
	}
	if (!g.zoomToken.isEmpty()) {
		o[u"token"_q] = g.zoomToken;
	}
	QJsonArray xArr;
	for (const auto xVal : g.chart.x) {
		xArr.append(static_cast<qint64>(xVal));
	}
	o[u"xTimestamps"_q] = xArr;
	QJsonArray seriesArr;
	for (const auto &line : g.chart.lines) {
		QJsonObject so;
		so[u"id"_q] = line.idString;
		so[u"name"_q] = line.name;
		const auto colorHex = RevenueLineHexColor(line);
		if (!colorHex.isEmpty()) {
			so[u"color"_q] = colorHex;
		}
		QJsonArray valArr;
		for (const auto yVal : line.y) {
			valArr.append(static_cast<double>(yVal));
		}
		so[u"values"_q] = valArr;
		seriesArr.append(so);
	}
	o[u"series"_q] = seriesArr;
	return o;
}

qint64 StarsAmountToInt64(const MTPStarsAmount &tl) {
	return tl.match([](const MTPDstarsAmount &d) -> qint64 {
		return static_cast<qint64>(d.vamount().v);
	}, [](const MTPDstarsTonAmount &d) -> qint64 {
		return static_cast<qint64>(d.vamount().v);
	});
}

} // namespace

void EmitEconomyActionResult(
		const QString &action,
		bool ok,
		const QString &error,
		const QJsonObject &extra) {
	QJsonObject out = extra;
	out[u"action"_q] = action;
	out[u"ok"_q] = ok;
	out[u"error"_q] = error;
	PostJsonEvent("economy_action_result", ToUtf8Json(out));
}

uint64_t ParseJsonU64(const QJsonObject &obj, const QString &key) {
	const auto val = obj.value(key);
	if (val.isString()) {
		bool ok = false;
		const auto parsed = val.toString().toULongLong(&ok);
		return ok ? static_cast<uint64_t>(parsed) : 0ULL;
	}
	if (val.isDouble()) {
		const auto v = val.toInteger(0);
		return (v > 0) ? static_cast<uint64_t>(v) : 0ULL;
	}
	return 0ULL;
}

int64_t ParseJsonI64(const QJsonObject &obj, const QString &key) {
	const auto val = obj.value(key);
	if (val.isString()) {
		bool ok = false;
		const auto parsed = val.toString().toLongLong(&ok);
		return ok ? static_cast<int64_t>(parsed) : 0LL;
	}
	if (val.isDouble()) {
		return static_cast<int64_t>(val.toInteger(0));
	}
	return 0LL;
}

PeerData *ResolvePeerForBridge(
		not_null<Main::Session*> session,
		uint64_t peerIdRaw) {
	if (peerIdRaw == 0) {
		return nullptr;
	}
	if (auto *p = session->data().peerLoaded(PeerId(peerIdRaw))) {
		return p;
	}
	if (auto *u = session->data().userLoaded(UserId(peerIdRaw))) {
		return u;
	}
	return nullptr;
}

void AppendInvoiceFields(QJsonObject &out, const MTPDinvoice &inv) {
	out[u"currency"_q] = qs(inv.vcurrency());
	QJsonArray pricesArr;
	qint64 totalAmount = 0;
	for (const auto &lp : inv.vprices().v) {
		const auto &lpd = lp.data();
		const auto amt = static_cast<qint64>(lpd.vamount().v);
		totalAmount += amt;
		QJsonObject po;
		po[u"label"_q] = qs(lpd.vlabel());
		po[u"amount"_q] = amt;
		pricesArr.append(po);
	}
	out[u"prices"_q] = pricesArr;
	out[u"totalAmount"_q] = totalAmount;
	out[u"isTest"_q] = inv.is_test();
	out[u"isFlexible"_q] = inv.is_flexible();
	out[u"isRecurring"_q] = inv.is_recurring();
	out[u"nameRequested"_q] = inv.is_name_requested();
	out[u"phoneRequested"_q] = inv.is_phone_requested();
	out[u"emailRequested"_q] = inv.is_email_requested();
	out[u"shippingRequested"_q] = inv.is_shipping_address_requested();
	out[u"maxTipAmount"_q] = static_cast<qint64>(
		inv.vmax_tip_amount().value_or_empty());
	QJsonArray tipsArr;
	if (const auto tips = inv.vsuggested_tip_amounts()) {
		for (const auto &t : tips->v) {
			tipsArr.append(static_cast<qint64>(t.v));
		}
	}
	out[u"suggestedTips"_q] = tipsArr;
	out[u"termsUrl"_q] = qs(inv.vterms_url().value_or_empty());
	out[u"subscriptionPeriod"_q] = inv.vsubscription_period().value_or_empty();
}

void CoreBridgeController::LoadPremiumGiftOptions(int64_t peerIdRaw) {
	if (!_session) {
		return;
	}
	auto *peer = (peerIdRaw != 0)
		? ResolvePeerForBridge(_session, static_cast<uint64_t>(peerIdRaw))
		: nullptr;
	using Flag = MTPpayments_GetPremiumGiftCodeOptions::Flag;
	const bool hasBoostPeer = (peer != nullptr
		&& peer->isChannel()
		&& HasValidPeerInput(peer));
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	_session->api().request(MTPpayments_GetPremiumGiftCodeOptions(
		MTP_flags(hasBoostPeer ? Flag::f_boost_peer : Flag(0)),
		hasBoostPeer ? peer->input() : MTPInputPeer()
	)).done([this, alive, capturedSession, peerIdRaw](
			const MTPVector<MTPPremiumGiftCodeOption> &result) {
		if (!*alive || _session != capturedSession || !_session) {
			return;
		}
		QJsonArray optionsArr;
		for (const auto &opt : result.v) {
			const auto &d = opt.data();
			const auto currency = qs(d.vcurrency());
			const auto amount = static_cast<qint64>(d.vamount().v);
			QJsonObject o;
			o[u"months"_q] = d.vmonths().v;
			o[u"currency"_q] = currency;
			o[u"amount"_q] = amount;
			o[u"starsAmount"_q] = (currency == u"XTR"_q)
				? amount
				: qint64(0);
			o[u"users"_q] = d.vusers().v;
			o[u"storeProduct"_q] = qs(d.vstore_product().value_or_empty());
			optionsArr.append(o);
		}
		QJsonObject out;
		out[u"peerId"_q] = QString::number(static_cast<qulonglong>(peerIdRaw));
		out[u"options"_q] = optionsArr;
		PostJsonEvent("premium_gift_options", ToUtf8Json(out));
	}).fail([alive, peerIdRaw](const MTP::Error &error) {
		if (!*alive) {
			return;
		}
		QJsonObject out;
		out[u"peerId"_q] = QString::number(static_cast<qulonglong>(peerIdRaw));
		out[u"options"_q] = QJsonArray();
		out[u"error"_q] = error.type();
		PostJsonEvent("premium_gift_options", ToUtf8Json(out));
	}).send();
}

void CoreBridgeController::GiftPremiumStars(
		int64_t userIdRaw,
		int32_t months,
		const std::string &messageUtf8) {
	if (!_session) {
		return;
	}
	auto *user = ResolveUserForBridge(_session, userIdRaw);
	if (!HasValidPeerInput(user)) {
		EmitEconomyActionResult(
			u"gift_premium_stars"_q,
			false,
			user ? u"PEER_ID_INVALID"_q : u"USER_NOT_FOUND"_q);
		return;
	}
	const auto msgQ = QString::fromStdString(messageUtf8).trimmed();
	using Flag = MTPDinputInvoicePremiumGiftStars::Flag;
	const auto invoice = MTP_inputInvoicePremiumGiftStars(
		MTP_flags(msgQ.isEmpty() ? Flag(0) : Flag::f_message),
		user->inputUser(),
		MTP_int(months),
		MTP_textWithEntities(
			MTP_string(msgQ),
			MTP_vector<MTPMessageEntity>()));
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	_session->api().request(MTPpayments_GetPaymentForm(
		MTP_flags(0),
		invoice,
		MTPDataJSON()
	)).done([this, alive, capturedSession, invoice](
			const MTPpayments_PaymentForm &result) {
		if (!*alive || _session != capturedSession || !_session) {
			return;
		}
		int64 formId = 0;
		bool hasForm = false;
		result.match([&](const MTPDpayments_paymentFormStars &data) {
			formId = data.vform_id().v;
			hasForm = true;
		}, [&](const MTPDpayments_paymentFormStarGift &data) {
			formId = data.vform_id().v;
			hasForm = true;
		}, [](const MTPDpayments_paymentForm &) {});
		if (!hasForm) {
			EmitEconomyActionResult(
				u"gift_premium_stars"_q,
				false,
				u"UNEXPECTED_PAYMENT_FORM"_q);
			return;
		}
		capturedSession->api().request(MTPpayments_SendStarsForm(
			MTP_long(formId),
			invoice
		)).done([this, alive, capturedSession](
				const MTPpayments_PaymentResult &payResult) {
			if (!*alive || _session != capturedSession || !_session) {
				return;
			}
			payResult.match([&](const MTPDpayments_paymentResult &data) {
				capturedSession->api().applyUpdates(data.vupdates());
				capturedSession->credits().load(true);
				EmitEconomyActionResult(u"gift_premium_stars"_q, true);
			}, [&](const MTPDpayments_paymentVerificationNeeded &data) {
				QJsonObject extra;
				extra[u"url"_q] = qs(data.vurl());
				EmitEconomyActionResult(
					u"gift_premium_stars"_q,
					false,
					u"VERIFICATION_NEEDED"_q,
					extra);
			});
		}).fail([alive](const MTP::Error &error) {
			if (!*alive) {
				return;
			}
			EmitEconomyActionResult(
				u"gift_premium_stars"_q,
				false,
				error.type());
		}).send();
	}).fail([alive](const MTP::Error &error) {
		if (!*alive) {
			return;
		}
		EmitEconomyActionResult(
			u"gift_premium_stars"_q,
			false,
			error.type());
	}).send();
}

void CoreBridgeController::GiftCodeAction(
		const std::string &slugUtf8,
		bool apply) {
	if (!_session) {
		return;
	}
	const auto slugQ = QString::fromStdString(slugUtf8).trimmed();
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	if (slugQ.isEmpty()) {
		if (apply) {
			EmitEconomyActionResult(
				u"apply_gift_code"_q,
				false,
				u"EMPTY_SLUG"_q);
		} else {
			QJsonObject out;
			out[u"slug"_q] = QString();
			out[u"valid"_q] = false;
			out[u"error"_q] = u"EMPTY_SLUG"_q;
			PostJsonEvent("gift_code_info", ToUtf8Json(out));
		}
		return;
	}
	if (apply) {
		_session->api().request(MTPpayments_ApplyGiftCode(
			MTP_string(slugQ)
		)).done([this, alive, capturedSession](const MTPUpdates &result) {
			if (!*alive || _session != capturedSession || !_session) {
				return;
			}
			capturedSession->api().applyUpdates(result);
			EmitEconomyActionResult(u"apply_gift_code"_q, true);
		}).fail([alive](const MTP::Error &error) {
			if (!*alive) {
				return;
			}
			EmitEconomyActionResult(
				u"apply_gift_code"_q,
				false,
				error.type());
		}).send();
		return;
	}
	_session->api().request(MTPpayments_CheckGiftCode(
		MTP_string(slugQ)
	)).done([this, alive, capturedSession, slugQ](
			const MTPpayments_CheckedGiftCode &result) {
		if (!*alive || _session != capturedSession || !_session) {
			return;
		}
		const auto &d = result.data();
		capturedSession->data().processUsers(d.vusers());
		capturedSession->data().processChats(d.vchats());
		const auto fromPeerId = d.vfrom_id()
			? peerFromMTP(*d.vfrom_id())
			: PeerId();
		auto *fromPeer = fromPeerId
			? capturedSession->data().peerLoaded(fromPeerId)
			: nullptr;
		const auto toPeerId = d.vto_id()
			? peerFromUser(*d.vto_id())
			: PeerId();
		auto *toPeer = toPeerId
			? capturedSession->data().peerLoaded(toPeerId)
			: nullptr;
		QJsonObject out;
		out[u"slug"_q] = slugQ;
		out[u"months"_q] = d.vdays().v / 30;
		out[u"fromPeerId"_q] = QString::number(fromPeerId.value);
		out[u"fromName"_q] = fromPeer ? fromPeer->name() : QString();
		out[u"toPeerId"_q] = QString::number(toPeerId.value);
		out[u"toName"_q] = toPeer ? toPeer->name() : QString();
		out[u"date"_q] = static_cast<qint64>(d.vdate().v);
		out[u"usedDate"_q] = static_cast<qint64>(d.vused_date().value_or_empty());
		out[u"isGiveaway"_q] = d.is_via_giveaway();
		out[u"giveawayMsgId"_q] = QString::number(
			static_cast<qulonglong>(d.vgiveaway_msg_id().value_or_empty()));
		out[u"valid"_q] = (d.vdays().v > 0);
		out[u"error"_q] = QString();
		PostJsonEvent("gift_code_info", ToUtf8Json(out));
	}).fail([alive, slugQ](const MTP::Error &error) {
		if (!*alive) {
			return;
		}
		QJsonObject out;
		out[u"slug"_q] = slugQ;
		out[u"months"_q] = 0;
		out[u"fromPeerId"_q] = u"0"_q;
		out[u"fromName"_q] = QString();
		out[u"toPeerId"_q] = u"0"_q;
		out[u"usedDate"_q] = 0;
		out[u"isGiveaway"_q] = false;
		out[u"valid"_q] = false;
		out[u"error"_q] = error.type();
		PostJsonEvent("gift_code_info", ToUtf8Json(out));
	}).send();
}

void CoreBridgeController::LoadGiveawayInfo(int64_t peerIdRaw, int64_t msgId) {
	if (!_session || peerIdRaw == 0 || msgId == 0) {
		return;
	}
	auto *peer = ResolvePeerForBridge(
		_session,
		static_cast<uint64_t>(peerIdRaw));
	if (!HasValidPeerInput(peer)) {
		return;
	}
	int monthsFromMsg = 0;
	qint64 starsFromMsg = 0;
	if (auto *item = _session->data().message(
			FullMsgId(peer->id, MsgId(msgId)))) {
		if (const auto *media = item->media()) {
			if (const auto *gs = media->giveawayStart()) {
				monthsFromMsg = gs->months;
				starsFromMsg = static_cast<qint64>(gs->credits);
			} else if (const auto *gr = media->giveawayResults()) {
				monthsFromMsg = gr->months;
				starsFromMsg = static_cast<qint64>(gr->credits);
			}
		}
	}
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	_session->api().request(MTPpayments_GetGiveawayInfo(
		peer->input(),
		MTP_int(msgId)
	)).done([this, alive, capturedSession, peerIdRaw, msgId, monthsFromMsg, starsFromMsg](
			const MTPpayments_GiveawayInfo &result) {
		if (!*alive || _session != capturedSession || !_session) {
			return;
		}
		QJsonObject out;
		out[u"peerId"_q] = QString::number(static_cast<qulonglong>(peerIdRaw));
		out[u"msgId"_q] = QString::number(msgId);
		out[u"months"_q] = monthsFromMsg;
		result.match([&](const MTPDpayments_giveawayInfo &d) {
			QString reason;
			if (d.is_preparing_results()) {
				reason = u"preparing_results"_q;
			} else if (d.vjoined_too_early_date()) {
				reason = u"joined_too_early"_q;
			} else if (d.vadmin_disallowed_chat_id()) {
				reason = u"admin_disallowed"_q;
			} else if (d.vdisallowed_country()) {
				reason = u"country:"_q + qs(*d.vdisallowed_country());
			}
			out[u"isResults"_q] = false;
			out[u"preparingResults"_q] = d.is_preparing_results();
			out[u"refunded"_q] = false;
			out[u"startDate"_q] = static_cast<qint64>(d.vstart_date().v);
			out[u"finishDate"_q] = 0;
			out[u"joinedTooEarlyDate"_q] = static_cast<qint64>(
				d.vjoined_too_early_date().value_or_empty());
			out[u"adminDisallowedChatId"_q] = QString::number(
				static_cast<qulonglong>(
					d.vadmin_disallowed_chat_id().value_or_empty()));
			out[u"disallowedCountry"_q] = d.vdisallowed_country()
				? qs(*d.vdisallowed_country())
				: QString();
			out[u"winnersCount"_q] = 0;
			out[u"activatedCount"_q] = 0;
			out[u"isWinner"_q] = false;
			out[u"giftCodeSlug"_q] = QString();
			out[u"disallowedReason"_q] = reason;
			out[u"participating"_q] = d.is_participating();
			out[u"starsCount"_q] = starsFromMsg;
		}, [&](const MTPDpayments_giveawayInfoResults &d) {
			const auto starsPrize = static_cast<qint64>(
				d.vstars_prize().value_or_empty());
			out[u"isResults"_q] = true;
			out[u"preparingResults"_q] = false;
			out[u"refunded"_q] = d.is_refunded();
			out[u"startDate"_q] = static_cast<qint64>(d.vstart_date().v);
			out[u"finishDate"_q] = static_cast<qint64>(d.vfinish_date().v);
			out[u"untilDate"_q] = static_cast<qint64>(d.vfinish_date().v);
			out[u"winnersCount"_q] = d.vwinners_count().v;
			out[u"activatedCount"_q] = d.vactivated_count().value_or_empty();
			out[u"isWinner"_q] = d.is_winner();
			out[u"giftCodeSlug"_q] = qs(d.vgift_code_slug().value_or_empty());
			out[u"disallowedReason"_q] = d.is_refunded()
				? u"refunded"_q
				: QString();
			out[u"participating"_q] = false;
			out[u"starsCount"_q] = (starsPrize > 0) ? starsPrize : starsFromMsg;
		});
		PostJsonEvent("giveaway_info", ToUtf8Json(out));
	}).fail([alive, peerIdRaw, msgId](const MTP::Error &error) {
		if (!*alive) {
			return;
		}
		QJsonObject out;
		out[u"peerId"_q] = QString::number(static_cast<qulonglong>(peerIdRaw));
		out[u"msgId"_q] = QString::number(msgId);
		out[u"error"_q] = error.type();
		PostJsonEvent("giveaway_info", ToUtf8Json(out));
	}).send();
}

void CoreBridgeController::LoadStarsOptions(int64_t userIdRaw) {
	if (!_session) {
		return;
	}
	struct State {
		bool topupDone = false;
		bool giftDone = false;
		QJsonArray topup;
		QJsonArray gift;
		QString error;
	};
	auto state = std::make_shared<State>();
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	const auto maybeEmit = [this, alive, capturedSession, userIdRaw, state]() {
		if (!*alive || _session != capturedSession || !_session) {
			return;
		}
		if (!state->topupDone || !state->giftDone) {
			return;
		}
		QJsonObject out;
		out[u"userId"_q] = QString::number(static_cast<qulonglong>(userIdRaw));
		out[u"topup"_q] = state->topup;
		out[u"gift"_q] = state->gift;
		if (!state->error.isEmpty()) {
			out[u"error"_q] = state->error;
		}
		PostJsonEvent("stars_options", ToUtf8Json(out));
	};

	_session->api().request(MTPpayments_GetStarsTopupOptions(
	)).done([state, maybeEmit](const MTPVector<MTPStarsTopupOption> &result) {
		for (const auto &opt : result.v) {
			const auto &d = opt.data();
			QJsonObject o;
			o[u"stars"_q] = static_cast<qint64>(d.vstars().v);
			o[u"currency"_q] = qs(d.vcurrency());
			o[u"amount"_q] = static_cast<qint64>(d.vamount().v);
			o[u"extended"_q] = d.is_extended();
			o[u"storeProduct"_q] = qs(d.vstore_product().value_or_empty());
			state->topup.append(o);
		}
		state->topupDone = true;
		maybeEmit();
	}).fail([state, maybeEmit](const MTP::Error &error) {
		if (state->error.isEmpty()) {
			state->error = error.type();
		}
		state->topupDone = true;
		maybeEmit();
	}).send();

	auto *user = ResolveUserForBridge(_session, userIdRaw);
	if (user && !HasValidPeerInput(user)) {
		user = nullptr;
	}
	using Flag = MTPpayments_GetStarsGiftOptions::Flag;
	_session->api().request(MTPpayments_GetStarsGiftOptions(
		MTP_flags(user ? Flag::f_user_id : Flag(0)),
		user ? user->inputUser() : MTPInputUser()
	)).done([state, maybeEmit](const MTPVector<MTPStarsGiftOption> &result) {
		for (const auto &opt : result.v) {
			const auto &d = opt.data();
			QJsonObject o;
			o[u"stars"_q] = static_cast<qint64>(d.vstars().v);
			o[u"currency"_q] = qs(d.vcurrency());
			o[u"amount"_q] = static_cast<qint64>(d.vamount().v);
			o[u"extended"_q] = d.is_extended();
			o[u"isGift"_q] = true;
			o[u"storeProduct"_q] = qs(d.vstore_product().value_or_empty());
			state->gift.append(o);
		}
		state->giftDone = true;
		maybeEmit();
	}).fail([state, maybeEmit](const MTP::Error &error) {
		if (state->error.isEmpty()) {
			state->error = error.type();
		}
		state->giftDone = true;
		maybeEmit();
	}).send();
}

void CoreBridgeController::LoadStarsRevenue(int64_t peerIdRaw, bool isTon) {
	if (!_session) {
		return;
	}
	auto *peer = (peerIdRaw == 0)
		? static_cast<PeerData*>(_session->user())
		: ResolvePeerForBridge(_session, static_cast<uint64_t>(peerIdRaw));
	if (!HasValidPeerInput(peer)) {
		return;
	}
	using Flag = MTPpayments_GetStarsRevenueStats::Flag;
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	_session->api().request(MTPpayments_GetStarsRevenueStats(
		MTP_flags(isTon ? Flag::f_ton : Flag(0)),
		peer->isSelf() ? MTP_inputPeerSelf() : peer->input()
	)).done([this, alive, capturedSession, peerIdRaw, isTon](
			const MTPpayments_StarsRevenueStats &result) {
		if (!*alive || _session != capturedSession || !_session) {
			return;
		}
		const auto &d = result.data();
		const auto &st = d.vstatus().data();
		QJsonArray graphs;
		{
			const auto revGraph = Api::StatisticalGraphFromTL(
				d.vrevenue_graph());
			graphs.append(SerializeRevenueGraph(
				revGraph,
				u"revenue"_q,
				u"Revenue"_q));
		}
		if (const auto topHours = d.vtop_hours_graph()) {
			const auto thGraph = Api::StatisticalGraphFromTL(*topHours);
			graphs.append(SerializeRevenueGraph(
				thGraph,
				u"top_hours"_q,
				u"Top Hours"_q));
		}
		QJsonObject out;
		out[u"peerId"_q] = QString::number(static_cast<qulonglong>(peerIdRaw));
		out[u"isTon"_q] = isTon;
		out[u"currentBalance"_q] = StarsAmountToInt64(st.vcurrent_balance());
		out[u"availableBalance"_q] = StarsAmountToInt64(
			st.vavailable_balance());
		out[u"overallRevenue"_q] = StarsAmountToInt64(st.voverall_revenue());
		out[u"usdRate"_q] = d.vusd_rate().v;
		out[u"withdrawalEnabled"_q] = st.is_withdrawal_enabled();
		out[u"nextWithdrawalAt"_q] = static_cast<qint64>(
			st.vnext_withdrawal_at().value_or_empty());
		out[u"graphs"_q] = graphs;
		PostJsonEvent("stars_revenue_stats", ToUtf8Json(out));
	}).fail([alive, peerIdRaw, isTon](const MTP::Error &error) {
		if (!*alive) {
			return;
		}
		QJsonObject out;
		out[u"peerId"_q] = QString::number(static_cast<qulonglong>(peerIdRaw));
		out[u"isTon"_q] = isTon;
		out[u"graphs"_q] = QJsonArray();
		out[u"error"_q] = error.type();
		PostJsonEvent("stars_revenue_stats", ToUtf8Json(out));
	}).send();
}

void CoreBridgeController::WithdrawStarsRevenue(
		int64_t peerIdRaw,
		bool isTon,
		int64_t amount,
		const std::string &cloudPasswordUtf8) {
	if (!_session) {
		return;
	}
	const auto emitWithdrawal = [peerIdRaw, isTon](
			bool ok,
			const QString &url,
			const QString &error) {
		QJsonObject out;
		out[u"ok"_q] = ok;
		out[u"peerId"_q] = QString::number(static_cast<qulonglong>(peerIdRaw));
		out[u"isTon"_q] = isTon;
		out[u"url"_q] = url;
		out[u"error"_q] = error;
		PostJsonEvent("stars_withdrawal_result", ToUtf8Json(out));
	};
	auto *peer = (peerIdRaw == 0)
		? static_cast<PeerData*>(_session->user())
		: ResolvePeerForBridge(_session, static_cast<uint64_t>(peerIdRaw));
	if (!HasValidPeerInput(peer)) {
		emitWithdrawal(
			false,
			QString(),
			peer ? u"PEER_ID_INVALID"_q : u"PEER_NOT_FOUND"_q);
		return;
	}
	const auto peerId = peer->id;
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	_session->api().cloudPassword().reload([
			this,
			alive,
			capturedSession,
			peerId,
			isTon,
			amount,
			cloudPasswordUtf8,
			emitWithdrawal](std::optional<Core::CloudPasswordState> passOpt) {
		if (!*alive || _session != capturedSession || !_session) {
			return;
		}
		auto *loadedPeer = _session->data().peerLoaded(peerId);
		if (!HasValidPeerInput(loadedPeer)) {
			emitWithdrawal(
				false,
				QString(),
				loadedPeer ? u"PEER_ID_INVALID"_q : u"PEER_NOT_FOUND"_q);
			return;
		}
		if (!passOpt) {
			emitWithdrawal(false, QString(), u"PASSWORD_STATE_UNAVAILABLE"_q);
			return;
		}
		const auto &pass = *passOpt;
		MTPInputCheckPasswordSRP srp = MTP_inputCheckPasswordEmpty();
		if (pass.hasPassword) {
			if (cloudPasswordUtf8.empty()) {
				emitWithdrawal(false, QString(), u"PASSWORD_REQUIRED"_q);
				return;
			}
			if (!pass.mtp.request) {
				emitWithdrawal(false, QString(), u"PASSWORD_STATE_INVALID"_q);
				return;
			}
			const auto pwdBytes = QByteArray::fromStdString(cloudPasswordUtf8);
			const auto hash = Core::ComputeCloudPasswordHash(
				pass.mtp.request.algo,
				bytes::make_span(pwdBytes));
			const auto check = Core::ComputeCloudPasswordCheck(
				pass.mtp.request,
				hash);
			if (!check) {
				emitWithdrawal(false, QString(), u"PASSWORD_CHECK_FAILED"_q);
				return;
			}
			srp = check.result;
		}
		using Flag = MTPpayments_GetStarsRevenueWithdrawalUrl::Flag;
		using Flags = MTPpayments_GetStarsRevenueWithdrawalUrl::Flags;
		auto flags = Flags(0);
		if (isTon) {
			flags |= Flag::f_ton;
		}
		if (amount > 0) {
			flags |= Flag::f_amount;
		}
		capturedSession->api().request(
			MTPpayments_GetStarsRevenueWithdrawalUrl(
				MTP_flags(flags),
				loadedPeer->isSelf() ? MTP_inputPeerSelf() : loadedPeer->input(),
				MTP_long(amount),
				srp)
		).done([alive, emitWithdrawal](
				const MTPpayments_StarsRevenueWithdrawalUrl &r) {
			if (!*alive) {
				return;
			}
			emitWithdrawal(true, qs(r.data().vurl()), QString());
		}).fail([alive, emitWithdrawal](const MTP::Error &error) {
			if (!*alive) {
				return;
			}
			emitWithdrawal(false, QString(), error.type());
		}).send();
	});
}

} // namespace FlutterBridge::detail
