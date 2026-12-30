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

bool HandleExtraProfileStatusAction(
		CoreBridgeController &ctrl,
		const QJsonObject &obj,
		const QString &action,
		const ExtraActionContext &ctx) {
	auto *const ctrlPtr = &ctrl;
	const auto alive = ctx.alive;
	auto *capturedSession = ctx.capturedSession;

	if (action == u"load_peer_photos"_q) {
		const auto peerIdRaw = ParseJsonU64(obj, u"peerId"_q);
		ctrlPtr->LoadPeerPhotos(peerIdRaw);
		return true;
	}

	if (action == u"delete_profile_photo"_q) {
		const auto photoIdRaw = ParseJsonU64(obj, u"photoId"_q);
		const auto photoId = static_cast<PhotoId>(photoIdRaw);
		if (!photoId) {
			return true;
		}
		const auto self = (*ctx.session)->user();
		const auto selfRaw = static_cast<uint64_t>(self->id.value);
		if (self->userpicPhotoId() == photoId) {
			(*ctx.session)->api().request(MTPphotos_UpdateProfilePhoto(
				MTP_flags(0),
				MTPInputUser(),
				MTP_inputPhotoEmpty()
			)).done([ctrlPtr, ctx, alive, capturedSession, selfRaw, photoId](
					const MTPphotos_Photo &) {
				if (!*alive || (*ctx.session) != capturedSession || !(*ctx.session)) {
					return;
				}
				const auto me = (*ctx.session)->user();
				me->setPhoto(MTP_userProfilePhotoEmpty());
				(*ctx.session)->storage().remove(
					Storage::UserPhotosRemoveOne(peerToUser(me->id), photoId));
				(*ctx.avatarViews).erase(selfRaw);
				(*ctx.pendingAvatars).erase(selfRaw);
				me->updateFull();
				ctrlPtr->RequestAvatar(static_cast<int64_t>(selfRaw), 88);
				ctrlPtr->EmitSessionState();
				ctrlPtr->LoadPeerPhotos(selfRaw);
			}).send();
			return true;
		}
		const auto photo = (*ctx.session)->data().photo(photoId);
		if (photo->isNull()) {
			return true;
		}
		(*ctx.session)->api().request(MTPphotos_DeletePhotos(
			MTP_vector<MTPInputPhoto>(1, photo->mtpInput())
		)).done([ctrlPtr, ctx, alive, capturedSession, selfRaw, photoId](
				const auto &) {
			if (!*alive || (*ctx.session) != capturedSession || !(*ctx.session)) {
				return;
			}
			const auto me = (*ctx.session)->user();
			(*ctx.session)->storage().remove(
				Storage::UserPhotosRemoveOne(peerToUser(me->id), photoId));
			(*ctx.avatarViews).erase(selfRaw);
			(*ctx.pendingAvatars).erase(selfRaw);
			me->updateFull();
			ctrlPtr->RequestAvatar(static_cast<int64_t>(selfRaw), 88);
			ctrlPtr->LoadPeerPhotos(selfRaw);
		}).send();
		return true;
	}

	if (action == u"set_main_photo"_q) {
		const auto photoIdRaw = ParseJsonU64(obj, u"photoId"_q);
		const auto photoId = static_cast<PhotoId>(photoIdRaw);
		if (!photoId) {
			return true;
		}
		const auto photo = (*ctx.session)->data().photo(photoId);
		if (photo->isNull()) {
			return true;
		}
		const auto self = (*ctx.session)->user();
		const auto selfRaw = static_cast<uint64_t>(self->id.value);
		(*ctx.session)->api().request(MTPphotos_UpdateProfilePhoto(
			MTP_flags(0),
			MTPInputUser(),
			photo->mtpInput()
		)).done([ctrlPtr, ctx, alive, capturedSession, selfRaw, photoId](
				const MTPphotos_Photo &result) {
			if (!*alive || (*ctx.session) != capturedSession || !(*ctx.session)) {
				return;
			}
			const auto me = (*ctx.session)->user();
			const auto newPhoto = (*ctx.session)->data().processPhoto(
				result.data().vphoto());
			(*ctx.session)->data().processUsers(result.data().vusers());
			(*ctx.session)->storage().replace(Storage::UserPhotosReplace(
				peerToUser(me->id),
				photoId,
				newPhoto->id));
			(*ctx.avatarViews).erase(selfRaw);
			(*ctx.pendingAvatars).erase(selfRaw);
			me->updateFull();
			ctrlPtr->RequestAvatar(static_cast<int64_t>(selfRaw), 88);
			ctrlPtr->EmitSessionState();
			ctrlPtr->LoadPeerPhotos(selfRaw);
		}).send();
		return true;
	}

	if (action == u"get_collectible_info"_q) {
		auto entity = obj.value(u"arg1"_q).toString().trimmed();
		if (entity.isEmpty()) {
			entity = obj.value(u"entity"_q).toString().trimmed();
		}
		const auto ownerPeerIdRaw = ParseJsonU64(obj, u"peerId"_q);
		const auto ownerPeerIdStr = QString::number(
			static_cast<qulonglong>(ownerPeerIdRaw));
		if (entity.isEmpty()) {
			QJsonObject out;
			out[u"entity"_q] = entity;
			out[u"ownerPeerId"_q] = ownerPeerIdStr;
			out[u"error"_q] = u"INVALID_ENTITY"_q;
			PostJsonEvent("collectible_info", ToUtf8Json(out));
			return true;
		}
		const auto input = entity.startsWith(u'+')
			? MTP_inputCollectiblePhone(MTP_string(entity))
			: MTP_inputCollectibleUsername(MTP_string(
				entity.startsWith(u'@') ? entity.mid(1) : entity));
		(*ctx.session)->api().request(MTPfragment_GetCollectibleInfo(
			input
		)).done([alive, entity, ownerPeerIdStr](
				const MTPfragment_CollectibleInfo &r) {
			if (!*alive) {
				return;
			}
			const auto &d = r.data();
			QJsonObject out;
			out[u"entity"_q] = entity;
			out[u"ownerPeerId"_q] = ownerPeerIdStr;
			out[u"purchaseDate"_q] = static_cast<qint64>(d.vpurchase_date().v);
			out[u"currency"_q] = qs(d.vcurrency());
			out[u"amount"_q] = static_cast<qint64>(d.vamount().v);
			out[u"cryptoCurrency"_q] = qs(d.vcrypto_currency());
			out[u"cryptoAmount"_q] = static_cast<qint64>(d.vcrypto_amount().v);
			out[u"url"_q] = qs(d.vurl());
			PostJsonEvent("collectible_info", ToUtf8Json(out));
		}).fail([alive, entity, ownerPeerIdStr](const MTP::Error &e) {
			if (!*alive) {
				return;
			}
			QJsonObject out;
			out[u"entity"_q] = entity;
			out[u"ownerPeerId"_q] = ownerPeerIdStr;
			out[u"error"_q] = e.type();
			PostJsonEvent("collectible_info", ToUtf8Json(out));
		}).send();
		return true;
	}

	if (action == u"get_unique_gift_value_info"_q) {
		auto slug = obj.value(u"arg1"_q).toString().trimmed();
		if (slug.isEmpty()) {
			slug = obj.value(u"slug"_q).toString().trimmed();
		}
		if (slug.isEmpty()) {
			QJsonObject out;
			out[u"slug"_q] = slug;
			out[u"error"_q] = u"INVALID_SLUG"_q;
			PostJsonEvent("unique_gift_value_info", ToUtf8Json(out));
			return true;
		}
		(*ctx.session)->api().request(MTPpayments_GetUniqueStarGiftValueInfo(
			MTP_string(slug)
		)).done([alive, slug](const MTPpayments_UniqueStarGiftValueInfo &r) {
			if (!*alive) {
				return;
			}
			const auto &d = r.data();
			QJsonObject out;
			out[u"slug"_q] = slug;
			out[u"currency"_q] = qs(d.vcurrency());
			out[u"valuePrice"_q] = static_cast<qint64>(d.vvalue().v);
			out[u"initialSaleDate"_q] = static_cast<qint64>(
				d.vinitial_sale_date().v);
			out[u"initialPriceStars"_q] = static_cast<qint64>(
				d.vinitial_sale_stars().v);
			out[u"initialSalePrice"_q] = static_cast<qint64>(
				d.vinitial_sale_price().v);
			out[u"lastSaleDate"_q] = static_cast<qint64>(
				d.vlast_sale_date().value_or_empty());
			out[u"lastSalePrice"_q] = static_cast<qint64>(
				d.vlast_sale_price().value_or_empty());
			out[u"lastSaleFragment"_q] = d.is_last_sale_on_fragment();
			out[u"minimumPrice"_q] = static_cast<qint64>(
				d.vfloor_price().value_or_empty());
			out[u"averagePrice"_q] = static_cast<qint64>(
				d.vaverage_price().value_or_empty());
			out[u"forSaleOnTelegram"_q] = static_cast<int>(
				d.vlisted_count().value_or_empty());
			out[u"forSaleOnFragment"_q] = static_cast<int>(
				d.vfragment_listed_count().value_or_empty());
			out[u"fragmentUrl"_q] = qs(
				d.vfragment_listed_url().value_or_empty());
			PostJsonEvent("unique_gift_value_info", ToUtf8Json(out));
		}).fail([alive, slug](const MTP::Error &e) {
			if (!*alive) {
				return;
			}
			QJsonObject out;
			out[u"slug"_q] = slug;
			out[u"error"_q] = e.type();
			PostJsonEvent("unique_gift_value_info", ToUtf8Json(out));
		}).send();
		return true;
	}

	if (action == u"load_emoji_statuses"_q) {
		ctrlPtr->LoadEmojiStatuses();
		return true;
	}

	if (action == u"search_emoji_statuses"_q) {
		const auto query = obj.value(u"query"_q).toString();
		const auto emoticon = obj.value(u"emoticon"_q).toString();
		QStringList emoticons;
		if (const auto arrVal = obj.value(u"emoticons"_q); arrVal.isArray()) {
			const auto arr = arrVal.toArray();
			emoticons.reserve(arr.size());
			for (const auto &v : arr) {
				const auto s = v.toString();
				if (!s.isEmpty()) {
					emoticons.append(s);
				}
			}
		}
		ctrlPtr->SearchEmojiStatuses(query, emoticon, emoticons);
		return true;
	}

	if (action == u"toggle_custom_emoji_set"_q) {
		auto setId = ParseJsonU64(obj, u"setId"_q);
		if (setId == 0) {
			setId = ParseJsonU64(obj, u"arg1"_q);
		}
		const bool install = obj.value(u"install"_q).toBool(true);
		ctrlPtr->ToggleCustomEmojiSet(setId, install);
		return true;
	}

	if (action == u"update_emoji_status"_q) {
		const auto peerIdRaw = ParseJsonU64(obj, u"peerId"_q);
		PeerData *targetPeer = (peerIdRaw != 0)
			? ResolvePeerForBridge((*ctx.session), peerIdRaw)
			: (*ctx.session)->user().get();
		auto arg1 = obj.value(u"arg1"_q).toString().trimmed();
		if (arg1.isEmpty()) {
			arg1 = obj.value(u"documentId"_q).toString().trimmed();
		}
		if (arg1.isEmpty()) {
			arg1 = obj.value(u"docId"_q).toString().trimmed();
		}
		auto arg2 = obj.value(u"arg2"_q).toString().trimmed();
		if (arg2.isEmpty() && obj.contains(u"until"_q)) {
			arg2 = QString::number(ParseJsonI64(obj, u"until"_q));
		}
		TimeId until = 0;
		if (!arg2.isEmpty()) {
			bool okUntil = false;
			const auto parsedUntil = arg2.toLongLong(&okUntil);
			if (okUntil && parsedUntil > 0) {
				until = static_cast<TimeId>(parsedUntil);
			}
		}
		using EFlag = MTPDemojiStatus::Flag;
		using CFlag = MTPDinputEmojiStatusCollectible::Flag;
		DocumentId docId = 0;
		uint64_t collectibleId = ParseJsonU64(obj, u"collectibleId"_q);
		bool isCollectible = (collectibleId != 0);
		if (arg1.startsWith(u"collectible:"_q)) {
			isCollectible = true;
			bool okCol = false;
			collectibleId = static_cast<uint64_t>(
				arg1.mid(12).toULongLong(&okCol));
			if (!okCol) {
				collectibleId = 0;
			}
		} else if (!isCollectible && !arg1.isEmpty() && arg1 != u"0"_q) {
			bool okDoc = false;
			docId = static_cast<DocumentId>(arg1.toULongLong(&okDoc));
			if (!okDoc) {
				docId = 0;
			}
		}
		const auto emitResult = [docId, collectibleId, until](
				bool ok,
				const QString &error,
				DocumentId resolvedDocId = 0) {
			QJsonObject out;
			out[u"ok"_q] = ok;
			out[u"error"_q] = error;
			out[u"docId"_q] = QString::number(static_cast<qulonglong>(
				resolvedDocId ? resolvedDocId : docId));
			out[u"collectibleId"_q] = QString::number(
				static_cast<qulonglong>(collectibleId));
			out[u"until"_q] = static_cast<qint64>(until);
			PostJsonEvent("emoji_status_result", ToUtf8Json(out));
		};
		if (!targetPeer || (!targetPeer->isSelf() && !targetPeer->isChannel())) {
			emitResult(false, u"UNSUPPORTED_PEER"_q);
			return true;
		}
		const auto status = isCollectible
			? (collectibleId != 0
				? MTP_inputEmojiStatusCollectible(
					MTP_flags(until ? CFlag::f_until : CFlag()),
					MTP_long(collectibleId),
					MTP_int(until))
				: MTP_emojiStatusEmpty())
			: (docId != 0
				? MTP_emojiStatus(
					MTP_flags(until ? EFlag::f_until : EFlag()),
					MTP_long(docId),
					MTP_int(until))
				: MTP_emojiStatusEmpty());
		const auto targetPeerId = targetPeer->id;
		const auto onDone = [
			ctrlPtr, ctx,
			alive,
			capturedSession,
			targetPeerId,
			isCollectible,
			collectibleId,
			docId,
			until,
			emitResult
		]() {
			if (!*alive || (*ctx.session) != capturedSession || !(*ctx.session)) {
				return;
			}
			auto *peer = (*ctx.session)->data().peerLoaded(targetPeerId);
			if (!peer) {
				emitResult(false, u"PEER_NOT_FOUND"_q);
				return;
			}
			auto &statuses = (*ctx.session)->data().emojiStatuses();
			EmojiStatusId statusId;
			if (!isCollectible) {
				if (docId != 0) {
					statusId = EmojiStatusId{ .documentId = docId };
				}
				peer->setEmojiStatus(statusId, until);
			} else if (collectibleId == 0) {
				peer->setEmojiStatus(EmojiStatusId(), 0);
			} else {
				std::shared_ptr<Data::EmojiStatusCollectible> colPtr;
				for (const auto type : {
						Data::EmojiStatuses::Type::Collectibles,
						Data::EmojiStatuses::Type::Recent }) {
					for (const auto &entry : statuses.list(type)) {
						if (entry.collectible
								&& entry.collectible->id == collectibleId) {
							colPtr = entry.collectible;
							break;
						}
					}
					if (colPtr) {
						break;
					}
				}
				if (!colPtr) {
					if (const auto *info = statuses.collectibleInfo(collectibleId)) {
						colPtr = std::make_shared<Data::EmojiStatusCollectible>(
							*info);
					}
				}
				if (colPtr) {
					statusId = EmojiStatusId{ .collectible = std::move(colPtr) };
					peer->setEmojiStatus(statusId, until);
				} else {
					statuses.registerAutomaticClear(peer, until);
					peer->updateFull();
				}
			}
			statuses.registerAutomaticClear(peer, until);
			if (peer->isSelf()) {
				ctrlPtr->EmitSessionState();
				statuses.refreshRecentDelayed();
			}
			ctrlPtr->ScheduleDialogsEmit();
			PostJsonEvent("profile_info", ToUtf8Json(ctrlPtr->BuildPeerInfoObject(peer)));
			if ((*ctx.activePeerId) == peer->id) {
				ctrlPtr->EmitPeerInfo();
			}
			ctrlPtr->EmitEmojiStatuses();
			emitResult(
				true,
				QString(),
				statusId.collectible ? statusId.collectible->documentId : docId);
		};
		const auto onFail = [alive, emitResult](const MTP::Error &error) {
			if (!*alive) {
				return;
			}
			emitResult(false, error.type());
		};
		if (targetPeer->isSelf()) {
			(*ctx.session)->api().request(MTPaccount_UpdateEmojiStatus(
				status
			)).done(onDone).fail(onFail).send();
		} else if (auto *channel = targetPeer->asChannel();
				channel && HasValidPeerInput(channel)) {
			(*ctx.session)->api().request(MTPchannels_UpdateEmojiStatus(
				channel->inputChannel(),
				status
			)).done(onDone).fail(onFail).send();
		} else {
			emitResult(false, u"PEER_ID_INVALID"_q);
		}
		return true;
	}

	if (action == u"mark_read_up_to"_q) {
		const auto peerIdRaw = ParseJsonU64(obj, u"peerId"_q);
		const auto msgId = ParseJsonI64(obj, u"msgId"_q);
		auto *peer = ResolvePeerForBridge((*ctx.session), peerIdRaw);
		if (!peer || msgId <= 0) {
			return true;
		}
		if (auto *history = (*ctx.session)->data().historyLoaded(peer->id)) {
			FlutterBridge::AyuGrantOneShotRead(peer->id.value);
			(*ctx.session)->data().histories().readInboxTill(
				history,
				MsgId(static_cast<int32>(msgId)));
			(*ctx.session)->data().histories().sendPendingReadInbox(history);
			ctrlPtr->ScheduleDialogsEmit();
		}
		return true;
	}

	if (action == u"mark_all_read_server"_q) {
		int count = 0;
		for (const auto &row : (*ctx.session)->data().chatsList()->indexed()->all()) {
			History *history = row->history();
			if (!history) {
				continue;
			}
			const bool hasUnread = (history->unreadCount() > 0)
				|| history->unreadMark();
			if (!hasUnread) {
				continue;
			}
			FlutterBridge::AyuGrantOneShotRead(history->peer->id.value);
			if (history->unreadMark()) {
				(*ctx.session)->data().histories().changeDialogUnreadMark(
					history,
					false);
			}
			if (const auto last = history->lastServerMessage()) {
				(*ctx.session)->data().histories().readInboxTill(history, last->id);
			} else if (const auto maxId = history->maxMsgId();
					IsServerMsgId(maxId)) {
				(*ctx.session)->data().histories().readInboxTill(history, maxId);
			}
			(*ctx.session)->data().histories().sendPendingReadInbox(history);
			++count;
		}
		ctrlPtr->ScheduleDialogsEmit();
		QJsonObject res;
		res[u"ok"_q] = true;
		res[u"action"_q] = u"mark_all_read_server"_q;
		res[u"count"_q] = count;
		PostJsonEvent("wave5_action_result", ToUtf8Json(res));
		return true;
	}

	return false;
}

