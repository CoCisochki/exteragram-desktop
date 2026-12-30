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

namespace {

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


} // namespace

bool IsSessionActive(Main::Session *session) {
	if (!session) {
		return false;
	}
	auto &domain = Core::App().domain();
	return domain.started() && domain.active().maybeSession() == session;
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


void ResetWalletBridgeStateImpl() {
	ResetWalletBridgeFor(nullptr);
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
	const auto abandon = [gen]() {
		auto &st = WalletState();
		if (st.pendingRefreshGen == gen) {
			st.pendingRefreshInFlight = false;
			st.pendingRefreshQueued = false;
			++st.pendingRefreshGen;
		}
	};
	const auto remaining = std::make_shared<int>(int(activeSessions.size()));
	const auto collected = std::make_shared<std::vector<PendingTonConnectEntry>>();
	const auto finishOne = [alive, session, gen, abandon, remaining, collected, onUpdated]() {
		if (!*alive || !IsSessionActive(session.get())) {
			abandon();
			return;
		}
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
		)).done([alive, session, gen, abandon, sInfo, now, collected, finishOne](
				const MTPwallet_TonConnectPending &result) {
			if (!*alive || !IsSessionActive(session.get())) {
				abandon();
				return;
			}
			if (WalletState().pendingRefreshGen != gen) return;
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
			const auto processWithKey = [alive, session, gen, abandon, sInfo, validReqs, collected, subDone](
					const Wallet::TonConnectKey &key) {
				if (!*alive || !IsSessionActive(session.get())) {
					abandon();
					return;
				}
				if (WalletState().pendingRefreshGen != gen) return;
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
						[alive, session, gen, abandon, sInfo, msgId, traceId, expires, owner, collected, subDone](
								Wallet::TonConnectAppRequest req) {
							if (!*alive || !IsSessionActive(session.get())) {
								abandon();
								return;
							}
							if (WalletState().pendingRefreshGen != gen) return;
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
									[alive, session, gen, abandon, entryPtr, collected, subDone](Wallet::FeeResult feeRes) {
										if (!*alive || !IsSessionActive(session.get())) {
											abandon();
											return;
										}
										if (WalletState().pendingRefreshGen != gen) return;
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
		Wallet::VaultAuthorization existingGrant) {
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


} // namespace FlutterBridge::detail
