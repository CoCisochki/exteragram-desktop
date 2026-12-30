#include "flutter_bridge/bridge_controller.h"
#include "flutter_bridge/settings/settings_internal.h"

#include "api/api_chat_links.h"
#include "api/api_global_privacy.h"
#include "api/api_peer_colors.h"
#include "api/api_ringtones.h"
#include "api/api_sensitive_content.h"
#include "api/api_user_names.h"
#include "chat_helpers/spellchecker_common.h"
#include "core/shortcuts.h"
#include "crl/crl_on_main.h"
#include "data/business/data_business_chatbots.h"
#include "data/business/data_business_common.h"
#include "data/business/data_business_info.h"
#include "data/business/data_shortcut_messages.h"
#include "data/components/passkeys.h"
#include "data/data_birthday.h"
#include "data/data_location.h"
#include "lang/lang_keys.h"
#include "mtproto/proxy_check.h"
#include "spellcheck/platform/platform_spellcheck.h"
#include "spellcheck/spellcheck_utils.h"
#include "storage/storage_account.h"
#include "ui/chat/chat_style.h"

#include <QtCore/QFile>
#include <QtCore/QFileInfo>
#include <QtCore/QMimeDatabase>
#include <QtGui/QKeySequence>

#include <cmath>
#include <cstring>

