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
#include "flutter_bridge/gifts/gifts_internal.h"

namespace FlutterBridge::detail {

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
			_session->api().request(MTPpayments_GetStarGiftAuctionState(
				MTP_inputStarGiftAuctionSlug(MTP_string(slug)),
				MTP_int(0)
			)).done([this, alive, capturedSession, slug, subscribeId](
					const MTPpayments_StarGiftAuctionState &result) {
				if (!*alive || _session != capturedSession || !_session) return;
				const auto &data = result.data();
				capturedSession->data().processUsers(data.vusers());
				capturedSession->data().processChats(data.vchats());
				auto gift = Api::FromTL(capturedSession, data.vgift());
				if (!gift || !gift->id) {
					QJsonObject out;
					out[u"slug"_q] = slug;
					out[u"error"_q] = u"AUCTION_NOT_FOUND"_q;
					PostJsonEvent("star_gift_auction_state", ToUtf8Json(out));
					return;
				}
				subscribeId(gift->id);
			}).fail([this, alive, capturedSession, slug](const MTP::Error &error) {
				if (!*alive || _session != capturedSession || !_session) return;
				QJsonObject out;
				out[u"slug"_q] = slug;
				out[u"error"_q] = error.type();
				PostJsonEvent("star_gift_auction_state", ToUtf8Json(out));
			}).send();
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


} // namespace FlutterBridge::detail
