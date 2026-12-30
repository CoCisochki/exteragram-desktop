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

void CoreBridgeController::SubscribeHistoryViewer() {
	_historyLifetime.destroy();
	_commentReplies.reset();
	if (!_session || !_activeHistory) {
		_lastSliceIds.clear();
		_hasMoreOlder = false;
		_hasMoreNewer = false;
		EmitHistorySlice();
		return;
	}
	Data::MessagePosition anchor = Data::MaxMessagePosition;
	if (_historyAroundId > 0 && _activePeerId) {
		const auto fullId = FullMsgId(_activePeerId, _historyAroundId);
		const auto *item = _session->data().message(fullId);
		anchor = item
			? item->position()
			: Data::MessagePosition{ .fullId = fullId, .date = 0 };
	}
	if (_activeTopicRootId > 0
		&& !_isCommentThread
		&& _activeHistory->peer->isForum()) {
		if (auto *forum = _activeHistory->peer->forum()) {
			if (auto *topic = forum->enforceTopicFor(_activeTopicRootId)) {
				topic->replies()->source(
					anchor,
					_historyLimitBefore,
					_historyLimitAfter
				) | rpl::on_next([this, peerId = _activePeerId, topicId = _activeTopicRootId](
						Data::MessagesSlice &&slice) {
					_lastSliceIds = std::move(slice.ids);
					_hasMoreOlder = slice.skippedBefore.value_or(0) > 0;
					_hasMoreNewer = slice.skippedAfter.value_or(0) > 0;
					if (slice.fullCount.has_value() && _session) {
						CacheTopicMessageCount(
							_session,
							peerId,
							topicId,
							*slice.fullCount);
						SchedulePeerInfoEmit();
						ScheduleForumTopicsEmit();
					}
					ScheduleHistoryEmit();
				}, _historyLifetime);
				return;
			}
		}
	}
	if (_activeTopicRootId > 0) {
		_commentReplies = std::make_shared<Data::RepliesList>(
			_activeHistory,
			_activeTopicRootId);
		_commentReplies->source(
			anchor,
			_historyLimitBefore,
			_historyLimitAfter
		) | rpl::on_next([this](Data::MessagesSlice &&slice) {
			_lastSliceIds = std::move(slice.ids);
			_hasMoreOlder = slice.skippedBefore.value_or(0) > 0;
			_hasMoreNewer = slice.skippedAfter.value_or(0) > 0;
			ScheduleHistoryEmit();
		}, _historyLifetime);
		return;
	}
	Data::HistoryMessagesViewer(
		_activeHistory,
		anchor,
		_historyLimitBefore,
		_historyLimitAfter
	) | rpl::on_next([this](Data::MessagesSlice &&slice) {
		_lastSliceIds = std::move(slice.ids);
		_hasMoreOlder = slice.skippedBefore.value_or(0) > 0;
		_hasMoreNewer = slice.skippedAfter.value_or(0) > 0;
		ScheduleHistoryEmit();
	}, _historyLifetime);
}

void CoreBridgeController::ScheduleHistoryEmit() {
	if (!_historyTimer.isActive()) {
		_historyTimer.callOnce(25);
	}
}


