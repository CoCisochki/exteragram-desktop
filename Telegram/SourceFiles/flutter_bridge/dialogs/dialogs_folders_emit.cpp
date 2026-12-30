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

Main::Session *gTopicMsgCountSession = nullptr;
QHash<QPair<uint64_t, int64_t>, int> gTopicMsgCountCache;
QSet<QPair<uint64_t, int64_t>> gTopicMsgCountInflight;

} // namespace

void CacheTopicMessageCount(
		Main::Session *session,
		PeerId peerId,
		MsgId topicRootId,
		int count) {
	if (!session || !peerId || topicRootId <= 0 || count < 0) {
		return;
	}
	if (gTopicMsgCountSession != session) {
		gTopicMsgCountCache.clear();
		gTopicMsgCountInflight.clear();
		gTopicMsgCountSession = session;
	}
	gTopicMsgCountCache.insert(
		qMakePair(peerId.value, static_cast<int64_t>(topicRootId.bare)),
		count);
}

int LookupTopicMessageCount(
		Main::Session *session,
		Data::ForumTopic *topic) {
	if (!session || !topic) {
		return -1;
	}
	if (gTopicMsgCountSession != session) {
		gTopicMsgCountCache.clear();
		gTopicMsgCountInflight.clear();
		gTopicMsgCountSession = session;
	}
	if (const auto replies = topic->replies()) {
		std::optional<int> known;
		rpl::lifetime tmp;
		replies->maybeFullCount() | rpl::take(1) | rpl::on_next([&](
				std::optional<int> v) {
			known = v;
		}, tmp);
		if (known.has_value()) {
			const int val = std::max(0, *known);
			CacheTopicMessageCount(
				session,
				topic->peer()->id,
				topic->rootId(),
				val);
			return val;
		}
	}
	const auto key = qMakePair(
		topic->peer()->id.value,
		static_cast<int64_t>(topic->rootId().bare));
	auto it = gTopicMsgCountCache.constFind(key);
	return (it != gTopicMsgCountCache.constEnd()) ? it.value() : -1;
}

void EnsureTopicMessageCountRequested(
		Main::Session *session,
		PeerData *peer,
		Data::ForumTopic *topic,
		const std::shared_ptr<bool> &alive,
		Fn<void()> onLoaded) {
	if (!session || !peer || !topic) {
		return;
	}
	if (LookupTopicMessageCount(session, topic) >= 0) {
		return;
	}
	const auto key = qMakePair(
		peer->id.value,
		static_cast<int64_t>(topic->rootId().bare));
	if (gTopicMsgCountInflight.contains(key)) {
		return;
	}
	if (!PeerInputValid(peer)) {
		return;
	}
	gTopicMsgCountInflight.insert(key);
	const auto peerId = peer->id;
	const auto rootId = topic->rootId();
	session->api().request(MTPmessages_GetReplies(
		peer->input(),
		MTP_int(rootId),
		MTP_int(0),
		MTP_int(0),
		MTP_int(0),
		MTP_int(1),
		MTP_int(0),
		MTP_int(0),
		MTP_long(0)
	)).done([session, alive, key, peerId, rootId, onLoaded](
			const MTPmessages_Messages &result) {
		if (!*alive || gTopicMsgCountSession != session) {
			return;
		}
		gTopicMsgCountInflight.remove(key);
		int count = -1;
		result.match([&](const MTPDmessages_messagesNotModified &) {
		}, [&](const MTPDmessages_messages &d) {
			count = int(d.vmessages().v.size());
		}, [&](const MTPDmessages_messagesSlice &d) {
			count = d.vcount().v;
		}, [&](const MTPDmessages_channelMessages &d) {
			count = d.vcount().v;
		});
		if (count >= 0) {
			CacheTopicMessageCount(session, peerId, rootId, count);
			if (onLoaded) {
				onLoaded();
			}
		}
	}).fail([session, alive, key](const MTP::Error &) {
		if (*alive && gTopicMsgCountSession == session) {
			gTopicMsgCountInflight.remove(key);
		}
	}).send();
}

