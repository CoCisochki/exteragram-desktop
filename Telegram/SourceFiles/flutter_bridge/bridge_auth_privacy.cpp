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

using PrivacyKey = Api::UserPrivacy::Key;
using PrivacyOption = Api::UserPrivacy::Option;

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

namespace {

struct PrivacyKeyMapping {
	const char *name;
	PrivacyKey key;
};

constexpr PrivacyKeyMapping kPrivacyKeys[] = {
	{ "phone_number", PrivacyKey::PhoneNumber },
	{ "added_by_phone", PrivacyKey::AddedByPhone },
	{ "last_seen", PrivacyKey::LastSeen },
	{ "calls", PrivacyKey::Calls },
	{ "invites", PrivacyKey::Invites },
	{ "calls_p2p", PrivacyKey::CallsPeer2Peer },
	{ "forwards", PrivacyKey::Forwards },
	{ "profile_photo", PrivacyKey::ProfilePhoto },
	{ "voices", PrivacyKey::Voices },
	{ "about", PrivacyKey::About },
	{ "birthday", PrivacyKey::Birthday },
};

bool ParsePrivacyKey(const QString &name, PrivacyKey *out) {
	for (const auto &m : kPrivacyKeys) {
		if (name == QLatin1String(m.name)) {
			*out = m.key;
			return true;
		}
	}
	return false;
}

QString PrivacyKeyName(PrivacyKey key) {
	for (const auto &m : kPrivacyKeys) {
		if (m.key == key) {
			return QString::fromLatin1(m.name);
		}
	}
	return {};
}

QString PrivacyOptionName(PrivacyOption opt) {
	switch (opt) {
	case PrivacyOption::Everyone: return u"everyone"_q;
	case PrivacyOption::Contacts: return u"contacts"_q;
	case PrivacyOption::CloseFriends: return u"close_friends"_q;
	case PrivacyOption::Nobody: return u"nobody"_q;
	}
	return u"everyone"_q;
}

PrivacyOption ParsePrivacyOption(const QString &str) {
	if (str == u"contacts"_q) return PrivacyOption::Contacts;
	if (str == u"close_friends"_q) return PrivacyOption::CloseFriends;
	if (str == u"nobody"_q) return PrivacyOption::Nobody;
	return PrivacyOption::Everyone;
}

QJsonObject SerializeLocalStickerSet(
		const Data::StickersSet *set,
		bool isEmoji,
		std::optional<bool> isArchivedOverride = std::nullopt,
		std::optional<bool> isInstalledOverride = std::nullopt) {
	using Flag = Data::StickersSetFlag;
	const auto *thumbDoc = set->lookupThumbnailDocument();
	const auto thumbId = thumbDoc ? thumbDoc->id : set->thumbnailDocumentId;
	QJsonObject o;
	o[u"id"_q] = QString::number(static_cast<qulonglong>(set->id));
	o[u"accessHash"_q] = QString::number(static_cast<qulonglong>(set->accessHash));
	o[u"title"_q] = set->title;
	o[u"shortName"_q] = set->shortName;
	o[u"count"_q] = set->count;
	o[u"isEmoji"_q] = isEmoji || !!(set->flags & Flag::Emoji);
	o[u"isArchived"_q] = isArchivedOverride.value_or(!!(set->flags & Flag::Archived));
	o[u"isInstalled"_q] = isInstalledOverride.value_or(!!(set->flags & Flag::Installed));
	o[u"thumbDocId"_q] = QString::number(static_cast<qulonglong>(thumbId));
	return o;
}

} // namespace

// ---------------------------------------------------------------------------
// Privacy Rules (Api::UserPrivacy)
// ---------------------------------------------------------------------------

void CoreBridgeController::LoadPrivacyRules() {
	if (!_session) {
		return;
	}
	_privacyRulesLifetime.destroy();
	auto &up = _session->api().userPrivacy();
	for (const auto &m : kPrivacyKeys) {
		const auto key = m.key;
		up.value(key) | rpl::on_next([this, key](const Api::UserPrivacy::Rule &rule) {
			_privacyCache[key] = rule;
			EmitPrivacyRules();
		}, _privacyRulesLifetime);
		up.reload(key);
	}
	EmitPrivacyRules();
}

