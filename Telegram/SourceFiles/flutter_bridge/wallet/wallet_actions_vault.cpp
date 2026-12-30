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

bool HandleWalletVaultAction(
		const WalletActionContext &ctx,
		Wallet::Session &w,
		const QJsonObject &o,
		const QString &action,
		const QString &passcode) {
	auto *capturedSession = ctx.session;
	const auto alive = ctx.alive;
	const auto isAlive = ctx.isAlive;
	const auto reloadState = ctx.reloadState;
	const auto emitResult = [emitRaw = ctx.emitRaw](
			bool ok,
			const QString &error = QString(),
			QJsonObject extra = QJsonObject()) {
		emitRaw(ok, error, std::move(extra));
	};

	const auto cloudPwdStr = o.value(u"cloudPassword"_q).toString();

	const auto parseWords = [&]() {
		std::vector<QString> words;
		const auto arr = o.value(u"words"_q).toArray();
		if (!arr.isEmpty()) {
			for (const auto &v : arr) {
				const auto s = v.toString().trimmed();
				if (!s.isEmpty()) words.push_back(s);
			}
		} else {
			const auto phrase = o.value(u"phrase"_q).toString().trimmed();
			for (const auto &part : phrase.split(QRegularExpression(u"\\s+"_q), Qt::SkipEmptyParts)) {
				words.push_back(part);
			}
		}
		return words;
	};

	if (action == u"refresh"_q) {
		w.ensureLoaded();
		w.refreshState();
		w.refreshHistory();
		w.tonConnect().refreshSessions();
		reloadState();
		emitResult(true);
	} else if (action == u"load_more_history"_q) {
		w.loadMoreHistory();
		emitResult(true);
	} else if (action == u"load_more_collectibles"_q) {
		w.loadMoreCollectibles();
		emitResult(true);
	} else if (action == u"set_currency"_q) {
		const auto cur = (o.contains(u"currency"_q)
			? o.value(u"currency"_q).toString()
			: o.value(u"code"_q).toString()).trimmed();
		if (cur.isEmpty()) {
			emitResult(false, u"INVALID_CURRENCY"_q);
			return true;
		}
		w.rates().setCurrency(cur);
		reloadState();
		emitResult(true);
	} else if (action == u"wordlist_suggest"_q) {
		const auto prefix = o.value(u"prefix"_q).toString().trimmed();
		const int limit = std::clamp(o.value(u"limit"_q).toInt(8), 1, 32);
		const auto list = Wallet::WordlistSuggestions(prefix, limit);
		QJsonArray arr;
		for (const auto &word : list) {
			arr.append(word);
		}
		QJsonObject extra;
		extra[u"prefix"_q] = prefix;
		extra[u"suggestions"_q] = arr;
		PostJsonEvent("wallet_wordlist", ToUtf8Json(extra));
		emitResult(true, QString(), extra);
	} else if (action == u"create_new"_q) {
		ResolveCloudPassword(
			capturedSession,
			alive,
			cloudPwdStr,
			[isAlive, reloadState, alive, capturedSession, emitResult](
					std::optional<Core::CloudPasswordResult> pwd) {
				if (!isAlive()) return;
				auto &wallet = capturedSession->wallet();
				if (wallet.presence() == Wallet::Presence::Ready) {
					wallet.replaceWithNew(
						std::move(pwd),
						[isAlive, reloadState, alive, capturedSession, emitResult](Wallet::CustodyOutcome outcome) {
							if (!isAlive()) return;
							const bool writeFailed = (outcome == Wallet::CustodyOutcome::WriteFailed);
							QJsonObject ex;
							ex[u"writeFailed"_q] = writeFailed;
							emitResult(
								outcome == Wallet::CustodyOutcome::Installed,
								writeFailed
									? u"WRITE_FAILED"_q
									: (outcome == Wallet::CustodyOutcome::Cancelled ? u"CANCELLED"_q : QString()),
								ex);
							reloadState();
						},
						[emitResult](const QString &err) { emitResult(false, err); });
				} else if (wallet.presence() == Wallet::Presence::Missing) {
					if (wallet.custodyBusy()) {
						emitResult(false, u"REPLACE_BUSY"_q);
						return;
					}
					using Flag = MTPwallet_replaceWallet::Flag;
					const auto checked = pwd && *pwd;
					capturedSession->api().request(MTPwallet_ReplaceWallet(
						MTP_flags(checked ? Flag::f_password : Flag(0)),
						MTP_inputWalletNew(),
						checked ? pwd->result : MTP_inputCheckPasswordEmpty()
					)).handleFloodErrors().done([isAlive, reloadState, alive, capturedSession, emitResult](
							const MTPWalletState &state) {
						if (!isAlive()) return;
						const auto update = MTP_updateWalletState(state);
						capturedSession->wallet().applyUpdate(update.c_updateWalletState());
						QJsonObject ex;
						ex[u"created"_q] = true;
						ex[u"writeFailed"_q] = false;
						emitResult(true, QString(), ex);
						reloadState();
					}).fail([isAlive, reloadState, alive, capturedSession, emitResult](
							const MTP::Error &error) {
						if (!isAlive()) return;
						emitResult(false, error.type());
					}).send();
				} else {
					emitResult(false, u"WALLET_NOT_READY"_q);
				}
			},
			[emitResult](QString err) { emitResult(false, err); });
	} else if (action == u"import_seed"_q) {
		auto words = parseWords();
		if (words.empty()) {
			emitResult(false, u"EMPTY_PHRASE"_q);
			return true;
		}
		ResolveCloudPassword(
			capturedSession,
			alive,
			cloudPwdStr,
			[isAlive, reloadState, alive, capturedSession, words = std::move(words), passcode, emitResult](
					std::optional<Core::CloudPasswordResult> pwd) mutable {
				if (!isAlive()) return;
				Wallet::KeyAuthorization auth{
					.install = MakeHeadlessCustodyInstaller(capturedSession, alive, passcode),
				};
				capturedSession->wallet().replaceWithImported(
					std::move(auth),
					std::move(words),
					std::move(pwd),
					[isAlive, reloadState, alive, capturedSession, emitResult](Wallet::CustodyOutcome outcome) {
						if (!isAlive()) return;
						if (outcome == Wallet::CustodyOutcome::Cancelled) {
							emitResult(false, u"CANCELLED"_q);
							return;
						}
						const bool writeFailed = (outcome == Wallet::CustodyOutcome::WriteFailed);
						QJsonObject ex;
						ex[u"writeFailed"_q] = writeFailed;
						emitResult(
							outcome == Wallet::CustodyOutcome::Installed,
							writeFailed ? u"WRITE_FAILED"_q : QString(),
							ex);
						reloadState();
					},
					[emitResult](const QString &err) { emitResult(false, err); });
			},
			[emitResult](QString err) { emitResult(false, err); });
	} else if (action == u"restore_phrase"_q) {
		auto words = parseWords();
		if (words.empty()) {
			emitResult(false, u"EMPTY_PHRASE"_q);
			return true;
		}
		AcquireHeadlessKeyAuth(
			capturedSession,
			alive,
			passcode,
			true,
			[isAlive, reloadState, alive, capturedSession, words = std::move(words), emitResult](
					Wallet::KeyAuthorization auth) mutable {
				if (!isAlive()) return;
				capturedSession->wallet().restoreFromPhrase(
					std::move(auth),
					std::move(words),
					[isAlive, reloadState, alive, capturedSession, emitResult]() {
						if (!isAlive()) return;
						emitResult(true);
						reloadState();
					},
					[emitResult](const QString &err) { emitResult(false, err); });
			},
			[emitResult](QString err) { emitResult(false, err); });
	} else if (action == u"restore_backup"_q) {
		ResolveCloudPassword(
			capturedSession,
			alive,
			cloudPwdStr,
			[isAlive, reloadState, alive, capturedSession, passcode, emitResult](
					std::optional<Core::CloudPasswordResult> pwd) mutable {
				if (!isAlive()) return;
				AcquireHeadlessKeyAuth(
					capturedSession,
					alive,
					passcode,
					true,
					[isAlive, reloadState, alive, capturedSession, pwd = std::move(pwd), emitResult](
							Wallet::KeyAuthorization auth) mutable {
						if (!isAlive()) return;
						capturedSession->wallet().restoreFromBackup(
							std::move(auth),
							std::move(pwd),
							[isAlive, reloadState, alive, capturedSession, emitResult]() {
								if (!isAlive()) return;
								emitResult(true);
								reloadState();
							},
							[emitResult](const QString &err) { emitResult(false, err); });
					},
					[emitResult](QString err) { emitResult(false, err); });
			},
			[emitResult](QString err) { emitResult(false, err); });
	} else if (action == u"reveal_phrase"_q) {
		ResolveCloudPassword(
			capturedSession,
			alive,
			cloudPwdStr,
			[isAlive, reloadState, alive, capturedSession, passcode, emitResult](
					std::optional<Core::CloudPasswordResult> pwd) mutable {
				if (!isAlive()) return;
				AcquireHeadlessKeyAuth(
					capturedSession,
					alive,
					passcode,
					false,
					[isAlive, reloadState, alive, capturedSession, pwd = std::move(pwd), emitResult](
							Wallet::KeyAuthorization auth) mutable {
						if (!isAlive()) return;
						capturedSession->wallet().revealPhrase(
							std::move(auth),
							std::move(pwd),
							[isAlive, reloadState, alive, capturedSession, emitResult](
									std::vector<QString> words,
									Wallet::CustodyOutcome) {
								if (!isAlive()) return;
								QJsonArray arr;
								for (const auto &word : words) arr.append(word);
								QJsonObject ex;
								ex[u"words"_q] = arr;
								PostJsonEvent("wallet_phrase", ToUtf8Json(ex));
								emitResult(true, QString(), ex);
							},
							[emitResult](const QString &err) { emitResult(false, err); });
					},
					[emitResult](QString err) { emitResult(false, err); });
			},
			[emitResult](QString err) { emitResult(false, err); });
	} else if (action == u"enable_backup"_q) {
		AcquireHeadlessKeyAuth(
			capturedSession,
			alive,
			passcode,
			false,
			[isAlive, reloadState, alive, capturedSession, emitResult](Wallet::KeyAuthorization auth) {
				if (!isAlive()) return;
				capturedSession->wallet().enableBackup(
					std::move(auth),
					[isAlive, reloadState, alive, capturedSession, emitResult]() {
						if (!isAlive()) return;
						emitResult(true);
						reloadState();
					},
					[emitResult](const QString &err) { emitResult(false, err); });
			},
			[emitResult](QString err) { emitResult(false, err); });
	} else if (action == u"disable_backup"_q) {
		ResolveCloudPassword(
			capturedSession,
			alive,
			cloudPwdStr,
			[isAlive, reloadState, alive, capturedSession, emitResult](
					std::optional<Core::CloudPasswordResult> pwd) {
				if (!isAlive()) return;
				capturedSession->wallet().disableBackup(
					std::move(pwd),
					[isAlive, reloadState, alive, capturedSession, emitResult]() {
						if (!isAlive()) return;
						emitResult(true);
						reloadState();
					},
					[emitResult](const QString &err) { emitResult(false, err); });
			},
			[emitResult](QString err) { emitResult(false, err); });
	} else if (action == u"unlock_vault"_q) {
		const bool remember = o.value(u"remember"_q).toBool(true);
		auto &vault = w.vault();
		const auto reading = vault.reading();
		if (reading.state == Wallet::KeyringReading::State::Read
				&& reading.keyring.wrap.kind == Wallet::VaultKind::Open) {
			const bool ok = vault.unlockOpen();
			if (ok) vault.setRetention(remember);
			reloadState();
			emitResult(ok, ok ? QString() : u"UNLOCK_FAILED"_q);
			return true;
		}
		if (reading.state != Wallet::KeyringReading::State::Read
				|| reading.keyring.wrap.kind != Wallet::VaultKind::Passcode) {
			emitResult(false, u"VAULT_UNAVAILABLE"_q);
			return true;
		}
		if (passcode.isEmpty()) {
			emitResult(false, u"PASSCODE_REQUIRED"_q);
			return true;
		}
		const auto epoch = vault.clearEpoch();
		Storage::DeriveOnWorker(
			BridgeVaultUnlockJob{
				.wrap = reading.keyring.wrap,
				.passcode = Wallet::SecureBytes(passcode.toUtf8()),
			},
			[isAlive, reloadState, alive, capturedSession, epoch, remember, emitResult](
					BridgeVaultUnlockJob &&job) {
				if (!isAlive()) return;
				auto &v = capturedSession->wallet().vault();
				if (!job.key || !v.current(capturedSession->uniqueId(), epoch)
						|| !v.unlockWith(std::move(*job.key), epoch)) {
					emitResult(false, u"WRONG_PASSCODE"_q);
					return;
				}
				v.setRetention(remember);
				reloadState();
				emitResult(true);
			});
	} else if (action == u"change_passcode"_q) {
		const auto oldPass = o.contains(u"oldPasscode"_q)
			? o.value(u"oldPasscode"_q).toString()
			: (o.contains(u"current"_q)
				? o.value(u"current"_q).toString()
				: o.value(u"currentPasscode"_q).toString());
		const auto newPass = o.contains(u"newPasscode"_q)
			? o.value(u"newPasscode"_q).toString()
			: o.value(u"updated"_q).toString();
		auto &vault = w.vault();
		auto &local = capturedSession->domain().local();
		const auto reading = vault.reading();

		if (local.hasPasscode() && !oldPass.isEmpty() && !newPass.isEmpty()) {
			Wallet::ChangeLocalPasscode(
				WalletState().guard.get(),
				Wallet::SecureBytes(oldPass.toUtf8()),
				newPass.toUtf8(),
				[isAlive, reloadState, alive, capturedSession, emitResult](Wallet::LocalPasscodeChangeResult res) {
					if (!isAlive()) return;
					const bool ok = (res == Wallet::LocalPasscodeChangeResult::Done);
					emitResult(ok, ok ? QString() : u"PASSCODE_CHANGE_FAILED"_q);
					if (ok) reloadState();
				});
			return true;
		}
		if (reading.state != Wallet::KeyringReading::State::Read) {
			emitResult(false, u"VAULT_UNAVAILABLE"_q);
			return true;
		}
		const auto rotateWithKey = [isAlive, reloadState, alive, capturedSession, newPass, emitResult](
				Wallet::VaultGrant grant,
				quint32 epoch) {
			if (!isAlive()) return;
			auto &v = capturedSession->wallet().vault();
			auto latest = v.reading();
			if (latest.state != Wallet::KeyringReading::State::Read) {
				emitResult(false, u"VAULT_UNAVAILABLE"_q);
				return;
			}
			const auto live = v.liveKeyring(std::move(latest.keyring));
			auto key = v.keyForRead(capturedSession->uniqueId(), epoch);
			if (!live.entries.empty() && !key) {
				emitResult(false, u"VAULT_LOCKED"_q);
				return;
			}
			auto prepared = newPass.isEmpty()
				? Wallet::PrepareVaultOpenWrap()
				: Wallet::PrepareVaultPasscodeWrap(newPass.toUtf8());
			if (!prepared) {
				emitResult(false, u"WRAP_PREPARE_FAILED"_q);
				return;
			}
			const auto rotation = Wallet::RotateDeviceKeyring(
				live,
				key ? std::move(*key) : Wallet::SecureBytes(),
				*prepared);
			if (!rotation || !Wallet::WriteDeviceKeyring(
					capturedSession->domain().local(),
					rotation->keyring)) {
				emitResult(false, u"KEYRING_WRITE_FAILED"_q);
				return;
			}
			v.clear();
			v.notifyProtectionChanged();
			if (newPass.isEmpty()) {
				Wallet::DropUnusedPasscode();
			}
			reloadState();
			emitResult(true);
		};
		if (reading.keyring.wrap.kind == Wallet::VaultKind::Open && !newPass.isEmpty()) {
			const auto epoch = vault.clearEpoch();
			if (!vault.unlockOpen()) {
				emitResult(false, u"VAULT_UNAVAILABLE"_q);
				return true;
			}
			rotateWithKey(vault.grant(capturedSession->uniqueId()), epoch);
		} else if (reading.keyring.wrap.kind == Wallet::VaultKind::Passcode && !oldPass.isEmpty()) {
			const auto epoch = vault.clearEpoch();
			Storage::DeriveOnWorker(
				BridgeVaultUnlockJob{
					.wrap = reading.keyring.wrap,
					.passcode = Wallet::SecureBytes(oldPass.toUtf8()),
				},
				[alive, capturedSession, isAlive, reloadState, epoch, rotateWithKey, emitResult](
						BridgeVaultUnlockJob &&job) {
					if (!isAlive()) return;
					auto &v = capturedSession->wallet().vault();
					if (!job.key || !v.current(capturedSession->uniqueId(), epoch)
							|| !v.unlockWith(std::move(*job.key), epoch)) {
						emitResult(false, u"WRONG_PASSCODE"_q);
						return;
					}
					rotateWithKey(v.grant(capturedSession->uniqueId()), epoch);
				});
		} else {
			emitResult(false, u"INVALID_PASSCODE_ARGS"_q);
		}
	} else if (action == u"reset_custody"_q) {
		w.resetCustodyAfterForgottenPasscode(
			[isAlive, reloadState, alive, capturedSession, emitResult](Wallet::CustodyResetResult res) {
				if (!isAlive()) return;
				const bool ok = (res == Wallet::CustodyResetResult::Done);
				emitResult(
					ok,
					ok ? QString()
						: (res == Wallet::CustodyResetResult::Refused
							? u"REFUSED"_q
							: u"FAILED"_q));
				if (ok) reloadState();
			});
	} else {
		return false;
	}
	return true;
}

