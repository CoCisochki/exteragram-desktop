part of '../native_bridge.dart';

mixin _NativeBridgeBind on _NativeBridgeBase {
  void _bind() {
    try {
      final lib = Platform.isWindows
          ? DynamicLibrary.executable()
          : DynamicLibrary.process();
      final initApi = lib.lookupFunction<_InitDartApiDLNative, _InitDartApiDLDart>(
        'tg_bridge_init_dart_api_dl',
      );
      final registerPort =
          lib.lookupFunction<_RegisterPortNative, _RegisterPortDart>(
        'tg_bridge_register_port',
      );
      _unregisterPort = lib.lookupFunction<_VoidCallNative, _VoidCallDart>(
        'tg_bridge_unregister_port',
      );
      _ping = lib.lookupFunction<_PingNative, _PingDart>('tg_bridge_ping');
      _windowStartDrag = lib.lookupFunction<_VoidCallNative, _VoidCallDart>(
        'tg_bridge_window_start_drag',
      );
      _windowStartResize =
          lib.lookupFunction<_Int32CallNative, _Int32CallDart>(
        'tg_bridge_window_start_resize',
      );
      _windowMinimize = lib.lookupFunction<_VoidCallNative, _VoidCallDart>(
        'tg_bridge_window_minimize',
      );
      _windowToggleMaximize =
          lib.lookupFunction<_VoidCallNative, _VoidCallDart>(
        'tg_bridge_window_toggle_maximize',
      );
      _windowClose = lib.lookupFunction<_VoidCallNative, _VoidCallDart>(
        'tg_bridge_window_close',
      );

      _requestInitialState = lib.lookupFunction<_VoidCallNative, _VoidCallDart>(
        'tg_bridge_request_initial_state',
      );
      _selectFolder =
          lib.lookupFunction<_SelectFolderNative, _SelectFolderDart>(
        'tg_bridge_select_folder',
      );
      _loadMoreDialogs = lib.lookupFunction<_VoidCallNative, _VoidCallDart>(
        'tg_bridge_load_more_dialogs',
      );
      _setDialogSearch =
          lib.lookupFunction<_SetSearchNative, _SetSearchDart>(
        'tg_bridge_set_dialog_search',
      );
      _openChat = lib.lookupFunction<_Int64CallNative, _Int64CallDart>(
        'tg_bridge_open_chat',
      );
      _loadOlderMessages = lib.lookupFunction<_Int64CallNative, _Int64CallDart>(
        'tg_bridge_load_older_messages',
      );
      _markChatRead = lib.lookupFunction<_Int64CallNative, _Int64CallDart>(
        'tg_bridge_mark_chat_read',
      );
      _sendText = lib.lookupFunction<_SendTextNative, _SendTextDart>(
        'tg_bridge_send_text',
      );
      _deleteMessage = lib.lookupFunction<_DeleteMsgNative, _DeleteMsgDart>(
        'tg_bridge_delete_message',
      );
      _requestAvatar = lib.lookupFunction<_ReqAvatarNative, _ReqAvatarDart>(
        'tg_bridge_request_avatar',
      );
      _requestPhoto = lib.lookupFunction<_ReqPhotoNative, _ReqPhotoDart>(
        'tg_bridge_request_photo',
      );
      _setCoreSetting =
          lib.lookupFunction<_SetCoreSettingNative, _SetCoreSettingDart>(
        'tg_bridge_set_core_setting',
      );

      _editMessage =
          lib.lookupFunction<_EditMessageNative, _EditMessageDart>(
        'tg_bridge_edit_message',
      );
      _forwardMessage =
          lib.lookupFunction<_ForwardMessageNative, _ForwardMessageDart>(
        'tg_bridge_forward_message',
      );
      _pinMessage = lib.lookupFunction<_PinMessageNative, _PinMessageDart>(
        'tg_bridge_pin_message',
      );
      _toggleReaction =
          lib.lookupFunction<_EditMessageNative, _EditMessageDart>(
        'tg_bridge_toggle_reaction',
      );
      _setPeerMuted =
          lib.lookupFunction<_Int64Int32Native, _Int64Int32Dart>(
        'tg_bridge_set_peer_muted',
      );
      _pickFile = lib.lookupFunction<_Int64Int32Native, _Int64Int32Dart>(
        'tg_bridge_pick_file',
      );
      _pasteClipboardImage =
          lib.lookupFunction<_Int64CallNative, _Int64CallDart>(
        'tg_bridge_paste_clipboard_image',
      );
      _sendFile = lib.lookupFunction<_SendFileNative, _SendFileDart>(
        'tg_bridge_send_file',
      );
      _requestSticker = lib.lookupFunction<_PairInt64Native, _PairInt64Dart>(
        'tg_bridge_request_sticker',
      );
      _downloadMedia = lib.lookupFunction<_PairInt64Native, _PairInt64Dart>(
        'tg_bridge_download_media',
      );
      _saveMediaToDownloads =
          lib.lookupFunction<_PairInt64Native, _PairInt64Dart>(
        'tg_bridge_save_media_to_downloads',
      );
      _voicePlayPause = lib.lookupFunction<_PairInt64Native, _PairInt64Dart>(
        'tg_bridge_voice_play_pause',
      );
      _voiceSeek = lib.lookupFunction<_VoiceSeekNative, _VoiceSeekDart>(
        'tg_bridge_voice_seek',
      );
      _globalSearch = lib.lookupFunction<_SetSearchNative, _SetSearchDart>(
        'tg_bridge_global_search',
      );
      _searchChatMessages =
          lib.lookupFunction<_SearchChatNative, _SearchChatDart>(
        'tg_bridge_search_chat_messages',
      );
      _loadSharedMedia =
          lib.lookupFunction<_SearchChatNative, _SearchChatDart>(
        'tg_bridge_load_shared_media',
      );

      _setAyuSettings = lib.lookupFunction<_SetSearchNative, _SetSearchDart>(
        'tg_bridge_set_ayu_settings',
      );
      _getEditHistory = lib.lookupFunction<_PairInt64Native, _PairInt64Dart>(
        'tg_bridge_get_edit_history',
      );
      _getAyuStats = lib.lookupFunction<_VoidCall2Native, _VoidCall2Dart>(
        'tg_bridge_get_ayu_stats',
      );
      _clearAyuMediaCache =
          lib.lookupFunction<_VoidCall2Native, _VoidCall2Dart>(
        'tg_bridge_clear_ayu_media_cache',
      );
      _markPeerReadExplicit =
          lib.lookupFunction<_Int64CallNative, _Int64CallDart>(
        'tg_bridge_mark_peer_read_explicit',
      );
      _sendTyping = lib.lookupFunction<_Int64CallNative, _Int64CallDart>(
        'tg_bridge_send_typing',
      );
      _loadStickers = lib.lookupFunction<_VoidCall2Native, _VoidCall2Dart>(
        'tg_bridge_load_stickers',
      );
      _requestDocThumb = lib.lookupFunction<_Int64CallNative, _Int64CallDart>(
        'tg_bridge_request_doc_thumb',
      );
      _sendSticker =
          lib.lookupFunction<_ForwardMessageNative, _ForwardMessageDart>(
        'tg_bridge_send_sticker',
      );
      _sendGif =
          lib.lookupFunction<_ForwardMessageNative, _ForwardMessageDart>(
        'tg_bridge_send_gif',
      );
      _sendDice = lib.lookupFunction<_SendTextNative, _SendTextDart>(
        'tg_bridge_send_dice',
      );
      _startMediaStream =
          lib.lookupFunction<_StartMediaStreamNative, _StartMediaStreamDart>(
        'tg_bridge_start_media_stream',
      );
      _stopMediaStream = lib.lookupFunction<_SetSearchNative, _SetSearchDart>(
        'tg_bridge_stop_media_stream',
      );
      _requestCustomEmoji =
          lib.lookupFunction<_Int64Int32Native, _Int64Int32Dart>(
        'tg_bridge_request_custom_emoji',
      );
      _voiceRecordStart = lib.lookupFunction<_Int64CallNative, _Int64CallDart>(
        'tg_bridge_voice_record_start',
      );
      _voiceRecordStop =
          lib.lookupFunction<_VoiceRecordStopNative, _VoiceRecordStopDart>(
        'tg_bridge_voice_record_stop',
      );
      _sendTextEntities =
          lib.lookupFunction<_SendTextEntitiesNative, _SendTextEntitiesDart>(
        'tg_bridge_send_text_entities',
      );
      _searchGifs = lib.lookupFunction<_SearchGifsNative, _SearchGifsDart>(
        'tg_bridge_search_gifs',
      );
      _sendInlineGif =
          lib.lookupFunction<_SendInlineGifNative, _SendInlineGifDart>(
        'tg_bridge_send_inline_gif',
      );

      _loadFolders = lib.lookupFunction<_VoidCall2Native, _VoidCall2Dart>(
        'tg_bridge_load_folders',
      );
      _saveFolder = lib.lookupFunction<_SetSearchNative, _SetSearchDart>(
        'tg_bridge_save_folder',
      );
      _deleteFolder = lib.lookupFunction<_Int32CallNative, _Int32CallDart>(
        'tg_bridge_delete_folder',
      );
      _updateProfile = lib.lookupFunction<_SetSearchNative, _SetSearchDart>(
        'tg_bridge_update_profile',
      );
      _loadContacts = lib.lookupFunction<_VoidCall2Native, _VoidCall2Dart>(
        'tg_bridge_load_contacts',
      );
      _createGroup = lib.lookupFunction<_SetSearchNative, _SetSearchDart>(
        'tg_bridge_create_group',
      );
      _createChannel = lib.lookupFunction<_SetSearchNative, _SetSearchDart>(
        'tg_bridge_create_channel',
      );
      _loadPrivacy = lib.lookupFunction<_VoidCall2Native, _VoidCall2Dart>(
        'tg_bridge_load_privacy',
      );
      _terminateSession = lib.lookupFunction<_SetSearchNative, _SetSearchDart>(
        'tg_bridge_terminate_session',
      );
      _setPeerBlocked =
          lib.lookupFunction<_Int64Int32Native, _Int64Int32Dart>(
        'tg_bridge_set_peer_blocked',
      );
      _setGlobalTtl = lib.lookupFunction<_PairInt32Native, _PairInt32Dart>(
        'tg_bridge_set_global_ttl',
      );
      _loadProxies = lib.lookupFunction<_VoidCall2Native, _VoidCall2Dart>(
        'tg_bridge_load_proxies',
      );
      _saveProxy = lib.lookupFunction<_SetSearchNative, _SetSearchDart>(
        'tg_bridge_save_proxy',
      );
      _deleteProxy = lib.lookupFunction<_Int32CallNative, _Int32CallDart>(
        'tg_bridge_delete_proxy',
      );
      _translateMessage =
          lib.lookupFunction<_EditMessageNative, _EditMessageDart>(
        'tg_bridge_translate_message',
      );
      _loadAccounts = lib.lookupFunction<_VoidCall2Native, _VoidCall2Dart>(
        'tg_bridge_load_accounts',
      );
      _switchAccount = lib.lookupFunction<_Int32CallNative, _Int32CallDart>(
        'tg_bridge_switch_account',
      );
      _startCall = lib.lookupFunction<_Int64Int32Native, _Int64Int32Dart>(
        'tg_bridge_start_call',
      );
      _callAction = lib.lookupFunction<_SetSearchNative, _SetSearchDart>(
        'tg_bridge_call_action',
      );
      _loadStorage = lib.lookupFunction<_VoidCall2Native, _VoidCall2Dart>(
        'tg_bridge_load_storage',
      );
      _clearStorage = lib.lookupFunction<_VoidCall2Native, _VoidCall2Dart>(
        'tg_bridge_clear_storage',
      );
      _loadLanguages = lib.lookupFunction<_VoidCall2Native, _VoidCall2Dart>(
        'tg_bridge_load_languages',
      );
      _setLanguage = lib.lookupFunction<_SetSearchNative, _SetSearchDart>(
        'tg_bridge_set_language',
      );
      _loadForumTopics =
          lib.lookupFunction<_Int64CallNative, _Int64CallDart>(
        'tg_bridge_load_forum_topics',
      );
      _openForumTopic = lib.lookupFunction<_PairInt64Native, _PairInt64Dart>(
        'tg_bridge_open_forum_topic',
      );
      _logout = lib.lookupFunction<_VoidCall2Native, _VoidCall2Dart>(
        'tg_bridge_logout',
      );
      _uploadProfilePhoto =
          lib.lookupFunction<_SetSearchNative, _SetSearchDart>(
        'tg_bridge_upload_profile_photo',
      );
      _clearProfilePhoto =
          lib.lookupFunction<_VoidCall2Native, _VoidCall2Dart>(
        'tg_bridge_clear_profile_photo',
      );
      _loadNotifications =
          lib.lookupFunction<_VoidCall2Native, _VoidCall2Dart>(
        'tg_bridge_load_notifications',
      );
      _setNotificationSetting =
          lib.lookupFunction<_SetSearchNative, _SetSearchDart>(
        'tg_bridge_set_notification_setting',
      );
      _loadExperimental =
          lib.lookupFunction<_VoidCall2Native, _VoidCall2Dart>(
        'tg_bridge_load_experimental',
      );
      _setExperimental = lib.lookupFunction<_SetSearchInt32Native,
          _SetSearchInt32Dart>(
        'tg_bridge_set_experimental',
      );
      _loadPrivacyRules =
          lib.lookupFunction<_VoidCall2Native, _VoidCall2Dart>(
        'tg_bridge_load_privacy_rules',
      );
      _setPrivacyRule = lib.lookupFunction<_SetSearchNative, _SetSearchDart>(
        'tg_bridge_set_privacy_rule',
      );
      _loadCloudPassword =
          lib.lookupFunction<_VoidCall2Native, _VoidCall2Dart>(
        'tg_bridge_load_cloud_password',
      );
      _setCloudPassword = lib.lookupFunction<_SetSearchNative, _SetSearchDart>(
        'tg_bridge_set_cloud_password',
      );
      _confirmCloudEmail =
          lib.lookupFunction<_SetSearchNative, _SetSearchDart>(
        'tg_bridge_confirm_cloud_email',
      );
      _resendCloudEmail =
          lib.lookupFunction<_VoidCall2Native, _VoidCall2Dart>(
        'tg_bridge_resend_cloud_email',
      );
      _resetCloudPassword =
          lib.lookupFunction<_Int32CallNative, _Int32CallDart>(
        'tg_bridge_reset_cloud_password',
      );
      _loadPasscodeState =
          lib.lookupFunction<_VoidCall2Native, _VoidCall2Dart>(
        'tg_bridge_load_passcode_state',
      );
      _setLocalPasscode =
          lib.lookupFunction<_SetCoreSettingNative, _SetCoreSettingDart>(
        'tg_bridge_set_local_passcode',
      );
      _lockPasscode = lib.lookupFunction<_VoidCall2Native, _VoidCall2Dart>(
        'tg_bridge_lock_passcode',
      );
      _unlockPasscode = lib.lookupFunction<_SetSearchNative, _SetSearchDart>(
        'tg_bridge_unlock_passcode',
      );
      _authStartQr = lib.lookupFunction<_VoidCall2Native, _VoidCall2Dart>(
        'tg_bridge_auth_start_qr',
      );
      _authSendPhone = lib.lookupFunction<_SetSearchNative, _SetSearchDart>(
        'tg_bridge_auth_send_phone',
      );
      _authSendCode = lib.lookupFunction<_SetSearchNative, _SetSearchDart>(
        'tg_bridge_auth_send_code',
      );
      _authResendCode = lib.lookupFunction<_VoidCall2Native, _VoidCall2Dart>(
        'tg_bridge_auth_resend_code',
      );
      _authSendPassword = lib.lookupFunction<_SetSearchNative, _SetSearchDart>(
        'tg_bridge_auth_send_password',
      );
      _authCancel = lib.lookupFunction<_VoidCall2Native, _VoidCall2Dart>(
        'tg_bridge_auth_cancel',
      );
      _loadStickerManager =
          lib.lookupFunction<_VoidCall2Native, _VoidCall2Dart>(
        'tg_bridge_load_sticker_manager',
      );
      _stickerSetAction = lib.lookupFunction<_SetSearchNative, _SetSearchDart>(
        'tg_bridge_sticker_set_action',
      );
      _addContact = lib.lookupFunction<_SetSearchNative, _SetSearchDart>(
        'tg_bridge_add_contact',
      );
      _createForumTopic =
          lib.lookupFunction<_CreateTopicNative, _CreateTopicDart>(
        'tg_bridge_create_forum_topic',
      );
      _editForumTopic = lib.lookupFunction<_EditTopicNative, _EditTopicDart>(
        'tg_bridge_edit_forum_topic',
      );
      _pinForumTopic = lib.lookupFunction<_PinTopicNative, _PinTopicDart>(
        'tg_bridge_pin_forum_topic',
      );
      _deleteForumTopic = lib.lookupFunction<_PairInt64Native, _PairInt64Dart>(
        'tg_bridge_delete_forum_topic',
      );
      _loadChatAdmin = lib.lookupFunction<_Int64CallNative, _Int64CallDart>(
        'tg_bridge_load_chat_admin',
      );
      _updateChatAdmin = lib.lookupFunction<_SetSearchNative, _SetSearchDart>(
        'tg_bridge_update_chat_admin',
      );
      _loadChatParticipants = lib.lookupFunction<_LoadParticipantsNative,
          _LoadParticipantsDart>(
        'tg_bridge_load_chat_participants',
      );
      _createPoll = lib.lookupFunction<_SetSearchNative, _SetSearchDart>(
        'tg_bridge_create_poll',
      );
      _votePoll = lib.lookupFunction<_VotePollNative, _VotePollDart>(
        'tg_bridge_vote_poll',
      );
      _closePoll = lib.lookupFunction<_PairInt64Native, _PairInt64Dart>(
        'tg_bridge_close_poll',
      );
      _reloadPoll = lib.lookupFunction<_PairInt64Native, _PairInt64Dart>(
        'tg_bridge_reload_poll',
      );
      _loadScheduled = lib.lookupFunction<_Int64CallNative, _Int64CallDart>(
        'tg_bridge_load_scheduled',
      );
      _sendScheduledNow = lib.lookupFunction<_PairInt64Native, _PairInt64Dart>(
        'tg_bridge_send_scheduled_now',
      );
      _deleteScheduled = lib.lookupFunction<_PairInt64Native, _PairInt64Dart>(
        'tg_bridge_delete_scheduled',
      );
      _sendScheduledText =
          lib.lookupFunction<_SendScheduledTextNative, _SendScheduledTextDart>(
        'tg_bridge_send_scheduled_text',
      );
      _saveDraft = lib.lookupFunction<_SaveDraftNative, _SaveDraftDart>(
        'tg_bridge_save_draft',
      );
      _loadStories = lib.lookupFunction<_Int32CallNative, _Int32CallDart>(
        'tg_bridge_load_stories',
      );
      _openPeerStories = lib.lookupFunction<_Int64CallNative, _Int64CallDart>(
        'tg_bridge_open_peer_stories',
      );
      _markStoryRead = lib.lookupFunction<_Int64Int32Native, _Int64Int32Dart>(
        'tg_bridge_mark_story_read',
      );
      _reactStory = lib.lookupFunction<_ReactStoryNative, _ReactStoryDart>(
        'tg_bridge_react_story',
      );
      _requestStoryMedia =
          lib.lookupFunction<_Int64Int32Native, _Int64Int32Dart>(
        'tg_bridge_request_story_media',
      );
      _loadMediaDevices =
          lib.lookupFunction<_VoidCall2Native, _VoidCall2Dart>(
        'tg_bridge_load_media_devices',
      );
      _setMediaDevice =
          lib.lookupFunction<_SetCoreSettingNative, _SetCoreSettingDart>(
        'tg_bridge_set_media_device',
      );
      _callToggleCamera = lib.lookupFunction<_Int32CallNative, _Int32CallDart>(
        'tg_bridge_call_toggle_camera',
      );
      _callSetVolume = lib.lookupFunction<_Int32CallNative, _Int32CallDart>(
        'tg_bridge_call_set_volume',
      );
      _joinGroupCall = lib.lookupFunction<_Int64CallNative, _Int64CallDart>(
        'tg_bridge_join_group_call',
      );
      _groupCallAction = lib.lookupFunction<_SetSearchNative, _SetSearchDart>(
        'tg_bridge_group_call_action',
      );
      _loadPremiumStars =
          lib.lookupFunction<_VoidCall2Native, _VoidCall2Dart>(
        'tg_bridge_load_premium_stars',
      );
      _loadStarGifts = lib.lookupFunction<_Int64CallNative, _Int64CallDart>(
        'tg_bridge_load_star_gifts',
      );
      _loadBoosts = lib.lookupFunction<_Int64CallNative, _Int64CallDart>(
        'tg_bridge_load_boosts',
      );
      _applyBoost = lib.lookupFunction<_ApplyBoostNative, _ApplyBoostDart>(
        'tg_bridge_apply_boost',
      );
      _globalSearchTabbed = lib.lookupFunction<
          _GlobalSearchTabbedNative, _GlobalSearchTabbedDart>(
        'tg_bridge_global_search_tabbed',
      );
      _exportChat = lib.lookupFunction<_ExportChatNative, _ExportChatDart>(
        'tg_bridge_export_chat',
      );
      _cancelExportChat =
          lib.lookupFunction<_VoidCall2Native, _VoidCall2Dart>(
        'tg_bridge_cancel_export_chat',
      );
      _openWebApp = lib.lookupFunction<_OpenWebAppNative, _OpenWebAppDart>(
        'tg_bridge_open_webapp',
      );
      _openMainWebApp =
          lib.lookupFunction<_OpenMainWebAppNative, _OpenMainWebAppDart>(
        'tg_bridge_open_main_webapp',
      );
      _jumpToMessage = lib.lookupFunction<_PairInt64Native, _PairInt64Dart>(
        'tg_bridge_jump_to_message',
      );
      _loadNewerMessages =
          lib.lookupFunction<_Int64CallNative, _Int64CallDart>(
        'tg_bridge_load_newer_messages',
      );
      _loadPinnedMessages =
          lib.lookupFunction<_Int64CallNative, _Int64CallDart>(
        'tg_bridge_load_pinned_messages',
      );
      _pinDialog = lib.lookupFunction<_Int64Int32Native, _Int64Int32Dart>(
        'tg_bridge_pin_dialog',
      );
      _archiveDialog = lib.lookupFunction<_Int64Int32Native, _Int64Int32Dart>(
        'tg_bridge_archive_dialog',
      );
      _markDialogUnread =
          lib.lookupFunction<_Int64Int32Native, _Int64Int32Dart>(
        'tg_bridge_mark_dialog_unread',
      );
      _clearChatHistory =
          lib.lookupFunction<_Int64Int32Native, _Int64Int32Dart>(
        'tg_bridge_clear_chat_history',
      );
      _deleteOrLeaveChat =
          lib.lookupFunction<_Int64Int32Native, _Int64Int32Dart>(
        'tg_bridge_delete_or_leave_chat',
      );
      _joinPeer = lib.lookupFunction<_Int64CallNative, _Int64CallDart>(
        'tg_bridge_join_peer',
      );
      _resolveUsername = lib.lookupFunction<_SetSearchNative, _SetSearchDart>(
        'tg_bridge_resolve_username',
      );
      _pressCallbackButton =
          lib.lookupFunction<_EditMessageNative, _EditMessageDart>(
        'tg_bridge_press_callback_button',
      );
      _openDiscussion = lib.lookupFunction<_PairInt64Native, _PairInt64Dart>(
        'tg_bridge_open_discussion',
      );
      _sendAlbum = lib.lookupFunction<_SendFileNative, _SendFileDart>(
        'tg_bridge_send_album',
      );
      try {
        _loadPeerInfo = lib.lookupFunction<_Uint64CallNative, _Uint64CallDart>(
          'tg_bridge_load_peer_info',
        );
        _loadCommonGroups =
            lib.lookupFunction<_Uint64CallNative, _Uint64CallDart>(
          'tg_bridge_load_common_groups',
        );
        _encodeQr = lib.lookupFunction<_SetSearchNative, _SetSearchDart>(
          'tg_bridge_encode_qr',
        );
      } on Object {
        // Optional until native bridge binary is rebuilt with these symbols.
      }
      _bindOptionalSymbols(lib);

      final initResult = initApi(NativeApi.initializeApiDLData);
      if (initResult != 0) {
        return;
      }

      _receivePort = ReceivePort();
      _receiveSub = _receivePort!.listen(_handleMessage);
      registerPort(_receivePort!.sendPort.nativePort);
      _connected = true;
    } on Object {
      _connected = false;
    }
  }
}
