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

} // namespace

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
