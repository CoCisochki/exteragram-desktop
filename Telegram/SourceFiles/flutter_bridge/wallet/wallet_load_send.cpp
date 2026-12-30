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
#include "flutter_bridge/wallet/wallet_internal.h"

namespace FlutterBridge::detail {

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

} // namespace FlutterBridge::detail
