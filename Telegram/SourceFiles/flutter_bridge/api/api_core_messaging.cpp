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

} // extern "C"