void ResetTopicMsgCountCache() {
	gTopicMsgCountSession = nullptr;
	gTopicMsgCountCache.clear();
	gTopicMsgCountInflight.clear();
}

void PopulateLastMessageExtras(
		CoreBridgeController &ctrl,
		not_null<Main::Session*> session,
		HistoryItem *last,
		QJsonObject &obj) {
	if (!last) {
		obj[u"lastMessageEntities"_q] = QJsonArray();
		obj[u"lastMediaKind"_q] = QString();
		obj[u"lastMediaDocId"_q] = u"0"_q;
		obj[u"lastMediaMsgId"_q] = u"0"_q;
		obj[u"lastSenderId"_q] = u"0"_q;
		obj[u"lastSenderName"_q] = QString();
		return;
	}
	QJsonArray entArr;
	if (!last->isService()) {
		const auto notif = last->notificationText();
		for (const auto &entity : notif.entities) {
			if (entity.type() != EntityType::CustomEmoji) {
				continue;
			}
			const auto docId = Data::ParseCustomEmojiData(entity.data());
			if (auto *doc = session->data().document(docId).get();
					doc && !doc->isNull()) {
				ctrl.RegisterDoc(doc);
			}
			const auto docIdStr = QString::number(
				static_cast<qulonglong>(docId));
			QJsonObject eo;
			eo[u"type"_q] = u"custom_emoji"_q;
			eo[u"offset"_q] = entity.offset();
			eo[u"length"_q] = entity.length();
			eo[u"data"_q] = docIdStr;
			eo[u"documentId"_q] = docIdStr;
			entArr.append(eo);
		}
	}
	obj[u"lastMessageEntities"_q] = entArr;

	QString mediaKind;
	QString mediaDocId = u"0"_q;
	QString mediaMsgId = u"0"_q;
	if (const auto *media = last->media()) {
		if (media->photo()) {
			mediaKind = u"photo"_q;
			mediaMsgId = QString::number(last->id.bare);
		} else if (auto *doc = media->document(); doc && !doc->isNull()) {
			ctrl.RegisterDoc(doc);
			if (doc->sticker()) {
				mediaKind = u"sticker"_q;
			} else if (doc->isVideoFile() || doc->isVideoMessage()) {
				mediaKind = u"video"_q;
			} else if (doc->isGifv() || doc->isAnimation()) {
				mediaKind = u"gif"_q;
			}
			if (!mediaKind.isEmpty()) {
				mediaDocId = QString::number(
					static_cast<qulonglong>(doc->id));
				mediaMsgId = QString::number(last->id.bare);
			}
		}
	}
	obj[u"lastMediaKind"_q] = mediaKind;
	obj[u"lastMediaDocId"_q] = mediaDocId;
	obj[u"lastMediaMsgId"_q] = mediaMsgId;

	const auto peer = last->history()->peer;
	if ((peer->isChat() || peer->isMegagroup()) && !last->isService()) {
		if (const auto sender = last->from()) {
			obj[u"lastSenderId"_q] = QString::number(sender->id.value);
			obj[u"lastSenderName"_q] = sender->shortName().isEmpty()
				? sender->name()
				: sender->shortName();
		} else {
			obj[u"lastSenderId"_q] = u"0"_q;
			obj[u"lastSenderName"_q] = QString();
		}
	} else {
		obj[u"lastSenderId"_q] = u"0"_q;
		obj[u"lastSenderName"_q] = QString();
	}
}