void CoreBridgeController::EmitPrivacyRules() {
	if (!_session) {
		return;
	}
	QJsonObject rulesObj;
	for (const auto &m : kPrivacyKeys) {
		const auto it = _privacyCache.find(m.key);
		if (it == _privacyCache.end()) {
			continue;
		}
		const auto &r = it->second;
		QJsonArray alwaysIds;
		QJsonArray alwaysNames;
		for (const auto &p : r.always.peers) {
			alwaysIds.append(QString::number(p->id.value));
			alwaysNames.append(p->name());
		}
		QJsonArray neverIds;
		QJsonArray neverNames;
		for (const auto &p : r.never.peers) {
			neverIds.append(QString::number(p->id.value));
			neverNames.append(p->name());
		}
		QJsonObject o;
		o[u"key"_q] = PrivacyKeyName(m.key);
		o[u"option"_q] = PrivacyOptionName(r.option);
		o[u"alwaysPeerIds"_q] = alwaysIds;
		o[u"alwaysNames"_q] = alwaysNames;
		o[u"neverPeerIds"_q] = neverIds;
		o[u"neverNames"_q] = neverNames;
		o[u"alwaysPremiums"_q] = r.always.premiums;
		o[u"alwaysMiniapps"_q] = r.always.miniapps;
		o[u"neverMiniapps"_q] = r.never.miniapps;
		rulesObj[PrivacyKeyName(m.key)] = o;
	}
	QJsonObject out;
	out[u"rules"_q] = rulesObj;
	PostJsonEvent("privacy_rules", ToUtf8Json(out));
}

void CoreBridgeController::SetPrivacyRule(const std::string &jsonUtf8) {
	if (!_session) {
		return;
	}
	const auto doc = QJsonDocument::fromJson(
		QByteArray::fromStdString(jsonUtf8));
	if (!doc.isObject()) {
		return;
	}
	const auto o = doc.object();
	PrivacyKey key;
	if (!ParsePrivacyKey(o.value(u"key"_q).toString(), &key)) {
		return;
	}
	Api::UserPrivacy::Rule rule;
	rule.option = ParsePrivacyOption(o.value(u"option"_q).toString());
	rule.always.premiums = o.value(u"alwaysPremiums"_q).toBool(false);
	rule.always.miniapps = o.value(u"alwaysMiniapps"_q).toBool(false);
	rule.never.miniapps = o.value(u"neverMiniapps"_q).toBool(false);

	const auto fillPeers = [&](const QJsonArray &arr, std::vector<not_null<PeerData*>> &dst) {
		for (const auto &v : arr) {
			bool ok = false;
			const auto rawId = v.toString().toULongLong(&ok);
			if (!ok || rawId == 0) {
				continue;
			}
			if (auto *peer = _session->data().peerLoaded(PeerId(rawId))) {
				dst.emplace_back(peer);
			}
		}
	};
	fillPeers(o.value(u"alwaysPeerIds"_q).toArray(), rule.always.peers);
	fillPeers(o.value(u"neverPeerIds"_q).toArray(), rule.never.peers);

	_session->api().userPrivacy().save(key, rule);
	_privacyCache[key] = rule;
	EmitPrivacyRules();
}

// ---------------------------------------------------------------------------
// 2FA Cloud Password (Api::CloudPassword)
// ---------------------------------------------------------------------------

void CoreBridgeController::LoadCloudPassword() {
	if (!_session) {
		return;
	}
	_cloudPasswordStateLifetime.destroy();
	auto &cp = _session->api().cloudPassword();
	cp.state() | rpl::on_next([this](const Core::CloudPasswordState &st) {
		EmitCloudPasswordState(st);
	}, _cloudPasswordStateLifetime);
	if (const auto cur = cp.stateCurrent()) {
		EmitCloudPasswordState(*cur);
	}
	cp.reload();
}

void CoreBridgeController::EmitCloudPasswordState(const Core::CloudPasswordState &st) {
	QJsonObject out;
	out[u"hasPassword"_q] = st.hasPassword;
	out[u"hasRecovery"_q] = st.hasRecovery;
	out[u"hint"_q] = st.hint;
	out[u"unconfirmedPattern"_q] = st.unconfirmedPattern;
	out[u"loginEmailPattern"_q] = st.loginEmailPattern;
	out[u"pendingResetDate"_q] = static_cast<qint64>(st.pendingResetDate);
	out[u"unknownAlgorithm"_q] = st.mtp.unknownAlgorithm;
	PostJsonEvent("cloud_password_state", ToUtf8Json(out));
}

