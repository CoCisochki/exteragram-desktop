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

rpl::lifetime gBusinessLifetime;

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

} // namespace

void ResetBusinessState() {
	gBusinessLifetime.destroy();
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

} // namespace FlutterBridge::detail
