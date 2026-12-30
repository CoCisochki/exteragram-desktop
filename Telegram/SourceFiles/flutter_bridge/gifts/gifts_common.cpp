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
#include "flutter_bridge/wallet/wallet_internal.h"

namespace FlutterBridge::detail {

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


void SerializeStarGiftFields(
		CoreBridgeController &ctrl,
		not_null<Main::Session*> session,
		const Data::StarGift &info,
		const Data::SavedStarGift *saved,
		QJsonObject &o,
		PeerData *targetPeer) {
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


} // namespace FlutterBridge::detail