void CoreBridgeController::SetCloudPassword(const std::string &jsonUtf8) {
	if (!_session) {
		return;
	}
	const auto doc = QJsonDocument::fromJson(
		QByteArray::fromStdString(jsonUtf8));
	if (!doc.isObject()) {
		return;
	}
	const auto o = doc.object();
	const auto oldPwd = o.value(u"oldPassword"_q).toString();
	const auto newPwd = o.value(u"newPassword"_q).toString();
	const auto hint = o.value(u"hint"_q).toString();
	const auto email = o.value(u"recoveryEmail"_q).toString().trimmed();
	const bool hasEmail = o.value(u"hasRecoveryEmail"_q).toBool(!email.isEmpty());

	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	auto emitted = std::make_shared<bool>(false);
	_session->api().cloudPassword().set(
		oldPwd,
		newPwd,
		hint,
		hasEmail,
		email
	) | rpl::on_next_error_done([this, alive, capturedSession, emitted](const Api::CloudPassword::SetOk &ok) {
		if (!*alive || _session != capturedSession) return;
		*emitted = true;
		QJsonObject res;
		res[u"ok"_q] = true;
		res[u"action"_q] = u"set"_q;
		res[u"unconfirmedEmailLengthCode"_q] = ok.unconfirmedEmailLengthCode;
		PostJsonEvent("cloud_password_result", ToUtf8Json(res));
	}, [this, alive, emitted](const QString &error) {
		if (!*alive || *emitted) return;
		*emitted = true;
		QJsonObject res;
		res[u"ok"_q] = false;
		res[u"action"_q] = u"set"_q;
		res[u"error"_q] = error;
		PostJsonEvent("cloud_password_result", ToUtf8Json(res));
	}, [this, alive, capturedSession, emitted] {
		if (!*alive || _session != capturedSession || *emitted) return;
		*emitted = true;
		QJsonObject res;
		res[u"ok"_q] = true;
		res[u"action"_q] = u"set"_q;
		PostJsonEvent("cloud_password_result", ToUtf8Json(res));
	}, _cloudPasswordActionLifetime);
}

void CoreBridgeController::ConfirmCloudEmail(const std::string &codeUtf8) {
	if (!_session) {
		return;
	}
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	auto emitted = std::make_shared<bool>(false);
	_session->api().cloudPassword().confirmEmail(
		QString::fromStdString(codeUtf8).trimmed()
	) | rpl::on_next_error_done([](rpl::no_value) {
	}, [this, alive, emitted](const QString &error) {
		if (!*alive || *emitted) return;
		*emitted = true;
		QJsonObject res;
		res[u"ok"_q] = false;
		res[u"action"_q] = u"confirm_email"_q;
		res[u"error"_q] = error;
		PostJsonEvent("cloud_password_result", ToUtf8Json(res));
	}, [this, alive, capturedSession, emitted] {
		if (!*alive || _session != capturedSession || *emitted) return;
		*emitted = true;
		QJsonObject res;
		res[u"ok"_q] = true;
		res[u"action"_q] = u"confirm_email"_q;
		PostJsonEvent("cloud_password_result", ToUtf8Json(res));
	}, _cloudPasswordActionLifetime);
}

void CoreBridgeController::ResendCloudEmail() {
	if (!_session) {
		return;
	}
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	auto emitted = std::make_shared<bool>(false);
	_session->api().cloudPassword().resendEmailCode(
	) | rpl::on_next_error_done([](rpl::no_value) {
	}, [this, alive, emitted](const QString &error) {
		if (!*alive || *emitted) return;
		*emitted = true;
		QJsonObject res;
		res[u"ok"_q] = false;
		res[u"action"_q] = u"resend_email"_q;
		res[u"error"_q] = error;
		PostJsonEvent("cloud_password_result", ToUtf8Json(res));
	}, [this, alive, capturedSession, emitted] {
		if (!*alive || _session != capturedSession || *emitted) return;
		*emitted = true;
		QJsonObject res;
		res[u"ok"_q] = true;
		res[u"action"_q] = u"resend_email"_q;
		PostJsonEvent("cloud_password_result", ToUtf8Json(res));
	}, _cloudPasswordActionLifetime);
}

