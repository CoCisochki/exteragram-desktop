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

void CoreBridgeController::MessageExtraAction(const std::string &jsonUtf8) {
	if (!_session) {
		return;
	}
	const auto doc = QJsonDocument::fromJson(
		QByteArray::fromStdString(jsonUtf8));
	if (!doc.isObject()) {
		return;
	}
	const auto obj = doc.object();
	const auto action = obj.value(u"action"_q).toString();
	if (action == u"webapp_control"_q) {
		FlutterBridge::HostWebViewControl(jsonUtf8);
		return;
	}
	if (action.startsWith(u"secret_"_q)) {
		FlutterBridge::SecretChats::HandleAction(_session, obj);
		return;
	}
	const ExtraActionContext ctx{
		.session = &_session,
		.capturedSession = _session,
		.alive = _aliveToken,
		.activePeerId = &_activePeerId,
		.activeTopicRootId = &_activeTopicRootId,
		.profilePeerId = &_profilePeerId,
		.profileTopicRootId = &_profileTopicRootId,
		.avatarViews = &_avatarViews,
		.pendingAvatars = &_pendingAvatars,
		.micTestDeviceId = &_micTestDeviceId,
		.micTestTester = &_micTestTester,
		.micTestTimer = &_micTestTimer,
	};
	if (HandleExtraChatAction(*this, obj, action, ctx)) {
		return;
	}
	if (HandleExtraProfileStatusAction(*this, obj, action, ctx)) {
		return;
	}
	if (HandleExtraMiscAction(*this, obj, action, ctx)) {
		return;
	}
	if (HandleExtraOpenTelegramUrl(*this, obj, action, ctx)) {
		return;
	}
}

} // namespace FlutterBridge::detail

