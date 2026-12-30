#include "flutter_bridge/bridge_controller.h"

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
rpl::lifetime gSensitiveContentLifetime;
rpl::lifetime gPasskeysLifetime;
rpl::lifetime gBusinessLifetime;
rpl::lifetime gSpellcheckLifetime;
base::unique_qptr<Spellchecker::DictLoader> gDictLoader;
uint64_t gDictLoaderGen = 0;

bool PeerInputValid(PeerData *peer) {
	if (!peer) {
		return false;
	}
	if (const auto *channel = peer->asChannel()) {
		return channel->accessHash() != 0
			|| (!channel->isLoaded()
				&& channel->owner().messageWithPeer(channel->id) != nullptr);
	}
	if (const auto *user = peer->asUser()) {
		return user->isSelf()
			|| user->accessHash() != 0
			|| (!user->isLoaded()
				&& user->owner().messageWithPeer(user->id) != nullptr);
	}
	return true;
}

struct HotkeyEntry {
	Shortcuts::Command command;
	const char *name;
	const char *label;
};

constexpr HotkeyEntry kHotkeyEntries[] = {
	{ Shortcuts::Command::Close, "close_telegram", "Close Window" },
	{ Shortcuts::Command::Lock, "lock_telegram", "Lock Telegram" },
	{ Shortcuts::Command::Minimize, "minimize_telegram", "Minimize Window" },
	{ Shortcuts::Command::Quit, "quit_telegram", "Quit Telegram" },
	{ Shortcuts::Command::ReopenClosedWindow, "reopen_closed_window", "Reopen Closed Window" },
	{ Shortcuts::Command::CloseOtherWindows, "close_other_windows", "Close Other Windows" },
	{ Shortcuts::Command::Search, "search", "Search" },
	{ Shortcuts::Command::ChatPrevious, "previous_chat", "Previous Chat" },
	{ Shortcuts::Command::ChatNext, "next_chat", "Next Chat" },
	{ Shortcuts::Command::ChatFirst, "first_chat", "First Chat" },
	{ Shortcuts::Command::ChatLast, "last_chat", "Last Chat" },
	{ Shortcuts::Command::ChatSelf, "self_chat", "Saved Messages" },
	{ Shortcuts::Command::ChatPinned1, "pinned_chat1", "Pinned Chat 1" },
	{ Shortcuts::Command::ChatPinned2, "pinned_chat2", "Pinned Chat 2" },
	{ Shortcuts::Command::ChatPinned3, "pinned_chat3", "Pinned Chat 3" },
	{ Shortcuts::Command::ChatPinned4, "pinned_chat4", "Pinned Chat 4" },
	{ Shortcuts::Command::ChatPinned5, "pinned_chat5", "Pinned Chat 5" },
	{ Shortcuts::Command::ChatPinned6, "pinned_chat6", "Pinned Chat 6" },
	{ Shortcuts::Command::ChatPinned7, "pinned_chat7", "Pinned Chat 7" },
	{ Shortcuts::Command::ChatPinned8, "pinned_chat8", "Pinned Chat 8" },
	{ Shortcuts::Command::ShowAccount1, "account1", "Account 1" },
	{ Shortcuts::Command::ShowAccount2, "account2", "Account 2" },
	{ Shortcuts::Command::ShowAccount3, "account3", "Account 3" },
	{ Shortcuts::Command::ShowAccount4, "account4", "Account 4" },
	{ Shortcuts::Command::ShowAccount5, "account5", "Account 5" },
	{ Shortcuts::Command::ShowAccount6, "account6", "Account 6" },
	{ Shortcuts::Command::ShowAllChats, "all_chats", "All Chats" },
	{ Shortcuts::Command::ShowFolder1, "folder1", "Folder 1" },
	{ Shortcuts::Command::ShowFolder2, "folder2", "Folder 2" },
	{ Shortcuts::Command::ShowFolder3, "folder3", "Folder 3" },
	{ Shortcuts::Command::ShowFolder4, "folder4", "Folder 4" },
	{ Shortcuts::Command::ShowFolder5, "folder5", "Folder 5" },
	{ Shortcuts::Command::ShowFolder6, "folder6", "Folder 6" },
	{ Shortcuts::Command::ShowFolderLast, "last_folder", "Last Folder" },
	{ Shortcuts::Command::FolderPrevious, "previous_folder", "Previous Folder" },
	{ Shortcuts::Command::FolderNext, "next_folder", "Next Folder" },
	{ Shortcuts::Command::ShowArchive, "show_archive", "Show Archive" },
	{ Shortcuts::Command::ShowContacts, "show_contacts", "Show Contacts" },
	{ Shortcuts::Command::ReadChat, "read_chat", "Mark Chat Read" },
	{ Shortcuts::Command::ArchiveChat, "archive_chat", "Archive Chat" },
	{ Shortcuts::Command::ShowScheduled, "show_scheduled", "Show Scheduled" },
	{ Shortcuts::Command::ShowHighlightedMessageMenu, "show_highlighted_message_menu", "Message Context Menu" },
	{ Shortcuts::Command::ShowChatMenu, "show_chat_menu", "Chat Menu" },
	{ Shortcuts::Command::ShowChatPreview, "show_chat_preview", "Chat Preview" },
	{ Shortcuts::Command::JustSendMessage, "message", "Send Message" },
	{ Shortcuts::Command::SendSilentMessage, "message_silently", "Send Silently" },
	{ Shortcuts::Command::ScheduleMessage, "message_scheduled", "Schedule Message" },
	{ Shortcuts::Command::ComposeAiApplyInPlace, "ai_compose_apply", "Apply AI Compose" },
	{ Shortcuts::Command::ShowRichEditor, "show_rich_editor", "Rich Text Editor" },
	{ Shortcuts::Command::ToggleWebPagePreview, "toggle_webpage_preview", "Toggle Link Preview" },
	{ Shortcuts::Command::StashMessage, "stash_message", "Stash Message" },
	{ Shortcuts::Command::RecordVoice, "record_voice", "Record Voice" },
	{ Shortcuts::Command::RecordRound, "record_round", "Record Video Note" },
	{ Shortcuts::Command::ShowAdminLog, "show_admin_log", "Show Admin Log" },
	{ Shortcuts::Command::MediaViewerFullscreen, "media_viewer_video_fullscreen", "Fullscreen Media" },
	{ Shortcuts::Command::MediaPlay, "media_play", "Media Play" },
	{ Shortcuts::Command::MediaPause, "media_pause", "Media Pause" },
	{ Shortcuts::Command::MediaPlayPause, "media_playpause", "Media Play/Pause" },
	{ Shortcuts::Command::MediaStop, "media_stop", "Media Stop" },
	{ Shortcuts::Command::MediaPrevious, "media_previous", "Media Previous" },
	{ Shortcuts::Command::MediaNext, "media_next", "Media Next" },
};

const HotkeyEntry *FindHotkeyByName(const QString &name) {
	const auto utf8 = name.toUtf8();
	for (const auto &e : kHotkeyEntries) {
		if (std::strcmp(e.name, utf8.constData()) == 0) {
			return &e;
		}
	}
	return nullptr;
}

void EmitHotkeysState() {
	const auto currents = Shortcuts::KeysCurrents();
	const auto defaults = Shortcuts::KeysDefaults();
	QJsonArray arr;
	for (const auto &e : kHotkeyEntries) {
		QJsonArray curKeys;
		for (const auto &[seq, cmds] : currents) {
			if (!seq.isEmpty() && cmds.contains(e.command)) {
				curKeys.append(seq.toString());
			}
		}
		QJsonArray defKeys;
		for (const auto &[seq, cmds] : defaults) {
			if (!seq.isEmpty() && cmds.contains(e.command)) {
				defKeys.append(seq.toString());
			}
		}
		QJsonObject o;
		o[u"command"_q] = QString::fromUtf8(e.name);
		o[u"label"_q] = QString::fromUtf8(e.label);
		o[u"keys"_q] = curKeys;
		o[u"defaultKeys"_q] = defKeys;
		arr.append(o);
	}
	QJsonObject out;
	out[u"shortcuts"_q] = arr;
	FlutterBridge::PostJsonEvent("hotkeys_state", ToUtf8Json(out));
}

void EmitSpellcheckState() {
	const auto &s = Core::App().settings();
	const auto enabledLangs = s.dictionariesEnabled();
	QJsonArray enabledArr;
	for (const int id : enabledLangs) {
		enabledArr.append(id);
	}
	QJsonArray dictsArr;
	std::unordered_set<int> seenIds;
	const auto appendDict = [&](const Spellchecker::Dict &d) {
		if (d.id == 0 || !seenIds.insert(d.id).second) {
			return;
		}
		QJsonObject o;
		o[u"id"_q] = d.id;
		o[u"name"_q] = d.name;
		o[u"locale"_q] = Spellchecker::LocaleFromLangId(d.id).name();
		o[u"size"_q] = static_cast<qint64>(d.size);
		o[u"sizeBytes"_q] = static_cast<qint64>(d.size);
		const bool isSystem = Spellchecker::IsSystemDictionary(d.id);
		const bool downloaded = Spellchecker::DictionaryDownloaded(d.id);
		const bool exists = Spellchecker::DictionaryExists(d.id);
		o[u"system"_q] = isSystem;
		o[u"isSystem"_q] = isSystem;
		o[u"downloaded"_q] = downloaded;
		o[u"exists"_q] = exists;
		o[u"installed"_q] = (exists || downloaded || isSystem);
		o[u"enabled"_q] = ranges::contains(enabledLangs, d.id);
		dictsArr.append(o);
	};
	for (const auto &d : Spellchecker::DictionariesFromSystem()) {
		appendDict(d);
	}
	for (const auto &d : Spellchecker::Dictionaries()) {
		appendDict(d);
	}
	QJsonObject out;
	out[u"isSystem"_q] = Platform::Spellchecker::IsSystemSpellchecker();
	out[u"enabled"_q] = s.spellcheckerEnabled();
	out[u"autoDownload"_q] = s.autoDownloadDictionaries();
	out[u"enabledLangs"_q] = enabledArr;
	out[u"dictionaries"_q] = dictsArr;
	FlutterBridge::PostJsonEvent("spellcheck_state", ToUtf8Json(out));
}