void CoreBridgeController::ResetCloudPassword(bool cancel) {
	if (!_session) {
		return;
	}
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	auto emitted = std::make_shared<bool>(false);
	if (cancel) {
		_session->api().cloudPassword().cancelResetPassword(
		) | rpl::on_next_error_done([](rpl::no_value) {
		}, [this, alive, emitted](const QString &error) {
			if (!*alive || *emitted) return;
			*emitted = true;
			QJsonObject res;
			res[u"ok"_q] = false;
			res[u"action"_q] = u"cancel_reset"_q;
			res[u"error"_q] = error;
			PostJsonEvent("cloud_password_result", ToUtf8Json(res));
		}, [this, alive, capturedSession, emitted] {
			if (!*alive || _session != capturedSession || *emitted) return;
			*emitted = true;
			QJsonObject res;
			res[u"ok"_q] = true;
			res[u"action"_q] = u"cancel_reset"_q;
			PostJsonEvent("cloud_password_result", ToUtf8Json(res));
		}, _cloudPasswordActionLifetime);
	} else {
		_session->api().cloudPassword().resetPassword(
		) | rpl::on_next_error_done([this, alive, capturedSession, emitted](Api::CloudPassword::ResetRetryDate date) {
			if (!*alive || _session != capturedSession) return;
			*emitted = true;
			QJsonObject res;
			res[u"ok"_q] = false;
			res[u"action"_q] = u"reset"_q;
			res[u"retryDate"_q] = date;
			res[u"error"_q] = u"Password reset is rate-limited; try again later"_q;
			PostJsonEvent("cloud_password_result", ToUtf8Json(res));
		}, [this, alive, emitted](const QString &error) {
			if (!*alive || *emitted) return;
			*emitted = true;
			QJsonObject res;
			res[u"ok"_q] = false;
			res[u"action"_q] = u"reset"_q;
			res[u"error"_q] = error;
			PostJsonEvent("cloud_password_result", ToUtf8Json(res));
		}, [this, alive, capturedSession, emitted] {
			if (!*alive || _session != capturedSession || *emitted) return;
			*emitted = true;
			QJsonObject res;
			res[u"ok"_q] = true;
			res[u"action"_q] = u"reset"_q;
			PostJsonEvent("cloud_password_result", ToUtf8Json(res));
		}, _cloudPasswordActionLifetime);
	}
}