namespace FlutterBridge::detail {

namespace {

rpl::lifetime gSensitiveContentLifetime;
rpl::lifetime gPasskeysLifetime;

void EmitPrivacySettings(Main::Session *session) {
	if (!session) {
		return;
	}
	const auto &gp = session->api().globalPrivacy();
	QJsonObject out;
	out[u"archiveAndMute"_q] = gp.archiveAndMuteCurrent();
	out[u"hideReadTime"_q] = gp.hideReadTimeCurrent();
	out[u"newRequirePremium"_q] = gp.newRequirePremiumCurrent();
	out[u"newChargeStars"_q] = gp.newChargeStarsCurrent();
	PostJsonEvent("privacy_settings", ToUtf8Json(out));
}

} // namespace

void ResetSensitiveContentState() {
	gSensitiveContentLifetime.destroy();
}

void ResetPasskeysState() {
	gPasskeysLifetime.destroy();
}

void CoreBridgeController::UpdateProfile(const std::string &jsonUtf8) {
	if (!_session) {
		return;
	}
	const auto doc = QJsonDocument::fromJson(
		QByteArray::fromStdString(jsonUtf8));
	if (!doc.isObject()) {
		return;
	}
	const auto o = doc.object();
	const auto firstName = o.value(u"firstName"_q).toString().trimmed();
	const auto lastName = o.value(u"lastName"_q).toString().trimmed();
	const auto bio = o.value(u"bio"_q).toString();
	auto username = o.value(u"username"_q).toString().trimmed();
	if (username.startsWith(QLatin1Char('@'))) {
		username = username.mid(1);
	}
	if (firstName.isEmpty()) {
		QJsonObject err;
		err[u"ok"_q] = false;
		err[u"error"_q] = u"First name cannot be empty"_q;
		PostJsonEvent("profile_updated", ToUtf8Json(err));
		return;
	}

	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	using Flag = MTPaccount_UpdateProfile::Flag;
	_session->api().request(MTPaccount_UpdateProfile(
		MTP_flags(Flag::f_first_name | Flag::f_last_name | Flag::f_about),
		MTP_string(firstName),
		MTP_string(lastName),
		MTP_string(bio)
	)).done([this, alive, capturedSession, bio](const MTPUser &user) {
		if (!*alive || _session != capturedSession || !_session) {
			return;
		}
		_session->data().processUser(user);
		_session->user()->setAbout(bio);
		EmitSessionState();
		EmitPeerInfo();
		QJsonObject ok;
		ok[u"ok"_q] = true;
		PostJsonEvent("profile_updated", ToUtf8Json(ok));
	}).fail([this, alive, capturedSession](const MTP::Error &error) {
		if (!*alive || _session != capturedSession) {
			return;
		}
		QJsonObject err;
		err[u"ok"_q] = false;
		err[u"error"_q] = error.type();
		PostJsonEvent("profile_updated", ToUtf8Json(err));
	}).send();

	const auto selfUsername = _session->user()->username();
	if (username != selfUsername) {
		_session->api().request(MTPaccount_UpdateUsername(
			MTP_string(username)
		)).done([this, alive, capturedSession](const MTPUser &user) {
			if (!*alive || _session != capturedSession || !_session) {
				return;
			}
			_session->data().processUser(user);
			EmitSessionState();
			QJsonObject ok;
			ok[u"ok"_q] = true;
			PostJsonEvent("profile_updated", ToUtf8Json(ok));
		}).fail([this, alive, capturedSession](const MTP::Error &error) {
			if (!*alive || _session != capturedSession || !_session) {
				return;
			}
			QJsonObject err;
			err[u"ok"_q] = false;
			err[u"error"_q] = error.type();
			PostJsonEvent("profile_updated", ToUtf8Json(err));
		}).send();
	}
}

void CoreBridgeController::LoadPrivacy() {
	if (!_session) {
		return;
	}
	_session->api().authorizations().reload();
	_session->api().blockedPeers().reload();
	_session->api().selfDestruct().reload();
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	_session->api().globalPrivacy().reload([this, alive, capturedSession] {
		if (*alive && _session == capturedSession && _session) {
			EmitPrivacySettings(_session);
		}
	});
	_session->api().request(MTPaccount_GetAuthorizations()).done([
			this, alive, capturedSession](
			const MTPaccount_Authorizations &result) {
		if (!*alive || _session != capturedSession || !_session) {
			return;
		}
		_sessionRequestFlags.clear();
		for (const auto &auth : result.data().vauthorizations().v) {
			const auto &d = auth.data();
			const uint64_t h = d.is_current() ? 0ULL : d.vhash().v;
			_sessionRequestFlags[h] = std::make_pair(
				d.is_call_requests_disabled(),
				d.is_encrypted_requests_disabled());
		}
		EmitSessionsList(_session->api().authorizations().list());
	}).send();
	EmitSessionsList(_session->api().authorizations().list());
	EmitPrivacyTtl();
	EmitPrivacySettings(_session);
}

void CoreBridgeController::SetArchiveAndMute(bool enabled) {
	if (!_session) {
		return;
	}
	_session->api().globalPrivacy().updateArchiveAndMute(enabled);
	EmitPrivacySettings(_session);
}

void CoreBridgeController::TerminateSession(const std::string &hashStrUtf8) {
	if (!_session) {
		return;
	}
	const auto q = QString::fromStdString(hashStrUtf8).trimmed();
	std::optional<uint64> hashOpt;
	if (!q.isEmpty() && q != u"0"_q) {
		bool ok = false;
		const auto val = q.toULongLong(&ok);
		if (ok && val != 0) {
			hashOpt = val;
		}
	}
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	_session->api().authorizations().requestTerminate(
		[this, alive, capturedSession](const MTPBool &) {
			if (*alive && _session == capturedSession && _session) {
				_session->api().authorizations().reload();
			}
		},
		[](const MTP::Error &) {},
		hashOpt);
}

void CoreBridgeController::SetPeerBlocked(int64_t peerIdRaw, bool blocked) {
	if (!_session || peerIdRaw == 0) {
		return;
	}
	auto *peer = _session->data().peerLoaded(
		PeerId(static_cast<uint64>(peerIdRaw)));
	if (!peer) {
		return;
	}
	if (blocked) {
		_session->api().blockedPeers().block(peer);
	} else {
		_session->api().blockedPeers().unblock(peer);
	}
}

void CoreBridgeController::SetGlobalTtl(int32_t historyTtlSec, int32_t accountTtlDays) {
	if (!_session) {
		return;
	}
	if (historyTtlSec >= 0) {
		_session->api().selfDestruct().updateDefaultHistoryTTL(
			historyTtlSec);
	}
	if (accountTtlDays > 0) {
		_accountTtlDays = accountTtlDays;
		_session->api().selfDestruct().updateAccountTTL(accountTtlDays);
	}
	EmitPrivacyTtl();
}

void CoreBridgeController::Logout() {
	if (Core::App().passcodeLocked() || !_session) {
		Core::App().domain().resetWithForgottenPasscode();
		Core::App().unlockPasscode();
		EmitPasscodeState();
		EmitSessionState();
		EmitAccountsList();
		return;
	}
	_session->account().logOut();
	EmitSessionState();
}

void CoreBridgeController::UploadProfilePhoto(const std::string &pathUtf8) {
	if (!_session) {
		return;
	}
	QImage img(QString::fromStdString(pathUtf8));
	if (img.isNull()) {
		QJsonObject err;
		err[u"ok"_q] = false;
		err[u"error"_q] = u"Unable to read image"_q;
		PostJsonEvent("profile_photo_updated", ToUtf8Json(err));
		return;
	}
	const auto side = std::min(img.width(), img.height());
	if (img.width() != img.height() && side > 0) {
		img = img.copy(
			(img.width() - side) / 2,
			(img.height() - side) / 2,
			side,
			side);
	}
	if (img.width() > 1280 || img.height() > 1280) {
		img = img.scaled(
			1280,
			1280,
			Qt::KeepAspectRatio,
			Qt::SmoothTransformation);
	}
	img = img.convertToFormat(QImage::Format_ARGB32_Premultiplied);

	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	_session->api().peerPhoto().upload(
		_session->user(),
		{ .image = std::move(img) },
		[this, alive, capturedSession] {
			if (!*alive || _session != capturedSession || !_session) {
				return;
			}
			const auto rawId = static_cast<uint64>(_session->user()->id.value);
			_avatarViews.erase(rawId);
			_pendingAvatars.erase(rawId);
			_avatarOrder.erase(
				std::remove(_avatarOrder.begin(), _avatarOrder.end(), rawId),
				_avatarOrder.end());
			EmitSessionState();
			RequestAvatar(static_cast<int64_t>(rawId), 160);
			QJsonObject ok;
			ok[u"ok"_q] = true;
			PostJsonEvent("profile_photo_updated", ToUtf8Json(ok));
		});
}

void CoreBridgeController::ClearProfilePhoto() {
	if (!_session) {
		return;
	}
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	const auto photoId = _session->user()->userpicPhotoId();
	_session->api().request(MTPphotos_UpdateProfilePhoto(
		MTP_flags(0),
		MTPInputUser(), // bot
		MTP_inputPhotoEmpty()
	)).done([this, alive, capturedSession, photoId](const MTPphotos_Photo &) {
		if (!*alive || _session != capturedSession || !_session) {
			return;
		}
		const auto self = _session->user();
		self->setPhoto(MTP_userProfilePhotoEmpty());
		if (photoId != 0) {
			_session->storage().remove(
				Storage::UserPhotosRemoveOne(peerToUser(self->id), photoId));
		}
		const auto rawId = static_cast<uint64>(self->id.value);
		_avatarViews.erase(rawId);
		_pendingAvatars.erase(rawId);
		_avatarOrder.erase(
			std::remove(_avatarOrder.begin(), _avatarOrder.end(), rawId),
			_avatarOrder.end());
		EmitSessionState();
		QJsonObject ok;
		ok[u"ok"_q] = true;
		PostJsonEvent("profile_photo_updated", ToUtf8Json(ok));
	}).fail([this, alive, capturedSession](const MTP::Error &error) {
		if (!*alive || _session != capturedSession) {
			return;
		}
		QJsonObject err;
		err[u"ok"_q] = false;
		err[u"error"_q] = error.type();
		PostJsonEvent("profile_photo_updated", ToUtf8Json(err));
	}).send();
}

void CoreBridgeController::SetAutoLock(int32_t seconds) {
	const int clamped = std::clamp(static_cast<int>(seconds), 60, 86400);
	Core::App().settings().setAutoLock(clamped);
	Core::App().checkAutoLock(crl::now());
	Core::App().saveSettingsDelayed();
	EmitPasscodeState();
}

void CoreBridgeController::SensitiveContentAction(
		int32_t action,
		bool enabled) {
	if (!_session) {
		return;
	}
	auto &sc = _session->api().sensitiveContent();
	const auto emitState = [this, &sc] {
		QJsonObject out;
		out[u"enabled"_q] = sc.enabledCurrent();
		out[u"canChange"_q] = sc.canChangeCurrent();
		out[u"loaded"_q] = sc.loaded();
		PostJsonEvent("sensitive_content_state", ToUtf8Json(out));
	};
	if (action == 0) {
		gSensitiveContentLifetime.destroy();
		const auto alive = _aliveToken;
		auto *capturedSession = _session;
		rpl::combine(
			sc.enabled(),
			sc.canChange(),
			sc.loadedValue()
		) | rpl::on_next([this, alive, capturedSession](bool, bool, bool) {
			if (!*alive || _session != capturedSession || !_session) {
				return;
			}
			auto &cur = _session->api().sensitiveContent();
			QJsonObject out;
			out[u"enabled"_q] = cur.enabledCurrent();
			out[u"canChange"_q] = cur.canChangeCurrent();
			out[u"loaded"_q] = cur.loaded();
			PostJsonEvent("sensitive_content_state", ToUtf8Json(out));
		}, gSensitiveContentLifetime);
		sc.reload(true);
		emitState();
	} else {
		sc.update(enabled);
		emitState();
	}
}

void CoreBridgeController::GlobalPrivacyAction(const std::string &jsonUtf8) {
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
	auto &gp = _session->api().globalPrivacy();

	const auto emitState = [this, &gp] {
		QJsonObject out;
		out[u"archiveAndMute"_q] = gp.archiveAndMuteCurrent();
		out[u"hideReadTime"_q] = gp.hideReadTimeCurrent();
		out[u"unarchiveOnNew"_q] = static_cast<int>(
			gp.unarchiveOnNewMessageCurrent());
		out[u"requirePremium"_q] = gp.newRequirePremiumCurrent();
		out[u"chargeStars"_q] = gp.newChargeStarsCurrent();
		out[u"disallowedGiftsMask"_q] = static_cast<int>(
			gp.disallowedGiftTypesCurrent().value());
		PostJsonEvent("global_privacy_state", ToUtf8Json(out));
	};

	if (action == u"load"_q) {
		const auto alive = _aliveToken;
		auto *capturedSession = _session;
		gp.reload([this, alive, capturedSession] {
			if (!*alive || _session != capturedSession || !_session) {
				return;
			}
			auto &cur = _session->api().globalPrivacy();
			QJsonObject out;
			out[u"archiveAndMute"_q] = cur.archiveAndMuteCurrent();
			out[u"hideReadTime"_q] = cur.hideReadTimeCurrent();
			out[u"unarchiveOnNew"_q] = static_cast<int>(
				cur.unarchiveOnNewMessageCurrent());
			out[u"requirePremium"_q] = cur.newRequirePremiumCurrent();
			out[u"chargeStars"_q] = cur.newChargeStarsCurrent();
			out[u"disallowedGiftsMask"_q] = static_cast<int>(
				cur.disallowedGiftTypesCurrent().value());
			PostJsonEvent("global_privacy_state", ToUtf8Json(out));
		});
		emitState();
	} else if (action == u"set"_q) {
		if (o.contains(u"archiveAndMute"_q)) {
			gp.updateArchiveAndMute(o.value(u"archiveAndMute"_q).toBool());
		}
		if (o.contains(u"hideReadTime"_q)) {
			gp.updateHideReadTime(o.value(u"hideReadTime"_q).toBool());
		}
		if (o.contains(u"unarchiveOnNew"_q)) {
			const auto v = o.value(u"unarchiveOnNew"_q);
			auto mode = gp.unarchiveOnNewMessageCurrent();
			if (v.isString()) {
				const auto s = v.toString();
				if (s == u"none"_q) {
					mode = Api::UnarchiveOnNewMessage::None;
				} else if (s == u"not_in_folders_unmuted"_q) {
					mode = Api::UnarchiveOnNewMessage::NotInFoldersUnmuted;
				} else if (s == u"any_unmuted"_q) {
					mode = Api::UnarchiveOnNewMessage::AnyUnmuted;
				}
			} else {
				const int idx = v.toInt(0);
				if (idx == 0) {
					mode = Api::UnarchiveOnNewMessage::None;
				} else if (idx == 1) {
					mode = Api::UnarchiveOnNewMessage::NotInFoldersUnmuted;
				} else if (idx == 2) {
					mode = Api::UnarchiveOnNewMessage::AnyUnmuted;
				}
			}
			gp.updateUnarchiveOnNewMessage(mode);
		}
		if (o.contains(u"requirePremium"_q) || o.contains(u"chargeStars"_q)) {
			const bool req = o.value(u"requirePremium"_q).toBool(
				gp.newRequirePremiumCurrent());
			const int stars = std::max(
				0,
				o.value(u"chargeStars"_q).toInt(gp.newChargeStarsCurrent()));
			gp.updateMessagesPrivacy(req, stars);
		}
		if (o.contains(u"disallowedGiftsMask"_q)) {
			const auto mask = Api::DisallowedGiftTypes::Type(
				o.value(u"disallowedGiftsMask"_q).toInt(0));
			gp.updateDisallowedGiftTypes(
				Api::DisallowedGiftTypes::from_raw(mask));
		}
		emitState();
	}
}

void CoreBridgeController::PasskeysAction(const std::string &jsonUtf8) {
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
	auto &pk = _session->passkeys();

	const auto emitPasskeys = [this](const Data::Passkeys &p) {
		QJsonArray arr;
		for (const auto &entry : p.list()) {
			QJsonObject e;
			e[u"id"_q] = entry.id;
			e[u"name"_q] = entry.name;
			e[u"date"_q] = static_cast<qint64>(entry.date);
			e[u"lastUsageDate"_q] = static_cast<qint64>(entry.lastUsageDate);
			e[u"softwareEmojiId"_q] = QString::number(entry.softwareEmojiId);
			arr.append(e);
		}
		QJsonObject out;
		out[u"possible"_q] = p.possible();
		out[u"canRegister"_q] = p.canRegister();
		out[u"known"_q] = p.listKnown();
		out[u"passkeys"_q] = arr;
		PostJsonEvent("passkeys_state", ToUtf8Json(out));
	};

	if (action == u"load"_q) {
		gPasskeysLifetime.destroy();
		const auto alive = _aliveToken;
		auto *capturedSession = _session;
		pk.requestList() | rpl::on_next([this, alive, capturedSession, emitPasskeys] {
			if (!*alive || _session != capturedSession || !_session) {
				return;
			}
			emitPasskeys(_session->passkeys());
		}, gPasskeysLifetime);
		emitPasskeys(pk);
	} else if (action == u"delete"_q) {
		const auto id = o.value(u"id"_q).toString().trimmed();
		if (id.isEmpty()) {
			return;
		}
		const auto alive = _aliveToken;
		auto *capturedSession = _session;
		pk.deletePasskey(
			id,
			[this, alive, capturedSession, id, emitPasskeys] {
				if (!*alive || _session != capturedSession || !_session) {
					return;
				}
				emitPasskeys(_session->passkeys());
				QJsonObject res;
				res[u"ok"_q] = true;
				res[u"action"_q] = u"delete_passkey"_q;
				res[u"id"_q] = id;
				PostJsonEvent("security_action_result", ToUtf8Json(res));
			},
			[this, alive, capturedSession, id](QString err) {
				if (!*alive || _session != capturedSession || !_session) {
					return;
				}
				QJsonObject res;
				res[u"ok"_q] = false;
				res[u"action"_q] = u"delete_passkey"_q;
				res[u"id"_q] = id;
				res[u"error"_q] = err;
				PostJsonEvent("security_action_result", ToUtf8Json(res));
			});
	}
}

void ResetSettingsBridgeStateImpl() {
	ResetProxyChecksState();
	ResetSensitiveContentState();
	ResetPasskeysState();
	ResetBusinessState();
	ResetSpellcheckState();
	ResetDictLoaderState();
}

} // namespace FlutterBridge::detail


