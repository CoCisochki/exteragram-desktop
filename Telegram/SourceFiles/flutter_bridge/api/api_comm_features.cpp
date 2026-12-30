#include "flutter_bridge/flutter_bridge_api.h"

#include "flutter_bridge/flutter_bridge_internal.h"

#include <atomic>
#include <cstring>
#include <utility>

#include <dart_api_dl.h>

extern "C" {

void tg_bridge_load_privacy_rules(void) {
	FlutterBridge::DispatchLoadPrivacyRules();
}

void tg_bridge_set_privacy_rule(const char *json_utf8) {
	FlutterBridge::DispatchSetPrivacyRule(json_utf8 ? json_utf8 : "");
}

void tg_bridge_load_cloud_password(void) {
	FlutterBridge::DispatchLoadCloudPassword();
}

void tg_bridge_set_cloud_password(const char *json_utf8) {
	FlutterBridge::DispatchSetCloudPassword(json_utf8 ? json_utf8 : "");
}

void tg_bridge_confirm_cloud_email(const char *code_utf8) {
	FlutterBridge::DispatchConfirmCloudEmail(code_utf8 ? code_utf8 : "");
}

void tg_bridge_resend_cloud_email(void) {
	FlutterBridge::DispatchResendCloudEmail();
}

void tg_bridge_reset_cloud_password(int32_t cancel) {
	FlutterBridge::DispatchResetCloudPassword(cancel != 0);
}

void tg_bridge_load_passcode_state(void) {
	FlutterBridge::DispatchLoadPasscodeState();
}

void tg_bridge_set_local_passcode(
		const char *old_utf8,
		const char *new_utf8) {
	FlutterBridge::DispatchSetLocalPasscode(
		old_utf8 ? old_utf8 : "",
		new_utf8 ? new_utf8 : "");
}

void tg_bridge_lock_passcode(void) {
	FlutterBridge::DispatchLockPasscode();
}

void tg_bridge_unlock_passcode(const char *passcode_utf8) {
	FlutterBridge::DispatchUnlockPasscode(passcode_utf8 ? passcode_utf8 : "");
}

void tg_bridge_auth_start_qr(void) {
	FlutterBridge::DispatchAuthStartQr();
}

void tg_bridge_auth_send_phone(const char *phone_utf8) {
	FlutterBridge::DispatchAuthSendPhone(phone_utf8 ? phone_utf8 : "");
}

void tg_bridge_auth_send_code(const char *code_utf8) {
	FlutterBridge::DispatchAuthSendCode(code_utf8 ? code_utf8 : "");
}

void tg_bridge_auth_resend_code(void) {
	FlutterBridge::DispatchAuthResendCode();
}

void tg_bridge_auth_send_password(const char *password_utf8) {
	FlutterBridge::DispatchAuthSendPassword(password_utf8 ? password_utf8 : "");
}

void tg_bridge_auth_cancel(void) {
	FlutterBridge::DispatchAuthCancel();
}

void tg_bridge_load_sticker_manager(void) {
	FlutterBridge::DispatchLoadStickerManager();
}

void tg_bridge_sticker_set_action(const char *json_utf8) {
	FlutterBridge::DispatchStickerSetAction(json_utf8 ? json_utf8 : "");
}

void tg_bridge_add_contact(const char *json_utf8) {
	FlutterBridge::DispatchAddContact(json_utf8 ? json_utf8 : "");
}

void tg_bridge_create_forum_topic(
		int64_t peer_id_raw,
		const char *title_utf8,
		int32_t color_id,
		int64_t icon_emoji_id) {
	FlutterBridge::DispatchCreateForumTopic(
		peer_id_raw,
		title_utf8 ? title_utf8 : "",
		color_id,
		icon_emoji_id);
}

void tg_bridge_edit_forum_topic(
		int64_t peer_id_raw,
		int64_t root_id,
		const char *json_utf8) {
	FlutterBridge::DispatchEditForumTopic(
		peer_id_raw,
		root_id,
		json_utf8 ? json_utf8 : "");
}

void tg_bridge_pin_forum_topic(
		int64_t peer_id_raw,
		int64_t root_id,
		int32_t pinned) {
	FlutterBridge::DispatchPinForumTopic(peer_id_raw, root_id, pinned != 0);
}

void tg_bridge_delete_forum_topic(int64_t peer_id_raw, int64_t root_id) {
	FlutterBridge::DispatchDeleteForumTopic(peer_id_raw, root_id);
}

void tg_bridge_load_chat_admin(int64_t peer_id_raw) {
	FlutterBridge::DispatchLoadChatAdmin(peer_id_raw);
}

void tg_bridge_update_chat_admin(const char *json_utf8) {
	FlutterBridge::DispatchUpdateChatAdmin(json_utf8 ? json_utf8 : "");
}

void tg_bridge_load_chat_participants(
		int64_t peer_id_raw,
		const char *filter_utf8,
		const char *query_utf8) {
	FlutterBridge::DispatchLoadChatParticipants(
		peer_id_raw,
		filter_utf8 ? filter_utf8 : "recent",
		query_utf8 ? query_utf8 : "");
}

void tg_bridge_create_poll(const char *json_utf8) {
	FlutterBridge::DispatchCreatePoll(json_utf8 ? json_utf8 : "");
}

void tg_bridge_vote_poll(
		int64_t peer_id_raw,
		int64_t msg_id,
		const char *options_json_utf8) {
	FlutterBridge::DispatchVotePoll(
		peer_id_raw,
		msg_id,
		options_json_utf8 ? options_json_utf8 : "[]");
}

void tg_bridge_close_poll(int64_t peer_id_raw, int64_t msg_id) {
	FlutterBridge::DispatchClosePoll(peer_id_raw, msg_id);
}

void tg_bridge_reload_poll(int64_t peer_id_raw, int64_t msg_id) {
	FlutterBridge::DispatchReloadPoll(peer_id_raw, msg_id);
}

void tg_bridge_load_scheduled(int64_t peer_id_raw) {
	FlutterBridge::DispatchLoadScheduled(peer_id_raw);
}

void tg_bridge_send_scheduled_now(int64_t peer_id_raw, int64_t remote_msg_id) {
	FlutterBridge::DispatchSendScheduledNow(peer_id_raw, remote_msg_id);
}

void tg_bridge_delete_scheduled(int64_t peer_id_raw, int64_t remote_msg_id) {
	FlutterBridge::DispatchDeleteScheduled(peer_id_raw, remote_msg_id);
}

void tg_bridge_send_scheduled_text(
		int64_t peer_id_raw,
		const char *text_utf8,
		int64_t schedule_date,
		int64_t reply_to_msg_id) {
	FlutterBridge::DispatchSendScheduledText(
		peer_id_raw,
		text_utf8 ? text_utf8 : "",
		schedule_date,
		reply_to_msg_id);
}

void tg_bridge_save_draft(
		int64_t peer_id_raw,
		const char *text_utf8,
		int64_t reply_to_msg_id,
		int64_t topic_root_id) {
	FlutterBridge::DispatchSaveDraft(
		peer_id_raw,
		text_utf8 ? text_utf8 : "",
		reply_to_msg_id,
		topic_root_id);
}

void tg_bridge_load_stories(int32_t hidden) {
	FlutterBridge::DispatchLoadStories(hidden != 0);
}

void tg_bridge_open_peer_stories(int64_t peer_id_raw) {
	FlutterBridge::DispatchOpenPeerStories(peer_id_raw);
}

void tg_bridge_mark_story_read(int64_t peer_id_raw, int32_t story_id) {
	FlutterBridge::DispatchMarkStoryRead(peer_id_raw, story_id);
}

void tg_bridge_react_story(
		int64_t peer_id_raw,
		int32_t story_id,
		const char *emoji_utf8) {
	FlutterBridge::DispatchReactStory(
		peer_id_raw,
		story_id,
		emoji_utf8 ? emoji_utf8 : "");
}

void tg_bridge_request_story_media(int64_t peer_id_raw, int32_t story_id) {
	FlutterBridge::DispatchRequestStoryMedia(peer_id_raw, story_id);
}

void tg_bridge_load_media_devices(void) {
	FlutterBridge::DispatchLoadMediaDevices();
}

void tg_bridge_set_media_device(
		const char *kind_utf8,
		const char *device_id_utf8) {
	FlutterBridge::DispatchSetMediaDevice(
		kind_utf8 ? kind_utf8 : "",
		device_id_utf8 ? device_id_utf8 : "");
}

void tg_bridge_call_toggle_camera(int32_t enabled) {
	FlutterBridge::DispatchCallToggleCamera(enabled != 0);
}

void tg_bridge_call_set_volume(int32_t percent) {
	FlutterBridge::DispatchCallSetVolume(percent);
}

void tg_bridge_join_group_call(int64_t peer_id_raw) {
	FlutterBridge::DispatchJoinGroupCall(peer_id_raw);
}

void tg_bridge_group_call_action(const char *json_utf8) {
	FlutterBridge::DispatchGroupCallAction(json_utf8 ? json_utf8 : "");
}

void tg_bridge_load_premium_stars(void) {
	FlutterBridge::DispatchLoadPremiumStars();
}

void tg_bridge_load_star_gifts(int64_t peer_id_raw) {
	FlutterBridge::DispatchLoadStarGifts(peer_id_raw);
}

void tg_bridge_load_star_gifts_paged(
		uint64_t peer_id_raw,
		const char *offset_utf8,
		int32_t collection_id,
		int32_t sort_flags) {
	FlutterBridge::DispatchLoadStarGiftsPaged(
		peer_id_raw,
		offset_utf8 ? offset_utf8 : "",
		collection_id,
		sort_flags);
}

void tg_bridge_load_boosts(int64_t peer_id_raw) {
	FlutterBridge::DispatchLoadBoosts(peer_id_raw);
}

void tg_bridge_apply_boost(
		int64_t peer_id_raw,
		const char *slots_json_utf8) {
	FlutterBridge::DispatchApplyBoost(
		peer_id_raw,
		slots_json_utf8 ? slots_json_utf8 : "[]");
}

void tg_bridge_global_search_tabbed(
		const char *tab_utf8,
		const char *query_utf8,
		int32_t offset_rate,
		int64_t offset_peer_id,
		int64_t offset_id) {
	FlutterBridge::DispatchGlobalSearchTabbed(
		tab_utf8 ? tab_utf8 : "all",
		query_utf8 ? query_utf8 : "",
		offset_rate,
		offset_peer_id,
		offset_id);
}

void tg_bridge_export_chat(
		int64_t peer_id_raw,
		const char *format_utf8,
		int32_t limit) {
	FlutterBridge::DispatchExportChat(
		peer_id_raw,
		format_utf8 ? format_utf8 : "json",
		limit);
}

void tg_bridge_cancel_export_chat(void) {
	FlutterBridge::DispatchCancelExportChat();
}

void tg_bridge_open_webapp(
		int64_t bot_peer_id,
		int64_t chat_peer_id,
		const char *url_utf8,
		const char *start_param_utf8,
		const char *theme_params_json_utf8) {
	FlutterBridge::DispatchOpenWebApp(
		bot_peer_id,
		chat_peer_id,
		url_utf8 ? url_utf8 : "",
		start_param_utf8 ? start_param_utf8 : "",
		theme_params_json_utf8 ? theme_params_json_utf8 : "{}");
}

void tg_bridge_open_main_webapp(
		int64_t bot_peer_id,
		int64_t chat_peer_id,
		const char *start_param_utf8,
		const char *theme_params_json_utf8) {
	FlutterBridge::DispatchOpenMainWebApp(
		bot_peer_id,
		chat_peer_id,
		start_param_utf8 ? start_param_utf8 : "",
		theme_params_json_utf8 ? theme_params_json_utf8 : "{}");
}

void tg_bridge_send_text_entities(
		int64_t peer_id_raw,
		const char *text_utf8,
		const char *entities_json_utf8,
		int64_t reply_to_msg_id) {
	std::string text(text_utf8 ? text_utf8 : "");
	std::string entities(entities_json_utf8 ? entities_json_utf8 : "[]");
	FlutterBridge::DispatchSendTextWithEntities(
		peer_id_raw,
		std::move(text),
		std::move(entities),
		reply_to_msg_id);
}

void tg_bridge_search_gifs(
		const char *query_utf8,
		const char *offset_utf8,
		int64_t peer_id_raw) {
	std::string query(query_utf8 ? query_utf8 : "");
	std::string offset(offset_utf8 ? offset_utf8 : "");
	FlutterBridge::DispatchSearchGifs(
		std::move(query),
		std::move(offset),
		peer_id_raw);
}

void tg_bridge_send_inline_gif(
		int64_t peer_id_raw,
		const char *query_id_utf8,
		const char *result_id_utf8,
		int64_t reply_to_msg_id) {
	std::string queryId(query_id_utf8 ? query_id_utf8 : "");
	std::string resultId(result_id_utf8 ? result_id_utf8 : "");
	FlutterBridge::DispatchSendInlineGif(
		peer_id_raw,
		std::move(queryId),
		std::move(resultId),
		reply_to_msg_id);
}

void tg_bridge_jump_to_message(int64_t peer_id_raw, int64_t msg_id) {
	FlutterBridge::DispatchJumpToMessage(peer_id_raw, msg_id);
}

void tg_bridge_load_newer_messages(int64_t peer_id_raw) {
	FlutterBridge::DispatchLoadNewerMessages(peer_id_raw);
}

void tg_bridge_load_pinned_messages(int64_t peer_id_raw) {
	FlutterBridge::DispatchLoadPinnedMessages(peer_id_raw);
}

void tg_bridge_pin_dialog(int64_t peer_id_raw, int32_t pinned) {
	FlutterBridge::DispatchPinDialog(peer_id_raw, pinned != 0);
}

void tg_bridge_archive_dialog(int64_t peer_id_raw, int32_t archived) {
	FlutterBridge::DispatchArchiveDialog(peer_id_raw, archived != 0);
}

void tg_bridge_mark_dialog_unread(int64_t peer_id_raw, int32_t unread) {
	FlutterBridge::DispatchMarkDialogUnread(peer_id_raw, unread != 0);
}

void tg_bridge_clear_chat_history(int64_t peer_id_raw, int32_t revoke) {
	FlutterBridge::DispatchClearChatHistory(peer_id_raw, revoke != 0);
}

void tg_bridge_delete_or_leave_chat(int64_t peer_id_raw, int32_t revoke) {
	FlutterBridge::DispatchDeleteOrLeaveChat(peer_id_raw, revoke != 0);
}

void tg_bridge_join_peer(int64_t peer_id_raw) {
	FlutterBridge::DispatchJoinPeer(peer_id_raw);
}

void tg_bridge_resolve_username(const char *username_utf8) {
	FlutterBridge::DispatchResolveUsername(username_utf8 ? username_utf8 : "");
}

void tg_bridge_resolve_username_info(const char *username_utf8) {
	FlutterBridge::DispatchResolveUsernameInfo(
		username_utf8 ? username_utf8 : "");
}

void tg_bridge_press_callback_button(
		int64_t peer_id_raw,
		int64_t msg_id,
		const char *data_b64_utf8) {
	FlutterBridge::DispatchPressCallbackButton(
		peer_id_raw,
		msg_id,
		data_b64_utf8 ? data_b64_utf8 : "");
}

void tg_bridge_open_discussion(
		int64_t channel_peer_id_raw,
		int64_t post_msg_id) {
	FlutterBridge::DispatchOpenDiscussion(channel_peer_id_raw, post_msg_id);
}

void tg_bridge_send_album(
		int64_t peer_id_raw,
		const char *paths_json_utf8,
		const char *caption_utf8,
		int32_t as_photo,
		int64_t reply_to_msg_id) {
	std::string pathsJson(paths_json_utf8 ? paths_json_utf8 : "[]");
	std::string caption(caption_utf8 ? caption_utf8 : "");
	FlutterBridge::DispatchSendAlbum(
		peer_id_raw,
		std::move(pathsJson),
		std::move(caption),
		as_photo != 0,
		reply_to_msg_id);
}

void tg_bridge_load_peer_info(uint64_t peer_id_raw) {
	FlutterBridge::DispatchLoadPeerInfo(peer_id_raw);
}

void tg_bridge_load_common_groups(uint64_t peer_id_raw) {
	FlutterBridge::DispatchLoadCommonGroups(peer_id_raw);
}

void tg_bridge_encode_qr(const char *text) {
	FlutterBridge::DispatchEncodeQr(text ? text : "");
}

void tg_bridge_load_available_reactions(uint64_t peer_id_raw) {
	FlutterBridge::DispatchLoadAvailableReactions(peer_id_raw);
}

void tg_bridge_forward_messages_batch(
		uint64_t from_peer_id,
		const char *msg_ids_csv,
		uint64_t to_peer_id,
		bool hide_sender,
		const char *comment,
		int64_t topic_root_id) {
	FlutterBridge::DispatchForwardMessagesBatch(
		from_peer_id,
		std::string(msg_ids_csv ? msg_ids_csv : ""),
		to_peer_id,
		hide_sender,
		std::string(comment ? comment : ""),
		topic_root_id);
}

void tg_bridge_load_star_gift_catalog(void) {
	FlutterBridge::DispatchLoadStarGiftCatalog();
}

void tg_bridge_send_star_gift(
		uint64_t peer_id_raw,
		uint64_t gift_id,
		const char *message,
		bool hide_name,
		bool include_upgrade) {
	FlutterBridge::DispatchSendStarGift(
		peer_id_raw,
		gift_id,
		std::string(message ? message : ""),
		hide_name,
		include_upgrade);
}

void tg_bridge_manage_star_gift(
		uint64_t peer_id_raw,
		const char *saved_id,
		const char *action) {
	FlutterBridge::DispatchManageStarGift(
		peer_id_raw,
		std::string(saved_id ? saved_id : ""),
		std::string(action ? action : ""));
}

void tg_bridge_load_wallet_state(void) {
	FlutterBridge::DispatchLoadWalletState();
}

void tg_bridge_wallet_estimate_fee(
		const char *destination,
		int64_t amount_nano,
		const char *comment) {
	FlutterBridge::DispatchWalletEstimateFee(
		std::string(destination ? destination : ""),
		amount_nano,
		std::string(comment ? comment : ""));
}

void tg_bridge_wallet_send(
		const char *destination,
		int64_t amount_nano,
		const char *comment) {
	FlutterBridge::DispatchWalletSend(
		std::string(destination ? destination : ""),
		amount_nano,
		std::string(comment ? comment : ""));
}

void tg_bridge_open_native_wallet(void) {
	FlutterBridge::DispatchOpenNativeWallet();
}

void tg_bridge_video_viewer_open(
		uint64_t peer_id,
		int64_t msg_id,
		uint64_t doc_id) {
	FlutterBridge::DispatchVideoViewerOpen(peer_id, msg_id, doc_id);
}

void tg_bridge_video_viewer_control(const char *action, double value) {
	FlutterBridge::DispatchVideoViewerControl(
		std::string(action ? action : ""),
		value);
}

void tg_bridge_player_set_speed(double speed) {
	FlutterBridge::DispatchPlayerSetSpeed(speed);
}

void tg_bridge_player_next_prev(int32_t delta) {
	FlutterBridge::DispatchPlayerNextPrev(delta);
}

void tg_bridge_transcribe_voice(uint64_t peer_id, int64_t msg_id) {
	FlutterBridge::DispatchTranscribeVoice(peer_id, msg_id);
}

void tg_bridge_send_media_advanced(
		uint64_t peer_id,
		const char *paths_csv,
		const char *caption,
		bool as_document,
		bool spoiler,
		int32_t ttl_seconds,
		bool hd_photo,
		bool silent,
		int32_t schedule_date,
		int64_t reply_to_msg_id,
		int64_t topic_root_id) {
	FlutterBridge::DispatchSendMediaAdvanced(
		peer_id,
		std::string(paths_csv ? paths_csv : ""),
		std::string(caption ? caption : ""),
		as_document,
		spoiler,
		ttl_seconds,
		hd_photo,
		silent,
		schedule_date,
		reply_to_msg_id,
		topic_root_id);
}

void tg_bridge_send_message_ex(
		uint64_t peer_id,
		const char *text,
		int64_t reply_to_msg_id,
		int64_t topic_root_id,
		const char *quote_text,
		int32_t quote_offset,
		bool silent,
		int32_t schedule_date,
		bool disable_web_preview,
		bool invert_media) {
	FlutterBridge::DispatchSendMessageEx(
		peer_id,
		std::string(text ? text : ""),
		reply_to_msg_id,
		topic_root_id,
		std::string(quote_text ? quote_text : ""),
		quote_offset,
		silent,
		schedule_date,
		disable_web_preview,
		invert_media);
}

void tg_bridge_toggle_todo_item(
		uint64_t peer_id,
		int64_t msg_id,
		int32_t todo_id,
		bool completed) {
	FlutterBridge::DispatchToggleTodoItem(
		peer_id,
		msg_id,
		todo_id,
		completed);
}

void tg_bridge_load_poll_voters(
		uint64_t peer_id,
		int64_t msg_id,
		const char *option_hex) {
	FlutterBridge::DispatchLoadPollVoters(
		peer_id,
		msg_id,
		std::string(option_hex ? option_hex : ""));
}

void tg_bridge_unlock_paid_media(uint64_t peer_id, int64_t msg_id) {
	FlutterBridge::DispatchUnlockPaidMedia(peer_id, msg_id);
}

} // extern "C"