void CoreBridgeController::LoadPeerPhotos(uint64_t peerIdRaw) {
	if (!_session) {
		return;
	}
	auto *peer = (peerIdRaw == 0)
		? _session->user().get()
		: ResolvePeerForBridge(_session, peerIdRaw);
	if (!HasValidPeerInput(peer)) {
		return;
	}
	const auto peerId = peer->id;
	auto enqueuePhotoBytes = [this](
			not_null<PeerData*> targetPeer,
			not_null<PhotoData*> photo,
			Data::FileOrigin origin) {
		const auto key = "peer_photo:"
			+ std::to_string(targetPeer->id.value)
			+ ":"
			+ std::to_string(static_cast<uint64>(photo->id));
		auto media = photo->createMediaView();
		media->wanted(Data::PhotoSize::Large, origin);
		if (Image *img = media->image(Data::PhotoSize::Large)) {
			const auto jpg = EncodePhotoForBridge(img->original(), true);
			if (!jpg.isEmpty()) {
				PostMediaBytesEvent(
					key,
					reinterpret_cast<const uint8_t*>(jpg.constData()),
					static_cast<size_t>(jpg.size()));
			}
		} else {
			if (_pendingPeerPhotos.size() >= 64) {
				_pendingPeerPhotos.clear();
			}
			_pendingPeerPhotos[key] = PendingPeerPhoto{
				.key = key,
				.photoId = photo->id,
				.media = std::move(media),
			};
		}
	};

	if (auto *user = peer->asUser()) {
		const auto alive = _aliveToken;
		auto *capturedSession = _session;
		_session->api().request(MTPphotos_GetUserPhotos(
			user->inputUser(),
			MTP_int(0),
			MTP_long(0),
			MTP_int(20)
		)).done([this, alive, capturedSession, peerId, enqueuePhotoBytes](
				const MTPphotos_Photos &result) {
			if (!*alive || _session != capturedSession || !_session) {
				return;
			}
			auto *p = _session->data().peerLoaded(peerId);
			auto *u = p ? p->asUser() : nullptr;
			if (!u) {
				return;
			}
			std::vector<PhotoData*> photos;
			const auto collect = [&](const MTPVector<MTPPhoto> &vec) {
				photos.reserve(vec.v.size());
				for (const auto &single : vec.v) {
					const auto ph = _session->data().processPhoto(single);
					if (!ph->isNull()) {
						photos.push_back(ph.get());
					}
				}
			};
			result.match([&](const MTPDphotos_photos &d) {
				_session->data().processUsers(d.vusers());
				collect(d.vphotos());
			}, [&](const MTPDphotos_photosSlice &d) {
				_session->data().processUsers(d.vusers());
				collect(d.vphotos());
			});
			const auto currentId = u->userpicPhotoId();
			if (!u->userpicPhotoUnknown() && u->hasPersonalPhoto() && currentId) {
				const auto ph = _session->data().photo(currentId);
				if (!ph->isNull()
						&& std::find(photos.begin(), photos.end(), ph.get())
							== photos.end()) {
					photos.insert(photos.begin(), ph.get());
				}
			}
			QJsonArray photosArr;
			for (auto *ph : photos) {
				QJsonObject po;
				po[u"photoId"_q] = QString::number(
					static_cast<qulonglong>(ph->id));
				po[u"date"_q] = static_cast<qint64>(ph->date());
				po[u"isVideo"_q] = ph->hasVideo();
				po[u"isCurrent"_q] = (ph->id == currentId);
				photosArr.append(po);
				enqueuePhotoBytes(
					u,
					ph,
					Data::FileOriginUserPhoto(peerToUser(u->id), ph->id));
			}
			QJsonObject out;
			out[u"peerId"_q] = QString::number(peerId.value);
			out[u"photos"_q] = photosArr;
			PostJsonEvent("peer_photos", ToUtf8Json(out));
		}).fail([alive, peerId](const MTP::Error &) {
			if (!*alive) {
				return;
			}
			QJsonObject out;
			out[u"peerId"_q] = QString::number(peerId.value);
			out[u"photos"_q] = QJsonArray();
			PostJsonEvent("peer_photos", ToUtf8Json(out));
		}).send();
		return;
	}

	QJsonArray photosArr;
	const auto currentId = peer->userpicPhotoId();
	if (currentId != 0) {
		const auto ph = _session->data().photo(currentId);
		QJsonObject po;
		po[u"photoId"_q] = QString::number(static_cast<qulonglong>(currentId));
		po[u"date"_q] = (!ph->isNull()) ? static_cast<qint64>(ph->date()) : qint64(0);
		po[u"isVideo"_q] = (!ph->isNull()) ? ph->hasVideo() : false;
		po[u"isCurrent"_q] = true;
		photosArr.append(po);
		if (!ph->isNull()) {
			enqueuePhotoBytes(peer, ph, Data::FileOriginPeerPhoto(peer->id));
		} else if (peer->hasUserpic()) {
			auto &av = TouchAvatarEntry(peer->id.value, peer);
			peer->loadUserpic();
			if (!Ui::PeerUserpicLoading(av.view)) {
				const auto img = PeerData::GenerateUserpicImage(peer, av.view, 256);
				const auto png = EncodeImagePng(img);
				if (!png.isEmpty()) {
					const auto key = "peer_photo:"
						+ std::to_string(peer->id.value)
						+ ":"
						+ std::to_string(static_cast<uint64>(currentId));
					PostMediaBytesEvent(
						key,
						reinterpret_cast<const uint8_t*>(png.constData()),
						static_cast<size_t>(png.size()));
				}
			}
		}
	}
	QJsonObject out;
	out[u"peerId"_q] = QString::number(peerId.value);
	out[u"photos"_q] = photosArr;
	PostJsonEvent("peer_photos", ToUtf8Json(out));
}

} // namespace FlutterBridge::detail
