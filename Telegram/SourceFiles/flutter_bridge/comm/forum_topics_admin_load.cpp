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
#include "flutter_bridge/comm/comm_internal.h"

namespace FlutterBridge::detail {

namespace {

using R = ChatRestriction;
using A = ChatAdminRight;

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

} // namespace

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
		}).fail([this, alive, capturedSession, peerIdRaw, filterStr](
				const MTP::Error &error) {
			if (!*alive || _session != capturedSession) {
				return;
			}
			QJsonObject out;
			out[u"peerId"_q] = QString::number(static_cast<qulonglong>(peerIdRaw));
			out[u"filter"_q] = filterStr;
			out[u"participants"_q] = QJsonArray();
			out[u"error"_q] = error.type();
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

} // namespace FlutterBridge::detail