QJsonObject SerializeBusinessRecipients(const Data::BusinessRecipients &r) {
	QJsonObject o;
	o[u"allButExcluded"_q] = r.allButExcluded;
	o[u"includedTypes"_q] = static_cast<int>(r.included.types.value());
	o[u"excludedTypes"_q] = static_cast<int>(r.excluded.types.value());
	QJsonArray incUsers;
	for (const auto &u : r.included.list) {
		incUsers.append(QString::number(u->id.value));
	}
	QJsonArray excUsers;
	for (const auto &u : r.excluded.list) {
		excUsers.append(QString::number(u->id.value));
	}
	o[u"includedUserIds"_q] = incUsers;
	o[u"excludedUserIds"_q] = excUsers;
	return o;
}

Data::BusinessRecipients ParseBusinessRecipients(
		not_null<Main::Session*> session,
		const QJsonObject &o) {
	Data::BusinessRecipients r;
	r.allButExcluded = o.value(u"allButExcluded"_q).toBool(false);
	r.included.types = Data::BusinessChatTypes::from_raw(
		Data::BusinessChatTypes::Type(o.value(u"includedTypes"_q).toInt(0)));
	r.excluded.types = Data::BusinessChatTypes::from_raw(
		Data::BusinessChatTypes::Type(o.value(u"excludedTypes"_q).toInt(0)));
	const auto parseUsers = [&](
			const QJsonArray &arr,
			std::vector<not_null<UserData*>> &out) {
		for (const auto &v : arr) {
			uint64 raw = 0;
			if (v.isString()) {
				bool ok = false;
				raw = v.toString().trimmed().toULongLong(&ok);
				if (!ok) raw = 0;
			} else {
				const auto n = v.toInteger(0);
				if (n > 0) raw = static_cast<uint64>(n);
			}
			if (raw != 0) {
				if (auto *p = session->data().peerLoaded(PeerId(raw))) {
					if (auto *u = p->asUser()) {
						out.push_back(u);
					}
				}
			}
		}
	};
	parseUsers(o.value(u"includedUserIds"_q).toArray(), r.included.list);
	parseUsers(o.value(u"excludedUserIds"_q).toArray(), r.excluded.list);
	return Data::BusinessRecipients::MakeValid(std::move(r));
}

void EmitBusinessState(not_null<Main::Session*> session) {
	const auto self = session->user();
	const auto &details = self->businessDetails();
	const auto &binfo = session->data().businessInfo();
	const auto &bots = session->data().chatbots();
	const auto &shortcuts = session->data().shortcutMessages();
	const auto &links = session->api().chatLinks();

	QJsonObject hoursObj;
	hoursObj[u"timezoneId"_q] = details.hours.timezoneId;
	QJsonArray intervalsArr;
	for (const auto &iv : details.hours.intervals.list) {
		QJsonObject io;
		io[u"start"_q] = static_cast<int>(iv.start);
		io[u"end"_q] = static_cast<int>(iv.end);
		intervalsArr.append(io);
	}
	hoursObj[u"intervals"_q] = intervalsArr;

	QJsonObject locObj;
	locObj[u"address"_q] = details.location.address;
	locObj[u"hasPoint"_q] = details.location.point.has_value();
	if (details.location.point) {
		locObj[u"lat"_q] = details.location.point->lat();
		locObj[u"lon"_q] = details.location.point->lon();
	}

	QJsonObject introObj;
	introObj[u"title"_q] = details.intro.title;
	introObj[u"description"_q] = details.intro.description;
	introObj[u"stickerDocId"_q] = details.intro.sticker
		? QString::number(details.intro.sticker->id)
		: u"0"_q;

	const auto away = binfo.awaySettings();
	QJsonObject awayObj;
	awayObj[u"loaded"_q] = binfo.awaySettingsLoaded();
	awayObj[u"enabled"_q] = static_cast<bool>(away);
	awayObj[u"scheduleType"_q] = static_cast<int>(away.schedule.type);
	awayObj[u"customStart"_q] = static_cast<int>(away.schedule.customInterval.start);
	awayObj[u"customEnd"_q] = static_cast<int>(away.schedule.customInterval.end);
	awayObj[u"shortcutId"_q] = static_cast<qint64>(away.shortcutId);
	awayObj[u"offlineOnly"_q] = away.offlineOnly;
	awayObj[u"recipients"_q] = SerializeBusinessRecipients(away.recipients);

	const auto greet = binfo.greetingSettings();
	QJsonObject greetObj;
	greetObj[u"loaded"_q] = binfo.greetingSettingsLoaded();
	greetObj[u"enabled"_q] = static_cast<bool>(greet);
	greetObj[u"noActivityDays"_q] = greet.noActivityDays;
	greetObj[u"shortcutId"_q] = static_cast<qint64>(greet.shortcutId);
	greetObj[u"recipients"_q] = SerializeBusinessRecipients(greet.recipients);

	const auto &cb = bots.current();
	QJsonObject botsObj;
	botsObj[u"loaded"_q] = bots.loaded();
	botsObj[u"botId"_q] = cb.bot
		? QString::number(cb.bot->id.value)
		: u"0"_q;
	botsObj[u"botUsername"_q] = cb.bot ? cb.bot->username() : QString();
	botsObj[u"botName"_q] = cb.bot ? cb.bot->name() : QString();
	botsObj[u"permissionsMask"_q] = static_cast<int>(cb.permissions.value());
	botsObj[u"recipients"_q] = SerializeBusinessRecipients(cb.recipients);

	QJsonArray shortcutsArr;
	for (const auto &[id, s] : shortcuts.shortcuts().list) {
		QJsonObject so;
		so[u"id"_q] = static_cast<qint64>(s.id);
		so[u"name"_q] = s.name;
		so[u"count"_q] = s.count;
		so[u"topMessageId"_q] = static_cast<qint64>(s.topMessageId.bare);
		shortcutsArr.append(so);
	}

	QJsonArray linksArr;
	for (const auto &l : links.list()) {
		QJsonObject lo;
		lo[u"link"_q] = l.link;
		lo[u"title"_q] = l.title;
		lo[u"message"_q] = l.message.text;
		lo[u"clicks"_q] = l.clicks;
		linksArr.append(lo);
	}

	QJsonObject out;
	out[u"isPremium"_q] = session->premium();
	out[u"folderTags"_q] = session->data().chatsFilters().tagsEnabled();
	out[u"hours"_q] = hoursObj;
	out[u"location"_q] = locObj;
	out[u"intro"_q] = introObj;
	out[u"away"_q] = awayObj;
	out[u"greeting"_q] = greetObj;
	out[u"chatbots"_q] = botsObj;
	out[u"shortcuts"_q] = shortcutsArr;
	out[u"chatLinks"_q] = linksArr;
	FlutterBridge::PostJsonEvent("business_state", ToUtf8Json(out));
}

void EmitBusinessActionResult(
		const QString &action,
		bool ok,
		const QString &error = QString()) {
	QJsonObject res;
	res[u"action"_q] = action;
	res[u"ok"_q] = ok;
	res[u"error"_q] = error;
	FlutterBridge::PostJsonEvent("business_action_result", ToUtf8Json(res));
}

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
			? static_cast<int64>(o.value(u"mediaSizeLimit"_q).toDouble(
				static_cast<double>(curBig.totalSizeLimit)))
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

