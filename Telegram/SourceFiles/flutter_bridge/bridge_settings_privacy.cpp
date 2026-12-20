#include "flutter_bridge/bridge_controller.h"

#include "api/api_global_privacy.h"
#include "lang/lang_keys.h"

#include <cstring>

namespace FlutterBridge::detail {

namespace {

struct ExperimentalEntry {
	const char *category;
	const char *id;
};

constexpr ExperimentalEntry kExperimentalEntries[] = {
	{ "Chats", "forum-hide-chats-list" },
	{ "Chats", "dialogs-unread-on-top" },
	{ "Chats", "dialogs-mute-icon" },
	{ "Chats", "use-modern-chat-view" },
	{ "Messages", "use-small-msg-bubble-radius" },
	{ "Profile", "show-peer-id-below-about" },
	{ "Profile", "show-channel-joined-below-about" },
	{ "Stickers and emoji", "tabbed-panel-show-on-click" },
	{ "Stickers and emoji", "unlimited-recent-stickers" },
	{ "Media", "disable-autoplay-next" },
	{ "Media", "external-media-viewer" },
	{ "Media", "ffmpeg-multithread" },
	{ "Notifications", "hide-reply-button" },
	{ "Notifications", "custom-notification" },
	{ "Notifications", "gnotification" },
	{ "Interface", "fractional-scaling-enabled" },
	{ "Interface", "high-dpi-downscale" },
	{ "Interface", "freetype" },
	{ "Interface", "new-windows-size-as-first" },
	{ "System", "prefer-ipv6" },
	{ "System", "skip-url-scheme-register" },
	{ "System", "deadlock-detector" },
};

bool ParseNotifyScope(const QString &scope, Data::DefaultNotify *out) {
	if (scope == u"user"_q) {
		*out = Data::DefaultNotify::User;
		return true;
	} else if (scope == u"group"_q) {
		*out = Data::DefaultNotify::Group;
		return true;
	} else if (scope == u"broadcast"_q) {
		*out = Data::DefaultNotify::Broadcast;
		return true;
	}
	return false;
}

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
	}).fail([this, alive](const MTP::Error &error) {
		if (!*alive) {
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
		}).fail([this, alive](const MTP::Error &error) {
			if (!*alive) {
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

void CoreBridgeController::LoadProxies() {
	EmitProxiesState();
}

void CoreBridgeController::SaveProxy(const std::string &jsonUtf8) {
	const auto doc = QJsonDocument::fromJson(
		QByteArray::fromStdString(jsonUtf8));
	if (!doc.isObject()) {
		return;
	}
	const auto o = doc.object();
	auto &proxyCfg = Core::App().settings().proxy();

	if (o.contains(u"modeOnly"_q)) {
		const auto modeStr = o.value(u"mode"_q).toString();
		const auto settingsMode = (modeStr == u"system"_q)
			? MTP::ProxyData::Settings::System
			: ((modeStr == u"enabled"_q)
				? MTP::ProxyData::Settings::Enabled
				: MTP::ProxyData::Settings::Disabled);
		const auto idx = o.value(u"selectedIdx"_q).toInt(-1);
		auto selected = proxyCfg.selected();
		const auto &list = proxyCfg.list();
		if (idx >= 0 && idx < static_cast<int>(list.size())) {
			selected = list[idx];
		} else if (selected.type == MTP::ProxyData::Type::None
				&& !list.empty()) {
			selected = list.front();
		}
		Core::App().setCurrentProxy(selected, settingsMode);
		Core::App().saveSettingsDelayed();
		EmitProxiesState();
		return;
	}

	MTP::ProxyData entry;
	const auto typeStr = o.value(u"type"_q).toString().toLower();
	if (typeStr == u"http"_q) {
		entry.type = MTP::ProxyData::Type::Http;
	} else if (typeStr == u"mtproto"_q) {
		entry.type = MTP::ProxyData::Type::Mtproto;
	} else {
		entry.type = MTP::ProxyData::Type::Socks5;
	}
	entry.host = o.value(u"host"_q).toString().trimmed();
	entry.port = static_cast<uint32>(
		std::clamp(o.value(u"port"_q).toInt(1080), 1, 65535));
	entry.user = o.value(u"user"_q).toString();
	entry.password = o.value(u"password"_q).toString();
	if (entry.host.isEmpty()) {
		return;
	}
	proxyCfg.addToList(entry);
	const bool enableNow = o.value(u"enableNow"_q).toBool(true);
	if (enableNow) {
		Core::App().setCurrentProxy(
			entry,
			MTP::ProxyData::Settings::Enabled);
	}
	Core::App().saveSettingsDelayed();
	EmitProxiesState();
}

void CoreBridgeController::DeleteProxy(int32_t index) {
	auto &proxyCfg = Core::App().settings().proxy();
	const auto &list = proxyCfg.list();
	if (index < 0 || index >= static_cast<int>(list.size())) {
		return;
	}
	const auto target = list[index];
	const bool wasSelected = (proxyCfg.selected() == target);
	[[maybe_unused]] const auto removed = proxyCfg.removeFromList(target);
	if (wasSelected) {
		Core::App().setCurrentProxy(
			MTP::ProxyData{},
			MTP::ProxyData::Settings::System);
	}
	Core::App().saveSettingsDelayed();
	EmitProxiesState();
}

void CoreBridgeController::LoadStorage() {
	if (!_session) {
		return;
	}
	_storageStatsLifetime.destroy();
	rpl::combine(
		_session->data().cache().statsOnMain(),
		_session->data().cacheBigFile().statsOnMain()
	) | rpl::take(1) | rpl::on_next([this](
			Storage::Cache::Database::Stats &&st,
			Storage::Cache::Database::Stats &&stBig) {
		QJsonObject out;
		out[u"dbBytes"_q] = static_cast<qint64>(st.full.totalSize);
		out[u"mediaBytes"_q] = static_cast<qint64>(stBig.full.totalSize);
		out[u"totalBytes"_q] = static_cast<qint64>(
			st.full.totalSize + stBig.full.totalSize);
		out[u"itemCount"_q] = static_cast<qint64>(
			st.full.count + stBig.full.count);
		PostJsonEvent("storage_stats", ToUtf8Json(out));
	}, _storageStatsLifetime);
}

void CoreBridgeController::ClearStorage() {
	if (!_session) {
		return;
	}
	_session->data().cache().clear();
	_session->data().cacheBigFile().clear();
	Ui::Emoji::ClearIrrelevantCache();
	LoadStorage();
}

void CoreBridgeController::LoadLanguages() {
	auto &cm = Lang::CurrentCloudManager();
	_langListLifetime.destroy();
	cm.languageListChanged(
	) | rpl::on_next([this] {
		EmitLanguagesList();
	}, _langListLifetime);
	Lang::GetInstance().idChanges(
	) | rpl::on_next([this](const QString &) {
		EmitLanguagesList();
	}, _langListLifetime);
	cm.requestLanguageList();
	EmitLanguagesList();
}

void CoreBridgeController::SetLanguage(const std::string &langIdUtf8) {
	const auto id = QString::fromStdString(langIdUtf8).trimmed();
	if (id.isEmpty()) {
		return;
	}
	Lang::CurrentCloudManager().switchToLanguage(id);
	EmitLanguagesList();
}

void CoreBridgeController::EmitSessionsList(const Api::Authorizations::List &list) {
	QJsonArray arr;
	for (const auto &entry : list) {
		QJsonObject o;
		o[u"hash"_q] = QString::number(entry.hash);
		o[u"isCurrent"_q] = (entry.hash == 0);
		o[u"name"_q] = entry.name;
		o[u"info"_q] = entry.info;
		o[u"platform"_q] = entry.platform;
		o[u"system"_q] = entry.system;
		o[u"ip"_q] = entry.ip;
		o[u"location"_q] = entry.location;
		o[u"active"_q] = entry.active;
		o[u"activeTime"_q] = static_cast<qint64>(entry.activeTime);
		arr.append(o);
	}
	QJsonObject out;
	out[u"sessions"_q] = arr;
	PostJsonEvent("sessions_list", ToUtf8Json(out));
}

void CoreBridgeController::EmitBlockedList(const Api::BlockedPeers::Slice &slice) {
	if (!_session) {
		return;
	}
	QJsonArray arr;
	for (const auto &item : slice.list) {
		const auto peer = _session->data().peer(item.id);
		QJsonObject o;
		o[u"peerId"_q] = QString::number(peer->id.value);
		o[u"title"_q] = peer->name();
		o[u"username"_q] = peer->username();
		o[u"colorIndex"_q] = static_cast<int>(peer->colorIndex());
		o[u"initials"_q] = PeerInitials(peer->name());
		o[u"hasAvatar"_q] = peer->hasUserpic();
		arr.append(o);
	}
	QJsonObject out;
	out[u"total"_q] = slice.total;
	out[u"peers"_q] = arr;
	PostJsonEvent("blocked_list", ToUtf8Json(out));
}

void CoreBridgeController::EmitPrivacyTtl() {
	if (!_session) {
		return;
	}
	QJsonObject out;
	out[u"historyTtlSec"_q] = static_cast<int>(
		_session->api().selfDestruct().periodDefaultHistoryTTLCurrent());
	out[u"accountTtlDays"_q] = _accountTtlDays;
	PostJsonEvent("privacy_ttl", ToUtf8Json(out));
}

void CoreBridgeController::EmitProxiesState() {
	const auto &proxyCfg = Core::App().settings().proxy();
	const auto mode = proxyCfg.settings();
	const auto selected = proxyCfg.selected();
	QString modeStr = u"system"_q;
	if (mode == MTP::ProxyData::Settings::Enabled) {
		modeStr = u"enabled"_q;
	} else if (mode == MTP::ProxyData::Settings::Disabled) {
		modeStr = u"disabled"_q;
	}
	QJsonArray arr;
	int selectedIdx = -1;
	const auto &list = proxyCfg.list();
	for (int i = 0; i < static_cast<int>(list.size()); ++i) {
		const auto &entry = list[i];
		if (entry == selected) {
			selectedIdx = i;
		}
		QJsonObject o;
		o[u"type"_q] = (entry.type == MTP::ProxyData::Type::Http)
			? u"http"_q
			: ((entry.type == MTP::ProxyData::Type::Mtproto)
				? u"mtproto"_q
				: u"socks5"_q);
		o[u"host"_q] = entry.host;
		o[u"port"_q] = static_cast<int>(entry.port);
		o[u"user"_q] = entry.user;
		arr.append(o);
	}
	QJsonObject out;
	out[u"mode"_q] = modeStr;
	out[u"selectedIdx"_q] = selectedIdx;
	out[u"proxies"_q] = arr;
	PostJsonEvent("proxies_state", ToUtf8Json(out));
}

void CoreBridgeController::EmitLanguagesList() {
	const auto &cm = Lang::CurrentCloudManager();
	const auto currentId = Lang::LanguageIdOrDefault(Lang::GetInstance().id());
	QJsonArray arr;
	for (const auto &lang : cm.languageList()) {
		QJsonObject o;
		o[u"id"_q] = lang.id;
		o[u"name"_q] = lang.name;
		o[u"nativeName"_q] = lang.nativeName;
		o[u"isCurrent"_q] = (lang.id == currentId);
		arr.append(o);
	}
	QJsonObject out;
	out[u"currentId"_q] = currentId;
	out[u"languages"_q] = arr;
	PostJsonEvent("languages_list", ToUtf8Json(out));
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
	}).fail([this, alive](const MTP::Error &error) {
		if (!*alive) {
			return;
		}
		QJsonObject err;
		err[u"ok"_q] = false;
		err[u"error"_q] = error.type();
		PostJsonEvent("profile_photo_updated", ToUtf8Json(err));
	}).send();
}

void CoreBridgeController::LoadNotifications() {
	if (!_session) {
		return;
	}
	_session->data().notifySettings().loadExceptions();
	EmitNotificationsState();
}

void CoreBridgeController::EmitNotificationsState() {
	if (!_session) {
		return;
	}
	const auto &ns = _session->data().notifySettings();
	const auto serializeScope = [&](Data::DefaultNotify type) {
		const auto &exSet = ns.exceptions(type);
		QJsonArray exceptionsArr;
		int count = 0;
		for (const auto &peer : exSet) {
			if (count++ >= 80) {
				break;
			}
			QJsonObject p;
			p[u"peerId"_q] = QString::number(peer->id.value);
			p[u"title"_q] = peer->name();
			p[u"muted"_q] = ns.isMuted(peer);
			exceptionsArr.append(p);
		}
		QJsonObject scope;
		scope[u"enabled"_q] = !ns.isMuted(type);
		scope[u"exceptionsCount"_q] = static_cast<int>(exSet.size());
		scope[u"exceptions"_q] = exceptionsArr;
		return scope;
	};
	QJsonObject out;
	out[u"user"_q] = serializeScope(Data::DefaultNotify::User);
	out[u"group"_q] = serializeScope(Data::DefaultNotify::Group);
	out[u"broadcast"_q] = serializeScope(Data::DefaultNotify::Broadcast);
	PostJsonEvent("notifications_state", ToUtf8Json(out));
}

void CoreBridgeController::SetNotificationSetting(const std::string &jsonUtf8) {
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
	auto &ns = _session->data().notifySettings();

	if (action == u"default_mute"_q) {
		Data::DefaultNotify type;
		if (!ParseNotifyScope(o.value(u"scope"_q).toString(), &type)) {
			return;
		}
		const bool enabled = o.value(u"enabled"_q).toBool(true);
		ns.defaultUpdate(type, Data::MuteValue{
			.unmute = enabled,
			.forever = !enabled,
		});
	} else if (action == u"clear_exceptions"_q) {
		Data::DefaultNotify type;
		if (!ParseNotifyScope(o.value(u"scope"_q).toString(), &type)) {
			return;
		}
		ns.clearExceptions(type);
	} else if (action == u"reset_all"_q) {
		_session->api().request(MTPaccount_ResetNotifySettings()).send();
		for (const auto type : {
			Data::DefaultNotify::User,
			Data::DefaultNotify::Group,
			Data::DefaultNotify::Broadcast,
		}) {
			ns.defaultUpdate(type, Data::MuteValue{
				.unmute = true,
				.forever = false,
			});
			ns.clearExceptions(type);
		}
	}
	EmitNotificationsState();
}

void CoreBridgeController::LoadExperimental() {
	QJsonArray arr;
	for (const auto &entry : kExperimentalEntries) {
		auto &opt = base::options::lookup<bool>(entry.id);
		if (!opt.relevant()) {
			continue;
		}
		QJsonObject o;
		o[u"id"_q] = opt.id();
		o[u"category"_q] = QString::fromUtf8(entry.category);
		o[u"name"_q] = opt.name().isEmpty() ? opt.id() : opt.name();
		o[u"description"_q] = opt.description();
		o[u"value"_q] = opt.value();
		o[u"defaultValue"_q] = opt.defaultValue();
		o[u"restartRequired"_q] = opt.restartRequired();
		arr.append(o);
	}
	QJsonObject out;
	out[u"changed"_q] = base::options::changed();
	out[u"options"_q] = arr;
	PostJsonEvent("experimental_options", ToUtf8Json(out));
}

void CoreBridgeController::SetExperimental(
		const std::string &idUtf8,
		int32_t value) {
	if (idUtf8 == "__reset__") {
		base::options::reset();
		LoadExperimental();
		return;
	}
	for (const auto &entry : kExperimentalEntries) {
		if (std::strcmp(entry.id, idUtf8.c_str()) == 0) {
			auto &opt = base::options::lookup<bool>(entry.id);
			if (opt.relevant()) {
				opt.set(value != 0);
			}
			break;
		}
	}
	LoadExperimental();
}

} // namespace FlutterBridge::detail


namespace FlutterBridge {

using detail::TryController;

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

} // namespace FlutterBridge
