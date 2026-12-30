#include "flutter_bridge/flutter_bridge_api.h"

#include "flutter_bridge/flutter_bridge_internal.h"

#include <atomic>
#include <cstring>
#include <utility>

#include <dart_api_dl.h>

namespace {

std::atomic<Dart_Port_DL> gSendPort{ILLEGAL_PORT};
std::atomic<bool> gDartApiReady{false};
std::atomic<bool> gHostWindowActive{false};

void PostPong(const FlutterBridge::PingReply &reply) {
	if (!gDartApiReady.load(std::memory_order_acquire)) {
		return;
	}
	const Dart_Port_DL port = gSendPort.load(std::memory_order_acquire);
	if (port == ILLEGAL_PORT) {
		return;
	}

	Dart_CObject eventType;
	eventType.type = Dart_CObject_kInt64;
	eventType.value.as_int64 = FlutterBridge::kEventPong;

	Dart_CObject seq;
	seq.type = Dart_CObject_kInt64;
	seq.value.as_int64 = static_cast<int64_t>(reply.seq);

	Dart_CObject clientTs;
	clientTs.type = Dart_CObject_kInt64;
	clientTs.value.as_int64 = reply.clientTsUs;

	Dart_CObject qtTs;
	qtTs.type = Dart_CObject_kInt64;
	qtTs.value.as_int64 = reply.qtTsUs;

	Dart_CObject onMain;
	onMain.type = Dart_CObject_kBool;
	onMain.value.as_bool = reply.onMainThread;

	Dart_CObject qtVersion;
	qtVersion.type = Dart_CObject_kString;
	qtVersion.value.as_string = reply.qtVersion.c_str();

	Dart_CObject platformName;
	platformName.type = Dart_CObject_kString;
	platformName.value.as_string = reply.platformName.c_str();

	Dart_CObject *elements[] = {
		&eventType,
		&seq,
		&clientTs,
		&qtTs,
		&onMain,
		&qtVersion,
		&platformName,
	};

	Dart_CObject array;
	array.type = Dart_CObject_kArray;
	array.value.as_array.length = static_cast<intptr_t>(
		sizeof(elements) / sizeof(elements[0]));
	array.value.as_array.values = elements;

	Dart_PostCObject_DL(port, &array);
}

} // namespace

namespace FlutterBridge {

void PostJsonEvent(const std::string &kind, const std::string &jsonPayload) {
	if (!gDartApiReady.load(std::memory_order_acquire)) {
		return;
	}
	const Dart_Port_DL port = gSendPort.load(std::memory_order_acquire);
	if (port == ILLEGAL_PORT) {
		return;
	}

	Dart_CObject eventType;
	eventType.type = Dart_CObject_kInt64;
	eventType.value.as_int64 = kEventJson;

	Dart_CObject kindObj;
	kindObj.type = Dart_CObject_kString;
	kindObj.value.as_string = kind.c_str();

	Dart_CObject payloadObj;
	payloadObj.type = Dart_CObject_kString;
	payloadObj.value.as_string = jsonPayload.c_str();

	Dart_CObject *elements[] = {
		&eventType,
		&kindObj,
		&payloadObj,
	};

	Dart_CObject array;
	array.type = Dart_CObject_kArray;
	array.value.as_array.length = 3;
	array.value.as_array.values = elements;

	Dart_PostCObject_DL(port, &array);
}

void PostMediaBytesEvent(
		const std::string &key,
		const uint8_t *data,
		size_t size) {
	if (!data || size == 0) {
		return;
	}
	if (!gDartApiReady.load(std::memory_order_acquire)) {
		return;
	}
	const Dart_Port_DL port = gSendPort.load(std::memory_order_acquire);
	if (port == ILLEGAL_PORT) {
		return;
	}

	Dart_CObject eventType;
	eventType.type = Dart_CObject_kInt64;
	eventType.value.as_int64 = kEventMediaBytes;

	Dart_CObject keyObj;
	keyObj.type = Dart_CObject_kString;
	keyObj.value.as_string = key.c_str();

	Dart_CObject bytesObj;
	bytesObj.type = Dart_CObject_kTypedData;
	bytesObj.value.as_typed_data.type = Dart_TypedData_kUint8;
	bytesObj.value.as_typed_data.length = static_cast<intptr_t>(size);
	bytesObj.value.as_typed_data.values = data;

	Dart_CObject *elements[] = {
		&eventType,
		&keyObj,
		&bytesObj,
	};

	Dart_CObject array;
	array.type = Dart_CObject_kArray;
	array.value.as_array.length = 3;
	array.value.as_array.values = elements;

	// Dart_PostCObject_DL copies the typed data synchronously before returning.
	Dart_PostCObject_DL(port, &array);
}

void ResetBridgePort() {
	gSendPort.store(ILLEGAL_PORT, std::memory_order_release);
	gDartApiReady.store(false, std::memory_order_release);
}

void SetHostWindowActive(bool active) {
	const auto prev = gHostWindowActive.exchange(active, std::memory_order_acq_rel);
	if (active && !prev) {
		DispatchResumeCustomEmojis();
	}
}

bool IsHostWindowActive() {
	return gHostWindowActive.load(std::memory_order_acquire);
}

} // namespace FlutterBridge