QString FilterIconKey(const Data::ChatFilter &f) {
	using Icon = Ui::FilterIcon;
	auto icon = Ui::ComputeFilterIcon(f);
	if (icon == Icon::Custom && f.iconEmoji().isEmpty()) {
		using Flag = Data::ChatFilter::Flag;
		const auto fl = f.flags();
		const bool hasContacts = (fl & Flag::Contacts) || (fl & Flag::NonContacts);
		const bool hasGroups = (fl & Flag::Groups);
		const bool hasChannels = (fl & Flag::Channels);
		const bool hasBots = (fl & Flag::Bots);
		const int kinds = (hasContacts ? 1 : 0)
			+ (hasGroups ? 1 : 0)
			+ (hasChannels ? 1 : 0)
			+ (hasBots ? 1 : 0);
		if (kinds == 1) {
			if (hasContacts) icon = Icon::Private;
			else if (hasGroups) icon = Icon::Groups;
			else if (hasChannels) icon = Icon::Channels;
			else if (hasBots) icon = Icon::Bots;
		} else if (fl & Flag::NoRead) {
			icon = Icon::Unread;
		} else if (fl & Flag::NoMuted) {
			icon = Icon::Unmuted;
		}
	}
	switch (icon) {
	case Icon::All: return u"filter_all"_q;
	case Icon::Private: return u"filter_private"_q;
	case Icon::Groups: return u"filter_group"_q;
	case Icon::Channels: return u"filter_channels"_q;
	case Icon::Bots: return u"filter_bots"_q;
	case Icon::Unread: return u"filter_unread"_q;
	case Icon::Unmuted: return u"filter_unmuted"_q;
	case Icon::Custom: return u"filter_custom"_q;
	case Icon::Cat: return u"filter_cat"_q;
	case Icon::Book: return u"filter_book"_q;
	case Icon::Money: return u"filter_money"_q;
	case Icon::Game: return u"filter_game"_q;
	case Icon::Light: return u"filter_light"_q;
	case Icon::Like: return u"filter_like"_q;
	case Icon::Note: return u"filter_note"_q;
	case Icon::Palette: return u"filter_palette"_q;
	case Icon::Travel: return u"filter_travel"_q;
	case Icon::Sport: return u"filter_sport"_q;
	case Icon::Favorite: return u"filter_favorite"_q;
	case Icon::Study: return u"filter_study"_q;
	case Icon::Airplane: return u"filter_airplane"_q;
	case Icon::Crown: return u"filter_crown"_q;
	case Icon::Flower: return u"filter_flower"_q;
	case Icon::Home: return u"filter_home"_q;
	case Icon::Love: return u"filter_love"_q;
	case Icon::Mask: return u"filter_mask"_q;
	case Icon::Party: return u"filter_party"_q;
	case Icon::Trade: return u"filter_trade"_q;
	case Icon::Work: return u"filter_work"_q;
	case Icon::Setup: return u"filter_setup"_q;
	case Icon::Edit: return u"filter_custom"_q;
	}
	return u"filter_custom"_q;
}

void CoreBridgeController::SelectFolder(int32_t folderKind, int32_t filterId) {
	_folderKind = folderKind;
	_filterId = filterId;
	_dialogsLimit = 200;
	EmitFoldersAndDialogs();
}

void CoreBridgeController::LoadMoreDialogs() {
	if (!_session) {
		return;
	}
	_dialogsLimit += 150;
	Data::Folder *folder = nullptr;
	if (_folderKind == 1) {
		folder = _session->data().folderLoaded(Data::Folder::kId);
	}
	_session->api().requestDialogs(folder);
	EmitFoldersAndDialogs();
}

void CoreBridgeController::SetDialogSearch(const std::string &queryUtf8) {
	_searchQuery = QString::fromStdString(queryUtf8).trimmed();
	EmitFoldersAndDialogs();
}

void CoreBridgeController::MarkChatRead(
		int64_t peerIdRaw,
		int64_t topicRootIdRaw) {
	if (!_session || peerIdRaw == 0) {
		return;
	}
	const auto peerId = PeerId(static_cast<uint64>(peerIdRaw));
	const auto effectiveTopicRootId = (topicRootIdRaw > 0)
		? MsgId(static_cast<int32>(topicRootIdRaw))
		: ((peerId == _activePeerId
				&& _activeTopicRootId > 0
				&& !_isCommentThread)
			? _activeTopicRootId
			: MsgId(0));
	if (effectiveTopicRootId > 0) {
		if (auto *peer = _session->data().peerLoaded(peerId)) {
			if (auto *topic = peer->forumTopicFor(effectiveTopicRootId)) {
				topic->readTillEnd();
				ScheduleForumTopicsEmit();
			}
		}
		return;
	}
	if (auto *history = _session->data().historyLoaded(peerId)) {
		_session->data().histories().readInbox(history);
	}
}