void CoreBridgeController::BusinessAction(const std::string &jsonUtf8) {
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
	auto &binfo = _session->data().businessInfo();
	auto &bots = _session->data().chatbots();
	auto &shortcuts = _session->data().shortcutMessages();
	auto &links = _session->api().chatLinks();

	const auto makeFail = [this, alive, capturedSession, action](QString err) {
		if (!*alive || _session != capturedSession || !_session) {
			return;
		}
		EmitBusinessActionResult(action, false, err);
		EmitBusinessState(_session);
	};

	if (action == u"load"_q) {
		gBusinessLifetime.destroy();
		const auto refresh = [alive, capturedSession, this] {
			if (!*alive || _session != capturedSession || !_session) {
				return;
			}
			EmitBusinessState(_session);
		};
		binfo.awaySettingsChanged() | rpl::on_next(refresh, gBusinessLifetime);
		binfo.greetingSettingsChanged() | rpl::on_next(refresh, gBusinessLifetime);
		bots.changes() | rpl::on_next(
			[refresh](const Data::ChatbotsSettings &) { refresh(); },
			gBusinessLifetime);
		shortcuts.shortcutsChanged() | rpl::on_next(refresh, gBusinessLifetime);
		links.loadedUpdates() | rpl::on_next(refresh, gBusinessLifetime);
		links.updates() | rpl::on_next(
			[refresh](const Api::ChatLinkUpdate &) { refresh(); },
			gBusinessLifetime);
		_session->data().chatsFilters().tagsEnabledChanges() | rpl::on_next(
			[refresh](bool) { refresh(); },
			gBusinessLifetime);

		binfo.preload();
		bots.preload();
		shortcuts.preloadShortcuts();
		links.preload();
		_session->user()->updateFullForced();
		EmitBusinessState(_session);
	} else if (action == u"save_hours"_q) {
		Data::WorkingHours hours;
		hours.timezoneId = o.value(u"timezoneId"_q).toString().trimmed();
		for (const auto &v : o.value(u"intervals"_q).toArray()) {
			const auto io = v.toObject();
			Data::WorkingInterval iv;
			iv.start = static_cast<TimeId>(io.value(u"start"_q).toInt(0));
			iv.end = static_cast<TimeId>(io.value(u"end"_q).toInt(0));
			if (iv) {
				hours.intervals.list.push_back(iv);
			}
		}
		auto details = _session->user()->businessDetails();
		if (details.hours == hours) {
			EmitBusinessActionResult(action, true);
			EmitBusinessState(_session);
			return;
		}
		const auto list = hours.intervals.normalized().list;
		const auto proj = [](const Data::WorkingInterval &iv) {
			return MTPBusinessWeeklyOpen(MTP_businessWeeklyOpen(
				MTP_int(iv.start / 60),
				MTP_int(iv.end / 60)));
		};
		using Flag = MTPaccount_UpdateBusinessWorkHours::Flag;
		_session->api().request(MTPaccount_UpdateBusinessWorkHours(
			MTP_flags(hours ? Flag::f_business_work_hours : Flag()),
			MTP_businessWorkHours(
				MTP_flags(0),
				MTP_string(hours.timezoneId),
				MTP_vector_from_range(list | ranges::views::transform(proj)))
		)).done([this, alive, capturedSession, action, hours = std::move(hours)](
				const MTPBool &) mutable {
			if (!*alive || _session != capturedSession || !_session) {
				return;
			}
			auto next = _session->user()->businessDetails();
			next.hours = std::move(hours);
			_session->user()->setBusinessDetails(std::move(next));
			EmitBusinessActionResult(action, true);
			EmitBusinessState(_session);
		}).fail([makeFail](const MTP::Error &error) {
			makeFail(error.type());
		}).send();
	} else if (action == u"toggle_folder_tags"_q) {
		const bool enabled = o.value(u"enabled"_q).toBool(false);
		_session->api().request(MTPmessages_ToggleDialogFilterTags(
			MTP_bool(enabled)
		)).done([this, alive, capturedSession, action](const MTPBool &) {
			if (!*alive || _session != capturedSession || !_session) {
				return;
			}
			_session->data().chatsFilters().reload();
			EmitBusinessActionResult(action, true);
			EmitBusinessState(_session);
		}).fail([makeFail](const MTP::Error &error) {
			makeFail(error.type());
		}).send();
	} else if (action == u"save_location"_q) {
		Data::BusinessLocation loc;
		loc.address = o.value(u"address"_q).toString().trimmed();
		if (o.value(u"hasPoint"_q).toBool(false)
			|| (o.contains(u"lat"_q) && o.contains(u"lon"_q))) {
			const double lat = o.value(u"lat"_q).toDouble(0.0);
			const double lon = o.value(u"lon"_q).toDouble(0.0);
			if (std::isfinite(lat) && std::isfinite(lon)) {
				loc.point = Data::LocationPoint::FromCoordinates(lat, lon);
			}
		}
		auto details = _session->user()->businessDetails();
		if (details.location == loc) {
			EmitBusinessActionResult(action, true);
			EmitBusinessState(_session);
			return;
		}
		using Flag = MTPaccount_UpdateBusinessLocation::Flag;
		_session->api().request(MTPaccount_UpdateBusinessLocation(
			MTP_flags((loc.point ? Flag::f_geo_point : Flag())
				| (loc.address.isEmpty() ? Flag() : Flag::f_address)),
			(loc.point
				? MTP_inputGeoPoint(
					MTP_flags(0),
					MTP_double(loc.point->lat()),
					MTP_double(loc.point->lon()),
					MTPint())
				: MTP_inputGeoPointEmpty()),
			MTP_string(loc.address)
		)).done([this, alive, capturedSession, action, loc = std::move(loc)](
				const MTPBool &) mutable {
			if (!*alive || _session != capturedSession || !_session) {
				return;
			}
			auto next = _session->user()->businessDetails();
			next.location = std::move(loc);
			_session->user()->setBusinessDetails(std::move(next));
			EmitBusinessActionResult(action, true);
			EmitBusinessState(_session);
		}).fail([makeFail](const MTP::Error &error) {
			makeFail(error.type());
		}).send();
	} else if (action == u"save_intro"_q) {
		Data::ChatIntro intro;
		intro.title = o.value(u"title"_q).toString();
		intro.description = o.value(u"description"_q).toString();
		const auto docStr = o.value(u"stickerDocId"_q).toString().trimmed();
		if (!docStr.isEmpty() && docStr != u"0"_q) {
			bool ok = false;
			const auto docId = docStr.toULongLong(&ok);
			if (ok && docId != 0) {
				intro.sticker = LookupDocById(docId);
			}
		}
		auto details = _session->user()->businessDetails();
		if (details.intro == intro) {
			EmitBusinessActionResult(action, true);
			EmitBusinessState(_session);
			return;
		}
		using Flag = MTPaccount_UpdateBusinessIntro::Flag;
		_session->api().request(MTPaccount_UpdateBusinessIntro(
			MTP_flags(intro ? Flag::f_intro : Flag()),
			MTP_inputBusinessIntro(
				MTP_flags(intro.sticker
					? MTPDinputBusinessIntro::Flag::f_sticker
					: MTPDinputBusinessIntro::Flag()),
				MTP_string(intro.title),
				MTP_string(intro.description),
				(intro.sticker
					? intro.sticker->mtpInput()
					: MTP_inputDocumentEmpty()))
		)).done([this, alive, capturedSession, action, intro = std::move(intro)](
				const MTPBool &) mutable {
			if (!*alive || _session != capturedSession || !_session) {
				return;
			}
			auto next = _session->user()->businessDetails();
			next.intro = std::move(intro);
			_session->user()->setBusinessDetails(std::move(next));
			EmitBusinessActionResult(action, true);
			EmitBusinessState(_session);
		}).fail([makeFail](const MTP::Error &error) {
			makeFail(error.type());
		}).send();
	} else if (action == u"save_greeting"_q) {
		Data::GreetingSettings gs;
		const bool enabled = o.value(u"enabled"_q).toBool(true);
		gs.noActivityDays = enabled
			? std::max(1, o.value(u"noActivityDays"_q).toInt(7))
			: 0;
		gs.shortcutId = static_cast<BusinessShortcutId>(
			o.value(u"shortcutId"_q).toInteger(0));
		gs.recipients = ParseBusinessRecipients(
			_session,
			o.value(u"recipients"_q).toObject());
		if (binfo.greetingSettings() == gs) {
			EmitBusinessActionResult(action, true);
			EmitBusinessState(_session);
			return;
		}
		if (gs && !gs.shortcutId) {
			makeFail(u"MISSING_SHORTCUT"_q);
			return;
		}
		using Flag = MTPaccount_UpdateBusinessGreetingMessage::Flag;
		_session->api().request(MTPaccount_UpdateBusinessGreetingMessage(
			MTP_flags(gs ? Flag::f_message : Flag()),
			gs
				? MTP_inputBusinessGreetingMessage(
					MTP_int(gs.shortcutId),
					Data::ForMessagesToMTP(gs.recipients),
					MTP_int(gs.noActivityDays))
				: MTPInputBusinessGreetingMessage()
		)).done([this, alive, capturedSession, action, gs = std::move(gs)](
				const MTPBool &) mutable {
			if (!*alive || _session != capturedSession || !_session) {
				return;
			}
			_session->data().businessInfo().applyGreetingSettings(std::move(gs));
			EmitBusinessActionResult(action, true);
			EmitBusinessState(_session);
		}).fail([makeFail](const MTP::Error &error) {
			makeFail(error.type());
		}).send();
	} else if (action == u"save_away"_q) {
		Data::AwaySettings as;
		const bool enabled = o.value(u"enabled"_q).toBool(true);
		const int sched = enabled
			? std::clamp(o.value(u"scheduleType"_q).toInt(1), 0, 3)
			: 0;
		as.schedule.type = static_cast<Data::AwayScheduleType>(sched);
		as.schedule.customInterval.start = static_cast<TimeId>(
			o.value(u"customStart"_q).toInt(0));
		as.schedule.customInterval.end = static_cast<TimeId>(
			o.value(u"customEnd"_q).toInt(0));
		as.shortcutId = static_cast<BusinessShortcutId>(
			o.value(u"shortcutId"_q).toInteger(0));
		as.offlineOnly = o.value(u"offlineOnly"_q).toBool(false);
		as.recipients = ParseBusinessRecipients(
			_session,
			o.value(u"recipients"_q).toObject());
		if (binfo.awaySettings() == as) {
			EmitBusinessActionResult(action, true);
			EmitBusinessState(_session);
			return;
		}
		if (as && !as.shortcutId) {
			makeFail(u"MISSING_SHORTCUT"_q);
			return;
		}
		const auto scheduleToMtp = [](const Data::AwaySchedule &schedData) {
			return (schedData.type == Data::AwayScheduleType::Always)
				? MTP_businessAwayMessageScheduleAlways()
				: (schedData.type == Data::AwayScheduleType::OutsideWorkingHours)
				? MTP_businessAwayMessageScheduleOutsideWorkHours()
				: MTP_businessAwayMessageScheduleCustom(
					MTP_int(schedData.customInterval.start),
					MTP_int(schedData.customInterval.end));
		};
		using Flag = MTPaccount_UpdateBusinessAwayMessage::Flag;
		using MsgFlag = MTPDinputBusinessAwayMessage::Flag;
		_session->api().request(MTPaccount_UpdateBusinessAwayMessage(
			MTP_flags(as ? Flag::f_message : Flag()),
			as
				? MTP_inputBusinessAwayMessage(
					MTP_flags(as.offlineOnly ? MsgFlag::f_offline_only : MsgFlag()),
					MTP_int(as.shortcutId),
					scheduleToMtp(as.schedule),
					Data::ForMessagesToMTP(as.recipients))
				: MTPInputBusinessAwayMessage()
		)).done([this, alive, capturedSession, action, as = std::move(as)](
				const MTPBool &) mutable {
			if (!*alive || _session != capturedSession || !_session) {
				return;
			}
			_session->data().businessInfo().applyAwaySettings(std::move(as));
			EmitBusinessActionResult(action, true);
			EmitBusinessState(_session);
		}).fail([makeFail](const MTP::Error &error) {
			makeFail(error.type());
		}).send();
	} else if (action == u"add_shortcut"_q) {
		const auto name = o.value(u"name"_q).toString().trimmed();
		const auto id = shortcuts.emplaceShortcut(name);
		EmitBusinessActionResult(
			action,
			id != 0,
			id == 0 ? u"Invalid shortcut name"_q : QString());
		EmitBusinessState(_session);
	} else if (action == u"edit_shortcut"_q) {
		const auto id = static_cast<BusinessShortcutId>(
			o.value(u"id"_q).toInteger(0));
		const auto name = o.value(u"name"_q).toString().trimmed();
		shortcuts.editShortcut(
			id,
			name,
			[this, alive, capturedSession, action] {
				if (!*alive || _session != capturedSession || !_session) {
					return;
				}
				EmitBusinessActionResult(action, true);
				EmitBusinessState(_session);
			},
			makeFail);
	} else if (action == u"remove_shortcut"_q) {
		const auto id = static_cast<BusinessShortcutId>(
			o.value(u"id"_q).toInteger(0));
		if (id != 0) {
			shortcuts.removeShortcut(id);
		}
		EmitBusinessActionResult(action, id != 0);
		EmitBusinessState(_session);
	} else if (action == u"create_link"_q) {
		const auto title = o.value(u"title"_q).toString();
		const auto msg = o.value(u"message"_q).toString();
		links.create(
			title,
			TextWithEntities{ msg },
			[this, alive, capturedSession, action](Api::ChatLink created) {
				if (!*alive || _session != capturedSession || !_session) {
					return;
				}
				EmitBusinessActionResult(
					action,
					!created.link.isEmpty(),
					created.link.isEmpty() ? u"Failed to create link"_q : QString());
				EmitBusinessState(_session);
			});
	} else if (action == u"edit_link"_q) {
		const auto link = o.value(u"link"_q).toString().trimmed();
		const auto title = o.value(u"title"_q).toString();
		const auto msg = o.value(u"message"_q).toString();
		links.edit(
			link,
			title,
			TextWithEntities{ msg },
			[this, alive, capturedSession, action](Api::ChatLink edited) {
				if (!*alive || _session != capturedSession || !_session) {
					return;
				}
				EmitBusinessActionResult(
					action,
					!edited.link.isEmpty(),
					edited.link.isEmpty() ? u"Failed to edit link"_q : QString());
				EmitBusinessState(_session);
			});
	} else if (action == u"delete_link"_q) {
		const auto link = o.value(u"link"_q).toString().trimmed();
		links.destroy(
			link,
			[this, alive, capturedSession, action] {
				if (!*alive || _session != capturedSession || !_session) {
					return;
				}
				EmitBusinessActionResult(action, true);
				EmitBusinessState(_session);
			});
	} else if (action == u"save_chatbots"_q) {
		Data::ChatbotsSettings cs;
		cs.permissions = Data::ChatbotsPermissions::from_raw(
			Data::ChatbotsPermissions::Type(
				o.value(u"permissionsMask"_q).toInt(0)));
		cs.recipients = ParseBusinessRecipients(
			_session,
			o.value(u"recipients"_q).toObject());

		const auto saveWithBot = [this, alive, capturedSession, action, makeFail](
				Data::ChatbotsSettings settings) {
			_session->data().chatbots().save(
				std::move(settings),
				[this, alive, capturedSession, action] {
					if (!*alive || _session != capturedSession || !_session) {
						return;
					}
					EmitBusinessActionResult(action, true);
					EmitBusinessState(_session);
				},
				makeFail);
		};

		auto username = o.value(u"botUsername"_q).toString().trimmed();
		if (username.startsWith(QLatin1Char('@'))) {
			username = username.mid(1);
		}
		const auto botIdStr = o.value(u"botId"_q).toString().trimmed();
		uint64 botIdRaw = 0;
		if (!botIdStr.isEmpty() && botIdStr != u"0"_q) {
			bool ok = false;
			botIdRaw = botIdStr.toULongLong(&ok);
			if (!ok) botIdRaw = 0;
		}
		if (botIdRaw == 0 && username.isEmpty()) {
			saveWithBot(Data::ChatbotsSettings{});
			return;
		}
		if (botIdRaw != 0) {
			if (auto *p = _session->data().peerLoaded(PeerId(botIdRaw))) {
				cs.bot = p->asUser();
			}
		}
		if (!cs.bot && !username.isEmpty()) {
			if (auto *peer = _session->data().peerByUsername(username)) {
				cs.bot = peer->asUser();
			}
		}
		if (cs.bot) {
			saveWithBot(std::move(cs));
		} else if (!username.isEmpty()) {
			_session->api().request(MTPcontacts_ResolveUsername(
				MTP_flags(0),
				MTP_string(username),
				MTP_string()
			)).done([this, alive, capturedSession, cs, saveWithBot, makeFail](
					const MTPcontacts_ResolvedPeer &result) mutable {
				if (!*alive || _session != capturedSession || !_session) {
					return;
				}
				const auto &d = result.data();
				_session->data().processUsers(d.vusers());
				const auto resolvedId = peerFromMTP(d.vpeer());
				const auto resolvedPeer = _session->data().peerLoaded(resolvedId);
				if (auto *u = resolvedPeer ? resolvedPeer->asUser() : nullptr) {
					cs.bot = u;
					saveWithBot(std::move(cs));
				} else {
					makeFail(u"Bot user not found"_q);
				}
			}).fail([makeFail](const MTP::Error &error) {
				makeFail(error.type());
			}).send();
		} else {
			makeFail(u"Bot not found"_q);
		}
	}
}

