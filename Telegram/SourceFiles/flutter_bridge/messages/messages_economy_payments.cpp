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

void CoreBridgeController::StarsSubscriptionsAction(
		const std::string &jsonUtf8) {
	if (!_session) {
		return;
	}
	const auto doc = QJsonDocument::fromJson(QByteArray::fromStdString(jsonUtf8));
	const auto obj = doc.object();
	const auto action = obj.value(u"action"_q).toString();
	const auto peerIdRaw = ParseJsonU64(obj, u"peerId"_q);
	const auto subId = obj.value(u"subscriptionId"_q).toString();
	const auto offset = obj.value(u"offset"_q).toString();
	const auto missingBalance = obj.value(u"missingBalance"_q).toBool(false);

	auto *peer = (peerIdRaw == 0)
		? static_cast<PeerData*>(_session->user())
		: ResolvePeerForBridge(_session, peerIdRaw);
	if (!HasValidPeerInput(peer)) {
		const auto err = peer ? u"PEER_ID_INVALID"_q : u"PEER_NOT_FOUND"_q;
		if (action == u"load"_q) {
			QJsonObject out;
			out[u"peerId"_q] = QString::number(static_cast<qulonglong>(peerIdRaw));
			out[u"subscriptions"_q] = QJsonArray();
			out[u"error"_q] = err;
			PostJsonEvent("stars_subscriptions", ToUtf8Json(out));
		} else {
			EmitEconomyActionResult(action, false, err);
		}
		return;
	}
	const auto inputPeer = peer->isSelf()
		? MTP_inputPeerSelf()
		: peer->input();
	const auto resolvedPeerId = peer->id.value;
	const auto alive = _aliveToken;
	auto *capturedSession = _session;

	if (action == u"load"_q) {
		using Flag = MTPpayments_GetStarsSubscriptions::Flag;
		_session->api().request(MTPpayments_GetStarsSubscriptions(
			MTP_flags(missingBalance ? Flag::f_missing_balance : Flag(0)),
			inputPeer,
			MTP_string(offset)
		)).done([this, alive, capturedSession, resolvedPeerId](
				const MTPpayments_StarsStatus &result) {
			if (!*alive || _session != capturedSession || !_session) {
				return;
			}
			const auto &d = result.data();
			capturedSession->data().processUsers(d.vusers());
			capturedSession->data().processChats(d.vchats());
			QJsonArray subsArr;
			if (const auto subs = d.vsubscriptions()) {
				for (const auto &sub : subs->v) {
					const auto &s = sub.data();
					const auto subPeerId = peerFromMTP(s.vpeer());
					auto *subPeer = capturedSession->data().peerLoaded(
						subPeerId);
					QJsonObject so;
					so[u"id"_q] = qs(s.vid());
					so[u"peerId"_q] = QString::number(subPeerId.value);
					so[u"peerName"_q] = subPeer
						? subPeer->name()
						: QString();
					so[u"title"_q] = qs(s.vtitle().value_or_empty());
					so[u"starsAmount"_q] = static_cast<qint64>(
						s.vpricing().data().vamount().v);
					so[u"period"_q] = s.vpricing().data().vperiod().v;
					so[u"untilDate"_q] = static_cast<qint64>(
						s.vuntil_date().v);
					so[u"canceled"_q] = s.is_canceled();
					so[u"botCanceled"_q] = s.is_bot_canceled();
					so[u"expired"_q] = (base::unixtime::now() > s.vuntil_date().v);
					so[u"canRefulfill"_q] = s.is_can_refulfill();
					so[u"missingBalance"_q] = s.is_missing_balance();
					so[u"chatInviteHash"_q] = qs(
						s.vchat_invite_hash().value_or_empty());
					QString photoDocId = u"0"_q;
					if (const auto photo = s.vphoto()) {
						const auto sessionUniqueId = capturedSession->uniqueId();
						static uint64_t kSubPhotoDocSessionId = 0;
						static std::map<
							std::pair<uint64_t, QString>,
							DocumentId> kSubPhotoDocCache;
						if (kSubPhotoDocSessionId != sessionUniqueId) {
							kSubPhotoDocSessionId = sessionUniqueId;
							kSubPhotoDocCache.clear();
						}
						const auto cacheKey = std::make_pair(
							sessionUniqueId,
							qs(s.vid()));
						DocumentData *webDoc = nullptr;
						if (const auto it = kSubPhotoDocCache.find(cacheKey);
								it != kSubPhotoDocCache.end()
								&& it->second != 0) {
							webDoc = LookupDocById(it->second);
						}
						if (!webDoc) {
							if (auto *created =
									capturedSession->data().documentFromWeb(
										*photo,
										ImageLocation(),
										ImageLocation());
									created && !created->isNull()) {
								webDoc = created;
								kSubPhotoDocCache[cacheKey] = webDoc->id;
							}
						}
						if (webDoc && !webDoc->isNull()) {
							RegisterDoc(webDoc);
							photoDocId = QString::number(
								static_cast<qulonglong>(webDoc->id));
						}
					}
					so[u"photoDocId"_q] = photoDocId;
					subsArr.append(so);
				}
			}
			QJsonObject out;
			out[u"peerId"_q] = QString::number(resolvedPeerId);
			out[u"subscriptions"_q] = subsArr;
			out[u"nextOffset"_q] = qs(
				d.vsubscriptions_next_offset().value_or_empty());
			PostJsonEvent("stars_subscriptions", ToUtf8Json(out));
		}).fail([alive, resolvedPeerId](const MTP::Error &error) {
			if (!*alive) {
				return;
			}
			QJsonObject out;
			out[u"peerId"_q] = QString::number(resolvedPeerId);
			out[u"subscriptions"_q] = QJsonArray();
			out[u"error"_q] = error.type();
			PostJsonEvent("stars_subscriptions", ToUtf8Json(out));
		}).send();
		return;
	}

	if (action == u"cancel"_q || action == u"renew"_q) {
		const bool canceled = (action == u"cancel"_q);
		using Flag = MTPpayments_ChangeStarsSubscription::Flag;
		_session->api().request(MTPpayments_ChangeStarsSubscription(
			MTP_flags(Flag::f_canceled),
			inputPeer,
			MTP_string(subId),
			MTP_bool(canceled)
		)).done([alive, action](const MTPBool &) {
			if (!*alive) {
				return;
			}
			EmitEconomyActionResult(action, true);
		}).fail([alive, action](const MTP::Error &error) {
			if (!*alive) {
				return;
			}
			EmitEconomyActionResult(action, false, error.type());
		}).send();
		return;
	}

	if (action == u"fulfill"_q) {
		_session->api().request(MTPpayments_FulfillStarsSubscription(
			inputPeer,
			MTP_string(subId)
		)).done([alive](const MTPBool &) {
			if (!*alive) {
				return;
			}
			EmitEconomyActionResult(u"fulfill"_q, true);
		}).fail([alive](const MTP::Error &error) {
			if (!*alive) {
				return;
			}
			EmitEconomyActionResult(u"fulfill"_q, false, error.type());
		}).send();
		return;
	}

	EmitEconomyActionResult(action, false, u"UNKNOWN_ACTION"_q);
}

