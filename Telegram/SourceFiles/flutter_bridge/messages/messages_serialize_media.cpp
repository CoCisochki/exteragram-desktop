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

void SerializeMessageMedia(
		CoreBridgeController &ctrl,
		Main::Session *session,
		base::Timer &stickerRefreshTimer,
		int &diceRefreshAttempts,
		not_null<HistoryItem*> item,
		not_null<PeerData*> peer,
		not_null<PeerData*> sender,
		QJsonObject &mObj,
		SerializedMessageMedia &media) {
	auto &mediaType = media.mediaType;
	auto &mediaW = media.mediaW;
	auto &mediaH = media.mediaH;
	auto &mediaLabel = media.mediaLabel;
	auto &fileName = media.fileName;
	auto &fileSize = media.fileSize;
	auto &mimeType = media.mimeType;
	auto &durationMs = media.durationMs;
	auto &waveformArr = media.waveformArr;
	auto &downloadProgress = media.downloadProgress;
	auto &isDownloading = media.isDownloading;
	auto &localFilePath = media.localFilePath;
	auto &webpageUrl = media.webpageUrl;
	auto &webpageTitle = media.webpageTitle;
	auto &webpageSite = media.webpageSite;
	auto &webpageDescription = media.webpageDescription;
	auto &webPageThumbDocId = media.webPageThumbDocId;
	auto &webPageHasPhoto = media.webPageHasPhoto;
	auto &webPageHasIv = media.webPageHasIv;
	auto &audioTitle = media.audioTitle;
	auto &audioPerformer = media.audioPerformer;
	auto &audioDuration = media.audioDuration;
	auto &docIdStr = media.docIdStr;
	auto &transcribedText = media.transcribedText;
	auto &transcribePending = media.transcribePending;
	auto &mediaSpoiler = media.mediaSpoiler;
	auto &dcId = media.dcId;
	auto &stickerSetId = media.stickerSetId;
	auto &stickerSetAccessHash = media.stickerSetAccessHash;
	auto &stickerSetShortName = media.stickerSetShortName;
	auto &contactUserId = media.contactUserId;
	auto &contactFirstName = media.contactFirstName;
	auto &contactLastName = media.contactLastName;
	auto &contactName = media.contactName;
	auto &contactPhone = media.contactPhone;
	auto &locationLat = media.locationLat;
	auto &locationLon = media.locationLon;
	auto &venueTitle = media.venueTitle;
	auto &venueAddress = media.venueAddress;
	auto &callDuration = media.callDuration;
	auto &callIsVideo = media.callIsVideo;
	auto &callReason = media.callReason;
	QString invoiceTitle;
	QString invoiceDescription;
	QString invoiceCurrency;
	qint64 invoiceTotalAmount = 0;
	QString invoiceReceiptMsgId = u"0"_q;
	QString invoiceStartParam;
	bool invoiceIsTest = false;
	bool isGiveaway = false;
	int giveawayMonths = 0;
	qint64 giveawayStars = 0;
	int giveawayQuantity = 0;
	qint64 giveawayUntilDate = 0;
	int giveawayWinnersCount = 0;
	bool giveawayIsResults = false;
	QString giveawayPrizeDescription;
	QString giftOfferSlug;
	qint64 giftOfferPrice = 0;
	bool giftOfferIsTon = false;
	bool giftOfferAccepted = false;
	bool giftOfferDeclined = false;

	if (const auto *media = item->media()) {
		mediaSpoiler = media->hasSpoiler();
		if (auto *photo = media->photo()) {
			mediaType = u"photo"_q;
			mediaW = photo->width();
			mediaH = photo->height();
			const auto rawDc = static_cast<int32_t>(
				static_cast<uint32_t>(photo->mediaKey().first & 0xFFFFFFFFULL));
			dcId = rawDc ? rawDc : session->mainDcId();
		} else if (auto *doc = media->document()) {
			ctrl.RegisterDoc(doc);
			docIdStr = QString::number(doc->id);
			const auto rawDc = static_cast<int32_t>(
				static_cast<uint32_t>(doc->mediaKey().first & 0xFFFFFFFFULL));
			dcId = rawDc ? rawDc : session->mainDcId();
			fileName = doc->filename();
			fileSize = static_cast<qint64>(doc->size);
			mimeType = doc->mimeString();
			durationMs = static_cast<qint64>(doc->duration());
			downloadProgress = doc->progress();
			isDownloading = doc->loading();
			localFilePath = ResolveDocLocalPath(doc);
			mediaW = doc->dimensions.width();
			mediaH = doc->dimensions.height();
			if (const auto *sticker = doc->sticker()) {
				if (sticker->isLottie()) {
					mediaType = u"sticker_tgs"_q;
				} else if (sticker->isWebm()) {
					mediaType = u"sticker_webm"_q;
				} else {
					mediaType = u"sticker_webp"_q;
				}
				mediaLabel = sticker->alt.isEmpty()
					? u"Sticker"_q
					: u"Sticker "_q + sticker->alt;
				if (sticker->set.id != 0 || !sticker->set.shortName.isEmpty()) {
					stickerSetId = QString::number(
						static_cast<qulonglong>(sticker->set.id));
					stickerSetAccessHash = QString::number(
						static_cast<qulonglong>(sticker->set.accessHash));
					stickerSetShortName = sticker->set.shortName;
				}
			} else if (doc->isGifv()) {
				mediaType = u"gif"_q;
				mediaLabel = u"GIF"_q;
			} else if (doc->isVoiceMessage()) {
				mediaType = u"voice"_q;
				mediaLabel = u"Voice message "_q
					+ FormatDuration(doc->duration());
				if (const auto *v = doc->voice()) {
					for (const auto sample : v->waveform) {
						waveformArr.append(std::clamp<int>(sample, 0, 31));
					}
				}
				const auto &tr = session->api().transcribes().entry(item);
				transcribedText = tr.shown ? tr.result : QString();
				transcribePending = tr.pending || (tr.requestId != 0);
			} else if (doc->isVideoMessage()) {
				mediaType = u"video_note"_q;
				mediaLabel = u"Video message "_q
					+ FormatDuration(doc->duration());
				const auto &tr = session->api().transcribes().entry(item);
				transcribedText = tr.shown ? tr.result : QString();
				transcribePending = tr.pending || (tr.requestId != 0);
			} else if (doc->isVideoFile()) {
				mediaType = u"video"_q;
				mediaLabel = fileName.isEmpty()
					? u"Video "_q + FormatDuration(doc->duration())
					: fileName;
			} else if (doc->isAudioFile()) {
				mediaType = u"audio"_q;
				if (const auto *song = doc->song()) {
					audioTitle = song->title;
					audioPerformer = song->performer;
				}
				audioDuration = static_cast<qint64>(doc->duration());
				if (!audioTitle.isEmpty() && !audioPerformer.isEmpty()) {
					mediaLabel = audioPerformer + u" - "_q + audioTitle;
				} else if (!audioTitle.isEmpty()) {
					mediaLabel = audioTitle;
				} else {
					mediaLabel = fileName.isEmpty()
						? u"Audio "_q + FormatDuration(doc->duration())
						: fileName;
				}
			} else {
				mediaType = u"document"_q;
				mediaLabel = fileName.isEmpty() ? u"File"_q : fileName;
			}
		}
		if (const auto *wp = media->webpage()) {
			const bool hasWebContent = (wp->pendingTill <= 0)
				&& (wp->type != WebPageType::None)
				&& (!wp->title.isEmpty()
					|| !wp->siteName.isEmpty()
					|| !wp->description.text.isEmpty()
					|| (wp->photo && !wp->photo->isNull())
					|| (wp->document && !wp->document->isNull())
					|| (wp->iv != nullptr));
			if (hasWebContent) {
				if (mediaType == u"none"_q) {
					mediaType = u"webpage"_q;
				}
				webpageUrl = wp->url;
				webpageTitle = wp->title;
				webpageSite = wp->siteName;
				webpageDescription = wp->description.text.left(240);
				if (wp->document && !wp->document->isNull()) {
					ctrl.RegisterDoc(wp->document);
					ctrl.TouchPickerDocEntry(wp->document->id, wp->document);
					webPageThumbDocId = QString::number(wp->document->id);
				}
				if (wp->photo && !wp->photo->isNull()) {
					webPageHasPhoto = true;
				}
				webPageHasIv = (wp->iv != nullptr);
			}
		}
		if (const auto *tl = media->todolist()) {
			if (mediaType == u"none"_q) {
				mediaType = u"todolist"_q;
			}
			QJsonObject tObj;
			tObj[u"id"_q] = QString::number(static_cast<qulonglong>(tl->id.msg.bare));
			tObj[u"title"_q] = tl->title.text;
			tObj[u"othersCanAppend"_q] = tl->othersCanAppend();
			tObj[u"othersCanComplete"_q] = tl->othersCanComplete();
			QJsonArray tItems;
			for (const auto &ti : tl->items) {
				QJsonObject tiObj;
				tiObj[u"id"_q] = ti.id;
				tiObj[u"title"_q] = ti.text.text;
				tiObj[u"text"_q] = ti.text.text;
				tiObj[u"completed"_q] = (ti.completedBy != nullptr
					|| ti.completionDate != 0);
				tiObj[u"completedByPeerId"_q] = ti.completedBy
					? QString::number(ti.completedBy->id.value)
					: u"0"_q;
				tiObj[u"completedAt"_q] = static_cast<qint64>(ti.completionDate);
				tItems.append(tiObj);
			}
			tObj[u"items"_q] = tItems;
			mObj[u"todoList"_q] = tObj;
			if (mediaLabel.isEmpty()) {
				mediaLabel = tl->title.text;
			}
		}
		if (const auto *inv = media->invoice()) {
			invoiceTitle = inv->title;
			invoiceDescription = inv->description.text;
			invoiceCurrency = inv->currency;
			invoiceTotalAmount = static_cast<qint64>(inv->amount);
			invoiceReceiptMsgId = QString::number(inv->receiptMsgId.bare);
			invoiceIsTest = inv->isTest;
			if (!inv->isPaidMedia) {
				if (mediaType == u"none"_q) {
					mediaType = u"invoice"_q;
				}
				if (mediaLabel.isEmpty()) {
					mediaLabel = inv->title.isEmpty()
						? u"Invoice"_q
						: inv->title;
				}
			}
		}
		if (const auto *gs = media->giveawayStart()) {
			isGiveaway = true;
			giveawayMonths = gs->months;
			giveawayStars = static_cast<qint64>(gs->credits);
			giveawayQuantity = gs->quantity;
			giveawayUntilDate = static_cast<qint64>(gs->untilDate);
			giveawayWinnersCount = gs->quantity;
			giveawayIsResults = false;
			giveawayPrizeDescription = gs->additionalPrize;
			if (mediaType == u"none"_q) {
				mediaType = u"giveaway"_q;
			}
			if (mediaLabel.isEmpty()) {
				mediaLabel = u"Giveaway"_q;
			}
		} else if (const auto *gr = media->giveawayResults()) {
			isGiveaway = true;
			giveawayMonths = gr->months;
			giveawayStars = static_cast<qint64>(gr->credits);
			giveawayQuantity = gr->winnersCount;
			giveawayUntilDate = static_cast<qint64>(gr->untilDate);
			giveawayWinnersCount = gr->winnersCount;
			giveawayIsResults = true;
			giveawayPrizeDescription = gr->additionalPrize;
			if (mediaType == u"none"_q) {
				mediaType = u"giveaway_results"_q;
			}
			if (mediaLabel.isEmpty()) {
				mediaLabel = u"Giveaway results"_q;
			}
		}
		if (const auto *inv = media->invoice(); inv && inv->isPaidMedia) {
			mediaType = u"paid_media"_q;
			const bool purchased = !Data::HasUnpaidMedia(*inv);
			QJsonObject pmObj;
			pmObj[u"stars"_q] = static_cast<qint64>(inv->amount);
			pmObj[u"starsAmount"_q] = static_cast<qint64>(inv->amount);
			pmObj[u"purchased"_q] = purchased;
			pmObj[u"unlocked"_q] = purchased;
			pmObj[u"mediaCount"_q] = static_cast<int>(inv->extendedMedia.size());
			QJsonArray docIdsArr;
			QJsonArray localPathsArr;
			int previewW = 0;
			int previewH = 0;
			for (const auto &em : inv->extendedMedia) {
				if (!em) {
					continue;
				}
				if (auto *p = em->photo()) {
					if (previewW == 0) {
						previewW = p->width();
						previewH = p->height();
					}
				} else if (auto *d = em->document()) {
					ctrl.RegisterDoc(d);
					docIdsArr.append(QString::number(d->id));
					const auto lp = ResolveDocLocalPath(d);
					if (!lp.isEmpty()) {
						localPathsArr.append(lp);
					}
					if (previewW == 0) {
						previewW = d->dimensions.width();
						previewH = d->dimensions.height();
					}
				}
			}
			pmObj[u"previewWidth"_q] = previewW;
			pmObj[u"previewHeight"_q] = previewH;
			pmObj[u"docIds"_q] = docIdsArr;
			pmObj[u"localPaths"_q] = localPathsArr;
			mObj[u"paidMedia"_q] = pmObj;
			if (mediaLabel.isEmpty()) {
				mediaLabel = u"Paid media (%1 Stars)"_q.arg(inv->amount);
			}
		}
		if (const auto *poll = media->poll()) {
			mediaType = u"poll"_q;
			QJsonObject pObj;
			pObj[u"id"_q] = QString::number(static_cast<qulonglong>(poll->id));
			pObj[u"question"_q] = poll->question.text;
			pObj[u"closed"_q] = poll->closed();
			pObj[u"quiz"_q] = poll->quiz();
			pObj[u"multiChoice"_q] = poll->multiChoice();
			pObj[u"publicVotes"_q] = poll->publicVotes();
			pObj[u"totalVoters"_q] = poll->totalVoters;
			pObj[u"solution"_q] = poll->solution.text;
			pObj[u"closeDate"_q] = static_cast<qint64>(poll->closeDate);
			QJsonArray ansArr;
			for (const auto &ans : poll->answers) {
				QJsonObject aObj;
				aObj[u"text"_q] = ans.text.text;
				aObj[u"optionHex"_q] = QString::fromLatin1(ans.option.toHex());
				aObj[u"votes"_q] = ans.votes;
				aObj[u"chosen"_q] = ans.chosen;
				aObj[u"correct"_q] = ans.correct;
				ansArr.append(aObj);
			}
			pObj[u"answers"_q] = ansArr;
			mObj[u"poll"_q] = pObj;
		}
		if (const auto *contact = media->sharedContact()) {
			if (mediaType == u"none"_q) {
				mediaType = u"contact"_q;
			}
			contactUserId = QString::number(
				static_cast<qulonglong>(contact->userId.bare));
			contactFirstName = contact->firstName;
			contactLastName = contact->lastName;
			contactName = (contact->firstName + u" "_q + contact->lastName).trimmed();
			contactPhone = contact->phoneNumber;
			if (mediaLabel.isEmpty()) {
				mediaLabel = contactName.isEmpty() ? u"Contact"_q : contactName;
			}
		} else if (const auto *loc = media->location()) {
			if (mediaType == u"none"_q) {
				mediaType = u"location"_q;
			}
			if (const auto *geo = std::get_if<GeoPointLocation>(
					&loc->location().file().data)) {
				locationLat = geo->lat;
				locationLon = geo->lon;
			}
			venueTitle = media->notificationText().text.left(120);
			venueAddress = media->clipboardText().rich.text.left(240);
			if (mediaLabel.isEmpty()) {
				mediaLabel = venueTitle.isEmpty() ? u"Location"_q : venueTitle;
			}
		} else if (const auto *call = media->call()) {
			if (mediaType == u"none"_q) {
				mediaType = u"call"_q;
			}
			callDuration = call->duration;
			callIsVideo = call->video;
			callReason = Data::MediaCall::Text(
				item,
				call->state,
				call->conferenceId != 0,
				call->video);
			if (mediaLabel.isEmpty()) {
				mediaLabel = callReason;
			}
		} else if (const auto *dice = dynamic_cast<const Data::MediaDice*>(media)) {
			mediaType = u"dice"_q;
			const auto emoji = dice->emoji();
			const auto value = dice->value();
			mObj[u"diceEmoji"_q] = emoji;
			mObj[u"diceValue"_q] = value;
			const auto origin = Data::FileOrigin(item->fullId());
			auto &packs = session->diceStickersPacks();
			if (Stickers::DicePacks::IsSlot(emoji)) {
				constexpr int kShifts[3] = { 3, 9, 15 };
				const auto partVal = [&](int p) {
					return ((value - 1) >> (p * 2)) & 0x03;
				};
				const auto complexIdx = [&](int p) {
					if (value <= 0 || value > 64) {
						return kShifts[p] + 5;
					}
					if (value == 64) {
						return kShifts[p] + 0;
					}
					switch (partVal(p)) {
					case 0: return kShifts[p] + 2;
					case 1: return kShifts[p] + 3;
					case 2: return kShifts[p] + 4;
					default: return kShifts[p] + 1;
					}
				};
				const bool isWin = (value > 0 && value <= 64
					&& partVal(0) == partVal(1)
					&& partVal(1) == partVal(2));
				const std::array<int, 5> indices = {
					isWin ? 1 : 0,
					2,
					complexIdx(0),
					complexIdx(1),
					complexIdx(2),
				};
				QJsonArray slotDocIds;
				bool missingAny = false;
				for (const int idx : indices) {
					if (auto *doc = packs.lookup(emoji, idx)) {
						ctrl.RegisterDoc(doc);
						ctrl.TouchPickerDocEntry(doc->id, doc);
						const auto docOrigin = doc->stickerOrGifOrigin()
							? doc->stickerOrGifOrigin()
							: origin;
						if (ResolveDocLocalPath(doc).isEmpty() && !doc->loading()) {
							doc->save(docOrigin, QString(), LoadFromCloudOrLocal, true);
						}
						slotDocIds.append(
							QString::number(static_cast<qulonglong>(doc->id)));
					} else {
						slotDocIds.append(u"0"_q);
						missingAny = true;
					}
				}
				mObj[u"diceDocIds"_q] = slotDocIds;
				mObj[u"diceDocId"_q] = slotDocIds.isEmpty()
					? u"0"_q
					: slotDocIds[0].toString();
				if (missingAny && !stickerRefreshTimer.isActive() && diceRefreshAttempts < 6) {
					++diceRefreshAttempts;
					stickerRefreshTimer.callOnce(700);
				}
			} else {
				if (auto *doc = packs.lookup(emoji, value)) {
					ctrl.RegisterDoc(doc);
					ctrl.TouchPickerDocEntry(doc->id, doc);
					const auto docOrigin = doc->stickerOrGifOrigin()
						? doc->stickerOrGifOrigin()
						: origin;
					if (ResolveDocLocalPath(doc).isEmpty() && !doc->loading()) {
						doc->save(docOrigin, QString(), LoadFromCloudOrLocal, true);
					}
					mObj[u"diceDocId"_q] = QString::number(
						static_cast<qulonglong>(doc->id));
				} else {
					mObj[u"diceDocId"_q] = u"0"_q;
					if (!stickerRefreshTimer.isActive() && diceRefreshAttempts < 6) {
						++diceRefreshAttempts;
						stickerRefreshTimer.callOnce(700);
					}
				}
			}
		}
		if (const auto *gift = media->gift()) {
			mediaType = u"gift"_q;
			QString giftTypeStr = u"star_gift"_q;
			switch (gift->type) {
			case Data::GiftType::Premium: giftTypeStr = u"premium"_q; break;
			case Data::GiftType::Credits: giftTypeStr = u"credits"_q; break;
			case Data::GiftType::Ton: giftTypeStr = u"ton"_q; break;
			case Data::GiftType::StarGift: giftTypeStr = u"star_gift"_q; break;
			case Data::GiftType::ChatTheme: giftTypeStr = u"chat_theme"_q; break;
			case Data::GiftType::BirthdaySuggest: giftTypeStr = u"birthday"_q; break;
			case Data::GiftType::GiftOffer: giftTypeStr = u"offer"_q; break;
			case Data::GiftType::OnchainOffer: giftTypeStr = u"onchain_offer"_q; break;
			}
			QJsonObject gObj;
			gObj[u"giftType"_q] = giftTypeStr;
			gObj[u"isUnique"_q] = (gift->unique != nullptr);
			gObj[u"count"_q] = static_cast<qint64>(gift->count);
			gObj[u"stars"_q] = (gift->type == Data::GiftType::StarGift
					|| gift->type == Data::GiftType::Credits)
				? static_cast<qint64>(gift->count)
				: static_cast<qint64>(0);
			gObj[u"starsConverted"_q] = gift->starsConverted;
			gObj[u"starsToUpgrade"_q] = gift->starsToUpgrade;
			gObj[u"giftId"_q] = QString::number(
				static_cast<qulonglong>(gift->stargiftId));
			gObj[u"title"_q] = gift->unique
				? gift->unique->title
				: gift->giftTitle;
			gObj[u"slug"_q] = gift->unique
				? gift->unique->slug
				: gift->slug;
			gObj[u"number"_q] = gift->unique
				? gift->unique->number
				: gift->giftNum;
			gObj[u"limitedCount"_q] = gift->limitedCount;
			gObj[u"limitedLeft"_q] = gift->limitedLeft;
			gObj[u"anonymous"_q] = gift->anonymous;
			gObj[u"converted"_q] = gift->converted;
			gObj[u"upgraded"_q] = gift->upgraded;
			gObj[u"saved"_q] = gift->saved;
			gObj[u"refunded"_q] = gift->refunded;
			gObj[u"upgradable"_q] = gift->upgradable;
			QString savedId;
			if (gift->channel && gift->channelSavedId) {
				savedId = u"c:%1:%2"_q
					.arg(gift->channel->id.value)
					.arg(gift->channelSavedId);
			} else if (gift->realGiftMsgId) {
				savedId = u"u:%1"_q.arg(gift->realGiftMsgId.bare);
			} else if (IsServerMsgId(item->id) && peer->isUser()) {
				savedId = u"u:%1"_q.arg(item->id.bare);
			} else if (gift->unique && !gift->unique->slug.isEmpty()) {
				savedId = u"s:%1"_q.arg(gift->unique->slug);
			}
			gObj[u"savedId"_q] = savedId;
			gObj[u"canSave"_q] = !gift->saved;
			gObj[u"canConvert"_q] = (!gift->converted && gift->starsConverted > 0);
			gObj[u"canUpgrade"_q] = (gift->upgradable && !gift->upgraded);
			gObj[u"message"_q] = gift->message.text;
			gObj[u"summaryText"_q] = item->notificationText().text;
			const auto *giftBox = dynamic_cast<const Data::MediaGiftBox*>(media);
			PeerData *giftFrom = giftBox ? giftBox->from().get() : sender.get();
			gObj[u"fromName"_q] = gift->anonymous
				? u"Anonymous"_q
				: (giftFrom ? giftFrom->name() : QString());
			gObj[u"fromPeerId"_q] = (!gift->anonymous && giftFrom)
				? QString::number(giftFrom->id.value)
				: u"0"_q;

			DocumentData *giftDoc = gift->unique
				? gift->unique->model.document.get()
				: nullptr;
			Data::FileOrigin giftOrigin = Data::FileOrigin(item->fullId());
			if (!giftDoc && gift->document) {
				giftDoc = gift->document;
			}
			if (!giftDoc) {
				auto &packs = session->giftBoxStickersPacks();
				if (gift->type == Data::GiftType::Ton) {
					packs.tonLoad();
					giftDoc = packs.tonLookup(
						static_cast<int>(gift->count / 1'000'000'000LL));
					giftOrigin = packs.tonOrigin();
				} else {
					packs.load();
					const int months = (gift->type == Data::GiftType::Credits)
						? packs.monthsForStars(static_cast<int>(gift->count))
						: (gift->type == Data::GiftType::Premium
							? static_cast<int>(gift->count / 30)
							: 3);
					giftDoc = packs.lookup(months);
					giftOrigin = packs.origin();
				}
			}
			if (giftDoc) {
				ctrl.RegisterDoc(giftDoc);
				ctrl.TouchPickerDocEntry(giftDoc->id, giftDoc);
				if (!giftOrigin) {
					giftOrigin = giftDoc->stickerOrGifOrigin();
				}
				if (ResolveDocLocalPath(giftDoc).isEmpty() && !giftDoc->loading()) {
					giftDoc->save(giftOrigin, QString(), LoadFromCloudOrLocal, true);
				}
				gObj[u"stickerDocId"_q] = QString::number(
					static_cast<qulonglong>(giftDoc->id));
			} else {
				gObj[u"stickerDocId"_q] = u"0"_q;
			}

			if (const auto &unique = gift->unique) {
				const auto rarityLabel = [](const Data::UniqueGiftAttribute &attr) {
					switch (attr.rarityType()) {
					case Data::UniqueGiftRarity::Uncommon: return u"Uncommon"_q;
					case Data::UniqueGiftRarity::Rare: return u"Rare"_q;
					case Data::UniqueGiftRarity::Epic: return u"Epic"_q;
					case Data::UniqueGiftRarity::Legendary: return u"Legendary"_q;
					case Data::UniqueGiftRarity::Default: break;
					}
					const int permille = attr.rarityPermille();
					return (permille > 0)
						? (QString::number(
							permille / 10.0,
							'f',
							(permille % 10 == 0) ? 0 : 1) + u"%"_q)
						: u"< 0.1%"_q;
				};
				if (auto *patternDoc = unique->pattern.document.get();
						patternDoc && !patternDoc->isNull()) {
					ctrl.RegisterDoc(patternDoc);
					ctrl.TouchPickerDocEntry(patternDoc->id, patternDoc);
					gObj[u"patternDocId"_q] = QString::number(
						static_cast<qulonglong>(patternDoc->id));
				} else {
					gObj[u"patternDocId"_q] = u"0"_q;
				}
				gObj[u"uniqueId"_q] = QString::number(
					static_cast<qulonglong>(unique->id));
				gObj[u"backdropCenter"_q] = static_cast<qint64>(
					unique->backdrop.centerColor.rgba());
				gObj[u"backdropEdge"_q] = static_cast<qint64>(
					unique->backdrop.edgeColor.rgba());
				gObj[u"backdropPattern"_q] = static_cast<qint64>(
					unique->backdrop.patternColor.rgba());
				gObj[u"backdropText"_q] = static_cast<qint64>(
					unique->backdrop.textColor.rgba());
				gObj[u"modelName"_q] = unique->model.name;
				gObj[u"modelRarity"_q] = unique->model.rarityValue;
				gObj[u"modelRarityLabel"_q] = rarityLabel(unique->model);
				gObj[u"patternName"_q] = unique->pattern.name;
				gObj[u"patternRarity"_q] = unique->pattern.rarityValue;
				gObj[u"patternRarityLabel"_q] = rarityLabel(unique->pattern);
				gObj[u"backdropName"_q] = unique->backdrop.name;
				gObj[u"backdropRarity"_q] = unique->backdrop.rarityValue;
				gObj[u"backdropRarityLabel"_q] = rarityLabel(unique->backdrop);
				gObj[u"ownerPeerId"_q] = unique->ownerId
					? QString::number(static_cast<qulonglong>(unique->ownerId.value))
					: u"0"_q;
				gObj[u"ownerName"_q] = unique->ownerName;
				gObj[u"ownerAddress"_q] = unique->ownerAddress;
				gObj[u"giftAddress"_q] = unique->giftAddress;
				gObj[u"resaleStars"_q] = static_cast<qint64>(unique->starsForResale);
				gObj[u"resaleNanoTon"_q] = static_cast<qint64>(unique->nanoTonForResale);
				gObj[u"transferStars"_q] = static_cast<qint64>(unique->starsForTransfer);
				gObj[u"onlyAcceptTon"_q] = unique->onlyAcceptTon;
				gObj[u"resaleTonOnly"_q] = unique->onlyAcceptTon;
				gObj[u"resellTonOnly"_q] = unique->onlyAcceptTon;
				gObj[u"onchainSale"_q] = unique->onchainSale;
				gObj[u"canExportAt"_q] = static_cast<qint64>(unique->exportAt);
				gObj[u"canTransferAt"_q] = static_cast<qint64>(unique->canTransferAt);
				gObj[u"canResellAt"_q] = static_cast<qint64>(unique->canResellAt);
				gObj[u"canCraftAt"_q] = static_cast<qint64>(unique->canCraftAt);
				gObj[u"craftChancePermille"_q] = unique->craftChancePermille;
				gObj[u"crafted"_q] = unique->crafted;
				gObj[u"burned"_q] = unique->burned;
				gObj[u"starsMinOffer"_q] = static_cast<qint64>(unique->starsMinOffer);
				gObj[u"nanoTonMinOffer"_q] = static_cast<qint64>(unique->nanoTonMinOffer);
				gObj[u"valueCurrency"_q] = unique->value
					? unique->value->currency
					: QString();
				gObj[u"valueAmount"_q] = static_cast<qint64>(
					unique->value ? unique->value->valuePrice : 0);
				gObj[u"valueFloorAmount"_q] = static_cast<qint64>(
					unique->value ? unique->value->minimumPrice : 0);
				gObj[u"valueAverageAmount"_q] = static_cast<qint64>(
					unique->value ? unique->value->averagePrice : 0);
			} else {
				gObj[u"patternDocId"_q] = u"0"_q;
				gObj[u"uniqueId"_q] = QString();
				gObj[u"backdropCenter"_q] = 0;
				gObj[u"backdropEdge"_q] = 0;
				gObj[u"backdropPattern"_q] = 0;
				gObj[u"backdropText"_q] = 0;
				gObj[u"modelName"_q] = QString();
				gObj[u"modelRarity"_q] = 0;
				gObj[u"modelRarityLabel"_q] = QString();
				gObj[u"patternName"_q] = QString();
				gObj[u"patternRarity"_q] = 0;
				gObj[u"patternRarityLabel"_q] = QString();
				gObj[u"backdropName"_q] = QString();
				gObj[u"backdropRarity"_q] = 0;
				gObj[u"backdropRarityLabel"_q] = QString();
				gObj[u"ownerPeerId"_q] = u"0"_q;
				gObj[u"ownerName"_q] = QString();
				gObj[u"ownerAddress"_q] = QString();
				gObj[u"giftAddress"_q] = QString();
				gObj[u"resaleStars"_q] = -1;
				gObj[u"resaleNanoTon"_q] = -1;
				gObj[u"transferStars"_q] = -1;
				gObj[u"onlyAcceptTon"_q] = false;
				gObj[u"resaleTonOnly"_q] = false;
				gObj[u"resellTonOnly"_q] = false;
				gObj[u"onchainSale"_q] = false;
				gObj[u"canExportAt"_q] = 0;
				gObj[u"canTransferAt"_q] = 0;
				gObj[u"canResellAt"_q] = 0;
				gObj[u"canCraftAt"_q] = 0;
				gObj[u"craftChancePermille"_q] = 0;
				gObj[u"crafted"_q] = false;
				gObj[u"burned"_q] = false;
				gObj[u"starsMinOffer"_q] = -1;
				gObj[u"nanoTonMinOffer"_q] = 0;
				gObj[u"valueCurrency"_q] = QString();
				gObj[u"valueAmount"_q] = 0;
				gObj[u"valueFloorAmount"_q] = 0;
				gObj[u"valueAverageAmount"_q] = 0;
			}
			mObj[u"gift"_q] = gObj;
		}
	}
	if (const auto *suggestion = item->Get<HistoryMessageSuggestion>()) {
		giftOfferSlug = suggestion->gift
			? suggestion->gift->slug
			: QString();
		giftOfferIsTon = suggestion->price.ton();
		giftOfferPrice = giftOfferIsTon
			? static_cast<qint64>(
				suggestion->price.whole() * 1'000'000'000LL
				+ suggestion->price.nano())
			: static_cast<qint64>(suggestion->price.whole());
		giftOfferAccepted = suggestion->accepted;
		giftOfferDeclined = suggestion->rejected;
	} else if (const auto *onchain = item->Get<HistoryServiceGiftOnchainOffer>()) {
		giftOfferSlug = onchain->gift
			? onchain->gift->slug
			: QString();
		giftOfferPrice = static_cast<qint64>(onchain->amount);
		giftOfferIsTon = true;
		giftOfferAccepted = onchain->accepted;
		giftOfferDeclined = onchain->declined;
	}
	mObj[u"invoiceTitle"_q] = invoiceTitle;
	mObj[u"invoiceDescription"_q] = invoiceDescription;
	mObj[u"invoiceCurrency"_q] = invoiceCurrency;
	mObj[u"invoiceTotalAmount"_q] = invoiceTotalAmount;
	mObj[u"invoiceReceiptMsgId"_q] = invoiceReceiptMsgId;
	mObj[u"invoiceStartParam"_q] = invoiceStartParam;
	mObj[u"invoiceIsTest"_q] = invoiceIsTest;
	mObj[u"isGiveaway"_q] = isGiveaway;
	mObj[u"giveawayMonths"_q] = giveawayMonths;
	mObj[u"giveawayStars"_q] = giveawayStars;
	mObj[u"giveawayQuantity"_q] = giveawayQuantity;
	mObj[u"giveawayUntilDate"_q] = giveawayUntilDate;
	mObj[u"giveawayWinnersCount"_q] = giveawayWinnersCount;
	mObj[u"giveawayIsResults"_q] = giveawayIsResults;
	mObj[u"giveawayPrizeDescription"_q] = giveawayPrizeDescription;
	mObj[u"giftOfferSlug"_q] = giftOfferSlug;
	mObj[u"giftOfferPrice"_q] = giftOfferPrice;
	mObj[u"giftOfferIsTon"_q] = giftOfferIsTon;
	mObj[u"giftOfferAccepted"_q] = giftOfferAccepted;
	mObj[u"giftOfferDeclined"_q] = giftOfferDeclined;
	{
		int paidReactionsCount = 0;
		for (const auto &reaction : item->reactionsWithLocal()) {
			if (reaction.id.paid()) {
				paidReactionsCount = reaction.count;
				break;
			}
		}
		int myPaidReactions = 0;
		QJsonArray topPaidArr;
		for (const auto &tp : item->topPaidReactionsWithLocal()) {
			if (tp.my) {
				myPaidReactions = static_cast<int>(tp.count);
			}
			QJsonObject tpObj;
			const bool anon = (tp.peer == nullptr);
			tpObj[u"peerId"_q] = tp.peer
				? QString::number(tp.peer->id.value)
				: u"0"_q;
			tpObj[u"name"_q] = tp.peer ? tp.peer->name() : u"Anonymous"_q;
			tpObj[u"count"_q] = static_cast<int>(tp.count);
			tpObj[u"anonymous"_q] = anon;
			topPaidArr.append(tpObj);
		}
		mObj[u"paidReactionsCount"_q] = paidReactionsCount;
		mObj[u"myPaidReactions"_q] = myPaidReactions;
		mObj[u"paidReactionsAnonymous"_q] =
			(item->reactionsLocalShownPeer() == PeerId());
		mObj[u"topPaidReactors"_q] = topPaidArr;
	}
}

} // namespace FlutterBridge::detail