void CoreBridgeController::SpellcheckAction(const std::string &jsonUtf8) {
	const auto doc = QJsonDocument::fromJson(
		QByteArray::fromStdString(jsonUtf8));
	if (!doc.isObject()) {
		return;
	}
	const auto o = doc.object();
	const auto action = o.value(u"action"_q).toString();

	if (action == u"load"_q) {
		gSpellcheckLifetime.destroy();
		const auto alive = _aliveToken;
		auto *capturedSession = _session;
		rpl::merge(
			Spellchecker::DictionariesChanged(),
			Spellchecker::SystemDictionariesChanged(),
			Spellchecker::GlobalLoaderChanged() | rpl::to_empty
		) | rpl::on_next([this, alive, capturedSession] {
			if (*alive && _session == capturedSession) {
				EmitSpellcheckState();
			}
		}, gSpellcheckLifetime);
		if (_session && Spellchecker::Dictionaries().empty()) {
			Spellchecker::RefreshDictionariesManifest(_session);
		}
		EmitSpellcheckState();
	} else if (action == u"refresh_manifest"_q) {
		if (_session) {
			Spellchecker::RefreshDictionariesManifest(_session);
		}
		EmitSpellcheckState();
	} else if (action == u"toggle_auto_download"_q) {
		auto &s = Core::App().settings();
		const bool hadSpellToggle = o.contains(u"spellcheckerEnabled"_q);
		if (hadSpellToggle) {
			s.setSpellcheckerEnabled(
				o.value(u"spellcheckerEnabled"_q).toBool());
		}
		if (o.contains(u"enabled"_q)) {
			s.setAutoDownloadDictionaries(o.value(u"enabled"_q).toBool());
		} else if (!hadSpellToggle) {
			s.setAutoDownloadDictionaries(!s.autoDownloadDictionaries());
		}
		Core::App().saveSettingsDelayed();
		if (hadSpellToggle) {
			EmitCoreSettings();
		}
		EmitSpellcheckState();
	} else if (action == u"toggle_lang"_q) {
		const int langId = o.value(u"langId"_q).toInt(0);
		if (langId == 0) {
			return;
		}
		auto dicts = Core::App().settings().dictionariesEnabled();
		const bool currently = ranges::contains(dicts, langId);
		const bool enable = o.contains(u"enabled"_q)
			? o.value(u"enabled"_q).toBool()
			: !currently;
		if (enable && !currently) {
			dicts.push_back(langId);
		} else if (!enable && currently) {
			dicts.erase(ranges::remove(dicts, langId), dicts.end());
		}
		Core::App().settings().setDictionariesEnabled(std::move(dicts));
		Core::App().saveSettingsDelayed();
		EmitSpellcheckState();
	} else if (action == u"download_dict"_q) {
		const int langId = o.value(u"langId"_q).toInt(0);
		if (!_session || langId == 0 || Spellchecker::DictionaryExists(langId)) {
			EmitSpellcheckState();
			return;
		}
		const auto location = Spellchecker::GetDownloadLocation(langId);
		if (location.username.isEmpty() || location.postId <= 0) {
			Spellchecker::RefreshDictionariesManifest(_session);
			EmitSpellcheckState();
			return;
		}
		++gDictLoaderGen;
		gDictLoader = nullptr;
		const auto myGen = gDictLoaderGen;
		const auto alive = _aliveToken;
		auto *capturedSession = _session;
		gDictLoader = base::make_unique_q<Spellchecker::DictLoader>(
			QCoreApplication::instance(),
			_session,
			langId,
			location,
			Spellchecker::DictPathByLangId(langId),
			Spellchecker::GetDownloadSize(langId),
			[this, alive, capturedSession, langId, myGen] {
				if (!*alive || _session != capturedSession || !_session) {
					return;
				}
				if (Spellchecker::DictionaryExists(langId)) {
					auto dicts = Core::App().settings().dictionariesEnabled();
					if (!ranges::contains(dicts, langId)) {
						dicts.push_back(langId);
						Core::App().settings().setDictionariesEnabled(
							std::move(dicts));
						Core::App().saveSettingsDelayed();
					}
				}
				EmitSpellcheckState();
				// Defer reset so DictLoader does not destroy itself inside its own callback.
				crl::on_main([myGen] {
					if (gDictLoaderGen == myGen) {
						gDictLoader = nullptr;
					}
				});
			});
		EmitSpellcheckState();
	} else if (action == u"remove_dict"_q) {
		const int langId = o.value(u"langId"_q).toInt(0);
		if (langId != 0) {
			Spellchecker::RemoveDictionary(langId);
			auto dicts = Core::App().settings().dictionariesEnabled();
			if (ranges::contains(dicts, langId)) {
				dicts.erase(ranges::remove(dicts, langId), dicts.end());
				Core::App().settings().setDictionariesEnabled(std::move(dicts));
				Core::App().saveSettingsDelayed();
			}
		}
		EmitSpellcheckState();
	} else if (action == u"add_word"_q) {
		const auto word = o.value(u"word"_q).toString().trimmed();
		if (!word.isEmpty()) {
			Platform::Spellchecker::AddWord(word);
		}
	} else if (action == u"check_word"_q) {
		const auto word = o.value(u"word"_q).toString().trimmed();
		if (word.isEmpty() || Spellchecker::IsWordSkippable(word)) {
			QJsonObject out;
			out[u"word"_q] = word;
			out[u"correct"_q] = true;
			out[u"suggestions"_q] = QJsonArray();
			PostJsonEvent("spellcheck_suggestions", ToUtf8Json(out));
			return;
		}
		const auto alive = _aliveToken;
		auto *capturedSession = _session;
		Platform::Spellchecker::LookupWord(
			word,
			[this, alive, capturedSession, word](
					bool correct,
					std::vector<QString> &&suggestions) {
				if (!*alive || _session != capturedSession) {
					return;
				}
				QJsonArray arr;
				for (const auto &s : suggestions) {
					arr.append(s);
				}
				QJsonObject out;
				out[u"word"_q] = word;
				out[u"correct"_q] = correct;
				out[u"suggestions"_q] = arr;
				PostJsonEvent("spellcheck_suggestions", ToUtf8Json(out));
			});
	}
}