void CoreBridgeController::PaymentAction(const std::string &jsonUtf8) {
	if (!_session) {
		return;
	}
	const auto doc = QJsonDocument::fromJson(QByteArray::fromStdString(jsonUtf8));
	const auto obj = doc.object();
	const auto action = obj.value(u"action"_q).toString();
	const auto peerIdRaw = ParseJsonU64(obj, u"peerId"_q);
	const auto msgId = ParseJsonI64(obj, u"msgId"_q);
	const auto slug = obj.value(u"slug"_q).toString().trimmed();
	const auto formId = ParseJsonI64(obj, u"formId"_q);
	const auto chatInviteHash = obj.value(u"chatInviteHash"_q).toString().trimmed();

	auto *peer = ResolvePeerForBridge(_session, peerIdRaw);
	const auto buildInvoice = [&](MTPInputInvoice &outInv) -> bool {
		if (!slug.isEmpty()) {
			outInv = MTP_inputInvoiceSlug(MTP_string(slug));
			return true;
		}
		if (!chatInviteHash.isEmpty()) {
			outInv = MTP_inputInvoiceChatInviteSubscription(
				MTP_string(chatInviteHash));
			return true;
		}
		if (HasValidPeerInput(peer) && msgId != 0) {
			outInv = MTP_inputInvoiceMessage(
				peer->input(),
				MTP_int(static_cast<int32_t>(msgId)));
			return true;
		}
		return false;
	};

	const auto alive = _aliveToken;
	auto *capturedSession = _session;

	if (action == u"load_form"_q) {
		MTPInputInvoice invoice;
		if (!buildInvoice(invoice)) {
			QJsonObject out;
			out[u"peerId"_q] = QString::number(static_cast<qulonglong>(peerIdRaw));
			out[u"msgId"_q] = QString::number(msgId);
			out[u"slug"_q] = slug;
			out[u"error"_q] = u"INVALID_INVOICE_TARGET"_q;
			PostJsonEvent("payment_form", ToUtf8Json(out));
			return;
		}
		_session->api().request(MTPpayments_GetPaymentForm(
			MTP_flags(0),
			invoice,
			MTPDataJSON()
		)).done([this, alive, capturedSession, peerIdRaw, msgId, slug](
				const MTPpayments_PaymentForm &result) {
			if (!*alive || _session != capturedSession || !_session) {
				return;
			}
			QJsonObject out;
			out[u"peerId"_q] = QString::number(static_cast<qulonglong>(peerIdRaw));
			out[u"msgId"_q] = QString::number(msgId);
			out[u"slug"_q] = slug;
			result.match([&](const MTPDpayments_paymentForm &d) {
				capturedSession->data().processUsers(d.vusers());
				out[u"formId"_q] = QString::number(d.vform_id().v);
				out[u"isStars"_q] = false;
				out[u"botId"_q] = QString::number(d.vbot_id().v);
				out[u"providerId"_q] = QString::number(d.vprovider_id().v);
				out[u"title"_q] = qs(d.vtitle());
				out[u"description"_q] = qs(d.vdescription());
				out[u"url"_q] = qs(d.vurl());
				out[u"nativeProvider"_q] = qs(
					d.vnative_provider().value_or_empty());
				out[u"canSaveCredentials"_q] = d.is_can_save_credentials();
				out[u"passwordMissing"_q] = d.is_password_missing();
				AppendInvoiceFields(out, d.vinvoice().data());
				if (const auto info = d.vsaved_info()) {
					const auto &id = info->data();
					QJsonObject si;
					si[u"name"_q] = qs(id.vname().value_or_empty());
					si[u"phone"_q] = qs(id.vphone().value_or_empty());
					si[u"email"_q] = qs(id.vemail().value_or_empty());
					out[u"savedInfo"_q] = si;
				}
				if (const auto creds = d.vsaved_credentials()) {
					QJsonArray credArr;
					for (const auto &c : creds->v) {
						QJsonObject co;
						co[u"id"_q] = qs(c.data().vid());
						co[u"title"_q] = qs(c.data().vtitle());
						credArr.append(co);
					}
					out[u"savedCredentials"_q] = credArr;
				}
			}, [&](const MTPDpayments_paymentFormStars &d) {
				capturedSession->data().processUsers(d.vusers());
				out[u"formId"_q] = QString::number(d.vform_id().v);
				out[u"isStars"_q] = true;
				out[u"botId"_q] = QString::number(d.vbot_id().v);
				out[u"title"_q] = qs(d.vtitle());
				out[u"description"_q] = qs(d.vdescription());
				AppendInvoiceFields(out, d.vinvoice().data());
			}, [&](const MTPDpayments_paymentFormStarGift &d) {
				out[u"formId"_q] = QString::number(d.vform_id().v);
				out[u"isStars"_q] = true;
				AppendInvoiceFields(out, d.vinvoice().data());
			});
			PostJsonEvent("payment_form", ToUtf8Json(out));
		}).fail([alive, peerIdRaw, msgId, slug](const MTP::Error &error) {
			if (!*alive) {
				return;
			}
			QJsonObject out;
			out[u"peerId"_q] = QString::number(static_cast<qulonglong>(peerIdRaw));
			out[u"msgId"_q] = QString::number(msgId);
			out[u"slug"_q] = slug;
			out[u"error"_q] = error.type();
			PostJsonEvent("payment_form", ToUtf8Json(out));
		}).send();
		return;
	}

	if (action == u"validate_info"_q) {
		MTPInputInvoice invoice;
		if (!buildInvoice(invoice)) {
			EmitEconomyActionResult(
				u"validate_info"_q,
				false,
				u"INVALID_INVOICE_TARGET"_q);
			return;
		}
		const auto reqObj = obj.value(u"requestedInfo"_q).toObject();
		const auto name = reqObj.value(u"name"_q).toString();
		const auto phone = reqObj.value(u"phone"_q).toString();
		const auto email = reqObj.value(u"email"_q).toString();
		const auto addrObj = reqObj.value(u"shippingAddress"_q).toObject();
		const bool hasAddr = !addrObj.isEmpty();
		const bool saveInfo = obj.value(u"saveInfo"_q).toBool(false);
		using InfoFlag = MTPDpaymentRequestedInfo::Flag;
		const auto info = MTP_paymentRequestedInfo(
			MTP_flags((name.isEmpty() ? InfoFlag(0) : InfoFlag::f_name)
				| (phone.isEmpty() ? InfoFlag(0) : InfoFlag::f_phone)
				| (email.isEmpty() ? InfoFlag(0) : InfoFlag::f_email)
				| (hasAddr ? InfoFlag::f_shipping_address : InfoFlag(0))),
			MTP_string(name),
			MTP_string(phone),
			MTP_string(email),
			MTP_postAddress(
				MTP_string(addrObj.value(u"street1"_q).toString()),
				MTP_string(addrObj.value(u"street2"_q).toString()),
				MTP_string(addrObj.value(u"city"_q).toString()),
				MTP_string(addrObj.value(u"state"_q).toString()),
				MTP_string(addrObj.value(u"countryIso2"_q).toString()),
				MTP_string(addrObj.value(u"postCode"_q).toString())));
		using ValFlag = MTPpayments_ValidateRequestedInfo::Flag;
		_session->api().request(MTPpayments_ValidateRequestedInfo(
			MTP_flags(saveInfo ? ValFlag::f_save : ValFlag(0)),
			invoice,
			info
		)).done([alive](const MTPpayments_ValidatedRequestedInfo &result) {
			if (!*alive) {
				return;
			}
			const auto &d = result.data();
			QJsonArray shipArr;
			if (const auto opts = d.vshipping_options()) {
				for (const auto &so : opts->v) {
					const auto &sd = so.data();
					qint64 amount = 0;
					QJsonArray pricesArr;
					for (const auto &lp : sd.vprices().v) {
						const auto amt = static_cast<qint64>(
							lp.data().vamount().v);
						amount += amt;
						QJsonObject po;
						po[u"label"_q] = qs(lp.data().vlabel());
						po[u"amount"_q] = amt;
						pricesArr.append(po);
					}
					QJsonObject sop;
					sop[u"id"_q] = qs(sd.vid());
					sop[u"title"_q] = qs(sd.vtitle());
					sop[u"amount"_q] = amount;
					sop[u"prices"_q] = pricesArr;
					shipArr.append(sop);
				}
			}
			QJsonObject extra;
			extra[u"requestedInfoId"_q] = qs(d.vid().value_or_empty());
			extra[u"shippingOptions"_q] = shipArr;
			EmitEconomyActionResult(u"validate_info"_q, true, QString(), extra);
		}).fail([alive](const MTP::Error &error) {
			if (!*alive) {
				return;
			}
			EmitEconomyActionResult(u"validate_info"_q, false, error.type());
		}).send();
		return;
	}

	if (action == u"pay_stars"_q) {
		MTPInputInvoice invoice;
		if (!buildInvoice(invoice)) {
			EmitEconomyActionResult(
				u"pay_stars"_q,
				false,
				u"INVALID_INVOICE_TARGET"_q);
			return;
		}
		_session->api().request(MTPpayments_SendStarsForm(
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
				ScheduleHistoryEmit();
				EmitEconomyActionResult(u"pay_stars"_q, true);
			}, [&](const MTPDpayments_paymentVerificationNeeded &data) {
				QJsonObject extra;
				extra[u"url"_q] = qs(data.vurl());
				EmitEconomyActionResult(
					u"pay_stars"_q,
					false,
					u"VERIFICATION_NEEDED"_q,
					extra);
			});
		}).fail([alive](const MTP::Error &error) {
			if (!*alive) {
				return;
			}
			EmitEconomyActionResult(u"pay_stars"_q, false, error.type());
		}).send();
		return;
	}

	if (action == u"pay_form"_q) {
		MTPInputInvoice invoice;
		if (!buildInvoice(invoice)) {
			EmitEconomyActionResult(
				u"pay_form"_q,
				false,
				u"INVALID_INVOICE_TARGET"_q);
			return;
		}
		const auto reqInfoId = obj.value(u"requestedInfoId"_q).toString();
		const auto shipOptId = obj.value(u"shippingOptionId"_q).toString();
		const auto tipAmount = ParseJsonI64(obj, u"tipAmount"_q);
		const auto credentialsId = obj.value(u"credentialsId"_q).toString();
		const auto credentialsData = obj.value(u"credentialsData"_q).toString();
		const bool saveCreds = obj.value(u"saveCredentials"_q).toBool(false);
		const auto creds = !credentialsId.isEmpty()
			? MTP_inputPaymentCredentialsSaved(
				MTP_string(credentialsId),
				MTP_bytes())
			: MTP_inputPaymentCredentials(
				MTP_flags(saveCreds
					? MTPDinputPaymentCredentials::Flag::f_save
					: MTPDinputPaymentCredentials::Flag(0)),
				MTP_dataJSON(MTP_bytes(credentialsData.isEmpty()
					? QByteArray("{}")
					: credentialsData.toUtf8())));
		using SendFlag = MTPpayments_SendPaymentForm::Flag;
		_session->api().request(MTPpayments_SendPaymentForm(
			MTP_flags((reqInfoId.isEmpty() ? SendFlag(0) : SendFlag::f_requested_info_id)
				| (shipOptId.isEmpty() ? SendFlag(0) : SendFlag::f_shipping_option_id)
				| (tipAmount > 0 ? SendFlag::f_tip_amount : SendFlag(0))),
			MTP_long(formId),
			invoice,
			MTP_string(reqInfoId),
			MTP_string(shipOptId),
			creds,
			MTP_long(tipAmount)
		)).done([this, alive, capturedSession](
				const MTPpayments_PaymentResult &payResult) {
			if (!*alive || _session != capturedSession || !_session) {
				return;
			}
			payResult.match([&](const MTPDpayments_paymentResult &data) {
				capturedSession->api().applyUpdates(data.vupdates());
				ScheduleHistoryEmit();
				EmitEconomyActionResult(u"pay_form"_q, true);
			}, [&](const MTPDpayments_paymentVerificationNeeded &data) {
				QJsonObject extra;
				extra[u"url"_q] = qs(data.vurl());
				EmitEconomyActionResult(
					u"pay_form"_q,
					false,
					u"VERIFICATION_NEEDED"_q,
					extra);
			});
		}).fail([alive](const MTP::Error &error) {
			if (!*alive) {
				return;
			}
			EmitEconomyActionResult(u"pay_form"_q, false, error.type());
		}).send();
		return;
	}

	if (action == u"load_receipt"_q) {
		if (!HasValidPeerInput(peer) || msgId == 0) {
			QJsonObject out;
			out[u"peerId"_q] = QString::number(static_cast<qulonglong>(peerIdRaw));
			out[u"msgId"_q] = QString::number(msgId);
			out[u"error"_q] = u"INVALID_RECEIPT_TARGET"_q;
			PostJsonEvent("payment_receipt", ToUtf8Json(out));
			return;
		}
		_session->api().request(MTPpayments_GetPaymentReceipt(
			peer->input(),
			MTP_int(static_cast<int32_t>(msgId))
		)).done([this, alive, capturedSession, peerIdRaw, msgId](
				const MTPpayments_PaymentReceipt &result) {
			if (!*alive || _session != capturedSession || !_session) {
				return;
			}
			QJsonObject out;
			out[u"peerId"_q] = QString::number(static_cast<qulonglong>(peerIdRaw));
			out[u"msgId"_q] = QString::number(msgId);
			result.match([&](const MTPDpayments_paymentReceipt &d) {
				capturedSession->data().processUsers(d.vusers());
				out[u"isStars"_q] = false;
				out[u"date"_q] = static_cast<qint64>(d.vdate().v);
				out[u"botId"_q] = QString::number(d.vbot_id().v);
				out[u"providerId"_q] = QString::number(d.vprovider_id().v);
				out[u"title"_q] = qs(d.vtitle());
				out[u"description"_q] = qs(d.vdescription());
				out[u"currency"_q] = qs(d.vcurrency());
				out[u"totalAmount"_q] = static_cast<qint64>(
					d.vtotal_amount().v);
				out[u"tipAmount"_q] = static_cast<qint64>(
					d.vtip_amount().value_or_empty());
				out[u"credentialsTitle"_q] = qs(d.vcredentials_title());
				if (const auto sh = d.vshipping()) {
					out[u"shippingTitle"_q] = qs(sh->data().vtitle());
				}
			}, [&](const MTPDpayments_paymentReceiptStars &d) {
				capturedSession->data().processUsers(d.vusers());
				out[u"isStars"_q] = true;
				out[u"date"_q] = static_cast<qint64>(d.vdate().v);
				out[u"botId"_q] = QString::number(d.vbot_id().v);
				out[u"title"_q] = qs(d.vtitle());
				out[u"description"_q] = qs(d.vdescription());
				out[u"currency"_q] = qs(d.vcurrency());
				out[u"totalAmount"_q] = static_cast<qint64>(
					d.vtotal_amount().v);
				out[u"transactionId"_q] = qs(d.vtransaction_id());
			});
			PostJsonEvent("payment_receipt", ToUtf8Json(out));
		}).fail([alive, peerIdRaw, msgId](const MTP::Error &error) {
			if (!*alive) {
				return;
			}
			QJsonObject out;
			out[u"peerId"_q] = QString::number(static_cast<qulonglong>(peerIdRaw));
			out[u"msgId"_q] = QString::number(msgId);
			out[u"error"_q] = error.type();
			PostJsonEvent("payment_receipt", ToUtf8Json(out));
		}).send();
		return;
	}

	EmitEconomyActionResult(action, false, u"UNKNOWN_ACTION"_q);
}