void CoreBridgeController::WalletAction(const std::string &jsonUtf8) {
	if (!_session) {
		return;
	}
	const auto doc = QJsonDocument::fromJson(QByteArray::fromStdString(jsonUtf8));
	const auto o = doc.isObject() ? doc.object() : QJsonObject();
	const auto action = o.value(u"action"_q).toString();
	const auto alive = _aliveToken;
	auto *capturedSession = _session;

	const auto emitResult = [this, alive, capturedSession, action](
			bool ok,
			const QString &error = QString(),
			QJsonObject extra = QJsonObject()) {
		if (!*alive || _session != capturedSession || !_session) return;
		extra[u"ok"_q] = ok;
		extra[u"action"_q] = action;
		if (!error.isEmpty()) {
			extra[u"error"_q] = error;
		}
		PostJsonEvent("wallet_action_result", ToUtf8Json(extra));
	};

	try {
	if (!Wallet::Available(_session) && action != u"wordlist_suggest"_q) {
		emitResult(false, u"WALLET_UNAVAILABLE"_q);
		return;
	}

	auto &w = _session->wallet();
	const auto passcode = o.value(u"passcode"_q).toString();

	const WalletActionContext ctx{
		.session = capturedSession,
		.alive = alive,
		.isAlive = [this, alive, capturedSession] {
			return *alive && _session == capturedSession && _session != nullptr;
		},
		.reloadState = [this, alive, capturedSession] {
			if (*alive && _session == capturedSession && _session) {
				LoadWalletState();
			}
		},
		.emitRaw = emitResult,
	};
	if (HandleWalletVaultAction(ctx, w, o, action, passcode)) {
		return;
	}
	if (HandleWalletDefiAction(ctx, w, o, action, passcode)) {
		return;
	}
	emitResult(false, u"UNKNOWN_ACTION"_q);
	} catch (const std::exception &e) {
		LOG(("Wallet Bridge Error: WalletAction(%1) failed: %2"
			).arg(action, QString::fromUtf8(e.what())));
		emitResult(false, QString::fromUtf8(e.what()));
	} catch (...) {
		LOG(("Wallet Bridge Error: WalletAction(%1) failed: unknown exception"
			).arg(action));
		emitResult(false, u"INTERNAL_ERROR"_q);
	}
}

} // namespace FlutterBridge::detail