void CoreBridgeController::EmitHistorySlice() {
	QJsonObject payload;
	payload[u"peerId"_q] = _activePeerId
		? QString::number(_activePeerId.value)
		: u"0"_q;
	payload[u"topicRootId"_q] = QString::number(_activeTopicRootId.bare);
	if (_activeTopicRootId > 0 && _activeHistory && _activeHistory->peer->isForum()) {
		if (auto *t = _activeHistory->peer->forumTopicFor(_activeTopicRootId)) {
			payload[u"topicTitle"_q] = t->title();
			payload[u"topicColorId"_q] = t->colorId();
		}
	}
	payload[u"hasMoreOlder"_q] = _hasMoreOlder;
	payload[u"hasMoreNewer"_q] = _hasMoreNewer;
	MsgId inboxReadTill = _activeHistory
		? _activeHistory->inboxReadTillId()
		: MsgId(0);
	int activeUnreadCount = _activeHistory ? _activeHistory->unreadCount() : 0;
	if (_activeTopicRootId > 0
			&& !_isCommentThread
			&& _activeHistory
			&& _activeHistory->peer->isForum()) {
		if (auto *t = _activeHistory->peer->forumTopicFor(_activeTopicRootId)) {
			if (const auto replies = t->replies()) {
				inboxReadTill = replies->inboxReadTillId();
				activeUnreadCount = replies->displayedUnreadCount();
			}
		}
	} else if (_isCommentThread && _commentReplies) {
		inboxReadTill = _commentReplies->inboxReadTillId();
		activeUnreadCount = _commentReplies->displayedUnreadCount();
	}
	payload[u"readInboxMaxId"_q] = QString::number(inboxReadTill.bare);
	payload[u"inboxReadTillId"_q] = QString::number(inboxReadTill.bare);
	QJsonArray rkRows;
	std::optional<QJsonObject> rkRich;
	if (_session
			&& _activeHistory
			&& !_isCommentThread
			&& _activeHistory->lastKeyboardId > 0) {
		if (auto *kbItem = _session->data().message(
				_activeHistory->peer->id,
				_activeHistory->lastKeyboardId)) {
			// Prevent a different topic's keyboard from leaking into the active topic.
			const auto matchesTopicScope = (_activeTopicRootId <= 0)
				|| (kbItem->topicRootId() == _activeTopicRootId);
			if (const auto *kb = matchesTopicScope
					? kbItem->Get<HistoryMessageReplyMarkup>()
					: nullptr) {
				if (!(kb->data.flags & ReplyMarkupFlag::Inline)
					&& !(kb->data.flags & ReplyMarkupFlag::None)) {
					QJsonArray richRows;
					for (const auto &row : kb->data.rows) {
						QJsonArray rArr;
						QJsonArray richRow;
						for (const auto &btn : row) {
							if (!btn.text.isEmpty()) {
								rArr.append(btn.text);
							}
							using BT = HistoryMessageMarkupButton::Type;
							QString bType = u"other"_q;
							QString bData;
							switch (btn.type) {
							case BT::Default: bType = u"default"_q; break;
							case BT::Url:
								bType = u"url"_q;
								bData = QString::fromUtf8(btn.data);
								break;
							case BT::Callback:
								bType = u"callback"_q;
								bData = QString::fromLatin1(
									btn.data.toBase64());
								break;
							case BT::CallbackWithPassword:
								bType = u"callback_password"_q;
								bData = QString::fromLatin1(
									btn.data.toBase64());
								break;
							case BT::RequestPhone: bType = u"request_phone"_q; break;
							case BT::RequestLocation: bType = u"request_location"_q; break;
							case BT::RequestPoll:
								bType = u"request_poll"_q;
								if (!btn.data.isEmpty()) {
									bData = (btn.data[0] != 0)
										? u"quiz"_q
										: u"regular"_q;
								}
								break;
							case BT::RequestPeer:
								bType = u"request_peer"_q;
								bData = QString::number(btn.buttonId);
								break;
							case BT::SwitchInline:
								bType = u"switch_inline"_q;
								bData = QString::fromUtf8(btn.data);
								break;
							case BT::SwitchInlineSame:
								bType = u"switch_inline_same"_q;
								bData = QString::fromUtf8(btn.data);
								break;
							case BT::Game: bType = u"game"_q; break;
							case BT::Buy: bType = u"buy"_q; break;
							case BT::Auth:
								bType = u"auth"_q;
								bData = QString::fromUtf8(btn.data);
								break;
							case BT::UserProfile:
								bType = u"user_profile"_q;
								bData = QString::fromUtf8(btn.data);
								break;
							case BT::WebView:
								bType = u"webview"_q;
								bData = QString::fromUtf8(btn.data);
								break;
							case BT::SimpleWebView:
								bType = u"simple_webview"_q;
								bData = QString::fromUtf8(btn.data);
								break;
							case BT::CopyText:
								bType = u"copy_text"_q;
								bData = QString::fromUtf8(btn.data);
								break;
							case BT::Disabled: bType = u"disabled"_q; break;
							default: break;
							}
							if (!btn.text.isEmpty()) {
								QJsonObject bObj;
								bObj[u"text"_q] = btn.text;
								bObj[u"type"_q] = bType;
								bObj[u"data"_q] = bData;
								if (btn.type == BT::RequestPoll
									&& !btn.data.isEmpty()
									&& btn.data[0] != 0) {
									bObj[u"isQuiz"_q] = true;
								}
								AppendButtonVisual(bObj, btn, _session, this);
								richRow.append(bObj);
							}
						}
						if (!rArr.isEmpty()) {
							rkRows.append(rArr);
						}
						if (!richRow.isEmpty()) {
							richRows.append(richRow);
						}
					}
					if (!richRows.isEmpty()) {
						QJsonObject richObj;
						richObj[u"singleUse"_q] = bool(
							kb->data.flags & ReplyMarkupFlag::SingleUse);
						richObj[u"resize"_q] = bool(
							kb->data.flags & ReplyMarkupFlag::Resize);
						richObj[u"persistent"_q] = bool(
							kb->data.flags & ReplyMarkupFlag::Persistent);
						richObj[u"selective"_q] = bool(
							kb->data.flags & ReplyMarkupFlag::Selective);
						richObj[u"placeholder"_q] = kb->data.placeholder;
						richObj[u"rows"_q] = richRows;
						rkRich = std::move(richObj);
					}
				}
			}
		}
	}
	payload[u"replyKeyboard"_q] = rkRows;
	if (rkRich) {
		payload[u"replyKeyboardRich"_q] = *rkRich;
	}
	if (_activeHistory) {
		const auto *draft = _activeHistory->localDraft(
			_activeTopicRootId,
			PeerId());
		if (!draft || Data::DraftIsNull(draft)) {
			draft = _activeHistory->cloudDraft(_activeTopicRootId, PeerId());
		}
		if (draft && !Data::DraftIsNull(draft)) {
			payload[u"draftText"_q] = draft->textWithTags.text;
			payload[u"draftReplyId"_q] = QString::number(
				draft->reply.messageId.msg.bare);
		} else {
			payload[u"draftText"_q] = QString();
			payload[u"draftReplyId"_q] = u"0"_q;
		}
	}

	struct MergedMsg {
		int64_t sortId = 0;
		QJsonObject obj;
	};
	std::vector<MergedMsg> merged;
	std::set<int64_t> liveIds;
	int64_t minId = std::numeric_limits<int64_t>::max();
	int64_t maxId = 0;

	std::unordered_map<int64_t, int32_t> editCountMap;
	MsgId firstUnreadNonService = 0;
	MsgId firstUnreadAny = 0;
	if (_session && _activeHistory && !_lastSliceIds.empty()) {
		for (const auto &fullId : _lastSliceIds) {
			if (auto *item = _session->data().message(fullId)) {
				const int64_t bare = item->id.bare;
				if (bare > 0) {
					minId = std::min(minId, bare);
					maxId = std::max(maxId, bare);
				}
			}
		}
		if (maxId > 0 && _activePeerId) {
			editCountMap = FlutterBridge::AyuCountEditHistoryMap(
				_activePeerId.value,
				minId,
				maxId);
		}
		merged.reserve(_lastSliceIds.size());
		for (const auto &fullId : _lastSliceIds) {
			auto *item = _session->data().message(fullId);
			if (!item) {
				continue;
			}
			const int64_t bare = item->id.bare;
			liveIds.insert(bare);
			if (inboxReadTill.bare > 0
					&& !item->out()
					&& item->id > inboxReadTill) {
				if (!firstUnreadAny) {
					firstUnreadAny = item->id;
				}
				if (!firstUnreadNonService && !item->isService()) {
					firstUnreadNonService = item->id;
				}
			}
			const auto ecIt = editCountMap.find(bare);
			const int32_t editCount = (ecIt != editCountMap.end())
				? ecIt->second
				: 0;
			merged.push_back(MergedMsg{
				bare,
				SerializeMessage(item, _activePeerId, editCount),
			});
		}
		// Proactively warm avatars and small thumbs/stickers for visible tail messages.
		int avatarPreloadBudget = 16;
		int mediaPreloadBudget = 12;
		for (auto rIt = _lastSliceIds.rbegin();
				rIt != _lastSliceIds.rend()
					&& (avatarPreloadBudget > 0 || mediaPreloadBudget > 0);
				++rIt) {
			auto *item = _session->data().message(*rIt);
			if (!item) {
				continue;
			}
			if (avatarPreloadBudget > 0) {
				const auto sender = item->from();
				if (sender
						&& sender->hasUserpic()
						&& !_avatarViews.contains(sender->id.value)
						&& !_pendingAvatars.contains(sender->id.value)) {
					RequestAvatar(static_cast<int64_t>(sender->id.value), 88);
					avatarPreloadBudget--;
				}
			}
			if (mediaPreloadBudget > 0
					&& item->fullId().peer == _activePeerId) {
				if (const auto *media = item->media()) {
					if (media->photo()) {
						if (!_photoViews.contains(item->fullId())
								&& !_pendingPhotos.contains(item->fullId())) {
							RequestPhoto(
								static_cast<int64_t>(_activePeerId.value),
								item->id.bare,
								false);
							mediaPreloadBudget--;
						}
					} else if (auto *doc = media->document()) {
						if ((doc->sticker()
									|| doc->hasThumbnail()
									|| doc->isGifv()
									|| doc->isVideoFile()
									|| doc->isVideoMessage())
								&& !_docViews.contains(item->fullId())
								&& !_pendingDocs.contains(item->fullId())) {
							RequestSticker(
								static_cast<int64_t>(_activePeerId.value),
								item->id.bare);
							mediaPreloadBudget--;
						}
					}
				}
			}
		}
	}
	MsgId firstUnreadMsgId = firstUnreadNonService
		? firstUnreadNonService
		: firstUnreadAny;
	if (!firstUnreadMsgId && activeUnreadCount > 0 && inboxReadTill.bare > 0) {
		firstUnreadMsgId = MsgId(inboxReadTill.bare + 1);
	}
	payload[u"firstUnreadMsgId"_q] = QString::number(firstUnreadMsgId.bare);

	if (_activePeerId
		&& FlutterBridge::AyuShouldSaveDeletedMessages()) {
		const int64_t qMin = _lastSliceIds.empty()
			? 0
			: (_hasMoreOlder ? minId : 0);
		const int64_t qMax = (_hasMoreNewer && maxId > 0)
			? maxId
			: std::numeric_limits<int64_t>::max();
		const auto deletedList = FlutterBridge::AyuLoadDeletedInRange(
			_activePeerId.value,
			qMin,
			qMax,
			_activeTopicRootId.bare);
		std::unordered_map<int64_t, int32_t> delEditMap;
		if (!deletedList.empty()) {
			int64_t dMin = std::numeric_limits<int64_t>::max();
			int64_t dMax = 0;
			for (const auto &del : deletedList) {
				if (del.msgId > 0) {
					dMin = std::min(dMin, del.msgId);
					dMax = std::max(dMax, del.msgId);
				}
			}
			if (dMax > 0) {
				delEditMap = FlutterBridge::AyuCountEditHistoryMap(
					_activePeerId.value,
					dMin,
					dMax);
			}
		}
		for (const auto &del : deletedList) {
			if (liveIds.contains(del.msgId)) {
				continue;
			}
			QJsonObject dObj;
			dObj[u"msgId"_q] = QString::number(del.msgId);
			dObj[u"peerId"_q] = QString::number(del.peerId);
			dObj[u"groupedId"_q] = QString::number(
				static_cast<uint64_t>(del.groupedId));
			dObj[u"fromId"_q] = QString::number(del.fromId);
			dObj[u"fromName"_q] = QString::fromStdString(del.fromName);
			dObj[u"fromColorIndex"_q] = del.fromColorIndex;
			dObj[u"fromHasAvatar"_q] = (del.fromId != 0);
			dObj[u"date"_q] = static_cast<qint64>(del.date);
			dObj[u"editDate"_q] = 0;
			dObj[u"isOut"_q] = del.isOut;
			dObj[u"isRead"_q] = true;
			dObj[u"isService"_q] = false;
			dObj[u"text"_q] = QString::fromStdString(del.text);
			const auto entDoc = QJsonDocument::fromJson(
				QByteArray::fromStdString(del.entitiesJson));
			dObj[u"entities"_q] = entDoc.isArray() ? entDoc.array() : QJsonArray();
			dObj[u"replyToMsgId"_q] = QString::number(del.replyToMsgId);
			dObj[u"fwdFromName"_q] = QString::fromStdString(del.fwdFromName);
			dObj[u"reactions"_q] = QJsonArray();
			dObj[u"mediaType"_q] = QString::fromStdString(del.mediaType);
			int dw = 0;
			int dh = 0;
			if (!del.mediaBlobPath.empty() && del.mediaType == "photo") {
				const QSize imgSize = QImageReader(
					QString::fromStdString(del.mediaBlobPath)).size();
				if (imgSize.isValid()) {
					dw = imgSize.width();
					dh = imgSize.height();
				}
			}
			dObj[u"mediaWidth"_q] = dw;
			dObj[u"mediaHeight"_q] = dh;
			dObj[u"mediaLabel"_q] = QString::fromStdString(del.mediaLabel);
			dObj[u"localFilePath"_q] = QString::fromStdString(del.mediaBlobPath);
			dObj[u"isDeletedLocally"_q] = true;
			dObj[u"deletedAt"_q] = static_cast<qint64>(del.deletedAt);
			const auto dEcIt = delEditMap.find(del.msgId);
			dObj[u"editHistoryCount"_q] = (dEcIt != delEditMap.end())
				? dEcIt->second
				: 0;
			merged.push_back(MergedMsg{ del.msgId, std::move(dObj) });
		}
		std::stable_sort(
			merged.begin(),
			merged.end(),
			[](const MergedMsg &a, const MergedMsg &b) {
				return a.sortId < b.sortId;
			});
	}

	QJsonArray messagesArray;
	for (auto &entry : merged) {
		messagesArray.append(std::move(entry.obj));
	}

	payload[u"messages"_q] = messagesArray;
	PostJsonEvent("history_slice", ToUtf8Json(payload));
	if (_pendingJumpNotifyId > 0
			&& _activePeerId
			&& liveIds.contains(static_cast<int64_t>(_pendingJumpNotifyId.bare))) {
		const auto notifyId = _pendingJumpNotifyId;
		_pendingJumpNotifyId = 0;
		QJsonObject jObj;
		jObj[u"peerId"_q] = QString::number(_activePeerId.value);
		jObj[u"msgId"_q] = QString::number(notifyId.bare);
		PostJsonEvent("jump_ready", ToUtf8Json(jObj));
	}
}

