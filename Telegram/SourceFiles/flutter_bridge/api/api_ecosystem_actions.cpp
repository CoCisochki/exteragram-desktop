#include "flutter_bridge/flutter_bridge_api.h"

#include "flutter_bridge/flutter_bridge_internal.h"

#include <atomic>
#include <cstring>
#include <utility>

#include <dart_api_dl.h>

extern "C" {

void tg_bridge_query_inline_bot(
		uint64_t peer_id,
		const char *bot_username,
		const char *query,
		const char *offset) {
	FlutterBridge::DispatchQueryInlineBot(
		peer_id,
		std::string(bot_username ? bot_username : ""),
		std::string(query ? query : ""),
		std::string(offset ? offset : ""));
}

void tg_bridge_send_inline_result(
		uint64_t peer_id,
		uint64_t bot_id,
		uint64_t query_id,
		const char *result_id,
		int64_t reply_to_msg_id,
		int64_t topic_root_id) {
	FlutterBridge::DispatchSendInlineResult(
		peer_id,
		bot_id,
		query_id,
		std::string(result_id ? result_id : ""),
		reply_to_msg_id,
		topic_root_id);
}

void tg_bridge_search_chat_messages_ex(
		uint64_t peer_id,
		const char *query,
		uint64_t from_peer_id,
		int32_t min_date,
		int32_t max_date) {
	FlutterBridge::DispatchSearchChatMessagesEx(
		peer_id,
		std::string(query ? query : ""),
		from_peer_id,
		min_date,
		max_date);
}

void tg_bridge_translate_chat(
		uint64_t peer_id,
		const char *to_lang,
		bool enabled) {
	FlutterBridge::DispatchTranslateChat(
		peer_id,
		std::string(to_lang ? to_lang : ""),
		enabled);
}

void tg_bridge_pin_dialog_in_folder(
		uint64_t peer_id,
		int32_t filter_id,
		bool pinned) {
	FlutterBridge::DispatchPinDialogInFolder(peer_id, filter_id, pinned);
}

void tg_bridge_reorder_folders(const char *ids_csv) {
	FlutterBridge::DispatchReorderFolders(
		std::string(ids_csv ? ids_csv : ""));
}

void tg_bridge_export_folder_link(int32_t filter_id, const char *title) {
	FlutterBridge::DispatchExportFolderLink(
		filter_id,
		std::string(title ? title : ""));
}

void tg_bridge_check_folder_link(const char *slug) {
	FlutterBridge::DispatchCheckFolderLink(std::string(slug ? slug : ""));
}

void tg_bridge_join_folder_link(const char *slug) {
	FlutterBridge::DispatchJoinFolderLink(std::string(slug ? slug : ""));
}

void tg_bridge_load_saved_sublists(void) {
	FlutterBridge::DispatchLoadSavedSublists();
}

void tg_bridge_set_archive_and_mute(bool enabled) {
	FlutterBridge::DispatchSetArchiveAndMute(enabled);
}

void tg_bridge_load_screen_sources(void) {
	FlutterBridge::DispatchLoadScreenSources();
}

void tg_bridge_call_toggle_screen_share(
		int32_t enabled,
		const char *source_id) {
	FlutterBridge::DispatchCallToggleScreenShare(
		enabled != 0,
		std::string(source_id ? source_id : ""));
}

void tg_bridge_load_call_history(int32_t offset_id, int32_t limit) {
	FlutterBridge::DispatchLoadCallHistory(offset_id, limit);
}

void tg_bridge_set_call_audio_prefs(
		int32_t noise_suppression,
		int32_t audio_ducking) {
	FlutterBridge::DispatchSetCallAudioPrefs(
		noise_suppression != 0,
		audio_ducking != 0);
}

void tg_bridge_story_video_control(
		int64_t peer_id,
		int32_t story_id,
		const char *action,
		int32_t arg_ms) {
	FlutterBridge::DispatchStoryVideoControl(
		peer_id,
		story_id,
		std::string(action ? action : ""),
		arg_ms);
}

void tg_bridge_load_story_archive(int64_t peer_id, int32_t album_id) {
	FlutterBridge::DispatchLoadStoryArchive(peer_id, album_id);
}

void tg_bridge_activate_story_stealth(void) {
	FlutterBridge::DispatchActivateStoryStealth();
}

void tg_bridge_load_story_views(
		int64_t peer_id,
		int32_t story_id,
		const char *offset) {
	FlutterBridge::DispatchLoadStoryViews(
		peer_id,
		story_id,
		std::string(offset ? offset : ""));
}

void tg_bridge_reply_story(
		int64_t peer_id,
		int32_t story_id,
		const char *text) {
	FlutterBridge::DispatchReplyStory(
		peer_id,
		story_id,
		std::string(text ? text : ""));
}

void tg_bridge_send_story(const char *json_utf8) {
	FlutterBridge::DispatchSendStory(std::string(json_utf8 ? json_utf8 : ""));
}

void tg_bridge_story_action(
		int64_t peer_id,
		int32_t story_id,
		const char *action) {
	FlutterBridge::DispatchStoryAction(
		peer_id,
		story_id,
		std::string(action ? action : ""));
}

void tg_bridge_load_admin_log(
		int64_t peer_id,
		const char *query,
		int32_t filter_mask,
		int64_t max_id) {
	FlutterBridge::DispatchLoadAdminLog(
		peer_id,
		std::string(query ? query : ""),
		filter_mask,
		max_id);
}

void tg_bridge_load_join_requests(
		int64_t peer_id,
		const char *link,
		const char *query) {
	FlutterBridge::DispatchLoadJoinRequests(
		peer_id,
		std::string(link ? link : ""),
		std::string(query ? query : ""));
}

void tg_bridge_process_join_request(
		int64_t peer_id,
		int64_t user_id,
		const char *link,
		int32_t approve,
		int32_t all) {
	FlutterBridge::DispatchProcessJoinRequest(
		peer_id,
		user_id,
		std::string(link ? link : ""),
		approve != 0,
		all != 0);
}

void tg_bridge_load_forum_default_icons(void) {
	FlutterBridge::DispatchLoadForumDefaultIcons();
}

void tg_bridge_load_similar_channels(int64_t peer_id) {
	FlutterBridge::DispatchLoadSimilarChannels(peer_id);
}

void tg_bridge_load_channel_stats(int64_t peer_id) {
	FlutterBridge::DispatchLoadChannelStats(peer_id);
}

void tg_bridge_send_webapp_data(
		int64_t bot_peer_id,
		const char *button_text,
		const char *data) {
	FlutterBridge::DispatchSendWebAppData(
		bot_peer_id,
		std::string(button_text ? button_text : ""),
		std::string(data ? data : ""));
}

void tg_bridge_open_webapp_invoice(const char *slug) {
	FlutterBridge::DispatchOpenWebAppInvoice(std::string(slug ? slug : ""));
}

void tg_bridge_wallet_action(const char *json_utf8) {
	FlutterBridge::DispatchWalletAction(
		std::string(json_utf8 ? json_utf8 : ""));
}

void tg_bridge_load_resale_star_gifts(
		uint64_t gift_id,
		const char *sort_mode,
		int32_t stars_only,
		int32_t ton_only,
		const char *offset) {
	FlutterBridge::DispatchLoadResaleStarGifts(
		gift_id,
		std::string(sort_mode ? sort_mode : ""),
		stars_only != 0,
		ton_only != 0,
		std::string(offset ? offset : ""));
}

void tg_bridge_buy_resale_star_gift(
		const char *slug,
		int64_t to_peer_id,
		int32_t pay_ton,
		const char *message,
		int32_t show_name) {
	FlutterBridge::DispatchBuyResaleStarGift(
		std::string(slug ? slug : ""),
		to_peer_id,
		pay_ton != 0,
		std::string(message ? message : ""),
		show_name != 0);
}

void tg_bridge_update_star_gift_price(
		const char *saved_id,
		int64_t amount,
		int32_t is_ton) {
	FlutterBridge::DispatchUpdateStarGiftPrice(
		std::string(saved_id ? saved_id : ""),
		amount,
		is_ton != 0);
}

void tg_bridge_load_star_gift_upgrade_preview(uint64_t gift_id) {
	FlutterBridge::DispatchLoadStarGiftUpgradePreview(gift_id);
}

void tg_bridge_upgrade_star_gift(
		const char *saved_id,
		int32_t keep_original_details,
		int32_t pay_stars) {
	FlutterBridge::DispatchUpgradeStarGift(
		std::string(saved_id ? saved_id : ""),
		keep_original_details != 0,
		pay_stars != 0);
}

void tg_bridge_transfer_star_gift(
		const char *saved_id,
		int64_t to_peer_id,
		int32_t pay_stars) {
	FlutterBridge::DispatchTransferStarGift(
		std::string(saved_id ? saved_id : ""),
		to_peer_id,
		pay_stars != 0);
}

void tg_bridge_star_gift_auction(const char *json_utf8) {
	FlutterBridge::DispatchStarGiftAuction(
		std::string(json_utf8 ? json_utf8 : ""));
}

void tg_bridge_star_gift_offer(const char *json_utf8) {
	FlutterBridge::DispatchStarGiftOffer(
		std::string(json_utf8 ? json_utf8 : ""));
}

void tg_bridge_star_gift_craft(const char *json_utf8) {
	FlutterBridge::DispatchStarGiftCraft(
		std::string(json_utf8 ? json_utf8 : ""));
}

void tg_bridge_star_gift_collections(const char *json_utf8) {
	FlutterBridge::DispatchStarGiftCollections(
		std::string(json_utf8 ? json_utf8 : ""));
}

void tg_bridge_wear_star_gift(uint64_t collectible_id, const char *mode) {
	FlutterBridge::DispatchWearStarGift(
		collectible_id,
		std::string(mode ? mode : ""));
}

void tg_bridge_load_premium_gift_options(int64_t peer_id) {
	FlutterBridge::DispatchLoadPremiumGiftOptions(peer_id);
}

void tg_bridge_gift_premium_stars(
		int64_t user_id,
		int32_t months,
		const char *message) {
	FlutterBridge::DispatchGiftPremiumStars(
		user_id,
		months,
		std::string(message ? message : ""));
}

void tg_bridge_gift_code_action(const char *slug, int32_t apply) {
	FlutterBridge::DispatchGiftCodeAction(
		std::string(slug ? slug : ""),
		apply != 0);
}

void tg_bridge_load_giveaway_info(int64_t peer_id, int64_t msg_id) {
	FlutterBridge::DispatchLoadGiveawayInfo(peer_id, msg_id);
}

void tg_bridge_load_stars_options(int64_t user_id) {
	FlutterBridge::DispatchLoadStarsOptions(user_id);
}

void tg_bridge_load_stars_revenue(int64_t peer_id, int32_t is_ton) {
	FlutterBridge::DispatchLoadStarsRevenue(peer_id, is_ton != 0);
}

void tg_bridge_withdraw_stars_revenue(
		int64_t peer_id,
		int32_t is_ton,
		int64_t amount,
		const char *cloud_password) {
	FlutterBridge::DispatchWithdrawStarsRevenue(
		peer_id,
		is_ton != 0,
		amount,
		std::string(cloud_password ? cloud_password : ""));
}

void tg_bridge_stars_subscriptions(const char *json_utf8) {
	FlutterBridge::DispatchStarsSubscriptionsAction(
		std::string(json_utf8 ? json_utf8 : ""));
}

void tg_bridge_payment_action(const char *json_utf8) {
	FlutterBridge::DispatchPaymentAction(
		std::string(json_utf8 ? json_utf8 : ""));
}

void tg_bridge_paid_reaction_action(const char *json_utf8) {
	FlutterBridge::DispatchPaidReactionAction(
		std::string(json_utf8 ? json_utf8 : ""));
}

void tg_bridge_load_instant_view(const char *url, int64_t hash) {
	FlutterBridge::DispatchLoadInstantView(
		std::string(url ? url : ""),
		hash);
}

void tg_bridge_export_action(const char *json_utf8) {
	FlutterBridge::DispatchExportAction(
		std::string(json_utf8 ? json_utf8 : ""));
}

void tg_bridge_paste_clipboard_rich(void) {
	FlutterBridge::DispatchPasteClipboardRich();
}

void tg_bridge_storage_action(const char *json_utf8) {
	FlutterBridge::DispatchStorageAction(
		std::string(json_utf8 ? json_utf8 : ""));
}

void tg_bridge_proxy_action(const char *json_utf8) {
	FlutterBridge::DispatchProxyAction(
		std::string(json_utf8 ? json_utf8 : ""));
}

void tg_bridge_set_auto_lock(int32_t seconds) {
	FlutterBridge::DispatchSetAutoLock(seconds);
}

void tg_bridge_cloud_password_extra(const char *json_utf8) {
	FlutterBridge::DispatchCloudPasswordExtra(
		std::string(json_utf8 ? json_utf8 : ""));
}

void tg_bridge_load_websites(void) {
	FlutterBridge::DispatchLoadWebsites();
}

void tg_bridge_terminate_website(uint64_t hash, int32_t block_bot) {
	FlutterBridge::DispatchTerminateWebsite(hash, block_bot != 0);
}

void tg_bridge_sensitive_content(int32_t action, int32_t enabled) {
	FlutterBridge::DispatchSensitiveContentAction(action, enabled != 0);
}

void tg_bridge_global_privacy_action(const char *json_utf8) {
	FlutterBridge::DispatchGlobalPrivacyAction(
		std::string(json_utf8 ? json_utf8 : ""));
}

void tg_bridge_passkeys_action(const char *json_utf8) {
	FlutterBridge::DispatchPasskeysAction(
		std::string(json_utf8 ? json_utf8 : ""));
}

void tg_bridge_business_action(const char *json_utf8) {
	FlutterBridge::DispatchBusinessAction(
		std::string(json_utf8 ? json_utf8 : ""));
}

void tg_bridge_spellcheck_action(const char *json_utf8) {
	FlutterBridge::DispatchSpellcheckAction(
		std::string(json_utf8 ? json_utf8 : ""));
}

void tg_bridge_hotkeys_action(const char *json_utf8) {
	FlutterBridge::DispatchHotkeysAction(
		std::string(json_utf8 ? json_utf8 : ""));
}

void tg_bridge_ayu_db_action(const char *json_utf8) {
	FlutterBridge::DispatchAyuDbAction(
		std::string(json_utf8 ? json_utf8 : ""));
}

void tg_bridge_set_download_boost(int32_t level) {
	FlutterBridge::DispatchSetDownloadBoost(level);
}

void tg_bridge_pick_save_path(
		int64_t request_id,
		const char *suggested_name) {
	FlutterBridge::DispatchPickSavePath(
		request_id,
		std::string(suggested_name ? suggested_name : ""));
}

void tg_bridge_save_media_to_path(
		int64_t peer_id,
		int64_t msg_id,
		const char *dest_path) {
	FlutterBridge::DispatchSaveMediaToPath(
		peer_id,
		msg_id,
		std::string(dest_path ? dest_path : ""));
}

void tg_bridge_read_text_file(int64_t request_id, const char *path) {
	FlutterBridge::DispatchReadTextFile(
		request_id,
		std::string(path ? path : ""));
}

void tg_bridge_write_text_file(
		int64_t request_id,
		const char *path,
		const char *content) {
	FlutterBridge::DispatchWriteTextFile(
		request_id,
		std::string(path ? path : ""),
		std::string(content ? content : ""));
}

void tg_bridge_load_message_reactions_list(
		uint64_t peer_id_raw,
		int64_t msg_id,
		const char *reaction_emoji_utf8,
		uint64_t reaction_doc_id,
		const char *offset_utf8) {
	FlutterBridge::DispatchLoadMessageReactionsList(
		peer_id_raw,
		msg_id,
		std::string(reaction_emoji_utf8 ? reaction_emoji_utf8 : ""),
		reaction_doc_id,
		std::string(offset_utf8 ? offset_utf8 : ""));
}

void tg_bridge_load_sticker_set_preview(
		uint64_t set_id,
		uint64_t access_hash,
		const char *short_name_utf8) {
	FlutterBridge::DispatchLoadStickerSetPreview(
		set_id,
		access_hash,
		std::string(short_name_utf8 ? short_name_utf8 : ""));
}

void tg_bridge_toggle_sticker_set_installed(
		uint64_t set_id,
		uint64_t access_hash,
		int32_t install) {
	FlutterBridge::DispatchToggleStickerSetInstalled(
		set_id,
		access_hash,
		install != 0);
}

void tg_bridge_search_sticker_sets(const char *query_utf8) {
	FlutterBridge::DispatchSearchStickerSets(
		std::string(query_utf8 ? query_utf8 : ""));
}

void tg_bridge_load_available_effects(void) {
	FlutterBridge::DispatchLoadAvailableEffects();
}

void tg_bridge_send_message_with_effect(
		uint64_t peer_id_raw,
		const char *text_utf8,
		int64_t reply_to_msg_id,
		uint64_t effect_id) {
	FlutterBridge::DispatchSendMessageWithEffect(
		peer_id_raw,
		std::string(text_utf8 ? text_utf8 : ""),
		reply_to_msg_id,
		effect_id);
}

void tg_bridge_load_saved_reaction_tags(uint64_t sublist_peer_id_raw) {
	FlutterBridge::DispatchLoadSavedReactionTags(sublist_peer_id_raw);
}

void tg_bridge_search_saved_by_tag(
		uint64_t sublist_peer_id_raw,
		const char *reaction_emoji_utf8,
		uint64_t reaction_doc_id,
		int64_t offset_id,
		int32_t limit) {
	FlutterBridge::DispatchSearchSavedByTag(
		sublist_peer_id_raw,
		std::string(reaction_emoji_utf8 ? reaction_emoji_utf8 : ""),
		reaction_doc_id,
		offset_id,
		limit);
}

void tg_bridge_toggle_faved_sticker(uint64_t doc_id, int32_t fave) {
	FlutterBridge::DispatchToggleFavedSticker(doc_id, fave != 0);
}

void tg_bridge_save_media_batch(
		uint64_t peer_id_raw,
		const char *msg_ids_csv,
		const char *dest_dir_utf8) {
	FlutterBridge::DispatchSaveMediaBatch(
		peer_id_raw,
		std::string(msg_ids_csv ? msg_ids_csv : ""),
		std::string(dest_dir_utf8 ? dest_dir_utf8 : ""));
}

void tg_bridge_account_profile_action(const char *json_utf8) {
	FlutterBridge::DispatchAccountProfileAction(
		std::string(json_utf8 ? json_utf8 : ""));
}

void tg_bridge_peer_notify_action(const char *json_utf8) {
	FlutterBridge::DispatchPeerNotifyAction(
		std::string(json_utf8 ? json_utf8 : ""));
}

void tg_bridge_ringtones_action(const char *json_utf8) {
	FlutterBridge::DispatchRingtonesAction(
		std::string(json_utf8 ? json_utf8 : ""));
}

void tg_bridge_session_settings_action(const char *json_utf8) {
	FlutterBridge::DispatchSessionSettingsAction(
		std::string(json_utf8 ? json_utf8 : ""));
}

void tg_bridge_repost_story(
		uint64_t from_peer_id_raw,
		int32_t story_id,
		const char *caption_utf8,
		const char *privacy_json_utf8,
		int32_t period_sec,
		int32_t pinned) {
	FlutterBridge::DispatchRepostStory(
		from_peer_id_raw,
		story_id,
		std::string(caption_utf8 ? caption_utf8 : ""),
		std::string(privacy_json_utf8 ? privacy_json_utf8 : ""),
		period_sec,
		pinned != 0);
}

void tg_bridge_load_stars_transactions(
		const char *filter_utf8,
		const char *offset_utf8) {
	FlutterBridge::DispatchLoadStarsTransactions(
		std::string(filter_utf8 ? filter_utf8 : ""),
		std::string(offset_utf8 ? offset_utf8 : ""));
}

void tg_bridge_load_affiliate_programs(
		const char *mode_utf8,
		const char *offset_utf8) {
	FlutterBridge::DispatchLoadAffiliatePrograms(
		std::string(mode_utf8 ? mode_utf8 : ""),
		std::string(offset_utf8 ? offset_utf8 : ""));
}

void tg_bridge_send_as_action(const char *json_utf8) {
	FlutterBridge::DispatchSendAsAction(
		std::string(json_utf8 ? json_utf8 : ""));
}

void tg_bridge_message_extra_action(const char *json_utf8) {
	FlutterBridge::DispatchMessageExtraAction(
		std::string(json_utf8 ? json_utf8 : ""));
}

} // extern "C"