void CoreBridgeController::HotkeysAction(const std::string &jsonUtf8) {
	const auto doc = QJsonDocument::fromJson(
		QByteArray::fromStdString(jsonUtf8));
	if (!doc.isObject()) {
		return;
	}
	const auto o = doc.object();
	const auto action = o.value(u"action"_q).toString();

	if (action == u"load"_q) {
		EmitHotkeysState();
	} else if (action == u"reset_all"_q) {
		Shortcuts::ResetToDefaults();
		EmitHotkeysState();
	} else if (action == u"change"_q) {
		const auto *entry = FindHotkeyByName(o.value(u"command"_q).toString());
		if (!entry) {
			return;
		}
		const auto wasStr = o.value(u"was"_q).toString().trimmed();
		const auto nowStr = o.value(u"now"_q).toString().trimmed();
		const auto wasSeq = wasStr.isEmpty()
			? QKeySequence()
			: QKeySequence(wasStr, QKeySequence::PortableText);
		const auto nowSeq = nowStr.isEmpty()
			? QKeySequence()
			: QKeySequence(nowStr, QKeySequence::PortableText);
		if (!nowStr.isEmpty() && nowSeq.isEmpty()) {
			EmitHotkeysState();
			return;
		}
		Shortcuts::Change(wasSeq, nowSeq, entry->command);
		EmitHotkeysState();
	} else if (action == u"reset_one"_q) {
		const auto *entry = FindHotkeyByName(o.value(u"command"_q).toString());
		if (!entry) {
			return;
		}
		const auto wasStr = o.value(u"was"_q).toString().trimmed();
		const auto nowStr = o.value(u"now"_q).toString().trimmed();
		auto wasSeq = wasStr.isEmpty()
			? QKeySequence()
			: QKeySequence(wasStr, QKeySequence::PortableText);
		auto nowSeq = nowStr.isEmpty()
			? QKeySequence()
			: QKeySequence(nowStr, QKeySequence::PortableText);

		const auto currents = Shortcuts::KeysCurrents();
		const auto defaults = Shortcuts::KeysDefaults();
		if (wasSeq.isEmpty()) {
			for (const auto &[seq, cmds] : currents) {
				if (!seq.isEmpty() && cmds.contains(entry->command)) {
					wasSeq = seq;
					break;
				}
			}
		}
		if (nowSeq.isEmpty()) {
			for (const auto &[seq, cmds] : defaults) {
				if (!seq.isEmpty() && cmds.contains(entry->command)) {
					const auto it = currents.find(seq);
					if (it == end(currents) || !it->second.contains(entry->command)) {
						nowSeq = seq;
						break;
					}
				}
			}
		}
		if (!nowSeq.isEmpty()) {
			Shortcuts::RestoreDefaultFor(wasSeq, nowSeq, entry->command);
		} else if (!wasSeq.isEmpty()) {
			Shortcuts::Change(wasSeq, QKeySequence(), entry->command);
		}
		EmitHotkeysState();
	}
}

void CoreBridgeController::SetDownloadBoost(int32_t level) {
	FlutterBridge::AyuSetDownloadBoostLevel(level);
	QJsonObject out;
	out[u"level"_q] = FlutterBridge::AyuDownloadBoostLevel();
	PostJsonEvent("download_boost_state", ToUtf8Json(out));
}

