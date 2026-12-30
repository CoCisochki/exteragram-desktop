#pragma once

#include "flutter_bridge/bridge_controller.h"

#include "base/flat_set.h"
#include "base/openssl_help.h"
#include "wallet/wallet_collectible_record.h"
#include "wallet/wallet_key_protection.h"
#include "wallet/wallet_session.h"
#include "wallet/wallet_ton_connect.h"
#include "wallet/wallet_unlock.h"
#include "wallet/wallet_vault.h"

#include <QByteArray>
#include <QJsonArray>
#include <QJsonObject>
#include <QObject>
#include <QString>

#include <cstdint>
#include <memory>
#include <optional>
#include <vector>

namespace FlutterBridge::detail {

bool IsSessionActive(Main::Session *session);

QString WalletPresenceString(Wallet::Presence p);
QString WalletCustodyModeString(Wallet::DeviceMode mode);
QString WalletTransferKindString(Wallet::TransferItem::Kind k);
QString WalletTransferStatusString(Wallet::TransferItem::Status s);
QString WalletNftKindString(Gram::NftKind k);
QString WalletTonConnectStatusString(Wallet::TonConnectSessionStatus s);
QString WalletSendErrorString(Wallet::SendError err);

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

WalletBridgeState &WalletState();
void ResetWalletBridgeFor(Wallet::Session *wallet);

uint64 EnsureWalletPreviewOwner(
	not_null<Main::Session*> session,
	Wallet::Session &wallet);

void RefreshPendingTonConnectRequests(
	not_null<Main::Session*> session,
	const std::shared_ptr<bool> &alive,
	Fn<void()> onUpdated);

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
	Fn<void(QString)> fail);

Wallet::CustodyInstaller MakeHeadlessCustodyInstaller(
	not_null<Main::Session*> session,
	const std::shared_ptr<bool> &alive,
	const QString &passcode,
	Wallet::VaultAuthorization existingGrant = nullptr);

void AcquireHeadlessKeyAuth(
	not_null<Main::Session*> session,
	const std::shared_ptr<bool> &alive,
	const QString &passcode,
	bool mayInstall,
	Fn<void(Wallet::KeyAuthorization)> done,
	Fn<void(QString)> fail);

void ResolveWalletDestination(
	Wallet::Session &wallet,
	const QString &destination,
	Fn<void(QString resolvedAddress, bool bounce)> done,
	Fn<void(QString error)> fail);

void EmitUnavailableWalletState();

struct WalletActionContext {
	Main::Session *session = nullptr;
	std::shared_ptr<bool> alive;
	Fn<bool()> isAlive;
	Fn<void()> reloadState;
	Fn<void(bool ok, const QString &error, QJsonObject extra)> emitRaw;
};

bool HandleWalletVaultAction(
	const WalletActionContext &ctx,
	Wallet::Session &w,
	const QJsonObject &o,
	const QString &action,
	const QString &passcode);

bool HandleWalletDefiAction(
	const WalletActionContext &ctx,
	Wallet::Session &w,
	const QJsonObject &o,
	const QString &action,
	const QString &passcode);

} // namespace FlutterBridge::detail
