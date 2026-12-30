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

using A = ChatAdminRight;

} // namespace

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
			const bool hasRank = o.contains(u"rank"_q);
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
				_pendingAvatars.erase(peerIdRaw);
				_avatarOrder.erase(
					std::remove(_avatarOrder.begin(), _avatarOrder.end(), peerIdRaw),
					_avatarOrder.end());
				RequestAvatar(static_cast<int64_t>(peerIdRaw), 128);
				report(true);
			});
	} else if (action == u"clear_photo"_q) {
		const auto onDone = [this, alive, capturedSession, peerIdRaw, report](
				const MTPUpdates &r) {
			if (!*alive || _session != capturedSession || !_session) return;
			capturedSession->api().applyUpdates(r);
			_avatarViews.erase(peerIdRaw);
			_pendingAvatars.erase(peerIdRaw);
			_avatarOrder.erase(
				std::remove(_avatarOrder.begin(), _avatarOrder.end(), peerIdRaw),
				_avatarOrder.end());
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
				if (const auto parsed = ParseExactInt64(v); parsed && *parsed > 0) {
					addRawId(static_cast<uint64_t>(*parsed));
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
			if (const auto parsed = ParseExactInt64(o.value(u"userPeerId"_q));
					parsed && *parsed > 0) {
				addRawId(static_cast<uint64_t>(*parsed));
			}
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

} // namespace FlutterBridge::detail