namespace FlutterBridge {

using detail::TryController;

void DispatchOpenChat(int64_t peerIdRaw) {
	DispatchOnQtMain([peerIdRaw] {
		if (auto *c = TryController()) {
			c->OpenChat(peerIdRaw);
		}
	});
}

void DispatchOpenForumTopic(int64_t peerIdRaw, int64_t topicRootId) {
	DispatchOnQtMain([peerIdRaw, topicRootId] {
		if (auto *c = TryController()) {
			c->OpenForumTopic(peerIdRaw, topicRootId);
		}
	});
}

void DispatchLoadOlderMessages(int64_t peerIdRaw) {
	DispatchOnQtMain([peerIdRaw] {
		if (auto *c = TryController()) {
			c->LoadOlderMessages(peerIdRaw);
		}
	});
}

void DispatchSendText(
		int64_t peerIdRaw,
		std::string textUtf8,
		int64_t replyToMsgId) {
	DispatchOnQtMain([peerIdRaw, textUtf8 = std::move(textUtf8), replyToMsgId] {
		if (auto *c = TryController()) {
			c->SendText(peerIdRaw, textUtf8, replyToMsgId);
		}
	});
}

void DispatchSendTextWithEntities(
		int64_t peerIdRaw,
		std::string textUtf8,
		std::string entitiesJsonUtf8,
		int64_t replyToMsgId) {
	DispatchOnQtMain([peerIdRaw,
			textUtf8 = std::move(textUtf8),
			entitiesJsonUtf8 = std::move(entitiesJsonUtf8),
			replyToMsgId] {
		if (auto *c = TryController()) {
			c->SendTextWithEntities(
				peerIdRaw,
				textUtf8,
				entitiesJsonUtf8,
				replyToMsgId);
		}
	});
}

void DispatchDeleteMessage(int64_t peerIdRaw, int64_t msgId, bool revoke) {
	DispatchOnQtMain([peerIdRaw, msgId, revoke] {
		if (auto *c = TryController()) {
			c->DeleteMessage(peerIdRaw, msgId, revoke);
		}
	});
}

void DispatchEditMessage(int64_t peerIdRaw, int64_t msgId, std::string textUtf8) {
	DispatchOnQtMain([peerIdRaw, msgId, textUtf8 = std::move(textUtf8)] {
		if (auto *c = TryController()) {
			c->EditMessage(peerIdRaw, msgId, textUtf8);
		}
	});
}

void DispatchForwardMessage(
		int64_t fromPeerIdRaw,
		int64_t msgId,
		int64_t toPeerIdRaw) {
	DispatchOnQtMain([fromPeerIdRaw, msgId, toPeerIdRaw] {
		if (auto *c = TryController()) {
			c->ForwardMessage(fromPeerIdRaw, msgId, toPeerIdRaw);
		}
	});
}

void DispatchPinMessage(
		int64_t peerIdRaw,
		int64_t msgId,
		bool unpin,
		bool silent) {
	DispatchOnQtMain([peerIdRaw, msgId, unpin, silent] {
		if (auto *c = TryController()) {
			c->PinMessage(peerIdRaw, msgId, unpin, silent);
		}
	});
}

void DispatchToggleReaction(
		int64_t peerIdRaw,
		int64_t msgId,
		std::string emojiUtf8) {
	DispatchOnQtMain([peerIdRaw, msgId, emojiUtf8 = std::move(emojiUtf8)] {
		if (auto *c = TryController()) {
			c->ToggleReaction(peerIdRaw, msgId, emojiUtf8);
		}
	});
}

void DispatchSearchChatMessages(
		int64_t peerIdRaw,
		std::string queryUtf8,
		int64_t offsetId) {
	DispatchOnQtMain([peerIdRaw, queryUtf8 = std::move(queryUtf8), offsetId] {
		if (auto *c = TryController()) {
			c->SearchChatMessages(peerIdRaw, queryUtf8, offsetId);
		}
	});
}

void DispatchSendTyping(int64_t peerIdRaw) {
	DispatchOnQtMain([peerIdRaw] {
		if (auto *c = TryController()) {
			c->SendTyping(peerIdRaw);
		}
	});
}

void DispatchNotifyUserActivity() {
	DispatchOnQtMain([] {
		if (auto *c = TryController()) {
			c->NotifyUserActivity();
		}
	});
}

void DispatchTranslateMessage(
		int64_t peerIdRaw,
		int64_t msgId,
		std::string toLangUtf8) {
	DispatchOnQtMain([peerIdRaw, msgId, toLangUtf8 = std::move(toLangUtf8)] {
		if (auto *c = TryController()) {
			c->TranslateMessage(peerIdRaw, msgId, toLangUtf8);
		}
	});
}

void DispatchJumpToMessage(int64_t peerIdRaw, int64_t msgId) {
	DispatchOnQtMain([peerIdRaw, msgId] {
		if (auto *c = TryController()) {
			c->JumpToMessage(peerIdRaw, msgId);
		}
	});
}

void DispatchLoadNewerMessages(int64_t peerIdRaw) {
	DispatchOnQtMain([peerIdRaw] {
		if (auto *c = TryController()) {
			c->LoadNewerMessages(peerIdRaw);
		}
	});
}

void DispatchLoadPinnedMessages(int64_t peerIdRaw) {
	DispatchOnQtMain([peerIdRaw] {
		if (auto *c = TryController()) {
			const auto effectiveTopic =
				(c->activePeerIdRaw() == static_cast<uint64_t>(peerIdRaw))
					? c->activeTopicRootIdRaw()
					: int64_t(0);
			c->LoadPinnedMessages(peerIdRaw, effectiveTopic);
		}
	});
}

void DispatchPressCallbackButton(
		int64_t peerIdRaw,
		int64_t msgId,
		std::string dataB64Utf8) {
	DispatchOnQtMain([peerIdRaw, msgId, dataB64Utf8 = std::move(dataB64Utf8)] {
		if (auto *c = TryController()) {
			c->PressCallbackButton(peerIdRaw, msgId, dataB64Utf8);
		}
	});
}

void DispatchOpenDiscussion(int64_t channelPeerIdRaw, int64_t postMsgId) {
	DispatchOnQtMain([channelPeerIdRaw, postMsgId] {
		if (auto *c = TryController()) {
			c->OpenDiscussion(channelPeerIdRaw, postMsgId);
		}
	});
}

void DispatchLoadAvailableReactions(uint64_t peerIdRaw) {
	DispatchOnQtMain([peerIdRaw] {
		if (auto *c = TryController()) {
			c->LoadAvailableReactions(peerIdRaw);
		}
	});
}

void DispatchPortRegistered() {
	DispatchOnQtMain([] {
		if (Core::IsAppLaunched()) {
			Core::App().checkStartUrls();
		}
	});
}

void DispatchMarkFolderRead(int32_t folderKind, int32_t filterId) {
	DispatchOnQtMain([folderKind, filterId] {
		if (auto *c = TryController()) {
			c->MarkFolderRead(folderKind, filterId);
		}
	});
}

void DispatchForwardMessagesBatch(
		uint64_t fromPeerIdRaw,
		std::string msgIdsCsvUtf8,
		uint64_t toPeerIdRaw,
		bool hideSender,
		std::string commentUtf8,
		int64_t topicRootId) {
	DispatchOnQtMain([fromPeerIdRaw,
			msgIdsCsvUtf8 = std::move(msgIdsCsvUtf8),
			toPeerIdRaw,
			hideSender,
			commentUtf8 = std::move(commentUtf8),
			topicRootId] {
		if (auto *c = TryController()) {
			c->ForwardMessagesBatch(
				fromPeerIdRaw,
				msgIdsCsvUtf8,
				toPeerIdRaw,
				hideSender,
				commentUtf8,
				topicRootId);
		}
	});
}

void DispatchSendMediaAdvanced(
		uint64_t peerIdRaw,
		std::string pathsCsvUtf8,
		std::string captionUtf8,
		bool asDocument,
		bool spoiler,
		int32_t ttlSeconds,
		bool hdPhoto,
		bool silent,
		int32_t scheduleDate,
		int64_t replyToMsgId,
		int64_t topicRootId) {
	DispatchOnQtMain([peerIdRaw,
			pathsCsvUtf8 = std::move(pathsCsvUtf8),
			captionUtf8 = std::move(captionUtf8),
			asDocument,
			spoiler,
			ttlSeconds,
			hdPhoto,
			silent,
			scheduleDate,
			replyToMsgId,
			topicRootId] {
		if (auto *c = TryController()) {
			c->SendMediaAdvanced(
				peerIdRaw,
				pathsCsvUtf8,
				captionUtf8,
				asDocument,
				spoiler,
				ttlSeconds,
				hdPhoto,
				silent,
				scheduleDate,
				replyToMsgId,
				topicRootId);
		}
	});
}

void DispatchSendMessageEx(
		uint64_t peerIdRaw,
		std::string textUtf8,
		int64_t replyToMsgId,
		int64_t topicRootId,
		std::string quoteTextUtf8,
		int32_t quoteOffset,
		bool silent,
		int32_t scheduleDate,
		bool disableWebPreview,
		bool invertMedia) {
	DispatchOnQtMain([peerIdRaw,
			textUtf8 = std::move(textUtf8),
			replyToMsgId,
			topicRootId,
			quoteTextUtf8 = std::move(quoteTextUtf8),
			quoteOffset,
			silent,
			scheduleDate,
			disableWebPreview,
			invertMedia] {
		if (auto *c = TryController()) {
			c->SendMessageEx(
				peerIdRaw,
				textUtf8,
				replyToMsgId,
				topicRootId,
				quoteTextUtf8,
				quoteOffset,
				silent,
				scheduleDate,
				disableWebPreview,
				invertMedia);
		}
	});
}

void DispatchToggleTodoItem(
		uint64_t peerIdRaw,
		int64_t msgId,
		int32_t todoId,
		bool completed) {
	DispatchOnQtMain([peerIdRaw, msgId, todoId, completed] {
		if (auto *c = TryController()) {
			c->ToggleTodoItem(peerIdRaw, msgId, todoId, completed);
		}
	});
}

void DispatchLoadPollVoters(
		uint64_t peerIdRaw,
		int64_t msgId,
		std::string optionHexUtf8) {
	DispatchOnQtMain([peerIdRaw, msgId, optionHexUtf8 = std::move(optionHexUtf8)] {
		if (auto *c = TryController()) {
			c->LoadPollVoters(peerIdRaw, msgId, optionHexUtf8);
		}
	});
}

void DispatchUnlockPaidMedia(uint64_t peerIdRaw, int64_t msgId) {
	DispatchOnQtMain([peerIdRaw, msgId] {
		if (auto *c = TryController()) {
			c->UnlockPaidMedia(peerIdRaw, msgId);
		}
	});
}

void DispatchSearchChatMessagesEx(
		uint64_t peerIdRaw,
		std::string queryUtf8,
		uint64_t fromPeerIdRaw,
		int32_t minDate,
		int32_t maxDate) {
	DispatchOnQtMain([peerIdRaw,
			queryUtf8 = std::move(queryUtf8),
			fromPeerIdRaw,
			minDate,
			maxDate] {
		if (auto *c = TryController()) {
			c->SearchChatMessagesEx(
				peerIdRaw,
				queryUtf8,
				fromPeerIdRaw,
				minDate,
				maxDate);
		}
	});
}

void DispatchTranslateChat(
		uint64_t peerIdRaw,
		std::string toLangUtf8,
		bool enabled) {
	DispatchOnQtMain([peerIdRaw, toLangUtf8 = std::move(toLangUtf8), enabled] {
		if (auto *c = TryController()) {
			c->TranslateChat(peerIdRaw, toLangUtf8, enabled);
		}
	});
}

void DispatchLoadPremiumGiftOptions(int64_t peerIdRaw) {
	DispatchOnQtMain([peerIdRaw] {
		if (auto *c = TryController()) {
			c->LoadPremiumGiftOptions(peerIdRaw);
		}
	});
}

void DispatchGiftPremiumStars(
		int64_t userIdRaw,
		int32_t months,
		std::string messageUtf8) {
	DispatchOnQtMain([userIdRaw, months, messageUtf8 = std::move(messageUtf8)] {
		if (auto *c = TryController()) {
			c->GiftPremiumStars(userIdRaw, months, messageUtf8);
		}
	});
}

void DispatchGiftCodeAction(std::string slugUtf8, bool apply) {
	DispatchOnQtMain([slugUtf8 = std::move(slugUtf8), apply] {
		if (auto *c = TryController()) {
			c->GiftCodeAction(slugUtf8, apply);
		}
	});
}

void DispatchLoadGiveawayInfo(int64_t peerIdRaw, int64_t msgId) {
	DispatchOnQtMain([peerIdRaw, msgId] {
		if (auto *c = TryController()) {
			c->LoadGiveawayInfo(peerIdRaw, msgId);
		}
	});
}

void DispatchLoadStarsOptions(int64_t userIdRaw) {
	DispatchOnQtMain([userIdRaw] {
		if (auto *c = TryController()) {
			c->LoadStarsOptions(userIdRaw);
		}
	});
}

void DispatchLoadStarsRevenue(int64_t peerIdRaw, bool isTon) {
	DispatchOnQtMain([peerIdRaw, isTon] {
		if (auto *c = TryController()) {
			c->LoadStarsRevenue(peerIdRaw, isTon);
		}
	});
}

void DispatchWithdrawStarsRevenue(
		int64_t peerIdRaw,
		bool isTon,
		int64_t amount,
		std::string cloudPasswordUtf8) {
	DispatchOnQtMain([peerIdRaw,
			isTon,
			amount,
			cloudPasswordUtf8 = std::move(cloudPasswordUtf8)] {
		if (auto *c = TryController()) {
			c->WithdrawStarsRevenue(
				peerIdRaw,
				isTon,
				amount,
				cloudPasswordUtf8);
		}
	});
}

void DispatchStarsSubscriptionsAction(std::string jsonUtf8) {
	DispatchOnQtMain([jsonUtf8 = std::move(jsonUtf8)] {
		if (auto *c = TryController()) {
			c->StarsSubscriptionsAction(jsonUtf8);
		}
	});
}

void DispatchPaymentAction(std::string jsonUtf8) {
	DispatchOnQtMain([jsonUtf8 = std::move(jsonUtf8)] {
		if (auto *c = TryController()) {
			c->PaymentAction(jsonUtf8);
		}
	});
}

void DispatchPaidReactionAction(std::string jsonUtf8) {
	DispatchOnQtMain([jsonUtf8 = std::move(jsonUtf8)] {
		if (auto *c = TryController()) {
			c->PaidReactionAction(jsonUtf8);
		}
	});
}

void DispatchLoadMessageReactionsList(
		uint64_t peerIdRaw,
		int64_t msgId,
		std::string reactionEmojiUtf8,
		uint64_t reactionDocId,
		std::string offsetUtf8) {
	DispatchOnQtMain([peerIdRaw,
			msgId,
			reactionEmojiUtf8 = std::move(reactionEmojiUtf8),
			reactionDocId,
			offsetUtf8 = std::move(offsetUtf8)] {
		if (auto *c = TryController()) {
			c->LoadMessageReactionsList(
				peerIdRaw,
				msgId,
				reactionEmojiUtf8,
				reactionDocId,
				offsetUtf8);
		}
	});
}

void DispatchLoadAvailableEffects() {
	DispatchOnQtMain([] {
		if (auto *c = TryController()) {
			c->LoadAvailableEffects();
		}
	});
}

void DispatchSendMessageWithEffect(
		uint64_t peerIdRaw,
		std::string textUtf8,
		int64_t replyToMsgId,
		uint64_t effectId) {
	DispatchOnQtMain([peerIdRaw,
			textUtf8 = std::move(textUtf8),
			replyToMsgId,
			effectId] {
		if (auto *c = TryController()) {
			c->SendMessageWithEffect(
				peerIdRaw,
				textUtf8,
				replyToMsgId,
				effectId);
		}
	});
}

void DispatchLoadSavedReactionTags(uint64_t sublistPeerIdRaw) {
	DispatchOnQtMain([sublistPeerIdRaw] {
		if (auto *c = TryController()) {
			c->LoadSavedReactionTags(sublistPeerIdRaw);
		}
	});
}

void DispatchSearchSavedByTag(
		uint64_t sublistPeerIdRaw,
		std::string reactionEmojiUtf8,
		uint64_t reactionDocId,
		int64_t offsetId,
		int32_t limit) {
	DispatchOnQtMain([sublistPeerIdRaw,
			reactionEmojiUtf8 = std::move(reactionEmojiUtf8),
			reactionDocId,
			offsetId,
			limit] {
		if (auto *c = TryController()) {
			c->SearchSavedByTag(
				sublistPeerIdRaw,
				reactionEmojiUtf8,
				reactionDocId,
				offsetId,
				limit);
		}
	});
}

void DispatchMessageExtraAction(std::string jsonUtf8) {
	DispatchOnQtMain([jsonUtf8 = std::move(jsonUtf8)] {
		if (auto *c = TryController()) {
			c->MessageExtraAction(jsonUtf8);
		}
	});
}

void DispatchOpenTelegramUrl(std::string urlUtf8) {
	QJsonObject payload;
	payload[u"action"_q] = u"open_telegram_url"_q;
	payload[u"url"_q] = QString::fromStdString(urlUtf8);
	DispatchMessageExtraAction(
		QJsonDocument(payload).toJson(QJsonDocument::Compact).toStdString());
}

} // namespace FlutterBridge