void CoreBridgeController::AccountProfileAction(const std::string &jsonUtf8) {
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

	const auto parseId = [](const QJsonValue &v) -> uint64_t {
		if (v.isString()) {
			bool ok = false;
			const auto val = v.toString().trimmed().toULongLong(&ok);
			return ok ? val : 0ULL;
		}
		const auto n = v.toInteger(0);
		return n > 0 ? static_cast<uint64_t>(n) : 0ULL;
	};
	const auto emitActionResult = [](
			const QString &act,
			bool ok,
			const QString &error = QString()) {
		QJsonObject res;
		res[u"action"_q] = act;
		res[u"ok"_q] = ok;
		res[u"error"_q] = error;
		PostJsonEvent("account_profile_result", ToUtf8Json(res));
	};
	const auto refreshSelfProfile = [this] {
		if (!_session) {
			return;
		}
		const auto self = _session->user();
		self->updateFull();
		EmitSessionState();
		if (_profilePeerId == self->id) {
			PostJsonEvent("profile_info", ToUtf8Json(BuildPeerInfoObject(self)));
		}
		if (_activePeerId == self->id) {
			EmitPeerInfo();
		}
	};
	const auto resolveTargetPeer = [this, &parseId](const QJsonValue &v) -> PeerData* {
		const auto raw = parseId(v);
		return (raw == 0)
			? _session->user().get()
			: _session->data().peerLoaded(PeerId(raw));
	};
	const auto reloadUsernamesFor = [this, alive, capturedSession](
			not_null<PeerData*> peer) {
		_usernamesLifetime.destroy();
		const auto pidStr = QString::number(peer->id.value);
		_session->api().usernames().loadUsernames(
			peer
		) | rpl::on_next([this, alive, capturedSession, pidStr](
				const Data::Usernames &list) {
			if (!*alive || _session != capturedSession) {
				return;
			}
			QJsonArray arr;
			for (const auto &u : list) {
				QJsonObject uo;
				uo[u"username"_q] = u.username;
				uo[u"active"_q] = u.active;
				uo[u"editable"_q] = u.editable;
				arr.append(uo);
			}
			QJsonObject out;
			out[u"peerId"_q] = pidStr;
			out[u"usernames"_q] = arr;
			PostJsonEvent("usernames_list", ToUtf8Json(out));
		}, _usernamesLifetime);
	};

	if (action == u"send_change_phone_code"_q) {
		const auto phone = o.value(u"phone"_q).toString().trimmed();
		_session->api().request(MTPaccount_SendChangePhoneCode(
			MTP_string(phone),
			MTP_codeSettings(
				MTP_flags(0),
				MTPVector<MTPbytes>(),
				MTPstring(),
				MTPBool())
		)).done([this, alive, capturedSession, phone](
				const MTPauth_SentCode &result) {
			if (!*alive || _session != capturedSession) return;
			result.match([&](const MTPDauth_sentCode &data) {
				QJsonObject st;
				st[u"step"_q] = u"code_sent"_q;
				st[u"phone"_q] = phone;
				st[u"phoneCodeHash"_q] = QString::fromLatin1(
					qba(data.vphone_code_hash()));
				st[u"timeout"_q] = data.vtimeout() ? data.vtimeout()->v : 0;
				st[u"error"_q] = QString();
				PostJsonEvent("change_phone_state", ToUtf8Json(st));
			}, [&](const MTPDauth_sentCodeSuccess &) {
				QJsonObject st;
				st[u"step"_q] = u"done"_q;
				st[u"phone"_q] = phone;
				st[u"error"_q] = QString();
				PostJsonEvent("change_phone_state", ToUtf8Json(st));
			}, [&](const MTPDauth_sentCodePaymentRequired &) {
				QJsonObject st;
				st[u"step"_q] = u"error"_q;
				st[u"phone"_q] = phone;
				st[u"error"_q] = u"PAYMENT_REQUIRED"_q;
				PostJsonEvent("change_phone_state", ToUtf8Json(st));
			});
		}).fail([this, alive, capturedSession, phone](const MTP::Error &error) {
			if (!*alive || _session != capturedSession) return;
			QJsonObject st;
			st[u"step"_q] = u"error"_q;
			st[u"phone"_q] = phone;
			st[u"error"_q] = error.type();
			PostJsonEvent("change_phone_state", ToUtf8Json(st));
		}).send();
	} else if (action == u"confirm_change_phone"_q) {
		const auto phone = o.value(u"phone"_q).toString().trimmed();
		const auto hash = o.value(u"phoneCodeHash"_q).toString().trimmed();
		const auto code = o.value(u"code"_q).toString().trimmed();
		_session->api().request(MTPaccount_ChangePhone(
			MTP_string(phone),
			MTP_string(hash),
			MTP_string(code)
		)).done([this, alive, capturedSession, phone, refreshSelfProfile](
				const MTPUser &user) {
			if (!*alive || _session != capturedSession || !_session) return;
			_session->data().processUser(user);
			QJsonObject st;
			st[u"step"_q] = u"done"_q;
			st[u"phone"_q] = phone;
			st[u"error"_q] = QString();
			PostJsonEvent("change_phone_state", ToUtf8Json(st));
			refreshSelfProfile();
		}).fail([this, alive, capturedSession, phone](const MTP::Error &error) {
			if (!*alive || _session != capturedSession) return;
			QJsonObject st;
			st[u"step"_q] = u"error"_q;
			st[u"phone"_q] = phone;
			st[u"error"_q] = error.type();
			PostJsonEvent("change_phone_state", ToUtf8Json(st));
		}).send();
	} else if (action == u"load_usernames"_q) {
		auto *peer = resolveTargetPeer(o.value(u"peerId"_q));
		if (!peer) {
			QJsonObject out;
			out[u"peerId"_q] = u"0"_q;
			out[u"usernames"_q] = QJsonArray();
			PostJsonEvent("usernames_list", ToUtf8Json(out));
			return;
		}
		reloadUsernamesFor(peer);
	} else if (action == u"toggle_username"_q) {
		auto *peer = resolveTargetPeer(o.value(u"peerId"_q));
		const auto username = o.value(u"username"_q).toString().trimmed();
		const bool active = o.value(u"active"_q).toBool(true);
		if (!peer || username.isEmpty()) {
			emitActionResult(action, false, u"INVALID_ARGUMENT"_q);
			return;
		}
		const auto onDone = [this, alive, capturedSession, action, peer, emitActionResult, reloadUsernamesFor](
				const MTPBool &) {
			if (!*alive || _session != capturedSession || !_session) return;
			emitActionResult(action, true);
			reloadUsernamesFor(peer);
		};
		const auto onFail = [this, alive, capturedSession, action, emitActionResult](
				const MTP::Error &error) {
			if (!*alive || _session != capturedSession) return;
			emitActionResult(action, false, error.type());
		};
		if (peer->isSelf()) {
			_session->api().request(MTPaccount_ToggleUsername(
				MTP_string(username),
				MTP_bool(active)
			)).done(onDone).fail(onFail).send();
		} else if (auto *ch = peer->asChannel()) {
			if (!PeerInputValid(ch)) {
				emitActionResult(action, false, u"INVALID_PEER_INPUT"_q);
			} else {
				_session->api().request(MTPchannels_ToggleUsername(
					ch->inputChannel(),
					MTP_string(username),
					MTP_bool(active)
				)).done(onDone).fail(onFail).send();
			}
		} else {
			emitActionResult(action, false, u"UNSUPPORTED_PEER"_q);
		}
	} else if (action == u"reorder_usernames"_q) {
		auto *peer = resolveTargetPeer(o.value(u"peerId"_q));
		const auto orderArr = o.value(u"order"_q).toArray();
		QVector<MTPstring> tlOrder;
		tlOrder.reserve(orderArr.size());
		for (const auto &v : orderArr) {
			const auto s = v.toString().trimmed();
			if (!s.isEmpty()) {
				tlOrder.push_back(MTP_string(s));
			}
		}
		if (!peer || tlOrder.isEmpty()) {
			emitActionResult(action, false, u"INVALID_ARGUMENT"_q);
			return;
		}
		const auto onDone = [this, alive, capturedSession, action, peer, emitActionResult, reloadUsernamesFor](
				const MTPBool &) {
			if (!*alive || _session != capturedSession || !_session) return;
			emitActionResult(action, true);
			reloadUsernamesFor(peer);
		};
		const auto onFail = [this, alive, capturedSession, action, emitActionResult](
				const MTP::Error &error) {
			if (!*alive || _session != capturedSession) return;
			emitActionResult(action, false, error.type());
		};
		if (peer->isSelf()) {
			_session->api().request(MTPaccount_ReorderUsernames(
				MTP_vector<MTPstring>(std::move(tlOrder))
			)).done(onDone).fail(onFail).send();
		} else if (auto *ch = peer->asChannel()) {
			if (!PeerInputValid(ch)) {
				emitActionResult(action, false, u"INVALID_PEER_INPUT"_q);
			} else {
				_session->api().request(MTPchannels_ReorderUsernames(
					ch->inputChannel(),
					MTP_vector<MTPstring>(std::move(tlOrder))
				)).done(onDone).fail(onFail).send();
			}
		} else {
			emitActionResult(action, false, u"UNSUPPORTED_PEER"_q);
		}
	} else if (action == u"update_personal_channel"_q) {
		const auto rawChId = parseId(o.value(u"channelId"_q));
		ChannelData *ch = nullptr;
		if (rawChId != 0) {
			auto *p = _session->data().peerLoaded(PeerId(rawChId));
			if (!p || !p->asChannel()) {
				p = _session->data().peerLoaded(
					peerFromChannel(ChannelId(rawChId)));
			}
			ch = p ? p->asChannel() : nullptr;
			if (!ch || !PeerInputValid(ch)) {
				emitActionResult(
					action,
					false,
					ch ? u"INVALID_PEER_INPUT"_q : u"CHANNEL_NOT_FOUND"_q);
				return;
			}
		}
		const auto self = _session->user();
		const auto chId = ch ? peerToChannel(ch->id) : ChannelId();
		MsgId msgId;
		if (ch) {
			if (const auto *h = _session->data().historyLoaded(ch->id)) {
				if (const auto *last = h->lastServerMessage()) {
					msgId = last->id;
				}
			}
		}
		_session->api().request(MTPaccount_UpdatePersonalChannel(
			ch ? ch->inputChannel() : MTP_inputChannelEmpty()
		)).done([this, alive, capturedSession, action, self, chId, msgId, emitActionResult, refreshSelfProfile](
				const MTPBool &) {
			if (!*alive || _session != capturedSession || !_session) return;
			self->setPersonalChannel(chId, msgId);
			emitActionResult(action, true);
			refreshSelfProfile();
		}).fail([this, alive, capturedSession, action, emitActionResult](
				const MTP::Error &error) {
			if (!*alive || _session != capturedSession) return;
			emitActionResult(action, false, error.type());
		}).send();
	} else if (action == u"update_birthday"_q) {
		const bool clear = o.value(u"clear"_q).toBool(false);
		const int day = o.value(u"day"_q).toInt(0);
		const int month = o.value(u"month"_q).toInt(0);
		const int year = o.value(u"year"_q).toInt(0);
		const Data::Birthday bday = clear
			? Data::Birthday()
			: Data::Birthday(day, month, year);
		if (!clear && !bday.valid()) {
			emitActionResult(action, false, u"BIRTHDAY_INVALID"_q);
			return;
		}
		using Flag = MTPaccount_UpdateBirthday::Flag;
		using BFlag = MTPDbirthday::Flag;
		const auto self = _session->user();
		_session->api().request(MTPaccount_UpdateBirthday(
			MTP_flags(bday ? Flag::f_birthday : Flag()),
			MTP_birthday(
				MTP_flags(bday.year() ? BFlag::f_year : BFlag()),
				MTP_int(bday.day()),
				MTP_int(bday.month()),
				MTP_int(bday.year()))
		)).done([this, alive, capturedSession, action, self, bday, emitActionResult, refreshSelfProfile](
				const MTPBool &) {
			if (!*alive || _session != capturedSession || !_session) return;
			self->setBirthday(bday);
			emitActionResult(action, true);
			refreshSelfProfile();
		}).fail([this, alive, capturedSession, action, emitActionResult](
				const MTP::Error &error) {
			if (!*alive || _session != capturedSession) return;
			emitActionResult(action, false, error.type());
		}).send();
	} else if (action == u"set_emoji_status"_q) {
		const auto docId = static_cast<DocumentId>(parseId(o.value(u"docId"_q)));
		const TimeId until = static_cast<TimeId>(o.value(u"until"_q).toInt(0));
		using EFlag = MTPDemojiStatus::Flag;
		const auto status = (docId == 0)
			? MTP_emojiStatusEmpty()
			: MTP_emojiStatus(
				MTP_flags(until ? EFlag::f_until : EFlag()),
				MTP_long(docId),
				MTP_int(until));
		const auto self = _session->user();
		_session->api().request(MTPaccount_UpdateEmojiStatus(
			status
		)).done([this, alive, capturedSession, action, self, docId, until, emitActionResult, refreshSelfProfile](
				const MTPBool &) {
			if (!*alive || _session != capturedSession || !_session) return;
			self->setEmojiStatus(
				docId ? EmojiStatusId{ .documentId = docId } : EmojiStatusId(),
				until);
			emitActionResult(action, true);
			refreshSelfProfile();
		}).fail([this, alive, capturedSession, action, emitActionResult](
				const MTP::Error &error) {
			if (!*alive || _session != capturedSession) return;
			emitActionResult(action, false, error.type());
		}).send();
	} else if (action == u"load_peer_colors"_q) {
		const auto emitPalette = [this] {
			if (!_session) return;
			const auto &pc = _session->api().peerColors();
			const auto indices = pc.indicesCurrent();
			const auto &reqGroup = pc.requiredLevelsGroup();
			const auto &reqChannel = pc.requiredLevelsChannel();
			std::unordered_set<uint8> suggestedSet;
			for (const auto s : pc.suggested()) {
				suggestedSet.insert(s);
			}
			QJsonArray colorsArr;
			if (indices.colors) {
				const auto &arr = *indices.colors;
				for (int i = 0; i < static_cast<int>(arr.size()); ++i) {
					const auto &data = arr[i];
					QJsonArray lightArr;
					QJsonArray darkArr;
					for (const auto c : data.light) {
						if (c != 0) lightArr.append(static_cast<qint64>(c & 0x00FFFFFF));
					}
					for (const auto c : data.dark) {
						if (c != 0) darkArr.append(static_cast<qint64>(c & 0x00FFFFFF));
					}
					if (lightArr.isEmpty() && darkArr.isEmpty()) {
						continue;
					}
					QJsonObject co;
					co[u"index"_q] = i;
					co[u"palette"_q] = lightArr;
					co[u"darkPalette"_q] = darkArr;
					co[u"suggested"_q] = suggestedSet.contains(static_cast<uint8>(i));
					const auto cg = reqGroup.find(static_cast<uint8>(i));
					const auto cc = reqChannel.find(static_cast<uint8>(i));
					co[u"groupMinLevel"_q] = (cg != end(reqGroup)) ? cg->second : 0;
					co[u"channelMinLevel"_q] = (cc != end(reqChannel)) ? cc->second : 0;
					colorsArr.append(co);
				}
			}
			QJsonArray profileArr;
			for (const auto idx : pc.profileColorIndices()) {
				const auto prof = pc.colorProfileFor(idx);
				if (!prof) {
					continue;
				}
				const auto toInts = [](const std::vector<QColor> &vec) {
					QJsonArray a;
					for (const auto &c : vec) {
						a.append(static_cast<qint64>(c.rgb() & 0x00FFFFFF));
					}
					return a;
				};
				QJsonObject po;
				po[u"index"_q] = static_cast<int>(idx);
				po[u"palette"_q] = toInts(prof->palette);
				po[u"bg"_q] = toInts(prof->bg);
				po[u"story"_q] = toInts(prof->story);
				po[u"channelMinLevel"_q] = pc.requiredLevelFor(
					PeerId(), idx, false, true);
				po[u"groupMinLevel"_q] = pc.requiredLevelFor(
					PeerId(), idx, true, true);
				profileArr.append(po);
			}
			const auto self = _session->user();
			QJsonObject out;
			out[u"colors"_q] = colorsArr;
			out[u"profileColors"_q] = profileArr;
			out[u"selfAccentIndex"_q] = static_cast<int>(self->colorIndex());
			out[u"selfBackgroundEmojiId"_q] = QString::number(
				static_cast<qulonglong>(self->backgroundEmojiId()));
			out[u"selfProfileColorIndex"_q] = self->colorProfileIndex().has_value()
				? static_cast<int>(*self->colorProfileIndex())
				: -1;
			out[u"selfProfileBackgroundEmojiId"_q] = QString::number(
				static_cast<qulonglong>(self->profileBackgroundEmojiId()));
			PostJsonEvent("peer_colors_palette", ToUtf8Json(out));
		};
		emitPalette();
		if (!_session->api().peerColors().indicesCurrent().colors) {
			_peerColorsLifetime.destroy();
			_session->api().peerColors().indicesValue(
			) | rpl::skip(1) | rpl::take(1) | rpl::on_next([
					this, alive, capturedSession, emitPalette](
					const Ui::ColorIndicesCompressed &) {
				if (!*alive || _session != capturedSession) return;
				emitPalette();
			}, _peerColorsLifetime);
		}
	} else if (action == u"update_peer_color"_q) {
		const bool forProfile = o.value(u"forProfile"_q).toBool(false);
		const int colorIndex = o.value(u"colorIndex"_q).toInt(-1);
		const auto bgEmojiId = static_cast<DocumentId>(
			parseId(o.value(u"backgroundEmojiId"_q)));
		using Flag = MTPaccount_UpdateColor::Flag;
		using ColorFlag = MTPDpeerColor::Flag;
		const bool hasColor = (colorIndex >= 0);
		const auto colorFlags = ColorFlag()
			| (hasColor ? ColorFlag::f_color : ColorFlag(0))
			| (bgEmojiId ? ColorFlag::f_background_emoji_id : ColorFlag(0));
		const auto flags = (forProfile ? Flag::f_for_profile : Flag(0))
			| ((hasColor || bgEmojiId) ? Flag::f_color : Flag(0));
		const auto self = _session->user();
		_session->api().request(MTPaccount_UpdateColor(
			MTP_flags(flags),
			MTP_peerColor(
				MTP_flags(colorFlags),
				MTP_int(std::max(0, colorIndex)),
				MTP_long(bgEmojiId))
		)).done([this, alive, capturedSession, action, self, forProfile, colorIndex, bgEmojiId, emitActionResult, refreshSelfProfile](
				const MTPBool &) {
			if (!*alive || _session != capturedSession || !_session) return;
			if (forProfile) {
				if (colorIndex < 0) {
					self->clearColorProfileIndex();
				} else {
					self->changeColorProfileIndex(static_cast<uint8>(colorIndex));
				}
				self->changeProfileBackgroundEmojiId(bgEmojiId);
			} else {
				if (colorIndex < 0) {
					self->clearColorIndex();
				} else {
					self->changeColorIndex(static_cast<uint8>(colorIndex));
				}
				self->changeBackgroundEmojiId(bgEmojiId);
			}
			emitActionResult(action, true);
			refreshSelfProfile();
		}).fail([this, alive, capturedSession, action, emitActionResult](
				const MTP::Error &error) {
			if (!*alive || _session != capturedSession) return;
			emitActionResult(action, false, error.type());
		}).send();
	}
}

