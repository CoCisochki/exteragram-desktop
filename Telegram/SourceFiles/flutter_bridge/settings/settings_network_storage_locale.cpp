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

struct ExperimentalEntry {
	const char *category;
	const char *id;
};

struct ProxyCheckEntry {
	MTP::ProxyCheckConnection v4;
	MTP::ProxyCheckConnection v6;
	bool finished = false;
};

std::unordered_map<int, std::shared_ptr<ProxyCheckEntry>> gProxyChecks;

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

} // namespace

void ResetProxyChecksState() {
	for (auto &[idx, entry] : gProxyChecks) {
		if (entry) {
			entry->finished = true;
			MTP::ResetProxyCheckers(entry->v4, entry->v6);
		}
	}
	gProxyChecks.clear();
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
	ResetProxyChecksState();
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
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	rpl::combine(
		_session->data().cache().statsOnMain(),
		_session->data().cacheBigFile().statsOnMain()
	) | rpl::take(1) | rpl::on_next([this, alive, capturedSession](
			Storage::Cache::Database::Stats &&st,
			Storage::Cache::Database::Stats &&stBig) {
		if (!*alive || _session != capturedSession || !_session) {
			return;
		}
		int64 taggedBytes = 0;
		qint64 taggedCount = 0;
		QJsonArray cats;
		const auto appendTaggedCat = [&](
				uint8 tag,
				const QString &category,
				const QString &name) {
			const auto i = st.tagged.find(tag);
			const auto sz = (i != end(st.tagged)) ? i->second.totalSize : int64(0);
			const auto cnt = (i != end(st.tagged)) ? i->second.count : size_type(0);
			taggedBytes += sz;
			taggedCount += static_cast<qint64>(cnt);
			QJsonObject cat;
			cat[u"tag"_q] = static_cast<int>(tag);
			cat[u"category"_q] = category;
			cat[u"name"_q] = name;
			cat[u"bytes"_q] = static_cast<qint64>(sz);
			cat[u"count"_q] = static_cast<qint64>(cnt);
			cats.append(cat);
		};
		appendTaggedCat(Data::kImageCacheTag, u"images"_q, u"Images"_q);
		appendTaggedCat(Data::kStickerCacheTag, u"stickers"_q, u"Stickers"_q);
		appendTaggedCat(Data::kVoiceMessageCacheTag, u"voice"_q, u"Voice Messages"_q);
		appendTaggedCat(Data::kVideoMessageCacheTag, u"video_messages"_q, u"Video Messages"_q);
		appendTaggedCat(Data::kAnimationCacheTag, u"animations"_q, u"Animations"_q);

		QJsonObject otherCat;
		otherCat[u"tag"_q] = 0;
		otherCat[u"category"_q] = u"other"_q;
		otherCat[u"name"_q] = u"Other"_q;
		otherCat[u"bytes"_q] = static_cast<qint64>(
			std::max<int64>(0, st.full.totalSize - taggedBytes));
		otherCat[u"count"_q] = std::max<qint64>(
			0,
			static_cast<qint64>(st.full.count) - taggedCount);
		cats.append(otherCat);

		QJsonObject bigCat;
		bigCat[u"tag"_q] = -1;
		bigCat[u"category"_q] = u"big_files"_q;
		bigCat[u"name"_q] = u"Large Files"_q;
		bigCat[u"bytes"_q] = static_cast<qint64>(stBig.full.totalSize);
		bigCat[u"count"_q] = static_cast<qint64>(stBig.full.count);
		cats.append(bigCat);

		const auto s = _session->local().cacheSettings();
		const auto sBig = _session->local().cacheBigFileSettings();
		const auto sizeLimitBytes = static_cast<qint64>(
			s.totalSizeLimit + sBig.totalSizeLimit);
		const auto timeLimitSeconds = static_cast<qint64>(s.totalTimeLimit);

		QJsonObject out;
		out[u"dbBytes"_q] = static_cast<qint64>(st.full.totalSize);
		out[u"mediaBytes"_q] = static_cast<qint64>(stBig.full.totalSize);
		out[u"totalBytes"_q] = static_cast<qint64>(
			st.full.totalSize + stBig.full.totalSize);
		out[u"itemCount"_q] = static_cast<qint64>(
			st.full.count + stBig.full.count);
		out[u"totalCount"_q] = static_cast<qint64>(
			st.full.count + stBig.full.count);
		out[u"bigFilesBytes"_q] = static_cast<qint64>(stBig.full.totalSize);
		out[u"bigFilesCount"_q] = static_cast<qint64>(stBig.full.count);
		out[u"sizeLimitBytes"_q] = sizeLimitBytes;
		out[u"sizeLimitMb"_q] = static_cast<qint64>(sizeLimitBytes / (1024 * 1024));
		out[u"dbSizeLimit"_q] = static_cast<qint64>(s.totalSizeLimit);
		out[u"mediaSizeLimit"_q] = static_cast<qint64>(sBig.totalSizeLimit);
		out[u"timeLimitSeconds"_q] = timeLimitSeconds;
		out[u"timeLimitDays"_q] = static_cast<int>(timeLimitSeconds / 86400);
		out[u"clearing"_q] = false;
		out[u"categories"_q] = cats;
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
		bool callsDisabled = entry.callsDisabled;
		bool encryptedDisabled = false;
		if (const auto it = _sessionRequestFlags.find(entry.hash);
				it != _sessionRequestFlags.end()) {
			callsDisabled = it->second.first;
			encryptedDisabled = it->second.second;
		}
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
		o[u"callsDisabled"_q] = callsDisabled;
		o[u"encryptedDisabled"_q] = encryptedDisabled;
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
	out[u"tryIPv6"_q] = proxyCfg.tryIPv6();
	out[u"useProxyForCalls"_q] = proxyCfg.useProxyForCalls();
	out[u"proxyRotationEnabled"_q] = proxyCfg.proxyRotationEnabled();
	out[u"proxyRotationTimeout"_q] = proxyCfg.proxyRotationTimeout();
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

void CoreBridgeController::StorageAction(const std::string &jsonUtf8) {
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
	if (action == u"load"_q) {
		LoadStorage();
	} else if (action == u"clear_all"_q) {
		ClearStorage();
	} else if (action == u"clear_big_files"_q) {
		_session->data().cacheBigFile().clear();
		LoadStorage();
	} else if (action == u"clear_tag"_q) {
		int tag = 0;
		const auto tagVal = o.value(u"tag"_q);
		if (tagVal.isDouble()) {
			tag = tagVal.toInt(0);
		}
		if (tag == 0) {
			const auto cat = tagVal.isString()
				? tagVal.toString()
				: o.value(u"category"_q).toString();
			if (cat == u"images"_q) tag = Data::kImageCacheTag;
			else if (cat == u"stickers"_q) tag = Data::kStickerCacheTag;
			else if (cat == u"voice"_q) tag = Data::kVoiceMessageCacheTag;
			else if (cat == u"videoNotes"_q || cat == u"video_messages"_q) tag = Data::kVideoMessageCacheTag;
			else if (cat == u"animations"_q) tag = Data::kAnimationCacheTag;
			else if (cat == u"big_files"_q || cat == u"bigFiles"_q) tag = -1;
		}
		if (tag == -1) {
			_session->data().cacheBigFile().clear();
		} else if (tag >= 1 && tag <= 5) {
			_session->data().cache().clearByTag(static_cast<uint8>(tag));
		}
		LoadStorage();
	} else if (action == u"set_limits"_q) {
		constexpr auto kMinPartBytes = int64(64) * 1024 * 1024;
		const auto cur = _session->local().cacheSettings();
		const auto curBig = _session->local().cacheBigFileSettings();
		int64 mediaLimit = o.contains(u"mediaSizeLimit"_q)
			? std::max(
				kMinPartBytes,
				static_cast<int64>(o.value(u"mediaSizeLimit"_q).toDouble(
					static_cast<double>(curBig.totalSizeLimit))))
			: curBig.totalSizeLimit;
		int64 dbLimit = cur.totalSizeLimit;
		if (o.contains(u"dbSizeLimit"_q)) {
			dbLimit = static_cast<int64>(o.value(u"dbSizeLimit"_q).toDouble(
				static_cast<double>(cur.totalSizeLimit)));
			mediaLimit = std::max(kMinPartBytes, mediaLimit);
			dbLimit = std::max(kMinPartBytes, dbLimit);
		} else if (o.contains(u"sizeLimitBytes"_q)
				|| o.contains(u"totalSizeLimit"_q)
				|| o.contains(u"sizeLimitMb"_q)) {
			int64 total = cur.totalSizeLimit + curBig.totalSizeLimit;
			if (o.contains(u"sizeLimitBytes"_q)) {
				total = static_cast<int64>(o.value(u"sizeLimitBytes"_q).toDouble(0.0));
			} else if (o.contains(u"totalSizeLimit"_q)) {
				total = static_cast<int64>(o.value(u"totalSizeLimit"_q).toDouble(0.0));
			} else if (o.contains(u"sizeLimitMb"_q)) {
				total = static_cast<int64>(o.value(u"sizeLimitMb"_q).toDouble(0.0))
					* 1024 * 1024;
			}
			if (total <= 0) {
				dbLimit = 0;
				mediaLimit = 0;
			} else {
				mediaLimit = std::max(kMinPartBytes, total / 2);
				dbLimit = std::max(kMinPartBytes, total - mediaLimit);
			}
		}
		auto timeLimit = cur.totalTimeLimit;
		if (o.contains(u"timeLimitSeconds"_q)) {
			timeLimit = std::max<size_type>(
				0,
				static_cast<size_type>(std::max<qint64>(
					0,
					static_cast<qint64>(
						o.value(u"timeLimitSeconds"_q).toDouble(
							static_cast<double>(cur.totalTimeLimit))))));
		} else if (o.contains(u"timeLimitDays"_q)) {
			timeLimit = std::max<size_type>(
				0,
				static_cast<size_type>(std::max<qint64>(
					0,
					static_cast<qint64>(
						o.value(u"timeLimitDays"_q).toDouble(0.0) * 86400.0))));
		}

		Storage::Cache::Database::SettingsUpdate update;
		update.totalSizeLimit = dbLimit;
		update.totalTimeLimit = timeLimit;
		Storage::Cache::Database::SettingsUpdate updateBig;
		updateBig.totalSizeLimit = mediaLimit;
		updateBig.totalTimeLimit = timeLimit;
		_session->local().updateCacheSettings(update, updateBig);
		_session->data().cache().updateSettings(update);
		_session->data().cacheBigFile().updateSettings(updateBig);
		LoadStorage();
	}
}

void CoreBridgeController::ProxyAction(const std::string &jsonUtf8) {
	const auto doc = QJsonDocument::fromJson(
		QByteArray::fromStdString(jsonUtf8));
	if (!doc.isObject()) {
		return;
	}
	const auto o = doc.object();
	const auto action = o.value(u"action"_q).toString();
	auto &proxyCfg = Core::App().settings().proxy();

	const auto emitPing = [](int index, const QString &status, int pingMs) {
		QJsonObject p;
		p[u"index"_q] = index;
		p[u"status"_q] = status;
		p[u"pingMs"_q] = pingMs;
		p[u"available"_q] = (status == u"available"_q);
		p[u"checking"_q] = (status == u"checking"_q);
		FlutterBridge::PostJsonEvent("proxy_ping", ToUtf8Json(p));
	};

	const auto startCheckIndex = [&](int index) {
		const auto &list = proxyCfg.list();
		if (index < 0 || index >= static_cast<int>(list.size())) {
			return;
		}
		const auto &proxy = list[index];
		if (proxy.type == MTP::ProxyData::Type::Web
			|| proxy.type == MTP::ProxyData::Type::None) {
			emitPing(index, u"unavailable"_q, -1);
			return;
		}
		if (const auto it = gProxyChecks.find(index); it != gProxyChecks.end()) {
			MTP::ResetProxyCheckers(it->second->v4, it->second->v6);
			it->second->finished = true;
		}
		auto entry = std::make_shared<ProxyCheckEntry>();
		gProxyChecks[index] = entry;
		const auto weak = std::weak_ptr<ProxyCheckEntry>(entry);
		const auto alive = _aliveToken;
		auto *capturedSession = _session;
		const auto account = _session
			? &_session->account()
			: &Core::App().activeAccount();
		emitPing(index, u"checking"_q, 0);
		MTP::StartProxyCheck(
			&account->mtp(),
			proxy,
			proxyCfg.tryIPv6(),
			entry->v4,
			entry->v6,
			[this, alive, capturedSession, weak, index, emitPing](
					MTP::details::AbstractConnection *raw,
					int ping) {
				const auto st = weak.lock();
				if (!*alive || _session != capturedSession || !st || st->finished) {
					return;
				}
				MTP::DropProxyChecker(st->v4, st->v6, raw);
				st->finished = true;
				MTP::ResetProxyCheckers(st->v4, st->v6);
				emitPing(index, u"available"_q, ping);
			},
			[this, alive, capturedSession, weak, index, emitPing](
					MTP::details::AbstractConnection *raw) {
				const auto st = weak.lock();
				if (!*alive || _session != capturedSession || !st || st->finished) {
					return;
				}
				MTP::DropProxyChecker(st->v4, st->v6, raw);
				if (!MTP::HasProxyCheckers(st->v4, st->v6)) {
					st->finished = true;
					emitPing(index, u"unavailable"_q, -1);
				}
			});
		if (!MTP::HasProxyCheckers(entry->v4, entry->v6) && !entry->finished) {
			entry->finished = true;
			emitPing(index, u"unavailable"_q, -1);
		}
	};

	if (action == u"ping_all"_q) {
		const int count = static_cast<int>(proxyCfg.list().size());
		for (int i = 0; i < count; ++i) {
			startCheckIndex(i);
		}
	} else if (action == u"ping_one"_q || action == u"ping"_q) {
		startCheckIndex(o.value(u"index"_q).toInt(-1));
	} else if (action == u"set_prefs"_q || action == u"set_options"_q) {
		if (o.contains(u"tryIPv6"_q)) {
			proxyCfg.setTryIPv6(o.value(u"tryIPv6"_q).toBool());
		}
		if (o.contains(u"useProxyForCalls"_q) || o.contains(u"useForCalls"_q)) {
			const bool val = o.contains(u"useProxyForCalls"_q)
				? o.value(u"useProxyForCalls"_q).toBool()
				: o.value(u"useForCalls"_q).toBool();
			proxyCfg.setUseProxyForCalls(val);
		}
		if (o.contains(u"proxyRotationEnabled"_q) || o.contains(u"rotationEnabled"_q)) {
			const bool val = o.contains(u"proxyRotationEnabled"_q)
				? o.value(u"proxyRotationEnabled"_q).toBool()
				: o.value(u"rotationEnabled"_q).toBool();
			proxyCfg.setProxyRotationEnabled(val);
		}
		if (o.contains(u"proxyRotationTimeout"_q) || o.contains(u"rotationTimeout"_q)) {
			const int val = o.contains(u"proxyRotationTimeout"_q)
				? o.value(u"proxyRotationTimeout"_q).toInt(10)
				: o.value(u"rotationTimeout"_q).toInt(10);
			proxyCfg.setProxyRotationTimeout(std::clamp(val, 5, 60));
		}
		Core::App().saveSettingsDelayed();
		EmitProxiesState();
	}
}

} // namespace FlutterBridge::detail