namespace FlutterBridge {

using detail::TryController;

void ResetSettingsAndAuthBridgeState() {
	detail::ResetSettingsBridgeStateImpl();
	detail::ResetAuthBridgeStateImpl();
}

void DispatchUpdateProfile(std::string jsonUtf8) {
	DispatchOnQtMain([jsonUtf8 = std::move(jsonUtf8)] {
		if (auto *c = TryController()) {
			c->UpdateProfile(jsonUtf8);
		}
	});
}

void DispatchLoadPrivacy() {
	DispatchOnQtMain([] {
		if (auto *c = TryController()) {
			c->LoadPrivacy();
		}
	});
}

void DispatchTerminateSession(std::string hashStrUtf8) {
	DispatchOnQtMain([hashStrUtf8 = std::move(hashStrUtf8)] {
		if (auto *c = TryController()) {
			c->TerminateSession(hashStrUtf8);
		}
	});
}

void DispatchSetPeerBlocked(int64_t peerIdRaw, bool blocked) {
	DispatchOnQtMain([peerIdRaw, blocked] {
		if (auto *c = TryController()) {
			c->SetPeerBlocked(peerIdRaw, blocked);
		}
	});
}

void DispatchSetGlobalTtl(int32_t historyTtlSec, int32_t accountTtlDays) {
	DispatchOnQtMain([historyTtlSec, accountTtlDays] {
		if (auto *c = TryController()) {
			c->SetGlobalTtl(historyTtlSec, accountTtlDays);
		}
	});
}

void DispatchLoadProxies() {
	DispatchOnQtMain([] {
		if (auto *c = TryController()) {
			c->LoadProxies();
		}
	});
}

void DispatchSaveProxy(std::string jsonUtf8) {
	DispatchOnQtMain([jsonUtf8 = std::move(jsonUtf8)] {
		if (auto *c = TryController()) {
			c->SaveProxy(jsonUtf8);
		}
	});
}

void DispatchDeleteProxy(int32_t index) {
	DispatchOnQtMain([index] {
		if (auto *c = TryController()) {
			c->DeleteProxy(index);
		}
	});
}

void DispatchLoadStorage() {
	DispatchOnQtMain([] {
		if (auto *c = TryController()) {
			c->LoadStorage();
		}
	});
}

void DispatchClearStorage() {
	DispatchOnQtMain([] {
		if (auto *c = TryController()) {
			c->ClearStorage();
		}
	});
}

void DispatchLoadLanguages() {
	DispatchOnQtMain([] {
		if (auto *c = TryController()) {
			c->LoadLanguages();
		}
	});
}

void DispatchSetLanguage(std::string langIdUtf8) {
	DispatchOnQtMain([langIdUtf8 = std::move(langIdUtf8)] {
		if (auto *c = TryController()) {
			c->SetLanguage(langIdUtf8);
		}
	});
}

void DispatchLogout() {
	DispatchOnQtMain([] {
		if (auto *c = TryController()) {
			c->Logout();
		}
	});
}

void DispatchUploadProfilePhoto(std::string pathUtf8) {
	DispatchOnQtMain([pathUtf8 = std::move(pathUtf8)] {
		if (auto *c = TryController()) {
			c->UploadProfilePhoto(pathUtf8);
		}
	});
}

void DispatchClearProfilePhoto() {
	DispatchOnQtMain([] {
		if (auto *c = TryController()) {
			c->ClearProfilePhoto();
		}
	});
}

void DispatchLoadNotifications() {
	DispatchOnQtMain([] {
		if (auto *c = TryController()) {
			c->LoadNotifications();
		}
	});
}

void DispatchSetNotificationSetting(std::string jsonUtf8) {
	DispatchOnQtMain([jsonUtf8 = std::move(jsonUtf8)] {
		if (auto *c = TryController()) {
			c->SetNotificationSetting(jsonUtf8);
		}
	});
}

void DispatchLoadExperimental() {
	DispatchOnQtMain([] {
		if (auto *c = TryController()) {
			c->LoadExperimental();
		}
	});
}

void DispatchSetExperimental(std::string idUtf8, int32_t value) {
	DispatchOnQtMain([idUtf8 = std::move(idUtf8), value] {
		if (auto *c = TryController()) {
			c->SetExperimental(idUtf8, value);
		}
	});
}

void DispatchAccountProfileAction(std::string jsonUtf8) {
	DispatchOnQtMain([jsonUtf8 = std::move(jsonUtf8)] {
		if (auto *c = TryController()) {
			c->AccountProfileAction(jsonUtf8);
		}
	});
}

void DispatchPeerNotifyAction(std::string jsonUtf8) {
	DispatchOnQtMain([jsonUtf8 = std::move(jsonUtf8)] {
		if (auto *c = TryController()) {
			c->PeerNotifyAction(jsonUtf8);
		}
	});
}

void DispatchRingtonesAction(std::string jsonUtf8) {
	DispatchOnQtMain([jsonUtf8 = std::move(jsonUtf8)] {
		if (auto *c = TryController()) {
			c->RingtonesAction(jsonUtf8);
		}
	});
}

void DispatchSessionSettingsAction(std::string jsonUtf8) {
	DispatchOnQtMain([jsonUtf8 = std::move(jsonUtf8)] {
		if (auto *c = TryController()) {
			c->SessionSettingsAction(jsonUtf8);
		}
	});
}

} // namespace FlutterBridge