void CoreBridgeController::PeerNotifyAction(const std::string &jsonUtf8) {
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
	const auto peerRaw = o.value(u"peerId"_q).isString()
		? o.value(u"peerId"_q).toString().trimmed().toULongLong()
		: static_cast<uint64_t>(std::max<qint64>(0, o.value(u"peerId"_q).toInteger(0)));
	const auto emitNotifyResult = [](
			uint64_t pid,
			bool ok,
			qint64 muteUntil,
			bool silentPosts,
			DocumentId soundId,
			const QString &error = QString()) {
		QJsonObject out;
		out[u"peerId"_q] = QString::number(static_cast<qulonglong>(pid));
		out[u"ok"_q] = ok;
		out[u"muteUntil"_q] = muteUntil;
		out[u"silentPosts"_q] = silentPosts;
		out[u"soundId"_q] = QString::number(static_cast<qulonglong>(soundId));
		out[u"error"_q] = error;
		PostJsonEvent("peer_notify_result", ToUtf8Json(out));
	};
	auto *peer = peerRaw
		? _session->data().peerLoaded(PeerId(peerRaw))
		: nullptr;
	if (!peer) {
		emitNotifyResult(peerRaw, false, 0, false, 0, u"PEER_NOT_FOUND"_q);
		return;
	}

	auto &ns = _session->data().notifySettings();
	if (action == u"set_mute"_q) {
		const auto mode = o.value(u"mode"_q).toString(u"unmute"_q);
		const int seconds = std::max(0, o.value(u"seconds"_q).toInt(0));
		Data::MuteValue mute;
		if (mode == u"forever"_q) {
			mute.forever = true;
		} else if (mode == u"duration"_q && seconds > 0) {
			mute.period = seconds;
		} else {
			mute.unmute = true;
		}
		const std::optional<bool> silentPosts = o.contains(u"silent"_q)
			? std::make_optional(o.value(u"silent"_q).toBool(false))
			: std::nullopt;
		ns.update(peer, mute, silentPosts, std::nullopt, std::nullopt);
	} else if (action == u"set_sound"_q) {
		const auto soundType = o.value(u"soundType"_q).toString(u"default"_q);
		Data::NotifySound sound;
		if (soundType == u"none"_q) {
			sound.none = true;
		} else if (soundType == u"ringtone"_q) {
			const auto rid = o.value(u"ringtoneId"_q).isString()
				? o.value(u"ringtoneId"_q).toString().trimmed().toULongLong()
				: static_cast<uint64_t>(std::max<qint64>(
					0, o.value(u"ringtoneId"_q).toInteger(0)));
			if (rid == 0) {
				emitNotifyResult(
					peer->id.value,
					false,
					static_cast<qint64>(peer->notify().muteUntil().value_or(0)),
					peer->notify().silentPosts().value_or(false),
					peer->notify().sound() ? peer->notify().sound()->id : 0,
					u"INVALID_RINGTONE"_q);
				return;
			}
			sound.id = static_cast<DocumentId>(rid);
		}
		ns.update(peer, {}, std::nullopt, sound, std::nullopt);
	} else {
		emitNotifyResult(
			peer->id.value,
			false,
			static_cast<qint64>(peer->notify().muteUntil().value_or(0)),
			peer->notify().silentPosts().value_or(false),
			peer->notify().sound() ? peer->notify().sound()->id : 0,
			u"UNKNOWN_ACTION"_q);
		return;
	}

	emitNotifyResult(
		peer->id.value,
		true,
		static_cast<qint64>(peer->notify().muteUntil().value_or(0)),
		peer->notify().silentPosts().value_or(false),
		peer->notify().sound() ? peer->notify().sound()->id : 0);
	if (_activePeerId == peer->id) {
		EmitPeerInfo();
	}
	if (_profilePeerId == peer->id) {
		PostJsonEvent("profile_info", ToUtf8Json(BuildPeerInfoObject(peer)));
	}
	ScheduleDialogsEmit();
}

