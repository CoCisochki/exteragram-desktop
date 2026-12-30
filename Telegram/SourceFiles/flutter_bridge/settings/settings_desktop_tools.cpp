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

rpl::lifetime gSpellcheckLifetime;
base::unique_qptr<Spellchecker::DictLoader> gDictLoader;
uint64_t gDictLoaderGen = 0;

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

} // namespace

void ResetSpellcheckState() {
	gSpellcheckLifetime.destroy();
}

void ResetDictLoaderState() {
	++gDictLoaderGen;
	gDictLoader = nullptr;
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

} // namespace FlutterBridge::detail
