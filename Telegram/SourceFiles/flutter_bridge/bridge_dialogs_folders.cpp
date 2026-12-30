#include "flutter_bridge/bridge_controller.h"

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

namespace {

QString FormatGroupedCount(int64_t count) {
	return QLocale(QLocale::English)
		.toString(static_cast<qlonglong>(std::max<int64_t>(0, count)))
		.replace(QLatin1Char(','), QLatin1Char(' '));
}

QString DcLocationLabel(int dcId) {
	switch (dcId) {
	case 1:
	case 3:
		return QStringLiteral("DC%1, Miami, US").arg(dcId);
	case 2:
	case 4:
		return QStringLiteral("DC%1, Amsterdam, NL").arg(dcId);
	case 5:
		return QStringLiteral("DC5, Singapore, SG");
	default:
		return (dcId > 0) ? QStringLiteral("DC%1").arg(dcId) : QString();
	}
}

QString FormatBusinessDayTime12h(TimeId sec) {
	const int wrappedMins = ((int(sec / 60) % (24 * 60)) + (24 * 60)) % (24 * 60);
	const int h24 = wrappedMins / 60;
	const int m = wrappedMins % 60;
	const bool pm = (h24 >= 12);
	const int h12 = (h24 % 12 == 0) ? 12 : (h24 % 12);
	return QStringLiteral("%1:%2 %3")
		.arg(h12)
		.arg(m, 2, 10, QLatin1Char('0'))
		.arg(pm ? u"PM"_q : u"AM"_q);
}

QString FormatBusinessDayIntervals(
		const Data::WorkingIntervals &day,
		const QString &closedText,
		bool twelveHour) {
	if (Data::IsFullOpen(day)) {
		return u"Open 24 hours"_q;
	}
	if (!day) {
		return closedText;
	}
	QStringList parts;
	const auto fmt24 = [](TimeId sec) {
		const int totalMins = std::clamp(int(sec / 60), 0, 24 * 60);
		return QStringLiteral("%1:%2")
			.arg(totalMins / 60, 2, 10, QLatin1Char('0'))
			.arg(totalMins % 60, 2, 10, QLatin1Char('0'));
	};
	const Data::WorkingInterval dayRange{ 0, Data::WorkingInterval::kDay };
	for (const auto &iv : day.list) {
		if (twelveHour) {
			if (iv) {
				parts.append(
					FormatBusinessDayTime12h(iv.start)
					+ u" - "_q
					+ FormatBusinessDayTime12h(iv.end));
			}
		} else if (const auto clipped = iv.intersected(dayRange)) {
			parts.append(fmt24(clipped.start) + u"–"_q + fmt24(clipped.end));
		}
	}
	return parts.isEmpty() ? closedText : parts.join(u", "_q);
}

void ComputeBusinessHoursSummary(
		const Data::WorkingHours &hours,
		QString &outSummary,
		bool &outIsOpen) {
	outSummary.clear();
	outIsOpen = false;
	if (!hours) {
		return;
	}
	QTimeZone tz(hours.timezoneId.toUtf8());
	if (!tz.isValid()) {
		tz = QTimeZone::utc();
	}
	const auto nowInTz = QDateTime::currentDateTimeUtc().toTimeZone(tz);
	const int dayIdx = nowInTz.date().dayOfWeek() - 1;
	const TimeId nowSec = dayIdx * Data::WorkingInterval::kDay
		+ nowInTz.time().msecsSinceStartOfDay() / 1000;
	const auto normalized = hours.normalized();
	for (const auto &iv : normalized.intervals.list) {
		if (!iv) {
			continue;
		}
		if ((nowSec >= iv.start && nowSec < iv.end)
				|| (nowSec + Data::WorkingInterval::kWeek >= iv.start
					&& nowSec + Data::WorkingInterval::kWeek < iv.end)) {
			outIsOpen = true;
			break;
		}
	}
	const auto today = Data::ExtractDayIntervals(normalized.intervals, dayIdx);
	outSummary = FormatBusinessDayIntervals(today, u"Closed today"_q, false);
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

QString NormalizeFolderLinkSlug(const std::string &slugUtf8) {
	auto slug = QString::fromStdString(slugUtf8).trimmed();
	const auto idx = slug.indexOf(u"/addlist/"_q, 0, Qt::CaseInsensitive);
	if (idx >= 0) {
		slug = slug.mid(idx + 9);
	}
	if (const auto qIdx = slug.indexOf(QLatin1Char('?')); qIdx >= 0) {
		slug = slug.left(qIdx);
	}
	if (const auto sIdx = slug.indexOf(QLatin1Char('/')); sIdx >= 0) {
		slug = slug.left(sIdx);
	}
	return slug.trimmed();
}

bool CanShareHistoryInFolderLink(not_null<History*> history) {
	const auto peer = history->peer;
	if (peer->isUser()) {
		return false;
	} else if (const auto chat = peer->asChat()) {
		return chat->canHaveInviteLink();
	} else if (const auto channel = peer->asChannel()) {
		return channel->canHaveInviteLink()
			|| (channel->hasUsername() && !channel->requestToJoin());
	}
	return false;
}

struct CachedFolderLink {
	uint64_t selfUserId = 0;
	FilterId filterId = 0;
	bool alreadyJoined = false;
	std::vector<PeerId> peerIds;
};

std::unordered_map<std::string, CachedFolderLink> gPendingFolderLinks;
std::weak_ptr<bool> gSavedSublistsSubToken;

void EmitSavedSublists(not_null<Main::Session*> session) {
	auto &saved = session->data().savedMessages();
	QJsonArray arr;
	for (const auto &row : saved.chatsList()->indexed()->all()) {
		auto *sublist = row->sublist();
		if (!sublist) {
			continue;
		}
		const auto peer = sublist->sublistPeer();
		QJsonObject o;
		o[u"peerId"_q] = QString::number(peer->id.value);
		o[u"title"_q] = peer->name();
		if (auto *last = sublist->lastMessage()) {
			o[u"lastPreview"_q] = last->notificationText().text.left(140);
			o[u"lastDate"_q] = static_cast<qint64>(last->date());
		} else {
			o[u"lastPreview"_q] = QString();
			o[u"lastDate"_q] = static_cast<qint64>(
				sublist->adjustedChatListTimeId());
		}
		o[u"colorIndex"_q] = static_cast<int>(peer->colorIndex());
		o[u"initials"_q] = PeerInitials(peer->name());
		o[u"hasAvatar"_q] = peer->hasUserpic();
		arr.append(o);
	}
	QJsonObject out;
	out[u"sublists"_q] = arr;
	out[u"supported"_q] = saved.supported();
	PostJsonEvent("saved_sublists", ToUtf8Json(out));
}

} // namespace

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

// ---- Stage 3: Full Flutter replacements for legacy Qt screens ----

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

QJsonObject CoreBridgeController::BuildPeerInfoObject(
		not_null<PeerData*> peer,
		MsgId topicRootId) {
	if (!peer->isFullLoaded()
			&& _fullInfoRequestedPeers.insert(peer->id.value).second) {
		peer->updateFull();
	}
	QJsonObject obj;
	const auto kind = PeerKindString(peer);
	QString subtitle;
	bool isOnline = false;
	const auto *channel = peer->asChannel();
	const auto *chat = peer->asChat();
	const auto user = peer->asUser();
	if (channel) {
		const auto count = channel->membersCount();
		subtitle = (count > 0)
			? (channel->isMegagroup()
				? QStringLiteral("%1 members").arg(FormatGroupedCount(count))
				: QStringLiteral("%1 subscribers").arg(FormatGroupedCount(count)))
			: (channel->isMegagroup() ? u"Group"_q : u"Channel"_q);
	} else if (chat) {
		subtitle = (chat->count > 0)
			? QStringLiteral("%1 members").arg(FormatGroupedCount(chat->count))
			: u"Group"_q;
	} else if (user) {
		const auto now = base::unixtime::now();
		isOnline = Data::IsUserOnline(user, now);
		if (user->isBot()) {
			subtitle = u"Bot"_q;
		} else {
			subtitle = Data::OnlineText(user, now);
			if (subtitle.isEmpty() && !user->username().isEmpty()) {
				subtitle = u"@"_q + user->username();
			} else if (subtitle.isEmpty()) {
				subtitle = u"User"_q;
			}
		}
	}

	const auto bare = peer->id.value & PeerId::kChatTypeMask;
	QString botApiId = QString::number(bare);
	if (peer->id.is<ChannelId>()) {
		botApiId = u"-100"_q + QString::number(bare);
	} else if (peer->id.is<ChatId>()) {
		botApiId = u"-"_q + QString::number(bare);
	}

	obj[u"peerId"_q] = QString::number(peer->id.value);
	obj[u"bareId"_q] = QString::number(bare);
	obj[u"botApiId"_q] = botApiId;
	obj[u"title"_q] = peer->name();
	obj[u"username"_q] = peer->username();
	{
		QJsonArray usernamesArr;
		for (const auto &u : peer->usernames()) {
			if (!u.isEmpty()) {
				usernamesArr.append(u);
			}
		}
		if (usernamesArr.isEmpty() && !peer->username().isEmpty()) {
			usernamesArr.append(peer->username());
		}
		obj[u"usernames"_q] = usernamesArr;
	}
	{
		const auto loc = peer->userpicLocation();
		int dcId = 0;
		if (loc.valid()) {
			if (const auto *storage = std::get_if<StorageFileLocation>(
					&loc.file().data)) {
				dcId = storage->dcId();
			}
		}
		if (dcId == 0 && peer->userpicPhotoId() != 0) {
			const auto photo = _session->data().photo(peer->userpicPhotoId());
			if (!photo->isNull()) {
				const auto &pLoc = photo->location(Data::PhotoSize::Small);
				if (pLoc.valid()) {
					if (const auto *storage = std::get_if<StorageFileLocation>(
							&pLoc.file().data)) {
						dcId = storage->dcId();
					}
				}
			}
		}
		if (dcId == 0 && peer->isSelf()) {
			dcId = int(_session->mainDcId());
		}
		obj[u"dcId"_q] = dcId;
		obj[u"dcLocation"_q] = DcLocationLabel(dcId);
	}
	obj[u"starsPerMessage"_q] = peer->starsPerMessage();
	obj[u"subtitle"_q] = subtitle;
	obj[u"isOnline"_q] = isOnline;
	obj[u"about"_q] = peer->about();
	obj[u"peerKind"_q] = kind;
	obj[u"isSelf"_q] = peer->isSelf();
	obj[u"membersCount"_q] = channel
		? (channel->membersCountKnown() ? channel->membersCount() : -1)
		: (chat
			? ((chat->count > 0 || chat->isFullLoaded()) ? chat->count : -1)
			: 0);
	obj[u"phone"_q] = user ? user->phone() : QString();
	obj[u"isContact"_q] = user ? user->isContact() : false;
	obj[u"canEditInfo"_q] = channel
		? channel->canEditInformation()
		: (chat ? chat->canEditInformation() : false);
	obj[u"isPremium"_q] = user ? user->isPremium() : false;
	const int commonCount = user
		? ((user->isFullLoaded() || user->commonChatsCount() > 0)
			? user->commonChatsCount()
			: -1)
		: 0;
	obj[u"commonChatsCount"_q] = commonCount;
	obj[u"commonGroupsCount"_q] = commonCount;
	obj[u"giftsCount"_q] = (peer->isFullLoaded() || peer->peerGiftsCount() > 0)
		? peer->peerGiftsCount()
		: -1;
	obj[u"chatHistoryHidden"_q] = (channel && channel->isMegagroup())
		? channel->hiddenPreHistory()
		: false;
	obj[u"noforwards"_q] = !peer->allowsForwarding();
	{
		const auto sharedCountFor = [&](Storage::SharedMediaType type) -> int {
			const auto snap = _session->storage().snapshot(
				Storage::SharedMediaQuery(
					Storage::SharedMediaKey(
						peer->id,
						topicRootId,
						PeerId(),
						type,
						MsgId(0)),
					0,
					0));
			if (!snap.count.has_value()) {
				_session->api().requestSharedMedia(
					peer,
					topicRootId,
					PeerId(),
					type,
					MsgId(0),
					Data::LoadDirection::Before);
				return -1;
			}
			int total = *snap.count;
			if (topicRootId == 0) {
				if (auto *migrated = peer->migrateFrom()) {
					const auto mSnap = _session->storage().snapshot(
						Storage::SharedMediaQuery(
							Storage::SharedMediaKey(
								migrated->id,
								MsgId(0),
								PeerId(),
								type,
								MsgId(0)),
							0,
							0));
					if (mSnap.count.has_value()) {
						total += *mSnap.count;
					} else {
						_session->api().requestSharedMedia(
							migrated,
							MsgId(0),
							PeerId(),
							type,
							MsgId(0),
							Data::LoadDirection::Before);
					}
				}
			}
			return total;
		};
		obj[u"sharedMediaCount"_q] = sharedCountFor(
			Storage::SharedMediaType::PhotoVideo);
		obj[u"sharedFilesCount"_q] = sharedCountFor(
			Storage::SharedMediaType::File);
		obj[u"sharedLinksCount"_q] = sharedCountFor(
			Storage::SharedMediaType::Link);
		obj[u"sharedMusicCount"_q] = sharedCountFor(
			Storage::SharedMediaType::MusicFile);
		obj[u"sharedVoiceCount"_q] = sharedCountFor(
			Storage::SharedMediaType::RoundVoiceFile);
		obj[u"sharedGifsCount"_q] = sharedCountFor(
			Storage::SharedMediaType::GIF);
	}
	if (topicRootId > 0) {
		obj[u"topicRootId"_q] = QString::number(topicRootId.bare);
		if (auto *topic = peer->forumTopicFor(topicRootId)) {
			obj[u"topicTitle"_q] = topic->title();
			obj[u"topicColorId"_q] = topic->colorId();
			obj[u"topicIconId"_q] = QString::number(
				static_cast<qulonglong>(topic->iconId()));
			if (topic->iconId() != 0) {
				RequestCustomEmoji(static_cast<int64_t>(topic->iconId()), 40);
			}
			obj[u"topicClosed"_q] = topic->closed();
			obj[u"topicHidden"_q] = topic->hidden();
			obj[u"topicIsGeneral"_q] = topic->isGeneral();
			obj[u"topicIsMuted"_q] = _session->data().notifySettings().isMuted(topic);
			obj[u"topicLink"_q] = Info::Profile::TopicLink(topic, true);
			obj[u"topicCreationDate"_q] = static_cast<qint64>(
				topic->creationDate());
			const auto creatorId = topic->creatorId();
			obj[u"topicCreatorId"_q] = QString::number(creatorId.value);
			auto *creator = creatorId
				? _session->data().peerLoaded(creatorId)
				: nullptr;
			obj[u"topicCreatorName"_q] = creator ? creator->name() : QString();
			obj[u"topicCanEdit"_q] = topic->canEdit();
			obj[u"topicCanTogglePinned"_q] = topic->canTogglePinned();
			obj[u"topicCanToggleClosed"_q] = topic->canToggleClosed();
			obj[u"topicCanDelete"_q] = topic->canDelete();
			obj[u"topicMessagesCount"_q] = LookupTopicMessageCount(
				_session,
				topic);
			const auto replies = topic->replies();
			obj[u"topicUnreadCount"_q] = replies
				? replies->displayedUnreadCount()
				: 0;
		}
	}
	obj[u"birthday"_q] = (user && user->birthday().valid())
		? Data::BirthdayText(user->birthday(), true)
		: QString();
	obj[u"birthdayDay"_q] = (user && user->birthday().valid())
		? user->birthday().day()
		: 0;
	obj[u"birthdayMonth"_q] = (user && user->birthday().valid())
		? user->birthday().month()
		: 0;
	obj[u"birthdayYear"_q] = (user && user->birthday().valid())
		? user->birthday().year()
		: 0;
	const auto personalChannelIdVal = (user && user->personalChannelId())
		? peerFromChannel(user->personalChannelId()).value
		: uint64(0);
	QString personalChannelTitle;
	int personalChannelSubscribers = 0;
	QString personalChannelPreview;
	qint64 personalChannelDate = 0;
	QString personalChannelPhotoId = u"0"_q;
	QString personalChannelPostMsgId = u"0"_q;
	if (user && user->personalChannelId()) {
		const auto chPeerId = peerFromChannel(user->personalChannelId());
		if (auto *ch = _session->data().peerLoaded(chPeerId)) {
			personalChannelTitle = ch->name();
			if (auto *chData = ch->asChannel()) {
				personalChannelSubscribers = chData->membersCount();
			}
			if (const auto photoId = ch->userpicPhotoId()) {
				personalChannelPhotoId = QString::number(
					static_cast<qulonglong>(photoId));
			}
			if (ch->hasUserpic()) {
				RequestAvatar(static_cast<int64_t>(chPeerId.value), 88);
			}
			HistoryItem *postMsg = nullptr;
			if (const auto msgId = user->personalChannelMessageId(); msgId > 0) {
				postMsg = _session->data().message(FullMsgId(chPeerId, msgId));
				if (!postMsg) {
					if (auto *chData = ch->asChannel()) {
						if (_requestedPersonalChannelMsgPeers.insert(peer->id.value).second) {
							const auto alive = _aliveToken;
							auto *capturedSession = _session;
							_session->api().requestMessageData(
								chData,
								msgId,
								[this, alive, capturedSession, targetPeerId = peer->id] {
									if (!*alive || _session != capturedSession || !_session) {
										return;
									}
									if (_profilePeerId != targetPeerId
											&& _activePeerId != targetPeerId) {
										return;
									}
									if (auto *p = _session->data().peerLoaded(targetPeerId)) {
										const auto payload = ToUtf8Json(BuildPeerInfoObject(p));
										if (_profilePeerId == targetPeerId) {
											PostJsonEvent("profile_info", payload);
										}
										if (_activePeerId == targetPeerId) {
											PostJsonEvent("peer_info", payload);
										}
									}
								});
						}
					}
				}
			}
			if (!postMsg) {
				if (auto *chHistory = _session->data().historyLoaded(chPeerId)) {
					postMsg = chHistory->lastMessage();
				}
			}
			if (postMsg) {
				personalChannelPostMsgId = QString::number(postMsg->id.bare);
				personalChannelPreview = postMsg->notificationText().text.left(160);
				personalChannelDate = static_cast<qint64>(postMsg->date());
				if (const auto *media = postMsg->media()) {
					if (media->photo()) {
						RequestPhoto(
							static_cast<int64_t>(chPeerId.value),
							postMsg->id.bare,
							false);
					} else if (media->document()) {
						RequestSticker(
							static_cast<int64_t>(chPeerId.value),
							postMsg->id.bare);
					}
				}
			}
		}
	}
	obj[u"personalChannelId"_q] = QString::number(
		static_cast<qulonglong>(personalChannelIdVal));
	obj[u"personalChannelTitle"_q] = personalChannelTitle;
	obj[u"personalChannelSubscribers"_q] = personalChannelSubscribers;
	obj[u"personalChannelPreview"_q] = personalChannelPreview;
	obj[u"personalChannelDate"_q] = personalChannelDate;
	obj[u"personalChannelPhotoId"_q] = personalChannelPhotoId;
	obj[u"personalChannelPostMsgId"_q] = personalChannelPostMsgId;
	{
		QString businessHoursSummary;
		bool businessIsOpen = false;
		QString businessLocationAddress;
		QJsonArray businessHoursWeek;
		std::optional<double> businessLocationLat;
		std::optional<double> businessLocationLon;
		if (user) {
			const auto &bd = user->businessDetails();
			ComputeBusinessHoursSummary(bd.hours, businessHoursSummary, businessIsOpen);
			if (bd.hours) {
				const auto normalized = bd.hours.normalized();
				for (int dayIndex = 0; dayIndex < 7; ++dayIndex) {
					const auto day = Data::ExtractDayIntervals(
						normalized.intervals,
						dayIndex);
					businessHoursWeek.append(
						FormatBusinessDayIntervals(day, u"Closed"_q, true));
				}
			}
			businessLocationAddress = bd.location.address;
			if (bd.location.point.has_value()) {
				businessLocationLat = bd.location.point->lat();
				businessLocationLon = bd.location.point->lon();
			}
		}
		obj[u"businessWorkHoursSummary"_q] = businessHoursSummary;
		obj[u"businessIsOpen"_q] = businessIsOpen;
		obj[u"businessHoursWeek"_q] = businessHoursWeek;
		obj[u"businessLocationAddress"_q] = businessLocationAddress;
		if (businessLocationLat.has_value() && businessLocationLon.has_value()) {
			obj[u"businessLocationLat"_q] = *businessLocationLat;
			obj[u"businessLocationLon"_q] = *businessLocationLon;
		}
	}
	obj[u"isMuted"_q] = _session->data().notifySettings().isMuted(peer);
	obj[u"muteUntil"_q] = static_cast<qint64>(
		peer->notify().muteUntil().value_or(0));
	obj[u"silentPosts"_q] = peer->notify().silentPosts().value_or(false);
	obj[u"soundId"_q] = QString::number(static_cast<qulonglong>(
		peer->notify().sound() ? peer->notify().sound()->id : 0));
	obj[u"isVerified"_q] = peer->isVerified();
	obj[u"isScam"_q] = peer->isScam();
	obj[u"isFake"_q] = peer->isFake();
	obj[u"isForum"_q] = peer->isForum();
	const auto *peerHistory = _session->data().historyLoaded(peer->id);
	obj[u"isArchived"_q] = (peerHistory && peerHistory->folder() != nullptr);
	obj[u"canJoin"_q] = (channel != nullptr && !channel->amIn());
	obj[u"canWrite"_q] = channel
		? (channel->isBroadcast() ? channel->canPostMessages() : true)
		: true;
	const auto *disc = channel ? channel->discussionLink() : nullptr;
	obj[u"linkedChatId"_q] = QString::number(
		static_cast<qulonglong>(disc ? disc->id.value : 0));
	const auto rating = peer->starsRating();
	obj[u"starsRatingLevel"_q] = rating.level;
	obj[u"starsRatingStars"_q] = rating.stars;
	obj[u"starsRatingThisLevelStars"_q] = rating.thisLevelStars;
	obj[u"starsRatingNextStars"_q] = rating.nextLevelStars;
	if (peer->isSelf()) {
		const auto pending = _session->data().pendingStarsRating();
		obj[u"starsRatingPendingLevel"_q] = pending.value.level;
		obj[u"starsRatingPendingStars"_q] = pending.value.stars;
		obj[u"starsRatingPendingNextStars"_q] = pending.value.nextLevelStars;
		obj[u"starsRatingPendingDate"_q] = static_cast<qint64>(pending.date);
	}
	obj[u"slowmodeSeconds"_q] = channel ? channel->slowmodeSeconds() : 0;
	obj[u"slowmodeSecondsLeft"_q] = peer->slowmodeSecondsLeft();
	const auto emojiStatus = peer->emojiStatusId();
	const auto emojiStatusDocId = emojiStatus.collectible
		? emojiStatus.collectible->documentId
		: emojiStatus.documentId;
	obj[u"emojiStatusDocId"_q] = QString::number(emojiStatusDocId);
	obj[u"emojiStatusUntil"_q] = static_cast<qint64>(
		_session->data().emojiStatuses().automaticClearAt(peer));
	if (const auto &col = emojiStatus.collectible) {
		if (col->documentId) {
			if (auto *d = _session->data().document(col->documentId).get();
					d && !d->isNull()) {
				RegisterDoc(d);
			}
		}
		if (col->patternDocumentId) {
			if (auto *d = _session->data().document(col->patternDocumentId).get();
					d && !d->isNull()) {
				RegisterDoc(d);
			}
		}
		obj[u"wornCollectibleId"_q] = QString::number(
			static_cast<qulonglong>(col->id));
		obj[u"wornCollectibleSlug"_q] = col->slug;
		obj[u"wornCollectibleTitle"_q] = col->title;
		obj[u"wornCollectibleDocId"_q] = QString::number(
			static_cast<qulonglong>(col->documentId));
		obj[u"wornCollectiblePatternDocId"_q] = QString::number(
			static_cast<qulonglong>(col->patternDocumentId));
		obj[u"wornCollectibleCenterColor"_q] = static_cast<qint64>(
			col->centerColor.rgba());
		obj[u"wornCollectibleEdgeColor"_q] = static_cast<qint64>(
			col->edgeColor.rgba());
		obj[u"wornCollectiblePatternColor"_q] = static_cast<qint64>(
			col->patternColor.rgba());
		obj[u"wornCollectibleTextColor"_q] = static_cast<qint64>(
			col->textColor.rgba());
		obj[u"wornCollectibleFromStatus"_q] = true;
	} else if (const auto &cp = peer->colorProfileCollectible()) {
		if (cp->giftEmojiId) {
			if (auto *d = _session->data().document(cp->giftEmojiId).get();
					d && !d->isNull()) {
				RegisterDoc(d);
			}
		}
		if (cp->backgroundEmojiId) {
			if (auto *d = _session->data().document(cp->backgroundEmojiId).get();
					d && !d->isNull()) {
				RegisterDoc(d);
			}
		}
		const auto edgeColor = cp->strip.empty()
			? cp->accentColor
			: cp->strip.front();
		obj[u"wornCollectibleId"_q] = QString::number(
			static_cast<qulonglong>(cp->collectibleId));
		obj[u"wornCollectibleSlug"_q] = QString();
		obj[u"wornCollectibleTitle"_q] = QString();
		obj[u"wornCollectibleDocId"_q] = QString::number(
			static_cast<qulonglong>(cp->giftEmojiId));
		obj[u"wornCollectiblePatternDocId"_q] = QString::number(
			static_cast<qulonglong>(cp->backgroundEmojiId));
		obj[u"wornCollectibleCenterColor"_q] = static_cast<qint64>(
			cp->accentColor.rgba());
		obj[u"wornCollectibleEdgeColor"_q] = static_cast<qint64>(
			edgeColor.rgba());
		obj[u"wornCollectiblePatternColor"_q] = static_cast<qint64>(
			edgeColor.rgba());
		obj[u"wornCollectibleTextColor"_q] = 0;
		obj[u"wornCollectibleFromStatus"_q] = false;
	} else {
		obj[u"wornCollectibleId"_q] = u"0"_q;
		obj[u"wornCollectibleSlug"_q] = QString();
		obj[u"wornCollectibleTitle"_q] = QString();
		obj[u"wornCollectibleDocId"_q] = u"0"_q;
		obj[u"wornCollectiblePatternDocId"_q] = u"0"_q;
		obj[u"wornCollectibleCenterColor"_q] = 0;
		obj[u"wornCollectibleEdgeColor"_q] = 0;
		obj[u"wornCollectiblePatternColor"_q] = 0;
		obj[u"wornCollectibleTextColor"_q] = 0;
		obj[u"wornCollectibleFromStatus"_q] = false;
	}
	if (user && user->isBot()) {
		const bool hasMainApp = user->botInfo && user->botInfo->hasMainApp;
		const auto menuText = user->botInfo
			? user->botInfo->botMenuButtonText
			: QString();
		const auto menuUrl = user->botInfo
			? user->botInfo->botMenuButtonUrl
			: QString();
		if (!user->botInfo || !user->isFullLoaded()) {
			user->updateFull();
		}
		obj[u"hasMainApp"_q] = hasMainApp;
		obj[u"botMenuButtonText"_q] = menuText;
		obj[u"botMenuButtonUrl"_q] = menuUrl;
		QJsonArray cmdsArr;
		if (user->botInfo) {
			for (const auto &cmd : user->botInfo->commands) {
				if (cmd.command.isEmpty()) {
					continue;
				}
				QJsonObject cObj;
				cObj[u"command"_q] = cmd.command;
				cObj[u"description"_q] = cmd.description;
				cObj[u"botUserId"_q] = QString::number(user->id.value);
				cmdsArr.append(cObj);
			}
		}
		obj[u"botCommands"_q] = cmdsArr;
	} else if (chat || (channel && channel->mgInfo)) {
		const auto &botCmds = chat
			? chat->botCommands()
			: channel->mgInfo->botCommands();
		QJsonArray cmdsArr;
		for (const auto &[botUserId, commands] : botCmds) {
			for (const auto &cmd : commands) {
				if (cmd.command.isEmpty()) {
					continue;
				}
				QJsonObject cObj;
				cObj[u"command"_q] = cmd.command;
				cObj[u"description"_q] = cmd.description;
				cObj[u"botUserId"_q] = QString::number(
					static_cast<qulonglong>(botUserId.bare));
				cmdsArr.append(cObj);
			}
		}
		obj[u"botCommands"_q] = cmdsArr;
	}
	obj[u"colorIndex"_q] = static_cast<int>(peer->colorIndex());
	obj[u"accentColorIndex"_q] = static_cast<int>(peer->colorIndex());
	obj[u"profileColorIndex"_q] = peer->colorProfileIndex().has_value()
		? static_cast<int>(*peer->colorProfileIndex())
		: -1;
	obj[u"backgroundEmojiId"_q] = QString::number(
		static_cast<qulonglong>(peer->backgroundEmojiId()));
	obj[u"profileBackgroundEmojiId"_q] = QString::number(
		static_cast<qulonglong>(peer->profileBackgroundEmojiId()));
	QJsonArray savedMusicArr;
	if (Data::SavedMusic::Supported(peer->id)) {
		auto &sm = _session->data().savedMusic();
		const auto &list = sm.list(peer->id);
		if (list.empty() && !sm.fullyLoaded(peer->id)) {
			sm.loadMore(peer->id);
		}
		for (const auto &item : list) {
			const auto *media = item->media();
			auto *doc = media ? media->document() : nullptr;
			if (!doc || doc->isNull()) {
				continue;
			}
			RegisterDoc(doc);
			const auto *song = doc->song();
			const auto durationMs = std::max<crl::time>(0, doc->duration());
			QJsonObject track;
			track[u"docId"_q] = QString::number(
				static_cast<qulonglong>(doc->id));
			track[u"title"_q] = song ? song->title : QString();
			track[u"performer"_q] = song ? song->performer : QString();
			track[u"durationSec"_q] = static_cast<int>(durationMs / 1000);
			track[u"fileName"_q] = doc->filename();
			savedMusicArr.append(track);
		}
	}
	obj[u"savedMusic"_q] = savedMusicArr;
	obj[u"initials"_q] = PeerInitials(peer->name());
	obj[u"hasAvatar"_q] = peer->hasUserpic();
	return obj;
}

void CoreBridgeController::EmitPeerInfo() {
	QJsonObject obj;
	if (!_session || !_activePeerId) {
		obj[u"peerId"_q] = u"0"_q;
		PostJsonEvent("peer_info", ToUtf8Json(obj));
		return;
	}
	auto *peer = _session->data().peerLoaded(_activePeerId);
	if (!peer) {
		obj[u"peerId"_q] = QString::number(_activePeerId.value);
		PostJsonEvent("peer_info", ToUtf8Json(obj));
		return;
	}
	const auto activeTopic = (!_isCommentThread && _activeTopicRootId > 0)
		? _activeTopicRootId
		: MsgId(0);
	if (activeTopic > 0) {
		if (auto *topic = peer->forumTopicFor(activeTopic)) {
			const auto alive = _aliveToken;
			auto *capturedSession = _session;
			EnsureTopicMessageCountRequested(
				_session,
				peer,
				topic,
				alive,
				[this, alive, capturedSession] {
					if (*alive && _session == capturedSession && _session) {
						SchedulePeerInfoEmit();
						ScheduleForumTopicsEmit();
					}
				});
		}
	}
	PostJsonEvent("peer_info", ToUtf8Json(BuildPeerInfoObject(peer, activeTopic)));
}

void CoreBridgeController::LoadPeerInfo(uint64_t peerIdRaw) {
	if (!_session) {
		return;
	}
	PeerData *peer = (peerIdRaw == 0)
		? _session->user().get()
		: _session->data().peerLoaded(PeerId(peerIdRaw));
	if (!peer) {
		QJsonObject obj;
		obj[u"peerId"_q] = QString::number(static_cast<qulonglong>(peerIdRaw));
		PostJsonEvent("profile_info", ToUtf8Json(obj));
		return;
	}
	const auto targetPeerId = peer->id;
	_profilePeerId = targetPeerId;
	_profileTopicRootId = 0;
	_profilePeerLifetime.destroy();
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	_session->changes().peerUpdates(
		Data::PeerUpdate::Flag::FullInfo
			| Data::PeerUpdate::Flag::Photo
			| Data::PeerUpdate::Flag::OnlineStatus
			| Data::PeerUpdate::Flag::Notifications
			| Data::PeerUpdate::Flag::Color
			| Data::PeerUpdate::Flag::ColorProfile
			| Data::PeerUpdate::Flag::BackgroundEmoji
			| Data::PeerUpdate::Flag::EmojiStatus
			| Data::PeerUpdate::Flag::Birthday
			| Data::PeerUpdate::Flag::PersonalChannel
	) | rpl::on_next([this, alive, capturedSession, targetPeerId](
			const Data::PeerUpdate &update) {
		if (!*alive || _session != capturedSession || !_session) {
			return;
		}
		if (update.peer->id == targetPeerId && _profilePeerId == targetPeerId) {
			PostJsonEvent(
				"profile_info",
				ToUtf8Json(BuildPeerInfoObject(update.peer, _profileTopicRootId)));
		}
	}, _profilePeerLifetime);
	peer->updateFull();
	PostJsonEvent("profile_info", ToUtf8Json(BuildPeerInfoObject(peer)));
}

void CoreBridgeController::LoadCommonGroups(uint64_t peerIdRaw) {
	if (!_session) {
		return;
	}
	PeerData *peer = (peerIdRaw == 0)
		? _session->user().get()
		: _session->data().peerLoaded(PeerId(peerIdRaw));
	auto *user = peer ? peer->asUser() : nullptr;
	if (!user || !PeerInputValid(user)) {
		QJsonObject out;
		out[u"peerId"_q] = QString::number(static_cast<qulonglong>(peerIdRaw));
		out[u"groups"_q] = QJsonArray();
		PostJsonEvent("common_groups", ToUtf8Json(out));
		return;
	}
	const auto targetPeerId = peer->id;
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	_session->api().request(MTPmessages_GetCommonChats(
		user->inputUser(),
		MTP_long(0),
		MTP_int(100)
	)).done([this, alive, capturedSession, targetPeerId](
			const MTPmessages_Chats &result) {
		if (!*alive || _session != capturedSession || !_session) {
			return;
		}
		const auto *chats = result.match([](const auto &data) {
			return &data.vchats().v;
		});
		QJsonArray arr;
		for (const auto &chat : *chats) {
			if (const auto g = _session->data().processChat(chat)) {
				const auto *ch = g->asChannel();
				const auto *c = g->asChat();
				QJsonObject o;
				o[u"peerId"_q] = QString::number(g->id.value);
				o[u"title"_q] = g->name();
				o[u"membersCount"_q] = ch
					? ch->membersCount()
					: (c ? c->count : 0);
				o[u"colorIndex"_q] = static_cast<int>(g->colorIndex());
				o[u"initials"_q] = PeerInitials(g->name());
				o[u"hasAvatar"_q] = g->hasUserpic();
				arr.append(o);
			}
		}
		QJsonObject out;
		out[u"peerId"_q] = QString::number(targetPeerId.value);
		out[u"groups"_q] = arr;
		PostJsonEvent("common_groups", ToUtf8Json(out));
	}).fail([this, alive, targetPeerId](const MTP::Error &error) {
		if (!*alive) {
			return;
		}
		QJsonObject out;
		out[u"peerId"_q] = QString::number(targetPeerId.value);
		out[u"groups"_q] = QJsonArray();
		out[u"error"_q] = error.type();
		PostJsonEvent("common_groups", ToUtf8Json(out));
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

void CoreBridgeController::PinDialog(int64_t peerIdRaw, bool pinned) {
	if (!_session || peerIdRaw == 0) {
		return;
	}
	const auto peerId = PeerId(static_cast<uint64>(peerIdRaw));
	const auto history = _session->data().history(peerId);
	if (!PeerInputValid(history->peer)) {
		return;
	}
	_session->data().setChatPinned(history, FilterId(), pinned);
	const auto flags = pinned
		? MTPmessages_ToggleDialogPin::Flag::f_pinned
		: MTPmessages_ToggleDialogPin::Flag(0);
	const auto channel = history->peer->asChannel();
	const auto peer = (channel && channel->isCommunity())
		? MTP_inputDialogPeerCommunity(channel->inputChannel())
		: MTP_inputDialogPeer(history->peer->input());
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	_session->api().request(MTPmessages_ToggleDialogPin(
		MTP_flags(flags),
		peer
	)).done([this, alive, capturedSession] {
		if (*alive && _session == capturedSession && _session) {
			ScheduleDialogsEmit();
		}
	}).send();
	ScheduleDialogsEmit();
}

void CoreBridgeController::ArchiveDialog(int64_t peerIdRaw, bool archived) {
	if (!_session || peerIdRaw == 0) {
		return;
	}
	const auto peerId = PeerId(static_cast<uint64>(peerIdRaw));
	const auto history = _session->data().history(peerId);
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	_session->api().toggleHistoryArchived(history, archived, [this, alive, capturedSession] {
		if (*alive && _session == capturedSession && _session) {
			ScheduleDialogsEmit();
			EmitPeerInfo();
		}
	});
}

void CoreBridgeController::MarkDialogUnread(int64_t peerIdRaw, bool unread) {
	if (!_session || peerIdRaw == 0) {
		return;
	}
	const auto peerId = PeerId(static_cast<uint64>(peerIdRaw));
	const auto history = _session->data().history(peerId);
	if (unread) {
		_session->data().histories().changeDialogUnreadMark(history, true);
	} else {
		FlutterBridge::AyuGrantOneShotRead(static_cast<uint64_t>(peerIdRaw));
		_session->data().histories().readInbox(history);
		_session->data().histories().changeDialogUnreadMark(history, false);
	}
	ScheduleDialogsEmit();
}

void CoreBridgeController::ClearChatHistory(int64_t peerIdRaw, bool revoke) {
	if (!_session || peerIdRaw == 0) {
		return;
	}
	if (auto *peer = _session->data().peerLoaded(PeerId(static_cast<uint64>(peerIdRaw)))) {
		_session->api().clearHistory(peer, revoke);
		ScheduleHistoryEmit();
		ScheduleDialogsEmit();
	}
}

void CoreBridgeController::DeleteOrLeaveChat(int64_t peerIdRaw, bool revoke) {
	if (!_session || peerIdRaw == 0) {
		return;
	}
	const auto peerId = PeerId(static_cast<uint64>(peerIdRaw));
	auto *peer = _session->data().peerLoaded(peerId);
	if (!peer) {
		return;
	}
	if (const auto ch = peer->asChannel(); ch && ch->amIn()) {
		const auto alive = _aliveToken;
		auto *capturedSession = _session;
		_session->api().leaveChannel(ch, [this, alive, capturedSession] {
			if (*alive && _session == capturedSession && _session) {
				ScheduleDialogsEmit();
				EmitPeerInfo();
			}
		});
	} else {
		_session->api().deleteConversation(peer, revoke);
		ScheduleDialogsEmit();
	}
}

void CoreBridgeController::JoinPeer(int64_t peerIdRaw) {
	if (!_session || peerIdRaw == 0) {
		return;
	}
	if (auto *peer = _session->data().peerLoaded(PeerId(static_cast<uint64>(peerIdRaw)))) {
		if (auto *ch = peer->asChannel()) {
			const auto alive = _aliveToken;
			auto *capturedSession = _session;
			_session->api().joinChannel(
				ch,
				ApiWrap::JoinChannelMode::Chats,
				[this, alive, capturedSession] {
					if (*alive && _session == capturedSession && _session) {
						EmitPeerInfo();
						ScheduleDialogsEmit();
					}
				});
		}
	}
}

void CoreBridgeController::ResolveUsername(const std::string &usernameUtf8) {
	if (!_session || usernameUtf8.empty()) {
		return;
	}
	auto uname = QString::fromStdString(usernameUtf8).trimmed();
	if (uname.startsWith(QLatin1Char('@'))) {
		uname = uname.mid(1);
	}
	if (uname.isEmpty()) {
		return;
	}
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	_session->api().request(MTPcontacts_ResolveUsername(
		MTP_flags(0),
		MTP_string(uname),
		MTP_string()
	)).done([this, alive, capturedSession](
			const MTPcontacts_ResolvedPeer &result) {
		if (!*alive || _session != capturedSession || !_session) {
			return;
		}
		const auto &data = result.data();
		_session->data().processUsers(data.vusers());
		_session->data().processChats(data.vchats());
		const auto peerId = peerFromMTP(data.vpeer());
		if (peerId) {
			QJsonObject act;
			act[u"peerId"_q] = QString::number(static_cast<qulonglong>(peerId.value));
			act[u"topicRootId"_q] = u"0"_q;
			PostJsonEvent("chat_activated", ToUtf8Json(act));
			OpenChat(static_cast<int64_t>(peerId.value));
			ScheduleDialogsEmit();
		}
	}).fail([this, alive, capturedSession](const MTP::Error &error) {
		if (!*alive || _session != capturedSession) {
			return;
		}
		QJsonObject out;
		out[u"ok"_q] = false;
		out[u"action"_q] = u"resolve_username"_q;
		out[u"error"_q] = error.type();
		PostJsonEvent("wave5_action_result", ToUtf8Json(out));
	}).send();
}

void CoreBridgeController::ResolveUsernameInfo(
		const std::string &usernameUtf8) {
	auto uname = QString::fromStdString(usernameUtf8).trimmed();
	if (uname.startsWith(QLatin1Char('@'))) {
		uname = uname.mid(1);
	}
	if (!_session || uname.isEmpty()) {
		QJsonObject out;
		out[u"peerId"_q] = u"0"_q;
		out[u"peerKind"_q] = QString();
		out[u"username"_q] = uname;
		out[u"isUser"_q] = false;
		out[u"error"_q] = !_session ? u"NO_SESSION"_q : u"USERNAME_INVALID"_q;
		PostJsonEvent("username_resolved", ToUtf8Json(out));
		return;
	}
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	_session->api().request(MTPcontacts_ResolveUsername(
		MTP_flags(0),
		MTP_string(uname),
		MTP_string()
	)).done([this, alive, capturedSession, uname](
			const MTPcontacts_ResolvedPeer &result) {
		if (!*alive || _session != capturedSession || !_session) {
			return;
		}
		const auto &data = result.data();
		_session->data().processUsers(data.vusers());
		_session->data().processChats(data.vchats());
		const auto peerId = peerFromMTP(data.vpeer());
		auto *peer = peerId ? _session->data().peerLoaded(peerId) : nullptr;
		QJsonObject out;
		out[u"peerId"_q] = peerId
			? QString::number(static_cast<qulonglong>(peerId.value))
			: u"0"_q;
		out[u"peerKind"_q] = peer ? PeerKindString(peer) : QString();
		out[u"username"_q] = (peer && !peer->username().isEmpty())
			? peer->username()
			: uname;
		out[u"isUser"_q] = (peer != nullptr && peer->isUser());
		out[u"error"_q] = peerId ? QString() : u"PEER_NOT_FOUND"_q;
		PostJsonEvent("username_resolved", ToUtf8Json(out));
	}).fail([this, alive, capturedSession, uname](const MTP::Error &error) {
		if (!*alive || _session != capturedSession) {
			return;
		}
		QJsonObject out;
		out[u"peerId"_q] = u"0"_q;
		out[u"peerKind"_q] = QString();
		out[u"username"_q] = uname;
		out[u"isUser"_q] = false;
		out[u"error"_q] = error.type();
		PostJsonEvent("username_resolved", ToUtf8Json(out));
	}).send();
}

void CoreBridgeController::PinDialogInFolder(
		uint64_t peerIdRaw,
		int32_t filterId,
		bool pinned) {
	if (!_session || peerIdRaw == 0) {
		return;
	}
	if (filterId == 0) {
		PinDialog(static_cast<int64_t>(peerIdRaw), pinned);
		return;
	}
	const auto peerId = PeerId(peerIdRaw);
	const auto history = _session->data().history(peerId);
	if (!history->folderKnown()) {
		return;
	}
	const auto fid = static_cast<FilterId>(filterId);
	if (!ranges::contains(
			_session->data().chatsFilters().list(),
			fid,
			&Data::ChatFilter::id)) {
		return;
	}
	_session->data().setChatPinned(history, fid, pinned);
	Api::SaveNewFilterPinned(_session, fid);
	EmitFoldersAndDialogs();
}

void CoreBridgeController::ReorderFolders(const std::string &idsCsv) {
	if (!_session) {
		return;
	}
	auto &filters = _session->data().chatsFilters();
	const auto &current = filters.list();
	if (current.empty()) {
		return;
	}
	std::vector<FilterId> parsed;
	const auto parts = QString::fromStdString(idsCsv).split(
		QLatin1Char(','),
		Qt::SkipEmptyParts);
	for (const auto &part : parts) {
		bool ok = false;
		const auto id = static_cast<FilterId>(part.trimmed().toInt(&ok));
		if (!ok) {
			continue;
		}
		if (ranges::contains(current, id, &Data::ChatFilter::id)
				&& !ranges::contains(parsed, id)) {
			parsed.push_back(id);
		}
	}
	std::vector<FilterId> order;
	order.reserve(current.size());
	const bool hasZero = ranges::contains(
		current,
		FilterId(0),
		&Data::ChatFilter::id);
	if (hasZero && !ranges::contains(parsed, FilterId(0))) {
		order.push_back(FilterId(0));
	}
	for (const auto id : parsed) {
		order.push_back(id);
	}
	for (const auto &f : current) {
		if (!ranges::contains(order, f.id())) {
			order.push_back(f.id());
		}
	}
	filters.saveOrder(order);
	EmitFoldersAndDialogs();
	EmitFoldersDetail();
}

void CoreBridgeController::ExportFolderLink(
		int32_t filterId,
		const std::string &title) {
	if (!_session) {
		return;
	}
	const auto emitError = [&](const QString &err) {
		QJsonObject out;
		out[u"filterId"_q] = filterId;
		out[u"url"_q] = QString();
		out[u"error"_q] = err;
		PostJsonEvent("folder_link_exported", ToUtf8Json(out));
	};
	const auto fid = static_cast<FilterId>(filterId);
	const auto &list = _session->data().chatsFilters().list();
	const auto it = ranges::find(list, fid, &Data::ChatFilter::id);
	if (fid <= 0 || it == end(list)) {
		emitError(u"FILTER_NOT_FOUND"_q);
		return;
	}
	if (!it->chosenChatsOnly()) {
		emitError(u"FILTER_NOT_SHAREABLE"_q);
		return;
	}
	QVector<MTPInputPeer> mtpPeers;
	std::unordered_set<uint64> seen;
	const auto appendHistory = [&](not_null<History*> h) {
		if (!CanShareHistoryInFolderLink(h) || !PeerInputValid(h->peer)) {
			return;
		}
		if (seen.insert(h->peer->id.value).second) {
			mtpPeers.push_back(MTPInputPeer(h->peer->input()));
		}
	};
	for (const auto &h : it->pinned()) {
		appendHistory(h);
	}
	for (const auto &h : it->always()) {
		appendHistory(h);
	}
	if (mtpPeers.isEmpty()) {
		emitError(u"NO_SHAREABLE_CHATS"_q);
		return;
	}
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	_session->api().request(MTPchatlists_ExportChatlistInvite(
		MTP_inputChatlistDialogFilter(MTP_int(filterId)),
		MTP_string(QString::fromStdString(title).trimmed()),
		MTP_vector<MTPInputPeer>(std::move(mtpPeers))
	)).done([this, alive, capturedSession, filterId, fid](
			const MTPchatlists_ExportedChatlistInvite &result) {
		if (!*alive || _session != capturedSession || !_session) {
			return;
		}
		const auto &data = result.data();
		_session->data().chatsFilters().apply(MTP_updateDialogFilter(
			MTP_flags(MTPDupdateDialogFilter::Flag::f_filter),
			MTP_int(fid),
			data.vfilter()));
		const auto link = _session->data().chatsFilters().add(
			fid,
			data.vinvite());
		QJsonObject out;
		out[u"filterId"_q] = filterId;
		out[u"url"_q] = link.url;
		out[u"title"_q] = link.title;
		out[u"error"_q] = QString();
		PostJsonEvent("folder_link_exported", ToUtf8Json(out));
		EmitFoldersDetail();
	}).fail([this, alive, filterId](const MTP::Error &error) {
		if (!*alive) {
			return;
		}
		QJsonObject out;
		out[u"filterId"_q] = filterId;
		out[u"url"_q] = QString();
		out[u"error"_q] = error.type();
		PostJsonEvent("folder_link_exported", ToUtf8Json(out));
	}).send();
}

void CoreBridgeController::CheckFolderLink(const std::string &slug) {
	if (!_session) {
		return;
	}
	const auto slugQ = NormalizeFolderLinkSlug(slug);
	if (slugQ.isEmpty()) {
		QJsonObject out;
		out[u"slug"_q] = slugQ;
		out[u"title"_q] = QString();
		out[u"alreadyJoined"_q] = false;
		out[u"peers"_q] = QJsonArray();
		out[u"error"_q] = u"INVITE_SLUG_INVALID"_q;
		PostJsonEvent("folder_link_info", ToUtf8Json(out));
		return;
	}
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	const auto selfUserId = _session->userId().bare;
	_session->api().request(MTPchatlists_CheckChatlistInvite(
		MTP_string(slugQ)
	)).done([this, alive, capturedSession, slugQ, selfUserId](
			const MTPchatlists_ChatlistInvite &result) {
		if (!*alive || _session != capturedSession || !_session) {
			return;
		}
		auto &owner = _session->data();
		result.match([&](const auto &data) {
			owner.processUsers(data.vusers());
			owner.processChats(data.vchats());
		});
		QString title;
		QString iconEmoji;
		FilterId filterId = 0;
		bool alreadyJoined = false;
		QJsonArray peersArr;
		std::vector<PeerId> joinPeerIds;

		const auto appendPeer = [&](const MTPPeer &mtpPeer, bool added) {
			const auto pid = peerFromMTP(mtpPeer);
			if (!pid) {
				return;
			}
			const auto peer = owner.peer(pid);
			if (!added) {
				joinPeerIds.push_back(pid);
			}
			QJsonObject p;
			p[u"peerId"_q] = QString::number(peer->id.value);
			p[u"title"_q] = peer->name();
			p[u"username"_q] = peer->username();
			p[u"peerKind"_q] = PeerKindString(peer);
			p[u"colorIndex"_q] = static_cast<int>(peer->colorIndex());
			p[u"initials"_q] = PeerInitials(peer->name());
			p[u"hasAvatar"_q] = peer->hasUserpic();
			p[u"alreadyAdded"_q] = added;
			peersArr.append(p);
		};

		result.match([&](const MTPDchatlists_chatlistInvite &data) {
			title = Api::ParseTextWithEntities(_session, data.vtitle()).text;
			iconEmoji = data.vemoticon().value_or_empty();
			for (const auto &p : data.vpeers().v) {
				appendPeer(p, false);
			}
		}, [&](const MTPDchatlists_chatlistInviteAlready &data) {
			alreadyJoined = true;
			filterId = data.vfilter_id().v;
			for (const auto &f : owner.chatsFilters().list()) {
				if (f.id() == filterId) {
					title = f.titleText().text;
					iconEmoji = f.iconEmoji();
					break;
				}
			}
			for (const auto &p : data.vmissing_peers().v) {
				appendPeer(p, false);
			}
			for (const auto &p : data.valready_peers().v) {
				appendPeer(p, true);
			}
		});

		gPendingFolderLinks[slugQ.toStdString()] = CachedFolderLink{
			.selfUserId = selfUserId,
			.filterId = filterId,
			.alreadyJoined = alreadyJoined,
			.peerIds = std::move(joinPeerIds),
		};

		QJsonObject out;
		out[u"slug"_q] = slugQ;
		out[u"title"_q] = title;
		out[u"iconEmoji"_q] = iconEmoji;
		out[u"alreadyJoined"_q] = alreadyJoined;
		out[u"filterId"_q] = static_cast<int>(filterId);
		out[u"peers"_q] = peersArr;
		out[u"error"_q] = QString();
		PostJsonEvent("folder_link_info", ToUtf8Json(out));
	}).fail([this, alive, slugQ](const MTP::Error &error) {
		if (!*alive) {
			return;
		}
		QJsonObject out;
		out[u"slug"_q] = slugQ;
		out[u"title"_q] = QString();
		out[u"alreadyJoined"_q] = false;
		out[u"peers"_q] = QJsonArray();
		out[u"error"_q] = error.type();
		PostJsonEvent("folder_link_info", ToUtf8Json(out));
	}).send();
}

void CoreBridgeController::JoinFolderLink(const std::string &slug) {
	if (!_session) {
		return;
	}
	const auto slugQ = NormalizeFolderLinkSlug(slug);
	const auto emitJoined = [&](bool ok, const QString &err) {
		QJsonObject out;
		out[u"slug"_q] = slugQ;
		out[u"ok"_q] = ok;
		out[u"error"_q] = err;
		PostJsonEvent("folder_link_joined", ToUtf8Json(out));
	};
	if (slugQ.isEmpty()) {
		emitJoined(false, u"INVITE_SLUG_INVALID"_q);
		return;
	}
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	const auto selfUserId = _session->userId().bare;

	const auto executeJoin = [this, alive, capturedSession, slugQ](
			FilterId filterId,
			bool alreadyJoined,
			const std::vector<PeerId> &peerIds) {
		if (!*alive || _session != capturedSession || !_session) {
			return;
		}
		QVector<MTPInputPeer> inputs;
		inputs.reserve(static_cast<int>(peerIds.size()));
		for (const auto pid : peerIds) {
			if (auto *peer = _session->data().peerLoaded(pid);
					peer && PeerInputValid(peer)) {
				inputs.push_back(MTPInputPeer(peer->input()));
			}
		}
		if (inputs.isEmpty()) {
			QJsonObject out;
			out[u"slug"_q] = slugQ;
			out[u"ok"_q] = alreadyJoined;
			out[u"error"_q] = alreadyJoined ? QString() : u"PEERS_EMPTY"_q;
			PostJsonEvent("folder_link_joined", ToUtf8Json(out));
			return;
		}
		const auto onDone = [this, alive, capturedSession, slugQ](
				const MTPUpdates &result) {
			if (!*alive || _session != capturedSession || !_session) {
				return;
			}
			_session->api().applyUpdates(result);
			_session->data().chatsFilters().reload();
			EmitFoldersAndDialogs();
			EmitFoldersDetail();
			QJsonObject out;
			out[u"slug"_q] = slugQ;
			out[u"ok"_q] = true;
			out[u"error"_q] = QString();
			PostJsonEvent("folder_link_joined", ToUtf8Json(out));
		};
		const auto onFail = [this, alive, slugQ](const MTP::Error &error) {
			if (!*alive) {
				return;
			}
			QJsonObject out;
			out[u"slug"_q] = slugQ;
			out[u"ok"_q] = false;
			out[u"error"_q] = error.type();
			PostJsonEvent("folder_link_joined", ToUtf8Json(out));
		};
		if (alreadyJoined && filterId > 0) {
			_session->api().request(MTPchatlists_JoinChatlistUpdates(
				MTP_inputChatlistDialogFilter(MTP_int(filterId)),
				MTP_vector<MTPInputPeer>(std::move(inputs))
			)).done(onDone).fail(onFail).send();
		} else {
			_session->api().request(MTPchatlists_JoinChatlistInvite(
				MTP_string(slugQ),
				MTP_vector<MTPInputPeer>(std::move(inputs))
			)).done(onDone).fail(onFail).send();
		}
	};

	const auto cachedIt = gPendingFolderLinks.find(slugQ.toStdString());
	if (cachedIt != gPendingFolderLinks.end()
			&& cachedIt->second.selfUserId == selfUserId
			&& (!cachedIt->second.peerIds.empty()
				|| cachedIt->second.alreadyJoined)) {
		const auto cached = cachedIt->second;
		gPendingFolderLinks.erase(cachedIt);
		executeJoin(cached.filterId, cached.alreadyJoined, cached.peerIds);
		return;
	}

	_session->api().request(MTPchatlists_CheckChatlistInvite(
		MTP_string(slugQ)
	)).done([this, alive, capturedSession, slugQ, executeJoin](
			const MTPchatlists_ChatlistInvite &result) {
		if (!*alive || _session != capturedSession || !_session) {
			return;
		}
		auto &owner = _session->data();
		result.match([&](const auto &data) {
			owner.processUsers(data.vusers());
			owner.processChats(data.vchats());
		});
		FilterId filterId = 0;
		bool alreadyJoined = false;
		std::vector<PeerId> peerIds;
		result.match([&](const MTPDchatlists_chatlistInvite &data) {
			for (const auto &p : data.vpeers().v) {
				if (const auto pid = peerFromMTP(p)) {
					peerIds.push_back(pid);
				}
			}
		}, [&](const MTPDchatlists_chatlistInviteAlready &data) {
			alreadyJoined = true;
			filterId = data.vfilter_id().v;
			for (const auto &p : data.vmissing_peers().v) {
				if (const auto pid = peerFromMTP(p)) {
					peerIds.push_back(pid);
				}
			}
		});
		executeJoin(filterId, alreadyJoined, peerIds);
	}).fail([this, alive, slugQ](const MTP::Error &error) {
		if (!*alive) {
			return;
		}
		QJsonObject out;
		out[u"slug"_q] = slugQ;
		out[u"ok"_q] = false;
		out[u"error"_q] = error.type();
		PostJsonEvent("folder_link_joined", ToUtf8Json(out));
	}).send();
}

void CoreBridgeController::LoadSavedSublists() {
	if (!_session) {
		return;
	}
	auto &saved = _session->data().savedMessages();
	if (gSavedSublistsSubToken.expired()) {
		auto token = std::make_shared<bool>(true);
		gSavedSublistsSubToken = token;
		const auto alive = _aliveToken;
		auto *capturedSession = _session;
		saved.chatsListChanges(
		) | rpl::on_next([this, alive, capturedSession, token] {
			Q_UNUSED(token);
			if (!*alive || _session != capturedSession || !_session) {
				return;
			}
			EmitSavedSublists(_session);
		}, _sessionLifetime);
	}
	saved.preloadSublists();
	if (!saved.chatsList()->loaded()) {
		saved.loadMore();
	}
	EmitSavedSublists(_session);
}

void ResetDialogsFoldersBridgeStateImpl() {
	gPendingFolderLinks.clear();
	gSavedSublistsSubToken.reset();
	gTopicMsgCountSession = nullptr;
	gTopicMsgCountCache.clear();
	gTopicMsgCountInflight.clear();
}

void CoreBridgeController::EmitSendAsPeers(PeerData *peer) {
	if (!_session || !peer) {
		return;
	}
	const auto key = Main::SendAsKey{ peer, Main::SendAsType::Message };
	const auto &list = _session->sendAsPeers().list(key);
	const auto chosen = list.empty()
		? _session->sendAsPeers().chosen(peer)
		: _session->sendAsPeers().resolveChosen(peer)->id;
	QJsonArray peersArr;
	for (const auto &entry : list) {
		const auto p = entry.peer;
		QString subtitle;
		if (!p->username().isEmpty()) {
			subtitle = u"@"_q + p->username();
		} else if (const auto *ch = p->asChannel()) {
			const int count = ch->membersCount();
			if (count > 0) {
				subtitle = ch->isMegagroup()
					? QStringLiteral("%1 members").arg(FormatGroupedCount(count))
					: QStringLiteral("%1 subscribers").arg(FormatGroupedCount(count));
			} else {
				subtitle = ch->isMegagroup() ? u"Group"_q : u"Channel"_q;
			}
		} else if (p->isSelf()) {
			subtitle = u"Personal account"_q;
		}
		QJsonObject po;
		po[u"peerId"_q] = QString::number(p->id.value);
		po[u"title"_q] = p->name();
		po[u"subtitle"_q] = subtitle;
		po[u"isPremiumRequired"_q] = entry.premiumRequired;
		peersArr.append(po);
	}
	QJsonObject out;
	out[u"peerId"_q] = QString::number(peer->id.value);
	out[u"chosenPeerId"_q] = QString::number(chosen.value);
	out[u"peers"_q] = peersArr;
	PostJsonEvent("send_as_peers", ToUtf8Json(out));
}

void CoreBridgeController::SendAsAction(const std::string &jsonUtf8) {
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
	const auto parsePeerId = [](const QJsonObject &obj, const QString &k) {
		const auto v = obj.value(k);
		if (v.isString()) {
			bool ok = false;
			const auto n = v.toString().trimmed().toULongLong(&ok);
			return ok ? uint64(n) : uint64(0);
		}
		if (v.isDouble()) {
			const double d = v.toDouble();
			constexpr double kMaxExact = 9007199254740991.0; // 2^53 - 1
			if (std::isfinite(d)
				&& d > 0.0
				&& d <= kMaxExact
				&& std::floor(d) == d) {
				return static_cast<uint64>(d);
			}
		}
		return uint64(0);
	};
	const auto peerIdRaw = parsePeerId(o, u"peerId"_q);
	auto *peer = peerIdRaw
		? _session->data().peerLoaded(PeerId(peerIdRaw))
		: nullptr;
	if (!peer) {
		return;
	}
	if (action == u"load"_q) {
		_activeSendAsPeerId = peer->id;
		_sendAsLifetime.destroy();
		const auto alive = _aliveToken;
		auto *capturedSession = _session;
		_session->sendAsPeers().updated() | rpl::on_next(
			[this, alive, capturedSession, targetId = peer->id](
					const Main::SendAsKey &key) {
				if (!*alive || _session != capturedSession || !_session) {
					return;
				}
				if (key.type != Main::SendAsType::Message
						|| key.peer->id != targetId
						|| _activeSendAsPeerId != targetId) {
					return;
				}
				EmitSendAsPeers(key.peer);
			},
			_sendAsLifetime);
		_session->sendAsPeers().refresh(
			{ peer, Main::SendAsType::Message },
			false);
		EmitSendAsPeers(peer);
	} else if (action == u"set"_q) {
		const auto sendAsRaw = parsePeerId(o, u"sendAsPeerId"_q);
		auto *chosenPeer = sendAsRaw
			? _session->data().peerLoaded(PeerId(sendAsRaw))
			: nullptr;
		if (!chosenPeer) {
			return;
		}
		_session->sendAsPeers().saveChosen(peer, chosenPeer);
		EmitSendAsPeers(peer);
	}
}

} // namespace FlutterBridge::detail


namespace FlutterBridge {

using detail::TryController;

void ResetDialogsFoldersBridgeState() {
	detail::ResetDialogsFoldersBridgeStateImpl();
}

void DispatchSelectFolder(int32_t folderKind, int32_t filterId) {
	DispatchOnQtMain([folderKind, filterId] {
		if (auto *c = TryController()) {
			c->SelectFolder(folderKind, filterId);
		}
	});
}

void DispatchLoadMoreDialogs() {
	DispatchOnQtMain([] {
		if (auto *c = TryController()) {
			c->LoadMoreDialogs();
		}
	});
}

void DispatchSetDialogSearch(std::string queryUtf8) {
	DispatchOnQtMain([queryUtf8 = std::move(queryUtf8)] {
		if (auto *c = TryController()) {
			c->SetDialogSearch(queryUtf8);
		}
	});
}

void DispatchMarkChatRead(int64_t peerIdRaw) {
	DispatchOnQtMain([peerIdRaw] {
		if (auto *c = TryController()) {
			c->MarkChatRead(peerIdRaw);
		}
	});
}

void DispatchSetPeerMuted(int64_t peerIdRaw, bool muted) {
	DispatchOnQtMain([peerIdRaw, muted] {
		if (auto *c = TryController()) {
			c->SetPeerMuted(peerIdRaw, muted);
		}
	});
}

void DispatchGlobalSearch(std::string queryUtf8) {
	DispatchOnQtMain([queryUtf8 = std::move(queryUtf8)] {
		if (auto *c = TryController()) {
			c->GlobalSearch(queryUtf8);
		}
	});
}

void DispatchMarkPeerReadExplicit(int64_t peerIdRaw) {
	DispatchOnQtMain([peerIdRaw] {
		if (auto *c = TryController()) {
			c->MarkPeerReadExplicit(peerIdRaw);
		}
	});
}

void DispatchLoadFolders() {
	DispatchOnQtMain([] {
		if (auto *c = TryController()) {
			c->LoadFolders();
		}
	});
}

void DispatchSaveFolder(std::string jsonUtf8) {
	DispatchOnQtMain([jsonUtf8 = std::move(jsonUtf8)] {
		if (auto *c = TryController()) {
			c->SaveFolder(jsonUtf8);
		}
	});
}

void DispatchDeleteFolder(int32_t filterId) {
	DispatchOnQtMain([filterId] {
		if (auto *c = TryController()) {
			c->DeleteFolder(filterId);
		}
	});
}

void DispatchLoadContacts() {
	DispatchOnQtMain([] {
		if (auto *c = TryController()) {
			c->LoadContacts();
		}
	});
}

void DispatchCreateGroup(std::string jsonUtf8) {
	DispatchOnQtMain([jsonUtf8 = std::move(jsonUtf8)] {
		if (auto *c = TryController()) {
			c->CreateGroup(jsonUtf8);
		}
	});
}

void DispatchCreateChannel(std::string jsonUtf8) {
	DispatchOnQtMain([jsonUtf8 = std::move(jsonUtf8)] {
		if (auto *c = TryController()) {
			c->CreateChannel(jsonUtf8);
		}
	});
}

void DispatchLoadForumTopics(int64_t peerIdRaw) {
	DispatchOnQtMain([peerIdRaw] {
		if (auto *c = TryController()) {
			c->LoadForumTopics(peerIdRaw);
		}
	});
}

void DispatchPinDialog(int64_t peerIdRaw, bool pinned) {
	DispatchOnQtMain([peerIdRaw, pinned] {
		if (auto *c = TryController()) {
			c->PinDialog(peerIdRaw, pinned);
		}
	});
}

void DispatchArchiveDialog(int64_t peerIdRaw, bool archived) {
	DispatchOnQtMain([peerIdRaw, archived] {
		if (auto *c = TryController()) {
			c->ArchiveDialog(peerIdRaw, archived);
		}
	});
}

void DispatchMarkDialogUnread(int64_t peerIdRaw, bool unread) {
	DispatchOnQtMain([peerIdRaw, unread] {
		if (auto *c = TryController()) {
			c->MarkDialogUnread(peerIdRaw, unread);
		}
	});
}

void DispatchClearChatHistory(int64_t peerIdRaw, bool revoke) {
	DispatchOnQtMain([peerIdRaw, revoke] {
		if (auto *c = TryController()) {
			c->ClearChatHistory(peerIdRaw, revoke);
		}
	});
}

void DispatchDeleteOrLeaveChat(int64_t peerIdRaw, bool revoke) {
	DispatchOnQtMain([peerIdRaw, revoke] {
		if (auto *c = TryController()) {
			c->DeleteOrLeaveChat(peerIdRaw, revoke);
		}
	});
}

void DispatchJoinPeer(int64_t peerIdRaw) {
	DispatchOnQtMain([peerIdRaw] {
		if (auto *c = TryController()) {
			c->JoinPeer(peerIdRaw);
		}
	});
}

void DispatchResolveUsername(std::string usernameUtf8) {
	DispatchOnQtMain([usernameUtf8 = std::move(usernameUtf8)] {
		if (auto *c = TryController()) {
			c->ResolveUsername(usernameUtf8);
		}
	});
}

void DispatchResolveUsernameInfo(std::string usernameUtf8) {
	DispatchOnQtMain([usernameUtf8 = std::move(usernameUtf8)] {
		if (auto *c = TryController()) {
			c->ResolveUsernameInfo(usernameUtf8);
		}
	});
}

void DispatchLoadPeerInfo(uint64_t peerIdRaw) {
	DispatchOnQtMain([peerIdRaw] {
		if (auto *c = TryController()) {
			c->LoadPeerInfo(peerIdRaw);
		}
	});
}

void DispatchLoadCommonGroups(uint64_t peerIdRaw) {
	DispatchOnQtMain([peerIdRaw] {
		if (auto *c = TryController()) {
			c->LoadCommonGroups(peerIdRaw);
		}
	});
}

void DispatchSendAsAction(std::string jsonUtf8) {
	DispatchOnQtMain([jsonUtf8 = std::move(jsonUtf8)] {
		if (auto *c = TryController()) {
			c->SendAsAction(jsonUtf8);
		}
	});
}

} // namespace FlutterBridge