void CoreBridgeController::SendMediaAdvanced(
		uint64_t peerIdRaw,
		const std::string &pathsCsv,
		const std::string &caption,
		bool asDocument,
		bool spoiler,
		int32_t ttlSeconds,
		bool hdPhoto,
		bool silent,
		int32_t scheduleDate,
		int64_t replyToMsgId,
		int64_t topicRootId) {
	if (!_session || peerIdRaw == 0 || pathsCsv.empty()) {
		return;
	}
	QStringList paths;
	const auto rawQ = QString::fromStdString(pathsCsv).trimmed();
	if (rawQ.startsWith(QLatin1Char('['))) {
		const auto doc = QJsonDocument::fromJson(rawQ.toUtf8());
		if (doc.isArray()) {
			for (const auto &v : doc.array()) {
				const auto p = v.toString().trimmed();
				if (!p.isEmpty() && QFileInfo::exists(p)) {
					paths.append(p);
					if (paths.size() >= 10) {
						break;
					}
				}
			}
		}
	} else {
		for (const auto &part : rawQ.split(QLatin1Char(','), Qt::SkipEmptyParts)) {
			const auto p = part.trimmed();
			if (!p.isEmpty() && QFileInfo::exists(p)) {
				paths.append(p);
				if (paths.size() >= 10) {
					break;
				}
			}
		}
	}
	if (paths.isEmpty()) {
		return;
	}
	auto list = Storage::PrepareMediaList(
		paths,
		320,
		_session->premium());
	if (list.files.empty()) {
		return;
	}
	const auto captionQ = QString::fromStdString(caption);
	if (!captionQ.trimmed().isEmpty()) {
		list.files.front().caption = TextWithTags{ captionQ, {} };
	}
	for (auto &file : list.files) {
		file.spoiler = spoiler;
		if (ttlSeconds > 0 && scheduleDate <= 0) {
			file.ttlSeconds = ttlSeconds;
		}
		file.sendLargePhotos = hdPhoto;
	}
	const auto peerId = PeerId(peerIdRaw);
	const auto history = _session->data().history(peerId);
	Api::SendAction action(history);
	action.options.silent = silent;
	if (scheduleDate > 0) {
		action.options.scheduled = TimeId(scheduleDate);
	}
	const auto effectiveTopic = (topicRootId != 0)
		? MsgId(topicRootId)
		: ((peerId == _activePeerId) ? _activeTopicRootId : MsgId(0));
	if (replyToMsgId > 0 || effectiveTopic != 0) {
		action.replyTo = FullReplyTo{
			.messageId = FullMsgId(
				peerId,
				(replyToMsgId > 0) ? MsgId(replyToMsgId) : effectiveTopic),
			.topicRootId = effectiveTopic,
		};
	}
	const auto album = (list.files.size() > 1)
		? std::make_shared<SendingAlbum>()
		: nullptr;
	_session->api().sendFiles(
		std::move(list),
		asDocument ? SendMediaType::File : SendMediaType::Photo,
		album,
		std::move(action));
}

