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

namespace FlutterBridge::detail {

namespace {

using R = ChatRestriction;
using A = ChatAdminRight;

struct GroupCallVideoEntry {
	rpl::lifetime lifetime;
	crl::time lastEmitMs = 0;
};

QByteArray gGroupCallEmojiHash;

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

int64_t EncodeAdminRights(ChatAdminRights flags) {
	int64_t mask = 0;
	if (flags & A::ChangeInfo) mask |= (1LL << 0);
	if (flags & A::PostMessages) mask |= (1LL << 1);
	if (flags & A::EditMessages) mask |= (1LL << 2);
	if (flags & A::DeleteMessages) mask |= (1LL << 3);
	if (flags & A::BanUsers) mask |= (1LL << 4);
	if (flags & A::InviteByLinkOrAdd) mask |= (1LL << 5);
	if (flags & A::PinMessages) mask |= (1LL << 6);
	if (flags & A::AddAdmins) mask |= (1LL << 7);
	if (flags & A::Anonymous) mask |= (1LL << 8);
	if (flags & A::ManageCall) mask |= (1LL << 9);
	if (flags & A::ManageTopics) mask |= (1LL << 10);
	if (flags & A::PostStories) mask |= (1LL << 11);
	if (flags & A::EditStories) mask |= (1LL << 12);
	if (flags & A::DeleteStories) mask |= (1LL << 13);
	if (flags & A::ManageRanks) mask |= (1LL << 14);
	if (flags & A::ProcessJoinRequests) mask |= (1LL << 15);
	if (flags & A::ManageDirect) mask |= (1LL << 16);
	if (flags & A::ManageLinkedPeers) mask |= (1LL << 17);
	if (flags & A::Other) mask |= (1LL << 18);
	if (flags & A::ManageWelcomeMessages) mask |= (1LL << 19);
	return mask;
}

ChatAdminRights DecodeAdminRights(int64_t mask) {
	ChatAdminRights flags;
	if (mask & (1LL << 0)) flags |= A::ChangeInfo;
	if (mask & (1LL << 1)) flags |= A::PostMessages;
	if (mask & (1LL << 2)) flags |= A::EditMessages;
	if (mask & (1LL << 3)) flags |= A::DeleteMessages;
	if (mask & (1LL << 4)) flags |= A::BanUsers;
	if (mask & (1LL << 5)) flags |= A::InviteByLinkOrAdd;
	if (mask & (1LL << 6)) flags |= A::PinMessages;
	if (mask & (1LL << 7)) flags |= A::AddAdmins;
	if (mask & (1LL << 8)) flags |= A::Anonymous;
	if (mask & (1LL << 9)) flags |= A::ManageCall;
	if (mask & (1LL << 10)) flags |= A::ManageTopics;
	if (mask & (1LL << 11)) flags |= A::PostStories;
	if (mask & (1LL << 12)) flags |= A::EditStories;
	if (mask & (1LL << 13)) flags |= A::DeleteStories;
	if (mask & (1LL << 14)) flags |= A::ManageRanks;
	if (mask & (1LL << 15)) flags |= A::ProcessJoinRequests;
	if (mask & (1LL << 16)) flags |= A::ManageDirect;
	if (mask & (1LL << 17)) flags |= A::ManageLinkedPeers;
	if (mask & (1LL << 18)) flags |= A::Other;
	if (mask & (1LL << 19)) flags |= A::ManageWelcomeMessages;
	return flags;
}

int64_t EncodeDefaultRestrictions(ChatRestrictions flags) {
	int64_t mask = 0;
	if (flags & R::SendOther) mask |= (1LL << 0);
	if (flags & R::SendPhotos) mask |= (1LL << 1);
	if (flags & R::SendVideos) mask |= (1LL << 2);
	if (flags & R::SendStickers) mask |= (1LL << 3);
	if (flags & R::SendGifs) mask |= (1LL << 4);
	if (flags & R::SendVoiceMessages) mask |= (1LL << 5);
	if (flags & R::SendVideoMessages) mask |= (1LL << 6);
	if (flags & R::SendFiles) mask |= (1LL << 7);
	if (flags & R::SendMusic) mask |= (1LL << 8);
	if (flags & R::SendPolls) mask |= (1LL << 9);
	if (flags & R::EmbedLinks) mask |= (1LL << 10);
	if (flags & R::AddParticipants) mask |= (1LL << 11);
	if (flags & R::PinMessages) mask |= (1LL << 12);
	if (flags & R::ChangeInfo) mask |= (1LL << 13);
	if (flags & R::CreateTopics) mask |= (1LL << 14);
	if (flags & R::SendGames) mask |= (1LL << 15);
	if (flags & R::SendInline) mask |= (1LL << 16);
	if (flags & R::SendReactions) mask |= (1LL << 17);
	if (flags & R::ViewMessages) mask |= (1LL << 18);
	return mask;
}

ChatRestrictions DecodeDefaultRestrictions(int64_t mask) {
	ChatRestrictions flags;
	if (mask & (1LL << 0)) flags |= R::SendOther;
	if (mask & (1LL << 1)) flags |= R::SendPhotos;
	if (mask & (1LL << 2)) flags |= R::SendVideos;
	if (mask & (1LL << 3)) flags |= R::SendStickers;
	if (mask & (1LL << 4)) flags |= R::SendGifs;
	if (mask & (1LL << 5)) flags |= R::SendVoiceMessages;
	if (mask & (1LL << 6)) flags |= R::SendVideoMessages;
	if (mask & (1LL << 7)) flags |= R::SendFiles;
	if (mask & (1LL << 8)) flags |= R::SendMusic;
	if (mask & (1LL << 9)) flags |= R::SendPolls;
	if (mask & (1LL << 10)) flags |= R::EmbedLinks;
	if (mask & (1LL << 11)) flags |= R::AddParticipants;
	if (mask & (1LL << 12)) flags |= R::PinMessages;
	if (mask & (1LL << 13)) flags |= R::ChangeInfo;
	if (mask & (1LL << 14)) flags |= R::CreateTopics;
	if (mask & (1LL << 15)) flags |= R::SendGames;
	if (mask & (1LL << 16)) flags |= R::SendInline;
	if (mask & (1LL << 17)) flags |= R::SendReactions;
	if (mask & (1LL << 18)) flags |= R::ViewMessages;
	return flags;
}

QString ParticipantRoleString(Api::ChatParticipant::Type t) {
	using T = Api::ChatParticipant::Type;
	switch (t) {
	case T::Creator: return u"creator"_q;
	case T::Admin: return u"admin"_q;
	case T::Restricted: return u"restricted"_q;
	case T::Banned: return u"banned"_q;
	case T::Left: return u"left"_q;
	default: return u"member"_q;
	}
}

QJsonObject SerializeInviteLink(const Api::InviteLink &link) {
	QJsonObject o;
	o[u"link"_q] = link.link;
	o[u"label"_q] = link.label;
	o[u"usage"_q] = link.usage;
	o[u"usageLimit"_q] = link.usageLimit;
	o[u"expireDate"_q] = static_cast<qint64>(link.expireDate);
	o[u"date"_q] = static_cast<qint64>(link.date);
	o[u"permanent"_q] = link.permanent;
	o[u"revoked"_q] = link.revoked;
	o[u"requestApproval"_q] = link.requestApproval;
	o[u"requested"_q] = link.requested;
	return o;
}

QString GroupMuteStateString(Calls::MuteState st) {
	using M = Calls::MuteState;
	switch (st) {
	case M::Active: return u"active"_q;
	case M::PushToTalk: return u"push_to_talk"_q;
	case M::ForceMuted: return u"force_muted"_q;
	case M::RaisedHand: return u"raised_hand"_q;
	default: return u"muted"_q;
	}
}

QString GroupCallStateString(Calls::GroupCall::State st) {
	using S = Calls::GroupCall::State;
	switch (st) {
	case S::Creating: return u"creating"_q;
	case S::Waiting: return u"waiting"_q;
	case S::Joining: return u"joining"_q;
	case S::Connecting: return u"connecting"_q;
	case S::Joined: return u"joined"_q;
	case S::HangingUp: return u"ending"_q;
	default: return u"ended"_q;
	}
}

QJsonArray SerializeDeviceArray(const std::vector<Webrtc::DeviceInfo> &list) {
	QJsonArray arr;
	for (const auto &d : list) {
		if (d.inactive) {
			continue;
		}
		QJsonObject o;
		o[u"id"_q] = d.id;
		o[u"name"_q] = d.name;
		arr.append(o);
	}
	return arr;
}

void DeleteTopicRecursive(
		Main::Session *session,
		std::shared_ptr<bool> alive,
		std::function<bool()> sessionAlive,
		not_null<PeerData*> peer,
		MsgId rootId,
		std::function<void(bool, const QString &)> done,
		int step = 0) {
	if (step >= 64) {
		done(false, u"TOPIC_DELETE_LIMIT"_q);
		return;
	}
	if (!PeerInputValid(peer)) {
		done(false, u"INVALID_PEER_INPUT"_q);
		return;
	}
	session->api().request(MTPmessages_DeleteTopicHistory(
		peer->input(),
		MTP_int(rootId.bare)
	)).done([=](const MTPmessages_AffectedHistory &result) {
		if (!*alive || !sessionAlive()) {
			return;
		}
		const auto offset = session->api().applyAffectedHistory(peer, result);
		if (offset > 0) {
			DeleteTopicRecursive(
				session,
				alive,
				sessionAlive,
				peer,
				rootId,
				done,
				step + 1);
		} else {
			if (const auto forum = peer->forum()) {
				forum->applyTopicDeleted(rootId);
			}
			done(true, {});
		}
	}).fail([=](const MTP::Error &error) {
		if (!*alive || !sessionAlive()) {
			return;
		}
		done(false, error.type());
	}).send();
}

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
// 4A. Forum Topic CRUD
// ---------------------------------------------------------------------------

void CoreBridgeController::CreateForumTopic(
		int64_t peerIdRaw,
		const std::string &titleUtf8,
		int32_t colorId,
		int64_t iconEmojiId) {
	if (!_session || peerIdRaw == 0) {
		return;
	}
	auto *peer = _session->data().peerLoaded(
		PeerId(static_cast<uint64>(peerIdRaw)));
	if (!peer || !peer->isForum() || !PeerInputValid(peer)) {
		return;
	}
	const auto title = QString::fromStdString(titleUtf8).trimmed();
	if (title.isEmpty()) {
		return;
	}
	using Flag = MTPmessages_CreateForumTopic::Flag;
	MTPmessages_CreateForumTopic::Flags flags = Flag::f_icon_color;
	if (iconEmojiId != 0) {
		flags |= Flag::f_icon_emoji_id;
	}
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	_session->api().request(MTPmessages_CreateForumTopic(
		MTP_flags(flags),
		peer->input(),
		MTP_string(title),
		MTP_int(colorId),
		MTP_long(iconEmojiId),
		MTP_long(base::RandomValue<uint64>()),
		MTPInputPeer()
	)).done([this, alive, capturedSession, peerIdRaw](const MTPUpdates &result) {
		if (!*alive || _session != capturedSession || !_session) return;
		_session->api().applyUpdates(result);
		LoadForumTopics(peerIdRaw);
		QJsonObject out;
		out[u"ok"_q] = true;
		out[u"action"_q] = u"create_topic"_q;
		PostJsonEvent("wave4_action_result", ToUtf8Json(out));
	}).fail([this, alive, capturedSession](const MTP::Error &error) {
		if (!*alive || _session != capturedSession || !_session) return;
		QJsonObject out;
		out[u"ok"_q] = false;
		out[u"action"_q] = u"create_topic"_q;
		out[u"error"_q] = error.type();
		PostJsonEvent("wave4_action_result", ToUtf8Json(out));
	}).send();
}

void CoreBridgeController::EditForumTopic(
		int64_t peerIdRaw,
		int64_t rootId,
		const std::string &jsonUtf8) {
	if (!_session || peerIdRaw == 0 || rootId <= 0) {
		return;
	}
	auto *peer = _session->data().peerLoaded(
		PeerId(static_cast<uint64>(peerIdRaw)));
	if (!peer || !peer->isForum()) {
		return;
	}
	const auto doc = QJsonDocument::fromJson(QByteArray::fromStdString(jsonUtf8));
	if (!doc.isObject()) {
		return;
	}
	const auto o = doc.object();
	const bool isGeneral = (MsgId(rootId) == Data::ForumTopic::kGeneralId);

	using Flag = MTPmessages_EditForumTopic::Flag;
	MTPmessages_EditForumTopic::Flags flags;
	QString title;
	int64 iconId = 0;
	bool closed = false;
	bool hidden = false;
	if (o.contains(u"title"_q)) {
		title = o.value(u"title"_q).toString().trimmed();
		if (!title.isEmpty()) {
			flags |= Flag::f_title;
		}
	}
	if (!isGeneral && o.contains(u"iconEmojiId"_q)) {
		iconId = o.value(u"iconEmojiId"_q).toString().toLongLong();
		flags |= Flag::f_icon_emoji_id;
	}
	if (o.contains(u"closed"_q)) {
		closed = o.value(u"closed"_q).toBool(false);
		flags |= Flag::f_closed;
	}
	if (isGeneral && o.contains(u"hidden"_q)) {
		hidden = o.value(u"hidden"_q).toBool(false);
		flags |= Flag::f_hidden;
	}
	if (flags == Flag(0) || !PeerInputValid(peer)) {
		return;
	}
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	_session->api().request(MTPmessages_EditForumTopic(
		MTP_flags(flags),
		peer->input(),
		MTP_int(rootId),
		(flags & Flag::f_title) ? MTP_string(title) : MTPstring(),
		(flags & Flag::f_icon_emoji_id) ? MTP_long(iconId) : MTPlong(),
		(flags & Flag::f_closed) ? MTP_bool(closed) : MTPBool(),
		(flags & Flag::f_hidden) ? MTP_bool(hidden) : MTPBool()
	)).done([this, alive, capturedSession, peerIdRaw](const MTPUpdates &result) {
		if (!*alive || _session != capturedSession || !_session) return;
		_session->api().applyUpdates(result);
		LoadForumTopics(peerIdRaw);
	}).fail([this, alive, capturedSession, peerIdRaw](const MTP::Error &error) {
		if (!*alive || _session != capturedSession || !_session) return;
		if (error.type() == u"TOPIC_NOT_MODIFIED"_q) {
			LoadForumTopics(peerIdRaw);
			return;
		}
		QJsonObject out;
		out[u"ok"_q] = false;
		out[u"action"_q] = u"edit_topic"_q;
		out[u"error"_q] = error.type();
		PostJsonEvent("wave4_action_result", ToUtf8Json(out));
	}).send();
}

void CoreBridgeController::PinForumTopic(
		int64_t peerIdRaw,
		int64_t rootId,
		bool pinned) {
	if (!_session || peerIdRaw == 0 || rootId <= 0) {
		return;
	}
	auto *peer = _session->data().peerLoaded(
		PeerId(static_cast<uint64>(peerIdRaw)));
	if (!peer || !peer->isForum() || !PeerInputValid(peer)) {
		return;
	}
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	_session->api().request(MTPmessages_UpdatePinnedForumTopic(
		peer->input(),
		MTP_int(rootId),
		MTP_bool(pinned)
	)).done([this, alive, capturedSession, peerIdRaw](const MTPUpdates &result) {
		if (!*alive || _session != capturedSession || !_session) return;
		_session->api().applyUpdates(result);
		LoadForumTopics(peerIdRaw);
	}).fail([this, alive, capturedSession](const MTP::Error &error) {
		if (!*alive || _session != capturedSession || !_session) return;
		QJsonObject out;
		out[u"ok"_q] = false;
		out[u"action"_q] = u"pin_topic"_q;
		out[u"error"_q] = error.type();
		PostJsonEvent("wave4_action_result", ToUtf8Json(out));
	}).send();
}

void CoreBridgeController::DeleteForumTopic(int64_t peerIdRaw, int64_t rootId) {
	if (!_session || peerIdRaw == 0 || rootId <= 0) {
		return;
	}
	auto *peer = _session->data().peerLoaded(
		PeerId(static_cast<uint64>(peerIdRaw)));
	if (!peer || !peer->isForum()) {
		return;
	}
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	DeleteTopicRecursive(
		capturedSession,
		alive,
		[this, capturedSession] { return _session == capturedSession && _session != nullptr; },
		peer,
		MsgId(rootId),
		[this, alive, capturedSession, peerIdRaw](bool ok, const QString &err) {
			if (!*alive || _session != capturedSession || !_session) return;
			LoadForumTopics(peerIdRaw);
			QJsonObject out;
			out[u"ok"_q] = ok;
			out[u"action"_q] = u"delete_topic"_q;
			if (!err.isEmpty()) out[u"error"_q] = err;
			PostJsonEvent("wave4_action_result", ToUtf8Json(out));
		});
}

// ---------------------------------------------------------------------------
// 4A. Group / Channel Management
// ---------------------------------------------------------------------------

void CoreBridgeController::LoadChatAdmin(int64_t peerIdRaw) {
	if (!_session || peerIdRaw == 0) {
		return;
	}
	auto *peer = _session->data().peerLoaded(
		PeerId(static_cast<uint64>(peerIdRaw)));
	if (!peer) {
		return;
	}
	auto *channel = peer->asChannel();
	auto *chat = peer->asChat();
	if (!channel && !chat) {
		return;
	}

	const auto peerId = peer->id;
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	const auto emitSnapshot = [this, alive, capturedSession, peerId] {
		if (!*alive || _session != capturedSession || !_session) {
			return;
		}
		auto *loadedPeer = _session->data().peerLoaded(peerId);
		if (!loadedPeer) {
			return;
		}
		auto *channel = loadedPeer->asChannel();
		auto *chat = loadedPeer->asChat();
		if (!channel && !chat) {
			return;
		}
		QJsonObject out;
		out[u"peerId"_q] = QString::number(loadedPeer->id.value);
		out[u"title"_q] = loadedPeer->name();
		out[u"about"_q] = loadedPeer->about();
		out[u"isChannel"_q] = (channel && !channel->isMegagroup());
		out[u"isMegagroup"_q] = (channel && channel->isMegagroup());
		out[u"isBasicGroup"_q] = (chat != nullptr);
		out[u"slowMode"_q] = channel ? channel->slowmodeSeconds() : 0;
		out[u"membersCount"_q] = channel
			? channel->membersCount()
			: (chat ? chat->count : 0);
		out[u"isCreator"_q] = channel
			? channel->amCreator()
			: (chat ? chat->amCreator() : false);
		out[u"canEditInfo"_q] = channel
			? channel->canEditInformation()
			: (chat ? chat->canEditInformation() : false);
		out[u"canManageAdmins"_q] = channel
			? channel->canAddAdmins()
			: (chat ? chat->amCreator() : false);
		out[u"canBanUsers"_q] = channel
			? channel->canBanMembers()
			: (chat ? chat->amCreator() : false);
		out[u"canDeleteMessages"_q] = channel
			? channel->canDeleteMessages()
			: (chat ? chat->canDeleteMessages() : false);
		out[u"canInvite"_q] = channel
			? channel->canAddMembers()
			: (chat ? chat->canAddMembers() : false);
		const auto defRights = channel
			? channel->defaultRestrictions()
			: (chat ? chat->defaultRestrictions() : ChatRestrictions());
		out[u"defaultRightsMask"_q] = static_cast<qint64>(
			EncodeDefaultRestrictions(defRights));

		QJsonArray linksArr;
		const auto &links = _session->api().inviteLinks().myLinks(loadedPeer);
		for (const auto &l : links.links) {
			linksArr.append(SerializeInviteLink(l));
		}
		out[u"inviteLinks"_q] = linksArr;
		out[u"username"_q] = channel ? channel->username() : QString();
		out[u"isForum"_q] = loadedPeer->isForum();
		out[u"canManageTopics"_q] = loadedPeer->canManageTopics();
		out[u"forumTabs"_q] = channel
			? (channel->isForum()
				&& ((channel->flags() & ChannelDataFlag::ForumTabs) != 0))
			: false;
		out[u"historyTtl"_q] = static_cast<int>(loadedPeer->messagesTTL());
		out[u"signatures"_q] = channel ? channel->addsSignature() : false;
		out[u"signatureProfiles"_q] = channel
			? channel->signatureProfiles()
			: false;
		out[u"antiSpam"_q] = channel ? channel->antiSpamMode() : false;
		out[u"participantsHidden"_q] = channel
			? ((channel->flags() & ChannelDataFlag::ParticipantsHidden) != 0)
			: false;
		out[u"chatHistoryHidden"_q] = (channel && channel->isMegagroup())
			? channel->hiddenPreHistory()
			: false;
		out[u"noforwards"_q] = !loadedPeer->allowsForwarding();
		auto *discussion = channel ? channel->discussionLink() : nullptr;
		out[u"discussionPeerId"_q] = discussion
			? QString::number(discussion->id.value)
			: QString();
		out[u"discussionTitle"_q] = discussion
			? discussion->name()
			: QString();
		out[u"pendingRequestsCount"_q] = channel
			? channel->pendingRequestsCount()
			: (chat ? chat->pendingRequestsCount() : 0);
		out[u"canGetStatistics"_q] = channel
			? ((channel->flags() & ChannelDataFlag::CanGetStatistics) != 0)
			: false;
		const auto &allowed = channel
			? channel->allowedReactions()
			: chat->allowedReactions();
		QString reactionsMode = u"none"_q;
		if (allowed.type == Data::AllowedReactionsType::All) {
			reactionsMode = u"all"_q;
		} else if (allowed.type == Data::AllowedReactionsType::Default) {
			reactionsMode = u"default"_q;
		} else if (!allowed.some.empty()) {
			reactionsMode = u"some"_q;
		}
		out[u"reactionsMode"_q] = reactionsMode;
		out[u"reactionsLimit"_q] = allowed.maxCount;
		out[u"paidReactionsEnabled"_q] = allowed.paidEnabled;
		QJsonArray rxArr;
		for (const auto &rid : allowed.some) {
			if (!rid.emoji().isEmpty()) {
				rxArr.append(rid.emoji());
			} else if (rid.custom()) {
				rxArr.append(u"custom:"_q + QString::number(rid.custom()));
			}
		}
		out[u"allowedReactionEmojis"_q] = rxArr;
		PostJsonEvent("chat_admin_state", ToUtf8Json(out));
	};

	emitSnapshot();
	if (channel ? channel->canAddMembers() : (chat && chat->canAddMembers())) {
		_inviteLinksLifetime.destroy();
		_session->api().inviteLinks().requestMyLinks(peer);
		_session->api().inviteLinks().updates(peer, _session->user()
		) | rpl::on_next([emitSnapshot](const Api::InviteLinks::Update &) {
			emitSnapshot();
		}, _inviteLinksLifetime);
	}
}

void CoreBridgeController::LoadChatParticipants(
		int64_t peerIdRaw,
		const std::string &filterUtf8,
		const std::string &queryUtf8) {
	if (!_session || peerIdRaw == 0) {
		return;
	}
	auto *peer = _session->data().peerLoaded(
		PeerId(static_cast<uint64>(peerIdRaw)));
	if (!peer) {
		return;
	}
	const auto filterStr = QString::fromStdString(filterUtf8);
	const auto queryStr = QString::fromStdString(queryUtf8).trimmed();
	if (auto *channel = peer->asChannel()) {
		if (!PeerInputValid(channel)) {
			return;
		}
		MTPChannelParticipantsFilter filter = MTP_channelParticipantsRecent();
		if (filterStr == u"admins"_q) {
			filter = MTP_channelParticipantsAdmins();
		} else if (filterStr == u"banned"_q) {
			filter = MTP_channelParticipantsKicked(MTP_string(queryStr));
		} else if (filterStr == u"restricted"_q) {
			filter = MTP_channelParticipantsBanned(MTP_string(queryStr));
		} else if (filterStr == u"bots"_q) {
			filter = MTP_channelParticipantsBots();
		} else if (!queryStr.isEmpty()) {
			filter = MTP_channelParticipantsSearch(MTP_string(queryStr));
		}
		const auto alive = _aliveToken;
		auto *capturedSession = _session;
		const auto channelPeerId = channel->id;
		_session->api().request(MTPchannels_GetParticipants(
			channel->inputChannel(),
			filter,
			MTP_int(0),
			MTP_int(100),
			MTP_long(0)
		)).done([this, alive, capturedSession, channelPeerId, peerIdRaw, filterStr](
				const MTPchannels_ChannelParticipants &result) {
			if (!*alive || _session != capturedSession || !_session) return;
			auto *loadedPeer = _session->data().peerLoaded(channelPeerId);
			auto *loadedChannel = loadedPeer ? loadedPeer->asChannel() : nullptr;
			if (!loadedChannel) return;
			QJsonArray arr;
			result.match([&](const MTPDchannels_channelParticipants &data) {
				const auto parsed = Api::ChatParticipants::Parse(loadedChannel, data);
				for (const auto &part : parsed.list) {
					auto *p = _session->data().peerLoaded(part.id());
					if (!p) continue;
					QJsonObject o;
					o[u"peerId"_q] = QString::number(p->id.value);
					o[u"name"_q] = p->name();
					o[u"username"_q] = p->username();
					o[u"role"_q] = ParticipantRoleString(part.type());
					o[u"rank"_q] = part.rank();
					o[u"canBeEdited"_q] = part.canBeEdited();
					o[u"adminRightsMask"_q] = static_cast<qint64>(
						EncodeAdminRights(part.rights().flags));
					o[u"restrictedRightsMask"_q] = static_cast<qint64>(
						EncodeDefaultRestrictions(part.restrictions().flags));
					o[u"restrictedUntil"_q] = static_cast<qint64>(
						part.restrictions().until);
					o[u"colorIndex"_q] = static_cast<int>(p->colorIndex());
					o[u"initials"_q] = PeerInitials(p->name());
					o[u"hasAvatar"_q] = p->hasUserpic();
					arr.append(o);
				}
			}, [](const auto &) {});
			QJsonObject out;
			out[u"peerId"_q] = QString::number(static_cast<qulonglong>(peerIdRaw));
			out[u"filter"_q] = filterStr;
			out[u"participants"_q] = arr;
			PostJsonEvent("chat_participants", ToUtf8Json(out));
		}).send();
	} else if (auto *chat = peer->asChat()) {
		QJsonArray arr;
		if (filterStr != u"restricted"_q && filterStr != u"banned"_q) {
			for (const auto &user : chat->participants) {
				const bool isCreator = (chat->creator == user->id);
				const bool isAdmin = chat->admins.contains(user);
				if (filterStr == u"admins"_q && !isCreator && !isAdmin) continue;
				if (filterStr == u"bots"_q && !user->isBot()) continue;
				if (!queryStr.isEmpty()
						&& !user->name().contains(queryStr, Qt::CaseInsensitive)
						&& !user->username().contains(queryStr, Qt::CaseInsensitive)) {
					continue;
				}
				QJsonObject o;
				o[u"peerId"_q] = QString::number(user->id.value);
				o[u"name"_q] = user->name();
				o[u"username"_q] = user->username();
				o[u"role"_q] = isCreator ? u"creator"_q : (isAdmin ? u"admin"_q : u"member"_q);
				o[u"rank"_q] = QString();
				o[u"canBeEdited"_q] = chat->amCreator() && !isCreator;
				o[u"colorIndex"_q] = static_cast<int>(user->colorIndex());
				o[u"initials"_q] = PeerInitials(user->name());
				o[u"hasAvatar"_q] = user->hasUserpic();
				arr.append(o);
			}
		}
		QJsonObject out;
		out[u"peerId"_q] = QString::number(static_cast<qulonglong>(peerIdRaw));
		out[u"filter"_q] = filterStr;
		out[u"participants"_q] = arr;
		PostJsonEvent("chat_participants", ToUtf8Json(out));
	}
}

void CoreBridgeController::UpdateChatAdmin(const std::string &jsonUtf8) {
	if (!_session) {
		return;
	}
	const auto doc = QJsonDocument::fromJson(QByteArray::fromStdString(jsonUtf8));
	if (!doc.isObject()) {
		return;
	}
	const auto o = doc.object();
	const auto action = o.value(u"action"_q).toString();
	const auto peerIdRaw = o.value(u"peerId"_q).toString().toULongLong();
	if (peerIdRaw == 0) {
		return;
	}
	auto *peer = _session->data().peerLoaded(PeerId(peerIdRaw));
	if (!peer || !PeerInputValid(peer)) {
		return;
	}
	auto *channel = peer->asChannel();
	auto *chat = peer->asChat();
	const auto alive = _aliveToken;
	auto *capturedSession = _session;

	const auto report = [this, alive, capturedSession, action, peerIdRaw](
			bool ok,
			const QString &err = {}) {
		if (!*alive || _session != capturedSession || !_session) return;
		QJsonObject out;
		out[u"ok"_q] = ok;
		out[u"action"_q] = action;
		if (!err.isEmpty()) out[u"error"_q] = err;
		PostJsonEvent("wave4_action_result", ToUtf8Json(out));
		if (ok) {
			LoadChatAdmin(static_cast<int64_t>(peerIdRaw));
		}
	};

	if (action == u"edit_title"_q) {
		const auto title = o.value(u"title"_q).toString().trimmed();
		if (title.isEmpty()) return;
		if (channel) {
			_session->api().request(MTPchannels_EditTitle(
				channel->inputChannel(),
				MTP_string(title)
			)).done([this, capturedSession, alive, report](const MTPUpdates &r) {
				if (!*alive || _session != capturedSession || !_session) return;
				capturedSession->api().applyUpdates(r);
				report(true);
			}).fail([report](const MTP::Error &e) {
				report(e.type() == u"CHAT_NOT_MODIFIED"_q, e.type());
			}).send();
		} else if (chat) {
			_session->api().request(MTPmessages_EditChatTitle(
				chat->inputChat(),
				MTP_string(title)
			)).done([this, capturedSession, alive, report](const MTPUpdates &r) {
				if (!*alive || _session != capturedSession || !_session) return;
				capturedSession->api().applyUpdates(r);
				report(true);
			}).fail([report](const MTP::Error &e) {
				report(e.type() == u"CHAT_NOT_MODIFIED"_q, e.type());
			}).send();
		}
	} else if (action == u"edit_about"_q) {
		const auto peerId = peer->id;
		const auto about = o.value(u"about"_q).toString();
		_session->api().request(MTPmessages_EditChatAbout(
			peer->input(),
			MTP_string(about)
		)).done([this, capturedSession, alive, peerId, about, report](const MTPBool &) {
			if (!*alive || _session != capturedSession || !_session) return;
			if (auto *p = _session->data().peerLoaded(peerId)) {
				p->setAbout(about);
			}
			report(true);
		}).fail([this, capturedSession, alive, peerId, about, report](const MTP::Error &e) {
			if (!*alive || _session != capturedSession || !_session) return;
			if (e.type() == u"CHAT_ABOUT_NOT_MODIFIED"_q) {
				if (auto *p = _session->data().peerLoaded(peerId)) {
					p->setAbout(about);
				}
				report(true);
			} else {
				report(false, e.type());
			}
		}).send();
	} else if (action == u"set_slow_mode"_q && channel) {
		const auto chPeerId = channel->id;
		const int seconds = o.value(u"seconds"_q).toInt(0);
		_session->api().request(MTPchannels_ToggleSlowMode(
			channel->inputChannel(),
			MTP_int(seconds)
		)).done([this, capturedSession, alive, chPeerId, seconds, report](const MTPUpdates &r) {
			if (!*alive || _session != capturedSession || !_session) return;
			capturedSession->api().applyUpdates(r);
			if (auto *p = _session->data().peerLoaded(chPeerId)) {
				if (auto *ch = p->asChannel()) {
					ch->setSlowmodeSeconds(seconds);
				}
			}
			report(true);
		}).fail([this, capturedSession, alive, chPeerId, seconds, report](const MTP::Error &e) {
			if (!*alive || _session != capturedSession || !_session) return;
			if (e.type() == u"CHAT_NOT_MODIFIED"_q) {
				if (auto *p = _session->data().peerLoaded(chPeerId)) {
					if (auto *ch = p->asChannel()) {
						ch->setSlowmodeSeconds(seconds);
					}
				}
				report(true);
			} else {
				report(false, e.type());
			}
		}).send();
	} else if (action == u"set_default_rights"_q) {
		const auto peerId = peer->id;
		const auto mask = static_cast<int64_t>(
			o.value(u"defaultRightsMask"_q).toDouble(0));
		const auto rights = DecodeDefaultRestrictions(mask);
		_session->api().request(MTPmessages_EditChatDefaultBannedRights(
			peer->input(),
			RestrictionsToMTP({ rights, 0 })
		)).done([this, capturedSession, alive, peerId, rights, report](const MTPUpdates &r) {
			if (!*alive || _session != capturedSession || !_session) return;
			capturedSession->api().applyUpdates(r);
			if (auto *p = _session->data().peerLoaded(peerId)) {
				if (auto *ch = p->asChannel()) ch->setDefaultRestrictions(rights);
				if (auto *c = p->asChat()) c->setDefaultRestrictions(rights);
			}
			report(true);
		}).fail([this, capturedSession, alive, peerId, rights, report](const MTP::Error &e) {
			if (!*alive || _session != capturedSession || !_session) return;
			if (e.type() == u"CHAT_NOT_MODIFIED"_q) {
				if (auto *p = _session->data().peerLoaded(peerId)) {
					if (auto *ch = p->asChannel()) ch->setDefaultRestrictions(rights);
					if (auto *c = p->asChat()) c->setDefaultRestrictions(rights);
				}
				report(true);
			} else {
				report(false, e.type());
			}
		}).send();
	} else if (action == u"ban_member"_q && channel) {
		const auto userIdRaw = o.value(u"userPeerId"_q).toString().toULongLong();
		auto *target = _session->data().peerLoaded(PeerId(userIdRaw));
		if (!target || !PeerInputValid(target)) {
			report(false, target ? u"INVALID_PEER_INPUT"_q : u"PEER_NOT_FOUND"_q);
			return;
		}
		const auto chPeerId = channel->id;
		const auto targetPeerId = target->id;
		const auto rights = ChannelData::KickedRestrictedRights(target);
		_session->api().request(MTPchannels_EditBanned(
			channel->inputChannel(),
			target->input(),
			RestrictionsToMTP(rights)
		)).done([this, alive, capturedSession, chPeerId, targetPeerId, rights, report](
				const MTPUpdates &r) {
			if (!*alive || _session != capturedSession || !_session) {
				return;
			}
			capturedSession->api().applyUpdates(r);
			if (auto *chPeer = _session->data().peerLoaded(chPeerId)) {
				if (auto *ch = chPeer->asChannel()) {
					if (auto *tPeer = _session->data().peerLoaded(targetPeerId)) {
						ch->applyEditBanned(tPeer, ChatRestrictionsInfo(), rights);
					}
					ch->updateFullForced();
				}
			}
			report(true);
		}).fail([report](const MTP::Error &e) {
			report(false, e.type());
		}).send();
	} else if (action == u"kick_member"_q) {
		auto targetIdStr = o.value(u"userPeerId"_q).toString();
		if (targetIdStr.isEmpty()) targetIdStr = o.value(u"targetPeerId"_q).toString();
		if (targetIdStr.isEmpty()) targetIdStr = o.value(u"userId"_q).toString();
		const auto userIdRaw = targetIdStr.toULongLong();
		auto *target = _session->data().peerLoaded(PeerId(userIdRaw));
		if (!target || !PeerInputValid(target)) {
			report(false, target ? u"INVALID_PEER_INPUT"_q : u"PEER_NOT_FOUND"_q);
			return;
		}
		if (channel) {
			const auto chPeerId = channel->id;
			const auto targetPeerId = target->id;
			const auto rights = ChannelData::KickedRestrictedRights(target);
			_session->api().request(MTPchannels_EditBanned(
				channel->inputChannel(),
				target->input(),
				RestrictionsToMTP(rights)
			)).done([this, alive, capturedSession, chPeerId, targetPeerId, rights, report](
					const MTPUpdates &r) {
				if (!*alive || _session != capturedSession || !_session) {
					return;
				}
				capturedSession->api().applyUpdates(r);
				auto *chPeer = _session->data().peerLoaded(chPeerId);
				auto *ch = chPeer ? chPeer->asChannel() : nullptr;
				auto *tPeer = _session->data().peerLoaded(targetPeerId);
				if (!ch || !tPeer) {
					report(true);
					return;
				}
				ch->applyEditBanned(tPeer, ChatRestrictionsInfo(), rights);
				_session->api().request(MTPchannels_EditBanned(
					ch->inputChannel(),
					tPeer->input(),
					MTP_chatBannedRights(MTP_flags(0), MTP_int(0))
				)).done([this, alive, capturedSession, chPeerId, report](
						const MTPUpdates &r2) {
					if (!*alive || _session != capturedSession || !_session) {
						return;
					}
					capturedSession->api().applyUpdates(r2);
					if (auto *p = _session->data().peerLoaded(chPeerId)) {
						if (auto *c = p->asChannel()) {
							c->updateFullForced();
						}
					}
					report(true);
				}).fail([this, alive, capturedSession, chPeerId, report](
						const MTP::Error &e2) {
					if (!*alive || _session != capturedSession || !_session) {
						return;
					}
					if (auto *p = _session->data().peerLoaded(chPeerId)) {
						if (auto *c = p->asChannel()) {
							c->updateFullForced();
						}
					}
					report(
						false,
						u"User was banned, but unban failed: "_q + e2.type());
				}).send();
			}).fail([report](const MTP::Error &e) {
				report(false, e.type());
			}).send();
		} else if (chat) {
			auto *user = target->asUser();
			if (!user) {
				report(false, u"INVALID_PEER_INPUT"_q);
				return;
			}
			_session->api().request(MTPmessages_DeleteChatUser(
				MTP_flags(0),
				chat->inputChat(),
				user->inputUser()
			)).done([this, alive, capturedSession, report](const MTPUpdates &r) {
				if (!*alive || _session != capturedSession || !_session) {
					return;
				}
				capturedSession->api().applyUpdates(r);
				report(true);
			}).fail([report](const MTP::Error &e) {
				report(false, e.type());
			}).send();
		}
	} else if (action == u"unban_member"_q && channel) {
		const auto userIdRaw = o.value(u"userPeerId"_q).toString().toULongLong();
		auto *target = _session->data().peerLoaded(PeerId(userIdRaw));
		if (!target || !PeerInputValid(target)) {
			report(false, target ? u"INVALID_PEER_INPUT"_q : u"PEER_NOT_FOUND"_q);
			return;
		}
		const auto chPeerId = channel->id;
		_session->api().request(MTPchannels_EditBanned(
			channel->inputChannel(),
			target->input(),
			MTP_chatBannedRights(MTP_flags(0), MTP_int(0))
		)).done([this, alive, capturedSession, chPeerId, report](const MTPUpdates &r) {
			if (!*alive || _session != capturedSession || !_session) {
				return;
			}
			capturedSession->api().applyUpdates(r);
			if (auto *p = _session->data().peerLoaded(chPeerId)) {
				if (auto *c = p->asChannel()) {
					c->updateFullForced();
				}
			}
			report(true);
		}).fail([report](const MTP::Error &e) {
			report(false, e.type());
		}).send();
	} else if (action == u"set_admin"_q) {
		const auto userIdRaw = o.value(u"userPeerId"_q).toString().toULongLong();
		const bool isAdmin = o.value(u"isAdmin"_q).toBool(true);
		const bool hasRightsMask = o.contains(u"rightsMask"_q);
		const auto rank = o.value(u"rank"_q).toString().trimmed();
		auto *target = _session->data().peerLoaded(PeerId(userIdRaw));
		auto *user = target ? target->asUser() : nullptr;
		if (!user) return;
		if (channel) {
			ChatAdminRights flags;
			if (hasRightsMask) {
				if (isAdmin) {
					flags = DecodeAdminRights(static_cast<int64_t>(
						o.value(u"rightsMask"_q).toDouble(0)));
				}
			} else if (isAdmin) {
				flags = A::ChangeInfo
					| A::DeleteMessages
					| A::BanUsers
					| A::InviteByLinkOrAdd
					| A::PinMessages
					| A::ManageCall;
				if (!channel->isMegagroup()) {
					flags |= A::PostMessages | A::EditMessages;
				} else if (channel->isForum()) {
					flags |= A::ManageTopics;
				}
			}
			if (!PeerInputValid(user)) {
				report(false, u"INVALID_PEER_INPUT"_q);
				return;
			}
			using Flag = MTPchannels_EditAdmin::Flag;
			const bool hasRank = !rank.isEmpty();
			const auto chPeerId = channel->id;
			const auto uPeerId = user->id;
			_session->api().request(MTPchannels_EditAdmin(
				MTP_flags(hasRank ? Flag::f_rank : Flag(0)),
				channel->inputChannel(),
				user->inputUser(),
				AdminRightsToMTP(ChatAdminRightsInfo(flags)),
				hasRank ? MTP_string(rank) : MTPstring()
			)).done([this, capturedSession, alive, chPeerId, uPeerId, flags, rank, report](const MTPUpdates &r) {
				if (!*alive || _session != capturedSession || !_session) return;
				capturedSession->api().applyUpdates(r);
				if (auto *p = _session->data().peerLoaded(chPeerId)) {
					if (auto *up = _session->data().peerLoaded(uPeerId)) {
						if (auto *ch = p->asChannel()) {
							if (auto *u = up->asUser()) {
								ch->applyEditAdmin(
									u,
									ChatAdminRightsInfo(),
									ChatAdminRightsInfo(flags),
									rank);
							}
						}
					}
				}
				report(true);
			}).fail([report](const MTP::Error &e) {
				report(false, e.type());
			}).send();
		} else if (chat) {
			if (!PeerInputValid(user)) {
				report(false, u"INVALID_PEER_INPUT"_q);
				return;
			}
			const auto chatPeerId = chat->id;
			const auto uPeerId = user->id;
			_session->api().request(MTPmessages_EditChatAdmin(
				chat->inputChat(),
				user->inputUser(),
				MTP_bool(isAdmin)
			)).done([this, capturedSession, alive, chatPeerId, uPeerId, isAdmin, report](const MTPBool &) {
				if (!*alive || _session != capturedSession || !_session) return;
				if (auto *p = _session->data().peerLoaded(chatPeerId)) {
					if (auto *up = _session->data().peerLoaded(uPeerId)) {
						if (auto *c = p->asChat()) {
							if (auto *u = up->asUser()) {
								c->applyEditAdmin(u, isAdmin);
							}
						}
					}
				}
				report(true);
			}).fail([report](const MTP::Error &e) {
				report(false, e.type());
			}).send();
		}
	} else if (action == u"restrict_member"_q && channel) {
		auto targetIdStr = o.value(u"userPeerId"_q).toString();
		if (targetIdStr.isEmpty()) targetIdStr = o.value(u"targetPeerId"_q).toString();
		if (targetIdStr.isEmpty()) targetIdStr = o.value(u"userId"_q).toString();
		const auto userIdRaw = targetIdStr.toULongLong();
		auto *target = userIdRaw
			? _session->data().peerLoaded(PeerId(userIdRaw))
			: nullptr;
		if (!target || !PeerInputValid(target)) {
			report(false, target ? u"INVALID_PEER_INPUT"_q : u"PEER_NOT_FOUND"_q);
			return;
		}
		const auto mask = static_cast<int64_t>(
			o.value(u"rightsMask"_q).toDouble(0));
		const auto untilDate = static_cast<TimeId>(
			o.value(u"untilDate"_q).toDouble(0));
		const auto rights = DecodeDefaultRestrictions(mask);
		ChatRestrictionsInfo oldRights;
		if (auto *u = target->asUser(); u && channel->mgInfo) {
			const auto it = channel->mgInfo->lastRestricted.find(u);
			if (it != channel->mgInfo->lastRestricted.cend()) {
				oldRights = it->second.rights;
			}
		}
		Api::ChatParticipants::Restrict(
			channel,
			target,
			oldRights,
			ChatRestrictionsInfo(rights, untilDate),
			[report] { report(true); },
			[report](const QString &err) { report(false, err); });
	} else if (action == u"create_invite"_q) {
		Api::CreateInviteLinkArgs args{
			.peer = peer,
			.done = [report](Api::InviteLink) { report(true); },
			.label = o.value(u"label"_q).toString().trimmed(),
			.expireDate = static_cast<TimeId>(
				o.value(u"expireDate"_q).toDouble(0)),
			.usageLimit = o.value(u"usageLimit"_q).toInt(0),
			.requestApproval = o.value(u"requestApproval"_q).toBool(false),
		};
		_session->api().inviteLinks().create(args);
	} else if (action == u"edit_invite"_q) {
		const auto link = o.value(u"link"_q).toString();
		if (link.isEmpty()) return;
		_session->api().inviteLinks().edit(
			peer,
			_session->user(),
			link,
			o.value(u"label"_q).toString().trimmed(),
			static_cast<TimeId>(o.value(u"expireDate"_q).toDouble(0)),
			o.value(u"usageLimit"_q).toInt(0),
			o.value(u"requestApproval"_q).toBool(false),
			[report](Api::InviteLink) { report(true); });
	} else if (action == u"destroy_revoked_invites"_q) {
		_session->api().inviteLinks().destroyAllRevoked(
			peer,
			_session->user(),
			[report] { report(true); });
	} else if (action == u"revoke_invite"_q) {
		const auto link = o.value(u"link"_q).toString();
		if (link.isEmpty()) return;
		_session->api().inviteLinks().revoke(
			peer,
			_session->user(),
			link,
			[report](Api::InviteLink) { report(true); });
	} else if (action == u"delete_invite"_q) {
		const auto link = o.value(u"link"_q).toString();
		if (link.isEmpty()) return;
		_session->api().inviteLinks().destroy(
			peer,
			_session->user(),
			link,
			[report] { report(true); });
	} else if (action == u"upload_photo"_q) {
		const auto path = o.value(u"path"_q).toString();
		QImage img(path);
		if (img.isNull()) {
			report(false, u"IMAGE_LOAD_FAILED"_q);
			return;
		}
		_session->api().peerPhoto().upload(
			peer,
			{ .image = std::move(img) },
			[this, alive, capturedSession, peerIdRaw, report] {
				if (!*alive || _session != capturedSession || !_session) return;
				_avatarViews.erase(peerIdRaw);
				RequestAvatar(static_cast<int64_t>(peerIdRaw), 128);
				report(true);
			});
	} else if (action == u"clear_photo"_q) {
		const auto onDone = [this, alive, capturedSession, peerIdRaw, report](
				const MTPUpdates &r) {
			if (!*alive || _session != capturedSession || !_session) return;
			capturedSession->api().applyUpdates(r);
			_avatarViews.erase(peerIdRaw);
			RequestAvatar(static_cast<int64_t>(peerIdRaw), 128);
			report(true);
		};
		const auto onFail = [report](const MTP::Error &e) {
			report(false, e.type());
		};
		if (chat) {
			_session->api().request(MTPmessages_EditChatPhoto(
				chat->inputChat(),
				MTP_inputChatPhotoEmpty()
			)).done(onDone).fail(onFail).send();
		} else if (channel) {
			_session->api().request(MTPchannels_EditPhoto(
				channel->inputChannel(),
				MTP_inputChatPhotoEmpty()
			)).done(onDone).fail(onFail).send();
		}
	} else if (action == u"update_username"_q && channel) {
		const auto username = o.value(u"username"_q).toString().trimmed();
		_session->api().request(MTPchannels_UpdateUsername(
			channel->inputChannel(),
			MTP_string(username)
		)).done([this, alive, capturedSession, channel, username, report](
				const MTPBool &) {
			if (!*alive || _session != capturedSession || !_session) return;
			channel->setName(
				TextUtilities::SingleLine(channel->name()),
				username);
			report(true);
		}).fail([report](const MTP::Error &e) {
			report(false, e.type());
		}).send();
	} else if (action == u"toggle_forum"_q && channel) {
		const bool enabled = o.value(u"enabled"_q).toBool(false);
		const bool tabs = o.value(u"tabs"_q).toBool(false);
		_session->api().request(MTPchannels_ToggleForum(
			channel->inputChannel(),
			MTP_bool(enabled),
			MTP_bool(enabled && tabs),
			MTP_bool(false)
		)).done([this, alive, capturedSession, report](const MTPUpdates &r) {
			if (!*alive || _session != capturedSession || !_session) return;
			capturedSession->api().applyUpdates(r);
			report(true);
		}).fail([report](const MTP::Error &e) {
			report(e.type() == u"CHAT_NOT_MODIFIED"_q, e.type());
		}).send();
	} else if (action == u"set_history_ttl"_q) {
		const int period = o.contains(u"period"_q)
			? o.value(u"period"_q).toInt(0)
			: (o.contains(u"ttlSeconds"_q)
				? o.value(u"ttlSeconds"_q).toInt(0)
				: o.value(u"seconds"_q).toInt(0));
		const auto peerId = peer->id;
		_session->api().request(MTPmessages_SetHistoryTTL(
			peer->input(),
			MTP_int(period)
		)).done([this, alive, capturedSession, peerId, period, report](
				const MTPUpdates &r) {
			if (!*alive || _session != capturedSession || !_session) return;
			capturedSession->api().applyUpdates(r);
			if (auto *p = _session->data().peerLoaded(peerId)) {
				p->setMessagesTTL(period);
			}
			report(true);
		}).fail([report](const MTP::Error &e) {
			report(e.type() == u"CHAT_NOT_MODIFIED"_q, e.type());
		}).send();
	} else if (action == u"set_available_reactions"_q) {
		const auto mode = o.value(u"mode"_q).toString(u"default"_q);
		const int limit = std::max(0, o.value(u"limit"_q).toInt(0));
		const bool paidEnabled = o.value(u"paidEnabled"_q).toBool(false);
		const bool editPaid = peer->isBroadcast();
		MTPChatReactions updated = MTP_chatReactionsNone();
		if (mode == u"all"_q) {
			updated = MTP_chatReactionsAll(
				MTP_flags(MTPDchatReactionsAll::Flag::f_allow_custom));
		} else if (mode == u"default"_q) {
			updated = MTP_chatReactionsAll(
				MTP_flags(MTPDchatReactionsAll::Flag(0)));
		} else if (mode == u"some"_q) {
			QVector<MTPReaction> ids;
			const auto arr = o.value(u"emojis"_q).toArray();
			for (const auto &v : arr) {
				const auto s = v.toString();
				if (s.startsWith(u"custom:"_q)) {
					const auto docId = s.mid(7).toULongLong();
					if (docId) {
						ids.push_back(Data::ReactionToMTP(
							Data::ReactionId{ DocumentId(docId) }));
					}
				} else if (!s.isEmpty()) {
					ids.push_back(Data::ReactionToMTP(Data::ReactionId{ s }));
				}
			}
			updated = ids.isEmpty()
				? MTP_chatReactionsNone()
				: MTP_chatReactionsSome(MTP_vector<MTPReaction>(ids));
		}
		using Flag = MTPmessages_SetChatAvailableReactions::Flag;
		const auto peerId = peer->id;
		_session->api().request(MTPmessages_SetChatAvailableReactions(
			MTP_flags(Flag()
				| (limit ? Flag::f_reactions_limit : Flag())
				| (editPaid ? Flag::f_paid_enabled : Flag())),
			peer->input(),
			updated,
			MTP_int(limit),
			MTP_bool(editPaid && paidEnabled)
		)).done([this, alive, capturedSession, peerId, updated, limit, editPaid, paidEnabled, report](
				const MTPUpdates &r) {
			if (!*alive || _session != capturedSession || !_session) return;
			capturedSession->api().applyUpdates(r);
			if (auto *p = _session->data().peerLoaded(peerId)) {
				auto parsed = Data::Parse(updated, limit, editPaid && paidEnabled);
				if (auto *c = p->asChat()) {
					c->setAllowedReactions(parsed);
				} else if (auto *ch = p->asChannel()) {
					ch->setAllowedReactions(parsed);
				}
			}
			LoadAvailableReactions(peerId.value);
			report(true);
		}).fail([report](const MTP::Error &e) {
			report(e.type() == u"CHAT_NOT_MODIFIED"_q, e.type());
		}).send();
	} else if (action == u"toggle_signatures"_q && channel) {
		const bool signatures = o.contains(u"signatures"_q)
			? o.value(u"signatures"_q).toBool(false)
			: o.value(u"enabled"_q).toBool(false);
		const bool profiles = o.contains(u"signatureProfiles"_q)
			? o.value(u"signatureProfiles"_q).toBool(false)
			: o.value(u"profiles"_q).toBool(false);
		using Flag = MTPchannels_ToggleSignatures::Flag;
		_session->api().request(MTPchannels_ToggleSignatures(
			MTP_flags(Flag()
				| (signatures ? Flag::f_signatures_enabled : Flag())
				| ((signatures && profiles) ? Flag::f_profiles_enabled : Flag())),
			channel->inputChannel()
		)).done([this, alive, capturedSession, report](const MTPUpdates &r) {
			if (!*alive || _session != capturedSession || !_session) return;
			capturedSession->api().applyUpdates(r);
			report(true);
		}).fail([report](const MTP::Error &e) {
			report(e.type() == u"CHAT_NOT_MODIFIED"_q, e.type());
		}).send();
	} else if (action == u"toggle_antispam"_q && channel) {
		const bool enabled = o.value(u"enabled"_q).toBool(false);
		_session->api().request(MTPchannels_ToggleAntiSpam(
			channel->inputChannel(),
			MTP_bool(enabled)
		)).done([this, alive, capturedSession, report](const MTPUpdates &r) {
			if (!*alive || _session != capturedSession || !_session) return;
			capturedSession->api().applyUpdates(r);
			report(true);
		}).fail([report](const MTP::Error &e) {
			report(e.type() == u"CHAT_NOT_MODIFIED"_q, e.type());
		}).send();
	} else if (action == u"toggle_participants_hidden"_q && channel) {
		const bool enabled = o.value(u"enabled"_q).toBool(false);
		_session->api().request(MTPchannels_ToggleParticipantsHidden(
			channel->inputChannel(),
			MTP_bool(enabled)
		)).done([this, alive, capturedSession, report](const MTPUpdates &r) {
			if (!*alive || _session != capturedSession || !_session) return;
			capturedSession->api().applyUpdates(r);
			report(true);
		}).fail([report](const MTP::Error &e) {
			report(e.type() == u"CHAT_NOT_MODIFIED"_q, e.type());
		}).send();
	} else if (action == u"set_discussion_group"_q && channel) {
		const auto groupStr = o.contains(u"groupPeerId"_q)
			? o.value(u"groupPeerId"_q).toString()
			: o.value(u"discussionPeerId"_q).toString();
		const auto groupPeerIdRaw = groupStr.toULongLong();
		auto *groupPeer = groupPeerIdRaw
			? _session->data().peerLoaded(PeerId(groupPeerIdRaw))
			: nullptr;
		auto *groupChannel = groupPeer ? groupPeer->asChannel() : nullptr;
		if (groupChannel && !PeerInputValid(groupChannel)) {
			report(false, u"INVALID_PEER_INPUT"_q);
			return;
		}
		const auto groupInput = groupChannel
			? groupChannel->inputChannel()
			: MTP_inputChannelEmpty();
		const auto targetPeerId = peer->id;
		const auto groupPeerId = groupChannel ? groupChannel->id : PeerId();
		_session->api().request(MTPchannels_SetDiscussionGroup(
			channel->isBroadcast() ? channel->inputChannel() : groupInput,
			channel->isBroadcast() ? groupInput : channel->inputChannel()
		)).done([this, alive, capturedSession, targetPeerId, groupPeerId, report](
				const MTPBool &) {
			if (!*alive || _session != capturedSession || !_session) return;
			auto *chPeer = _session->data().peerLoaded(targetPeerId);
			auto *ch = chPeer ? chPeer->asChannel() : nullptr;
			auto *grpPeer = groupPeerId
				? _session->data().peerLoaded(groupPeerId)
				: nullptr;
			auto *grpCh = grpPeer ? grpPeer->asChannel() : nullptr;
			if (ch) {
				ch->setDiscussionLink(grpCh);
			}
			report(true);
		}).fail([report](const MTP::Error &e) {
			report(false, e.type());
		}).send();
	} else if ((action == u"toggle_history_hidden"_q || action == u"set_history_hidden"_q)
			&& channel && channel->isMegagroup()) {
		const bool hidden = o.contains(u"hidden"_q)
			? o.value(u"hidden"_q).toBool(true)
			: o.value(u"enabled"_q).toBool(true);
		const auto chPeerId = channel->id;
		const auto applyFlag = [this, chPeerId, hidden] {
			if (auto *loaded = _session->data().peerLoaded(chPeerId)) {
				if (auto *ch = loaded->asChannel()) {
					const auto flags = ch->flags();
					const auto flag = ChannelDataFlag::PreHistoryHidden;
					ch->setFlags(hidden ? (flags | flag) : (flags & ~flag));
				}
			}
		};
		_session->api().request(MTPchannels_TogglePreHistoryHidden(
			channel->inputChannel(),
			MTP_bool(hidden)
		)).done([this, alive, capturedSession, applyFlag, report](
				const MTPUpdates &r) {
			if (!*alive || _session != capturedSession || !_session) return;
			capturedSession->api().applyUpdates(r);
			applyFlag();
			report(true);
		}).fail([this, alive, capturedSession, applyFlag, report](
				const MTP::Error &e) {
			if (!*alive || _session != capturedSession || !_session) return;
			if (e.type() == u"CHAT_NOT_MODIFIED"_q) {
				applyFlag();
				report(true);
			} else {
				report(false, e.type());
			}
		}).send();
	} else if (action == u"toggle_noforwards"_q || action == u"set_noforwards"_q) {
		const bool noforwards = o.contains(u"noforwards"_q)
			? o.value(u"noforwards"_q).toBool(false)
			: o.value(u"enabled"_q).toBool(false);
		using Flag = MTPmessages_ToggleNoForwards::Flag;
		_session->api().request(MTPmessages_ToggleNoForwards(
			MTP_flags(Flag()),
			peer->input(),
			MTP_bool(noforwards),
			MTPint()
		)).done([this, alive, capturedSession, report](const MTPUpdates &r) {
			if (!*alive || _session != capturedSession || !_session) return;
			capturedSession->api().applyUpdates(r);
			report(true);
		}).fail([report](const MTP::Error &e) {
			report(e.type() == u"CHAT_NOT_MODIFIED"_q, e.type());
		}).send();
	} else if (action == u"search_dialogs_for_linked"_q) {
		const auto query = o.value(u"query"_q).toString().trimmed();
		const auto selfPeerId = peer->id;
		_session->api().request(MTPchannels_GetGroupsForDiscussion(
		)).done([this, alive, capturedSession, selfPeerId, query](
				const MTPmessages_Chats &result) {
			if (!*alive || _session != capturedSession || !_session) return;
			const auto *chats = result.match([](const auto &data) {
				return &data.vchats().v;
			});
			QJsonArray arr;
			for (const auto &tlChat : *chats) {
				const auto g = _session->data().processChat(tlChat);
				if (g->id == selfPeerId) {
					continue;
				}
				if (!query.isEmpty()
						&& !g->name().contains(query, Qt::CaseInsensitive)
						&& !g->username().contains(query, Qt::CaseInsensitive)) {
					continue;
				}
				const auto *ch = g->asChannel();
				const auto *c = g->asChat();
				QJsonObject go;
				go[u"peerId"_q] = QString::number(g->id.value);
				go[u"title"_q] = g->name();
				go[u"username"_q] = g->username();
				go[u"peerKind"_q] = PeerKindString(g);
				go[u"isMegagroup"_q] = g->isMegagroup();
				go[u"isForum"_q] = g->isForum();
				go[u"membersCount"_q] = ch
					? ch->membersCount()
					: (c ? c->count : 0);
				go[u"colorIndex"_q] = static_cast<int>(g->colorIndex());
				go[u"initials"_q] = PeerInitials(g->name());
				go[u"hasAvatar"_q] = g->hasUserpic();
				if (g->hasUserpic()
						&& !_avatarViews.contains(g->id.value)
						&& !_pendingAvatars.contains(g->id.value)) {
					RequestAvatar(static_cast<int64_t>(g->id.value), 88);
				}
				arr.append(go);
			}
			QJsonObject out;
			out[u"peerId"_q] = QString::number(selfPeerId.value);
			out[u"query"_q] = query;
			out[u"groups"_q] = arr;
			PostJsonEvent("linked_dialog_candidates", ToUtf8Json(out));
		}).fail([this, alive, capturedSession, selfPeerId, query](const MTP::Error &e) {
			if (!*alive || _session != capturedSession || !_session) return;
			QJsonObject out;
			out[u"peerId"_q] = QString::number(selfPeerId.value);
			out[u"query"_q] = query;
			out[u"groups"_q] = QJsonArray();
			out[u"error"_q] = e.type();
			PostJsonEvent("linked_dialog_candidates", ToUtf8Json(out));
		}).send();
	} else if (action == u"add_members_by_ids"_q) {
		std::vector<UserData*> users;
		std::unordered_set<uint64_t> seenIds;
		const auto addRawId = [&](uint64_t rawId) {
			if (rawId == 0 || !seenIds.insert(rawId).second) {
				return;
			}
			PeerData *target = _session->data().peerLoaded(PeerId(rawId));
			if (!target && rawId <= PeerId::kChatTypeMask) {
				target = _session->data().userLoaded(UserId(rawId));
			}
			if (auto *u = target ? target->asUser() : nullptr) {
				users.push_back(u);
			}
		};
		const auto parseArrayKey = [&](const QString &key) {
			for (const auto &v : o.value(key).toArray()) {
				if (v.isString()) {
					addRawId(v.toString().trimmed().toULongLong());
				} else if (v.isDouble()) {
					addRawId(static_cast<uint64_t>(v.toDouble()));
				}
			}
		};
		parseArrayKey(u"userIds"_q);
		parseArrayKey(u"memberIds"_q);
		parseArrayKey(u"userPeerIds"_q);
		parseArrayKey(u"ids"_q);
		if (o.contains(u"userIdsCsv"_q)) {
			for (const auto &part : o.value(u"userIdsCsv"_q).toString().split(
					QLatin1Char(','),
					Qt::SkipEmptyParts)) {
				addRawId(part.trimmed().toULongLong());
			}
		}
		if (o.contains(u"userPeerId"_q)) {
			const auto v = o.value(u"userPeerId"_q);
			addRawId(v.isString()
				? v.toString().trimmed().toULongLong()
				: static_cast<uint64_t>(v.toDouble()));
		}
		users.erase(
			std::remove_if(users.begin(), users.end(), [](UserData *u) {
				return !PeerInputValid(u);
			}),
			users.end());
		if (users.empty()) {
			report(false, u"NO_VALID_USERS"_q);
			return;
		}
		if (channel) {
			QVector<MTPInputUser> inputs;
			inputs.reserve(std::min<int>(static_cast<int>(users.size()), 100));
			for (auto *u : users) {
				if (!channel->isMegagroup() && u->isBot()) {
					continue;
				}
				inputs.push_back(u->inputUser());
				if (inputs.size() >= 100) {
					break;
				}
			}
			if (inputs.isEmpty()) {
				report(false, u"USER_BOT"_q);
				return;
			}
			const auto chPeerId = channel->id;
			_session->api().request(MTPchannels_InviteToChannel(
				channel->inputChannel(),
				MTP_vector<MTPInputUser>(inputs)
			)).done([this, alive, capturedSession, chPeerId, report](
					const MTPmessages_InvitedUsers &result) {
				if (!*alive || _session != capturedSession || !_session) return;
				capturedSession->api().applyUpdates(result.data().vupdates());
				if (auto *p = _session->data().peerLoaded(chPeerId)) {
					if (auto *ch = p->asChannel()) {
						ch->updateFullForced();
					}
				}
				report(true);
			}).fail([report](const MTP::Error &e) {
				report(false, e.type());
			}).send();
		} else if (chat) {
			const int fwdLimit = std::clamp(
				o.value(u"fwdLimit"_q).toInt(
					o.value(u"forwardLimit"_q).toInt(100)),
				0,
				100);
			auto remaining = std::make_shared<int>(static_cast<int>(users.size()));
			auto succeeded = std::make_shared<int>(0);
			auto lastErr = std::make_shared<QString>();
			for (auto *u : users) {
				_session->api().request(MTPmessages_AddChatUser(
					chat->inputChat(),
					u->inputUser(),
					MTP_int(fwdLimit)
				)).done([this, alive, capturedSession, remaining, succeeded, lastErr, report](
						const MTPmessages_InvitedUsers &result) {
					if (!*alive || _session != capturedSession || !_session) return;
					capturedSession->api().applyUpdates(result.data().vupdates());
					(*succeeded)++;
					if (--(*remaining) <= 0) {
						report(*succeeded > 0, *succeeded > 0 ? QString() : *lastErr);
					}
				}).fail([this, alive, capturedSession, remaining, succeeded, lastErr, report](
						const MTP::Error &e) {
					if (!*alive || _session != capturedSession || !_session) return;
					*lastErr = e.type();
					if (--(*remaining) <= 0) {
						report(*succeeded > 0, *succeeded > 0 ? QString() : *lastErr);
					}
				}).send();
			}
		}
	}
}

// ---------------------------------------------------------------------------
// 4B. Polls / Quizzes
// ---------------------------------------------------------------------------

void CoreBridgeController::CreatePoll(const std::string &jsonUtf8) {
	if (!_session) {
		return;
	}
	const auto doc = QJsonDocument::fromJson(QByteArray::fromStdString(jsonUtf8));
	if (!doc.isObject()) {
		return;
	}
	const auto o = doc.object();
	const auto peerIdRaw = o.value(u"peerId"_q).toString().toULongLong();
	const auto topicRootId = o.value(u"topicRootId"_q).toString().toLongLong();
	const auto question = o.value(u"question"_q).toString().trimmed();
	const auto answersArr = o.value(u"answers"_q).toArray();
	if (peerIdRaw == 0 || question.isEmpty() || answersArr.size() < 2) {
		return;
	}
	auto *peer = _session->data().peerLoaded(PeerId(peerIdRaw));
	if (!peer) {
		return;
	}
	auto history = _session->data().history(peer);
	PollData data(&_session->data(), 0);
	data.question = { question, EntitiesInText() };
	PollData::Flags flags;
	if (o.value(u"publicVotes"_q).toBool(false)) flags |= PollData::Flag::PublicVotes;
	if (o.value(u"multipleChoice"_q).toBool(false)) flags |= PollData::Flag::MultiChoice;
	if (o.value(u"quiz"_q).toBool(false)) flags |= PollData::Flag::Quiz;
	if (o.value(u"shuffle"_q).toBool(false)) flags |= PollData::Flag::ShuffleAnswers;
	data.setFlags(flags);
	data.solution = { o.value(u"solution"_q).toString().trimmed(), EntitiesInText() };
	data.closePeriod = o.value(u"closePeriod"_q).toInt(0);

	for (const auto &v : answersArr) {
		const auto ao = v.toObject();
		const auto txt = ao.value(u"text"_q).toString().trimmed();
		if (txt.isEmpty()) continue;
		PollAnswer ans;
		ans.text = { txt, EntitiesInText() };
		ans.correct = ao.value(u"correct"_q).toBool(false);
		data.answers.push_back(std::move(ans));
	}
	if (data.answers.size() < 2) {
		return;
	}

	Api::SendAction action(history);
	if (topicRootId > 0) {
		action.replyTo.messageId = FullMsgId(peer->id, MsgId(topicRootId));
		action.replyTo.topicRootId = MsgId(topicRootId);
	}
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	// Api::Polls::create invokes done/fail unconditionally without null checks.
	_session->api().polls().create(
		data,
		TextWithEntities(),
		action,
		[this, alive, capturedSession] {
			if (!*alive || _session != capturedSession || !_session) return;
			QJsonObject out;
			out[u"ok"_q] = true;
			out[u"action"_q] = u"create_poll"_q;
			PostJsonEvent("wave4_action_result", ToUtf8Json(out));
		},
		[this, alive, capturedSession](bool) {
			if (!*alive || _session != capturedSession || !_session) return;
			QJsonObject out;
			out[u"ok"_q] = false;
			out[u"action"_q] = u"create_poll"_q;
			out[u"error"_q] = u"Failed to create poll"_q;
			PostJsonEvent("wave4_action_result", ToUtf8Json(out));
		});
}

void CoreBridgeController::VotePoll(
		int64_t peerIdRaw,
		int64_t msgId,
		const std::string &optionsJsonUtf8) {
	if (!_session || peerIdRaw == 0 || msgId <= 0) {
		return;
	}
	const auto doc = QJsonDocument::fromJson(
		QByteArray::fromStdString(optionsJsonUtf8));
	std::vector<QByteArray> options;
	if (doc.isArray()) {
		for (const auto &v : doc.array()) {
			options.push_back(QByteArray::fromHex(v.toString().toLatin1()));
		}
	}
	_session->api().polls().sendVotes(
		FullMsgId(PeerId(static_cast<uint64>(peerIdRaw)), MsgId(msgId)),
		options);
}

void CoreBridgeController::ClosePoll(int64_t peerIdRaw, int64_t msgId) {
	if (!_session || peerIdRaw == 0 || msgId <= 0) {
		return;
	}
	if (auto *item = _session->data().message(
			FullMsgId(PeerId(static_cast<uint64>(peerIdRaw)), MsgId(msgId)))) {
		_session->api().polls().close(item);
	}
}

void CoreBridgeController::ReloadPoll(int64_t peerIdRaw, int64_t msgId) {
	if (!_session || peerIdRaw == 0 || msgId <= 0) {
		return;
	}
	if (auto *item = _session->data().message(
			FullMsgId(PeerId(static_cast<uint64>(peerIdRaw)), MsgId(msgId)))) {
		_session->api().polls().reloadResults(item);
	}
}

// ---------------------------------------------------------------------------
// 4B. Scheduled Messages & Cloud Drafts
// ---------------------------------------------------------------------------

void CoreBridgeController::LoadScheduled(int64_t peerIdRaw) {
	if (!_session || peerIdRaw == 0) {
		return;
	}
	const auto peerId = PeerId(static_cast<uint64>(peerIdRaw));
	auto *peer = _session->data().peerLoaded(peerId);
	if (!peer) {
		return;
	}
	auto history = _session->data().history(peer);
	if (_scheduledPeerId != peerId) {
		_scheduledLifetime.destroy();
		_scheduledPeerId = peerId;
		_session->scheduledMessages().updates(history) | rpl::on_next([this, peerId] {
			EmitScheduled(peerId);
		}, _scheduledLifetime);
	}
	EmitScheduled(peerId);
}

void CoreBridgeController::EmitScheduled(PeerId peerId) {
	if (!_session || !peerId) {
		return;
	}
	auto *peer = _session->data().peerLoaded(peerId);
	if (!peer) {
		return;
	}
	auto history = _session->data().history(peer);
	const auto slice = _session->scheduledMessages().list(history);
	QJsonArray arr;
	for (const auto &fullId : slice.ids) {
		auto *item = _session->scheduledMessages().lookupItem(fullId);
		if (!item) {
			continue;
		}
		const auto remoteId = (item->isSending() || item->hasFailed())
			? MsgId(0)
			: _session->scheduledMessages().lookupId(item);
		QJsonObject o;
		o[u"localMsgId"_q] = QString::number(item->id.bare);
		o[u"remoteMsgId"_q] = QString::number(remoteId.bare);
		o[u"date"_q] = static_cast<qint64>(item->date());
		o[u"text"_q] = item->originalText().text;
		o[u"hasMedia"_q] = (item->media() != nullptr);
		arr.append(o);
	}
	QJsonObject out;
	out[u"peerId"_q] = QString::number(peerId.value);
	out[u"messages"_q] = arr;
	PostJsonEvent("scheduled_messages", ToUtf8Json(out));
}

void CoreBridgeController::SendScheduledNow(
		int64_t peerIdRaw,
		int64_t remoteMsgId) {
	if (!_session || peerIdRaw == 0 || remoteMsgId <= 0) {
		return;
	}
	auto *peer = _session->data().peerLoaded(
		PeerId(static_cast<uint64>(peerIdRaw)));
	if (!peer || !PeerInputValid(peer)) {
		return;
	}
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	_session->api().request(MTPmessages_SendScheduledMessages(
		peer->input(),
		MTP_vector<MTPint>(1, MTP_int(remoteMsgId))
	)).done([this, alive, capturedSession, peer](const MTPUpdates &r) {
		if (!*alive || _session != capturedSession || !_session) return;
		capturedSession->api().applyUpdates(r);
		EmitScheduled(peer->id);
	}).send();
}

void CoreBridgeController::DeleteScheduled(
		int64_t peerIdRaw,
		int64_t remoteMsgId) {
	if (!_session || peerIdRaw == 0 || remoteMsgId <= 0) {
		return;
	}
	auto *peer = _session->data().peerLoaded(
		PeerId(static_cast<uint64>(peerIdRaw)));
	if (!peer || !PeerInputValid(peer)) {
		return;
	}
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	_session->api().request(MTPmessages_DeleteScheduledMessages(
		peer->input(),
		MTP_vector<MTPint>(1, MTP_int(remoteMsgId))
	)).done([this, alive, capturedSession, peer](const MTPUpdates &r) {
		if (!*alive || _session != capturedSession || !_session) return;
		capturedSession->api().applyUpdates(r);
		EmitScheduled(peer->id);
	}).send();
}

void CoreBridgeController::SendScheduledText(
		int64_t peerIdRaw,
		const std::string &textUtf8,
		int64_t scheduleDate,
		int64_t replyToMsgId) {
	if (!_session || peerIdRaw == 0) {
		return;
	}
	auto *peer = _session->data().peerLoaded(
		PeerId(static_cast<uint64>(peerIdRaw)));
	if (!peer) {
		return;
	}
	const auto rawText = QString::fromStdString(textUtf8);
	// replyToMsgId == -1 marks a JSON edit/reschedule envelope over the existing C-ABI export.
	if (replyToMsgId == -1 && rawText.startsWith(u'{')) {
		const auto doc = QJsonDocument::fromJson(rawText.toUtf8());
		if (!doc.isObject()) {
			return;
		}
		const auto obj = doc.object();
		const auto op = obj.value(u"__scheduledOp"_q).toString();
		const auto emitError = [](const QString &action, const QString &error) {
			QJsonObject res;
			res[u"ok"_q] = false;
			res[u"action"_q] = action;
			res[u"error"_q] = error;
			PostJsonEvent("wave4_action_result", ToUtf8Json(res));
		};
		const auto parseId = [](const QJsonObject &o, QStringView key) -> int64_t {
			const auto v = o.value(key);
			return v.isString()
				? v.toString().toLongLong()
				: static_cast<int64_t>(v.toInteger(0));
		};
		auto &scheduled = _session->scheduledMessages();
		const auto localIdRaw = parseId(obj, u"localMsgId"_q);
		const auto remoteIdRaw = parseId(obj, u"remoteMsgId"_q);
		HistoryItem *item = (localIdRaw > 0)
			? scheduled.lookupItem(FullMsgId(peer->id, MsgId(localIdRaw)))
			: nullptr;
		if (!item && remoteIdRaw > 0 && IsServerMsgId(MsgId(remoteIdRaw))) {
			item = scheduled.lookupItem(
				FullMsgId(peer->id, scheduled.localMessageId(MsgId(remoteIdRaw))));
		}
		if (!item || !item->isScheduled() || item->isSending() || item->hasFailed()) {
			emitError(
				(op == u"reschedule"_q) ? u"scheduled_reschedule"_q : u"scheduled_edit"_q,
				u"Scheduled message not found"_q);
			return;
		}
		Api::SendOptions options;
		options.scheduleRepeatPeriod = item->scheduleRepeatPeriod();
		options.invertCaption = item->invertMedia();
		if (op == u"reschedule"_q) {
			const auto nextDate = obj.contains(u"scheduleDate"_q)
				? parseId(obj, u"scheduleDate"_q)
				: scheduleDate;
			if (nextDate <= 0) {
				emitError(u"scheduled_reschedule"_q, u"Invalid schedule date"_q);
				return;
			}
			options.scheduled = static_cast<TimeId>(nextDate);
			Api::RescheduleMessage(item, options);
			return;
		}
		if (op == u"edit"_q) {
			const bool hasMedia = (item->media() != nullptr);
			if (hasMedia && !item->media()->allowsEditCaption()) {
				emitError(
					u"scheduled_edit"_q,
					u"Editing caption is not supported for this media type"_q);
				return;
			}
			const auto nextText = obj.value(u"text"_q).toString();
			if (!hasMedia && nextText.trimmed().isEmpty()) {
				emitError(u"scheduled_edit"_q, u"Message text cannot be empty"_q);
				return;
			}
			options.scheduled = item->date();
			TextWithEntities prepared{ nextText };
			TextUtilities::ParseEntities(
				prepared,
				TextParseLinks
					| TextParseMentions
					| TextParseHashtags
					| TextParseBotCommands
					| TextParseMultiline);
			const auto alive = _aliveToken;
			auto *capturedSession = _session;
			const auto peerId = peer->id;
			const auto onDone = [this, alive, capturedSession, peerId] {
				DispatchOnQtMain([this, alive, capturedSession, peerId] {
					if (*alive && _session == capturedSession && _session) {
						EmitScheduled(peerId);
					}
				});
			};
			const auto onFail = [emitError](const QString &error) {
				emitError(u"scheduled_edit"_q, error);
			};
			if (hasMedia) {
				Api::EditCaption(item, prepared, options, onDone, onFail);
			} else {
				Api::EditTextMessage(
					item,
					prepared,
					Data::WebPageDraft::FromItem(item),
					options,
					[onDone](mtpRequestId) { onDone(); },
					[onFail](const QString &error, mtpRequestId) { onFail(error); },
					false);
			}
			return;
		}
		return;
	}
	const auto text = rawText.trimmed();
	if (text.isEmpty() || scheduleDate <= 0) {
		return;
	}
	auto history = _session->data().history(peer);
	Api::SendAction action(history);
	action.options.scheduled = static_cast<TimeId>(scheduleDate);
	if (replyToMsgId > 0) {
		action.replyTo.messageId = FullMsgId(peer->id, MsgId(replyToMsgId));
	}
	if (peer->id == _activePeerId && _activeTopicRootId > 0 && peer->isForum()) {
		action.replyTo.topicRootId = _activeTopicRootId;
		if (!action.replyTo.messageId) {
			action.replyTo.messageId = FullMsgId(peer->id, _activeTopicRootId);
		}
	}
	Api::MessageToSend msg(action);
	msg.textWithTags = { text, TextWithTags::Tags() };
	_session->api().sendMessage(std::move(msg));
	LoadScheduled(peerIdRaw);
}

void CoreBridgeController::SaveDraft(
		int64_t peerIdRaw,
		const std::string &textUtf8,
		int64_t replyToMsgId,
		int64_t topicRootId) {
	if (!_session || peerIdRaw == 0) {
		return;
	}
	auto *peer = _session->data().peerLoaded(
		PeerId(static_cast<uint64>(peerIdRaw)));
	if (!peer) {
		return;
	}
	auto history = _session->data().history(peer);
	const auto rootId = MsgId(topicRootId > 0 ? topicRootId : 0);
	Data::Thread *thread = history;
	if (rootId > 0 && peer->isForum()) {
		if (auto *topic = peer->forumTopicFor(rootId)) {
			thread = topic;
		}
	}
	const auto text = QString::fromStdString(textUtf8);
	if (text.trimmed().isEmpty() && replyToMsgId <= 0) {
		history->clearLocalDraft(rootId, PeerId());
		history->clearCloudDraft(rootId, PeerId());
	} else {
		const auto *existing = history->localDraft(rootId, PeerId());
		if (!existing || Data::DraftIsNull(existing)) {
			existing = history->cloudDraft(rootId, PeerId());
		}
		FullReplyTo reply;
		reply.topicRootId = rootId;
		if (replyToMsgId > 0) {
			reply.messageId = FullMsgId(peer->id, MsgId(replyToMsgId));
			if (existing && existing->reply.messageId == reply.messageId) {
				reply.quote = existing->reply.quote;
				reply.quoteOffset = existing->reply.quoteOffset;
				reply.storyId = existing->reply.storyId;
				reply.todoItemId = existing->reply.todoItemId;
				reply.pollOption = existing->reply.pollOption;
				reply.richQuote = existing->reply.richQuote;
			}
		}
		auto draft = std::make_unique<Data::Draft>(
			TextWithTags{ text, TextWithTags::Tags() },
			reply,
			existing ? existing->suggest : SuggestOptions(),
			MessageCursor{
				static_cast<int>(text.size()),
				static_cast<int>(text.size()),
				static_cast<int>(text.size()),
			},
			existing ? existing->webpage : Data::WebPageDraft());
		history->setLocalDraft(std::move(draft));
	}
	_session->local().writeDrafts(history);
	_session->api().saveDraftToCloudDelayed(thread);
	EmitFoldersAndDialogs();
}

// ---------------------------------------------------------------------------
// 4C. Stories
// ---------------------------------------------------------------------------

void CoreBridgeController::LoadStories(bool hidden) {
	if (!_session) {
		return;
	}
	const auto list = hidden
		? Data::StorySourcesList::Hidden
		: Data::StorySourcesList::NotHidden;
	if (_storiesHiddenMode != hidden) {
		_storiesLifetime.destroy();
		_storiesSubscribed = false;
		_storiesHiddenMode = hidden;
	}
	auto &stories = _session->data().stories();
	if (!_storiesSubscribed) {
		_storiesSubscribed = true;
		stories.sourcesChanged(list) | rpl::on_next([this, list] {
			EmitStoriesSources(list == Data::StorySourcesList::Hidden);
		}, _storiesLifetime);
	}
	stories.loadMore(list);
	EmitStoriesSources(hidden);
}

void CoreBridgeController::EmitStoriesSources(bool hidden) {
	if (!_session) {
		return;
	}
	const auto list = hidden
		? Data::StorySourcesList::Hidden
		: Data::StorySourcesList::NotHidden;
	QJsonArray arr;
	for (const auto &info : _session->data().stories().sources(list)) {
		auto *peer = _session->data().peerLoaded(info.id);
		if (!peer) {
			continue;
		}
		QJsonObject o;
		o[u"peerId"_q] = QString::number(peer->id.value);
		o[u"name"_q] = peer->name();
		o[u"colorIndex"_q] = static_cast<int>(peer->colorIndex());
		o[u"initials"_q] = PeerInitials(peer->name());
		o[u"hasAvatar"_q] = peer->hasUserpic();
		o[u"count"_q] = static_cast<int>(info.count);
		o[u"unreadCount"_q] = static_cast<int>(info.unreadCount);
		o[u"premium"_q] = (info.premium != 0);
		arr.append(o);
	}
	QJsonObject out;
	out[u"hidden"_q] = hidden;
	out[u"sources"_q] = arr;
	PostJsonEvent("stories_sources", ToUtf8Json(out));
}

void CoreBridgeController::OpenPeerStories(int64_t peerIdRaw) {
	if (!_session || peerIdRaw == 0) {
		return;
	}
	const auto peerId = PeerId(static_cast<uint64>(peerIdRaw));
	auto *peer = _session->data().peerLoaded(peerId);
	if (!peer) {
		return;
	}
	auto &stories = _session->data().stories();
	const auto *src = stories.source(peerId);
	if (!src) {
		const auto alive = _aliveToken;
		auto *capturedSession = _session;
		stories.requestPeerStories(peer, [this, alive, capturedSession, peerId] {
			if (!*alive || _session != capturedSession || !_session) return;
			EmitPeerStories(peerId);
		});
		return;
	}
	EmitPeerStories(peerId);
}

void CoreBridgeController::EmitPeerStories(PeerId peerId) {
	if (!_session || !peerId) {
		return;
	}
	auto *peer = _session->data().peerLoaded(peerId);
	if (!peer) {
		return;
	}
	auto &stories = _session->data().stories();
	const auto *src = stories.source(peerId);
	if (!src) {
		return;
	}
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	QJsonArray arr;
	bool resolving = false;
	for (const auto &entry : src->ids) {
		const FullStoryId fullId{ peerId, entry.id };
		const auto looked = stories.lookup(fullId);
		if (!looked) {
			if (looked.error() == Data::NoStory::Unknown && !resolving) {
				resolving = true;
				stories.resolve(fullId, [this, alive, capturedSession, peerId] {
					if (!*alive || _session != capturedSession || !_session) return;
					EmitPeerStories(peerId);
				});
			}
			continue;
		}
		const auto story = *looked;
		QJsonObject o;
		o[u"id"_q] = static_cast<int>(story->id());
		o[u"date"_q] = static_cast<qint64>(story->date());
		o[u"expires"_q] = static_cast<qint64>(story->expires());
		o[u"caption"_q] = story->caption().text;
		o[u"isVideo"_q] = (story->document() != nullptr);
		o[u"unread"_q] = stories.isUnread(story);
		o[u"views"_q] = story->views();
		o[u"reactions"_q] = story->reactions();
		o[u"sentEmoji"_q] = story->sentReactionId().emoji();
		o[u"canDelete"_q] = story->canDelete();
		o[u"inProfile"_q] = story->inProfile();
		o[u"pinned"_q] = story->pinnedToTop();
		o[u"forwards"_q] = story->forwards();

		QJsonArray areasArr;
		const auto makeArea = [](const Data::StoryArea &area, const QString &type) {
			QJsonObject a;
			a[u"x"_q] = area.geometry.x();
			a[u"y"_q] = area.geometry.y();
			a[u"w"_q] = area.geometry.width();
			a[u"h"_q] = area.geometry.height();
			a[u"rotation"_q] = area.rotation;
			a[u"type"_q] = type;
			return a;
		};
		for (const auto &loc : story->locations()) {
			auto a = makeArea(loc.area, u"location"_q);
			a[u"title"_q] = loc.title;
			if (!loc.address.isEmpty()) {
				a[u"address"_q] = loc.address;
			}
			a[u"lat"_q] = loc.point.lat();
			a[u"lon"_q] = loc.point.lon();
			areasArr.append(a);
		}
		for (const auto &sr : story->suggestedReactions()) {
			auto a = makeArea(sr.area, u"reaction"_q);
			const auto em = sr.reaction.emoji();
			a[u"emoji"_q] = em;
			if (sr.reaction.custom()) {
				a[u"customEmojiDocId"_q] = QString::number(sr.reaction.custom());
			}
			a[u"count"_q] = sr.count;
			areasArr.append(a);
		}
		for (const auto &cp : story->channelPosts()) {
			auto a = makeArea(cp.area, u"channel_post"_q);
			a[u"peerId"_q] = QString::number(cp.itemId.peer.value);
			a[u"msgId"_q] = static_cast<qint64>(cp.itemId.msg.bare);
			if (auto *cpPeer = _session->data().peerLoaded(cp.itemId.peer)) {
				a[u"title"_q] = cpPeer->name();
			}
			areasArr.append(a);
		}
		for (const auto &ua : story->urlAreas()) {
			auto a = makeArea(ua.area, u"url"_q);
			a[u"url"_q] = ua.url;
			a[u"title"_q] = ua.url;
			areasArr.append(a);
		}
		for (const auto &wa : story->weatherAreas()) {
			auto a = makeArea(wa.area, u"weather"_q);
			const double tempC = wa.millicelsius / 1000.0;
			a[u"emoji"_q] = wa.emoji;
			a[u"temperatureC"_q] = tempC;
			a[u"title"_q] = QString::number(tempC, 'f', 1) + u"°C"_q;
			areasArr.append(a);
		}
		o[u"areas"_q] = areasArr;
		arr.append(o);
	}
	QJsonObject out;
	out[u"peerId"_q] = QString::number(peerId.value);
	out[u"peerName"_q] = peer->name();
	out[u"stories"_q] = arr;
	PostJsonEvent("peer_stories", ToUtf8Json(out));
}

void CoreBridgeController::MarkStoryRead(int64_t peerIdRaw, int32_t storyId) {
	if (!_session || peerIdRaw == 0 || storyId <= 0) {
		return;
	}
	if (FlutterBridge::AyuShouldSuppressStoryRead()) {
		return;
	}
	_session->data().stories().markAsRead(
		FullStoryId{ PeerId(static_cast<uint64>(peerIdRaw)), storyId },
		true);
}

void CoreBridgeController::ReactStory(
		int64_t peerIdRaw,
		int32_t storyId,
		const std::string &emojiUtf8) {
	if (!_session || peerIdRaw == 0 || storyId <= 0) {
		return;
	}
	const auto emoji = QString::fromStdString(emojiUtf8);
	const Data::ReactionId rid = emoji.isEmpty()
		? Data::ReactionId()
		: Data::ReactionId{ emoji };
	_session->data().stories().sendReaction(
		FullStoryId{ PeerId(static_cast<uint64>(peerIdRaw)), storyId },
		rid);
	EmitPeerStories(PeerId(static_cast<uint64>(peerIdRaw)));
}

void CoreBridgeController::RequestStoryMedia(int64_t peerIdRaw, int32_t storyId) {
	if (!_session || peerIdRaw == 0 || storyId <= 0) {
		return;
	}
	const auto peerId = PeerId(static_cast<uint64>(peerIdRaw));
	const auto key = "story:" + std::to_string(peerId.value)
		+ ":" + std::to_string(storyId);
	const auto looked = _session->data().stories().lookup(
		FullStoryId{ peerId, storyId });
	if (!looked) {
		return;
	}
	const auto story = *looked;
	const FullStoryId fullId{ peerId, storyId };
	if (auto *photo = story->photo()) {
		auto view = photo->createMediaView();
		while (_storyPhotoViews.size() >= 32) {
			_storyPhotoViews.erase(_storyPhotoViews.begin());
		}
		_storyPhotoViews[key] = view;
		photo->load(Data::FileOriginStory(peerId, storyId));
		if (const auto *img = view->image(Data::PhotoSize::Large)
				? view->image(Data::PhotoSize::Large)
				: view->image(Data::PhotoSize::Small)) {
			const auto bytes = EncodePhotoForBridge(img->original(), true);
			if (!bytes.isEmpty()) {
				FlutterBridge::PostMediaBytesEvent(
					key,
					reinterpret_cast<const uint8_t*>(bytes.constData()),
					static_cast<size_t>(bytes.size()));
				return;
			}
		}
		_pendingStoryMedia[key] = fullId;
	} else if (auto *doc = story->document()) {
		auto view = doc->createMediaView();
		while (_storyDocViews.size() >= 32) {
			_storyDocViews.erase(_storyDocViews.begin());
		}
		_storyDocViews[key] = view;
		doc->loadThumbnail(Data::FileOriginStory(peerId, storyId));
		if (const auto *img = view->thumbnail()) {
			const auto bytes = EncodePhotoForBridge(img->original(), true);
			if (!bytes.isEmpty()) {
				FlutterBridge::PostMediaBytesEvent(
					key,
					reinterpret_cast<const uint8_t*>(bytes.constData()),
					static_cast<size_t>(bytes.size()));
				return;
			}
		}
		_pendingStoryMedia[key] = fullId;
	}
}

// ---------------------------------------------------------------------------
// 4D. Calls, Group Voice Chats & Media Devices
// ---------------------------------------------------------------------------

void CoreBridgeController::LoadMediaDevices() {
	if (!_mediaDevicesSubscribed) {
		_mediaDevicesSubscribed = true;
		auto &dev = Core::App().mediaDevices();
		dev.devicesValue(Webrtc::DeviceType::Playback
		) | rpl::on_next([this](std::vector<Webrtc::DeviceInfo> list) {
			_playbackDevices = std::move(list);
			EmitMediaDevicesState();
		}, _mediaDevicesLifetime);
		dev.devicesValue(Webrtc::DeviceType::Capture
		) | rpl::on_next([this](std::vector<Webrtc::DeviceInfo> list) {
			_captureDevices = std::move(list);
			EmitMediaDevicesState();
		}, _mediaDevicesLifetime);
		dev.devicesValue(Webrtc::DeviceType::Camera
		) | rpl::on_next([this](std::vector<Webrtc::DeviceInfo> list) {
			_cameraDevices = std::move(list);
			EmitMediaDevicesState();
		}, _mediaDevicesLifetime);
	}
	EmitMediaDevicesState();
}

void CoreBridgeController::EmitMediaDevicesState() {
	const auto &s = Core::App().settings();
	QJsonObject out;
	out[u"playback"_q] = SerializeDeviceArray(_playbackDevices);
	out[u"capture"_q] = SerializeDeviceArray(_captureDevices);
	out[u"camera"_q] = SerializeDeviceArray(_cameraDevices);
	out[u"playbackId"_q] = s.playbackDeviceId();
	out[u"captureId"_q] = s.captureDeviceId();
	out[u"cameraId"_q] = s.cameraDeviceId();
	out[u"callPlaybackId"_q] = s.callPlaybackDeviceId();
	out[u"callCaptureId"_q] = s.callCaptureDeviceId();
	PostJsonEvent("media_devices_state", ToUtf8Json(out));
}

void CoreBridgeController::SetMediaDevice(
		const std::string &kindUtf8,
		const std::string &deviceIdUtf8) {
	auto &s = Core::App().settings();
	const auto id = QString::fromStdString(deviceIdUtf8);
	if (kindUtf8 == "playback") {
		s.setPlaybackDeviceId(id);
		s.setCallPlaybackDeviceId(QString());
	} else if (kindUtf8 == "capture") {
		s.setCaptureDeviceId(id);
		s.setCallCaptureDeviceId(QString());
	} else if (kindUtf8 == "camera") {
		s.setCameraDeviceId(id);
	} else if (kindUtf8 == "call_playback") {
		s.setCallPlaybackDeviceId(id);
	} else if (kindUtf8 == "call_capture") {
		s.setCallCaptureDeviceId(id);
	}
	Core::App().saveSettingsDelayed();
	EmitMediaDevicesState();
}

void CoreBridgeController::CallToggleCamera(bool enabled) {
	if (auto *call = Core::App().calls().currentCall()) {
		call->toggleCameraSharing(enabled);
		EmitCallState(call, call->state(), call->muted());
	}
}

void CoreBridgeController::CallSetVolume(int32_t percent) {
	if (auto *call = Core::App().calls().currentCall()) {
		call->setPlaybackVolume(std::clamp(percent, 0, 200));
		EmitCallState(call, call->state(), call->muted());
	}
}

void CoreBridgeController::JoinGroupCall(int64_t peerIdRaw) {
	if (!_session || peerIdRaw == 0) {
		return;
	}
	auto *peer = _session->data().peerLoaded(
		PeerId(static_cast<uint64>(peerIdRaw)));
	if (!peer) {
		return;
	}
	if (!peer->groupCall() && !peer->canManageGroupCall()) {
		QJsonObject out;
		out[u"ok"_q] = false;
		out[u"action"_q] = u"join_group_call"_q;
		out[u"error"_q] = u"No active voice chat and insufficient permission to start one"_q;
		PostJsonEvent("wave4_action_result", ToUtf8Json(out));
		return;
	}
	Core::App().calls().startOrJoinGroupCallHeadless(peer);
}

void CoreBridgeController::BindActiveGroupCall(Calls::GroupCall *call) {
	_groupCallLifetime.destroy();
	_groupCallRealLifetime.destroy();
	_groupCallVideoLifetime.destroy();
	_groupCallInviteLink.clear();
	gGroupCallEmojiHash.clear();
	if (!call) {
		QJsonObject off;
		off[u"active"_q] = false;
		PostJsonEvent("group_call_state", ToUtf8Json(off));
		return;
	}
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	auto *tracksMap = _groupCallVideoLifetime.make_state<
		std::map<std::string, GroupCallVideoEntry>>();

	const auto bindVideoTrack = [this, alive, capturedSession, call, tracksMap](
			const Calls::VideoEndpoint &endpoint,
			const std::unique_ptr<Calls::GroupCall::VideoTrack> &vt) {
		if (!endpoint.peer || endpoint.id.empty() || !vt) {
			return;
		}
		const auto trackKey = std::to_string(endpoint.peer->id.value)
			+ ":" + endpoint.id;
		const auto channelKey = "frame:gcall:" + trackKey;
		auto *track = Calls::GroupCall::TrackPointer(vt).get();
		if (endpoint.peer != call->joinAs()) {
			call->requestVideoQuality(
				endpoint,
				Calls::Group::VideoQuality::Medium);
		}
		auto &entry = (*tracksMap)[trackKey];
		entry.lifetime.destroy();
		entry.lastEmitMs = 0;
		track->renderNextFrame() | rpl::on_next([
				this,
				alive,
				capturedSession,
				call,
				tracksMap,
				track,
				trackKey,
				channelKey] {
			if (!*alive
					|| _session != capturedSession
					|| Core::App().calls().currentGroupCall() != call) {
				return;
			}
			const auto it = tracksMap->find(trackKey);
			if (it == tracksMap->end()) {
				track->markFrameShown();
				return;
			}
			const auto now = crl::now();
			const auto sz = track->frameSize();
			if (sz.isEmpty() || (now - it->second.lastEmitMs) < 50) {
				track->markFrameShown();
				return;
			}
			QSize target = sz;
			if (target.width() > 480) {
				target = QSize(
					480,
					std::max(1, (sz.height() * 480) / target.width()));
			}
			QImage img = track->frame(Webrtc::FrameRequest{
				.resize = target,
				.outer = target,
			});
			track->markFrameShown();
			if (!img.isNull()) {
				it->second.lastEmitMs = now;
				EmitRgbaFrameUnified(channelKey, std::move(img), 480, true);
			}
		}, entry.lifetime);
	};

	for (const auto &[endpoint, vt] : call->activeVideoTracks()) {
		bindVideoTrack(endpoint, vt);
	}
	call->videoStreamActiveUpdates() | rpl::on_next([
			this,
			alive,
			capturedSession,
			call,
			tracksMap,
			bindVideoTrack](const Calls::VideoStateToggle &update) {
		if (!update.endpoint.peer || update.endpoint.id.empty()) {
			return;
		}
		const auto trackKey = std::to_string(update.endpoint.peer->id.value)
			+ ":" + update.endpoint.id;
		if (!update.value) {
			tracksMap->erase(trackKey);
			EmitGroupCallState();
			return;
		}
		const auto ep = update.endpoint;
		crl::on_main([this, alive, capturedSession, call, ep, bindVideoTrack] {
			if (!*alive
					|| _session != capturedSession
					|| Core::App().calls().currentGroupCall() != call) {
				return;
			}
			const auto &tracks = call->activeVideoTracks();
			const auto it = tracks.find(ep);
			if (it != tracks.end()) {
				bindVideoTrack(ep, it->second);
			}
			EmitGroupCallState();
		});
	}, _groupCallVideoLifetime);

	call->emojiHashValue() | rpl::on_next([this](const QByteArray &hash) {
		gGroupCallEmojiHash = hash;
		EmitGroupCallState();
	}, _groupCallVideoLifetime);

	call->errors() | rpl::on_next([this](Calls::Group::Error err) {
		using E = Calls::Group::Error;
		QString msg = u"Voice chat error"_q;
		switch (err) {
		case E::NoCamera: msg = u"No camera found"_q; break;
		case E::CameraFailed: msg = u"Failed to start camera"_q; break;
		case E::ScreenFailed: msg = u"Failed to start screen sharing"_q; break;
		case E::MutedNoCamera: msg = u"Camera is disabled while muted"_q; break;
		case E::MutedNoScreen: msg = u"Screen sharing is disabled while muted"_q; break;
		case E::DisabledNoCamera: msg = u"Camera sharing is not allowed in this voice chat"_q; break;
		case E::DisabledNoScreen: msg = u"Screen sharing is not allowed in this voice chat"_q; break;
		}
		QJsonObject out;
		out[u"ok"_q] = false;
		out[u"action"_q] = u"group_call"_q;
		out[u"error"_q] = msg;
		PostJsonEvent("wave4_action_result", ToUtf8Json(out));
	}, _groupCallLifetime);
	rpl::combine(
		call->stateValue(),
		call->mutedValue(),
		call->isSharingCameraValue(),
		call->isSharingScreenValue()
	) | rpl::on_next([this](
			Calls::GroupCall::State,
			Calls::MuteState,
			bool,
			bool) {
		EmitGroupCallState();
	}, _groupCallLifetime);

	call->real() | rpl::on_next([this](not_null<Data::GroupCall*> real) {
		_groupCallRealLifetime.destroy();
		real->requestParticipants();
		real->titleValue() | rpl::on_next([this](const QString &) {
			EmitGroupCallState();
		}, _groupCallRealLifetime);
		real->recordStartDateChanges() | rpl::on_next([this](TimeId) {
			EmitGroupCallState();
		}, _groupCallRealLifetime);
		real->participantsReloaded() | rpl::on_next([this] {
			EmitGroupCallState();
		}, _groupCallRealLifetime);
		real->participantUpdated() | rpl::on_next([this](const Data::GroupCall::ParticipantUpdate &) {
			EmitGroupCallState();
		}, _groupCallRealLifetime);
	}, _groupCallLifetime);
	EmitGroupCallState();
}

void CoreBridgeController::EmitGroupCallState() {
	auto *call = Core::App().calls().currentGroupCall();
	if (!call) {
		QJsonObject off;
		off[u"active"_q] = false;
		PostJsonEvent("group_call_state", ToUtf8Json(off));
		return;
	}
	auto *real = call->lookupReal();
	const auto st = call->state();
	const bool isEnded = (st == Calls::GroupCall::State::Ended
		|| st == Calls::GroupCall::State::Failed
		|| st == Calls::GroupCall::State::FailedHangingUp);
	QJsonObject out;
	out[u"active"_q] = !isEnded;
	out[u"peerId"_q] = QString::number(call->peer()->id.value);
	out[u"peerName"_q] = call->peer()->name();
	out[u"title"_q] = real ? real->title() : call->peer()->name();
	out[u"state"_q] = GroupCallStateString(call->state());
	out[u"muteState"_q] = GroupMuteStateString(call->muted());
	out[u"cameraSharing"_q] = call->isSharingCamera();
	out[u"screenSharing"_q] = call->isSharingScreen();
	out[u"noiseSuppression"_q] =
		Core::App().settings().groupCallNoiseSuppression();
	out[u"canManage"_q] = call->canManage();
	out[u"participantsCount"_q] = real ? real->fullCount() : 0;
	out[u"isRecording"_q] = real ? (real->recordStartDate() != 0) : false;
	out[u"recordStartDate"_q] = real
		? static_cast<qint64>(real->recordStartDate())
		: 0;
	out[u"recordVideo"_q] = real ? real->recordVideo() : false;
	out[u"joinMuted"_q] = real ? real->joinMuted() : false;
	out[u"canChangeJoinMuted"_q] = real
		&& !call->conference()
		&& !call->rtmp()
		&& !call->peer()->isUser()
		&& real->canChangeJoinMuted();
	out[u"inviteLink"_q] = _groupCallInviteLink;

	QJsonArray fpArr;
	if (gGroupCallEmojiHash.size() >= 32) {
		const auto emojis = Calls::ComputeEmojiFingerprint(
			bytes::make_span(gGroupCallEmojiHash).subspan(0, 32));
		for (const auto &e : emojis) {
			if (e) {
				fpArr.append(e->text());
			}
		}
	}
	out[u"emojiFingerprint"_q] = fpArr;

	QJsonArray videoArr;
	for (const auto &[endpoint, vt] : call->activeVideoTracks()) {
		if (!endpoint.peer || endpoint.id.empty()) {
			continue;
		}
		QJsonObject vo;
		vo[u"peerId"_q] = QString::number(endpoint.peer->id.value);
		vo[u"endpoint"_q] = QString::fromStdString(endpoint.id);
		vo[u"type"_q] = (endpoint.type == Calls::VideoEndpointType::Screen)
			? u"screen"_q
			: u"camera"_q;
		videoArr.append(vo);
	}
	out[u"activeVideoEndpoints"_q] = videoArr;

	QJsonArray pArr;
	if (real) {
		int limit = 0;
		for (const auto &part : real->participants()) {
			if (++limit > 80) break;
			QJsonObject po;
			po[u"peerId"_q] = QString::number(part.peer->id.value);
			po[u"name"_q] = part.peer->name();
			po[u"colorIndex"_q] = static_cast<int>(part.peer->colorIndex());
			po[u"initials"_q] = PeerInitials(part.peer->name());
			po[u"hasAvatar"_q] = part.peer->hasUserpic();
			po[u"muted"_q] = part.muted;
			po[u"speaking"_q] = part.speaking;
			po[u"raisedHand"_q] = (part.raisedHandRating != 0);
			po[u"volume"_q] = part.volume;
			po[u"canSelfUnmute"_q] = part.canSelfUnmute;
			po[u"mutedByMe"_q] = part.mutedByMe;
			po[u"videoJoined"_q] = part.videoJoined;
			const auto &camEp = part.cameraEndpoint();
			const auto &scrEp = part.screenEndpoint();
			const auto &vidEp = !scrEp.empty() ? scrEp : camEp;
			po[u"videoEndpoint"_q] = QString::fromStdString(vidEp);
			po[u"role"_q] = part.speaking
				? u"speaking"_q
				: (!part.muted
					? u"speaker"_q
					: (part.raisedHandRating != 0
						? u"raised_hand"_q
						: u"listener"_q));
			pArr.append(po);
		}
	}
	out[u"participants"_q] = pArr;
	PostJsonEvent("group_call_state", ToUtf8Json(out));
}

void CoreBridgeController::GroupCallAction(const std::string &jsonUtf8) {
	auto *call = Core::App().calls().currentGroupCall();
	if (!call) {
		return;
	}
	const auto doc = QJsonDocument::fromJson(QByteArray::fromStdString(jsonUtf8));
	if (!doc.isObject()) {
		return;
	}
	const auto o = doc.object();
	const auto action = o.value(u"action"_q).toString();
	using M = Calls::MuteState;
	if (action == u"mute"_q) {
		call->setMutedAndUpdate(M::Muted);
	} else if (action == u"unmute"_q) {
		call->setMutedAndUpdate(M::Active);
	} else if (action == u"raise_hand"_q) {
		call->setMutedAndUpdate(M::RaisedHand);
	} else if (action == u"toggle_camera"_q) {
		call->toggleVideo(!call->isSharingCamera());
	} else if (action == u"toggle_screen_share"_q) {
		if (call->isSharingScreen()) {
			call->toggleScreenSharing(std::nullopt);
		} else if (!call->emitShareScreenError()) {
			QString deviceId = o.value(u"deviceId"_q).toString().trimmed();
			if (deviceId.isEmpty()) {
				if (const auto uniq =
						Core::App().mediaDevices().uniqueDesktopCaptureSource()) {
					deviceId = *uniq;
				} else {
					auto mgr = tgcalls::DesktopCaptureSourceManager(
						tgcalls::DesktopCaptureType::Screen);
					const auto sources = mgr.sources();
					if (!sources.empty()) {
						deviceId = QString::fromStdString(
							sources.front().deviceIdKey());
					}
				}
			}
			if (!deviceId.isEmpty()) {
				call->toggleScreenSharing(
					deviceId,
					o.value(u"withAudio"_q).toBool(false));
			}
		}
	} else if (action == u"set_noise_suppression"_q) {
		const bool enabled = o.value(u"enabled"_q).toBool(true);
		Core::App().settings().setGroupCallNoiseSuppression(enabled);
		call->setNoiseSuppression(enabled);
		Core::App().saveSettingsDelayed();
		EmitGroupCallState();
	} else if (action == u"kick_participant"_q && _session) {
		const auto pid = o.value(u"peerId"_q).toString().toULongLong();
		if (auto *p = _session->data().peerLoaded(PeerId(pid))) {
			if (call->conference()) {
				if (auto *u = p->asUser()) {
					call->removeConferenceParticipants({ peerToUser(u->id) });
				}
			} else if (auto *chat = call->peer()->asChat()) {
				_session->api().chatParticipants().kick(chat, p);
			} else if (auto *channel = call->peer()->asChannel()) {
				ChatRestrictionsInfo rights;
				if (auto *u = p->asUser(); u && channel->mgInfo) {
					const auto it = channel->mgInfo->lastRestricted.find(u);
					if (it != channel->mgInfo->lastRestricted.cend()) {
						rights = it->second.rights;
					}
				}
				_session->api().chatParticipants().kick(channel, p, rights);
			}
		}
	} else if (action == u"allow_speak"_q && _session) {
		const auto pid = o.value(u"peerId"_q).toString().toULongLong();
		if (auto *p = _session->data().peerLoaded(PeerId(pid))) {
			call->toggleMute({
				.peer = p,
				.mute = false,
				.locallyOnly = false,
			});
		}
	} else if (action == u"mute_local"_q && _session) {
		const auto pid = o.value(u"peerId"_q).toString().toULongLong();
		if (auto *p = _session->data().peerLoaded(PeerId(pid))) {
			call->toggleMute({
				.peer = p,
				.mute = o.value(u"mute"_q).toBool(true),
				.locallyOnly = true,
			});
		}
	} else if (action == u"hangup"_q) {
		call->hangup();
	} else if (action == u"discard"_q) {
		call->discard();
	} else if (action == u"set_title"_q) {
		call->changeTitle(o.value(u"title"_q).toString().trimmed());
	} else if (action == u"mute_participant"_q && _session) {
		const auto pid = o.value(u"peerId"_q).toString().toULongLong();
		if (auto *p = _session->data().peerLoaded(PeerId(pid))) {
			call->toggleMute({
				.peer = p,
				.mute = o.value(u"mute"_q).toBool(true),
				.locallyOnly = o.value(u"locallyOnly"_q).toBool(false),
			});
		}
	} else if (action == u"set_participant_volume"_q && _session) {
		const auto pid = o.value(u"peerId"_q).toString().toULongLong();
		if (auto *p = _session->data().peerLoaded(PeerId(pid))) {
			call->changeVolume({
				.peer = p,
				.volume = std::clamp(o.value(u"volume"_q).toInt(10000), 0, 20000),
				.finalized = true,
				.locallyOnly = true,
			});
		}
	} else if (action == u"toggle_recording"_q) {
		auto *real = call->lookupReal();
		const bool currentlyRecording = real && (real->recordStartDate() != 0);
		const bool enabled = o.contains(u"enabled"_q)
			? o.value(u"enabled"_q).toBool(!currentlyRecording)
			: !currentlyRecording;
		const QString title = o.value(u"title"_q).toString().trimmed();
		const bool video = o.value(u"video"_q).toBool(false);
		const bool videoPortrait = o.value(u"videoPortrait"_q).toBool(false);
		call->toggleRecording(enabled, title, video, videoPortrait);
	} else if (action == u"export_invite"_q && _session) {
		auto *real = call->lookupReal();
		const auto fallbackPeerInvite = [call]() -> QString {
			if (auto *ch = call->peer()->asChannel()) {
				if (!ch->username().isEmpty()) {
					return u"https://t.me/"_q + ch->username();
				}
				if (!ch->inviteLink().isEmpty()) {
					return ch->inviteLink();
				}
			} else if (auto *chat = call->peer()->asChat()) {
				if (!chat->inviteLink().isEmpty()) {
					return chat->inviteLink();
				}
			}
			return QString();
		};
		const auto emitInvite = [this](const QString &link, const QString &err) {
			if (!link.isEmpty()) {
				_groupCallInviteLink = link;
			}
			QJsonObject res;
			res[u"link"_q] = link;
			res[u"error"_q] = err;
			PostJsonEvent("group_call_invite", ToUtf8Json(res));
			EmitGroupCallState();
		};
		if (!real) {
			const auto fb = fallbackPeerInvite();
			emitInvite(fb, fb.isEmpty() ? u"NO_ACTIVE_GROUP_CALL"_q : QString());
			return;
		}
		const auto alive = _aliveToken;
		auto *capturedSession = _session;
		using Flag = MTPphone_ExportGroupCallInvite::Flag;
		const bool canSelfUnmute = o.value(u"canSelfUnmute"_q).toBool(false);
		_session->api().request(MTPphone_ExportGroupCallInvite(
			MTP_flags(canSelfUnmute ? Flag::f_can_self_unmute : Flag(0)),
			real->input()
		)).done([this, alive, capturedSession, emitInvite](
				const MTPphone_ExportedGroupCallInvite &result) {
			if (!*alive || _session != capturedSession || !_session) return;
			result.match([&](const MTPDphone_exportedGroupCallInvite &data) {
				emitInvite(qs(data.vlink()), QString());
			});
		}).fail([this, alive, capturedSession, call, fallbackPeerInvite, emitInvite](
				const MTP::Error &error) {
			if (!*alive || _session != capturedSession || !_session) return;
			if (Core::App().calls().currentGroupCall() != call) {
				emitInvite(QString(), error.type());
				return;
			}
			const auto fb = fallbackPeerInvite();
			if (!fb.isEmpty()) {
				emitInvite(fb, QString());
				return;
			}
			if (call->canManage() && PeerInputValid(call->peer())) {
				_session->api().request(MTPmessages_ExportChatInvite(
					MTP_flags(0),
					call->peer()->input(),
					MTPint(),
					MTPint(),
					MTPstring(),
					MTPStarsSubscriptionPricing()
				)).done([this, alive, capturedSession, emitInvite](
						const MTPExportedChatInvite &res) {
					if (!*alive || _session != capturedSession || !_session) return;
					res.match([&](const MTPDchatInviteExported &d) {
						emitInvite(qs(d.vlink()), QString());
					}, [&](const MTPDchatInvitePublicJoinRequests &) {
						emitInvite(QString(), u"JOIN_REQUESTS_ONLY"_q);
					});
				}).fail([this, alive, capturedSession, emitInvite, origErr = error.type()](
						const MTP::Error &) {
					if (!*alive || _session != capturedSession || !_session) return;
					emitInvite(QString(), origErr);
				}).send();
			} else {
				emitInvite(QString(), error.type());
			}
		}).send();
	} else if (action == u"rejoin_as"_q && _session) {
		const auto pid = o.value(u"peerId"_q).toString().toULongLong();
		const auto emitErr = [this](const QString &msg) {
			QJsonObject res;
			res[u"ok"_q] = false;
			res[u"action"_q] = u"rejoin_as"_q;
			res[u"error"_q] = msg;
			PostJsonEvent("wave4_action_result", ToUtf8Json(res));
		};
		auto *targetPeer = pid
			? _session->data().peerLoaded(PeerId(pid))
			: nullptr;
		if (!targetPeer) {
			emitErr(u"Selected peer is not loaded"_q);
			return;
		}
		if (call->rtmp() || call->videoStream()) {
			emitErr(u"Cannot switch identity in this stream"_q);
			return;
		}
		if (!PeerInputValid(call->peer())) {
			emitErr(u"Invalid call peer"_q);
			return;
		}
		const auto alive = _aliveToken;
		auto *capturedSession = _session;
		const auto targetId = targetPeer->id;
		_session->api().request(MTPphone_GetGroupCallJoinAs(
			call->peer()->input()
		)).done([this, alive, capturedSession, call, targetId, emitErr](
				const MTPphone_JoinAsPeers &result) {
			if (!*alive
					|| _session != capturedSession
					|| !_session
					|| Core::App().calls().currentGroupCall() != call) {
				return;
			}
			std::vector<not_null<PeerData*>> list;
			result.match([&](const MTPDphone_joinAsPeers &data) {
				_session->data().processUsers(data.vusers());
				_session->data().processChats(data.vchats());
				const auto &peers = data.vpeers().v;
				list.reserve(peers.size());
				for (const auto &peer : peers) {
					const auto peerId = peerFromMTP(peer);
					if (const auto loaded = _session->data().peerLoaded(peerId)) {
						if (!ranges::contains(list, not_null{ loaded })) {
							list.push_back(loaded);
						}
					}
				}
			});
			const auto resolved = _session->data().peerLoaded(targetId);
			if (!resolved || !ranges::contains(list, not_null{ resolved })) {
				emitErr(u"Cannot join this voice chat as the selected peer"_q);
				return;
			}
			const auto st = call->state();
			if (!call->scheduleDate()
					&& st != Calls::GroupCall::State::Joining
					&& st != Calls::GroupCall::State::Joined
					&& st != Calls::GroupCall::State::Connecting) {
				return;
			}
			call->rejoinAs(Calls::Group::JoinInfo{
				.peer = call->peer(),
				.joinAs = not_null{ resolved },
				.possibleJoinAs = std::move(list),
			});
			EmitGroupCallState();
		}).fail([this, alive, capturedSession, emitErr](
				const MTP::Error &error) {
			if (!*alive || _session != capturedSession || !_session) {
				return;
			}
			emitErr(error.type());
		}).send();
	} else if (action == u"set_join_muted"_q && _session) {
		auto *real = call->lookupReal();
		const auto emitResult = [this](
				bool ok,
				bool joinMutedValue,
				const QString &err) {
			QJsonObject res;
			res[u"ok"_q] = ok;
			res[u"action"_q] = u"set_join_muted"_q;
			res[u"joinMuted"_q] = joinMutedValue;
			if (!err.isEmpty()) {
				res[u"error"_q] = err;
			}
			PostJsonEvent("wave4_action_result", ToUtf8Json(res));
		};
		const bool currentMuted = real ? real->joinMuted() : false;
		const auto peer = call->peer();
		if (!real
				|| call->conference()
				|| call->rtmp()
				|| peer->isUser()
				|| !peer->canManageGroupCall()
				|| !real->canChangeJoinMuted()) {
			emitResult(
				false,
				currentMuted,
				u"Cannot change mute-new setting for this call"_q);
			return;
		}
		const bool joinMuted = o.contains(u"joinMuted"_q)
			? o.value(u"joinMuted"_q).toBool(currentMuted)
			: o.value(u"enabled"_q).toBool(currentMuted);
		if (currentMuted == joinMuted) {
			emitResult(true, currentMuted, QString());
			EmitGroupCallState();
			return;
		}
		using Flag = MTPphone_ToggleGroupCallSettings::Flag;
		const auto alive = _aliveToken;
		auto *capturedSession = _session;
		const auto peerId = peer->id;
		const auto callId = real->id();
		const bool prevJoinMuted = currentMuted;
		real->setJoinMutedLocally(joinMuted);
		EmitGroupCallState();
		capturedSession->api().request(MTPphone_ToggleGroupCallSettings(
			MTP_flags(Flag::f_join_muted),
			real->input(),
			MTP_bool(joinMuted),
			MTPBool(), // messages_enabled
			MTPlong() // send_paid_messages_stars
		)).done([this, alive, capturedSession, peerId, callId, joinMuted, emitResult](
				const MTPUpdates &result) {
			if (!*alive || _session != capturedSession || !_session) {
				return;
			}
			capturedSession->api().applyUpdates(result);
			auto *p = capturedSession->data().peerLoaded(peerId);
			auto *realNow = p ? p->groupCall() : nullptr;
			const bool effective = (realNow && realNow->id() == callId)
				? realNow->joinMuted()
				: joinMuted;
			emitResult(true, effective, QString());
			EmitGroupCallState();
		}).fail([this, alive, capturedSession, peerId, callId, prevJoinMuted, emitResult](
				const MTP::Error &error) {
			if (!*alive || _session != capturedSession || !_session) {
				return;
			}
			auto *p = capturedSession->data().peerLoaded(peerId);
			auto *realNow = p ? p->groupCall() : nullptr;
			if (realNow && realNow->id() == callId) {
				realNow->setJoinMutedLocally(prevJoinMuted);
			}
			emitResult(false, prevJoinMuted, error.type());
			EmitGroupCallState();
		}).send();
	}
}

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

void CoreBridgeController::LoadForumDefaultIcons() {
	if (!_session) {
		return;
	}
	auto &icons = _session->data().forumIcons();
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	const auto emitIcons = [this, alive, capturedSession] {
		if (!*alive || _session != capturedSession || !_session) return;
		QJsonArray arr;
		for (const auto docId : _session->data().forumIcons().list()) {
			QJsonObject o;
			o[u"docId"_q] = QString::number(docId);
			arr.append(o);
		}
		QJsonObject out;
		out[u"icons"_q] = arr;
		PostJsonEvent("forum_default_icons", ToUtf8Json(out));
	};
	_forumIconsLifetime.destroy();
	icons.requestDefaultIfUnknown();
	if (icons.list().empty()) {
		icons.defaultUpdates() | rpl::on_next([emitIcons] {
			emitIcons();
		}, _forumIconsLifetime);
	}
	emitIcons();
}

void CoreBridgeController::LoadSimilarChannels(int64_t peerIdRaw) {
	if (!_session || peerIdRaw == 0) {
		return;
	}
	auto *peer = _session->data().peerLoaded(
		PeerId(static_cast<uint64>(peerIdRaw)));
	if (!peer) {
		return;
	}
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	const auto emitSimilar = [this, alive, capturedSession, peer] {
		if (!*alive || _session != capturedSession || !_session) return;
		const auto &sim = _session->api().chatParticipants().similar(peer);
		QJsonArray arr;
		for (const auto &p : sim.list) {
			QJsonObject o;
			o[u"peerId"_q] = QString::number(p->id.value);
			o[u"title"_q] = p->name();
			o[u"username"_q] = p->username();
			o[u"isChannel"_q] = p->isBroadcast();
			o[u"subscribersCount"_q] = p->asChannel()
				? p->asChannel()->membersCount()
				: 0;
			o[u"isVerified"_q] = p->isVerified();
			o[u"colorIndex"_q] = static_cast<int>(p->colorIndex());
			o[u"initials"_q] = PeerInitials(p->name());
			o[u"hasAvatar"_q] = p->hasUserpic();
			arr.append(o);
		}
		QJsonObject out;
		out[u"peerId"_q] = QString::number(peer->id.value);
		out[u"more"_q] = sim.more;
		out[u"channels"_q] = arr;
		PostJsonEvent("similar_channels", ToUtf8Json(out));
	};

	_similarChannelsLifetime.destroy();
	auto &participants = _session->api().chatParticipants();
	participants.similarLoaded() | rpl::filter([peer](not_null<PeerData*> p) {
		return p == peer;
	}) | rpl::on_next([emitSimilar] {
		emitSimilar();
	}, _similarChannelsLifetime);
	participants.loadSimilarPeers(peer);
	emitSimilar();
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

void CoreBridgeController::SendWebAppData(
		int64_t botPeerIdRaw,
		const std::string &buttonTextUtf8,
		const std::string &dataUtf8) {
	if (!_session || botPeerIdRaw == 0) {
		return;
	}
	auto *botPeer = _session->data().peerLoaded(
		PeerId(static_cast<uint64>(botPeerIdRaw)));
	auto *bot = botPeer ? botPeer->asUser() : nullptr;
	if (!bot || !PeerInputValid(bot)) {
		return;
	}
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	_session->api().request(MTPmessages_SendWebViewData(
		bot->inputUser(),
		MTP_long(base::RandomValue<uint64>()),
		MTP_string(QString::fromStdString(buttonTextUtf8)),
		MTP_bytes(QByteArray::fromStdString(dataUtf8))
	)).done([this, alive, capturedSession, botPeerIdRaw](const MTPUpdates &r) {
		if (!*alive || _session != capturedSession || !_session) return;
		capturedSession->api().applyUpdates(r);
		QJsonObject out;
		out[u"event"_q] = u"web_app_data_sent"_q;
		out[u"ok"_q] = true;
		out[u"botPeerId"_q] = QString::number(static_cast<qulonglong>(botPeerIdRaw));
		PostJsonEvent("webapp_event", ToUtf8Json(out));
	}).fail([this, alive, capturedSession, botPeerIdRaw](const MTP::Error &e) {
		if (!*alive || _session != capturedSession || !_session) return;
		QJsonObject out;
		out[u"event"_q] = u"web_app_data_sent"_q;
		out[u"ok"_q] = false;
		out[u"botPeerId"_q] = QString::number(static_cast<qulonglong>(botPeerIdRaw));
		out[u"error"_q] = e.type();
		PostJsonEvent("webapp_event", ToUtf8Json(out));
	}).send();
}

void CoreBridgeController::OpenWebAppInvoice(const std::string &slugUtf8) {
	if (!_session || slugUtf8.empty()) {
		return;
	}
	const auto slug = QString::fromStdString(slugUtf8);
	const auto invoice = MTP_inputInvoiceSlug(MTP_string(slug));
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	_session->api().request(MTPpayments_GetPaymentForm(
		MTP_flags(0),
		invoice,
		MTPDataJSON()
	)).done([this, alive, capturedSession, slug](
			const MTPpayments_PaymentForm &result) {
		if (!*alive || _session != capturedSession || !_session) return;
		QJsonObject out;
		out[u"event"_q] = u"invoice_form"_q;
		out[u"ok"_q] = true;
		out[u"slug"_q] = slug;
		const auto sumPrices = [](const QVector<MTPLabeledPrice> &prices) {
			qint64 total = 0;
			for (const auto &p : prices) {
				total += static_cast<qint64>(p.data().vamount().v);
			}
			return total;
		};
		result.match([&](const MTPDpayments_paymentForm &d) {
			out[u"isStars"_q] = false;
			out[u"formId"_q] = QString::number(d.vform_id().v);
			out[u"botId"_q] = QString::number(d.vbot_id().v);
			out[u"title"_q] = qs(d.vtitle());
			out[u"description"_q] = qs(d.vdescription());
			out[u"url"_q] = qs(d.vurl());
			const auto &inv = d.vinvoice().data();
			out[u"currency"_q] = qs(inv.vcurrency());
			out[u"amount"_q] = sumPrices(inv.vprices().v);
		}, [&](const MTPDpayments_paymentFormStars &d) {
			out[u"isStars"_q] = true;
			out[u"formId"_q] = QString::number(d.vform_id().v);
			out[u"botId"_q] = QString::number(d.vbot_id().v);
			out[u"title"_q] = qs(d.vtitle());
			out[u"description"_q] = qs(d.vdescription());
			const auto &inv = d.vinvoice().data();
			out[u"currency"_q] = qs(inv.vcurrency());
			out[u"amount"_q] = sumPrices(inv.vprices().v);
		}, [&](const MTPDpayments_paymentFormStarGift &d) {
			out[u"isStars"_q] = true;
			out[u"formId"_q] = QString::number(d.vform_id().v);
			const auto &inv = d.vinvoice().data();
			out[u"currency"_q] = qs(inv.vcurrency());
			out[u"amount"_q] = sumPrices(inv.vprices().v);
		});
		PostJsonEvent("webapp_event", ToUtf8Json(out));
	}).fail([this, alive, capturedSession, slug](const MTP::Error &e) {
		if (!*alive || _session != capturedSession || !_session) return;
		QJsonObject out;
		out[u"event"_q] = u"invoice_form"_q;
		out[u"ok"_q] = false;
		out[u"slug"_q] = slug;
		out[u"error"_q] = e.type();
		PostJsonEvent("webapp_event", ToUtf8Json(out));
	}).send();
}

} // namespace FlutterBridge::detail

namespace FlutterBridge {

using detail::TryController;

void DispatchCreateForumTopic(
		int64_t peerIdRaw,
		std::string titleUtf8,
		int32_t colorId,
		int64_t iconEmojiId) {
	DispatchOnQtMain([peerIdRaw, titleUtf8 = std::move(titleUtf8), colorId, iconEmojiId] {
		if (auto *c = TryController()) c->CreateForumTopic(peerIdRaw, titleUtf8, colorId, iconEmojiId);
	});
}

void DispatchEditForumTopic(int64_t peerIdRaw, int64_t rootId, std::string jsonUtf8) {
	DispatchOnQtMain([peerIdRaw, rootId, jsonUtf8 = std::move(jsonUtf8)] {
		if (auto *c = TryController()) c->EditForumTopic(peerIdRaw, rootId, jsonUtf8);
	});
}

void DispatchPinForumTopic(int64_t peerIdRaw, int64_t rootId, bool pinned) {
	DispatchOnQtMain([peerIdRaw, rootId, pinned] {
		if (auto *c = TryController()) c->PinForumTopic(peerIdRaw, rootId, pinned);
	});
}

void DispatchDeleteForumTopic(int64_t peerIdRaw, int64_t rootId) {
	DispatchOnQtMain([peerIdRaw, rootId] {
		if (auto *c = TryController()) c->DeleteForumTopic(peerIdRaw, rootId);
	});
}

void DispatchLoadChatAdmin(int64_t peerIdRaw) {
	DispatchOnQtMain([peerIdRaw] {
		if (auto *c = TryController()) c->LoadChatAdmin(peerIdRaw);
	});
}

void DispatchUpdateChatAdmin(std::string jsonUtf8) {
	DispatchOnQtMain([jsonUtf8 = std::move(jsonUtf8)] {
		if (auto *c = TryController()) c->UpdateChatAdmin(jsonUtf8);
	});
}

void DispatchLoadChatParticipants(
		int64_t peerIdRaw,
		std::string filterUtf8,
		std::string queryUtf8) {
	DispatchOnQtMain([peerIdRaw, filterUtf8 = std::move(filterUtf8), queryUtf8 = std::move(queryUtf8)] {
		if (auto *c = TryController()) c->LoadChatParticipants(peerIdRaw, filterUtf8, queryUtf8);
	});
}

void DispatchCreatePoll(std::string jsonUtf8) {
	DispatchOnQtMain([jsonUtf8 = std::move(jsonUtf8)] {
		if (auto *c = TryController()) c->CreatePoll(jsonUtf8);
	});
}

void DispatchVotePoll(int64_t peerIdRaw, int64_t msgId, std::string optionsJsonUtf8) {
	DispatchOnQtMain([peerIdRaw, msgId, optionsJsonUtf8 = std::move(optionsJsonUtf8)] {
		if (auto *c = TryController()) c->VotePoll(peerIdRaw, msgId, optionsJsonUtf8);
	});
}

void DispatchClosePoll(int64_t peerIdRaw, int64_t msgId) {
	DispatchOnQtMain([peerIdRaw, msgId] {
		if (auto *c = TryController()) c->ClosePoll(peerIdRaw, msgId);
	});
}

void DispatchReloadPoll(int64_t peerIdRaw, int64_t msgId) {
	DispatchOnQtMain([peerIdRaw, msgId] {
		if (auto *c = TryController()) c->ReloadPoll(peerIdRaw, msgId);
	});
}

void DispatchLoadScheduled(int64_t peerIdRaw) {
	DispatchOnQtMain([peerIdRaw] {
		if (auto *c = TryController()) c->LoadScheduled(peerIdRaw);
	});
}

void DispatchSendScheduledNow(int64_t peerIdRaw, int64_t remoteMsgId) {
	DispatchOnQtMain([peerIdRaw, remoteMsgId] {
		if (auto *c = TryController()) c->SendScheduledNow(peerIdRaw, remoteMsgId);
	});
}

void DispatchDeleteScheduled(int64_t peerIdRaw, int64_t remoteMsgId) {
	DispatchOnQtMain([peerIdRaw, remoteMsgId] {
		if (auto *c = TryController()) c->DeleteScheduled(peerIdRaw, remoteMsgId);
	});
}

void DispatchSendScheduledText(
		int64_t peerIdRaw,
		std::string textUtf8,
		int64_t scheduleDate,
		int64_t replyToMsgId) {
	DispatchOnQtMain([peerIdRaw, textUtf8 = std::move(textUtf8), scheduleDate, replyToMsgId] {
		if (auto *c = TryController()) c->SendScheduledText(peerIdRaw, textUtf8, scheduleDate, replyToMsgId);
	});
}

void DispatchSaveDraft(
		int64_t peerIdRaw,
		std::string textUtf8,
		int64_t replyToMsgId,
		int64_t topicRootId) {
	DispatchOnQtMain([peerIdRaw, textUtf8 = std::move(textUtf8), replyToMsgId, topicRootId] {
		if (auto *c = TryController()) c->SaveDraft(peerIdRaw, textUtf8, replyToMsgId, topicRootId);
	});
}

void DispatchLoadStories(bool hidden) {
	DispatchOnQtMain([hidden] {
		if (auto *c = TryController()) c->LoadStories(hidden);
	});
}

void DispatchOpenPeerStories(int64_t peerIdRaw) {
	DispatchOnQtMain([peerIdRaw] {
		if (auto *c = TryController()) c->OpenPeerStories(peerIdRaw);
	});
}

void DispatchMarkStoryRead(int64_t peerIdRaw, int32_t storyId) {
	DispatchOnQtMain([peerIdRaw, storyId] {
		if (auto *c = TryController()) c->MarkStoryRead(peerIdRaw, storyId);
	});
}

void DispatchReactStory(int64_t peerIdRaw, int32_t storyId, std::string emojiUtf8) {
	DispatchOnQtMain([peerIdRaw, storyId, emojiUtf8 = std::move(emojiUtf8)] {
		if (auto *c = TryController()) c->ReactStory(peerIdRaw, storyId, emojiUtf8);
	});
}

void DispatchRequestStoryMedia(int64_t peerIdRaw, int32_t storyId) {
	DispatchOnQtMain([peerIdRaw, storyId] {
		if (auto *c = TryController()) c->RequestStoryMedia(peerIdRaw, storyId);
	});
}

void DispatchLoadMediaDevices() {
	DispatchOnQtMain([] {
		if (auto *c = TryController()) c->LoadMediaDevices();
	});
}

void DispatchSetMediaDevice(std::string kindUtf8, std::string deviceIdUtf8) {
	DispatchOnQtMain([kindUtf8 = std::move(kindUtf8), deviceIdUtf8 = std::move(deviceIdUtf8)] {
		if (auto *c = TryController()) c->SetMediaDevice(kindUtf8, deviceIdUtf8);
	});
}

void DispatchCallToggleCamera(bool enabled) {
	DispatchOnQtMain([enabled] {
		if (auto *c = TryController()) c->CallToggleCamera(enabled);
	});
}

void DispatchCallSetVolume(int32_t percent) {
	DispatchOnQtMain([percent] {
		if (auto *c = TryController()) c->CallSetVolume(percent);
	});
}

void DispatchJoinGroupCall(int64_t peerIdRaw) {
	DispatchOnQtMain([peerIdRaw] {
		if (auto *c = TryController()) c->JoinGroupCall(peerIdRaw);
	});
}

void DispatchGroupCallAction(std::string jsonUtf8) {
	DispatchOnQtMain([jsonUtf8 = std::move(jsonUtf8)] {
		if (auto *c = TryController()) c->GroupCallAction(jsonUtf8);
	});
}

void DispatchLoadAdminLog(
		int64_t peerIdRaw,
		std::string queryUtf8,
		int32_t filterMask,
		int64_t maxId) {
	DispatchOnQtMain([peerIdRaw, queryUtf8 = std::move(queryUtf8), filterMask, maxId] {
		if (auto *c = TryController()) {
			c->LoadAdminLog(peerIdRaw, queryUtf8, filterMask, maxId);
		}
	});
}

void DispatchLoadJoinRequests(
		int64_t peerIdRaw,
		std::string linkUtf8,
		std::string queryUtf8) {
	DispatchOnQtMain([peerIdRaw, linkUtf8 = std::move(linkUtf8), queryUtf8 = std::move(queryUtf8)] {
		if (auto *c = TryController()) {
			c->LoadJoinRequests(peerIdRaw, linkUtf8, queryUtf8);
		}
	});
}

void DispatchProcessJoinRequest(
		int64_t peerIdRaw,
		int64_t userIdRaw,
		std::string linkUtf8,
		bool approve,
		bool all) {
	DispatchOnQtMain([peerIdRaw, userIdRaw, linkUtf8 = std::move(linkUtf8), approve, all] {
		if (auto *c = TryController()) {
			c->ProcessJoinRequest(peerIdRaw, userIdRaw, linkUtf8, approve, all);
		}
	});
}

void DispatchLoadForumDefaultIcons() {
	DispatchOnQtMain([] {
		if (auto *c = TryController()) c->LoadForumDefaultIcons();
	});
}

void DispatchLoadSimilarChannels(int64_t peerIdRaw) {
	DispatchOnQtMain([peerIdRaw] {
		if (auto *c = TryController()) c->LoadSimilarChannels(peerIdRaw);
	});
}

void DispatchLoadChannelStats(int64_t peerIdRaw) {
	DispatchOnQtMain([peerIdRaw] {
		if (auto *c = TryController()) c->LoadChannelStats(peerIdRaw);
	});
}

void DispatchSendWebAppData(
		int64_t botPeerIdRaw,
		std::string buttonTextUtf8,
		std::string dataUtf8) {
	DispatchOnQtMain([botPeerIdRaw, buttonTextUtf8 = std::move(buttonTextUtf8), dataUtf8 = std::move(dataUtf8)] {
		if (auto *c = TryController()) {
			c->SendWebAppData(botPeerIdRaw, buttonTextUtf8, dataUtf8);
		}
	});
}

void DispatchOpenWebAppInvoice(std::string slugUtf8) {
	DispatchOnQtMain([slugUtf8 = std::move(slugUtf8)] {
		if (auto *c = TryController()) c->OpenWebAppInvoice(slugUtf8);
	});
}

} // namespace FlutterBridge
