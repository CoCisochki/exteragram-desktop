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
				if (!nextOffset.isEmpty() && page + 1 >= kMaxPinPages) {
					emitManaged(false, u"TOO_MANY_GIFT_PAGES"_q);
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


} // namespace FlutterBridge::detail
