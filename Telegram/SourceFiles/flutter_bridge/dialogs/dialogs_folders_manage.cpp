#include "flutter_bridge/bridge_controller.h"
#include "flutter_bridge/dialogs/dialogs_internal.h"

#include "api/api_chat_filters.h"
#include "data/business/data_business_common.h"
#include "data/data_birthday.h"
#include "data/data_saved_messages.h"
#include "data/data_saved_music.h"
#include "data/data_saved_sublist.h"
#include "history/history_unread_things.h"
#include "info/profile/info_profile_values.h"
#include "ui/chat/chat_style.h"
#include "ui/filter_icons.h"

#include <QDateTime>
#include <QHash>
#include <QLocale>
#include <QPair>
#include <QSet>
#include <QTimeZone>

#include <cmath>

namespace FlutterBridge::detail {

namespace {

QString FilterEmojiFromIconInput(const QString &icon) {
	using Icon = Ui::FilterIcon;
	struct Mapping {
		QStringView key;
		Icon icon;
	};
	static const Mapping kMap[] = {
		{ u"filter_all", Icon::All },
		{ u"filter_private", Icon::Private },
		{ u"filter_group", Icon::Groups },
		{ u"filter_groups", Icon::Groups },
		{ u"filter_channels", Icon::Channels },
		{ u"filter_bots", Icon::Bots },
		{ u"filter_unread", Icon::Unread },
		{ u"filter_unmuted", Icon::Unmuted },
		{ u"filter_custom", Icon::Custom },
		{ u"filter_cat", Icon::Cat },
		{ u"filter_book", Icon::Book },
		{ u"filter_money", Icon::Money },
		{ u"filter_game", Icon::Game },
		{ u"filter_light", Icon::Light },
		{ u"filter_like", Icon::Like },
		{ u"filter_note", Icon::Note },
		{ u"filter_palette", Icon::Palette },
		{ u"filter_travel", Icon::Travel },
		{ u"filter_sport", Icon::Sport },
		{ u"filter_favorite", Icon::Favorite },
		{ u"filter_study", Icon::Study },
		{ u"filter_airplane", Icon::Airplane },
		{ u"filter_crown", Icon::Crown },
		{ u"filter_flower", Icon::Flower },
		{ u"filter_home", Icon::Home },
		{ u"filter_love", Icon::Love },
		{ u"filter_mask", Icon::Mask },
		{ u"filter_party", Icon::Party },
		{ u"filter_trade", Icon::Trade },
		{ u"filter_work", Icon::Work },
		{ u"filter_setup", Icon::Setup },
		{ u"settings", Icon::Setup },
	};
	for (const auto &m : kMap) {
		if (icon == m.key) {
			return Ui::LookupFilterIcon(m.icon).emoji;
		}
	}
	if (icon.startsWith(u"filter_"_q)) {
		return QString();
	}
	return icon;
}

} // namespace

void CoreBridgeController::LoadFolders() {
	if (!_session) {
		return;
	}
	_session->data().chatsFilters().reload();
	EmitFoldersDetail();
}

void CoreBridgeController::SaveFolder(const std::string &jsonUtf8) {
	if (!_session) {
		return;
	}
	const auto doc = QJsonDocument::fromJson(
		QByteArray::fromStdString(jsonUtf8));
	if (!doc.isObject()) {
		return;
	}
	const auto o = doc.object();
	auto filterId = static_cast<FilterId>(o.value(u"id"_q).toInt(0));
	const auto titleStr = o.value(u"title"_q).toString().trimmed();
	if (titleStr.isEmpty()) {
		return;
	}
	auto iconEmoji = FilterEmojiFromIconInput(o.value(u"icon"_q).toString());
	using Flag = Data::ChatFilter::Flag;
	Data::ChatFilter::Flags flags;
	if (o.value(u"contacts"_q).toBool()) flags |= Flag::Contacts;
	if (o.value(u"nonContacts"_q).toBool()) flags |= Flag::NonContacts;
	if (o.value(u"groups"_q).toBool()) flags |= Flag::Groups;
	if (o.value(u"channels"_q).toBool()) flags |= Flag::Channels;
	if (o.value(u"bots"_q).toBool()) flags |= Flag::Bots;
	if (o.value(u"excludeMuted"_q).toBool()) flags |= Flag::NoMuted;
	if (o.value(u"excludeRead"_q).toBool()) flags |= Flag::NoRead;
	if (o.value(u"excludeArchived"_q).toBool()) flags |= Flag::NoArchived;

	auto &filters = _session->data().chatsFilters();
	base::flat_set<not_null<History*>> always;
	std::vector<not_null<History*>> pinned;
	base::flat_set<not_null<History*>> never;
	std::optional<uint8> colorIndex;

	if (filterId > 0) {
		for (const auto &existing : filters.list()) {
			if (existing.id() == filterId) {
				always = existing.always();
				pinned = existing.pinned();
				never = existing.never();
				colorIndex = existing.colorIndex();
				if (iconEmoji.isEmpty()) {
					iconEmoji = existing.iconEmoji();
				}
				break;
			}
		}
	} else {
		FilterId candidate = 2;
		while (true) {
			bool used = false;
			for (const auto &existing : filters.list()) {
				if (existing.id() == candidate) {
					used = true;
					break;
				}
			}
			if (!used) {
				break;
			}
			++candidate;
		}
		filterId = candidate;
	}

	const auto parsePeerSet = [&](const QJsonValue &val) {
		base::flat_set<not_null<History*>> result;
		for (const auto &item : val.toArray()) {
			bool ok = false;
			const auto rawId = item.toString().toULongLong(&ok);
			if (!ok || rawId == 0) {
				continue;
			}
			if (auto *peer = _session->data().peerLoaded(PeerId(rawId))) {
				result.emplace(_session->data().history(peer));
			}
		}
		return result;
	};
	if (o.contains(u"includePeerIds"_q)
			&& o.value(u"includePeerIds"_q).isArray()) {
		always = parsePeerSet(o.value(u"includePeerIds"_q));
	}
	if (o.contains(u"excludePeerIds"_q)
			&& o.value(u"excludePeerIds"_q).isArray()) {
		never = parsePeerSet(o.value(u"excludePeerIds"_q));
	}
	if (always.empty() && !(flags & (Flag::Contacts
			| Flag::NonContacts
			| Flag::Groups
			| Flag::Channels
			| Flag::Bots))) {
		flags |= Flag::Contacts
			| Flag::NonContacts
			| Flag::Groups
			| Flag::Channels
			| Flag::Bots;
	}

	if (o.contains(u"colorIndex"_q)) {
		const auto ci = o.value(u"colorIndex"_q).toInt(-1);
		if (ci >= 0 && ci <= 255) {
			colorIndex = static_cast<uint8>(ci);
		} else {
			colorIndex = std::nullopt;
		}
	}

	Data::ChatFilterTitle title;
	title.text = TextWithEntities{ titleStr, {} };
	title.isStatic = false;
	const auto filter = Data::ChatFilter(
		filterId,
		title,
		iconEmoji,
		colorIndex,
		flags,
		std::move(always),
		std::move(pinned),
		std::move(never)).withColorIndex(colorIndex);
	filters.set(filter);

	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	_session->api().request(MTPmessages_UpdateDialogFilter(
		MTP_flags(MTPmessages_UpdateDialogFilter::Flag::f_filter),
		MTP_int(filterId),
		filter.tl()
	)).done([this, alive, capturedSession] {
		if (*alive && _session == capturedSession && _session) {
			EmitFoldersAndDialogs();
			EmitFoldersDetail();
		}
	}).fail([this, alive, capturedSession](const MTP::Error &) {
		if (*alive && _session == capturedSession && _session) {
			_session->data().chatsFilters().reload();
			EmitFoldersAndDialogs();
			EmitFoldersDetail();
		}
	}).send();
	EmitFoldersAndDialogs();
	EmitFoldersDetail();
}

void CoreBridgeController::DeleteFolder(int32_t filterIdRaw) {
	if (!_session || filterIdRaw <= 0) {
		return;
	}
	const auto filterId = static_cast<FilterId>(filterIdRaw);
	_session->data().chatsFilters().remove(filterId);
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	_session->api().request(MTPmessages_UpdateDialogFilter(
		MTP_flags(MTPmessages_UpdateDialogFilter::Flag(0)),
		MTP_int(filterId),
		MTPDialogFilter()
	)).done([this, alive, capturedSession] {
		if (*alive && _session == capturedSession && _session) {
			EmitFoldersAndDialogs();
			EmitFoldersDetail();
		}
	}).fail([this, alive, capturedSession](const MTP::Error &) {
		if (*alive && _session == capturedSession && _session) {
			_session->data().chatsFilters().reload();
			EmitFoldersAndDialogs();
			EmitFoldersDetail();
		}
	}).send();
	EmitFoldersAndDialogs();
	EmitFoldersDetail();
}

void CoreBridgeController::LoadContacts() {
	if (!_session) {
		return;
	}
	_session->api().requestContacts();
	EmitContactsList();
}

void CoreBridgeController::CreateGroup(const std::string &jsonUtf8) {
	if (!_session) {
		return;
	}
	const auto doc = QJsonDocument::fromJson(
		QByteArray::fromStdString(jsonUtf8));
	if (!doc.isObject()) {
		return;
	}
	const auto o = doc.object();
	const auto title = o.value(u"title"_q).toString().trimmed();
	const auto peerIdsArr = o.value(u"peerIds"_q).toArray();
	if (title.isEmpty()) {
		return;
	}
	QVector<MTPInputUser> inputs;
	for (const auto &v : peerIdsArr) {
		const auto raw = static_cast<uint64>(v.toString().toULongLong());
		if (raw == 0) {
			continue;
		}
		if (auto *peer = _session->data().peerLoaded(PeerId(raw))) {
			if (auto *user = peer->asUser(); user && PeerInputValid(user)) {
				inputs.push_back(user->inputUser());
			}
		}
	}
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	_session->api().request(MTPmessages_CreateChat(
		MTP_flags(MTPmessages_CreateChat::Flags(0)),
		MTP_vector<MTPInputUser>(std::move(inputs)),
		MTP_string(title),
		MTP_int(0)
	)).done([this, alive, capturedSession](
			const MTPmessages_InvitedUsers &result) {
		if (!*alive || _session != capturedSession || !_session) {
			return;
		}
		const auto &updates = result.data().vupdates();
		_session->api().applyUpdates(updates);
		PeerId createdId;
		const QVector<MTPChat> *chats = nullptr;
		if (updates.type() == mtpc_updates) {
			chats = &updates.c_updates().vchats().v;
		} else if (updates.type() == mtpc_updatesCombined) {
			chats = &updates.c_updatesCombined().vchats().v;
		}
		if (chats && !chats->isEmpty()
				&& chats->front().type() == mtpc_chat) {
			const auto chat = _session->data().chat(
				chats->front().c_chat().vid());
			createdId = chat->id;
		}
		QJsonObject out;
		out[u"ok"_q] = true;
		out[u"peerId"_q] = QString::number(createdId.value);
		PostJsonEvent("chat_created", ToUtf8Json(out));
		EmitFoldersAndDialogs();
		if (createdId) {
			OpenChat(static_cast<int64_t>(createdId.value));
			QJsonObject act;
			act[u"peerId"_q] = QString::number(createdId.value);
			PostJsonEvent("chat_activated", ToUtf8Json(act));
		}
	}).fail([this, alive, capturedSession](const MTP::Error &error) {
		if (!*alive || _session != capturedSession || !_session) {
			return;
		}
		QJsonObject err;
		err[u"ok"_q] = false;
		err[u"error"_q] = error.type();
		PostJsonEvent("chat_created", ToUtf8Json(err));
	}).send();
}

void CoreBridgeController::CreateChannel(const std::string &jsonUtf8) {
	if (!_session) {
		return;
	}
	const auto doc = QJsonDocument::fromJson(
		QByteArray::fromStdString(jsonUtf8));
	if (!doc.isObject()) {
		return;
	}
	const auto o = doc.object();
	const auto title = o.value(u"title"_q).toString().trimmed();
	const auto about = o.value(u"about"_q).toString().trimmed();
	const auto isGroup = o.value(u"isGroup"_q).toBool(false);
	const auto isForum = o.value(u"isForum"_q).toBool(false);
	if (title.isEmpty()) {
		return;
	}
	using Flag = MTPchannels_CreateChannel::Flag;
	const auto flags = isGroup
		? (Flag::f_megagroup | (isForum ? Flag::f_forum : Flag(0)))
		: Flag::f_broadcast;
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	_session->api().request(MTPchannels_CreateChannel(
		MTP_flags(flags),
		MTP_string(title),
		MTP_string(about),
		MTPInputGeoPoint(),
		MTPstring(),
		MTP_int(0)
	)).done([this, alive, capturedSession](const MTPUpdates &updates) {
		if (!*alive || _session != capturedSession || !_session) {
			return;
		}
		_session->api().applyUpdates(updates);
		PeerId createdId;
		const QVector<MTPChat> *chats = nullptr;
		if (updates.type() == mtpc_updates) {
			chats = &updates.c_updates().vchats().v;
		} else if (updates.type() == mtpc_updatesCombined) {
			chats = &updates.c_updatesCombined().vchats().v;
		}
		if (chats && !chats->isEmpty()
				&& chats->front().type() == mtpc_channel) {
			const auto channel = _session->data().channel(
				chats->front().c_channel().vid());
			createdId = channel->id;
		}
		QJsonObject out;
		out[u"ok"_q] = true;
		out[u"peerId"_q] = QString::number(createdId.value);
		PostJsonEvent("chat_created", ToUtf8Json(out));
		EmitFoldersAndDialogs();
		if (createdId) {
			OpenChat(static_cast<int64_t>(createdId.value));
			QJsonObject act;
			act[u"peerId"_q] = QString::number(createdId.value);
			PostJsonEvent("chat_activated", ToUtf8Json(act));
		}
	}).fail([this, alive, capturedSession](const MTP::Error &error) {
		if (!*alive || _session != capturedSession || !_session) {
			return;
		}
		QJsonObject err;
		err[u"ok"_q] = false;
		err[u"error"_q] = error.type();
		PostJsonEvent("chat_created", ToUtf8Json(err));
	}).send();
}

void CoreBridgeController::EmitFoldersDetail() {
	if (!_session) {
		return;
	}
	QJsonArray arr;
	using Flag = Data::ChatFilter::Flag;
	for (const auto &f : _session->data().chatsFilters().list()) {
		if (f.id() == 0) {
			continue;
		}
		const auto flags = f.flags();
		QJsonObject o;
		o[u"id"_q] = static_cast<int>(f.id());
		o[u"title"_q] = f.titleText().text;
		o[u"icon"_q] = FilterIconKey(f);
		o[u"iconEmoji"_q] = f.iconEmoji();
		o[u"colorIndex"_q] = f.colorIndex()
			? static_cast<int>(*f.colorIndex())
			: -1;
		o[u"contacts"_q] = static_cast<bool>(flags & Flag::Contacts);
		o[u"nonContacts"_q] = static_cast<bool>(flags & Flag::NonContacts);
		o[u"groups"_q] = static_cast<bool>(flags & Flag::Groups);
		o[u"channels"_q] = static_cast<bool>(flags & Flag::Channels);
		o[u"bots"_q] = static_cast<bool>(flags & Flag::Bots);
		o[u"excludeMuted"_q] = static_cast<bool>(flags & Flag::NoMuted);
		o[u"excludeRead"_q] = static_cast<bool>(flags & Flag::NoRead);
		o[u"excludeArchived"_q] = static_cast<bool>(flags & Flag::NoArchived);
		const auto serializeFolderPeer = [](not_null<History*> history) {
			auto *peer = history->peer.get();
			QJsonObject po;
			po[u"peerId"_q] = QString::number(peer->id.value);
			po[u"title"_q] = peer->isSelf() ? u"Saved Messages"_q : peer->name();
			po[u"peerKind"_q] = PeerKindString(peer);
			po[u"isSelf"_q] = peer->isSelf();
			po[u"isForum"_q] = peer->isForum();
			po[u"colorIndex"_q] = static_cast<int>(peer->colorIndex());
			po[u"initials"_q] = PeerInitials(peer->name());
			po[u"hasAvatar"_q] = peer->hasUserpic();
			return po;
		};
		QJsonArray includePeerIds;
		QJsonArray includePeers;
		for (const auto &history : f.always()) {
			includePeerIds.append(QString::number(history->peer->id.value));
			includePeers.append(serializeFolderPeer(history));
		}
		QJsonArray excludePeerIds;
		QJsonArray excludePeers;
		for (const auto &history : f.never()) {
			excludePeerIds.append(QString::number(history->peer->id.value));
			excludePeers.append(serializeFolderPeer(history));
		}
		o[u"includeCount"_q] = static_cast<int>(f.always().size());
		o[u"excludeCount"_q] = static_cast<int>(f.never().size());
		o[u"includePeerIds"_q] = includePeerIds;
		o[u"excludePeerIds"_q] = excludePeerIds;
		o[u"includePeers"_q] = includePeers;
		o[u"excludePeers"_q] = excludePeers;
		arr.append(o);
	}
	QJsonObject out;
	out[u"folders"_q] = arr;
	PostJsonEvent("folders_detail", ToUtf8Json(out));
}

void CoreBridgeController::EmitContactsList() {
	if (!_session) {
		return;
	}
	QJsonArray arr;
	const auto now = base::unixtime::now();
	int count = 0;
	for (const auto &row : _session->data().contactsList()->all()) {
		if (count >= 400) {
			break;
		}
		const auto peer = row->key().peer();
		if (!peer) {
			continue;
		}
		const auto user = peer->asUser();
		if (!user || user->isSelf()) {
			continue;
		}
		QJsonObject o;
		o[u"peerId"_q] = QString::number(user->id.value);
		o[u"name"_q] = user->name();
		o[u"username"_q] = user->username();
		o[u"isOnline"_q] = Data::IsUserOnline(user, now);
		o[u"onlineText"_q] = user->isBot()
			? u"Bot"_q
			: Data::OnlineText(user, now);
		o[u"colorIndex"_q] = static_cast<int>(user->colorIndex());
		o[u"initials"_q] = PeerInitials(user->name());
		o[u"hasAvatar"_q] = user->hasUserpic();
		arr.append(o);
		count++;
	}
	QJsonObject out;
	out[u"contacts"_q] = arr;
	PostJsonEvent("contacts_list", ToUtf8Json(out));
}

void CoreBridgeController::LoadForumTopics(int64_t peerIdRaw) {
	if (!_session || peerIdRaw == 0) {
		return;
	}
	const auto peerId = PeerId(static_cast<uint64>(peerIdRaw));
	auto *peer = _session->data().peerLoaded(peerId);
	if (!peer || !peer->isForum()) {
		return;
	}
	auto *forum = peer->forum();
	if (!forum) {
		return;
	}
	_forumTopicsLifetime.destroy();
	_forumTopicsTimer.cancel();
	_activeForumPeerId = peerId;
	forum->requestTopics();
	forum->chatsListChanges(
	) | rpl::on_next([this] {
		ScheduleForumTopicsEmit();
	}, _forumTopicsLifetime);
	_session->changes().historyUpdates(
		_session->data().history(peer),
		Data::HistoryUpdate::Flag::UnreadView
			| Data::HistoryUpdate::Flag::MessageSent
	) | rpl::on_next([this](const Data::HistoryUpdate &) {
		ScheduleForumTopicsEmit();
	}, _forumTopicsLifetime);
	_session->changes().topicUpdates(
		Data::TopicUpdate::Flag::UnreadView
			| Data::TopicUpdate::Flag::UnreadMentions
			| Data::TopicUpdate::Flag::UnreadReactions
			| Data::TopicUpdate::Flag::Notifications
			| Data::TopicUpdate::Flag::Title
			| Data::TopicUpdate::Flag::IconId
			| Data::TopicUpdate::Flag::ColorId
			| Data::TopicUpdate::Flag::Closed
	) | rpl::on_next([this, peerId](const Data::TopicUpdate &update) {
		if (update.topic->peer()->id == peerId) {
			ScheduleForumTopicsEmit();
		}
	}, _forumTopicsLifetime);
	EmitForumTopics(peerId);
}

void CoreBridgeController::EmitForumTopics(PeerId peerId) {
	if (!_session || !peerId) {
		return;
	}
	auto *peer = _session->data().peerLoaded(peerId);
	auto *forum = peer ? peer->forum() : nullptr;
	if (!forum) {
		return;
	}
	QJsonArray arr;
	// Keep warm budget below kMaxCustomEmojiCache (72) to avoid LRU churn.
	int customEmojiWarmBudget = 48;
	for (const auto &row : forum->topicsList()->indexed()->all()) {
		Data::ForumTopic *topic = row->topic();
		if (!topic || topic->dying()) {
			continue;
		}
		QJsonObject o;
		o[u"rootId"_q] = QString::number(topic->rootId().bare);
		o[u"title"_q] = topic->title();
		o[u"colorId"_q] = topic->colorId();
		o[u"iconId"_q] = QString::number(static_cast<qulonglong>(topic->iconId()));
		o[u"messagesCount"_q] = LookupTopicMessageCount(_session, topic);
		o[u"link"_q] = Info::Profile::TopicLink(topic, true);
		o[u"creatorId"_q] = QString::number(topic->creatorId().value);
		o[u"creationDate"_q] = static_cast<qint64>(topic->creationDate());
		if (topic->iconId() != 0 && customEmojiWarmBudget > 0) {
			const auto docId = static_cast<DocumentId>(topic->iconId());
			if (!_customEmojiEntries.contains(docId)) {
				customEmojiWarmBudget--;
			}
			RequestCustomEmoji(static_cast<int64_t>(docId), 28);
		}
		o[u"isGeneral"_q] = topic->isGeneral();
		o[u"closed"_q] = topic->closed();
		o[u"hidden"_q] = topic->hidden();
		o[u"isPinned"_q] = row->entry()->isPinnedDialog(FilterId(0));
		const auto replies = topic->replies();
		const auto inboxReadTill = replies ? replies->inboxReadTillId() : MsgId(0);
		const auto unread = topic->chatListUnreadState();
		int unreadCount = replies
			? (inboxReadTill > 1
				? replies->displayedUnreadCount()
				: (replies->unreadCountKnown()
					? replies->unreadCountCurrent()
					: unread.messages))
			: unread.messages;
		if (unreadCount <= 0 && unread.marks > 0) {
			unreadCount = 1;
		}
		const int mentionsCount = std::max(0, topic->unreadMentions().count(0));
		const int reactionsCount = std::max(0, topic->unreadReactions().count(0));
		o[u"unreadCount"_q] = std::max(0, unreadCount);
		o[u"unreadMentions"_q] = (mentionsCount > 0)
			? mentionsCount
			: unread.mentions;
		o[u"unreadReactions"_q] = (reactionsCount > 0)
			? reactionsCount
			: unread.reactions;
		o[u"inboxReadTillId"_q] = QString::number(inboxReadTill.bare);
		o[u"isMuted"_q] = _session->data().notifySettings().isMuted(topic);
		if (auto *last = topic->lastMessage()) {
			o[u"lastPreview"_q] = last->notificationText().text.left(120);
			o[u"lastDate"_q] = static_cast<qint64>(last->date());
			o[u"lastMsgOut"_q] = last->out();
			o[u"lastMsgRead"_q] = !last->unread(topic);
			PopulateLastMessageExtras(*this, _session, last, o);
			const auto sender = last->from();
			o[u"lastMsgSenderIsSelf"_q] = sender ? sender->isSelf() : false;
			o[u"lastFromName"_q] = sender->shortName().isEmpty()
				? sender->name()
				: sender->shortName();
		} else {
			o[u"lastPreview"_q] = QString();
			o[u"lastDate"_q] = static_cast<qint64>(topic->creationDate());
			o[u"lastMsgOut"_q] = false;
			o[u"lastMsgRead"_q] = true;
			PopulateLastMessageExtras(*this, _session, nullptr, o);
			o[u"lastMsgSenderIsSelf"_q] = false;
			o[u"lastFromName"_q] = QString();
		}
		arr.append(o);
	}
	const auto *channel = peer->asChannel();
	QJsonObject out;
	out[u"peerId"_q] = QString::number(peerId.value);
	out[u"title"_q] = peer->name();
	out[u"membersCount"_q] = channel ? channel->membersCount() : 0;
	out[u"topics"_q] = arr;
	PostJsonEvent("forum_topics", ToUtf8Json(out));
}

} // namespace FlutterBridge::detail