void CoreBridgeController::CloudPasswordExtra(const std::string &jsonUtf8) {
	if (!_session) {
		return;
	}
	const auto doc = QJsonDocument::fromJson(
		QByteArray::fromStdString(jsonUtf8));
	if (!doc.isObject()) {
		return;
	}
	const auto o = doc.object();
	const auto action = o.value(u"action"_q).toString();
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	auto &cp = _session->api().cloudPassword();

	if (action == u"set_email"_q) {
		const auto oldPwd = o.value(u"oldPassword"_q).toString();
		const auto email = o.contains(u"recoveryEmail"_q)
			? o.value(u"recoveryEmail"_q).toString().trimmed()
			: o.value(u"email"_q).toString().trimmed();
		auto emitted = std::make_shared<bool>(false);
		cp.setEmail(oldPwd, email) | rpl::on_next_error_done(
			[this, alive, capturedSession, emitted](
					const Api::CloudPassword::SetOk &ok) {
				if (!*alive || _session != capturedSession) return;
				*emitted = true;
				QJsonObject res;
				res[u"ok"_q] = true;
				res[u"action"_q] = u"set_email"_q;
				res[u"unconfirmedEmailLengthCode"_q]
					= ok.unconfirmedEmailLengthCode;
				PostJsonEvent("cloud_password_result", ToUtf8Json(res));
			}, [this, alive, emitted](const QString &error) {
				if (!*alive || *emitted) return;
				*emitted = true;
				QJsonObject res;
				res[u"ok"_q] = false;
				res[u"action"_q] = u"set_email"_q;
				res[u"error"_q] = error;
				PostJsonEvent("cloud_password_result", ToUtf8Json(res));
			}, [this, alive, capturedSession, emitted] {
				if (!*alive || _session != capturedSession || *emitted) return;
				*emitted = true;
				QJsonObject res;
				res[u"ok"_q] = true;
				res[u"action"_q] = u"set_email"_q;
				PostJsonEvent("cloud_password_result", ToUtf8Json(res));
			}, _cloudPasswordActionLifetime);
	} else if (action == u"clear_unconfirmed"_q) {
		cp.clearUnconfirmedPassword();
		cp.reload();
		QJsonObject res;
		res[u"ok"_q] = true;
		res[u"action"_q] = u"clear_unconfirmed"_q;
		PostJsonEvent("cloud_password_result", ToUtf8Json(res));
	} else if (action == u"request_recovery"_q) {
		auto emitted = std::make_shared<bool>(false);
		cp.requestPasswordRecovery() | rpl::on_next_error_done(
			[this, alive, capturedSession, emitted](const QString &pattern) {
				if (!*alive || _session != capturedSession) return;
				*emitted = true;
				QJsonObject res;
				res[u"ok"_q] = true;
				res[u"action"_q] = u"request_recovery"_q;
				res[u"emailPattern"_q] = pattern;
				PostJsonEvent("cloud_password_result", ToUtf8Json(res));
			}, [this, alive, emitted](const QString &error) {
				if (!*alive || *emitted) return;
				*emitted = true;
				QJsonObject res;
				res[u"ok"_q] = false;
				res[u"action"_q] = u"request_recovery"_q;
				res[u"error"_q] = error;
				PostJsonEvent("cloud_password_result", ToUtf8Json(res));
			}, [this, alive, capturedSession, emitted] {
				if (!*alive || _session != capturedSession || *emitted) return;
				*emitted = true;
				QJsonObject res;
				res[u"ok"_q] = true;
				res[u"action"_q] = u"request_recovery"_q;
				PostJsonEvent("cloud_password_result", ToUtf8Json(res));
			}, _cloudPasswordActionLifetime);
	} else if (action == u"recover"_q) {
		const auto code = o.value(u"code"_q).toString().trimmed();
		const auto newPwd = o.value(u"newPassword"_q).toString();
		const auto hint = o.contains(u"hint"_q)
			? o.value(u"hint"_q).toString()
			: o.value(u"newHint"_q).toString();
		auto emitted = std::make_shared<bool>(false);
		cp.recoverPassword(code, newPwd, hint) | rpl::on_next_error_done(
			[](rpl::no_value) {
			}, [this, alive, emitted](const QString &error) {
				if (!*alive || *emitted) return;
				*emitted = true;
				QJsonObject res;
				res[u"ok"_q] = false;
				res[u"action"_q] = u"recover"_q;
				res[u"error"_q] = error;
				PostJsonEvent("cloud_password_result", ToUtf8Json(res));
			}, [this, alive, capturedSession, emitted] {
				if (!*alive || _session != capturedSession || *emitted) return;
				*emitted = true;
				QJsonObject res;
				res[u"ok"_q] = true;
				res[u"action"_q] = u"recover"_q;
				PostJsonEvent("cloud_password_result", ToUtf8Json(res));
			}, _cloudPasswordActionLifetime);
	} else if (action == u"send_login_email_code"_q) {
		const auto email = o.value(u"email"_q).toString().trimmed();
		if (email.isEmpty()) {
			QJsonObject res;
			res[u"step"_q] = u"error"_q;
			res[u"error"_q] = u"EMAIL_EMPTY"_q;
			PostJsonEvent("login_email_state", ToUtf8Json(res));
			return;
		}
		if (!_loginEmailApi) {
			_loginEmailApi = std::make_unique<MTP::Sender>(&_session->mtp());
		}
		Api::RequestLoginEmailCode(
			*_loginEmailApi,
			email,
			[this, alive, capturedSession](int length, const QString &pattern) {
				if (!*alive || _session != capturedSession) return;
				QJsonObject res;
				res[u"step"_q] = u"code_sent"_q;
				res[u"length"_q] = length;
				res[u"pattern"_q] = pattern;
				res[u"error"_q] = QString();
				PostJsonEvent("login_email_state", ToUtf8Json(res));
			},
			[this, alive, capturedSession](const QString &error) {
				if (!*alive || _session != capturedSession) return;
				QJsonObject res;
				res[u"step"_q] = u"error"_q;
				res[u"error"_q] = error;
				PostJsonEvent("login_email_state", ToUtf8Json(res));
			});
	} else if (action == u"verify_login_email"_q) {
		const auto code = o.value(u"code"_q).toString().trimmed();
		if (code.isEmpty()) {
			QJsonObject res;
			res[u"step"_q] = u"error"_q;
			res[u"error"_q] = u"CODE_EMPTY"_q;
			PostJsonEvent("login_email_state", ToUtf8Json(res));
			return;
		}
		if (!_loginEmailApi) {
			_loginEmailApi = std::make_unique<MTP::Sender>(&_session->mtp());
		}
		Api::VerifyLoginEmail(
			*_loginEmailApi,
			code,
			[this, alive, capturedSession] {
				if (!*alive || _session != capturedSession) return;
				QJsonObject res;
				res[u"step"_q] = u"verified"_q;
				res[u"error"_q] = QString();
				PostJsonEvent("login_email_state", ToUtf8Json(res));
				if (_session) {
					_session->api().cloudPassword().reload();
				}
			},
			[this, alive, capturedSession](const QString &error) {
				if (!*alive || _session != capturedSession) return;
				QJsonObject res;
				res[u"step"_q] = u"error"_q;
				res[u"error"_q] = error;
				PostJsonEvent("login_email_state", ToUtf8Json(res));
			});
	}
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
	const auto alive = _aliveToken;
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

// ---------------------------------------------------------------------------
// Stickers & Custom Emoji Sets Manager
// ---------------------------------------------------------------------------

void CoreBridgeController::LoadStickerManager() {
	if (!_session) {
		return;
	}
	_session->api().updateStickers();
	_session->api().updateCustomEmoji();
	EmitStickerManager();

	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	_session->api().request(MTPmessages_GetArchivedStickers(
		MTP_flags(MTPmessages_GetArchivedStickers::Flags(0)),
		MTP_long(0),
		MTP_int(100)
	)).done([this, alive, capturedSession](const MTPmessages_ArchivedStickers &res) {
		if (!*alive || _session != capturedSession || !_session) return;
		auto &stickers = _session->data().stickers();
		QJsonArray arr;
		for (const auto &covered : res.data().vsets().v) {
			const auto set = stickers.feedSet(covered);
			arr.append(SerializeLocalStickerSet(
				set.get(),
				false,
				true,
				false));
		}
		_archivedStickerSetsCache = arr;
		EmitStickerManager();
	}).send();

	_session->api().request(MTPmessages_GetFeaturedStickers(
		MTP_long(0)
	)).done([this, alive, capturedSession](const MTPmessages_FeaturedStickers &res) {
		if (!*alive || _session != capturedSession || !_session) return;
		auto &stickers = _session->data().stickers();
		QJsonArray arr;
		res.match([&](const MTPDmessages_featuredStickers &d) {
			for (const auto &covered : d.vsets().v) {
				const auto set = stickers.feedSet(covered);
				arr.append(SerializeLocalStickerSet(
					set.get(),
					false,
					false,
					!!(set->flags & Data::StickersSetFlag::Installed)));
			}
		}, [](const auto &) {});
		_featuredStickerSetsCache = arr;
		EmitStickerManager();
	}).send();
}

void CoreBridgeController::EmitStickerManager() {
	if (!_session) {
		return;
	}
	using Flag = Data::StickersSetFlag;
	const auto &stickers = _session->data().stickers();
	const auto &sets = stickers.sets();

	bool requestedAny = false;
	QJsonArray installedStickers;
	for (const auto id : stickers.setsOrder()) {
		const auto it = sets.find(id);
		if (it != sets.end()) {
			const auto *set = it->second.get();
			if (set->flags & Flag::NotLoaded) {
				_session->api().scheduleStickerSetRequest(
					set->id,
					set->accessHash);
				requestedAny = true;
			}
			installedStickers.append(
				SerializeLocalStickerSet(set, false));
		}
	}
	QJsonArray installedEmoji;
	for (const auto id : stickers.emojiSetsOrder()) {
		const auto it = sets.find(id);
		if (it != sets.end()) {
			const auto *set = it->second.get();
			if (set->flags & Flag::NotLoaded) {
				_session->api().scheduleStickerSetRequest(
					set->id,
					set->accessHash);
				requestedAny = true;
			}
			installedEmoji.append(
				SerializeLocalStickerSet(set, true));
		}
	}
	if (requestedAny) {
		_session->api().requestStickerSets();
	}
	QJsonObject out;
	out[u"installedStickers"_q] = installedStickers;
	out[u"installedEmoji"_q] = installedEmoji;
	out[u"archivedStickers"_q] = _archivedStickerSetsCache;
	out[u"featuredStickers"_q] = _featuredStickerSetsCache;
	PostJsonEvent("sticker_manager", ToUtf8Json(out));
}

void CoreBridgeController::StickerSetAction(const std::string &jsonUtf8) {
	if (!_session) {
		return;
	}
	const auto doc = QJsonDocument::fromJson(
		QByteArray::fromStdString(jsonUtf8));
	if (!doc.isObject()) {
		return;
	}
	const auto o = doc.object();
	const auto action = o.value(u"action"_q).toString();
	const bool isEmoji = o.value(u"isEmoji"_q).toBool(false);
	const auto type = isEmoji
		? Data::StickersType::Emoji
		: Data::StickersType::Stickers;

	const auto alive = _aliveToken;
	auto *capturedSession = _session;

	if (action == u"install"_q) {
		const auto shortName = o.value(u"shortName"_q).toString().trimmed();
		const auto id = o.value(u"id"_q).toString().toULongLong();
		const auto accessHash = o.value(u"accessHash"_q).toString().toULongLong();
		MTPInputStickerSet input = !shortName.isEmpty()
			? MTP_inputStickerSetShortName(MTP_string(shortName))
			: MTP_inputStickerSetID(MTP_long(id), MTP_long(accessHash));
		_session->api().request(MTPmessages_InstallStickerSet(
			input,
			MTP_boolFalse()
		)).done([this, alive, capturedSession](const MTPmessages_StickerSetInstallResult &) {
			if (!*alive || _session != capturedSession || !_session) return;
			LoadStickerManager();
		}).fail([this, alive, capturedSession](const MTP::Error &error) {
			if (!*alive || _session != capturedSession) return;
			QJsonObject res;
			res[u"ok"_q] = false;
			res[u"action"_q] = u"install"_q;
			res[u"error"_q] = error.type();
			PostJsonEvent("sticker_set_result", ToUtf8Json(res));
		}).send();
	} else if (action == u"archive"_q) {
		const auto id = o.value(u"id"_q).toString().toULongLong();
		const auto accessHash = o.value(u"accessHash"_q).toString().toULongLong();
		_session->api().request(MTPmessages_InstallStickerSet(
			MTP_inputStickerSetID(MTP_long(id), MTP_long(accessHash)),
			MTP_boolTrue()
		)).done([this, alive, capturedSession](const MTPmessages_StickerSetInstallResult &) {
			if (!*alive || _session != capturedSession || !_session) return;
			LoadStickerManager();
		}).fail([this, alive, capturedSession](const MTP::Error &error) {
			if (!*alive || _session != capturedSession) return;
			QJsonObject res;
			res[u"ok"_q] = false;
			res[u"action"_q] = u"archive"_q;
			res[u"error"_q] = error.type();
			PostJsonEvent("sticker_set_result", ToUtf8Json(res));
		}).send();
	} else if (action == u"uninstall"_q) {
		const auto id = o.value(u"id"_q).toString().toULongLong();
		const auto accessHash = o.value(u"accessHash"_q).toString().toULongLong();
		_session->api().request(MTPmessages_UninstallStickerSet(
			MTP_inputStickerSetID(MTP_long(id), MTP_long(accessHash))
		)).done([this, alive, capturedSession](const MTPBool &) {
			if (!*alive || _session != capturedSession || !_session) return;
			LoadStickerManager();
		}).fail([this, alive, capturedSession](const MTP::Error &error) {
			if (!*alive || _session != capturedSession) return;
			QJsonObject res;
			res[u"ok"_q] = false;
			res[u"action"_q] = u"uninstall"_q;
			res[u"error"_q] = error.type();
			PostJsonEvent("sticker_set_result", ToUtf8Json(res));
		}).send();
	} else if (action == u"reorder"_q) {
		Data::StickersSetsOrder order;
		for (const auto &v : o.value(u"order"_q).toArray()) {
			bool ok = false;
			const auto id = v.toString().toULongLong(&ok);
			if (ok && id != 0) {
				order.push_back(id);
			}
		}
		if (!order.isEmpty()) {
			auto &stickers = _session->data().stickers();
			auto &orderRef = isEmoji
				? stickers.emojiSetsOrderRef()
				: stickers.setsOrderRef();
			orderRef = order;
			_session->api().saveStickerSets(
				order,
				Data::StickersSetsOrder(),
				type);
			EmitStickerManager();
		}
	}
}

// ---------------------------------------------------------------------------
// Add Contact (MTPcontacts_ImportContacts)
// ---------------------------------------------------------------------------

void CoreBridgeController::AddContact(const std::string &jsonUtf8) {
	if (!_session) {
		return;
	}
	const auto doc = QJsonDocument::fromJson(
		QByteArray::fromStdString(jsonUtf8));
	if (!doc.isObject()) {
		return;
	}
	const auto o = doc.object();
	const auto phone = o.value(u"phone"_q).toString().trimmed();
	const auto firstName = o.value(u"firstName"_q).toString().trimmed();
	const auto lastName = o.value(u"lastName"_q).toString().trimmed();
	if (phone.isEmpty() || firstName.isEmpty()) {
		QJsonObject err;
		err[u"ok"_q] = false;
		err[u"error"_q] = u"Phone and first name are required"_q;
		PostJsonEvent("contact_added", ToUtf8Json(err));
		return;
	}
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	_session->api().request(MTPcontacts_ImportContacts(
		MTP_vector<MTPInputContact>(
			1,
			MTP_inputPhoneContact(
				MTP_flags(0),
				MTP_long(base::RandomValue<uint64>()),
				MTP_string(phone),
				MTP_string(firstName),
				MTP_string(lastName),
				MTPTextWithEntities()))
	)).done([this, alive, capturedSession](const MTPcontacts_ImportedContacts &result) {
		if (!*alive || _session != capturedSession || !_session) return;
		_session->data().processUsers(result.data().vusers());
		_session->api().requestContacts();
		EmitContactsList();
		QJsonObject ok;
		ok[u"ok"_q] = !result.data().vimported().v.isEmpty();
		if (result.data().vimported().v.isEmpty()) {
			ok[u"error"_q] = u"User is not registered on Telegram"_q;
		}
		PostJsonEvent("contact_added", ToUtf8Json(ok));
	}).fail([this, alive](const MTP::Error &error) {
		if (!*alive) return;
		QJsonObject err;
		err[u"ok"_q] = false;
		err[u"error"_q] = error.type();
		PostJsonEvent("contact_added", ToUtf8Json(err));
	}).send();
}

} // namespace FlutterBridge::detail

