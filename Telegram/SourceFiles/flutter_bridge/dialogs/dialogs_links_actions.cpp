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

void ResetFolderLinksState() {
	gPendingFolderLinks.clear();
	gSavedSublistsSubToken.reset();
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
	}).fail([this, alive, capturedSession, peerId, pinned](
			const MTP::Error &error) {
		if (!*alive || _session != capturedSession) {
			return;
		}
		if (_session) {
			if (auto *h = _session->data().historyLoaded(peerId);
					h && h->isPinnedDialog(FilterId()) == pinned) {
				_session->data().setChatPinned(h, FilterId(), !pinned);
			}
			ScheduleDialogsEmit();
		}
		QJsonObject out;
		out[u"ok"_q] = false;
		out[u"action"_q] = u"pin_dialog"_q;
		out[u"error"_q] = error.type();
		PostJsonEvent("wave5_action_result", ToUtf8Json(out));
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