void CoreBridgeController::PaidReactionAction(const std::string &jsonUtf8) {
	if (!_session) {
		return;
	}
	const auto doc = QJsonDocument::fromJson(QByteArray::fromStdString(jsonUtf8));
	const auto obj = doc.object();
	const auto action = obj.value(u"action"_q).toString();
	const auto peerIdRaw = ParseJsonU64(obj, u"peerId"_q);
	const auto msgId = ParseJsonI64(obj, u"msgId"_q);
	const auto count = std::max<int>(1, obj.value(u"count"_q).toInt(1));
	const auto privacyVal = obj.value(u"privacy"_q);
	const auto shownPeerIdRaw = ParseJsonU64(obj, u"shownPeerId"_q);

	auto *peer = ResolvePeerForBridge(_session, peerIdRaw);
	if (!HasValidPeerInput(peer) || msgId == 0) {
		EmitEconomyActionResult(
			action.isEmpty() ? u"paid_reaction"_q : action,
			false,
			peer ? u"PEER_ID_INVALID"_q : u"INVALID_TARGET"_q);
		return;
	}

	const auto privacyStr = privacyVal.isString()
		? privacyVal.toString()
		: QString();
	const bool isAnon = (privacyStr == u"anonymous"_q)
		|| (privacyVal.isBool() && privacyVal.toBool());
	const bool hasPrivacy = !privacyVal.isNull()
		&& !privacyVal.isUndefined()
		&& (!privacyVal.isString() || !privacyStr.isEmpty());

	MTPPaidReactionPrivacy privacyTL = MTP_paidReactionPrivacyDefault();
	if (isAnon) {
		privacyTL = MTP_paidReactionPrivacyAnonymous();
	} else if (privacyStr == u"peer"_q || shownPeerIdRaw != 0) {
		if (auto *shownPeer = ResolvePeerForBridge(_session, shownPeerIdRaw);
				HasValidPeerInput(shownPeer)) {
			privacyTL = MTP_paidReactionPrivacyPeer(shownPeer->input());
		}
	}

	const auto alive = _aliveToken;
	auto *capturedSession = _session;

	if (action == u"send"_q) {
		using Flag = MTPmessages_SendPaidReaction::Flag;
		const auto randomId = base::unixtime::mtproto_msg_id();
		_session->api().request(MTPmessages_SendPaidReaction(
			MTP_flags((hasPrivacy || shownPeerIdRaw != 0)
				? Flag::f_private
				: Flag(0)),
			peer->input(),
			MTP_int(static_cast<int32_t>(msgId)),
			MTP_int(count),
			MTP_long(randomId),
			privacyTL
		)).done([this, alive, capturedSession](const MTPUpdates &result) {
			if (!*alive || _session != capturedSession || !_session) {
				return;
			}
			capturedSession->api().applyUpdates(result);
			capturedSession->credits().load(true);
			ScheduleHistoryEmit();
			EmitEconomyActionResult(u"send_paid_reaction"_q, true);
		}).fail([alive](const MTP::Error &error) {
			if (!*alive) {
				return;
			}
			EmitEconomyActionResult(
				u"send_paid_reaction"_q,
				false,
				error.type());
		}).send();
		return;
	}

	if (action == u"toggle_privacy"_q) {
		_session->api().request(MTPmessages_TogglePaidReactionPrivacy(
			peer->input(),
			MTP_int(static_cast<int32_t>(msgId)),
			privacyTL
		)).done([this, alive, capturedSession](const MTPBool &) {
			if (!*alive || _session != capturedSession || !_session) {
				return;
			}
			ScheduleHistoryEmit();
			EmitEconomyActionResult(u"toggle_paid_reaction_privacy"_q, true);
		}).fail([alive](const MTP::Error &error) {
			if (!*alive) {
				return;
			}
			EmitEconomyActionResult(
				u"toggle_paid_reaction_privacy"_q,
				false,
				error.type());
		}).send();
		return;
	}

	EmitEconomyActionResult(action, false, u"UNKNOWN_ACTION"_q);
}

} // namespace FlutterBridge::detail