namespace FlutterBridge {

using detail::TryController;

void DispatchLoadPrivacyRules() {
	DispatchOnQtMain([] { if (auto *c = TryController()) c->LoadPrivacyRules(); });
}

void DispatchSetPrivacyRule(std::string jsonUtf8) {
	DispatchOnQtMain([jsonUtf8 = std::move(jsonUtf8)] {
		if (auto *c = TryController()) c->SetPrivacyRule(jsonUtf8);
	});
}

void DispatchLoadCloudPassword() {
	DispatchOnQtMain([] { if (auto *c = TryController()) c->LoadCloudPassword(); });
}

void DispatchSetCloudPassword(std::string jsonUtf8) {
	DispatchOnQtMain([jsonUtf8 = std::move(jsonUtf8)] {
		if (auto *c = TryController()) c->SetCloudPassword(jsonUtf8);
	});
}

void DispatchConfirmCloudEmail(std::string codeUtf8) {
	DispatchOnQtMain([codeUtf8 = std::move(codeUtf8)] {
		if (auto *c = TryController()) c->ConfirmCloudEmail(codeUtf8);
	});
}

void DispatchResendCloudEmail() {
	DispatchOnQtMain([] { if (auto *c = TryController()) c->ResendCloudEmail(); });
}

void DispatchResetCloudPassword(bool cancel) {
	DispatchOnQtMain([cancel] { if (auto *c = TryController()) c->ResetCloudPassword(cancel); });
}

void DispatchLoadPasscodeState() {
	DispatchOnQtMain([] { if (auto *c = TryController()) c->LoadPasscodeState(); });
}

void DispatchSetLocalPasscode(std::string oldUtf8, std::string newUtf8) {
	DispatchOnQtMain([oldUtf8 = std::move(oldUtf8), newUtf8 = std::move(newUtf8)] {
		if (auto *c = TryController()) c->SetLocalPasscode(oldUtf8, newUtf8);
	});
}

void DispatchLockPasscode() {
	DispatchOnQtMain([] { if (auto *c = TryController()) c->LockPasscode(); });
}

void DispatchUnlockPasscode(std::string passcodeUtf8) {
	DispatchOnQtMain([passcodeUtf8 = std::move(passcodeUtf8)] {
		if (auto *c = TryController()) c->UnlockPasscode(passcodeUtf8);
	});
}

void DispatchAuthStartQr() {
	DispatchOnQtMain([] { if (auto *c = TryController()) c->AuthStartQr(); });
}

void DispatchAuthSendPhone(std::string phoneUtf8) {
	DispatchOnQtMain([phoneUtf8 = std::move(phoneUtf8)] {
		if (auto *c = TryController()) c->AuthSendPhone(phoneUtf8);
	});
}

void DispatchAuthSendCode(std::string codeUtf8) {
	DispatchOnQtMain([codeUtf8 = std::move(codeUtf8)] {
		if (auto *c = TryController()) c->AuthSendCode(codeUtf8);
	});
}

void DispatchAuthResendCode() {
	DispatchOnQtMain([] { if (auto *c = TryController()) c->AuthResendCode(); });
}

void DispatchAuthSendPassword(std::string passwordUtf8) {
	DispatchOnQtMain([passwordUtf8 = std::move(passwordUtf8)] {
		if (auto *c = TryController()) c->AuthSendPassword(passwordUtf8);
	});
}

void DispatchAuthCancel() {
	DispatchOnQtMain([] { if (auto *c = TryController()) c->AuthCancel(); });
}

void DispatchLoadStickerManager() {
	DispatchOnQtMain([] { if (auto *c = TryController()) c->LoadStickerManager(); });
}

void DispatchStickerSetAction(std::string jsonUtf8) {
	DispatchOnQtMain([jsonUtf8 = std::move(jsonUtf8)] {
		if (auto *c = TryController()) c->StickerSetAction(jsonUtf8);
	});
}

void DispatchAddContact(std::string jsonUtf8) {
	DispatchOnQtMain([jsonUtf8 = std::move(jsonUtf8)] {
		if (auto *c = TryController()) c->AddContact(jsonUtf8);
	});
}

} // namespace FlutterBridge