extern "C" {

intptr_t tg_bridge_init_dart_api_dl(void *data) {
	const intptr_t result = Dart_InitializeApiDL(data);
	if (result == 0) {
		gDartApiReady.store(true, std::memory_order_release);
	}
	return result;
}

void tg_bridge_register_port(int64_t send_port) {
	const auto port = static_cast<Dart_Port_DL>(send_port);
	gSendPort.store(port, std::memory_order_release);
	if (port != ILLEGAL_PORT) {
		FlutterBridge::DispatchPortRegistered();
	}
}

void tg_bridge_unregister_port(void) {
	gSendPort.store(ILLEGAL_PORT, std::memory_order_release);
}

int tg_bridge_is_event_port_ready(void) {
	return (gDartApiReady.load(std::memory_order_acquire)
		&& gSendPort.load(std::memory_order_acquire) != ILLEGAL_PORT)
		? 1
		: 0;
}

void tg_bridge_ping(uint64_t seq, int64_t client_ts_us) {
	FlutterBridge::DispatchPingOnQtMain(seq, client_ts_us, &PostPong);
}

void tg_bridge_window_start_drag(void) {
	FlutterBridge::DispatchOnQtMain(&FlutterBridge::HostStartDrag);
}

void tg_bridge_window_start_resize(int32_t edge) {
	FlutterBridge::DispatchOnQtMain([edge] {
		FlutterBridge::HostStartResize(edge);
	});
}

void tg_bridge_window_minimize(void) {
	FlutterBridge::DispatchOnQtMain(&FlutterBridge::HostMinimize);
}

void tg_bridge_window_toggle_maximize(void) {
	FlutterBridge::DispatchOnQtMain(&FlutterBridge::HostToggleMaximize);
}

void tg_bridge_window_close(void) {
	FlutterBridge::DispatchOnQtMain(&FlutterBridge::HostClose);
}

void tg_bridge_request_initial_state(void) {
	FlutterBridge::DispatchRequestInitialState();
}

void tg_bridge_select_folder(int32_t folder_kind, int32_t filter_id) {
	FlutterBridge::DispatchSelectFolder(folder_kind, filter_id);
}

void tg_bridge_mark_folder_read(int32_t folder_kind, int32_t filter_id) {
	FlutterBridge::DispatchMarkFolderRead(folder_kind, filter_id);
}

void tg_bridge_load_more_dialogs(void) {
	FlutterBridge::DispatchLoadMoreDialogs();
}

void tg_bridge_set_dialog_search(const char *query_utf8) {
	std::string query(query_utf8 ? query_utf8 : "");
	FlutterBridge::DispatchSetDialogSearch(std::move(query));
}

void tg_bridge_open_chat(int64_t peer_id_raw) {
	FlutterBridge::DispatchOpenChat(peer_id_raw);
}

void tg_bridge_load_older_messages(int64_t peer_id_raw) {
	FlutterBridge::DispatchLoadOlderMessages(peer_id_raw);
}

void tg_bridge_mark_chat_read(int64_t peer_id_raw) {
	FlutterBridge::DispatchMarkChatRead(peer_id_raw);
}

void tg_bridge_send_text(
		int64_t peer_id_raw,
		const char *text_utf8,
		int64_t reply_to_msg_id) {
	std::string text(text_utf8 ? text_utf8 : "");
	FlutterBridge::DispatchSendText(peer_id_raw, std::move(text), reply_to_msg_id);
}

void tg_bridge_delete_message(
		int64_t peer_id_raw,
		int64_t msg_id,
		int32_t revoke) {
	FlutterBridge::DispatchDeleteMessage(peer_id_raw, msg_id, revoke != 0);
}

void tg_bridge_request_avatar(int64_t peer_id_raw, int32_t size_px) {
	FlutterBridge::DispatchRequestAvatar(peer_id_raw, size_px);
}

void tg_bridge_request_photo(
		int64_t peer_id_raw,
		int64_t msg_id,
		int32_t full_size) {
	FlutterBridge::DispatchRequestPhoto(peer_id_raw, msg_id, full_size != 0);
}

void tg_bridge_set_core_setting(
		const char *key_utf8,
		const char *value_utf8) {
	std::string key(key_utf8 ? key_utf8 : "");
	std::string value(value_utf8 ? value_utf8 : "");
	FlutterBridge::DispatchSetCoreSetting(std::move(key), std::move(value));
}

void tg_bridge_edit_message(
		int64_t peer_id_raw,
		int64_t msg_id,
		const char *text_utf8) {
	std::string text(text_utf8 ? text_utf8 : "");
	FlutterBridge::DispatchEditMessage(peer_id_raw, msg_id, std::move(text));
}

void tg_bridge_forward_message(
		int64_t from_peer_id_raw,
		int64_t msg_id,
		int64_t to_peer_id_raw) {
	FlutterBridge::DispatchForwardMessage(from_peer_id_raw, msg_id, to_peer_id_raw);
}

void tg_bridge_pin_message(
		int64_t peer_id_raw,
		int64_t msg_id,
		int32_t unpin,
		int32_t silent) {
	FlutterBridge::DispatchPinMessage(
		peer_id_raw,
		msg_id,
		unpin != 0,
		silent != 0);
}

void tg_bridge_toggle_reaction(
		int64_t peer_id_raw,
		int64_t msg_id,
		const char *emoji_utf8) {
	std::string emoji(emoji_utf8 ? emoji_utf8 : "");
	FlutterBridge::DispatchToggleReaction(peer_id_raw, msg_id, std::move(emoji));
}

void tg_bridge_set_peer_muted(int64_t peer_id_raw, int32_t muted) {
	FlutterBridge::DispatchSetPeerMuted(peer_id_raw, muted != 0);
}

void tg_bridge_pick_file(int64_t request_id, int32_t media_only) {
	FlutterBridge::DispatchOnQtMain([request_id, mediaOnly = (media_only != 0)] {
		FlutterBridge::HostPickFile(request_id, mediaOnly);
	});
}

void tg_bridge_paste_clipboard_image(int64_t request_id) {
	FlutterBridge::DispatchOnQtMain([request_id] {
		FlutterBridge::HostPasteClipboardImage(request_id);
	});
}

void tg_bridge_send_file(
		int64_t peer_id_raw,
		const char *path_utf8,
		const char *caption_utf8,
		int32_t as_photo,
		int64_t reply_to_msg_id) {
	std::string path(path_utf8 ? path_utf8 : "");
	std::string caption(caption_utf8 ? caption_utf8 : "");
	FlutterBridge::DispatchSendFile(
		peer_id_raw,
		std::move(path),
		std::move(caption),
		as_photo != 0,
		reply_to_msg_id);
}

void tg_bridge_request_sticker(int64_t peer_id_raw, int64_t msg_id) {
	FlutterBridge::DispatchRequestSticker(peer_id_raw, msg_id);
}

void tg_bridge_download_media(int64_t peer_id_raw, int64_t msg_id) {
	FlutterBridge::DispatchDownloadMedia(peer_id_raw, msg_id);
}

void tg_bridge_save_media_to_downloads(int64_t peer_id_raw, int64_t msg_id) {
	FlutterBridge::DispatchSaveMediaToDownloads(peer_id_raw, msg_id);
}

void tg_bridge_voice_play_pause(int64_t peer_id_raw, int64_t msg_id) {
	FlutterBridge::DispatchVoicePlayPause(peer_id_raw, msg_id);
}

void tg_bridge_voice_seek(
		int64_t peer_id_raw,
		int64_t msg_id,
		double progress01) {
	FlutterBridge::DispatchVoiceSeek(peer_id_raw, msg_id, progress01);
}

void tg_bridge_global_search(const char *query_utf8) {
	std::string query(query_utf8 ? query_utf8 : "");
	FlutterBridge::DispatchGlobalSearch(std::move(query));
}

void tg_bridge_search_chat_messages(
		int64_t peer_id_raw,
		const char *query_utf8,
		int64_t offset_id) {
	std::string query(query_utf8 ? query_utf8 : "");
	FlutterBridge::DispatchSearchChatMessages(
		peer_id_raw,
		std::move(query),
		offset_id);
}

void tg_bridge_load_shared_media(
		int64_t peer_id_raw,
		const char *media_kind_utf8,
		int64_t offset_id) {
	std::string kind(media_kind_utf8 ? media_kind_utf8 : "");
	FlutterBridge::DispatchLoadSharedMedia(peer_id_raw, std::move(kind), offset_id);
}

void tg_bridge_set_ayu_settings(const char *json_utf8) {
	std::string json(json_utf8 ? json_utf8 : "");
	FlutterBridge::DispatchSetAyuSettings(std::move(json));
}

void tg_bridge_get_edit_history(int64_t peer_id_raw, int64_t msg_id) {
	FlutterBridge::DispatchGetEditHistory(peer_id_raw, msg_id);
}

void tg_bridge_get_ayu_stats(void) {
	FlutterBridge::DispatchGetAyuStats();
}

void tg_bridge_clear_ayu_media_cache(void) {
	FlutterBridge::DispatchClearAyuMediaCache();
}

void tg_bridge_mark_peer_read_explicit(int64_t peer_id_raw) {
	FlutterBridge::DispatchMarkPeerReadExplicit(peer_id_raw);
}

void tg_bridge_send_typing(int64_t peer_id_raw) {
	FlutterBridge::DispatchSendTyping(peer_id_raw);
}

void tg_bridge_load_stickers(void) {
	FlutterBridge::DispatchLoadStickers();
}

void tg_bridge_request_doc_thumb(int64_t doc_id) {
	FlutterBridge::DispatchRequestDocThumb(doc_id);
}

void tg_bridge_send_sticker(
		int64_t peer_id_raw,
		int64_t doc_id,
		int64_t reply_to_msg_id) {
	FlutterBridge::DispatchSendSticker(peer_id_raw, doc_id, reply_to_msg_id);
}

void tg_bridge_send_gif(
		int64_t peer_id_raw,
		int64_t doc_id,
		int64_t reply_to_msg_id) {
	FlutterBridge::DispatchSendGif(peer_id_raw, doc_id, reply_to_msg_id);
}

void tg_bridge_send_dice(
		int64_t peer_id_raw,
		const char *emoji_utf8,
		int64_t reply_to_msg_id) {
	std::string emoji(emoji_utf8 ? emoji_utf8 : "");
	FlutterBridge::DispatchSendDice(
		peer_id_raw,
		std::move(emoji),
		reply_to_msg_id);
}

void tg_bridge_start_media_stream(
		const char *stream_key_utf8,
		int64_t peer_id_raw,
		int64_t msg_id,
		int64_t doc_id,
		int32_t target_size_px,
		int32_t loop) {
	std::string key(stream_key_utf8 ? stream_key_utf8 : "");
	FlutterBridge::DispatchStartMediaStream(
		std::move(key),
		peer_id_raw,
		msg_id,
		doc_id,
		target_size_px,
		loop != 0);
}

void tg_bridge_stop_media_stream(const char *stream_key_utf8) {
	std::string key(stream_key_utf8 ? stream_key_utf8 : "");
	FlutterBridge::DispatchStopMediaStream(std::move(key));
}

void tg_bridge_request_custom_emoji(int64_t doc_id, int32_t size_px) {
	FlutterBridge::DispatchRequestCustomEmoji(doc_id, size_px);
}

void tg_bridge_voice_record_start(int64_t peer_id_raw) {
	FlutterBridge::DispatchVoiceRecordStart(peer_id_raw);
}

void tg_bridge_voice_record_stop(
		int64_t peer_id_raw,
		int64_t reply_to_msg_id,
		int32_t send_now) {
	FlutterBridge::DispatchVoiceRecordStop(
		peer_id_raw,
		reply_to_msg_id,
		send_now != 0);
}

void tg_bridge_load_folders(void) {
	FlutterBridge::DispatchLoadFolders();
}

void tg_bridge_save_folder(const char *json_utf8) {
	FlutterBridge::DispatchSaveFolder(json_utf8 ? json_utf8 : "");
}

void tg_bridge_delete_folder(int32_t filter_id) {
	FlutterBridge::DispatchDeleteFolder(filter_id);
}

void tg_bridge_update_profile(const char *json_utf8) {
	FlutterBridge::DispatchUpdateProfile(json_utf8 ? json_utf8 : "");
}

void tg_bridge_load_contacts(void) {
	FlutterBridge::DispatchLoadContacts();
}

void tg_bridge_create_group(const char *json_utf8) {
	FlutterBridge::DispatchCreateGroup(json_utf8 ? json_utf8 : "");
}

void tg_bridge_create_channel(const char *json_utf8) {
	FlutterBridge::DispatchCreateChannel(json_utf8 ? json_utf8 : "");
}

void tg_bridge_load_privacy(void) {
	FlutterBridge::DispatchLoadPrivacy();
}

void tg_bridge_terminate_session(const char *hash_str_utf8) {
	FlutterBridge::DispatchTerminateSession(
		hash_str_utf8 ? hash_str_utf8 : "");
}

void tg_bridge_set_peer_blocked(int64_t peer_id_raw, int32_t blocked) {
	FlutterBridge::DispatchSetPeerBlocked(peer_id_raw, blocked != 0);
}

void tg_bridge_set_global_ttl(
		int32_t history_ttl_sec,
		int32_t account_ttl_days) {
	FlutterBridge::DispatchSetGlobalTtl(history_ttl_sec, account_ttl_days);
}

void tg_bridge_load_proxies(void) {
	FlutterBridge::DispatchLoadProxies();
}

void tg_bridge_save_proxy(const char *json_utf8) {
	FlutterBridge::DispatchSaveProxy(json_utf8 ? json_utf8 : "");
}

void tg_bridge_delete_proxy(int32_t index) {
	FlutterBridge::DispatchDeleteProxy(index);
}

void tg_bridge_translate_message(
		int64_t peer_id_raw,
		int64_t msg_id,
		const char *to_lang_utf8) {
	FlutterBridge::DispatchTranslateMessage(
		peer_id_raw,
		msg_id,
		to_lang_utf8 ? to_lang_utf8 : "");
}

void tg_bridge_load_accounts(void) {
	FlutterBridge::DispatchLoadAccounts();
}

void tg_bridge_switch_account(int32_t index) {
	FlutterBridge::DispatchSwitchAccount(index);
}

void tg_bridge_start_call(int64_t peer_id_raw, int32_t video) {
	FlutterBridge::DispatchStartCall(peer_id_raw, video != 0);
}

void tg_bridge_call_action(const char *action_utf8) {
	FlutterBridge::DispatchCallAction(action_utf8 ? action_utf8 : "");
}

void tg_bridge_load_storage(void) {
	FlutterBridge::DispatchLoadStorage();
}

void tg_bridge_clear_storage(void) {
	FlutterBridge::DispatchClearStorage();
}

void tg_bridge_load_languages(void) {
	FlutterBridge::DispatchLoadLanguages();
}

void tg_bridge_set_language(const char *lang_id_utf8) {
	FlutterBridge::DispatchSetLanguage(lang_id_utf8 ? lang_id_utf8 : "");
}

void tg_bridge_load_forum_topics(int64_t peer_id_raw) {
	FlutterBridge::DispatchLoadForumTopics(peer_id_raw);
}

void tg_bridge_open_forum_topic(
		int64_t peer_id_raw,
		int64_t topic_root_id) {
	FlutterBridge::DispatchOpenForumTopic(peer_id_raw, topic_root_id);
}

void tg_bridge_logout(void) {
	FlutterBridge::DispatchLogout();
}

void tg_bridge_upload_profile_photo(const char *path_utf8) {
	std::string path(path_utf8 ? path_utf8 : "");
	FlutterBridge::DispatchUploadProfilePhoto(std::move(path));
}

void tg_bridge_clear_profile_photo(void) {
	FlutterBridge::DispatchClearProfilePhoto();
}

void tg_bridge_load_notifications(void) {
	FlutterBridge::DispatchLoadNotifications();
}

void tg_bridge_set_notification_setting(const char *json_utf8) {
	std::string json(json_utf8 ? json_utf8 : "");
	FlutterBridge::DispatchSetNotificationSetting(std::move(json));
}

void tg_bridge_load_experimental(void) {
	FlutterBridge::DispatchLoadExperimental();
}

void tg_bridge_set_experimental(const char *id_utf8, int32_t value) {
	std::string id(id_utf8 ? id_utf8 : "");
	FlutterBridge::DispatchSetExperimental(std::move(id), value);
}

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