void CoreBridgeController::SendMessageEx(
		uint64_t peerIdRaw,
		const std::string &text,
		int64_t replyToMsgId,
		int64_t topicRootId,
		const std::string &quoteText,
		int32_t quoteOffset,
		bool silent,
		int32_t scheduleDate,
		bool disableWebPreview,
		bool invertMedia) {
	if (!_session || peerIdRaw == 0) {
		return;
	}
	const auto textQ = QString::fromStdString(text);
	if (textQ.trimmed().isEmpty()) {
		return;
	}
	const auto peerId = PeerId(peerIdRaw);
	const auto history = _session->data().history(peerId);
	Api::SendAction action(history);
	action.clearDraft = (scheduleDate <= 0);
	action.options.silent = silent;
	if (scheduleDate > 0) {
		action.options.scheduled = TimeId(scheduleDate);
	}
	action.options.invertCaption = invertMedia;
	const auto effectiveTopic = (topicRootId != 0)
		? MsgId(topicRootId)
		: ((peerId == _activePeerId) ? _activeTopicRootId : MsgId(0));
	const auto quoteQ = QString::fromStdString(quoteText);
	if (replyToMsgId > 0 || effectiveTopic != 0 || !quoteQ.isEmpty()) {
		action.replyTo = FullReplyTo{
			.messageId = FullMsgId(
				peerId,
				(replyToMsgId > 0) ? MsgId(replyToMsgId) : effectiveTopic),
			.quote = TextWithEntities{ quoteQ, {} },
			.topicRootId = effectiveTopic,
			.quoteOffset = std::max<int>(0, quoteOffset),
		};
	}
	Api::MessageToSend message(action);
	message.textWithTags = TextWithTags{ textQ, {} };
	message.webPage.removed = disableWebPreview;
	message.webPage.invert = invertMedia;
	if (scheduleDate <= 0 && quoteQ.isEmpty() && Api::SendDice(message)) {
		return;
	}
	_session->api().sendMessage(std::move(message));
}