void CoreBridgeController::SetPeerMuted(int64_t peerIdRaw, bool muted) {
	if (!_session || peerIdRaw == 0) {
		return;
	}
	auto *peer = _session->data().peerLoaded(
		PeerId(static_cast<uint64>(peerIdRaw)));
	if (!peer) {
		return;
	}
	_session->data().notifySettings().update(
		peer,
		Data::MuteValue{ .unmute = !muted, .forever = muted });
	EmitPeerInfo();
	ScheduleDialogsEmit();
}

void CoreBridgeController::GlobalSearch(const std::string &queryUtf8) {
	if (!_session) {
		return;
	}
	const auto q = QString::fromStdString(queryUtf8).trimmed();
	if (q.size() < 2) {
		QJsonObject empty;
		empty[u"query"_q] = q;
		empty[u"results"_q] = QJsonArray();
		PostJsonEvent("global_search_results", ToUtf8Json(empty));
		return;
	}
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	_session->api().request(MTPcontacts_Search(
		MTP_flags(0),
		MTP_string(q),
		MTP_int(20)
	)).done([this, alive, capturedSession, q](const MTPcontacts_Found &result) {
		if (!*alive || _session != capturedSession || !_session) {
			return;
		}
		const auto &data = result.data();
		_session->data().processUsers(data.vusers());
		_session->data().processChats(data.vchats());

		std::set<uint64> seen;
		QJsonArray arr;
		const auto appendPeer = [&](const MTPPeer &mtpPeer) {
			const auto peerId = peerFromMTP(mtpPeer);
			if (!peerId || !seen.insert(peerId.value).second) {
				return;
			}
			auto *peer = _session->data().peerLoaded(peerId);
			if (!peer) {
				return;
			}
			QJsonObject o;
			o[u"peerId"_q] = QString::number(peer->id.value);
			o[u"title"_q] = peer->name();
			o[u"username"_q] = peer->username();
			o[u"peerKind"_q] = PeerKindString(peer);
			o[u"isVerified"_q] = peer->isVerified();
			o[u"isForum"_q] = peer->isForum();
			o[u"isSelf"_q] = peer->isSelf();
			o[u"colorIndex"_q] = static_cast<int>(peer->colorIndex());
			o[u"initials"_q] = PeerInitials(peer->name());
			o[u"hasAvatar"_q] = peer->hasUserpic();
			arr.append(o);
		};
		for (const auto &p : data.vmy_results().v) {
			appendPeer(p);
		}
		for (const auto &p : data.vresults().v) {
			appendPeer(p);
		}
		QJsonObject out;
		out[u"query"_q] = q;
		out[u"results"_q] = arr;
		PostJsonEvent("global_search_results", ToUtf8Json(out));
	}).send();
}

void CoreBridgeController::MarkPeerReadExplicit(int64_t peerIdRaw) {
	if (!_session || peerIdRaw == 0) {
		return;
	}
	const auto peerId = PeerId(static_cast<uint64>(peerIdRaw));
	if (auto *history = _session->data().historyLoaded(peerId)) {
		if (history->unreadMark()) {
			_session->data().histories().changeDialogUnreadMark(
				history,
				false);
		}
		FlutterBridge::AyuGrantOneShotRead(static_cast<uint64_t>(peerIdRaw));
		if (const auto last = history->lastServerMessage()) {
			_session->data().histories().readInboxTill(
				history,
				last->id);
		} else if (const auto maxId = history->maxMsgId();
				IsServerMsgId(maxId)) {
			_session->data().histories().readInboxTill(
				history,
				maxId);
		}
		_session->data().histories().sendPendingReadInbox(history);
	}
}

