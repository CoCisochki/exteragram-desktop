#include "flutter_bridge/bridge_controller.h"
#include "flutter_bridge/bridge_common.h"
#include "flutter_bridge/bridge_frame_push.h"
#include "flutter_bridge/media/media_internal.h"
#include "chat_helpers/stickers_list_widget.h"
#include "data/data_emoji_statuses.h"
#include "data/stickers/data_custom_emoji.h"
#include "storage/localimageloader.h"
#include "ui/controls/tabbed_search.h"

#include <QtCore/QSet>

namespace FlutterBridge::detail {

void CoreBridgeController::EmitStickerSets() {
	if (!_session) {
		return;
	}
	const auto &stickers = _session->data().stickers();
	const auto &order = stickers.setsOrder();
	const auto &sets = stickers.sets();
	auto serializeStickerDoc = [&](not_null<DocumentData*> doc) {
		RegisterDoc(doc);
		const auto *st = doc->sticker();
		QJsonObject sObj;
		sObj[u"docId"_q] = QString::number(doc->id);
		sObj[u"emoji"_q] = st ? st->alt : QString();
		sObj[u"w"_q] = doc->dimensions.width();
		sObj[u"h"_q] = doc->dimensions.height();
		sObj[u"isLottie"_q] = st ? st->isLottie() : false;
		sObj[u"isWebm"_q] = st ? st->isWebm() : false;
		return sObj;
	};
	QJsonArray setsArr;
	int emittedSets = 0;
	bool requestedAny = false;
	for (const auto setId : order) {
		if (emittedSets >= 40) {
			break;
		}
		const auto it = sets.find(setId);
		if (it == sets.end() || !it->second) {
			continue;
		}
		const auto *set = it->second.get();
		if (set->flags & Data::StickersSetFlag::NotLoaded) {
			_session->api().scheduleStickerSetRequest(
				set->id,
				set->accessHash);
			requestedAny = true;
			continue;
		}
		if (set->stickers.isEmpty()) {
			continue;
		}
		QJsonArray itemsArr;
		int stickerCount = 0;
		for (auto *doc : set->stickers) {
			if (!doc || stickerCount >= 120) {
				break;
			}
			itemsArr.append(serializeStickerDoc(doc));
			stickerCount++;
		}
		if (itemsArr.isEmpty()) {
			continue;
		}
		auto *thumbDoc = set->lookupThumbnailDocument();
		if (thumbDoc) {
			RegisterDoc(thumbDoc);
		}
		const auto thumbId = thumbDoc
			? thumbDoc->id
			: set->stickers.front()->id;
		QJsonObject setObj;
		setObj[u"id"_q] = QString::number(set->id);
		setObj[u"accessHash"_q] = QString::number(set->accessHash);
		setObj[u"title"_q] = set->title;
		setObj[u"shortName"_q] = set->shortName;
		setObj[u"thumbDocId"_q] = QString::number(thumbId);
		setObj[u"stickers"_q] = itemsArr;
		setsArr.append(setObj);
		emittedSets++;
	}
	if (requestedAny) {
		_session->api().requestStickerSets();
	}
	QJsonArray favedArr;
	if (const auto fit = sets.find(Data::Stickers::FavedSetId);
			fit != sets.end() && fit->second) {
		for (auto *doc : fit->second->stickers) {
			if (!doc || favedArr.size() >= 120) {
				continue;
			}
			favedArr.append(serializeStickerDoc(doc));
		}
	}
	QJsonArray recentArr;
	std::unordered_set<DocumentId> recentSeen;
	for (const auto &entry : stickers.getRecentPack()) {
		if (auto *doc = entry.first; doc && recentSeen.insert(doc->id).second) {
			if (recentArr.size() >= 120) {
				break;
			}
			recentArr.append(serializeStickerDoc(doc));
		}
	}
	if (const auto rit = sets.find(Data::Stickers::CloudRecentSetId);
			rit != sets.end() && rit->second) {
		for (auto *doc : rit->second->stickers) {
			if (doc && recentSeen.insert(doc->id).second) {
				if (recentArr.size() >= 120) {
					break;
				}
				recentArr.append(serializeStickerDoc(doc));
			}
		}
	}
	QJsonObject out;
	out[u"sets"_q] = setsArr;
	out[u"favedStickers"_q] = favedArr;
	out[u"recentStickers"_q] = recentArr;
	PostJsonEvent("sticker_sets", ToUtf8Json(out));
}

void CoreBridgeController::EmitCustomEmojiSets() {
	if (!_session) {
		return;
	}
	const auto &stickers = _session->data().stickers();
	const auto &sets = stickers.sets();
	std::vector<uint64> candidateIds;
	std::unordered_set<uint64> seenIds;
	const auto appendOrder = [&](const Data::StickersSetsOrder &order) {
		for (const auto setId : order) {
			if (seenIds.insert(setId).second) {
				candidateIds.push_back(setId);
			}
		}
	};
	appendOrder(stickers.emojiSetsOrder());
	appendOrder(stickers.featuredEmojiSetsOrder());
	if (stickers.featuredEmojiSetsOrder().empty()) {
		_session->api().updateCustomEmoji();
	}

	const auto coloredSetId =
		_session->data().customEmojiManager().coloredSetId();
	QJsonArray setsArr;
	constexpr int kMaxEmittedSets = 120;
	constexpr int kMaxEagerSetFetches = 24;
	int emittedSets = 0;
	int requestedCount = 0;
	bool requestedAny = false;
	for (const auto setId : candidateIds) {
		if (emittedSets >= kMaxEmittedSets) {
			break;
		}
		if (setId >= Data::Stickers::MegagroupSetId
				|| (coloredSetId != 0 && setId == coloredSetId)) {
			continue;
		}
		const auto it = sets.find(setId);
		if (it == sets.end() || !it->second) {
			continue;
		}
		const auto *set = it->second.get();
		if ((set->flags & Data::StickersSetFlag::ChannelStatus)
				|| set->title.trimmed().isEmpty()) {
			continue;
		}
		if (set->flags & Data::StickersSetFlag::NotLoaded) {
			// Avoid eagerly pulling every unloaded pack into Data::Stickers on open.
			if (requestedCount < kMaxEagerSetFetches) {
				_session->api().scheduleStickerSetRequest(
					set->id,
					set->accessHash);
				requestedCount++;
				requestedAny = true;
			}
			continue;
		}
		if (set->stickers.isEmpty()) {
			continue;
		}
		QJsonArray itemsArr;
		int count = 0;
		DocumentId firstStickerId = 0;
		for (const auto *doc : set->stickers) {
			if (!doc || doc->isNull() || count >= 200) {
				continue;
			}
			const auto *st = doc->sticker();
			if (!st) {
				continue;
			}
			if (firstStickerId == 0) {
				firstStickerId = doc->id;
			}
			QJsonObject eObj;
			eObj[u"docId"_q] = QString::number(doc->id);
			eObj[u"emoji"_q] = st->alt;
			eObj[u"isColored"_q] = doc->emojiUsesTextColor();
			itemsArr.append(eObj);
			count++;
		}
		if (itemsArr.isEmpty() || firstStickerId == 0) {
			continue;
		}
		const auto *thumbDoc = set->lookupThumbnailDocument();
		const auto thumbId = (thumbDoc
				&& !thumbDoc->isNull()
				&& ranges::contains(set->stickers, thumbDoc))
			? thumbDoc->id
			: firstStickerId;
		QJsonObject setObj;
		setObj[u"id"_q] = QString::number(set->id);
		setObj[u"accessHash"_q] = QString::number(
			static_cast<qulonglong>(set->accessHash));
		setObj[u"title"_q] = set->title;
		setObj[u"shortName"_q] = set->shortName;
		setObj[u"thumbDocId"_q] = QString::number(thumbId);
		setObj[u"isInstalled"_q] = static_cast<bool>(
			set->flags & Data::StickersSetFlag::Installed);
		setObj[u"isFeatured"_q] = static_cast<bool>(
			set->flags & Data::StickersSetFlag::Featured);
		setObj[u"items"_q] = itemsArr;
		setsArr.append(setObj);
		emittedSets++;
	}
	if (requestedAny) {
		_session->api().requestStickerSets();
	}
	QJsonObject out;
	out[u"sets"_q] = setsArr;
	PostJsonEvent("custom_emoji_sets", ToUtf8Json(out));
}

void CoreBridgeController::LoadEmojiStatuses() {
	if (!_session) {
		return;
	}
	_pickerPreloaded = true;
	auto &statuses = _session->data().emojiStatuses();
	statuses.refreshRecent();
	statuses.refreshDefault();
	statuses.refreshColored();
	statuses.refreshCollectibles();
	statuses.requestStatusGroups();
	EmitCustomEmojiSets();
	EmitEmojiStatuses();
}

void CoreBridgeController::EmitEmojiStatuses() {
	if (!_session) {
		return;
	}
	static Main::Session *sRequestedSession = nullptr;
	static std::unordered_set<DocumentId> sRequestedDocIds;
	if (sRequestedSession != _session) {
		sRequestedSession = _session;
		sRequestedDocIds.clear();
	}
	auto &statuses = _session->data().emojiStatuses();
	std::vector<DocumentId> missingDocIds;
	const auto queueMissing = [&](DocumentId docId) {
		if (docId != 0 && sRequestedDocIds.insert(docId).second) {
			missingDocIds.push_back(docId);
		}
	};
	const auto fillCollectibleFields = [&](
			QJsonObject &obj,
			const Data::EmojiStatusCollectible *col) {
		obj[u"collectibleId"_q] = QString::number(
			static_cast<qulonglong>(col->id));
		obj[u"title"_q] = col->title;
		obj[u"slug"_q] = col->slug;
		obj[u"patternDocId"_q] = QString::number(
			static_cast<qulonglong>(col->patternDocumentId));
		obj[u"centerColor"_q] = static_cast<qint64>(col->centerColor.rgba());
		obj[u"edgeColor"_q] = static_cast<qint64>(col->edgeColor.rgba());
		obj[u"patternColor"_q] = static_cast<qint64>(col->patternColor.rgba());
		obj[u"textColor"_q] = static_cast<qint64>(col->textColor.rgba());
		if (col->patternDocumentId != 0) {
			if (auto *pDoc = _session->data().document(
					col->patternDocumentId).get();
					pDoc && !pDoc->isNull()) {
				RegisterDoc(pDoc);
			}
		}
	};
	const auto makeItem = [&](
			DocumentId docId,
			bool forceColored,
			bool includeCollectibleZero,
			const Data::EmojiStatusCollectible *col) -> std::optional<QJsonObject> {
		if (docId == 0) {
			return std::nullopt;
		}
		auto *doc = _session->data().document(docId).get();
		if (!doc || doc->isNull()) {
			queueMissing(docId);
			return std::nullopt;
		}
		RegisterDoc(doc);
		const auto *st = doc->sticker();
		QJsonObject item;
		item[u"docId"_q] = QString::number(static_cast<qulonglong>(docId));
		item[u"emoji"_q] = st ? st->alt : QString();
		item[u"isColored"_q] = forceColored ? true : doc->emojiUsesTextColor();
		if (col) {
			fillCollectibleFields(item, col);
		} else if (includeCollectibleZero) {
			item[u"collectibleId"_q] = u"0"_q;
		}
		return item;
	};

	QJsonArray coloredArr;
	for (const auto &status : statuses.list(Data::EmojiStatuses::Type::Colored)) {
		if (const auto item = makeItem(status.documentId, true, false, nullptr)) {
			coloredArr.append(*item);
		}
	}

	QJsonArray recentArr;
	for (const auto &status : statuses.list(Data::EmojiStatuses::Type::Recent)) {
		const auto *col = status.collectible.get();
		if (col) {
			if (const auto *info = statuses.collectibleInfo(col->id)) {
				col = info;
			}
		}
		const auto docId = col ? col->documentId : status.documentId;
		if (const auto item = makeItem(docId, false, true, col)) {
			recentArr.append(*item);
		}
	}

	QJsonArray defaultArr;
	for (const auto &status : statuses.list(Data::EmojiStatuses::Type::Default)) {
		if (const auto item = makeItem(status.documentId, false, false, nullptr)) {
			defaultArr.append(*item);
		}
	}

	QJsonArray collectiblesArr;
	for (const auto &status : statuses.list(
			Data::EmojiStatuses::Type::Collectibles)) {
		const auto *col = status.collectible.get();
		if (col) {
			if (const auto *info = statuses.collectibleInfo(col->id)) {
				col = info;
			}
		}
		if (!col) {
			continue;
		}
		if (const auto item = makeItem(col->documentId, false, false, col)) {
			collectiblesArr.append(*item);
		}
	}

	for (const auto &gVal : _cachedStatusGroupsJson) {
		const auto gObj = gVal.toObject();
		bool okId = false;
		const auto gid = static_cast<DocumentId>(
			gObj.value(u"iconDocId"_q).toString().toULongLong(&okId));
		if (!okId || gid == 0) {
			continue;
		}
		auto *gDoc = _session->data().document(gid).get();
		if (!gDoc || gDoc->isNull()) {
			queueMissing(gid);
		} else {
			RegisterDoc(gDoc);
		}
	}

	if (!missingDocIds.empty()) {
		const auto alive = _aliveToken;
		auto *capturedSession = _session;
		constexpr size_t kBatchLimit = 100;
		for (size_t offset = 0; offset < missingDocIds.size(); offset += kBatchLimit) {
			const size_t end = std::min(missingDocIds.size(), offset + kBatchLimit);
			QVector<MTPlong> batch;
			std::vector<DocumentId> batchIds;
			batch.reserve(static_cast<int>(end - offset));
			batchIds.reserve(end - offset);
			for (size_t i = offset; i < end; ++i) {
				batch.push_back(MTP_long(missingDocIds[i]));
				batchIds.push_back(missingDocIds[i]);
			}
			_session->api().request(MTPmessages_GetCustomEmojiDocuments(
				MTP_vector<MTPlong>(batch)
			)).done([this, alive, capturedSession](
					const MTPVector<MTPDocument> &result) {
				if (!*alive || _session != capturedSession || !_session) {
					return;
				}
				for (const auto &entry : result.v) {
					auto doc = _session->data().processDocument(entry);
					if (!doc->isNull()) {
						RegisterDoc(doc);
					}
				}
				EmitEmojiStatuses();
			}).fail([alive, capturedSession, batchIds = std::move(batchIds)](
					const MTP::Error &) {
				if (!*alive || sRequestedSession != capturedSession) {
					return;
				}
				for (const auto id : batchIds) {
					sRequestedDocIds.erase(id);
				}
			}).send();
		}
	}

	QJsonObject out;
	out[u"colored"_q] = coloredArr;
	out[u"recent"_q] = recentArr;
	out[u"default"_q] = defaultArr;
	out[u"collectibles"_q] = collectiblesArr;
	out[u"groups"_q] = _cachedStatusGroupsJson;
	out[u"selfStatusUntil"_q] = static_cast<qint64>(
		statuses.automaticClearAt(_session->user()));
	PostJsonEvent("emoji_statuses", ToUtf8Json(out));
}

void CoreBridgeController::SearchEmojiStatuses(
		const QString &query,
		const QString &emoticon,
		const QStringList &emoticons) {
	if (!_session) {
		return;
	}
	if (_emojiStatusSearchReqId) {
		_session->api().request(base::take(_emojiStatusSearchReqId)).cancel();
	}
	const auto q = query.trimmed();
	const auto emo = emoticon.trimmed();
	const auto expectedKey = q + u"\n"_q + emo;
	_emojiStatusSearchQuery = expectedKey;

	QSet<QString> targetEmoticons;
	QSet<EmojiPtr> targetEmojiPtrs;
	const auto addEmoticon = [&](const QString &raw) {
		const auto trimmed = raw.trimmed();
		if (trimmed.isEmpty()) {
			return;
		}
		targetEmoticons.insert(trimmed);
		if (const auto e = Ui::Emoji::Find(trimmed)) {
			targetEmojiPtrs.insert(e);
		}
	};
	addEmoticon(emo);
	for (const auto &entry : emoticons) {
		addEmoticon(entry);
	}
	if (q.isEmpty() && targetEmoticons.isEmpty()) {
		QJsonObject out;
		out[u"query"_q] = q;
		out[u"emoticon"_q] = emo;
		out[u"items"_q] = QJsonArray();
		PostJsonEvent("emoji_status_search_results", ToUtf8Json(out));
		return;
	}

	const auto qEmoji = !q.isEmpty() ? Ui::Emoji::Find(q) : nullptr;
	const auto &stickers = _session->data().stickers();
	const auto &sets = stickers.sets();
	std::vector<uint64> candidateSetIds;
	std::unordered_set<uint64> seenSetIds;
	const auto appendSetOrder = [&](const Data::StickersSetsOrder &order) {
		for (const auto setId : order) {
			if (seenSetIds.insert(setId).second) {
				candidateSetIds.push_back(setId);
			}
		}
	};
	appendSetOrder(stickers.emojiSetsOrder());
	appendSetOrder(stickers.featuredEmojiSetsOrder());
	for (const auto &[setId, setPtr] : sets) {
		if (setPtr && (setPtr->flags & Data::StickersSetFlag::Emoji)) {
			if (seenSetIds.insert(setId).second) {
				candidateSetIds.push_back(setId);
			}
		}
	}

	QJsonArray itemsArr;
	std::unordered_set<DocumentId> seenDocIds;
	for (const auto setId : candidateSetIds) {
		if (itemsArr.size() >= 120) {
			break;
		}
		const auto it = sets.find(setId);
		if (it == sets.end() || !it->second) {
			continue;
		}
		const auto *set = it->second.get();
		if ((set->flags & Data::StickersSetFlag::NotLoaded)
				|| set->stickers.isEmpty()) {
			continue;
		}
		const bool setMatchesQuery = !q.isEmpty()
			&& (set->title.contains(q, Qt::CaseInsensitive)
				|| set->shortName.contains(q, Qt::CaseInsensitive));
		for (const auto *doc : set->stickers) {
			if (itemsArr.size() >= 120) {
				break;
			}
			if (!doc || doc->isNull()) {
				continue;
			}
			const auto *st = doc->sticker();
			const auto alt = st ? st->alt : QString();
			const auto stEmoji = !alt.isEmpty() ? Ui::Emoji::Find(alt) : nullptr;
			const bool queryMatch = !q.isEmpty()
				&& (setMatchesQuery
					|| (!alt.isEmpty()
						&& (alt.contains(q, Qt::CaseInsensitive)
							|| (qEmoji && stEmoji && stEmoji == qEmoji))));
			const bool emoticonMatch = !targetEmoticons.isEmpty()
				&& !alt.isEmpty()
				&& (targetEmoticons.contains(alt)
					|| (stEmoji && targetEmojiPtrs.contains(stEmoji)));
			if (!queryMatch && !emoticonMatch) {
				continue;
			}
			if (!seenDocIds.insert(doc->id).second) {
				continue;
			}
			RegisterDoc(const_cast<DocumentData*>(doc));
			QJsonObject item;
			item[u"docId"_q] = QString::number(static_cast<qulonglong>(doc->id));
			item[u"emoji"_q] = alt;
			item[u"isColored"_q] = doc->emojiUsesTextColor();
			itemsArr.append(item);
		}
	}

	QJsonObject immediateOut;
	immediateOut[u"query"_q] = q;
	immediateOut[u"emoticon"_q] = emo;
	immediateOut[u"items"_q] = itemsArr;
	PostJsonEvent("emoji_status_search_results", ToUtf8Json(immediateOut));

	if (q.isEmpty() && emo.isEmpty()) {
		return;
	}
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	using Flag = MTPmessages_SearchStickers::Flag;
	_emojiStatusSearchReqId = _session->api().request(MTPmessages_SearchStickers(
		MTP_flags(Flag::f_emojis),
		MTP_string(q),
		MTP_string(emo),
		MTP_vector<MTPstring>(ChatHelpers::SearchStickersLangCodes()),
		MTP_int(0),
		MTP_int(80),
		MTP_long(0)
	)).done([
		this,
		alive,
		capturedSession,
		q,
		emo,
		expectedKey,
		mergedItems = std::move(itemsArr),
		seenDocIds = std::move(seenDocIds)
	](const MTPmessages_FoundStickers &result) mutable {
		if (!*alive || _session != capturedSession || !_session) {
			return;
		}
		if (_emojiStatusSearchQuery != expectedKey) {
			return;
		}
		_emojiStatusSearchReqId = 0;
		result.match([&](const MTPDmessages_foundStickers &data) {
			for (const auto &sticker : data.vstickers().v) {
				const auto doc = _session->data().processDocument(sticker);
				if (doc->isNull() || !seenDocIds.insert(doc->id).second) {
					continue;
				}
				RegisterDoc(doc);
				const auto *st = doc->sticker();
				QJsonObject item;
				item[u"docId"_q] = QString::number(
					static_cast<qulonglong>(doc->id));
				item[u"emoji"_q] = st ? st->alt : QString();
				item[u"isColored"_q] = doc->emojiUsesTextColor();
				mergedItems.append(item);
			}
		}, [](const MTPDmessages_foundStickersNotModified &) {
		});
		QJsonObject out;
		out[u"query"_q] = q;
		out[u"emoticon"_q] = emo;
		out[u"items"_q] = mergedItems;
		PostJsonEvent("emoji_status_search_results", ToUtf8Json(out));
	}).fail([this, alive, capturedSession, expectedKey](const MTP::Error &) {
		if (!*alive || _session != capturedSession || !_session) {
			return;
		}
		if (_emojiStatusSearchQuery == expectedKey) {
			_emojiStatusSearchReqId = 0;
		}
	}).handleAllErrors().send();
}

void CoreBridgeController::ToggleCustomEmojiSet(uint64_t setId, bool install) {
	const auto emitResult = [setId, install](bool ok, const QString &error) {
		QJsonObject out;
		out[u"setId"_q] = QString::number(static_cast<qulonglong>(setId));
		out[u"installed"_q] = install;
		out[u"ok"_q] = ok;
		if (!error.isEmpty()) {
			out[u"error"_q] = error;
		}
		PostJsonEvent("sticker_set_install_result", ToUtf8Json(out));
	};
	if (!_session || setId == 0) {
		emitResult(false, u"Invalid custom emoji set"_q);
		return;
	}
	const auto &sets = _session->data().stickers().sets();
	const auto it = sets.find(setId);
	if (it == sets.end() || !it->second) {
		emitResult(false, u"Custom emoji set not found"_q);
		return;
	}
	const uint64_t accessHash = it->second->accessHash;
	const auto inputSet = MTP_inputStickerSetID(
		MTP_long(setId),
		MTP_long(accessHash));
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	if (install) {
		_session->api().request(MTPmessages_InstallStickerSet(
			inputSet,
			MTP_bool(false)
		)).done([this, alive, capturedSession, setId, accessHash, emitResult](
				const MTPmessages_StickerSetInstallResult &result) {
			if (!*alive || _session != capturedSession || !_session) {
				return;
			}
			auto &stickers = _session->data().stickers();
			stickers.installLocally(setId);
			const auto it = stickers.sets().find(setId);
			if (it == stickers.sets().end() || it->second->stickers.empty()) {
				_session->api().scheduleStickerSetRequest(setId, accessHash);
				_session->api().requestStickerSets();
			}
			result.match([&](const MTPDmessages_stickerSetInstallResultArchive &d) {
				stickers.applyArchivedResult(d);
			}, [](const MTPDmessages_stickerSetInstallResultSuccess &) {
			});
			EmitCustomEmojiSets();
			emitResult(true, QString());
		}).fail([alive, emitResult](const MTP::Error &error) {
			if (!*alive) {
				return;
			}
			emitResult(false, error.type());
		}).send();
	} else {
		_session->api().request(MTPmessages_UninstallStickerSet(
			inputSet
		)).done([this, alive, capturedSession, setId, emitResult](
				const MTPBool &) {
			if (!*alive || _session != capturedSession || !_session) {
				return;
			}
			auto &stickers = _session->data().stickers();
			if (const auto it = stickers.sets().find(setId);
					it != stickers.sets().end() && it->second) {
				stickers.removeFromInstalled(
					it->second->type(),
					Data::StickersSetsOrder{ setId },
					Data::Stickers::Removal::Uninstall);
			}
			_session->api().updateCustomEmoji();
			EmitCustomEmojiSets();
			emitResult(true, QString());
		}).fail([alive, emitResult](const MTP::Error &error) {
			if (!*alive) {
				return;
			}
			emitResult(false, error.type());
		}).send();
	}
}

} // namespace FlutterBridge::detail