void CoreBridgeController::ToggleTodoItem(
		uint64_t peerIdRaw,
		int64_t msgId,
		int32_t todoId,
		bool completed) {
	if (!_session || peerIdRaw == 0 || msgId == 0 || todoId <= 0) {
		return;
	}
	const auto fullId = FullMsgId(PeerId(peerIdRaw), MsgId(msgId));
	_session->api().todoLists().toggleCompletion(fullId, todoId, completed);
}

void CoreBridgeController::LoadPollVoters(
		uint64_t peerIdRaw,
		int64_t msgId,
		const std::string &optionHex) {
	if (!_session || peerIdRaw == 0 || msgId == 0) {
		return;
	}
	const auto fullId = FullMsgId(PeerId(peerIdRaw), MsgId(msgId));
	auto *item = _session->data().message(fullId);
	if (!item || !item->isRegular() || !HasValidPeerInput(item->history()->peer)) {
		return;
	}
	const auto optionBytes = QByteArray::fromHex(
		QByteArray::fromStdString(optionHex));
	if (!optionHex.empty() && optionBytes.isEmpty()) {
		QJsonObject out;
		out[u"peerId"_q] = QString::number(static_cast<qulonglong>(peerIdRaw));
		out[u"msgId"_q] = QString::number(msgId);
		out[u"optionHex"_q] = QString::fromStdString(optionHex);
		out[u"count"_q] = 0;
		out[u"voters"_q] = QJsonArray();
		out[u"error"_q] = u"INVALID_OPTION"_q;
		PostJsonEvent("poll_voters", ToUtf8Json(out));
		return;
	}
	using Flag = MTPmessages_GetPollVotes::Flag;
	const auto flags = optionBytes.isEmpty()
		? Flag(0)
		: Flag::f_option;
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	_session->api().request(MTPmessages_GetPollVotes(
		MTP_flags(flags),
		item->history()->peer->input(),
		MTP_int(item->id),
		MTP_bytes(optionBytes),
		MTP_string(),
		MTP_int(50)
	)).done([this, alive, capturedSession, peerIdRaw, msgId, optionHex](
			const MTPmessages_VotesList &result) {
		if (!*alive || _session != capturedSession || !_session) {
			return;
		}
		QJsonArray votersArr;
		int count = 0;
		result.match([&](const MTPDmessages_votesList &data) {
			count = data.vcount().v;
			auto &owner = _session->data();
			owner.processUsers(data.vusers());
			owner.processChats(data.vchats());
			for (const auto &vote : data.vvotes().v) {
				vote.match([&](const auto &v) {
					const auto peer = owner.peer(peerFromMTP(v.vpeer()));
					QJsonObject vo;
					vo[u"peerId"_q] = QString::number(peer->id.value);
					vo[u"name"_q] = peer->name();
					vo[u"username"_q] = peer->username();
					vo[u"colorIndex"_q] = static_cast<int>(peer->colorIndex());
					vo[u"initials"_q] = PeerInitials(peer->name());
					vo[u"hasAvatar"_q] = peer->hasUserpic();
					vo[u"date"_q] = static_cast<qint64>(v.vdate().v);
					votersArr.append(vo);
				});
			}
		});
		QJsonObject out;
		out[u"peerId"_q] = QString::number(static_cast<qulonglong>(peerIdRaw));
		out[u"msgId"_q] = QString::number(msgId);
		out[u"optionHex"_q] = QString::fromStdString(optionHex);
		out[u"count"_q] = count;
		out[u"voters"_q] = votersArr;
		PostJsonEvent("poll_voters", ToUtf8Json(out));
	}).fail([alive, peerIdRaw, msgId, optionHex](const MTP::Error &error) {
		if (!*alive) {
			return;
		}
		QJsonObject out;
		out[u"peerId"_q] = QString::number(static_cast<qulonglong>(peerIdRaw));
		out[u"msgId"_q] = QString::number(msgId);
		out[u"optionHex"_q] = QString::fromStdString(optionHex);
		out[u"count"_q] = 0;
		out[u"voters"_q] = QJsonArray();
		out[u"error"_q] = error.type();
		PostJsonEvent("poll_voters", ToUtf8Json(out));
	}).send();
}

