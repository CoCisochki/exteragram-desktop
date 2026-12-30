#include "flutter_bridge/bridge_controller.h"
#include "flutter_bridge/bridge_frame_push.h"

#include "api/api_editing.h"
#include "base/random.h"
#include "calls/calls_emoji_fingerprint.h"
#include "data/data_forum_icons.h"
#include "data/data_msg_id.h"
#include "data/data_photo.h"
#include "data/data_photo_media.h"
#include "data/data_statistics.h"
#include "data/data_statistics_chart.h"
#include "data/data_statistics_lists.h"
#include "data/data_web_page.h"
#include "history/history.h"
#include "history/history_item.h"
#include "history/history_item_components.h"
#include "storage/storage_account.h"
#include <tgcalls/desktop_capturer/DesktopCaptureSourceManager.h>

#include <cstring>

#include "flutter_bridge/bridge_common.h"

namespace FlutterBridge::detail {

namespace {

QString AdminLogMsgPreview(const MTPMessage &msg) {
	return msg.match([](const MTPDmessage &d) {
		auto text = qs(d.vmessage()).simplified();
		if (text.size() > 80) {
			text = text.left(80) + u"..."_q;
		}
		return text.isEmpty() ? u"[media]"_q : text;
	}, [](const MTPDmessageService &) {
		return u"[service]"_q;
	}, [](const MTPDmessageEmpty &) {
		return QString();
	});
}

QString AdminLogTopicTitle(const MTPForumTopic &topic) {
	return topic.match([](const MTPDforumTopic &t) {
		return qs(t.vtitle());
	}, [](const MTPDforumTopicDeleted &) {
		return u"Deleted topic"_q;
	});
}

QString AdminLogParticipantName(
		not_null<Main::Session*> session,
		not_null<ChannelData*> channel,
		const MTPChannelParticipant &tlPart) {
	const auto parsed = Api::ChatParticipant(tlPart, channel);
	if (auto *p = session->data().peerLoaded(parsed.id())) {
		return p->name();
	}
	return QString::number(parsed.id().value);
}

std::pair<QString, QString> DescribeAdminLogAction(
		not_null<Main::Session*> session,
		not_null<ChannelData*> channel,
		const MTPChannelAdminLogEventAction &action) {
	return action.match([&](const MTPDchannelAdminLogEventActionChangeTitle &d)
			-> std::pair<QString, QString> {
		return { u"change_title"_q, u"Changed title to \""_q + qs(d.vnew_value()) + u"\""_q };
	}, [&](const MTPDchannelAdminLogEventActionChangeAbout &d)
			-> std::pair<QString, QString> {
		return { u"change_about"_q, u"Updated description: "_q + qs(d.vnew_value()).left(80) };
	}, [&](const MTPDchannelAdminLogEventActionChangeUsername &d)
			-> std::pair<QString, QString> {
		const auto u = qs(d.vnew_value());
		return { u"change_username"_q, u.isEmpty() ? u"Removed public username"_q : (u"Changed username to @"_q + u) };
	}, [&](const MTPDchannelAdminLogEventActionChangePhoto &)
			-> std::pair<QString, QString> {
		return { u"change_photo"_q, u"Updated chat photo"_q };
	}, [&](const MTPDchannelAdminLogEventActionToggleInvites &d)
			-> std::pair<QString, QString> {
		return { u"toggle_invites"_q, mtpIsTrue(d.vnew_value()) ? u"Enabled invites"_q : u"Disabled invites"_q };
	}, [&](const MTPDchannelAdminLogEventActionToggleSignatures &d)
			-> std::pair<QString, QString> {
		return { u"toggle_signatures"_q, mtpIsTrue(d.vnew_value()) ? u"Enabled signatures"_q : u"Disabled signatures"_q };
	}, [&](const MTPDchannelAdminLogEventActionToggleSignatureProfiles &d)
			-> std::pair<QString, QString> {
		return { u"toggle_signature_profiles"_q, mtpIsTrue(d.vnew_value()) ? u"Enabled author profiles"_q : u"Disabled author profiles"_q };
	}, [&](const MTPDchannelAdminLogEventActionUpdatePinned &d)
			-> std::pair<QString, QString> {
		const auto preview = AdminLogMsgPreview(d.vmessage());
		return { u"pin_message"_q, preview.isEmpty() ? u"Unpinned message"_q : (u"Pinned: "_q + preview) };
	}, [&](const MTPDchannelAdminLogEventActionEditMessage &d)
			-> std::pair<QString, QString> {
		return { u"edit_message"_q, u"Edited: "_q + AdminLogMsgPreview(d.vnew_message()) };
	}, [&](const MTPDchannelAdminLogEventActionDeleteMessage &d)
			-> std::pair<QString, QString> {
		return { u"delete_message"_q, u"Deleted: "_q + AdminLogMsgPreview(d.vmessage()) };
	}, [&](const MTPDchannelAdminLogEventActionParticipantJoin &)
			-> std::pair<QString, QString> {
		return { u"join"_q, u"Joined the chat"_q };
	}, [&](const MTPDchannelAdminLogEventActionParticipantLeave &)
			-> std::pair<QString, QString> {
		return { u"leave"_q, u"Left the chat"_q };
	}, [&](const MTPDchannelAdminLogEventActionParticipantInvite &d)
			-> std::pair<QString, QString> {
		return { u"invite"_q, u"Invited "_q + AdminLogParticipantName(session, channel, d.vparticipant()) };
	}, [&](const MTPDchannelAdminLogEventActionParticipantToggleBan &d)
			-> std::pair<QString, QString> {
		return { u"toggle_ban"_q, u"Updated restrictions for "_q + AdminLogParticipantName(session, channel, d.vnew_participant()) };
	}, [&](const MTPDchannelAdminLogEventActionParticipantToggleAdmin &d)
			-> std::pair<QString, QString> {
		return { u"toggle_admin"_q, u"Updated admin rights for "_q + AdminLogParticipantName(session, channel, d.vnew_participant()) };
	}, [&](const MTPDchannelAdminLogEventActionTogglePreHistoryHidden &d)
			-> std::pair<QString, QString> {
		return { u"toggle_prehistory"_q, mtpIsTrue(d.vnew_value()) ? u"Hid chat history for new members"_q : u"Made chat history visible"_q };
	}, [&](const MTPDchannelAdminLogEventActionDefaultBannedRights &)
			-> std::pair<QString, QString> {
		return { u"default_rights"_q, u"Updated default member permissions"_q };
	}, [&](const MTPDchannelAdminLogEventActionStopPoll &d)
			-> std::pair<QString, QString> {
		return { u"stop_poll"_q, u"Stopped poll: "_q + AdminLogMsgPreview(d.vmessage()) };
	}, [&](const MTPDchannelAdminLogEventActionChangeLinkedChat &d)
			-> std::pair<QString, QString> {
		return { u"linked_chat"_q, d.vnew_value().v ? u"Linked discussion group"_q : u"Unlinked discussion group"_q };
	}, [&](const MTPDchannelAdminLogEventActionToggleSlowMode &d)
			-> std::pair<QString, QString> {
		const int sec = d.vnew_value().v;
		return { u"slow_mode"_q, sec > 0 ? (u"Set slow mode to "_q + QString::number(sec) + u"s"_q) : u"Disabled slow mode"_q };
	}, [&](const MTPDchannelAdminLogEventActionStartGroupCall &)
			-> std::pair<QString, QString> {
		return { u"start_group_call"_q, u"Started voice chat"_q };
	}, [&](const MTPDchannelAdminLogEventActionDiscardGroupCall &)
			-> std::pair<QString, QString> {
		return { u"discard_group_call"_q, u"Ended voice chat"_q };
	}, [&](const MTPDchannelAdminLogEventActionChangeHistoryTTL &d)
			-> std::pair<QString, QString> {
		const int sec = d.vnew_value().v;
		return { u"history_ttl"_q, sec > 0 ? (u"Set auto-delete timer to "_q + QString::number(sec) + u"s"_q) : u"Disabled auto-delete timer"_q };
	}, [&](const MTPDchannelAdminLogEventActionToggleNoForwards &d)
			-> std::pair<QString, QString> {
		return { u"toggle_noforwards"_q, mtpIsTrue(d.vnew_value()) ? u"Restricted saving content"_q : u"Allowed saving content"_q };
	}, [&](const MTPDchannelAdminLogEventActionChangeAvailableReactions &)
			-> std::pair<QString, QString> {
		return { u"change_reactions"_q, u"Updated available reactions"_q };
	}, [&](const MTPDchannelAdminLogEventActionToggleForum &d)
			-> std::pair<QString, QString> {
		return { u"toggle_forum"_q, mtpIsTrue(d.vnew_value()) ? u"Enabled topics"_q : u"Disabled topics"_q };
	}, [&](const MTPDchannelAdminLogEventActionCreateTopic &d)
			-> std::pair<QString, QString> {
		return { u"create_topic"_q, u"Created topic \""_q + AdminLogTopicTitle(d.vtopic()) + u"\""_q };
	}, [&](const MTPDchannelAdminLogEventActionEditTopic &d)
			-> std::pair<QString, QString> {
		return { u"edit_topic"_q, u"Edited topic \""_q + AdminLogTopicTitle(d.vnew_topic()) + u"\""_q };
	}, [&](const MTPDchannelAdminLogEventActionDeleteTopic &d)
			-> std::pair<QString, QString> {
		return { u"delete_topic"_q, u"Deleted topic \""_q + AdminLogTopicTitle(d.vtopic()) + u"\""_q };
	}, [&](const MTPDchannelAdminLogEventActionPinTopic &d)
			-> std::pair<QString, QString> {
		return { u"pin_topic"_q, d.vnew_topic() ? (u"Pinned topic \""_q + AdminLogTopicTitle(*d.vnew_topic()) + u"\""_q) : u"Unpinned topic"_q };
	}, [&](const MTPDchannelAdminLogEventActionToggleAntiSpam &d)
			-> std::pair<QString, QString> {
		return { u"toggle_antispam"_q, mtpIsTrue(d.vnew_value()) ? u"Enabled anti-spam"_q : u"Disabled anti-spam"_q };
	}, [&](const MTPDchannelAdminLogEventActionParticipantJoinByInvite &)
			-> std::pair<QString, QString> {
		return { u"join_by_invite"_q, u"Joined via invite link"_q };
	}, [&](const MTPDchannelAdminLogEventActionParticipantJoinByRequest &)
			-> std::pair<QString, QString> {
		return { u"join_by_request"_q, u"Approved join request"_q };
	}, [&](const MTPDchannelAdminLogEventActionExportedInviteDelete &)
			-> std::pair<QString, QString> {
		return { u"invite_delete"_q, u"Deleted invite link"_q };
	}, [&](const MTPDchannelAdminLogEventActionExportedInviteRevoke &)
			-> std::pair<QString, QString> {
		return { u"invite_revoke"_q, u"Revoked invite link"_q };
	}, [&](const MTPDchannelAdminLogEventActionExportedInviteEdit &)
			-> std::pair<QString, QString> {
		return { u"invite_edit"_q, u"Edited invite link"_q };
	}, [&](const MTPDchannelAdminLogEventActionParticipantEditRank &d)
			-> std::pair<QString, QString> {
		return { u"edit_rank"_q, u"Changed rank to \""_q + qs(d.vnew_rank()) + u"\""_q };
	}, [&](const MTPDchannelAdminLogEventActionSendMessage &d)
			-> std::pair<QString, QString> {
		return { u"send_message"_q, AdminLogMsgPreview(d.vmessage()) };
	}, [&](const auto &) -> std::pair<QString, QString> {
		return { u"other"_q, u"Admin action"_q };
	});
}

QString StatLineHexColor(const Data::StatisticalChart::Line &line) {
	if (line.color.isValid()) {
		return line.color.name(QColor::HexRgb);
	}
	if (line.colorKey == u"BLUE"_q) return u"#4CA4F5"_q;
	if (line.colorKey == u"GREEN"_q) return u"#66C97E"_q;
	if (line.colorKey == u"RED"_q) return u"#E06C75"_q;
	if (line.colorKey == u"GOLDEN"_q) return u"#E5C07B"_q;
	if (line.colorKey == u"LIGHTBLUE"_q) return u"#56B6C2"_q;
	if (line.colorKey == u"LIGHTGREEN"_q) return u"#98C379"_q;
	if (line.colorKey == u"ORANGE"_q) return u"#F0934D"_q;
	if (line.colorKey == u"INDIGO"_q) return u"#6C7BFF"_q;
	if (line.colorKey == u"PURPLE"_q) return u"#B388EB"_q;
	if (line.colorKey == u"CYAN"_q) return u"#4ECDC4"_q;
	return QString();
}

QJsonObject SerializeStatGraph(
		const Data::StatisticalGraph &g,
		const QString &id,
		const QString &title) {
	QJsonObject o;
	o[u"id"_q] = id;
	o[u"title"_q] = title;
	o[u"type"_q] = u"line"_q;
	o[u"isPercentage"_q] = g.chart.hasPercentages;
	o[u"isStacked"_q] = false;
	o[u"hasZoom"_q] = !g.zoomToken.isEmpty();
	if (!g.error.isEmpty()) {
		o[u"error"_q] = g.error;
	}
	if (!g.zoomToken.isEmpty()) {
		o[u"token"_q] = g.zoomToken;
	}
	QJsonArray xArr;
	for (const auto xVal : g.chart.x) {
		xArr.append(static_cast<qint64>(xVal));
	}
	o[u"xTimestamps"_q] = xArr;
	QJsonArray seriesArr;
	for (const auto &line : g.chart.lines) {
		QJsonObject so;
		so[u"id"_q] = line.idString;
		so[u"name"_q] = line.name;
		const auto colorHex = StatLineHexColor(line);
		if (!colorHex.isEmpty()) {
			so[u"color"_q] = colorHex;
		}
		QJsonArray valArr;
		for (const auto yVal : line.y) {
			valArr.append(static_cast<double>(yVal));
		}
		so[u"values"_q] = valArr;
		seriesArr.append(so);
	}
	o[u"series"_q] = seriesArr;
	return o;
}

} // namespace

// ---------------------------------------------------------------------------
// 4E. Wave B: Admin Log, Join Requests, Forum Icons, Similar, Stats, WebApp
// ---------------------------------------------------------------------------

void CoreBridgeController::LoadAdminLog(
		int64_t peerIdRaw,
		const std::string &queryUtf8,
		int32_t filterMask,
		int64_t maxId) {
	if (!_session || peerIdRaw == 0) {
		return;
	}
	auto *peer = _session->data().peerLoaded(
		PeerId(static_cast<uint64>(peerIdRaw)));
	auto *channel = peer ? peer->asChannel() : nullptr;
	if (!channel || !PeerInputValid(channel)) {
		QJsonObject out;
		out[u"peerId"_q] = QString::number(static_cast<qulonglong>(peerIdRaw));
		out[u"events"_q] = QJsonArray();
		PostJsonEvent("admin_log", ToUtf8Json(out));
		return;
	}

	using EvFlag = MTPDchannelAdminLogEventsFilter::Flag;
	auto evFlags = MTPDchannelAdminLogEventsFilter::Flags(0);
	if (filterMask & (1 << 0)) evFlags |= EvFlag::f_join;
	if (filterMask & (1 << 1)) evFlags |= EvFlag::f_leave;
	if (filterMask & (1 << 2)) evFlags |= EvFlag::f_invite;
	if (filterMask & (1 << 3)) evFlags |= EvFlag::f_ban;
	if (filterMask & (1 << 4)) evFlags |= EvFlag::f_unban;
	if (filterMask & (1 << 5)) evFlags |= EvFlag::f_kick;
	if (filterMask & (1 << 6)) evFlags |= EvFlag::f_unkick;
	if (filterMask & (1 << 7)) evFlags |= EvFlag::f_promote;
	if (filterMask & (1 << 8)) evFlags |= EvFlag::f_demote;
	if (filterMask & (1 << 9)) evFlags |= EvFlag::f_info;
	if (filterMask & (1 << 10)) evFlags |= EvFlag::f_settings;
	if (filterMask & (1 << 11)) evFlags |= EvFlag::f_pinned;
	if (filterMask & (1 << 12)) evFlags |= EvFlag::f_edit;
	if (filterMask & (1 << 13)) evFlags |= EvFlag::f_delete;
	if (filterMask & (1 << 14)) evFlags |= EvFlag::f_group_call;
	if (filterMask & (1 << 15)) evFlags |= EvFlag::f_invites;
	if (filterMask & (1 << 16)) evFlags |= EvFlag::f_send;
	if (filterMask & (1 << 17)) evFlags |= EvFlag::f_forums;
	if (filterMask & (1 << 18)) evFlags |= EvFlag::f_sub_extend;
	if (filterMask & (1 << 19)) evFlags |= EvFlag::f_edit_rank;

	auto flags = MTPchannels_GetAdminLog::Flags(0);
	if (filterMask != 0) {
		flags |= MTPchannels_GetAdminLog::Flag::f_events_filter;
	}

	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	_session->api().request(MTPchannels_GetAdminLog(
		MTP_flags(flags),
		channel->inputChannel(),
		MTP_string(QString::fromStdString(queryUtf8)),
		MTP_channelAdminLogEventsFilter(MTP_flags(evFlags)),
		MTP_vector<MTPInputUser>(),
		MTP_long(maxId),
		MTP_long(0),
		MTP_int(50)
	)).done([this, alive, capturedSession, channel, peerIdRaw](
			const MTPchannels_AdminLogResults &result) {
		if (!*alive || _session != capturedSession || !_session) return;
		const auto &res = result.c_channels_adminLogResults();
		_session->data().processUsers(res.vusers());
		_session->data().processChats(res.vchats());
		QJsonArray arr;
		for (const auto &ev : res.vevents().v) {
			const auto &d = ev.data();
			const auto actorId = d.vuser_id().v;
			auto *actor = _session->data().userLoaded(UserId(actorId));
			const auto [actionType, summary] = DescribeAdminLogAction(
				_session,
				channel,
				d.vaction());
			QJsonObject eo;
			eo[u"id"_q] = QString::number(d.vid().v);
			eo[u"date"_q] = static_cast<qint64>(d.vdate().v);
			eo[u"actorPeerId"_q] = QString::number(
				actor ? actor->id.value : peerFromUser(UserId(actorId)).value);
			eo[u"actorName"_q] = actor
				? actor->name()
				: QString::number(actorId);
			eo[u"actorInitials"_q] = actor
				? PeerInitials(actor->name())
				: u"?"_q;
			eo[u"actorColorIndex"_q] = actor
				? static_cast<int>(actor->colorIndex())
				: 0;
			eo[u"action"_q] = actionType;
			eo[u"summary"_q] = summary;
			arr.append(eo);
		}
		QJsonObject out;
		out[u"peerId"_q] = QString::number(static_cast<qulonglong>(peerIdRaw));
		out[u"events"_q] = arr;
		PostJsonEvent("admin_log", ToUtf8Json(out));
	}).fail([this, alive, capturedSession, peerIdRaw](const MTP::Error &e) {
		if (!*alive || _session != capturedSession || !_session) return;
		QJsonObject out;
		out[u"peerId"_q] = QString::number(static_cast<qulonglong>(peerIdRaw));
		out[u"events"_q] = QJsonArray();
		out[u"error"_q] = e.type();
		PostJsonEvent("admin_log", ToUtf8Json(out));
	}).send();
}

void CoreBridgeController::LoadJoinRequests(
		int64_t peerIdRaw,
		const std::string &linkUtf8,
		const std::string &queryUtf8) {
	if (!_session || peerIdRaw == 0) {
		return;
	}
	auto *peer = _session->data().peerLoaded(
		PeerId(static_cast<uint64>(peerIdRaw)));
	if (!peer || !PeerInputValid(peer)) {
		return;
	}
	const auto link = QString::fromStdString(linkUtf8);
	const auto query = QString::fromStdString(queryUtf8).trimmed();
	using Flag = MTPmessages_GetChatInviteImporters::Flag;
	MTPmessages_GetChatInviteImporters::Flags flags = Flag::f_requested;
	if (!link.isEmpty()) flags |= Flag::f_link;
	if (!query.isEmpty()) flags |= Flag::f_q;

	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	_session->api().request(MTPmessages_GetChatInviteImporters(
		MTP_flags(flags),
		peer->input(),
		MTP_string(link),
		MTP_string(query),
		MTP_int(0),
		MTP_inputUserEmpty(),
		MTP_int(100)
	)).done([this, alive, capturedSession, peerIdRaw](
			const MTPmessages_ChatInviteImporters &result) {
		if (!*alive || _session != capturedSession || !_session) return;
		result.match([&](const MTPDmessages_chatInviteImporters &data) {
			_session->data().processUsers(data.vusers());
			QJsonArray arr;
			for (const auto &item : data.vimporters().v) {
				const auto &imp = item.data();
				const auto uid = imp.vuser_id().v;
				auto *u = _session->data().userLoaded(UserId(uid));
				QJsonObject ro;
				ro[u"userId"_q] = QString::number(uid);
				ro[u"name"_q] = u ? u->name() : QString::number(uid);
				ro[u"username"_q] = u ? u->username() : QString();
				ro[u"bio"_q] = imp.vabout()
					? qs(*imp.vabout())
					: QString();
				ro[u"colorIndex"_q] = u ? static_cast<int>(u->colorIndex()) : 0;
				ro[u"initials"_q] = u ? PeerInitials(u->name()) : u"?"_q;
				ro[u"hasAvatar"_q] = u ? u->hasUserpic() : false;
				ro[u"date"_q] = static_cast<qint64>(imp.vdate().v);
				arr.append(ro);
			}
			QJsonObject out;
			out[u"peerId"_q] = QString::number(static_cast<qulonglong>(peerIdRaw));
			out[u"count"_q] = data.vcount().v;
			out[u"requests"_q] = arr;
			PostJsonEvent("join_requests", ToUtf8Json(out));
		});
	}).fail([this, alive, capturedSession, peerIdRaw](const MTP::Error &e) {
		if (!*alive || _session != capturedSession || !_session) return;
		QJsonObject out;
		out[u"peerId"_q] = QString::number(static_cast<qulonglong>(peerIdRaw));
		out[u"count"_q] = 0;
		out[u"requests"_q] = QJsonArray();
		out[u"error"_q] = e.type();
		PostJsonEvent("join_requests", ToUtf8Json(out));
	}).send();
}

void CoreBridgeController::ProcessJoinRequest(
		int64_t peerIdRaw,
		int64_t userIdRaw,
		const std::string &linkUtf8,
		bool approve,
		bool all) {
	if (!_session || peerIdRaw == 0) {
		return;
	}
	auto *peer = _session->data().peerLoaded(
		PeerId(static_cast<uint64>(peerIdRaw)));
	if (!peer || !PeerInputValid(peer)) {
		return;
	}
	const auto link = QString::fromStdString(linkUtf8);
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	const auto finish = [this, alive, capturedSession, peerIdRaw, linkUtf8](
			bool ok,
			const QString &err = {}) {
		if (!*alive || _session != capturedSession || !_session) return;
		QJsonObject out;
		out[u"ok"_q] = ok;
		out[u"action"_q] = u"process_join_request"_q;
		if (!err.isEmpty()) out[u"error"_q] = err;
		PostJsonEvent("wave4_action_result", ToUtf8Json(out));
		if (ok) {
			LoadJoinRequests(peerIdRaw, linkUtf8, {});
			LoadChatAdmin(peerIdRaw);
		}
	};

	if (all) {
		using Flag = MTPmessages_HideAllChatJoinRequests::Flag;
		MTPmessages_HideAllChatJoinRequests::Flags flags;
		if (approve) flags |= Flag::f_approved;
		if (!link.isEmpty()) flags |= Flag::f_link;
		_session->api().request(MTPmessages_HideAllChatJoinRequests(
			MTP_flags(flags),
			peer->input(),
			MTP_string(link)
		)).done([capturedSession, alive, this, finish](const MTPUpdates &r) {
			if (!*alive || _session != capturedSession || !_session) return;
			capturedSession->api().applyUpdates(r);
			finish(true);
		}).fail([finish](const MTP::Error &e) {
			finish(false, e.type());
		}).send();
		return;
	}

	auto *user = userIdRaw
		? _session->data().userLoaded(UserId(static_cast<uint64>(userIdRaw)))
		: nullptr;
	if (!user) {
		finish(false, u"USER_NOT_FOUND"_q);
		return;
	}
	_session->api().inviteLinks().processRequest(
		peer,
		link,
		user,
		approve,
		[finish] { finish(true); },
		[finish] { finish(false, u"REQUEST_FAILED"_q); });
}

void CoreBridgeController::LoadChannelStats(int64_t peerIdRaw) {
	if (!_session || peerIdRaw == 0) {
		return;
	}
	auto *peer = _session->data().peerLoaded(
		PeerId(static_cast<uint64>(peerIdRaw)));
	auto *channel = peer ? peer->asChannel() : nullptr;
	if (!channel) {
		QJsonObject out;
		out[u"peerId"_q] = QString::number(static_cast<qulonglong>(peerIdRaw));
		out[u"error"_q] = u"NOT_A_CHANNEL"_q;
		PostJsonEvent("channel_stats", ToUtf8Json(out));
		return;
	}
	_statsLifetime.destroy();
	_activeStats = std::make_unique<Api::Statistics>(channel);
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	_activeStats->request() | rpl::on_error_done(
		[this, alive, capturedSession, peerIdRaw](const QString &err) {
			if (!*alive || _session != capturedSession || !_session) return;
			QJsonObject out;
			out[u"peerId"_q] = QString::number(static_cast<qulonglong>(peerIdRaw));
			out[u"error"_q] = err;
			PostJsonEvent("channel_stats", ToUtf8Json(out));
		},
		[this, alive, capturedSession, peerIdRaw, channel] {
			if (!*alive
					|| _session != capturedSession
					|| !_session
					|| !_activeStats) {
				return;
			}
			QJsonObject out;
			out[u"peerId"_q] = QString::number(static_cast<qulonglong>(peerIdRaw));
			out[u"isMegagroup"_q] = channel->isMegagroup();
			QJsonArray graphs;
			const auto appendGraph = [&](
					const QString &id,
					const QString &title,
					const Data::StatisticalGraph &g) {
				if (g.chart.empty() && g.error.isEmpty()) {
					return;
				}
				graphs.append(SerializeStatGraph(g, id, title));
			};
			if (channel->isMegagroup()) {
				const auto &sg = _activeStats->supergroupStats();
				out[u"periodFrom"_q] = sg.startDate;
				out[u"periodTo"_q] = sg.endDate;
				out[u"followersCurrent"_q] = sg.memberCount.value;
				out[u"followersPrevious"_q] = sg.memberCount.previousValue;
				out[u"messagesCurrent"_q] = sg.messageCount.value;
				out[u"messagesPrevious"_q] = sg.messageCount.previousValue;
				out[u"viewersCurrent"_q] = sg.viewerCount.value;
				out[u"viewersPrevious"_q] = sg.viewerCount.previousValue;
				out[u"postersCurrent"_q] = sg.senderCount.value;
				out[u"postersPrevious"_q] = sg.senderCount.previousValue;
				appendGraph(u"memberCount"_q, u"Members"_q, sg.memberCountGraph);
				appendGraph(u"join"_q, u"Growth"_q, sg.joinGraph);
				appendGraph(
					u"joinBySource"_q,
					u"New Members by Source"_q,
					sg.joinBySourceGraph);
				appendGraph(u"language"_q, u"Languages"_q, sg.languageGraph);
				appendGraph(
					u"messageContent"_q,
					u"Messages"_q,
					sg.messageContentGraph);
				appendGraph(u"action"_q, u"Actions"_q, sg.actionGraph);
				appendGraph(u"day"_q, u"Top Hours"_q, sg.dayGraph);
				appendGraph(u"week"_q, u"Top Days of Week"_q, sg.weekGraph);
			} else {
				const auto &ch = _activeStats->channelStats();
				out[u"periodFrom"_q] = ch.startDate;
				out[u"periodTo"_q] = ch.endDate;
				out[u"enabledNotificationsPart"_q] =
					ch.enabledNotificationsPercentage;
				out[u"enabledNotificationsTotal"_q] = 0.0;
				out[u"followersCurrent"_q] = ch.memberCount.value;
				out[u"followersPrevious"_q] = ch.memberCount.previousValue;
				out[u"viewsPerPostCurrent"_q] = ch.meanViewCount.value;
				out[u"viewsPerPostPrevious"_q] = ch.meanViewCount.previousValue;
				out[u"sharesPerPostCurrent"_q] = ch.meanShareCount.value;
				out[u"sharesPerPostPrevious"_q] = ch.meanShareCount.previousValue;
				out[u"reactionsPerPostCurrent"_q] = ch.meanReactionCount.value;
				out[u"reactionsPerPostPrevious"_q] =
					ch.meanReactionCount.previousValue;
				appendGraph(u"memberCount"_q, u"Followers"_q, ch.memberCountGraph);
				appendGraph(u"join"_q, u"Growth"_q, ch.joinGraph);
				appendGraph(u"mute"_q, u"Notifications"_q, ch.muteGraph);
				appendGraph(
					u"viewCountByHour"_q,
					u"Views by Hour"_q,
					ch.viewCountByHourGraph);
				appendGraph(
					u"viewCountBySource"_q,
					u"Views by Source"_q,
					ch.viewCountBySourceGraph);
				appendGraph(
					u"joinBySource"_q,
					u"New Followers by Source"_q,
					ch.joinBySourceGraph);
				appendGraph(u"language"_q, u"Languages"_q, ch.languageGraph);
				appendGraph(
					u"messageInteraction"_q,
					u"Interactions"_q,
					ch.messageInteractionGraph);
				appendGraph(
					u"instantViewInteraction"_q,
					u"Instant View Interactions"_q,
					ch.instantViewInteractionGraph);
				appendGraph(
					u"reactionsByEmotion"_q,
					u"Reactions"_q,
					ch.reactionsByEmotionGraph);
				appendGraph(
					u"storyInteractions"_q,
					u"Story Interactions"_q,
					ch.storyInteractionsGraph);
				appendGraph(
					u"storyReactionsByEmotion"_q,
					u"Story Reactions"_q,
					ch.storyReactionsByEmotionGraph);
			}
			out[u"graphs"_q] = graphs;

			const auto &lists = _activeStats->lists();
			QJsonArray recentPosts;
			for (const auto &it : lists.recentMessageInteractions) {
				const bool isStory = (it.storyId != 0);
				qint64 postDate = 0;
				QString preview;
				if (!isStory && it.messageId) {
					if (const auto *item = _session->data().message(
							channel->id,
							it.messageId)) {
						postDate = static_cast<qint64>(item->date());
						preview = item->originalText().text.simplified().left(120);
						if (preview.isEmpty() && item->media()) {
							preview = u"[media]"_q;
						}
					}
				} else if (isStory) {
					if (const auto looked = _session->data().stories().lookup(
							FullStoryId{ channel->id, it.storyId })) {
						postDate = static_cast<qint64>((*looked)->date());
						preview = (*looked)->caption().text.simplified().left(120);
					}
				}
				QJsonObject ro;
				ro[u"msgId"_q] = isStory
					? static_cast<qint64>(it.storyId)
					: static_cast<qint64>(it.messageId.bare);
				ro[u"isStory"_q] = isStory;
				ro[u"views"_q] = it.viewsCount;
				ro[u"forwards"_q] = it.forwardsCount;
				ro[u"reactions"_q] = it.reactionsCount;
				ro[u"date"_q] = postDate;
				ro[u"preview"_q] = preview;
				recentPosts.append(ro);
			}
			out[u"recentPosts"_q] = recentPosts;
			QJsonArray topPosters;
			for (const auto &s : lists.topSenders) {
				auto *u = _session->data().userLoaded(s.userId);
				QJsonObject so;
				so[u"peerId"_q] = QString::number(
					u ? u->id.value : peerFromUser(s.userId).value);
				so[u"name"_q] = u ? u->name() : QString::number(s.userId.bare);
				so[u"initials"_q] = u ? PeerInitials(u->name()) : u"?"_q;
				so[u"colorIndex"_q] = u ? static_cast<int>(u->colorIndex()) : 0;
				so[u"messagesCount"_q] = s.sentMessageCount;
				so[u"avgChars"_q] = s.averageCharacterCount;
				topPosters.append(so);
			}
			out[u"topPosters"_q] = topPosters;
			PostJsonEvent("channel_stats", ToUtf8Json(out));
		},
		_statsLifetime);
}

} // namespace FlutterBridge::detail
