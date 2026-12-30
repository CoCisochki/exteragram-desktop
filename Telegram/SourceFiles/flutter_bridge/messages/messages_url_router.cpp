#include "flutter_bridge/messages/messages_internal.h"
#include "flutter_bridge/bridge_controller.h"
#include "flutter_bridge/secret_chats/secret_chats_bridge.h"

#include "api/api_editing.h"
#include "api/api_statistics_data_deserialize.h"
#include "base/call_delayed.h"
#include "chat_helpers/stickers_dice_pack.h"
#include "chat_helpers/stickers_gift_box_pack.h"
#include "core/local_url_handlers.h"
#include "data/data_auto_download.h"
#include "data/data_download_manager.h"
#include "data/data_message_reactions.h"
#include "data/data_saved_messages.h"
#include "data/data_statistics.h"
#include "data/data_statistics_chart.h"
#include "data/data_todo_list.h"
#include "history/history_unread_things.h"
#include "main/main_session_settings.h"

#include <QtCore/QFileInfo>
#include <QtCore/QRegularExpression>
#include <QtCore/QUrl>
#include <QtCore/QUrlQuery>
#include <cmath>

namespace FlutterBridge::detail {

namespace {

void HandleOpenTelegramUrlImpl(
		CoreBridgeController &ctrl,
		const QJsonObject &obj,
		const ExtraActionContext &ctx) {
	auto *const ctrlPtr = &ctrl;
	const auto alive = ctx.alive;
	auto *capturedSession = ctx.capturedSession;

		auto rawUrl = obj.value(u"url"_q).toString().trimmed();
		if (rawUrl.isEmpty()) {
			rawUrl = obj.value(u"arg1"_q).toString().trimmed();
		}
		if (rawUrl.isEmpty()) {
			return;
		}
		static const QRegularExpression giftCodeRe(
			u"^(?:https?://)?(?:www\\.)?(?:telegram\\.(?:me|dog)|t\\.me)/giftcode/([a-zA-Z0-9\\_\\-]+)(?:\\?.*|#.*)?$"_q,
			QRegularExpression::CaseInsensitiveOption);
		if (const auto gm = giftCodeRe.match(rawUrl); gm.hasMatch()) {
			QJsonObject act;
			act[u"type"_q] = u"giftcode"_q;
			act[u"slug"_q] = gm.captured(1);
			PostJsonEvent("deeplink_action", ToUtf8Json(act));
			return;
		}
		const auto local = Core::TryConvertUrlToLocal(rawUrl);
		const auto emitAction = [](const QString &type, const QJsonObject &extra) {
			QJsonObject act = extra;
			act[u"type"_q] = type;
			PostJsonEvent("deeplink_action", ToUtf8Json(act));
		};
		if (!local.startsWith(u"tg://"_q, Qt::CaseInsensitive)) {
			QJsonObject extra;
			extra[u"url"_q] = local;
			if (local.contains(u"/iv?"_q, Qt::CaseInsensitive)) {
				emitAction(u"iv"_q, extra);
			} else {
				emitAction(u"external"_q, extra);
			}
			return;
		}
		const QUrl qurl(local);
		const QString host = qurl.host().toLower();
		const QUrlQuery q(qurl);
		const auto param = [&](const QString &k) {
			return q.queryItemValue(k, QUrl::FullyDecoded).trimmed();
		};
		const auto parseChannelBareId = [](const QString &raw) -> uint64_t {
			bool ok = false;
			auto v = raw.trimmed().toLongLong(&ok);
			if (!ok || v == 0 || v == std::numeric_limits<long long>::min()) {
				return 0;
			}
			if (v < 0) {
				const auto s = QString::number(v);
				if (s.startsWith(u"-100"_q) && s.size() > 4) {
					v = s.mid(4).toLongLong(&ok);
					if (!ok || v <= 0) {
						return 0;
					}
				} else {
					return 0;
				}
			}
			return static_cast<uint64_t>(v);
		};
		const auto navigateToPeerTarget = [ctrlPtr, ctx, alive](
				not_null<PeerData*> peer,
				int64_t postId,
				int64_t topicId,
				int64_t commentId,
				const QString &startParam,
				const QString &startApp,
				const QString &appName,
				bool openProfileOnly,
				bool isBoost) {
			if (isBoost) {
				QJsonObject extra;
				extra[u"peerId"_q] = QString::number(peer->id.value);
				extra[u"title"_q] = peer->name();
				extra[u"type"_q] = u"boost"_q;
				PostJsonEvent("deeplink_action", ToUtf8Json(extra));
				return;
			}
			if (!startApp.isEmpty() || !appName.isEmpty()) {
				QJsonObject extra;
				extra[u"type"_q] = u"mini_app"_q;
				extra[u"peerId"_q] = QString::number(peer->id.value);
				extra[u"botUsername"_q] = peer->username();
				extra[u"botTitle"_q] = peer->name();
				extra[u"startParam"_q] = startApp;
				extra[u"appName"_q] = appName;
				PostJsonEvent("deeplink_action", ToUtf8Json(extra));
				return;
			}
			int64_t effectiveTopic = topicId;
			if (effectiveTopic <= 0 && postId > 0 && peer->isForum()
					&& peer->forumTopicFor(MsgId(static_cast<int32>(postId)))) {
				effectiveTopic = postId;
			}
			if (effectiveTopic > 0) {
				QJsonObject act;
				act[u"peerId"_q] = QString::number(peer->id.value);
				act[u"topicRootId"_q] = QString::number(effectiveTopic);
				PostJsonEvent("chat_activated", ToUtf8Json(act));
				ctrlPtr->OpenForumTopic(
					static_cast<int64_t>(peer->id.value),
					effectiveTopic,
					false);
				if (postId > 0 && postId != effectiveTopic) {
					ctrlPtr->JumpToMessage(
						static_cast<int64_t>(peer->id.value),
						postId);
				}
			} else if (commentId > 0 && postId > 0) {
				const auto reqSession = *ctx.session;
				if (reqSession
						&& HasValidPeerInput(peer)
						&& postId <= std::numeric_limits<int32>::max()
						&& commentId <= std::numeric_limits<int32>::max()) {
					reqSession->api().request(MTPmessages_GetDiscussionMessage(
						peer->input(),
						MTP_int(MsgId(static_cast<int32>(postId)))
					)).done([ctrlPtr, ctx, alive, reqSession, commentId](
							const MTPmessages_DiscussionMessage &result) {
						if (!*alive || (*ctx.session) != reqSession || !(*ctx.session)) {
							return;
						}
						result.match([&](const MTPDmessages_discussionMessage &data) {
							(*ctx.session)->data().processUsers(data.vusers());
							(*ctx.session)->data().processChats(data.vchats());
							(*ctx.session)->data().processMessages(
								data.vmessages(),
								NewMessageType::Existing);
							const auto &list = data.vmessages().v;
							if (list.isEmpty()) {
								return;
							}
							PeerId dPeer;
							MsgId dMsgId;
							list.front().match([&](const MTPDmessage &md) {
								dPeer = peerFromMTP(md.vpeer_id());
								dMsgId = MsgId(md.vid().v);
							}, [&](const MTPDmessageService &ms) {
								dPeer = peerFromMTP(ms.vpeer_id());
								dMsgId = MsgId(ms.vid().v);
							}, [](const MTPDmessageEmpty &) {});
							if (dPeer && dMsgId > 0) {
								QJsonObject act;
								act[u"peerId"_q] = QString::number(
									static_cast<qulonglong>(dPeer.value));
								act[u"topicRootId"_q] = QString::number(dMsgId.bare);
								PostJsonEvent("chat_activated", ToUtf8Json(act));
								ctrlPtr->OpenForumTopic(
									static_cast<int64_t>(dPeer.value),
									static_cast<int64_t>(dMsgId.bare),
									true);
								ctrlPtr->JumpToMessage(
									static_cast<int64_t>(dPeer.value),
									commentId);
							}
						});
					}).fail([ctx, alive, reqSession](const MTP::Error &error) {
						if (!*alive || (*ctx.session) != reqSession) {
							return;
						}
						QJsonObject out;
						out[u"ok"_q] = false;
						out[u"action"_q] = u"open_discussion"_q;
						out[u"error"_q] = error.type();
						PostJsonEvent("wave5_action_result", ToUtf8Json(out));
					}).send();
				} else {
					ctrlPtr->OpenDiscussion(
						static_cast<int64_t>(peer->id.value),
						postId);
				}
			} else {
				QJsonObject act;
				act[u"peerId"_q] = QString::number(peer->id.value);
				act[u"topicRootId"_q] = u"0"_q;
				PostJsonEvent("chat_activated", ToUtf8Json(act));
				if (postId > 0) {
					ctrlPtr->JumpToMessage(
						static_cast<int64_t>(peer->id.value),
						postId);
				} else {
					ctrlPtr->OpenChat(static_cast<int64_t>(peer->id.value));
				}
			}
			if (!startParam.isEmpty() && peer->isBot()) {
				QJsonObject extra;
				extra[u"type"_q] = u"bot_start"_q;
				extra[u"peerId"_q] = QString::number(peer->id.value);
				extra[u"startParam"_q] = startParam;
				PostJsonEvent("deeplink_action", ToUtf8Json(extra));
			}
			if (openProfileOnly) {
				QJsonObject extra;
				extra[u"type"_q] = u"open_profile"_q;
				extra[u"peerId"_q] = QString::number(peer->id.value);
				PostJsonEvent("deeplink_action", ToUtf8Json(extra));
			}
			ctrlPtr->ScheduleDialogsEmit();
		};
		capturedSession = (*ctx.session);

		if (host == u"resolve"_q) {
			const auto domain = param(u"domain"_q);
			const auto phone = param(u"phone"_q);
			const auto postId = param(u"post"_q).toLongLong();
			const auto topicId = std::max(
				param(u"topic"_q).toLongLong(),
				param(u"thread"_q).toLongLong());
			const auto commentId = param(u"comment"_q).toLongLong();
			const auto startParam = param(u"start"_q);
			const auto startApp = param(u"startapp"_q);
			const auto appName = param(u"appname"_q);
			const bool openProfileOnly = q.hasQueryItem(u"profile"_q);
			const bool isBoost = q.hasQueryItem(u"boost"_q);

			const auto handleResolved = [ctx, alive, capturedSession, navigateToPeerTarget, postId, topicId, commentId, startParam, startApp, appName, openProfileOnly, isBoost](
					const MTPcontacts_ResolvedPeer &res) {
				if (!*alive || (*ctx.session) != capturedSession || !(*ctx.session)) {
					return;
				}
				const auto &data = res.data();
				(*ctx.session)->data().processUsers(data.vusers());
				(*ctx.session)->data().processChats(data.vchats());
				const auto peerId = peerFromMTP(data.vpeer());
				if (auto *peer = peerId ? (*ctx.session)->data().peerLoaded(peerId) : nullptr) {
					navigateToPeerTarget(
						peer,
						postId,
						topicId,
						commentId,
						startParam,
						startApp,
						appName,
						openProfileOnly,
						isBoost);
				}
			};
			const auto handleFail = [alive, emitAction](const MTP::Error &error) {
				if (!*alive) {
					return;
				}
				QJsonObject extra;
				extra[u"error"_q] = error.type();
				emitAction(u"error"_q, extra);
			};
			if (!phone.isEmpty()) {
				(*ctx.session)->api().request(MTPcontacts_ResolvePhone(
					MTP_string(phone)
				)).done(handleResolved).fail(handleFail).send();
			} else if (!domain.isEmpty()) {
				(*ctx.session)->api().request(MTPcontacts_ResolveUsername(
					MTP_flags(0),
					MTP_string(domain),
					MTP_string()
				)).done(handleResolved).fail(handleFail).send();
			}
			return;
		}

		if (host == u"privatepost"_q) {
			const auto channelBare = parseChannelBareId(param(u"channel"_q));
			const auto postId = param(u"post"_q).toLongLong();
			const auto topicId = std::max(
				param(u"topic"_q).toLongLong(),
				param(u"thread"_q).toLongLong());
			const auto commentId = param(u"comment"_q).toLongLong();
			if (channelBare == 0) {
				return;
			}
			const auto chPeerId = peerFromChannel(ChannelId(channelBare));
			if (auto *peer = (*ctx.session)->data().peerLoaded(chPeerId)) {
				navigateToPeerTarget(
					peer,
					postId,
					topicId,
					commentId,
					QString(),
					QString(),
					QString(),
					false,
					false);
				return;
			}
			// Requesting a private channel with access_hash 0 always fails with PEER_ID_INVALID/CHANNEL_INVALID.
			QJsonObject extra;
			extra[u"error"_q] = u"CHANNEL_NOT_ACCESSIBLE"_q;
			emitAction(u"error"_q, extra);
			return;
		}

		if (host == u"join"_q) {
			const auto hash = param(u"invite"_q);
			if (hash.isEmpty()) {
				return;
			}
			(*ctx.session)->api().request(MTPmessages_CheckChatInvite(
				MTP_string(hash)
			)).done([ctrlPtr, ctx, alive, capturedSession, hash, emitAction](
					const MTPChatInvite &result) {
				if (!*alive || (*ctx.session) != capturedSession || !(*ctx.session)) {
					return;
				}
				result.match([&](const MTPDchatInviteAlready &d) {
					const auto chat = (*ctx.session)->data().processChat(d.vchat());
					QJsonObject act;
					act[u"peerId"_q] = QString::number(chat->id.value);
					act[u"topicRootId"_q] = u"0"_q;
					PostJsonEvent("chat_activated", ToUtf8Json(act));
					ctrlPtr->OpenChat(static_cast<int64_t>(chat->id.value));
				}, [&](const MTPDchatInvitePeek &d) {
					const auto chat = (*ctx.session)->data().processChat(d.vchat());
					QJsonObject act;
					act[u"peerId"_q] = QString::number(chat->id.value);
					act[u"topicRootId"_q] = u"0"_q;
					PostJsonEvent("chat_activated", ToUtf8Json(act));
					ctrlPtr->OpenChat(static_cast<int64_t>(chat->id.value));
				}, [&](const MTPDchatInvite &d) {
					QJsonObject info;
					info[u"hash"_q] = hash;
					info[u"title"_q] = qs(d.vtitle());
					info[u"about"_q] = d.vabout()
						? qs(*d.vabout())
						: QString();
					info[u"participantsCount"_q] = d.vparticipants_count().v;
					info[u"isChannel"_q] = d.is_channel();
					info[u"isBroadcast"_q] = d.is_broadcast();
					info[u"isMegagroup"_q] = d.is_megagroup();
					info[u"isRequestNeeded"_q] = d.is_request_needed();
					info[u"isVerified"_q] = d.is_verified();
					info[u"isScam"_q] = d.is_scam();
					info[u"isFake"_q] = d.is_fake();
					PostJsonEvent("chat_invite_info", ToUtf8Json(info));
				});
			}).fail([alive, emitAction](const MTP::Error &error) {
				if (!*alive) {
					return;
				}
				QJsonObject extra;
				extra[u"error"_q] = error.type();
				emitAction(u"error"_q, extra);
			}).send();
			return;
		}

		if (host == u"addlist"_q) {
			const auto slug = param(u"slug"_q);
			if (!slug.isEmpty()) {
				QJsonObject extra;
				extra[u"slug"_q] = slug;
				emitAction(u"addlist"_q, extra);
			}
			return;
		}

		if (host == u"addstickers"_q || host == u"addemoji"_q) {
			const auto set = param(u"set"_q);
			if (!set.isEmpty()) {
				ctrlPtr->LoadStickerSetPreview(0, 0, set.toStdString());
				QJsonObject extra;
				extra[u"set"_q] = set;
				extra[u"isEmoji"_q] = (host == u"addemoji"_q);
				emitAction(u"sticker_set"_q, extra);
			}
			return;
		}

		if (host == u"nft"_q) {
			const auto slug = param(u"slug"_q);
			if (!slug.isEmpty()) {
				OpenUniqueGiftBySlugFromBridge(*ctrlPtr, (*ctx.session), slug, ctx.alive);
			}
			return;
		}

		if (host == u"giftcode"_q) {
			const auto slug = param(u"slug"_q);
			if (!slug.isEmpty()) {
				QJsonObject extra;
				extra[u"slug"_q] = slug;
				emitAction(u"giftcode"_q, extra);
			}
			return;
		}

		if (host == u"boost"_q) {
			const auto domain = param(u"domain"_q);
			const auto channelParam = param(u"channel"_q);
			const auto channelBare = parseChannelBareId(
				channelParam.isEmpty() ? param(u"c"_q) : channelParam);
			if (channelBare > 0) {
				const auto chPeerId = peerFromChannel(ChannelId(channelBare));
				if (auto *peer = (*ctx.session)->data().peerLoaded(chPeerId)) {
					navigateToPeerTarget(
						peer, 0, 0, 0, QString(), QString(), QString(), false, true);
					return;
				}
			}
			if (!domain.isEmpty()) {
				(*ctx.session)->api().request(MTPcontacts_ResolveUsername(
					MTP_flags(0),
					MTP_string(domain),
					MTP_string()
				)).done([alive, capturedSession, navigateToPeerTarget, emitAction, ctx](
						const MTPcontacts_ResolvedPeer &res) {
					if (!*alive || (*ctx.session) != capturedSession || !(*ctx.session)) {
						return;
					}
					const auto &data = res.data();
					(*ctx.session)->data().processUsers(data.vusers());
					(*ctx.session)->data().processChats(data.vchats());
					const auto peerId = peerFromMTP(data.vpeer());
					if (auto *peer = peerId ? (*ctx.session)->data().peerLoaded(peerId) : nullptr) {
						navigateToPeerTarget(
							peer, 0, 0, 0, QString(), QString(), QString(), false, true);
					} else {
						QJsonObject extra;
						extra[u"error"_q] = u"CHANNEL_NOT_FOUND"_q;
						emitAction(u"error"_q, extra);
					}
				}).fail([alive, emitAction](const MTP::Error &error) {
					if (!*alive) {
						return;
					}
					QJsonObject extra;
					extra[u"error"_q] = error.type();
					emitAction(u"error"_q, extra);
				}).send();
				return;
			}
			QJsonObject extra;
			extra[u"error"_q] = (channelBare > 0)
				? u"CHANNEL_NOT_ACCESSIBLE"_q
				: u"INVALID_BOOST_LINK"_q;
			emitAction(u"error"_q, extra);
			return;
		}

		if (host == u"user"_q) {
			const auto uid = param(u"id"_q).toULongLong();
			if (uid > 0) {
				const auto peerId = peerFromUser(UserId(uid));
				if (auto *peer = (*ctx.session)->data().peerLoaded(peerId)) {
					navigateToPeerTarget(
						peer, 0, 0, 0, QString(), QString(), QString(), true, false);
				} else {
					QJsonObject extra;
					extra[u"error"_q] = u"USER_NOT_FOUND"_q;
					emitAction(u"error"_q, extra);
				}
			}
			return;
		}

		if (host == u"openmessage"_q) {
			const auto uid = param(u"user_id"_q).toULongLong();
			const auto cid = param(u"chat_id"_q).toULongLong();
			const auto mid = param(u"message_id"_q).toLongLong();
			PeerId targetId;
			if (cid > 0) {
				const auto chId = peerFromChannel(ChannelId(cid));
				targetId = (*ctx.session)->data().peerLoaded(chId)
					? chId
					: peerFromChat(ChatId(cid));
			} else if (uid > 0) {
				targetId = peerFromUser(UserId(uid));
			}
			if (targetId) {
				if (auto *peer = (*ctx.session)->data().peerLoaded(targetId)) {
					navigateToPeerTarget(
						peer, mid, 0, 0, QString(), QString(), QString(), false, false);
				}
			}
			return;
		}

		if (host == u"msg_url"_q) {
			QJsonObject extra;
			extra[u"url"_q] = param(u"url"_q);
			extra[u"text"_q] = param(u"text"_q);
			emitAction(u"share"_q, extra);
			return;
		}

		if (host == u"socks"_q || host == u"proxy"_q || host == u"webproxy"_q) {
			QJsonObject extra;
			extra[u"kind"_q] = host;
			extra[u"server"_q] = param(u"server"_q);
			extra[u"port"_q] = param(u"port"_q).toInt();
			extra[u"user"_q] = param(u"user"_q);
			extra[u"pass"_q] = param(u"pass"_q);
			extra[u"secret"_q] = param(u"secret"_q);
			emitAction(u"proxy"_q, extra);
			return;
		}

		if (host == u"invoice"_q) {
			QJsonObject extra;
			extra[u"slug"_q] = param(u"slug"_q);
			emitAction(u"invoice"_q, extra);
			return;
		}

		if (host == u"stargift_auction"_q) {
			QJsonObject extra;
			extra[u"slug"_q] = param(u"slug"_q);
			emitAction(u"auction"_q, extra);
			return;
		}

		if (host == u"stars"_q || host == u"stars_topup"_q) {
			emitAction(u"stars"_q, {});
			return;
		}

		if (host == u"ton"_q || host == u"grams"_q || host == u"sendgrams"_q) {
			emitAction(u"wallet"_q, {});
			return;
		}

		if (host == u"premium_offer"_q || host == u"premium_multigift"_q) {
			emitAction(u"premium"_q, {});
			return;
		}

		if (host == u"settings"_q) {
			QJsonObject extra;
			extra[u"section"_q] = qurl.path();
			emitAction(u"settings"_q, extra);
			return;
		}

		QJsonObject extra;
		extra[u"url"_q] = rawUrl;
		emitAction(u"external"_q, extra);
		return;
}

} // namespace

bool HandleExtraOpenTelegramUrl(
		CoreBridgeController &ctrl,
		const QJsonObject &obj,
		const QString &action,
		const ExtraActionContext &ctx) {
	if (action != u"open_telegram_url"_q) {
		return false;
	}
	HandleOpenTelegramUrlImpl(ctrl, obj, ctx);
	return true;
}

} // namespace FlutterBridge::detail