void CoreBridgeController::MarkFolderRead(
		int32_t folderKind,
		int32_t filterId) {
	if (!_session) {
		return;
	}
	Dialogs::MainList *list = nullptr;
	if (folderKind == 0) {
		list = _session->data().chatsList(nullptr);
	} else if (folderKind == 1) {
		if (auto *archive = _session->data().folderLoaded(Data::Folder::kId)) {
			list = _session->data().chatsList(archive);
		}
	} else if (folderKind == 2) {
		const auto &filters = _session->data().chatsFilters().list();
		const auto exists = ranges::contains(
			filters,
			FilterId(filterId),
			&Data::ChatFilter::id);
		if (exists) {
			list = _session->data().chatsFilters().chatsList(
				FilterId(filterId)).get();
		}
	}
	if (!list) {
		return;
	}
	std::vector<int64_t> unreadPeerIds;
	for (const auto &row : list->indexed()->all()) {
		auto *h = row->history();
		if (!h) {
			continue;
		}
		if (folderKind == 0 && h->folderKnown() && h->folder() != nullptr) {
			continue;
		}
		if (h->unreadCount() > 0 || h->unreadMark()) {
			unreadPeerIds.push_back(static_cast<int64_t>(h->peer->id.value));
		}
	}
	for (const auto peerIdRaw : unreadPeerIds) {
		MarkPeerReadExplicit(peerIdRaw);
	}
	if (!unreadPeerIds.empty()) {
		ScheduleDialogsEmit();
	}
}

void CoreBridgeController::ScheduleDialogsEmit() {
	if (!_dialogsTimer.isActive()) {
		_dialogsTimer.callOnce(
			FlutterBridge::IsHostWindowActive() ? 250 : 1000);
	}
}

void CoreBridgeController::ScheduleForumTopicsEmit() {
	if (!_forumTopicsTimer.isActive()) {
		_forumTopicsTimer.callOnce(80);
	}
}

void CoreBridgeController::SchedulePeerInfoEmit() {
	if (!_peerInfoTimer.isActive()) {
		_peerInfoTimer.callOnce(60);
	}
}

Dialogs::MainList *CoreBridgeController::ResolveActiveList() {
	if (!_session) {
		return nullptr;
	}
	if (_folderKind == 1) {
		if (auto *archive = _session->data().folderLoaded(Data::Folder::kId)) {
			return _session->data().chatsList(archive);
		}
		_folderKind = 0;
		_filterId = 0;
	} else if (_folderKind == 2) {
		const auto &filters = _session->data().chatsFilters().list();
		const auto exists = ranges::contains(
			filters,
			FilterId(_filterId),
			&Data::ChatFilter::id);
		if (exists) {
			return _session->data().chatsFilters().chatsList(
				FilterId(_filterId)).get();
		}
		_folderKind = 0;
		_filterId = 0;
	}
	return _session->data().chatsList(nullptr);
}

