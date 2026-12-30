#pragma once

#include <cstdint>

#if defined(_WIN32)
#define TG_BRIDGE_EXPORT __declspec(dllexport)
#else
#define TG_BRIDGE_EXPORT __attribute__((visibility("default")))
#endif

#ifdef __cplusplus
extern "C" {
#endif

TG_BRIDGE_EXPORT intptr_t tg_bridge_init_dart_api_dl(void *data);
TG_BRIDGE_EXPORT void tg_bridge_register_port(int64_t send_port);
TG_BRIDGE_EXPORT void tg_bridge_unregister_port(void);
TG_BRIDGE_EXPORT int tg_bridge_is_event_port_ready(void);
TG_BRIDGE_EXPORT void tg_bridge_ping(uint64_t seq, int64_t client_ts_us);

TG_BRIDGE_EXPORT void tg_bridge_window_start_drag(void);
TG_BRIDGE_EXPORT void tg_bridge_window_start_resize(int32_t edge);
TG_BRIDGE_EXPORT void tg_bridge_window_minimize(void);
TG_BRIDGE_EXPORT void tg_bridge_window_toggle_maximize(void);
TG_BRIDGE_EXPORT void tg_bridge_window_close(void);

// Slice 1 core bridge entrypoints.
TG_BRIDGE_EXPORT void tg_bridge_request_initial_state(void);
TG_BRIDGE_EXPORT void tg_bridge_select_folder(int32_t folder_kind, int32_t filter_id);
TG_BRIDGE_EXPORT void tg_bridge_mark_folder_read(int32_t folder_kind, int32_t filter_id);
TG_BRIDGE_EXPORT void tg_bridge_load_more_dialogs(void);
TG_BRIDGE_EXPORT void tg_bridge_set_dialog_search(const char *query_utf8);
TG_BRIDGE_EXPORT void tg_bridge_open_chat(int64_t peer_id_raw);
TG_BRIDGE_EXPORT void tg_bridge_load_older_messages(int64_t peer_id_raw);
TG_BRIDGE_EXPORT void tg_bridge_mark_chat_read(int64_t peer_id_raw);
TG_BRIDGE_EXPORT void tg_bridge_send_text(
	int64_t peer_id_raw,
	const char *text_utf8,
	int64_t reply_to_msg_id);
TG_BRIDGE_EXPORT void tg_bridge_delete_message(
	int64_t peer_id_raw,
	int64_t msg_id,
	int32_t revoke);
TG_BRIDGE_EXPORT void tg_bridge_request_avatar(int64_t peer_id_raw, int32_t size_px);
TG_BRIDGE_EXPORT void tg_bridge_request_photo(
	int64_t peer_id_raw,
	int64_t msg_id,
	int32_t full_size);
TG_BRIDGE_EXPORT void tg_bridge_set_core_setting(
	const char *key_utf8,
	const char *value_utf8);

// Phase 3 live actions, media, search & voice playback.
TG_BRIDGE_EXPORT void tg_bridge_edit_message(
	int64_t peer_id_raw,
	int64_t msg_id,
	const char *text_utf8);
TG_BRIDGE_EXPORT void tg_bridge_forward_message(
	int64_t from_peer_id_raw,
	int64_t msg_id,
	int64_t to_peer_id_raw);
TG_BRIDGE_EXPORT void tg_bridge_pin_message(
	int64_t peer_id_raw,
	int64_t msg_id,
	int32_t unpin,
	int32_t silent);
TG_BRIDGE_EXPORT void tg_bridge_toggle_reaction(
	int64_t peer_id_raw,
	int64_t msg_id,
	const char *emoji_utf8);
TG_BRIDGE_EXPORT void tg_bridge_set_peer_muted(
	int64_t peer_id_raw,
	int32_t muted);
TG_BRIDGE_EXPORT void tg_bridge_pick_file(
	int64_t request_id,
	int32_t media_only);
TG_BRIDGE_EXPORT void tg_bridge_paste_clipboard_image(int64_t request_id);
TG_BRIDGE_EXPORT void tg_bridge_send_file(
	int64_t peer_id_raw,
	const char *path_utf8,
	const char *caption_utf8,
	int32_t as_photo,
	int64_t reply_to_msg_id);
TG_BRIDGE_EXPORT void tg_bridge_request_sticker(
	int64_t peer_id_raw,
	int64_t msg_id);
TG_BRIDGE_EXPORT void tg_bridge_download_media(
	int64_t peer_id_raw,
	int64_t msg_id);
TG_BRIDGE_EXPORT void tg_bridge_save_media_to_downloads(
	int64_t peer_id_raw,
	int64_t msg_id);
TG_BRIDGE_EXPORT void tg_bridge_voice_play_pause(
	int64_t peer_id_raw,
	int64_t msg_id);
TG_BRIDGE_EXPORT void tg_bridge_voice_seek(
	int64_t peer_id_raw,
	int64_t msg_id,
	double progress01);
TG_BRIDGE_EXPORT void tg_bridge_global_search(const char *query_utf8);
TG_BRIDGE_EXPORT void tg_bridge_search_chat_messages(
	int64_t peer_id_raw,
	const char *query_utf8,
	int64_t offset_id);
TG_BRIDGE_EXPORT void tg_bridge_load_shared_media(
	int64_t peer_id_raw,
	const char *media_kind_utf8,
	int64_t offset_id);

// Phase 4 AyuGram SQLite store & Ghost Mode.
TG_BRIDGE_EXPORT void tg_bridge_set_ayu_settings(const char *json_utf8);
TG_BRIDGE_EXPORT void tg_bridge_get_edit_history(
	int64_t peer_id_raw,
	int64_t msg_id);
TG_BRIDGE_EXPORT void tg_bridge_get_ayu_stats(void);
TG_BRIDGE_EXPORT void tg_bridge_clear_ayu_media_cache(void);
TG_BRIDGE_EXPORT void tg_bridge_mark_peer_read_explicit(int64_t peer_id_raw);
TG_BRIDGE_EXPORT void tg_bridge_send_typing(int64_t peer_id_raw);

// Stage 2: Stickers, GIFs, animated frame streaming, custom emoji, voice capture.
TG_BRIDGE_EXPORT void tg_bridge_load_stickers(void);
TG_BRIDGE_EXPORT void tg_bridge_request_doc_thumb(int64_t doc_id);
TG_BRIDGE_EXPORT void tg_bridge_send_sticker(
	int64_t peer_id_raw,
	int64_t doc_id,
	int64_t reply_to_msg_id);
TG_BRIDGE_EXPORT void tg_bridge_send_gif(
	int64_t peer_id_raw,
	int64_t doc_id,
	int64_t reply_to_msg_id);
TG_BRIDGE_EXPORT void tg_bridge_send_dice(
	int64_t peer_id_raw,
	const char *emoji_utf8,
	int64_t reply_to_msg_id);
TG_BRIDGE_EXPORT void tg_bridge_start_media_stream(
	const char *stream_key_utf8,
	int64_t peer_id_raw,
	int64_t msg_id,
	int64_t doc_id,
	int32_t target_size_px,
	int32_t loop);
TG_BRIDGE_EXPORT void tg_bridge_stop_media_stream(const char *stream_key_utf8);
TG_BRIDGE_EXPORT void tg_bridge_request_custom_emoji(
	int64_t doc_id,
	int32_t size_px);
TG_BRIDGE_EXPORT void tg_bridge_voice_record_start(int64_t peer_id_raw);
TG_BRIDGE_EXPORT void tg_bridge_voice_record_stop(
	int64_t peer_id_raw,
	int64_t reply_to_msg_id,
	int32_t send_now);

// Stage 3: Full Flutter parity replacing remaining legacy Qt screens.
TG_BRIDGE_EXPORT void tg_bridge_load_folders(void);
TG_BRIDGE_EXPORT void tg_bridge_save_folder(const char *json_utf8);
TG_BRIDGE_EXPORT void tg_bridge_delete_folder(int32_t filter_id);
TG_BRIDGE_EXPORT void tg_bridge_update_profile(const char *json_utf8);
TG_BRIDGE_EXPORT void tg_bridge_load_contacts(void);
TG_BRIDGE_EXPORT void tg_bridge_create_group(const char *json_utf8);
TG_BRIDGE_EXPORT void tg_bridge_create_channel(const char *json_utf8);
TG_BRIDGE_EXPORT void tg_bridge_load_privacy(void);
TG_BRIDGE_EXPORT void tg_bridge_terminate_session(const char *hash_str_utf8);
TG_BRIDGE_EXPORT void tg_bridge_set_peer_blocked(
	int64_t peer_id_raw,
	int32_t blocked);
TG_BRIDGE_EXPORT void tg_bridge_set_global_ttl(
	int32_t history_ttl_sec,
	int32_t account_ttl_days);
TG_BRIDGE_EXPORT void tg_bridge_load_proxies(void);
TG_BRIDGE_EXPORT void tg_bridge_save_proxy(const char *json_utf8);
TG_BRIDGE_EXPORT void tg_bridge_delete_proxy(int32_t index);
TG_BRIDGE_EXPORT void tg_bridge_translate_message(
	int64_t peer_id_raw,
	int64_t msg_id,
	const char *to_lang_utf8);
TG_BRIDGE_EXPORT void tg_bridge_load_accounts(void);
TG_BRIDGE_EXPORT void tg_bridge_switch_account(int32_t index);
TG_BRIDGE_EXPORT void tg_bridge_start_call(int64_t peer_id_raw, int32_t video);
TG_BRIDGE_EXPORT void tg_bridge_call_action(const char *action_utf8);
TG_BRIDGE_EXPORT void tg_bridge_load_storage(void);
TG_BRIDGE_EXPORT void tg_bridge_clear_storage(void);
TG_BRIDGE_EXPORT void tg_bridge_load_languages(void);
TG_BRIDGE_EXPORT void tg_bridge_set_language(const char *lang_id_utf8);
TG_BRIDGE_EXPORT void tg_bridge_load_forum_topics(int64_t peer_id_raw);
TG_BRIDGE_EXPORT void tg_bridge_open_forum_topic(
	int64_t peer_id_raw,
	int64_t topic_root_id);

// Wave 2: Native account logout, profile photo, notifications & experimental options.
TG_BRIDGE_EXPORT void tg_bridge_logout(void);
TG_BRIDGE_EXPORT void tg_bridge_upload_profile_photo(const char *path_utf8);
TG_BRIDGE_EXPORT void tg_bridge_clear_profile_photo(void);
TG_BRIDGE_EXPORT void tg_bridge_load_notifications(void);
TG_BRIDGE_EXPORT void tg_bridge_set_notification_setting(const char *json_utf8);
TG_BRIDGE_EXPORT void tg_bridge_load_experimental(void);
TG_BRIDGE_EXPORT void tg_bridge_set_experimental(
	const char *id_utf8,
	int32_t value);

// Wave 3: Privacy rules, 2FA cloud password, local passcode, native auth,
// sticker set manager & contacts import.
TG_BRIDGE_EXPORT void tg_bridge_load_privacy_rules(void);
TG_BRIDGE_EXPORT void tg_bridge_set_privacy_rule(const char *json_utf8);
TG_BRIDGE_EXPORT void tg_bridge_load_cloud_password(void);
TG_BRIDGE_EXPORT void tg_bridge_set_cloud_password(const char *json_utf8);
TG_BRIDGE_EXPORT void tg_bridge_confirm_cloud_email(const char *code_utf8);
TG_BRIDGE_EXPORT void tg_bridge_resend_cloud_email(void);
TG_BRIDGE_EXPORT void tg_bridge_reset_cloud_password(int32_t cancel);
TG_BRIDGE_EXPORT void tg_bridge_load_passcode_state(void);
TG_BRIDGE_EXPORT void tg_bridge_set_local_passcode(
	const char *old_utf8,
	const char *new_utf8);
TG_BRIDGE_EXPORT void tg_bridge_lock_passcode(void);
TG_BRIDGE_EXPORT void tg_bridge_unlock_passcode(const char *passcode_utf8);
TG_BRIDGE_EXPORT void tg_bridge_auth_start_qr(void);
TG_BRIDGE_EXPORT void tg_bridge_auth_send_phone(const char *phone_utf8);
TG_BRIDGE_EXPORT void tg_bridge_auth_send_code(const char *code_utf8);
TG_BRIDGE_EXPORT void tg_bridge_auth_resend_code(void);
TG_BRIDGE_EXPORT void tg_bridge_auth_send_password(const char *password_utf8);
TG_BRIDGE_EXPORT void tg_bridge_auth_cancel(void);
TG_BRIDGE_EXPORT void tg_bridge_load_sticker_manager(void);
TG_BRIDGE_EXPORT void tg_bridge_sticker_set_action(const char *json_utf8);
TG_BRIDGE_EXPORT void tg_bridge_add_contact(const char *json_utf8);

// Wave 4: Forum topic CRUD, group/channel admin, polls, scheduled messages,
// cloud drafts, stories, video/group calls & media devices.
TG_BRIDGE_EXPORT void tg_bridge_create_forum_topic(
	int64_t peer_id_raw,
	const char *title_utf8,
	int32_t color_id,
	int64_t icon_emoji_id);
TG_BRIDGE_EXPORT void tg_bridge_edit_forum_topic(
	int64_t peer_id_raw,
	int64_t root_id,
	const char *json_utf8);
TG_BRIDGE_EXPORT void tg_bridge_pin_forum_topic(
	int64_t peer_id_raw,
	int64_t root_id,
	int32_t pinned);
TG_BRIDGE_EXPORT void tg_bridge_delete_forum_topic(
	int64_t peer_id_raw,
	int64_t root_id);
TG_BRIDGE_EXPORT void tg_bridge_load_chat_admin(int64_t peer_id_raw);
TG_BRIDGE_EXPORT void tg_bridge_update_chat_admin(const char *json_utf8);
TG_BRIDGE_EXPORT void tg_bridge_load_chat_participants(
	int64_t peer_id_raw,
	const char *filter_utf8,
	const char *query_utf8);
TG_BRIDGE_EXPORT void tg_bridge_create_poll(const char *json_utf8);
TG_BRIDGE_EXPORT void tg_bridge_vote_poll(
	int64_t peer_id_raw,
	int64_t msg_id,
	const char *options_json_utf8);
TG_BRIDGE_EXPORT void tg_bridge_close_poll(int64_t peer_id_raw, int64_t msg_id);
TG_BRIDGE_EXPORT void tg_bridge_reload_poll(int64_t peer_id_raw, int64_t msg_id);
TG_BRIDGE_EXPORT void tg_bridge_load_scheduled(int64_t peer_id_raw);
TG_BRIDGE_EXPORT void tg_bridge_send_scheduled_now(
	int64_t peer_id_raw,
	int64_t remote_msg_id);
TG_BRIDGE_EXPORT void tg_bridge_delete_scheduled(
	int64_t peer_id_raw,
	int64_t remote_msg_id);
TG_BRIDGE_EXPORT void tg_bridge_send_scheduled_text(
	int64_t peer_id_raw,
	const char *text_utf8,
	int64_t schedule_date,
	int64_t reply_to_msg_id);
TG_BRIDGE_EXPORT void tg_bridge_save_draft(
	int64_t peer_id_raw,
	const char *text_utf8,
	int64_t reply_to_msg_id,
	int64_t topic_root_id);
TG_BRIDGE_EXPORT void tg_bridge_load_stories(int32_t hidden);
TG_BRIDGE_EXPORT void tg_bridge_open_peer_stories(int64_t peer_id_raw);
TG_BRIDGE_EXPORT void tg_bridge_mark_story_read(
	int64_t peer_id_raw,
	int32_t story_id);
TG_BRIDGE_EXPORT void tg_bridge_react_story(
	int64_t peer_id_raw,
	int32_t story_id,
	const char *emoji_utf8);
TG_BRIDGE_EXPORT void tg_bridge_request_story_media(
	int64_t peer_id_raw,
	int32_t story_id);
TG_BRIDGE_EXPORT void tg_bridge_load_media_devices(void);
TG_BRIDGE_EXPORT void tg_bridge_set_media_device(
	const char *kind_utf8,
	const char *device_id_utf8);
TG_BRIDGE_EXPORT void tg_bridge_call_toggle_camera(int32_t enabled);
TG_BRIDGE_EXPORT void tg_bridge_call_set_volume(int32_t percent);
TG_BRIDGE_EXPORT void tg_bridge_join_group_call(int64_t peer_id_raw);
TG_BRIDGE_EXPORT void tg_bridge_group_call_action(const char *json_utf8);

// Wave 5: Premium, Stars, Star Gifts, Boosts, tabbed global search,
// chat export, and native WebKitGTK Mini Apps.
TG_BRIDGE_EXPORT void tg_bridge_load_premium_stars(void);
TG_BRIDGE_EXPORT void tg_bridge_load_star_gifts(int64_t peer_id_raw);
TG_BRIDGE_EXPORT void tg_bridge_load_star_gifts_paged(
	uint64_t peer_id_raw,
	const char *offset_utf8,
	int32_t collection_id,
	int32_t sort_flags);
TG_BRIDGE_EXPORT void tg_bridge_load_boosts(int64_t peer_id_raw);
TG_BRIDGE_EXPORT void tg_bridge_apply_boost(
	int64_t peer_id_raw,
	const char *slots_json_utf8);
TG_BRIDGE_EXPORT void tg_bridge_global_search_tabbed(
	const char *tab_utf8,
	const char *query_utf8,
	int32_t offset_rate,
	int64_t offset_peer_id,
	int64_t offset_id);
TG_BRIDGE_EXPORT void tg_bridge_export_chat(
	int64_t peer_id_raw,
	const char *format_utf8,
	int32_t limit);
TG_BRIDGE_EXPORT void tg_bridge_cancel_export_chat(void);
TG_BRIDGE_EXPORT void tg_bridge_open_webapp(
	int64_t bot_peer_id,
	int64_t chat_peer_id,
	const char *url_utf8,
	const char *start_param_utf8,
	const char *theme_params_json_utf8);
TG_BRIDGE_EXPORT void tg_bridge_open_main_webapp(
	int64_t bot_peer_id,
	int64_t chat_peer_id,
	const char *start_param_utf8,
	const char *theme_params_json_utf8);

// Wave 6: Custom emoji entities and inline @gif search.
TG_BRIDGE_EXPORT void tg_bridge_send_text_entities(
	int64_t peer_id_raw,
	const char *text_utf8,
	const char *entities_json_utf8,
	int64_t reply_to_msg_id);
TG_BRIDGE_EXPORT void tg_bridge_search_gifs(
	const char *query_utf8,
	const char *offset_utf8,
	int64_t peer_id_raw);
TG_BRIDGE_EXPORT void tg_bridge_send_inline_gif(
	int64_t peer_id_raw,
	const char *query_id_utf8,
	const char *result_id_utf8,
	int64_t reply_to_msg_id);

// Wave 7: P0 desktop parity (jump, pins, dialog actions, callbacks, discussion, albums).
TG_BRIDGE_EXPORT void tg_bridge_jump_to_message(
	int64_t peer_id_raw,
	int64_t msg_id);
TG_BRIDGE_EXPORT void tg_bridge_load_newer_messages(int64_t peer_id_raw);
TG_BRIDGE_EXPORT void tg_bridge_load_pinned_messages(int64_t peer_id_raw);
TG_BRIDGE_EXPORT void tg_bridge_pin_dialog(
	int64_t peer_id_raw,
	int32_t pinned);
TG_BRIDGE_EXPORT void tg_bridge_archive_dialog(
	int64_t peer_id_raw,
	int32_t archived);
TG_BRIDGE_EXPORT void tg_bridge_mark_dialog_unread(
	int64_t peer_id_raw,
	int32_t unread);
TG_BRIDGE_EXPORT void tg_bridge_clear_chat_history(
	int64_t peer_id_raw,
	int32_t revoke);
TG_BRIDGE_EXPORT void tg_bridge_delete_or_leave_chat(
	int64_t peer_id_raw,
	int32_t revoke);
TG_BRIDGE_EXPORT void tg_bridge_join_peer(int64_t peer_id_raw);
TG_BRIDGE_EXPORT void tg_bridge_resolve_username(const char *username_utf8);
TG_BRIDGE_EXPORT void tg_bridge_resolve_username_info(const char *username_utf8);
TG_BRIDGE_EXPORT void tg_bridge_press_callback_button(
	int64_t peer_id_raw,
	int64_t msg_id,
	const char *data_b64_utf8);
TG_BRIDGE_EXPORT void tg_bridge_open_discussion(
	int64_t channel_peer_id_raw,
	int64_t post_msg_id);
TG_BRIDGE_EXPORT void tg_bridge_send_album(
	int64_t peer_id_raw,
	const char *paths_json_utf8,
	const char *caption_utf8,
	int32_t as_photo,
	int64_t reply_to_msg_id);

TG_BRIDGE_EXPORT void tg_bridge_load_peer_info(uint64_t peer_id_raw);
TG_BRIDGE_EXPORT void tg_bridge_load_common_groups(uint64_t peer_id_raw);
TG_BRIDGE_EXPORT void tg_bridge_encode_qr(const char *text);

// Reactions catalog, batch forward, Star Gifts & TON Wallet.
TG_BRIDGE_EXPORT void tg_bridge_load_available_reactions(uint64_t peer_id_raw);
TG_BRIDGE_EXPORT void tg_bridge_forward_messages_batch(
	uint64_t from_peer_id,
	const char *msg_ids_csv,
	uint64_t to_peer_id,
	bool hide_sender,
	const char *comment,
	int64_t topic_root_id);
TG_BRIDGE_EXPORT void tg_bridge_load_star_gift_catalog(void);
TG_BRIDGE_EXPORT void tg_bridge_send_star_gift(
	uint64_t peer_id_raw,
	uint64_t gift_id,
	const char *message,
	bool hide_name,
	bool include_upgrade);
TG_BRIDGE_EXPORT void tg_bridge_manage_star_gift(
	uint64_t peer_id_raw,
	const char *saved_id,
	const char *action);
TG_BRIDGE_EXPORT void tg_bridge_load_wallet_state(void);
TG_BRIDGE_EXPORT void tg_bridge_wallet_estimate_fee(
	const char *destination,
	int64_t amount_nano,
	const char *comment);
TG_BRIDGE_EXPORT void tg_bridge_wallet_send(
	const char *destination,
	int64_t amount_nano,
	const char *comment);
TG_BRIDGE_EXPORT void tg_bridge_open_native_wallet(void);

// Wave A: Video viewer, player speed/next/prev, transcribe, advanced send,
// todo, poll voters, paid media, inline bots, search ex, chat translation,
// folder pins/order/links, saved sublists & archive-and-mute.
TG_BRIDGE_EXPORT void tg_bridge_video_viewer_open(
	uint64_t peer_id,
	int64_t msg_id,
	uint64_t doc_id);
TG_BRIDGE_EXPORT void tg_bridge_video_viewer_control(
	const char *action,
	double value);
TG_BRIDGE_EXPORT void tg_bridge_player_set_speed(double speed);
TG_BRIDGE_EXPORT void tg_bridge_player_next_prev(int32_t delta);
TG_BRIDGE_EXPORT void tg_bridge_transcribe_voice(
	uint64_t peer_id,
	int64_t msg_id);
TG_BRIDGE_EXPORT void tg_bridge_send_media_advanced(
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
	int64_t topic_root_id);
TG_BRIDGE_EXPORT void tg_bridge_send_message_ex(
	uint64_t peer_id,
	const char *text,
	int64_t reply_to_msg_id,
	int64_t topic_root_id,
	const char *quote_text,
	int32_t quote_offset,
	bool silent,
	int32_t schedule_date,
	bool disable_web_preview,
	bool invert_media);
TG_BRIDGE_EXPORT void tg_bridge_toggle_todo_item(
	uint64_t peer_id,
	int64_t msg_id,
	int32_t todo_id,
	bool completed);
TG_BRIDGE_EXPORT void tg_bridge_load_poll_voters(
	uint64_t peer_id,
	int64_t msg_id,
	const char *option_hex);
TG_BRIDGE_EXPORT void tg_bridge_unlock_paid_media(
	uint64_t peer_id,
	int64_t msg_id);
TG_BRIDGE_EXPORT void tg_bridge_query_inline_bot(
	uint64_t peer_id,
	const char *bot_username,
	const char *query,
	const char *offset);
TG_BRIDGE_EXPORT void tg_bridge_send_inline_result(
	uint64_t peer_id,
	uint64_t bot_id,
	uint64_t query_id,
	const char *result_id,
	int64_t reply_to_msg_id,
	int64_t topic_root_id);
TG_BRIDGE_EXPORT void tg_bridge_search_chat_messages_ex(
	uint64_t peer_id,
	const char *query,
	uint64_t from_peer_id,
	int32_t min_date,
	int32_t max_date);
TG_BRIDGE_EXPORT void tg_bridge_translate_chat(
	uint64_t peer_id,
	const char *to_lang,
	bool enabled);
TG_BRIDGE_EXPORT void tg_bridge_pin_dialog_in_folder(
	uint64_t peer_id,
	int32_t filter_id,
	bool pinned);
TG_BRIDGE_EXPORT void tg_bridge_reorder_folders(const char *ids_csv);
TG_BRIDGE_EXPORT void tg_bridge_export_folder_link(
	int32_t filter_id,
	const char *title);
TG_BRIDGE_EXPORT void tg_bridge_check_folder_link(const char *slug);
TG_BRIDGE_EXPORT void tg_bridge_join_folder_link(const char *slug);
TG_BRIDGE_EXPORT void tg_bridge_load_saved_sublists(void);
TG_BRIDGE_EXPORT void tg_bridge_set_archive_and_mute(bool enabled);

// Wave B: Calls video/screen share/history/audio prefs, Stories video/archive/stealth/views/reply/send/actions,
// Admin Log, Join Requests, Forum Default Icons, Similar Channels, Channel Stats, WebApp Data & Invoice.
TG_BRIDGE_EXPORT void tg_bridge_load_screen_sources(void);
TG_BRIDGE_EXPORT void tg_bridge_call_toggle_screen_share(
	int32_t enabled,
	const char *source_id);
TG_BRIDGE_EXPORT void tg_bridge_load_call_history(
	int32_t offset_id,
	int32_t limit);
TG_BRIDGE_EXPORT void tg_bridge_set_call_audio_prefs(
	int32_t noise_suppression,
	int32_t audio_ducking);
TG_BRIDGE_EXPORT void tg_bridge_story_video_control(
	int64_t peer_id,
	int32_t story_id,
	const char *action,
	int32_t arg_ms);
TG_BRIDGE_EXPORT void tg_bridge_load_story_archive(
	int64_t peer_id,
	int32_t album_id);
TG_BRIDGE_EXPORT void tg_bridge_activate_story_stealth(void);
TG_BRIDGE_EXPORT void tg_bridge_load_story_views(
	int64_t peer_id,
	int32_t story_id,
	const char *offset);
TG_BRIDGE_EXPORT void tg_bridge_reply_story(
	int64_t peer_id,
	int32_t story_id,
	const char *text);
TG_BRIDGE_EXPORT void tg_bridge_send_story(const char *json_utf8);
TG_BRIDGE_EXPORT void tg_bridge_story_action(
	int64_t peer_id,
	int32_t story_id,
	const char *action);
TG_BRIDGE_EXPORT void tg_bridge_load_admin_log(
	int64_t peer_id,
	const char *query,
	int32_t filter_mask,
	int64_t max_id);
TG_BRIDGE_EXPORT void tg_bridge_load_join_requests(
	int64_t peer_id,
	const char *link,
	const char *query);
TG_BRIDGE_EXPORT void tg_bridge_process_join_request(
	int64_t peer_id,
	int64_t user_id,
	const char *link,
	int32_t approve,
	int32_t all);
TG_BRIDGE_EXPORT void tg_bridge_load_forum_default_icons(void);
TG_BRIDGE_EXPORT void tg_bridge_load_similar_channels(int64_t peer_id);
TG_BRIDGE_EXPORT void tg_bridge_load_channel_stats(int64_t peer_id);
TG_BRIDGE_EXPORT void tg_bridge_send_webapp_data(
	int64_t bot_peer_id,
	const char *button_text,
	const char *data);
TG_BRIDGE_EXPORT void tg_bridge_open_webapp_invoice(const char *slug);

// Wave C: Wallet Actions, Star Gifts (Resale/Upgrade/Transfer/Auction/Offer/Craft/Collections/Wear),
// Premium Gifting, Giveaways, Stars Topup/Revenue/Subscriptions, Payments & Paid Reactions.
TG_BRIDGE_EXPORT void tg_bridge_wallet_action(const char *json_utf8);
TG_BRIDGE_EXPORT void tg_bridge_load_resale_star_gifts(
	uint64_t gift_id,
	const char *sort_mode,
	int32_t stars_only,
	int32_t ton_only,
	const char *offset);
TG_BRIDGE_EXPORT void tg_bridge_buy_resale_star_gift(
	const char *slug,
	int64_t to_peer_id,
	int32_t pay_ton,
	const char *message,
	int32_t show_name);
TG_BRIDGE_EXPORT void tg_bridge_update_star_gift_price(
	const char *saved_id,
	int64_t amount,
	int32_t is_ton);
TG_BRIDGE_EXPORT void tg_bridge_load_star_gift_upgrade_preview(
	uint64_t gift_id);
TG_BRIDGE_EXPORT void tg_bridge_upgrade_star_gift(
	const char *saved_id,
	int32_t keep_original_details,
	int32_t pay_stars);
TG_BRIDGE_EXPORT void tg_bridge_transfer_star_gift(
	const char *saved_id,
	int64_t to_peer_id,
	int32_t pay_stars);
TG_BRIDGE_EXPORT void tg_bridge_star_gift_auction(const char *json_utf8);
TG_BRIDGE_EXPORT void tg_bridge_star_gift_offer(const char *json_utf8);
TG_BRIDGE_EXPORT void tg_bridge_star_gift_craft(const char *json_utf8);
TG_BRIDGE_EXPORT void tg_bridge_star_gift_collections(const char *json_utf8);
TG_BRIDGE_EXPORT void tg_bridge_wear_star_gift(
	uint64_t collectible_id,
	const char *mode);
TG_BRIDGE_EXPORT void tg_bridge_load_premium_gift_options(int64_t peer_id);
TG_BRIDGE_EXPORT void tg_bridge_gift_premium_stars(
	int64_t user_id,
	int32_t months,
	const char *message);
TG_BRIDGE_EXPORT void tg_bridge_gift_code_action(
	const char *slug,
	int32_t apply);
TG_BRIDGE_EXPORT void tg_bridge_load_giveaway_info(
	int64_t peer_id,
	int64_t msg_id);
TG_BRIDGE_EXPORT void tg_bridge_load_stars_options(int64_t user_id);
TG_BRIDGE_EXPORT void tg_bridge_load_stars_revenue(
	int64_t peer_id,
	int32_t is_ton);
TG_BRIDGE_EXPORT void tg_bridge_withdraw_stars_revenue(
	int64_t peer_id,
	int32_t is_ton,
	int64_t amount,
	const char *cloud_password);
TG_BRIDGE_EXPORT void tg_bridge_stars_subscriptions(const char *json_utf8);
TG_BRIDGE_EXPORT void tg_bridge_payment_action(const char *json_utf8);
TG_BRIDGE_EXPORT void tg_bridge_paid_reaction_action(const char *json_utf8);

// Wave D: Instant View, full Export::Controller, rich clipboard paste,
// save-to-path, text file I/O, storage/proxy/privacy/business/spellcheck/hotkeys/Ayu DB.
TG_BRIDGE_EXPORT void tg_bridge_load_instant_view(
	const char *url,
	int64_t hash);
TG_BRIDGE_EXPORT void tg_bridge_export_action(const char *json_utf8);
TG_BRIDGE_EXPORT void tg_bridge_paste_clipboard_rich(void);
TG_BRIDGE_EXPORT void tg_bridge_storage_action(const char *json_utf8);
TG_BRIDGE_EXPORT void tg_bridge_proxy_action(const char *json_utf8);
TG_BRIDGE_EXPORT void tg_bridge_set_auto_lock(int32_t seconds);
TG_BRIDGE_EXPORT void tg_bridge_cloud_password_extra(const char *json_utf8);
TG_BRIDGE_EXPORT void tg_bridge_load_websites(void);
TG_BRIDGE_EXPORT void tg_bridge_terminate_website(
	uint64_t hash,
	int32_t block_bot);
TG_BRIDGE_EXPORT void tg_bridge_sensitive_content(
	int32_t action,
	int32_t enabled);
TG_BRIDGE_EXPORT void tg_bridge_global_privacy_action(const char *json_utf8);
TG_BRIDGE_EXPORT void tg_bridge_passkeys_action(const char *json_utf8);
TG_BRIDGE_EXPORT void tg_bridge_business_action(const char *json_utf8);
TG_BRIDGE_EXPORT void tg_bridge_spellcheck_action(const char *json_utf8);
TG_BRIDGE_EXPORT void tg_bridge_hotkeys_action(const char *json_utf8);
TG_BRIDGE_EXPORT void tg_bridge_ayu_db_action(const char *json_utf8);
TG_BRIDGE_EXPORT void tg_bridge_set_download_boost(int32_t level);
TG_BRIDGE_EXPORT void tg_bridge_pick_save_path(
	int64_t request_id,
	const char *suggested_name);
TG_BRIDGE_EXPORT void tg_bridge_save_media_to_path(
	int64_t peer_id,
	int64_t msg_id,
	const char *dest_path);
TG_BRIDGE_EXPORT void tg_bridge_read_text_file(
	int64_t request_id,
	const char *path);
TG_BRIDGE_EXPORT void tg_bridge_write_text_file(
	int64_t request_id,
	const char *path,
	const char *content);

// Phase 2 (G01-G11): Reaction list, sticker previews/install/search/fave,
// message effects, saved reaction tags, and batch media saving.
TG_BRIDGE_EXPORT void tg_bridge_load_message_reactions_list(
	uint64_t peer_id_raw,
	int64_t msg_id,
	const char *reaction_emoji_utf8,
	uint64_t reaction_doc_id,
	const char *offset_utf8);
TG_BRIDGE_EXPORT void tg_bridge_load_sticker_set_preview(
	uint64_t set_id,
	uint64_t access_hash,
	const char *short_name_utf8);
TG_BRIDGE_EXPORT void tg_bridge_toggle_sticker_set_installed(
	uint64_t set_id,
	uint64_t access_hash,
	int32_t install);
TG_BRIDGE_EXPORT void tg_bridge_search_sticker_sets(const char *query_utf8);
TG_BRIDGE_EXPORT void tg_bridge_load_available_effects(void);
TG_BRIDGE_EXPORT void tg_bridge_send_message_with_effect(
	uint64_t peer_id_raw,
	const char *text_utf8,
	int64_t reply_to_msg_id,
	uint64_t effect_id);
TG_BRIDGE_EXPORT void tg_bridge_load_saved_reaction_tags(
	uint64_t sublist_peer_id_raw);
TG_BRIDGE_EXPORT void tg_bridge_search_saved_by_tag(
	uint64_t sublist_peer_id_raw,
	const char *reaction_emoji_utf8,
	uint64_t reaction_doc_id,
	int64_t offset_id,
	int32_t limit);
TG_BRIDGE_EXPORT void tg_bridge_toggle_faved_sticker(
	uint64_t doc_id,
	int32_t fave);
TG_BRIDGE_EXPORT void tg_bridge_save_media_batch(
	uint64_t peer_id_raw,
	const char *msg_ids_csv,
	const char *dest_dir_utf8);

// Phase 3: Account profile, peer notify settings, ringtones, session settings, story repost.
TG_BRIDGE_EXPORT void tg_bridge_account_profile_action(const char *json_utf8);
TG_BRIDGE_EXPORT void tg_bridge_peer_notify_action(const char *json_utf8);
TG_BRIDGE_EXPORT void tg_bridge_ringtones_action(const char *json_utf8);
TG_BRIDGE_EXPORT void tg_bridge_session_settings_action(const char *json_utf8);
TG_BRIDGE_EXPORT void tg_bridge_repost_story(
	uint64_t from_peer_id_raw,
	int32_t story_id,
	const char *caption_utf8,
	const char *privacy_json_utf8,
	int32_t period_sec,
	int32_t pinned);

// Overhaul: Stars transactions, affiliate programs, send-as, message extras.
TG_BRIDGE_EXPORT void tg_bridge_load_stars_transactions(
	const char *filter_utf8,
	const char *offset_utf8);
TG_BRIDGE_EXPORT void tg_bridge_load_affiliate_programs(
	const char *mode_utf8,
	const char *offset_utf8);
TG_BRIDGE_EXPORT void tg_bridge_send_as_action(const char *json_utf8);
TG_BRIDGE_EXPORT void tg_bridge_message_extra_action(const char *json_utf8);

#ifdef __cplusplus
} // extern "C"
#endif