void CoreBridgeController::UnlockPaidMedia(
		uint64_t peerIdRaw,
		int64_t msgId) {
	if (!_session || peerIdRaw == 0 || msgId == 0) {
		return;
	}
	const auto fullId = FullMsgId(PeerId(peerIdRaw), MsgId(msgId));
	auto *item = _session->data().message(fullId);
	if (!item || !HasValidPeerInput(item->history()->peer)) {
		return;
	}
	const auto invoice = MTP_inputInvoiceMessage(
		item->history()->peer->input(),
		MTP_int(item->id.bare));
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	const auto emitDone = [peerIdRaw, msgId](
			bool ok,
			const QString &err = QString()) {
		QJsonObject out;
		out[u"ok"_q] = ok;
		out[u"peerId"_q] = QString::number(static_cast<qulonglong>(peerIdRaw));
		out[u"msgId"_q] = QString::number(msgId);
		if (!err.isEmpty()) {
			out[u"error"_q] = err;
		}
		PostJsonEvent("paid_media_unlocked", ToUtf8Json(out));
	};
	_session->api().request(MTPpayments_GetPaymentForm(
		MTP_flags(0),
		invoice,
		MTPDataJSON()
	)).done([this, alive, capturedSession, invoice, emitDone](
			const MTPpayments_PaymentForm &result) {
		if (!*alive || _session != capturedSession || !_session) {
			return;
		}
		int64 formId = 0;
		bool hasForm = false;
		result.match([&](const MTPDpayments_paymentFormStars &data) {
			formId = data.vform_id().v;
			hasForm = true;
		}, [&](const MTPDpayments_paymentFormStarGift &data) {
			formId = data.vform_id().v;
			hasForm = true;
		}, [](const MTPDpayments_paymentForm &) {});
		if (!hasForm) {
			emitDone(false, u"UNEXPECTED_PAYMENT_FORM"_q);
			return;
		}
		capturedSession->api().request(MTPpayments_SendStarsForm(
			MTP_long(formId),
			invoice
		)).done([this, alive, capturedSession, emitDone](
				const MTPpayments_PaymentResult &payResult) {
			if (!*alive || _session != capturedSession || !_session) {
				return;
			}
			payResult.match([&](const MTPDpayments_paymentResult &data) {
				capturedSession->api().applyUpdates(data.vupdates());
				capturedSession->credits().load(true);
				ScheduleHistoryEmit();
				emitDone(true);
			}, [&](const MTPDpayments_paymentVerificationNeeded &) {
				emitDone(false, u"VERIFICATION_NEEDED"_q);
			});
		}).fail([alive, emitDone](const MTP::Error &error) {
			if (!*alive) {
				return;
			}
			emitDone(false, error.type());
		}).send();
	}).fail([alive, emitDone](const MTP::Error &error) {
		if (!*alive) {
			return;
		}
		emitDone(false, error.type());
	}).send();
}

} // namespace FlutterBridge::detail
