#include "flutter_bridge/bridge_controller.h"

#include "base/random.h"
#include "data/data_photo.h"
#include "data/data_photo_media.h"
#include "history/history.h"
#include "history/history_item.h"
#include "history/history_item_components.h"
#include "storage/storage_account.h"

namespace FlutterBridge::detail {

namespace {

using R = ChatRestriction;
using A = ChatAdminRight;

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
	if (!peer || !peer->isForum()) {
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
	}).fail([this, alive](const MTP::Error &error) {
		if (!*alive) return;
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
	if (flags == Flag(0)) {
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
		if (!*alive || _session != capturedSession) return;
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
	if (!peer || !peer->isForum()) {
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
	}).fail([this, alive](const MTP::Error &error) {
		if (!*alive) return;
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
			if (!*alive || _session != capturedSession) return;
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

	const auto emitSnapshot = [this, peer, channel, chat] {
		QJsonObject out;
		out[u"peerId"_q] = QString::number(peer->id.value);
		out[u"title"_q] = peer->name();
		out[u"about"_q] = peer->about();
		out[u"isChannel"_q] = (channel && !channel->isMegagroup());
		out[u"isMegagroup"_q] = (channel && channel->isMegagroup());
		out[u"isBasicGroup"_q] = (chat != nullptr);
		out[u"slowMode"_q] = channel ? channel->slowmodeSeconds() : 0;
		out[u"membersCount"_q] = channel
			? channel->membersCount()
			: (chat ? chat->count : 0);
		out[u"canEditInfo"_q] = channel
			? channel->canEditInformation()
			: (chat ? chat->canEditInformation() : false);
		out[u"canManageAdmins"_q] = channel
			? channel->canAddAdmins()
			: (chat ? chat->amCreator() : false);
		out[u"canBanUsers"_q] = channel
			? channel->canBanMembers()
			: (chat ? chat->amCreator() : false);
		out[u"canInvite"_q] = channel
			? channel->canAddMembers()
			: (chat ? chat->canAddMembers() : false);
		const auto defRights = channel
			? channel->defaultRestrictions()
			: (chat ? chat->defaultRestrictions() : ChatRestrictions());
		out[u"defaultRightsMask"_q] = static_cast<qint64>(
			EncodeDefaultRestrictions(defRights));

		QJsonArray linksArr;
		const auto &links = _session->api().inviteLinks().myLinks(peer);
		for (const auto &l : links.links) {
			linksArr.append(SerializeInviteLink(l));
		}
		out[u"inviteLinks"_q] = linksArr;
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
		_session->api().request(MTPchannels_GetParticipants(
			channel->inputChannel(),
			filter,
			MTP_int(0),
			MTP_int(100),
			MTP_long(0)
		)).done([this, alive, capturedSession, channel, peerIdRaw, filterStr](
				const MTPchannels_ChannelParticipants &result) {
			if (!*alive || _session != capturedSession || !_session) return;
			QJsonArray arr;
			result.match([&](const MTPDchannels_channelParticipants &data) {
				const auto parsed = Api::ChatParticipants::Parse(channel, data);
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
		for (const auto &user : chat->participants) {
			const bool isCreator = (chat->creator == user->id);
			const bool isAdmin = chat->admins.contains(user);
			if (filterStr == u"admins"_q && !isCreator && !isAdmin) continue;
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
	if (!peer) {
		return;
	}
	auto *channel = peer->asChannel();
	auto *chat = peer->asChat();
	const auto alive = _aliveToken;
	auto *capturedSession = _session;

	const auto report = [this, alive, capturedSession, action, peerIdRaw](
			bool ok,
			const QString &err = {}) {
		if (!*alive || _session != capturedSession) return;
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
		const auto about = o.value(u"about"_q).toString();
		_session->api().request(MTPmessages_EditChatAbout(
			peer->input(),
			MTP_string(about)
		)).done([this, capturedSession, alive, peer, about, report](const MTPBool &) {
			if (!*alive || _session != capturedSession || !_session) return;
			peer->setAbout(about);
			report(true);
		}).fail([this, capturedSession, alive, peer, about, report](const MTP::Error &e) {
			if (!*alive || _session != capturedSession || !_session) return;
			if (e.type() == u"CHAT_ABOUT_NOT_MODIFIED"_q) {
				peer->setAbout(about);
				report(true);
			} else {
				report(false, e.type());
			}
		}).send();
	} else if (action == u"set_slow_mode"_q && channel) {
		const int seconds = o.value(u"seconds"_q).toInt(0);
		_session->api().request(MTPchannels_ToggleSlowMode(
			channel->inputChannel(),
			MTP_int(seconds)
		)).done([this, capturedSession, alive, channel, seconds, report](const MTPUpdates &r) {
			if (!*alive || _session != capturedSession || !_session) return;
			capturedSession->api().applyUpdates(r);
			channel->setSlowmodeSeconds(seconds);
			report(true);
		}).fail([this, capturedSession, alive, channel, seconds, report](const MTP::Error &e) {
			if (!*alive || _session != capturedSession || !_session) return;
			if (e.type() == u"CHAT_NOT_MODIFIED"_q) {
				channel->setSlowmodeSeconds(seconds);
				report(true);
			} else {
				report(false, e.type());
			}
		}).send();
	} else if (action == u"set_default_rights"_q) {
		const auto mask = static_cast<int64_t>(
			o.value(u"defaultRightsMask"_q).toDouble(0));
		const auto rights = DecodeDefaultRestrictions(mask);
		_session->api().request(MTPmessages_EditChatDefaultBannedRights(
			peer->input(),
			RestrictionsToMTP({ rights, 0 })
		)).done([this, capturedSession, alive, channel, chat, rights, report](const MTPUpdates &r) {
			if (!*alive || _session != capturedSession || !_session) return;
			capturedSession->api().applyUpdates(r);
			if (channel) channel->setDefaultRestrictions(rights);
			if (chat) chat->setDefaultRestrictions(rights);
			report(true);
		}).fail([this, capturedSession, alive, channel, chat, rights, report](const MTP::Error &e) {
			if (!*alive || _session != capturedSession || !_session) return;
			if (e.type() == u"CHAT_NOT_MODIFIED"_q) {
				if (channel) channel->setDefaultRestrictions(rights);
				if (chat) chat->setDefaultRestrictions(rights);
				report(true);
			} else {
				report(false, e.type());
			}
		}).send();
	} else if (action == u"ban_member"_q && channel) {
		const auto userIdRaw = o.value(u"userPeerId"_q).toString().toULongLong();
		if (auto *target = _session->data().peerLoaded(PeerId(userIdRaw))) {
			_session->api().chatParticipants().kick(
				channel,
				target,
				ChatRestrictionsInfo());
			report(true);
		}
	} else if (action == u"kick_member"_q) {
		const auto userIdRaw = o.value(u"userPeerId"_q).toString().toULongLong();
		if (auto *target = _session->data().peerLoaded(PeerId(userIdRaw))) {
			if (channel) {
				_session->api().chatParticipants().kick(
					channel,
					target,
					ChatRestrictionsInfo());
			} else if (chat) {
				_session->api().chatParticipants().kick(chat, target);
			}
			report(true);
		}
	} else if (action == u"unban_member"_q && channel) {
		const auto userIdRaw = o.value(u"userPeerId"_q).toString().toULongLong();
		if (auto *target = _session->data().peerLoaded(PeerId(userIdRaw))) {
			_session->api().chatParticipants().unblock(channel, target);
			report(true);
		}
	} else if (action == u"set_admin"_q) {
		const auto userIdRaw = o.value(u"userPeerId"_q).toString().toULongLong();
		const bool isAdmin = o.value(u"isAdmin"_q).toBool(true);
		const auto rank = o.value(u"rank"_q).toString().trimmed();
		auto *target = _session->data().peerLoaded(PeerId(userIdRaw));
		auto *user = target ? target->asUser() : nullptr;
		if (!user) return;
		if (channel) {
			ChatAdminRights flags;
			if (isAdmin) {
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
			using Flag = MTPchannels_EditAdmin::Flag;
			const bool hasRank = !rank.isEmpty();
			_session->api().request(MTPchannels_EditAdmin(
				MTP_flags(hasRank ? Flag::f_rank : Flag(0)),
				channel->inputChannel(),
				user->inputUser(),
				AdminRightsToMTP(ChatAdminRightsInfo(flags)),
				hasRank ? MTP_string(rank) : MTPstring()
			)).done([this, capturedSession, alive, channel, user, flags, rank, report](const MTPUpdates &r) {
				if (!*alive || _session != capturedSession || !_session) return;
				capturedSession->api().applyUpdates(r);
				channel->applyEditAdmin(
					user,
					ChatAdminRightsInfo(),
					ChatAdminRightsInfo(flags),
					rank);
				report(true);
			}).fail([report](const MTP::Error &e) {
				report(false, e.type());
			}).send();
		} else if (chat) {
			_session->api().request(MTPmessages_EditChatAdmin(
				chat->inputChat(),
				user->inputUser(),
				MTP_bool(isAdmin)
			)).done([this, capturedSession, alive, chat, user, isAdmin, report](const MTPBool &) {
				if (!*alive || _session != capturedSession || !_session) return;
				chat->applyEditAdmin(user, isAdmin);
				report(true);
			}).fail([report](const MTP::Error &e) {
				report(false, e.type());
			}).send();
		}
	} else if (action == u"create_invite"_q) {
		Api::CreateInviteLinkArgs args{
			.peer = peer,
			.done = [report](Api::InviteLink) { report(true); },
			.label = o.value(u"label"_q).toString().trimmed(),
			.usageLimit = o.value(u"usageLimit"_q).toInt(0),
			.requestApproval = o.value(u"requestApproval"_q).toBool(false),
		};
		_session->api().inviteLinks().create(args);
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
	// Api::Polls::create invokes done/fail unconditionally without null checks.
	_session->api().polls().create(
		data,
		TextWithEntities(),
		action,
		[this, alive] {
			if (!*alive) return;
			QJsonObject out;
			out[u"ok"_q] = true;
			out[u"action"_q] = u"create_poll"_q;
			PostJsonEvent("wave4_action_result", ToUtf8Json(out));
		},
		[this, alive](bool) {
			if (!*alive) return;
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
	if (!peer) {
		return;
	}
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	_session->api().request(MTPmessages_SendScheduledMessages(
		peer->input(),
		MTP_vector<MTPint>(1, MTP_int(remoteMsgId))
	)).done([this, alive, capturedSession, peer](const MTPUpdates &r) {
		if (!*alive || _session != capturedSession) return;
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
	if (!peer) {
		return;
	}
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	_session->api().request(MTPmessages_DeleteScheduledMessages(
		peer->input(),
		MTP_vector<MTPint>(1, MTP_int(remoteMsgId))
	)).done([this, alive, capturedSession, peer](const MTPUpdates &r) {
		if (!*alive || _session != capturedSession) return;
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
	const auto text = QString::fromStdString(textUtf8).trimmed();
	if (text.isEmpty() || scheduleDate <= 0) {
		return;
	}
	auto *peer = _session->data().peerLoaded(
		PeerId(static_cast<uint64>(peerIdRaw)));
	if (!peer) {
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
			if (!*alive || _session != capturedSession) return;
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
					if (!*alive || _session != capturedSession) return;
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
	if (FlutterBridge::AyuShouldSuppressRead()) {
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
	if (!call) {
		QJsonObject off;
		off[u"active"_q] = false;
		PostJsonEvent("group_call_state", ToUtf8Json(off));
		return;
	}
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
		call->isSharingCameraValue()
	) | rpl::on_next([this](
			Calls::GroupCall::State,
			Calls::MuteState,
			bool) {
		EmitGroupCallState();
	}, _groupCallLifetime);

	call->real() | rpl::on_next([this](not_null<Data::GroupCall*> real) {
		_groupCallRealLifetime.destroy();
		real->requestParticipants();
		real->titleValue() | rpl::on_next([this](const QString &) {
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
	out[u"canManage"_q] = call->canManage();
	out[u"participantsCount"_q] = real ? real->fullCount() : 0;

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
	}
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

} // namespace FlutterBridge