void CoreBridgeController::EmitFoldersAndDialogs() {
	QJsonArray foldersArray;
	QJsonArray dialogsArray;
	bool hasArchive = false;
	int archiveUnreadCount = 0;
	int archiveUnmutedCount = 0;

	if (_session) {
		// 1. Folders — count unread chats + marks matching upstream FiltersMenu.
		const auto appendUnread = [](QJsonObject &obj, const Dialogs::UnreadState &st) {
			const auto total = std::max(0, st.chats + st.marks);
			const auto muted = std::max(0, st.chatsMuted + st.marksMuted);
			const auto unmuted = std::max(0, total - muted);
			obj[u"unreadCount"_q] = total;
			obj[u"unmutedUnreadCount"_q] = unmuted;
			obj[u"mutedUnreadCount"_q] = muted;
		};

		auto allState = _session->data().chatsList(nullptr)->unreadState();
		if (auto *archive = _session->data().folderLoaded(Data::Folder::kId)) {
			const auto archiveList = _session->data().chatsList(archive);
			const auto archiveState = archiveList->unreadState();
			allState -= archiveState;
			if (!archiveList->indexed()->empty()) {
				hasArchive = true;
				archiveUnreadCount = std::max(0, archiveState.chats + archiveState.marks);
				const auto aMuted = std::max(0, archiveState.chatsMuted + archiveState.marksMuted);
				archiveUnmutedCount = std::max(0, archiveUnreadCount - aMuted);
			}
		}

		{
			QJsonObject allObj;
			allObj[u"kind"_q] = 0;
			allObj[u"filterId"_q] = 0;
			allObj[u"title"_q] = u"All"_q;
			allObj[u"icon"_q] = u"all_chats"_q;
			appendUnread(allObj, allState);
			foldersArray.append(allObj);
		}
		for (const auto &filter : _session->data().chatsFilters().list()) {
			const auto fid = filter.id();
			if (!fid) {
				continue;
			}
			const auto filterTitle = filter.title();
			const auto &titleTw = filterTitle.text;
			const auto title = titleTw.text.trimmed();
			if (title.isEmpty()) {
				continue;
			}
			auto filterList = _session->data().chatsFilters().chatsList(fid);
			QJsonObject fObj;
			fObj[u"kind"_q] = 2;
			fObj[u"filterId"_q] = static_cast<int>(fid);
			fObj[u"title"_q] = title;
			fObj[u"titleStatic"_q] = filterTitle.isStatic;
			QJsonArray titleEntities;
			for (const auto &entity : titleTw.entities) {
				const auto typeStr = EntityTypeString(entity.type());
				if (typeStr.isEmpty()) {
					continue;
				}
				QJsonObject eObj;
				eObj[u"offset"_q] = entity.offset();
				eObj[u"length"_q] = entity.length();
				eObj[u"type"_q] = typeStr;
				if (entity.type() == EntityType::CustomEmoji) {
					const auto docId = Data::ParseCustomEmojiData(entity.data());
					eObj[u"documentId"_q] = QString::number(
						static_cast<qulonglong>(docId));
					if (auto *doc = _session->data().document(docId).get();
							doc && !doc->isNull()) {
						RegisterDoc(doc);
					}
				} else {
					eObj[u"documentId"_q] = QString();
				}
				titleEntities.append(eObj);
			}
			fObj[u"titleEntities"_q] = titleEntities;
			fObj[u"icon"_q] = FilterIconKey(filter);
			fObj[u"colorIndex"_q] = filter.colorIndex()
				? static_cast<int>(*filter.colorIndex())
				: -1;
			appendUnread(fObj, filterList->unreadState());
			foldersArray.append(fObj);
		}

		// 2. Dialogs
		_emittedDialogPeers.clear();
		if (auto *list = ResolveActiveList()) {
			const auto activeFilterId = (_folderKind == 2)
				? FilterId(_filterId)
				: FilterId(0);
			const uint64_t acctId = _session->userId().bare;
			const bool searching = !_searchQuery.isEmpty();
			size_t emitted = 0;
			for (const auto &row : list->indexed()->all()) {
				History *h = row->history();
				if (!h) {
					continue;
				}
				const auto peer = h->peer;
				if (!searching
					&& FlutterBridge::AyuIsPeerHidden(acctId, peer->id.value)) {
					continue;
				}
				const auto customTitle = FlutterBridge::AyuGetPeerCustomTitle(
					acctId,
					peer->id.value);
				const auto title = customTitle.empty()
					? peer->name()
					: QString::fromStdString(customTitle);
				if (searching
					&& !title.contains(_searchQuery, Qt::CaseInsensitive)
					&& !peer->name().contains(_searchQuery, Qt::CaseInsensitive)
					&& !peer->username().contains(
						_searchQuery,
						Qt::CaseInsensitive)) {
					continue;
				}
				_emittedDialogPeers.insert(peer->id.value);

				QJsonObject dObj;
				dObj[u"peerId"_q] = QString::number(peer->id.value);
				dObj[u"title"_q] = title;
				dObj[u"hasCustomTitle"_q] = !customTitle.empty();
				dObj[u"peerKind"_q] = PeerKindString(peer);
				dObj[u"isVerified"_q] = peer->isVerified();
				const auto *dialogUser = peer->asUser();
				dObj[u"isPremium"_q] = (dialogUser && dialogUser->isPremium());
				dObj[u"isScam"_q] = peer->isScam();
				dObj[u"isFake"_q] = peer->isFake();
				dObj[u"isForum"_q] = peer->isForum();
				dObj[u"isSelf"_q] = peer->isSelf();
				const auto computeTopicUnread = [](Data::ForumTopic *topic) {
					const auto replies = topic->replies();
					const auto inboxReadTill = replies
						? replies->inboxReadTillId()
						: MsgId(0);
					const auto topicUnread = topic->chatListUnreadState();
					int count = replies
						? (inboxReadTill > 1
							? replies->displayedUnreadCount()
							: (replies->unreadCountKnown()
								? replies->unreadCountCurrent()
								: topicUnread.messages))
						: topicUnread.messages;
					if (count <= 0 && topicUnread.marks > 0) {
						count = 1;
					}
					return std::max(0, count);
				};
				int forumUnreadTopics = 0;
				Data::Forum *dialogForum = peer->isForum()
					? peer->forum()
					: nullptr;
				if (peer->isForum()) {
					QJsonArray recentTopicsArr;
					if (dialogForum) {
						forumUnreadTopics = dialogForum->topicsList()
							->unreadState().chats;
						if (forumUnreadTopics <= 0) {
							for (const auto &tRow
									: dialogForum->topicsList()
										->indexed()->all()) {
								auto *topic = tRow->topic();
								if (!topic || topic->dying()) {
									continue;
								}
								if (computeTopicUnread(topic) > 0) {
									++forumUnreadTopics;
								}
							}
						}
						for (const auto &topic : dialogForum->recentTopics()) {
							if (!topic || topic->dying()) {
								continue;
							}
							QJsonObject to;
							to[u"rootMsgId"_q] = QString::number(
								topic->rootId().bare);
							to[u"title"_q] = topic->title();
							to[u"iconEmojiId"_q] = QString::number(
								static_cast<qulonglong>(topic->iconId()));
							to[u"iconColor"_q] = topic->colorId();
							to[u"unreadCount"_q] = computeTopicUnread(topic);
							to[u"isMuted"_q] = _session->data()
								.notifySettings().isMuted(topic);
							recentTopicsArr.append(to);
							if (recentTopicsArr.size() >= 3) {
								break;
							}
						}
					}
					dObj[u"recentTopics"_q] = recentTopicsArr;
				}
				const auto emojiStatus = peer->emojiStatusId();
				const auto emojiStatusDocId = emojiStatus.collectible
					? emojiStatus.collectible->documentId
					: emojiStatus.documentId;
				dObj[u"emojiStatusDocId"_q] = QString::number(emojiStatusDocId);
				dObj[u"colorIndex"_q] = static_cast<int>(peer->colorIndex());
				dObj[u"initials"_q] = PeerInitials(title);
				dObj[u"hasAvatar"_q] = peer->hasUserpic();
				dObj[u"hasStories"_q] = peer->hasActiveStories();
				dObj[u"hasUnreadStories"_q] = peer->hasUnreadStories();
				dObj[u"isPinned"_q] = row->entry()->isPinnedDialog(activeFilterId);
				dObj[u"isArchived"_q] = (h->folder() != nullptr);
				dObj[u"isMuted"_q] = _session->data().notifySettings().isMuted(peer);
				const auto *draft = h->localDraft(MsgId(), PeerId());
				if (!draft || Data::DraftIsNull(draft)) {
					draft = h->cloudDraft(MsgId(), PeerId());
				}
				dObj[u"draftText"_q] = (draft && !Data::DraftIsNull(draft))
					? draft->textWithTags.text
					: QString();
				const auto unread = h->chatListUnreadState();
				const int unreadMessagesCount = unread.messages
					+ (unread.marks > 0 && unread.messages == 0 ? 1 : 0);
				if (dialogForum) {
					if (forumUnreadTopics <= 0 && unread.marks > 0) {
						forumUnreadTopics = 1;
					}
					dObj[u"unreadTopicsCount"_q] = forumUnreadTopics;
					dObj[u"unreadMessagesCount"_q] = unreadMessagesCount;
					dObj[u"unreadCount"_q] = forumUnreadTopics;
				} else {
					dObj[u"unreadCount"_q] = unreadMessagesCount;
				}
				dObj[u"unreadMentions"_q] = unread.mentions;
				const int reactionsCount = std::max(
					0,
					h->unreadReactions().count(0));
				dObj[u"unreadReactionsCount"_q] = (reactionsCount > 0)
					? reactionsCount
					: unread.reactions;
				dObj[u"ttlPeriod"_q] = static_cast<int>(peer->messagesTTL());
				bool dialogOnline = false;
				if (const auto u = peer->asUser()) {
					dialogOnline = Data::IsUserOnline(u, base::unixtime::now());
				}
				dObj[u"isOnline"_q] = dialogOnline;
				dObj[u"typingText"_q] = h->sendActionPainter()->actionText();

				if (HistoryItem *last = h->chatListMessage()) {
					dObj[u"lastDate"_q] = static_cast<qint64>(last->date());
					dObj[u"lastOut"_q] = last->out();
					dObj[u"lastRead"_q] = !last->unread(h);
					dObj[u"lastPreview"_q] = last->notificationText().text.left(140);
					PopulateLastMessageExtras(*this, _session, last, dObj);
					if ((peer->isChat() || peer->isMegagroup())
							&& !last->isService()) {
						const auto sender = last->from();
						dObj[u"lastSenderColorIndex"_q] = static_cast<int>(sender->colorIndex());
						dObj[u"lastSenderHasAvatar"_q] = sender->hasUserpic();
					}
				} else {
					dObj[u"lastDate"_q] = static_cast<qint64>(row->entry()->chatListTimeId());
					dObj[u"lastOut"_q] = false;
					dObj[u"lastRead"_q] = true;
					dObj[u"lastPreview"_q] = QString();
					PopulateLastMessageExtras(*this, _session, nullptr, dObj);
				}

				dialogsArray.append(dObj);
				if (emitted < 24
						&& peer->hasUserpic()
						&& !_avatarViews.contains(peer->id.value)
						&& !_pendingAvatars.contains(peer->id.value)) {
					RequestAvatar(static_cast<int64_t>(peer->id.value), 88);
				}
				if (++emitted >= _dialogsLimit) {
					break;
				}
			}
		}
	}

	QJsonObject foldersPayload;
	foldersPayload[u"activeKind"_q] = _folderKind;
	foldersPayload[u"activeFilterId"_q] = _filterId;
	foldersPayload[u"hasArchive"_q] = hasArchive;
	foldersPayload[u"archiveUnreadCount"_q] = archiveUnreadCount;
	foldersPayload[u"archiveUnmutedCount"_q] = archiveUnmutedCount;
	foldersPayload[u"folders"_q] = foldersArray;
	const auto foldersJson = ToUtf8Json(foldersPayload);
	if (foldersJson != _lastFoldersJson) {
		_lastFoldersJson = foldersJson;
		PostJsonEvent("folders_list", foldersJson);
	}

	QJsonObject dialogsPayload;
	dialogsPayload[u"folderKind"_q] = _folderKind;
	dialogsPayload[u"filterId"_q] = _filterId;
	dialogsPayload[u"dialogs"_q] = dialogsArray;
	PostJsonEvent("dialogs_snapshot", ToUtf8Json(dialogsPayload));
}

void ResetDialogsFoldersBridgeStateImpl() {
	ResetFolderLinksState();
	ResetTopicMsgCountCache();
}

} // namespace FlutterBridge::detail
