#include "flutter_bridge/bridge_controller.h"

#include "api/api_websites.h"
#include "base/random.h"
#include "config.h"
#include "lang/lang_cloud_manager.h"
#include "lang/lang_instance.h"
#include "lang/lang_keys.h"
#include "main/main_app_config.h"
#include "main/main_session_settings.h"
#include "storage/localstorage.h"
#include "storage/storage_account.h"

namespace FlutterBridge::detail {

namespace {

rpl::lifetime gWebsitesLifetime;

void EmitWebsitesList(const Api::Websites::List &list) {
	QJsonArray arr;
	for (const auto &entry : list) {
		QJsonObject o;
		o[u"hash"_q] = QString::number(entry.hash);
		o[u"botId"_q] = QString::number(entry.bot->id.value);
		o[u"botName"_q] = entry.bot->name();
		o[u"botUsername"_q] = entry.bot->username();
		o[u"domain"_q] = entry.domain;
		o[u"browser"_q] = entry.browser;
		o[u"platform"_q] = entry.platform;
		o[u"ip"_q] = entry.ip;
		o[u"location"_q] = entry.location;
		o[u"active"_q] = entry.active;
		o[u"activeTime"_q] = static_cast<qint64>(entry.activeTime);
		arr.append(o);
	}
	QJsonObject out;
	out[u"websites"_q] = arr;
	FlutterBridge::PostJsonEvent("websites_state", ToUtf8Json(out));
}

} // namespace

void ResetAuthBridgeStateImpl() {
	gWebsitesLifetime.destroy();
}

void CoreBridgeController::LoadWebsites() {
	if (!_session) {
		return;
	}
	gWebsitesLifetime.destroy();
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	_session->api().websites().listValue(
	) | rpl::on_next([this, alive, capturedSession](
			const Api::Websites::List &list) {
		if (!*alive || _session != capturedSession) {
			return;
		}
		EmitWebsitesList(list);
	}, gWebsitesLifetime);
	_session->api().websites().reload();
}

void CoreBridgeController::TerminateWebsite(
		uint64_t hash,
		bool blockBot) {
	if (!_session) {
		return;
	}
	std::optional<uint64> hashOpt;
	if (hash != 0) {
		hashOpt = static_cast<uint64>(hash);
	}
	const auto q = QString::number(static_cast<qulonglong>(hash));
	UserData *botToBlock = nullptr;
	if (hashOpt && blockBot) {
		for (const auto &entry : _session->api().websites().list()) {
			if (entry.hash == *hashOpt) {
				botToBlock = entry.bot.get();
				break;
			}
		}
	}
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	_session->api().websites().requestTerminate(
		[this, alive, capturedSession, q](const MTPBool &) {
			if (!*alive || _session != capturedSession || !_session) {
				return;
			}
			EmitWebsitesList(_session->api().websites().list());
			QJsonObject res;
			res[u"ok"_q] = true;
			res[u"action"_q] = u"terminate_website"_q;
			res[u"hash"_q] = q;
			PostJsonEvent("security_action_result", ToUtf8Json(res));
		},
		[this, alive, q](const MTP::Error &error) {
			if (!*alive) {
				return;
			}
			QJsonObject res;
			res[u"ok"_q] = false;
			res[u"action"_q] = u"terminate_website"_q;
			res[u"hash"_q] = q;
			res[u"error"_q] = error.type();
			PostJsonEvent("security_action_result", ToUtf8Json(res));
		},
		hashOpt,
		botToBlock);
}

// ---------------------------------------------------------------------------
// Local Passcode Lock (Storage::Domain + Core::Application)
// ---------------------------------------------------------------------------

void CoreBridgeController::LoadPasscodeState() {
	EmitPasscodeState();
}

void CoreBridgeController::EmitPasscodeState() {
	const auto &local = Core::App().domain().local();
	QJsonObject out;
	out[u"hasPasscode"_q] = local.hasLocalPasscode();
	out[u"locked"_q] = Core::App().passcodeLocked();
	out[u"autoLockSeconds"_q] = Core::App().settings().autoLock();
	PostJsonEvent("passcode_state", ToUtf8Json(out));
}

void CoreBridgeController::SetLocalPasscode(
		const std::string &oldUtf8,
		const std::string &newUtf8) {
	if (!Core::App().domain().started() || Core::App().passcodeLocked()) {
		QJsonObject res;
		res[u"ok"_q] = false;
		res[u"error"_q] = u"Unlock the app before changing the local passcode"_q;
		PostJsonEvent("passcode_result", ToUtf8Json(res));
		return;
	}
	auto &local = Core::App().domain().local();
	std::optional<Storage::PasscodeVerification> verification;
	if (local.hasLocalPasscode()) {
		verification = local.verifyPasscode(QByteArray::fromStdString(oldUtf8));
		if (!verification) {
			QJsonObject res;
			res[u"ok"_q] = false;
			res[u"error"_q] = u"Incorrect current passcode"_q;
			PostJsonEvent("passcode_result", ToUtf8Json(res));
			return;
		}
	}
	const auto result = local.setPasscode(
		QByteArray::fromStdString(newUtf8),
		verification.value_or(Storage::PasscodeVerification()));
	QJsonObject res;
	res[u"ok"_q] = (result == Storage::SetPasscodeResult::Success);
	if (result == Storage::SetPasscodeResult::Success) {
		Core::App().localPasscodeChanged();
	} else if (result == Storage::SetPasscodeResult::NeedsVerification) {
		res[u"error"_q] = u"Current passcode verification required"_q;
	} else if (result == Storage::SetPasscodeResult::Failed) {
		res[u"error"_q] = u"Failed to update local passcode"_q;
	}
	EmitPasscodeState();
	PostJsonEvent("passcode_result", ToUtf8Json(res));
}

void CoreBridgeController::LockPasscode() {
	if (Core::App().domain().local().hasLocalPasscode()) {
		Core::App().lockByPasscode();
		EmitPasscodeState();
	}
}

void CoreBridgeController::UnlockPasscode(const std::string &passcodeUtf8) {
	// tryPasscode calls startWith() on cold unlock, which fires OnSessionChanged
	// and rotates _aliveToken before this callback runs.
	const auto alive = _controllerAliveToken;
	const bool started = Core::App().domain().tryPasscode(
		QByteArray::fromStdString(passcodeUtf8),
		[this, alive](bool correct) {
			if (!*alive) {
				return;
			}
			if (correct) {
				Core::App().unlockPasscode();
			}
			QJsonObject res;
			res[u"ok"_q] = correct;
			res[u"action"_q] = u"unlock"_q;
			if (!correct) {
				res[u"error"_q] = u"Incorrect passcode"_q;
			}
			PostJsonEvent("passcode_result", ToUtf8Json(res));
			EmitPasscodeState();
		});
	if (!started) {
		QJsonObject res;
		res[u"ok"_q] = false;
		res[u"action"_q] = u"unlock"_q;
		res[u"error"_q] = u"Checking passcode, please wait"_q;
		PostJsonEvent("passcode_result", ToUtf8Json(res));
	}
}

// ---------------------------------------------------------------------------
// Native Flutter Auth (QR + Phone + Code + SRP 2FA)
// ---------------------------------------------------------------------------

Main::Account *CoreBridgeController::EnsureAuthAccount() {
	auto &domain = Core::App().domain();
	if (!domain.started() || domain.accounts().empty()) {
		return nullptr;
	}
	Main::Account *account = &domain.active();
	if (account->sessionExists()) {
		// Re-use or add a fresh unauthorized account when adding a second account.
		for (const auto &entry : domain.accounts()) {
			if (entry.account && !entry.account->sessionExists()) {
				account = entry.account.get();
				break;
			}
		}
		if (account->sessionExists()) {
			if (static_cast<int>(domain.accounts().size()) >= domain.maxAccounts()) {
				QJsonObject st;
				st[u"step"_q] = u"error"_q;
				st[u"error"_q] = u"Account limit reached"_q;
				PostJsonEvent("auth_state", ToUtf8Json(st));
				return nullptr;
			}
			account = domain.add(MTP::Environment::Production).get();
		}
	}
	if (_authAccount != account || !_authApi) {
		_authLifetime.destroy();
		_authAccount = account;
		_authApi = std::make_unique<MTP::Sender>(&account->mtp());
		account->mtpUpdates(
		) | rpl::on_next([this](const MTPUpdates &updates) {
			const auto checkUpdate = [&](const MTPUpdate &u) {
				if (u.type() == mtpc_updateLoginToken) {
					if (_authRequestId) {
						_authForceRefresh = true;
					} else {
						_authRefreshTimer.cancel();
						AuthStartQr();
					}
				}
			};
			updates.match([&](const MTPDupdateShort &d) {
				checkUpdate(d.vupdate());
			}, [&](const MTPDupdates &d) {
				for (const auto &u : d.vupdates().v) {
					checkUpdate(u);
				}
			}, [&](const MTPDupdatesCombined &d) {
				for (const auto &u : d.vupdates().v) {
					checkUpdate(u);
				}
			}, [](const auto &) {});
		}, _authLifetime);
	}
	return account;
}

void CoreBridgeController::AuthStartQr() {
	auto *account = EnsureAuthAccount();
	if (!account || !_authApi) {
		return;
	}
	if (_authRequestId) {
		_authApi->request(base::take(_authRequestId)).cancel();
	}
	const auto alive = _aliveToken;
	_authRequestId = _authApi->request(MTPauth_ExportLoginToken(
		MTP_int(ApiId),
		MTP_string(ApiHash),
		MTP_vector<MTPlong>(0)
	)).done([this, alive, account](const MTPauth_LoginToken &result) {
		if (!*alive || _authAccount != account) return;
		HandleQrTokenResult(result, account);
	}).fail([this, alive, account](const MTP::Error &error) {
		if (!*alive || _authAccount != account) return;
		_authRequestId = 0;
		if (error.type() == u"SESSION_PASSWORD_NEEDED"_q) {
			RequestAuthPasswordState(account);
		} else if (base::take(_authForceRefresh)) {
			AuthStartQr();
		} else {
			QJsonObject st;
			st[u"step"_q] = u"error"_q;
			st[u"error"_q] = error.type();
			PostJsonEvent("auth_state", ToUtf8Json(st));
		}
	}).send();
}

void CoreBridgeController::HandleQrTokenResult(
		const MTPauth_LoginToken &result,
		Main::Account *account) {
	const auto alive = _aliveToken;
	result.match([&](const MTPDauth_loginToken &data) {
		_authRequestId = 0;
		const auto encoded = data.vtoken().v.toBase64(
			QByteArray::Base64UrlEncoding);
		const auto url = QString::fromLatin1("tg://login?token=" + encoded);
		const auto qr = Qr::Encode(url, Qr::Redundancy::Quartile);
		QString bits;
		bits.reserve(qr.size * qr.size);
		for (int i = 0; i < qr.size * qr.size; ++i) {
			bits.append(qr.values[i] ? QLatin1Char('1') : QLatin1Char('0'));
		}
		const auto left = std::max(
			static_cast<int>(data.vexpires().v - base::unixtime::now()),
			1);
		QJsonObject st;
		st[u"step"_q] = u"qr"_q;
		st[u"url"_q] = url;
		st[u"qrSize"_q] = qr.size;
		st[u"qrBits"_q] = bits;
		st[u"expiresIn"_q] = left;
		PostJsonEvent("auth_state", ToUtf8Json(st));

		if (base::take(_authForceRefresh)) {
			AuthStartQr();
		} else {
			_authRefreshTimer.callOnce(left * crl::time(1000));
		}
	}, [&](const MTPDauth_loginTokenMigrateTo &data) {
		const auto dcId = data.vdc_id().v;
		account->mtp().setMainDcId(dcId);
		_authRequestId = _authApi->request(MTPauth_ImportLoginToken(
			MTP_bytes(data.vtoken().v)
		)).done([this, alive, account](const MTPauth_LoginToken &inner) {
			if (!*alive || _authAccount != account) return;
			HandleQrTokenResult(inner, account);
		}).fail([this, alive, account](const MTP::Error &error) {
			if (!*alive || _authAccount != account) return;
			_authRequestId = 0;
			if (error.type() == u"SESSION_PASSWORD_NEEDED"_q) {
				RequestAuthPasswordState(account);
			} else {
				QJsonObject st;
				st[u"step"_q] = u"error"_q;
				st[u"error"_q] = error.type();
				PostJsonEvent("auth_state", ToUtf8Json(st));
			}
		}).toDC(dcId).send();
	}, [&](const MTPDauth_loginTokenSuccess &data) {
		_authRequestId = 0;
		FinishNativeAuth(data.vauthorization(), account);
	});
}

void CoreBridgeController::AuthSendPhone(const std::string &phoneUtf8) {
	_authRefreshTimer.cancel();
	auto *account = EnsureAuthAccount();
	if (!account || !_authApi) {
		return;
	}
	QString digits;
	for (const QChar ch : QString::fromStdString(phoneUtf8)) {
		if (ch.isDigit()) {
			digits.append(ch);
		}
	}
	if (digits.size() < 5) {
		QJsonObject st;
		st[u"step"_q] = u"phone"_q;
		st[u"error"_q] = u"Enter a valid phone number with country code"_q;
		PostJsonEvent("auth_state", ToUtf8Json(st));
		return;
	}
	_authPhone = digits;
	_authPhoneRetryDone = false;
	account->mtp().setUserPhone(_authPhone);
	SendAuthCodeRequest(account);
}

void CoreBridgeController::SendAuthCodeRequest(Main::Account *account) {
	if (!account || !_authApi) {
		return;
	}
	if (_authRequestId) {
		_authApi->request(base::take(_authRequestId)).cancel();
	}
	const auto alive = _aliveToken;
	_authRequestId = _authApi->request(MTPauth_SendCode(
		MTP_string(_authPhone),
		MTP_int(ApiId),
		MTP_string(ApiHash),
		MTP_codeSettings(
			MTP_flags(0),
			MTPVector<MTPbytes>(),
			MTPstring(),
			MTPBool())
	)).done([this, alive, account](const MTPauth_SentCode &result) {
		if (!*alive || _authAccount != account) return;
		_authRequestId = 0;
		result.match([&](const MTPDauth_sentCode &data) {
			_authPhoneHash = qba(data.vphone_code_hash());
			int codeLen = 5;
			data.vtype().match([&](const MTPDauth_sentCodeTypeApp &t) {
				codeLen = t.vlength().v;
			}, [&](const MTPDauth_sentCodeTypeSms &t) {
				codeLen = t.vlength().v;
			}, [&](const MTPDauth_sentCodeTypeCall &t) {
				codeLen = t.vlength().v;
			}, [&](const MTPDauth_sentCodeTypeFlashCall &) {
				codeLen = 5;
			}, [](const auto &) {});
			QJsonObject st;
			st[u"step"_q] = u"code"_q;
			st[u"phone"_q] = _authPhone;
			st[u"codeLength"_q] = codeLen;
			PostJsonEvent("auth_state", ToUtf8Json(st));
		}, [&](const MTPDauth_sentCodeSuccess &data) {
			FinishNativeAuth(data.vauthorization(), account);
		}, [&](const MTPDauth_sentCodePaymentRequired &) {
			QJsonObject st;
			st[u"step"_q] = u"phone"_q;
			st[u"error"_q] = u"SMS fee required; use QR login instead"_q;
			PostJsonEvent("auth_state", ToUtf8Json(st));
		});
	}).fail([this, alive, account](const MTP::Error &error) {
		if (!*alive || _authAccount != account) return;
		_authRequestId = 0;
		const auto type = error.type();
		if (!_authPhoneRetryDone && type.startsWith(u"PHONE_MIGRATE_"_q)) {
			bool ok = false;
			const auto dc = type.mid(14).toInt(&ok);
			if (ok && dc > 0) {
				_authPhoneRetryDone = true;
				account->mtp().setMainDcId(dc);
				SendAuthCodeRequest(account);
				return;
			}
		}
		QJsonObject st;
		st[u"step"_q] = u"phone"_q;
		st[u"error"_q] = type;
		PostJsonEvent("auth_state", ToUtf8Json(st));
	}).handleFloodErrors().send();
}

void CoreBridgeController::AuthSendCode(const std::string &codeUtf8) {
	auto *account = _authAccount;
	if (!account || !_authApi || _authPhone.isEmpty() || _authPhoneHash.isEmpty()) {
		return;
	}
	if (_authRequestId) {
		_authApi->request(base::take(_authRequestId)).cancel();
	}
	const auto code = QString::fromStdString(codeUtf8).trimmed();
	const auto alive = _aliveToken;
	_authRequestId = _authApi->request(MTPauth_SignIn(
		MTP_flags(MTPauth_SignIn::Flag::f_phone_code),
		MTP_string(_authPhone),
		MTP_bytes(_authPhoneHash),
		MTP_string(code),
		MTP_emailVerificationCode(MTP_string(QString()))
	)).done([this, alive, account](const MTPauth_Authorization &result) {
		if (!*alive || _authAccount != account) return;
		_authRequestId = 0;
		FinishNativeAuth(result, account);
	}).fail([this, alive, account](const MTP::Error &error) {
		if (!*alive || _authAccount != account) return;
		_authRequestId = 0;
		if (error.type() == u"SESSION_PASSWORD_NEEDED"_q) {
			RequestAuthPasswordState(account);
			return;
		}
		QJsonObject st;
		st[u"step"_q] = u"code"_q;
		st[u"phone"_q] = _authPhone;
		st[u"error"_q] = error.type();
		PostJsonEvent("auth_state", ToUtf8Json(st));
	}).handleFloodErrors().send();
}

void CoreBridgeController::AuthResendCode() {
	auto *account = _authAccount;
	if (!account || !_authApi || _authPhone.isEmpty() || _authPhoneHash.isEmpty()) {
		return;
	}
	const auto alive = _aliveToken;
	_authApi->request(MTPauth_ResendCode(
		MTP_flags(0),
		MTP_string(_authPhone),
		MTP_bytes(_authPhoneHash),
		MTPstring()
	)).done([this, alive, account](const MTPauth_SentCode &result) {
		if (!*alive || _authAccount != account) return;
		result.match([&](const MTPDauth_sentCode &data) {
			_authPhoneHash = qba(data.vphone_code_hash());
			QJsonObject st;
			st[u"step"_q] = u"code"_q;
			st[u"phone"_q] = _authPhone;
			st[u"info"_q] = u"Verification code resent"_q;
			PostJsonEvent("auth_state", ToUtf8Json(st));
		}, [&](const MTPDauth_sentCodeSuccess &data) {
			FinishNativeAuth(data.vauthorization(), account);
		}, [](const auto &) {});
	}).fail([this, alive](const MTP::Error &error) {
		if (!*alive) return;
		QJsonObject st;
		st[u"step"_q] = u"code"_q;
		st[u"phone"_q] = _authPhone;
		st[u"error"_q] = error.type();
		PostJsonEvent("auth_state", ToUtf8Json(st));
	}).send();
}

void CoreBridgeController::RequestAuthPasswordState(Main::Account *account) {
	if (!account || !_authApi) {
		return;
	}
	if (_authRequestId) {
		_authApi->request(base::take(_authRequestId)).cancel();
	}
	const auto alive = _aliveToken;
	_authRequestId = _authApi->request(MTPaccount_GetPassword(
	)).done([this, alive, account](const MTPaccount_Password &result) {
		if (!*alive || _authAccount != account) return;
		_authRequestId = 0;
		result.match([&](const MTPDaccount_password &data) {
			base::RandomAddSeed(bytes::make_span(data.vsecure_random().v));
			_authPwdState = Core::ParseCloudPasswordState(data);
			QJsonObject st;
			st[u"step"_q] = u"password"_q;
			st[u"hint"_q] = _authPwdState.hint;
			PostJsonEvent("auth_state", ToUtf8Json(st));
		});
	}).fail([this, alive](const MTP::Error &error) {
		if (!*alive) return;
		_authRequestId = 0;
		QJsonObject st;
		st[u"step"_q] = u"error"_q;
		st[u"error"_q] = error.type();
		PostJsonEvent("auth_state", ToUtf8Json(st));
	}).send();
}

void CoreBridgeController::AuthSendPassword(const std::string &passwordUtf8) {
	auto *account = _authAccount;
	if (!account || !_authApi || !_authPwdState.mtp.request) {
		return;
	}
	const auto pwdBytes = QByteArray::fromStdString(passwordUtf8);
	const auto pwdHash = Core::ComputeCloudPasswordHash(
		_authPwdState.mtp.request.algo,
		bytes::make_span(pwdBytes));
	const auto check = Core::ComputeCloudPasswordCheck(
		_authPwdState.mtp.request,
		pwdHash);
	if (!check) {
		QJsonObject st;
		st[u"step"_q] = u"password"_q;
		st[u"hint"_q] = _authPwdState.hint;
		st[u"error"_q] = u"Failed to compute password check"_q;
		PostJsonEvent("auth_state", ToUtf8Json(st));
		return;
	}
	if (_authRequestId) {
		_authApi->request(base::take(_authRequestId)).cancel();
	}
	const auto alive = _aliveToken;
	_authRequestId = _authApi->request(MTPauth_CheckPassword(
		check.result
	)).done([this, alive, account](const MTPauth_Authorization &result) {
		if (!*alive || _authAccount != account) return;
		_authRequestId = 0;
		FinishNativeAuth(result, account);
	}).fail([this, alive, account](const MTP::Error &error) {
		if (!*alive || _authAccount != account) return;
		_authRequestId = 0;
		if (error.type() == u"SRP_ID_INVALID"_q) {
			RequestAuthPasswordState(account);
			return;
		}
		QJsonObject st;
		st[u"step"_q] = u"password"_q;
		st[u"hint"_q] = _authPwdState.hint;
		st[u"error"_q] = error.type();
		PostJsonEvent("auth_state", ToUtf8Json(st));
	}).handleFloodErrors().send();
}

void CoreBridgeController::AuthCancel() {
	_authRefreshTimer.cancel();
	if (_authApi && _authRequestId) {
		_authApi->request(base::take(_authRequestId)).cancel();
	}
	_authForceRefresh = false;
	_authLifetime.destroy();
	_authApi.reset();
	auto *stale = base::take(_authAccount);
	_authPwdState = {};
	_authPhone.clear();
	_authPhoneHash.clear();
	if (stale
			&& !stale->sessionExists()
			&& Core::App().domain().started()
			&& Core::App().domain().accountsAuthedCount() > 0) {
		auto &domain = Core::App().domain();
		if (&domain.active() == stale) {
			Main::Account *fallback = domain.maybeLastOrSomeAuthedAccount();
			if (!fallback || fallback == stale || !fallback->sessionExists()) {
				fallback = nullptr;
				for (const auto &entry : domain.accounts()) {
					if (entry.account
							&& entry.account.get() != stale
							&& entry.account->sessionExists()) {
						fallback = entry.account.get();
						break;
					}
				}
			}
			if (fallback) {
				domain.activate(fallback);
			}
		}
		if (&domain.active() != stale) {
			stale->logOut();
			domain.removeRedundantAccounts();
		}
		EmitAccountsList();
	}
}

void CoreBridgeController::FinishNativeAuth(
		const MTPauth_Authorization &auth,
		Main::Account *account) {
	if (!account || !_authApi) {
		return;
	}
	const auto alive = _aliveToken;
	auth.match([&](const MTPDauth_authorization &data) {
		if (data.vuser().type() != mtpc_user
				|| !data.vuser().c_user().is_self()) {
			QJsonObject st;
			st[u"step"_q] = u"error"_q;
			st[u"error"_q] = u"Invalid authorization user"_q;
			PostJsonEvent("auth_state", ToUtf8Json(st));
			return;
		}
		const auto user = data.vuser();
		const auto userId = UserId(user.c_user().vid());
		for (const auto &[index, existing] : Core::App().domain().accounts()) {
			const auto raw = existing.get();
			if (const auto sess = raw->maybeSession()) {
				if (raw->mtp().environment() == account->mtp().environment()
						&& sess->userId() == userId) {
					AuthCancel();
					Core::App().domain().activate(raw);
					Local::sync();
					QJsonObject st;
					st[u"step"_q] = u"authorized"_q;
					PostJsonEvent("auth_state", ToUtf8Json(st));
					EmitAccountsList();
					return;
				}
			}
		}
		_authRequestId = _authApi->request(MTPmessages_GetDialogFilters(
		)).done([this, alive, account, user](const MTPmessages_DialogFilters &result) {
			if (!*alive) return;
			if (_authAccount == account) {
				_authRequestId = 0;
			}
			bool stillExists = false;
			for (const auto &[_, existing] : Core::App().domain().accounts()) {
				if (existing.get() == account) {
					stillExists = true;
					break;
				}
			}
			if (!stillExists || account->sessionExists()) return;
			const auto &d = result.data();
			auto settings = std::make_unique<Main::SessionSettings>();
			const auto hasFilters = ranges::contains(
				d.vfilters().v,
				mtpc_dialogFilter,
				&MTPDialogFilter::type);
			settings->setDialogsFiltersEnabled(hasFilters);
			account->createSession(user, std::move(settings));
			account->local().enforceModernStorageIdBots();
			account->local().writeMtpData();
			account->session().data().chatsFilters().setPreloaded(
				d.vfilters().v,
				d.is_tags_enabled());
			account->appConfig().refresh();
			Core::App().domain().activate(account);
		}).fail([this, alive, account, user](const MTP::Error &) {
			if (!*alive) return;
			if (_authAccount == account) {
				_authRequestId = 0;
			}
			bool stillExists = false;
			for (const auto &[_, existing] : Core::App().domain().accounts()) {
				if (existing.get() == account) {
					stillExists = true;
					break;
				}
			}
			if (!stillExists || account->sessionExists()) return;
			auto settings = std::make_unique<Main::SessionSettings>();
			account->createSession(user, std::move(settings));
			account->local().enforceModernStorageIdBots();
			account->local().writeMtpData();
			account->appConfig().refresh();
			Core::App().domain().activate(account);
		}).send();
	}, [&](const MTPDauth_authorizationSignUpRequired &) {
		QJsonObject st;
		st[u"step"_q] = u"error"_q;
		st[u"error"_q] = u"New account sign-up requires the Telegram mobile app"_q;
		PostJsonEvent("auth_state", ToUtf8Json(st));
	});
}

} // namespace FlutterBridge::detail