void CoreBridgeController::RingtonesAction(const std::string &jsonUtf8) {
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

	const auto loadRingtones = [this, alive, capturedSession] {
		if (!*alive || _session != capturedSession || !_session) {
			return;
		}
		_session->api().request(MTPaccount_GetSavedRingtones(
			MTP_long(0)
		)).done([this, alive, capturedSession](
				const MTPaccount_SavedRingtones &result) {
			if (!*alive || _session != capturedSession || !_session) return;
			QJsonArray arr;
			result.match([&](const MTPDaccount_savedRingtones &data) {
				for (const auto &d : data.vringtones().v) {
					const auto docPtr = _session->data().processDocument(d);
					docPtr->forceToCache(true);
					RegisterDoc(docPtr);
					QJsonObject r;
					r[u"docId"_q] = QString::number(
						static_cast<qulonglong>(docPtr->id));
					QString title;
					if (const auto *song = docPtr->song();
							song && !song->title.isEmpty()) {
						title = song->performer.isEmpty()
							? song->title
							: (song->performer + u" - "_q + song->title);
					} else {
						title = docPtr->filename();
					}
					r[u"title"_q] = title.isEmpty() ? u"Ringtone"_q : title;
					r[u"size"_q] = static_cast<qint64>(docPtr->size);
					r[u"durationMs"_q] = static_cast<qint64>(docPtr->duration());
					r[u"mimeType"_q] = docPtr->mimeString();
					arr.append(r);
				}
			}, [&](const MTPDaccount_savedRingtonesNotModified &) {
			});
			QJsonObject out;
			out[u"ringtones"_q] = arr;
			out[u"ok"_q] = true;
			out[u"error"_q] = QString();
			PostJsonEvent("saved_ringtones", ToUtf8Json(out));
		}).fail([this, alive, capturedSession](const MTP::Error &error) {
			if (!*alive || _session != capturedSession) return;
			QJsonObject out;
			out[u"ringtones"_q] = QJsonArray();
			out[u"ok"_q] = false;
			out[u"error"_q] = error.type();
			PostJsonEvent("saved_ringtones", ToUtf8Json(out));
		}).send();
	};

	if (action == u"load"_q) {
		loadRingtones();
	} else if (action == u"remove"_q) {
		const auto docId = static_cast<DocumentId>(
			o.value(u"docId"_q).isString()
				? o.value(u"docId"_q).toString().trimmed().toULongLong()
				: static_cast<uint64_t>(std::max<qint64>(
					0, o.value(u"docId"_q).toInteger(0))));
		if (docId == 0) {
			QJsonObject out;
			out[u"ringtones"_q] = QJsonArray();
			out[u"ok"_q] = false;
			out[u"error"_q] = u"INVALID_DOC_ID"_q;
			PostJsonEvent("saved_ringtones", ToUtf8Json(out));
			return;
		}
		const auto docPtr = _session->data().document(docId);
		_session->api().request(MTPaccount_SaveRingtone(
			docPtr->mtpInput(),
			MTP_bool(true)
		)).done([this, alive, capturedSession, loadRingtones](
				const MTPaccount_SavedRingtone &) {
			if (!*alive || _session != capturedSession) return;
			loadRingtones();
		}).fail([this, alive, capturedSession](const MTP::Error &error) {
			if (!*alive || _session != capturedSession) return;
			QJsonObject out;
			out[u"ringtones"_q] = QJsonArray();
			out[u"ok"_q] = false;
			out[u"error"_q] = error.type();
			PostJsonEvent("saved_ringtones", ToUtf8Json(out));
		}).send();
	} else if (action == u"upload"_q) {
		const auto path = o.value(u"path"_q).toString().trimmed();
		QFile f(path);
		if (path.isEmpty() || !f.open(QIODevice::ReadOnly)) {
			QJsonObject out;
			out[u"ringtones"_q] = QJsonArray();
			out[u"ok"_q] = false;
			out[u"error"_q] = u"FILE_OPEN_FAILED"_q;
			PostJsonEvent("saved_ringtones", ToUtf8Json(out));
			return;
		}
		const QByteArray bytes = f.readAll();
		if (bytes.isEmpty()
				|| bytes.size() > _session->api().ringtones().maxSize()) {
			QJsonObject out;
			out[u"ringtones"_q] = QJsonArray();
			out[u"ok"_q] = false;
			out[u"error"_q] = bytes.isEmpty()
				? u"FILE_EMPTY"_q
				: u"RINGTONE_TOO_LARGE"_q;
			PostJsonEvent("saved_ringtones", ToUtf8Json(out));
			return;
		}
		const QFileInfo fi(path);
		const QString filename = fi.fileName().isEmpty()
			? u"ringtone.mp3"_q
			: fi.fileName();
		const QString mime = QMimeDatabase().mimeTypeForFile(fi).name();
		_ringtonesLifetime.destroy();
		_session->api().ringtones().uploadDones(
		) | rpl::take(1) | rpl::on_next([
				this, alive, capturedSession, loadRingtones](DocumentId) {
			if (!*alive || _session != capturedSession) return;
			loadRingtones();
		}, _ringtonesLifetime);
		_session->api().ringtones().uploadFails(
		) | rpl::take(1) | rpl::on_next([
				this, alive, capturedSession](const QString &err) {
			if (!*alive || _session != capturedSession) return;
			QJsonObject out;
			out[u"ringtones"_q] = QJsonArray();
			out[u"ok"_q] = false;
			out[u"error"_q] = err;
			PostJsonEvent("saved_ringtones", ToUtf8Json(out));
		}, _ringtonesLifetime);
		_session->api().ringtones().upload(
			filename,
			mime.isEmpty() ? u"audio/mpeg"_q : mime,
			bytes);
	}
}

void CoreBridgeController::SessionSettingsAction(const std::string &jsonUtf8) {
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
	if (action != u"change"_q) {
		return;
	}
	const uint64_t hash = o.value(u"hash"_q).isString()
		? o.value(u"hash"_q).toString().trimmed().toULongLong()
		: static_cast<uint64_t>(std::max<qint64>(
			0, o.value(u"hash"_q).toInteger(0)));
	const bool hasCalls = o.contains(u"callsDisabled"_q);
	const bool hasEncrypted = o.contains(u"encryptedDisabled"_q);
	const bool callsDisabled = o.value(u"callsDisabled"_q).toBool(false);
	const bool encryptedDisabled = o.value(u"encryptedDisabled"_q).toBool(false);
	if (!hasCalls && !hasEncrypted) {
		return;
	}
	using Flag = MTPaccount_ChangeAuthorizationSettings::Flag;
	const auto flags = (hasCalls ? Flag::f_call_requests_disabled : Flag(0))
		| (hasEncrypted ? Flag::f_encrypted_requests_disabled : Flag(0));
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	_session->api().request(MTPaccount_ChangeAuthorizationSettings(
		MTP_flags(flags),
		MTP_long(hash),
		hasEncrypted ? MTP_bool(encryptedDisabled) : MTPBool(),
		hasCalls ? MTP_bool(callsDisabled) : MTPBool()
	)).done([this, alive, capturedSession, hash, hasCalls, hasEncrypted, callsDisabled, encryptedDisabled](
			const MTPBool &) {
		if (!*alive || _session != capturedSession || !_session) return;
		auto &entry = _sessionRequestFlags[hash];
		if (hasCalls) entry.first = callsDisabled;
		if (hasEncrypted) entry.second = encryptedDisabled;
		EmitSessionsList(_session->api().authorizations().list());
		_session->api().authorizations().reload();
		QJsonObject res;
		res[u"ok"_q] = true;
		res[u"hash"_q] = QString::number(static_cast<qulonglong>(hash));
		PostJsonEvent("session_settings_result", ToUtf8Json(res));
	}).fail([this, alive, capturedSession, hash](const MTP::Error &error) {
		if (!*alive || _session != capturedSession) return;
		QJsonObject res;
		res[u"ok"_q] = false;
		res[u"hash"_q] = QString::number(static_cast<qulonglong>(hash));
		res[u"error"_q] = error.type();
		PostJsonEvent("session_settings_result", ToUtf8Json(res));
	}).send();
}

void ResetSettingsBridgeStateImpl() {
	for (auto &[idx, entry] : gProxyChecks) {
		if (entry) {
			entry->finished = true;
			MTP::ResetProxyCheckers(entry->v4, entry->v6);
		}
	}
	gProxyChecks.clear();
	gSensitiveContentLifetime.destroy();
	gPasskeysLifetime.destroy();
	gBusinessLifetime.destroy();
	gSpellcheckLifetime.destroy();
	++gDictLoaderGen;
	gDictLoader = nullptr;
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
