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

QString ButtonColorString(HistoryMessageMarkupButton::Color color) {
	using C = HistoryMessageMarkupButton::Color;
	switch (color) {
	case C::Primary: return u"primary"_q;
	case C::Danger: return u"danger"_q;
	case C::Success: return u"success"_q;
	case C::Normal:
	default: return u"normal"_q;
	}
}

void AppendButtonVisual(
		QJsonObject &bObj,
		const HistoryMessageMarkupButton &btn,
		Main::Session *session,
		CoreBridgeController *ctrl) {
	bObj[u"color"_q] = ButtonColorString(btn.visual.color);
	if (btn.visual.iconId != 0) {
		bObj[u"iconId"_q] = QString::number(
			static_cast<qulonglong>(btn.visual.iconId));
		if (session && ctrl) {
			if (const auto doc = session->data().document(btn.visual.iconId);
					doc && doc->id != 0) {
				ctrl->RegisterDoc(doc);
			}
		}
	}
}

QJsonObject CoreBridgeController::SerializeMessage(
		not_null<HistoryItem*> item,
		PeerId contextPeerId,
		int32_t precomputedEditCount) {
	QJsonObject mObj;
	mObj[u"msgId"_q] = QString::number(item->id.bare);
	mObj[u"peerId"_q] = QString::number(contextPeerId.value);
	mObj[u"groupedId"_q] = QString::number(
		static_cast<uint64_t>(item->groupId().value));
	const auto sender = item->from();
	mObj[u"fromId"_q] = QString::number(sender->id.value);
	mObj[u"viaBotId"_q] = item->viaBot()
		? QString::number(item->viaBot()->id.value)
		: u"0"_q;
	mObj[u"fromName"_q] = sender->name();
	mObj[u"fromColorIndex"_q] = static_cast<int>(sender->colorIndex());
	mObj[u"fromHasAvatar"_q] = sender->hasUserpic();
	mObj[u"senderAccentColorIndex"_q] = static_cast<int>(sender->colorIndex());
	mObj[u"senderBackgroundEmojiId"_q] = QString::number(
		static_cast<qulonglong>(sender->backgroundEmojiId()));
	{
		const auto senderStatus = sender->emojiStatusId();
		const auto senderStatusDocId = senderStatus.collectible
			? senderStatus.collectible->documentId
			: senderStatus.documentId;
		mObj[u"senderEmojiStatusDocId"_q] = QString::number(
			static_cast<qulonglong>(senderStatusDocId));
	}
	{
		QString adminTitle;
		const auto authorUser = item->author()->asUser();
		const auto ctxPeer = item->history()->peer;
		if (const auto mg = ctxPeer->asMegagroup()) {
			if (authorUser && mg->mgInfo) {
				const auto uid = peerToUser(authorUser->id);
				const bool isCreator = (mg->mgInfo->creator == authorUser);
				const bool isAdmin = mg->mgInfo->admins.contains(uid);
				if (isCreator || isAdmin) {
					const auto it = mg->mgInfo->memberRanks.find(uid);
					if (it != mg->mgInfo->memberRanks.end() && !it->second.isEmpty()) {
						adminTitle = it->second;
					} else {
						adminTitle = isCreator ? u"Owner"_q : u"Admin"_q;
					}
				} else {
					adminTitle = item->fromRank();
				}
			}
		} else if (const auto ch = ctxPeer->asChat()) {
			if (authorUser) {
				const auto uid = peerToUser(authorUser->id);
				const auto it = ch->memberRanks.find(uid);
				if (it != ch->memberRanks.end() && !it->second.isEmpty()) {
					adminTitle = it->second;
				} else if (uid == ch->creator) {
					adminTitle = u"Owner"_q;
				} else if (ch->admins.contains(authorUser)) {
					adminTitle = u"Admin"_q;
				}
			}
		}
		mObj[u"senderAdminTitle"_q] = adminTitle;
	}
	mObj[u"starsPaid"_q] = item->starsPaid();
	mObj[u"date"_q] = static_cast<qint64>(item->date());
	const auto *edited = item->Get<HistoryMessageEdited>();
	mObj[u"editDate"_q] = static_cast<qint64>(edited ? edited->date : 0);
	const auto history = item->history();
	bool outLayout = item->out();
	if (history->peer->isSelf()) {
		if (const auto *fwd = item->Get<HistoryMessageForwarded>()) {
			outLayout = !fwd->forwardOfForward()
				? (fwd->originalSender && fwd->originalSender->isSelf())
				: (fwd->savedFromSender && fwd->savedFromSender->isSelf());
		} else {
			outLayout = true;
		}
	}
	mObj[u"isOut"_q] = outLayout;
	mObj[u"canEdit"_q] = item->allowsEdit(base::unixtime::now());
	mObj[u"isRead"_q] = !item->unread(history);
	mObj[u"isService"_q] = item->isService();

	if (item->isService()) {
		mObj[u"text"_q] = item->notificationText().text;
		mObj[u"entities"_q] = QJsonArray();
	} else {
		const auto &tw = item->originalText();
		mObj[u"text"_q] = tw.text;
		QJsonArray entArr;
		for (const auto &entity : tw.entities) {
			const auto typeStr = EntityTypeString(entity.type());
			if (typeStr.isEmpty()) {
				continue;
			}
			QJsonObject eObj;
			eObj[u"type"_q] = typeStr;
			eObj[u"offset"_q] = entity.offset();
			eObj[u"length"_q] = entity.length();
			eObj[u"data"_q] = (entity.type() == EntityType::CustomEmoji)
				? QString::number(Data::ParseCustomEmojiData(entity.data()))
				: entity.data();
			entArr.append(eObj);
		}
		mObj[u"entities"_q] = entArr;
	}

	// Topic metadata for forum supergroups
	const auto peer = history->peer;
	const auto topicRoot = peer->isForum() ? item->topicRootId() : MsgId(0);
	if (topicRoot > 0) {
		mObj[u"topicRootId"_q] = QString::number(topicRoot.bare);
		if (auto *topic = peer->forumTopicFor(topicRoot)) {
			mObj[u"topicTitle"_q] = topic->title();
			mObj[u"topicColorId"_q] = topic->colorId();
		} else {
			mObj[u"topicTitle"_q] = QString();
			mObj[u"topicColorId"_q] = 0;
		}
	} else {
		mObj[u"topicRootId"_q] = u"0"_q;
		mObj[u"topicTitle"_q] = QString();
		mObj[u"topicColorId"_q] = 0;
	}

	// Reply summary — ignore forum topic root anchor replies so messages
	// inside a topic do not render bogus empty "Reply" headers.
	const auto replyId = item->replyToId();
	const auto replyFullId = item->replyToFullId();
	const auto replyQuoteText = item->replyTo().quote.text;
	const bool isTopicAnchorOnly = peer->isForum()
		&& replyId > 0
		&& replyId == item->topicRootId();
	auto *replied = (!isTopicAnchorOnly && replyFullId)
		? _session->data().message(replyFullId)
		: nullptr;
	if (!isTopicAnchorOnly
		&& replyId > 0
		&& (replied != nullptr || !replyQuoteText.isEmpty())) {
		auto serializeReplyEntities = [&](const EntitiesInText &entities) {
			QJsonArray arr;
			for (const auto &entity : entities) {
				const auto typeStr = EntityTypeString(entity.type());
				if (typeStr.isEmpty()) {
					continue;
				}
				QJsonObject eObj;
				eObj[u"type"_q] = typeStr;
				eObj[u"offset"_q] = entity.offset();
				eObj[u"length"_q] = entity.length();
				if (entity.type() == EntityType::CustomEmoji) {
					const auto docId = Data::ParseCustomEmojiData(entity.data());
					const auto docIdStr = QString::number(
						static_cast<qulonglong>(docId));
					eObj[u"data"_q] = docIdStr;
					eObj[u"documentId"_q] = docIdStr;
					if (auto *doc = _session->data().document(docId).get();
							doc && !doc->isNull()) {
						RegisterDoc(doc);
					}
				} else {
					eObj[u"data"_q] = entity.data();
					eObj[u"documentId"_q] = QString();
				}
				arr.append(eObj);
			}
			return arr;
		};
		mObj[u"replyToMsgId"_q] = QString::number(replyId.bare);
		if (replied) {
			const auto repliedSender = replied->from();
			mObj[u"replyToAuthor"_q] = repliedSender->name();
			mObj[u"replyToAccentColorIndex"_q] =
				static_cast<int>(repliedSender->colorIndex());
			mObj[u"replyToBackgroundEmojiId"_q] = QString::number(
				static_cast<qulonglong>(repliedSender->backgroundEmojiId()));
			if (!replyQuoteText.isEmpty()) {
				mObj[u"replyToPreview"_q] = replyQuoteText.left(120);
				mObj[u"replyToEntities"_q] =
					serializeReplyEntities(item->replyTo().quote.entities);
			} else {
				const auto replyNotif = replied->notificationText();
				mObj[u"replyToPreview"_q] = replyNotif.text.left(120);
				mObj[u"replyToEntities"_q] =
					serializeReplyEntities(replyNotif.entities);
			}
			mObj[u"replyHasPhoto"_q] =
				(replied->media() && replied->media()->photo() != nullptr);
		} else {
			mObj[u"replyToAuthor"_q] = u"Quote"_q;
			mObj[u"replyToAccentColorIndex"_q] = -1;
			mObj[u"replyToBackgroundEmojiId"_q] = u"0"_q;
			mObj[u"replyToPreview"_q] = replyQuoteText.left(120);
			mObj[u"replyToEntities"_q] =
				serializeReplyEntities(item->replyTo().quote.entities);
			mObj[u"replyHasPhoto"_q] = false;
		}
	} else {
		mObj[u"replyToMsgId"_q] = u"0"_q;
		mObj[u"replyToAccentColorIndex"_q] = -1;
		mObj[u"replyToBackgroundEmojiId"_q] = u"0"_q;
		mObj[u"replyToEntities"_q] = QJsonArray();
	}
	mObj[u"replyQuote"_q] = replyQuoteText;

	// Reactions
	QJsonArray reactArr;
	for (const auto &reaction : item->reactions()) {
		if (reaction.id.paid()) {
			continue;
		}
		QJsonObject rObj;
		rObj[u"emoji"_q] = reaction.id.emoji();
		rObj[u"customId"_q] = QString::number(reaction.id.custom());
		rObj[u"count"_q] = reaction.count;
		rObj[u"chosen"_q] = reaction.my;
		reactArr.append(rObj);
	}
	mObj[u"reactions"_q] = reactArr;
	mObj[u"canViewReactions"_q] = item->canViewReactions();


	// Rich media metadata
	SerializedMessageMedia media;

	QString fwdFromName;
	QString fwdFromPeerId = u"0"_q;
	qint64 fwdFromDate = 0;
	if (const auto *fwd = item->Get<HistoryMessageForwarded>()) {
		fwdFromDate = static_cast<qint64>(fwd->originalDate);
		if (fwd->originalSender) {
			fwdFromName = fwd->originalSender->name();
			fwdFromPeerId = QString::number(fwd->originalSender->id.value);
		} else if (fwd->originalHiddenSenderInfo) {
			fwdFromName = fwd->originalHiddenSenderInfo->name;
		}
	}
	mObj[u"fwdFromName"_q] = fwdFromName;
	mObj[u"fwdFromPeerId"_q] = fwdFromPeerId;
	mObj[u"fwdFromDate"_q] = fwdFromDate;

	const auto *viewsComp = item->Get<HistoryMessageViews>();
	mObj[u"viewsCount"_q] = std::max(0, item->viewsCount());
	mObj[u"forwardsCount"_q] = viewsComp
		? std::max(0, viewsComp->forwardsCount)
		: 0;
	QString postAuthor = item->originalPostAuthor();
	if (postAuthor.isEmpty()) {
		if (const auto *signedComp = item->Get<HistoryMessageSigned>()) {
			postAuthor = signedComp->author;
		}
	}
	mObj[u"postAuthor"_q] = postAuthor;
	mObj[u"repliesCount"_q] = std::max(0, item->repliesCount());
	const auto *channelPeer = history->peer->asChannel();
	const bool hasComments = (channelPeer && channelPeer->isBroadcast()
			&& channelPeer->discussionLink() != nullptr)
		|| (viewsComp && viewsComp->commentsMegagroupId != 0);
	mObj[u"hasComments"_q] = hasComments;

	SerializeMessageMedia(
		*this,
		_session,
		_stickerRefreshTimer,
		_diceRefreshAttempts,
		item,
		peer,
		sender,
		mObj,
		media);
	const auto &mediaType = media.mediaType;
	const auto &mediaW = media.mediaW;
	const auto &mediaH = media.mediaH;
	const auto &mediaLabel = media.mediaLabel;
	const auto &fileName = media.fileName;
	const auto &fileSize = media.fileSize;
	const auto &mimeType = media.mimeType;
	const auto &durationMs = media.durationMs;
	const auto &waveformArr = media.waveformArr;
	const auto &downloadProgress = media.downloadProgress;
	const auto &isDownloading = media.isDownloading;
	const auto &localFilePath = media.localFilePath;
	const auto &webpageUrl = media.webpageUrl;
	const auto &webpageTitle = media.webpageTitle;
	const auto &webpageSite = media.webpageSite;
	const auto &webpageDescription = media.webpageDescription;
	const auto &webPageThumbDocId = media.webPageThumbDocId;
	const auto &webPageHasPhoto = media.webPageHasPhoto;
	const auto &webPageHasIv = media.webPageHasIv;
	const auto &audioTitle = media.audioTitle;
	const auto &audioPerformer = media.audioPerformer;
	const auto &audioDuration = media.audioDuration;
	const auto &docIdStr = media.docIdStr;
	const auto &transcribedText = media.transcribedText;
	const auto &transcribePending = media.transcribePending;
	const auto &mediaSpoiler = media.mediaSpoiler;
	const auto &dcId = media.dcId;
	const auto &stickerSetId = media.stickerSetId;
	const auto &stickerSetAccessHash = media.stickerSetAccessHash;
	const auto &stickerSetShortName = media.stickerSetShortName;
	const auto &contactUserId = media.contactUserId;
	const auto &contactFirstName = media.contactFirstName;
	const auto &contactLastName = media.contactLastName;
	const auto &contactName = media.contactName;
	const auto &contactPhone = media.contactPhone;
	const auto &locationLat = media.locationLat;
	const auto &locationLon = media.locationLon;
	const auto &venueTitle = media.venueTitle;
	const auto &venueAddress = media.venueAddress;
	const auto &callDuration = media.callDuration;
	const auto &callIsVideo = media.callIsVideo;
	const auto &callReason = media.callReason;
	if (const auto eid = item->effectId(); eid != 0) {
		mObj[u"effectId"_q] = QString::number(static_cast<qulonglong>(eid));
	}
	if (dcId != 0) {
		mObj[u"dcId"_q] = dcId;
	}
	if (!stickerSetId.isEmpty() || !stickerSetShortName.isEmpty()) {
		mObj[u"stickerSetId"_q] = stickerSetId;
		mObj[u"stickerSetAccessHash"_q] = stickerSetAccessHash;
		mObj[u"stickerSetShortName"_q] = stickerSetShortName;
	}
	if (!contactUserId.isEmpty()) {
		mObj[u"contactUserId"_q] = contactUserId;
		mObj[u"contactFirstName"_q] = contactFirstName;
		mObj[u"contactLastName"_q] = contactLastName;
	}
	if (locationLat && locationLon) {
		mObj[u"locationLat"_q] = *locationLat;
		mObj[u"locationLon"_q] = *locationLon;
	}
	mObj[u"contactName"_q] = contactName;
	mObj[u"contactPhone"_q] = contactPhone;
	mObj[u"venueTitle"_q] = venueTitle;
	mObj[u"venueAddress"_q] = venueAddress;
	mObj[u"callDuration"_q] = callDuration;
	mObj[u"callIsVideo"_q] = callIsVideo;
	mObj[u"callReason"_q] = callReason;
	mObj[u"mediaType"_q] = mediaType;
	mObj[u"mediaWidth"_q] = mediaW;
	mObj[u"mediaHeight"_q] = mediaH;
	mObj[u"mediaLabel"_q] = mediaLabel;
	mObj[u"fileName"_q] = fileName;
	mObj[u"fileSize"_q] = fileSize;
	mObj[u"mimeType"_q] = mimeType;
	mObj[u"durationMs"_q] = durationMs;
	mObj[u"waveform"_q] = waveformArr;
	mObj[u"downloadProgress"_q] = downloadProgress;
	mObj[u"isDownloading"_q] = isDownloading;
	mObj[u"localFilePath"_q] = localFilePath;
	mObj[u"webpageUrl"_q] = webpageUrl;
	mObj[u"webpageTitle"_q] = webpageTitle;
	mObj[u"webpageSite"_q] = webpageSite;
	mObj[u"webpageDescription"_q] = webpageDescription;
	mObj[u"webPageThumbDocId"_q] = webPageThumbDocId;
	mObj[u"webPageHasPhoto"_q] = webPageHasPhoto;
	mObj[u"webPageHasIv"_q] = webPageHasIv;
	mObj[u"docId"_q] = docIdStr;
	mObj[u"audioTitle"_q] = audioTitle;
	mObj[u"audioPerformer"_q] = audioPerformer;
	mObj[u"duration"_q] = audioDuration;
	mObj[u"mediaSpoiler"_q] = mediaSpoiler;
	mObj[u"hasSpoiler"_q] = mediaSpoiler;
	mObj[u"transcribedText"_q] = transcribedText;
	mObj[u"transcribePending"_q] = transcribePending;
	if (const auto *fc = item->Get<HistoryMessageFactcheck>();
			fc && !fc->data.empty()) {
		mObj[u"factcheckText"_q] = fc->data.text.text;
		mObj[u"factcheckCountry"_q] = fc->data.country;
	} else {
		mObj[u"factcheckText"_q] = QString();
		mObj[u"factcheckCountry"_q] = QString();
	}
	mObj[u"editHistoryCount"_q] = (precomputedEditCount >= 0)
		? precomputedEditCount
		: FlutterBridge::AyuCountEditHistory(
			contextPeerId.value,
			item->id.bare);
	mObj[u"isDeletedLocally"_q] = false;
	mObj[u"deletedAt"_q] = 0;
	{
		bool ayuFiltered = false;
		const uint64_t acctId = _session ? _session->userId().bare : 0ULL;
		const uint64_t senderIdVal = static_cast<uint64_t>(sender->id.value);
		const uint64_t ctxPeerVal = static_cast<uint64_t>(contextPeerId.value);
		const QString textForFilter = item->isService()
			? item->notificationText().text
			: item->originalText().text;
		for (const auto &f : FlutterBridge::AyuListRegexFilters(acctId)) {
			if (!f.enabled) {
				continue;
			}
			if (f.peerId != 0 && f.peerId != ctxPeerVal) {
				continue;
			}
			if (f.isShadowBanUser) {
				if (f.targetUserId != 0 && f.targetUserId == senderIdVal) {
					ayuFiltered = true;
					break;
				}
			} else if (!f.pattern.empty() && !textForFilter.isEmpty()) {
				const auto cacheKey = std::string(
					f.caseInsensitive ? "i:" : "s:") + f.pattern;
				auto it = _regexCache.find(cacheKey);
				if (it == _regexCache.end()) {
					if (_regexCache.size() >= 256) {
						_regexCache.clear();
					}
					QRegularExpression compiled(
						QString::fromStdString(f.pattern),
						f.caseInsensitive
							? QRegularExpression::CaseInsensitiveOption
							: QRegularExpression::NoPatternOption);
					it = _regexCache.emplace(
						cacheKey,
						std::move(compiled)).first;
				}
				if (it->second.isValid()
						&& it->second.match(textForFilter).hasMatch()) {
					ayuFiltered = true;
					break;
				}
			}
		}
		mObj[u"ayuFiltered"_q] = ayuFiltered;
	}
	if (const auto *markup = item->inlineReplyMarkup()) {
		QJsonArray rowsArr;
		for (const auto &row : markup->data.rows) {
			QJsonArray btnArr;
			for (const auto &btn : row) {
				using BT = HistoryMessageMarkupButton::Type;
				QString bType = u"other"_q;
				switch (btn.type) {
				case BT::Url: bType = u"url"_q; break;
				case BT::WebView: bType = u"webview"_q; break;
				case BT::SimpleWebView: bType = u"simple_webview"_q; break;
				case BT::Callback:
				case BT::CallbackWithPassword: bType = u"callback"_q; break;
				case BT::CopyText: bType = u"copy"_q; break;
				case BT::SwitchInline:
				case BT::SwitchInlineSame: bType = u"switch_inline"_q; break;
				default: break;
				}
				QJsonObject bObj;
				bObj[u"text"_q] = btn.text;
				bObj[u"type"_q] = bType;
				if (btn.type == BT::Url
						|| btn.type == BT::WebView
						|| btn.type == BT::SimpleWebView) {
					bObj[u"url"_q] = QString::fromUtf8(btn.data);
				} else if (btn.type == BT::Callback
						|| btn.type == BT::CallbackWithPassword) {
					bObj[u"callbackData"_q] = QString::fromLatin1(
						btn.data.toBase64());
				} else if (btn.type == BT::CopyText) {
					bObj[u"copyText"_q] = QString::fromUtf8(btn.data);
				} else if (btn.type == BT::SwitchInline
						|| btn.type == BT::SwitchInlineSame) {
					bObj[u"switchInline"_q] = QString::fromUtf8(btn.data);
				}
				AppendButtonVisual(bObj, btn, _session, this);
				btnArr.append(bObj);
			}
			if (!btnArr.isEmpty()) {
				rowsArr.append(btnArr);
			}
		}
		if (!rowsArr.isEmpty()) {
			mObj[u"inlineButtons"_q] = rowsArr;
		}
	}
	return mObj;
}

} // namespace FlutterBridge::detail
