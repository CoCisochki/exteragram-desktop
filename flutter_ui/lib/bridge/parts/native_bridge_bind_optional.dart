part of '../native_bridge.dart';

mixin _NativeBridgeBindOptional on _NativeBridgeBase {
  @override
  void _bindOptionalSymbols(DynamicLibrary lib) {
    T? tryLookup<T extends Function>(
      T Function(String) lookup,
      String name,
    ) {
      try {
        return lookup(name);
      } on Object {
        return null;
      }
    }

    _loadAvailableReactions = tryLookup(
      (n) => lib.lookupFunction<_Uint64CallNative, _Uint64CallDart>(n),
      'tg_bridge_load_available_reactions',
    );
    _forwardMessagesBatch = tryLookup(
      (n) => lib.lookupFunction<_ForwardMessagesBatchNative,
          _ForwardMessagesBatchDart>(n),
      'tg_bridge_forward_messages_batch',
    );
    _loadStarGiftCatalog = tryLookup(
      (n) => lib.lookupFunction<_VoidCall2Native, _VoidCall2Dart>(n),
      'tg_bridge_load_star_gift_catalog',
    );
    _sendStarGift = tryLookup(
      (n) => lib.lookupFunction<_SendStarGiftNative, _SendStarGiftDart>(n),
      'tg_bridge_send_star_gift',
    );
    _manageStarGift = tryLookup(
      (n) => lib.lookupFunction<_ManageStarGiftNative, _ManageStarGiftDart>(n),
      'tg_bridge_manage_star_gift',
    );
    _loadWalletState = tryLookup(
      (n) => lib.lookupFunction<_VoidCall2Native, _VoidCall2Dart>(n),
      'tg_bridge_load_wallet_state',
    );
    _walletEstimateFee = tryLookup(
      (n) => lib.lookupFunction<_WalletTxNative, _WalletTxDart>(n),
      'tg_bridge_wallet_estimate_fee',
    );
    _walletSend = tryLookup(
      (n) => lib.lookupFunction<_WalletTxNative, _WalletTxDart>(n),
      'tg_bridge_wallet_send',
    );
    _openNativeWallet = tryLookup(
      (n) => lib.lookupFunction<_VoidCall2Native, _VoidCall2Dart>(n),
      'tg_bridge_open_native_wallet',
    );
    _videoViewerOpen = tryLookup(
      (n) => lib.lookupFunction<_VideoViewerOpenNative, _VideoViewerOpenDart>(n),
      'tg_bridge_video_viewer_open',
    );
    _videoViewerControl = tryLookup(
      (n) => lib
          .lookupFunction<_VideoViewerControlNative, _VideoViewerControlDart>(
              n),
      'tg_bridge_video_viewer_control',
    );
    _playerSetSpeed = tryLookup(
      (n) => lib.lookupFunction<_DoubleCallNative, _DoubleCallDart>(n),
      'tg_bridge_player_set_speed',
    );
    _playerNextPrev = tryLookup(
      (n) => lib.lookupFunction<_Int32CallNative, _Int32CallDart>(n),
      'tg_bridge_player_next_prev',
    );
    _transcribeVoice = tryLookup(
      (n) => lib.lookupFunction<_Uint64Int64Native, _Uint64Int64Dart>(n),
      'tg_bridge_transcribe_voice',
    );
    _sendMediaAdvanced = tryLookup(
      (n) =>
          lib.lookupFunction<_SendMediaAdvancedNative, _SendMediaAdvancedDart>(
              n),
      'tg_bridge_send_media_advanced',
    );
    _sendMessageEx = tryLookup(
      (n) => lib.lookupFunction<_SendMessageExNative, _SendMessageExDart>(n),
      'tg_bridge_send_message_ex',
    );
    _toggleTodoItem = tryLookup(
      (n) => lib.lookupFunction<_ToggleTodoItemNative, _ToggleTodoItemDart>(n),
      'tg_bridge_toggle_todo_item',
    );
    _loadPollVoters = tryLookup(
      (n) => lib.lookupFunction<_LoadPollVotersNative, _LoadPollVotersDart>(n),
      'tg_bridge_load_poll_voters',
    );
    _unlockPaidMedia = tryLookup(
      (n) => lib.lookupFunction<_Uint64Int64Native, _Uint64Int64Dart>(n),
      'tg_bridge_unlock_paid_media',
    );
    _queryInlineBot = tryLookup(
      (n) => lib.lookupFunction<_QueryInlineBotNative, _QueryInlineBotDart>(n),
      'tg_bridge_query_inline_bot',
    );
    _sendInlineResult = tryLookup(
      (n) =>
          lib.lookupFunction<_SendInlineResultNative, _SendInlineResultDart>(n),
      'tg_bridge_send_inline_result',
    );
    _searchChatMessagesEx = tryLookup(
      (n) => lib.lookupFunction<_SearchChatMessagesExNative,
          _SearchChatMessagesExDart>(n),
      'tg_bridge_search_chat_messages_ex',
    );
    _translateChat = tryLookup(
      (n) => lib.lookupFunction<_TranslateChatNative, _TranslateChatDart>(n),
      'tg_bridge_translate_chat',
    );
    _pinDialogInFolder = tryLookup(
      (n) =>
          lib.lookupFunction<_PinDialogInFolderNative, _PinDialogInFolderDart>(
              n),
      'tg_bridge_pin_dialog_in_folder',
    );
    _reorderFolders = tryLookup(
      (n) => lib.lookupFunction<_SetSearchNative, _SetSearchDart>(n),
      'tg_bridge_reorder_folders',
    );
    _exportFolderLink = tryLookup(
      (n) =>
          lib.lookupFunction<_ExportFolderLinkNative, _ExportFolderLinkDart>(n),
      'tg_bridge_export_folder_link',
    );
    _checkFolderLink = tryLookup(
      (n) => lib.lookupFunction<_SetSearchNative, _SetSearchDart>(n),
      'tg_bridge_check_folder_link',
    );
    _joinFolderLink = tryLookup(
      (n) => lib.lookupFunction<_SetSearchNative, _SetSearchDart>(n),
      'tg_bridge_join_folder_link',
    );
    _loadSavedSublists = tryLookup(
      (n) => lib.lookupFunction<_VoidCall2Native, _VoidCall2Dart>(n),
      'tg_bridge_load_saved_sublists',
    );
    _setArchiveAndMute = tryLookup(
      (n) => lib.lookupFunction<_BoolCallNative, _BoolCallDart>(n),
      'tg_bridge_set_archive_and_mute',
    );
    _loadScreenSources = tryLookup(
      (n) => lib.lookupFunction<_VoidCall2Native, _VoidCall2Dart>(n),
      'tg_bridge_load_screen_sources',
    );
    _callToggleScreenShare = tryLookup(
      (n) => lib.lookupFunction<_Int32PtrUtf8Native, _Int32PtrUtf8Dart>(n),
      'tg_bridge_call_toggle_screen_share',
    );
    _loadCallHistory = tryLookup(
      (n) => lib.lookupFunction<_PairInt32Native, _PairInt32Dart>(n),
      'tg_bridge_load_call_history',
    );
    _setCallAudioPrefs = tryLookup(
      (n) => lib.lookupFunction<_PairInt32Native, _PairInt32Dart>(n),
      'tg_bridge_set_call_audio_prefs',
    );
    _storyVideoControl = tryLookup(
      (n) => lib
          .lookupFunction<_StoryVideoControlNative, _StoryVideoControlDart>(n),
      'tg_bridge_story_video_control',
    );
    _loadStoryArchive = tryLookup(
      (n) => lib.lookupFunction<_Int64Int32Native, _Int64Int32Dart>(n),
      'tg_bridge_load_story_archive',
    );
    _activateStoryStealth = tryLookup(
      (n) => lib.lookupFunction<_VoidCall2Native, _VoidCall2Dart>(n),
      'tg_bridge_activate_story_stealth',
    );
    _loadStoryViews = tryLookup(
      (n) => lib.lookupFunction<_ReactStoryNative, _ReactStoryDart>(n),
      'tg_bridge_load_story_views',
    );
    _replyStory = tryLookup(
      (n) => lib.lookupFunction<_ReactStoryNative, _ReactStoryDart>(n),
      'tg_bridge_reply_story',
    );
    _sendStory = tryLookup(
      (n) => lib.lookupFunction<_SetSearchNative, _SetSearchDart>(n),
      'tg_bridge_send_story',
    );
    _storyAction = tryLookup(
      (n) => lib.lookupFunction<_ReactStoryNative, _ReactStoryDart>(n),
      'tg_bridge_story_action',
    );
    _loadAdminLog = tryLookup(
      (n) => lib.lookupFunction<_LoadAdminLogNative, _LoadAdminLogDart>(n),
      'tg_bridge_load_admin_log',
    );
    _loadJoinRequests = tryLookup(
      (n) =>
          lib.lookupFunction<_LoadParticipantsNative, _LoadParticipantsDart>(n),
      'tg_bridge_load_join_requests',
    );
    _processJoinRequest = tryLookup(
      (n) => lib.lookupFunction<_ProcessJoinRequestNative,
          _ProcessJoinRequestDart>(n),
      'tg_bridge_process_join_request',
    );
    _loadForumDefaultIcons = tryLookup(
      (n) => lib.lookupFunction<_VoidCall2Native, _VoidCall2Dart>(n),
      'tg_bridge_load_forum_default_icons',
    );
    _loadSimilarChannels = tryLookup(
      (n) => lib.lookupFunction<_Int64CallNative, _Int64CallDart>(n),
      'tg_bridge_load_similar_channels',
    );
    _loadChannelStats = tryLookup(
      (n) => lib.lookupFunction<_Int64CallNative, _Int64CallDart>(n),
      'tg_bridge_load_channel_stats',
    );
    _sendWebAppData = tryLookup(
      (n) =>
          lib.lookupFunction<_LoadParticipantsNative, _LoadParticipantsDart>(n),
      'tg_bridge_send_webapp_data',
    );
    _openWebAppInvoice = tryLookup(
      (n) => lib.lookupFunction<_SetSearchNative, _SetSearchDart>(n),
      'tg_bridge_open_webapp_invoice',
    );
    _walletAction = tryLookup(
      (n) => lib.lookupFunction<_SetSearchNative, _SetSearchDart>(n),
      'tg_bridge_wallet_action',
    );
    _loadResaleStarGifts = tryLookup(
      (n) => lib.lookupFunction<_LoadResaleStarGiftsNative,
          _LoadResaleStarGiftsDart>(n),
      'tg_bridge_load_resale_star_gifts',
    );
    _buyResaleStarGift = tryLookup(
      (n) =>
          lib.lookupFunction<_BuyResaleStarGiftNative, _BuyResaleStarGiftDart>(
              n),
      'tg_bridge_buy_resale_star_gift',
    );
    _updateStarGiftPrice = tryLookup(
      (n) => lib.lookupFunction<_UpdateStarGiftPriceNative,
          _UpdateStarGiftPriceDart>(n),
      'tg_bridge_update_star_gift_price',
    );
    _loadStarGiftUpgradePreview = tryLookup(
      (n) => lib.lookupFunction<_Uint64CallNative, _Uint64CallDart>(n),
      'tg_bridge_load_star_gift_upgrade_preview',
    );
    _upgradeStarGift = tryLookup(
      (n) =>
          lib.lookupFunction<_UpgradeStarGiftNative, _UpgradeStarGiftDart>(n),
      'tg_bridge_upgrade_star_gift',
    );
    _transferStarGift = tryLookup(
      (n) =>
          lib.lookupFunction<_TransferStarGiftNative, _TransferStarGiftDart>(n),
      'tg_bridge_transfer_star_gift',
    );
    _starGiftAuction = tryLookup(
      (n) => lib.lookupFunction<_SetSearchNative, _SetSearchDart>(n),
      'tg_bridge_star_gift_auction',
    );
    _starGiftOffer = tryLookup(
      (n) => lib.lookupFunction<_SetSearchNative, _SetSearchDart>(n),
      'tg_bridge_star_gift_offer',
    );
    _starGiftCraft = tryLookup(
      (n) => lib.lookupFunction<_SetSearchNative, _SetSearchDart>(n),
      'tg_bridge_star_gift_craft',
    );
    _starGiftCollections = tryLookup(
      (n) => lib.lookupFunction<_SetSearchNative, _SetSearchDart>(n),
      'tg_bridge_star_gift_collections',
    );
    _wearStarGift = tryLookup(
      (n) => lib.lookupFunction<_WearStarGiftNative, _WearStarGiftDart>(n),
      'tg_bridge_wear_star_gift',
    );
    _loadPremiumGiftOptions = tryLookup(
      (n) => lib.lookupFunction<_Int64CallNative, _Int64CallDart>(n),
      'tg_bridge_load_premium_gift_options',
    );
    _giftPremiumStars = tryLookup(
      (n) =>
          lib.lookupFunction<_GiftPremiumStarsNative, _GiftPremiumStarsDart>(n),
      'tg_bridge_gift_premium_stars',
    );
    _giftCodeAction = tryLookup(
      (n) => lib.lookupFunction<_SetSearchInt32Native, _SetSearchInt32Dart>(n),
      'tg_bridge_gift_code_action',
    );
    _loadGiveawayInfo = tryLookup(
      (n) => lib.lookupFunction<_PairInt64Native, _PairInt64Dart>(n),
      'tg_bridge_load_giveaway_info',
    );
    _loadStarsOptions = tryLookup(
      (n) => lib.lookupFunction<_Int64CallNative, _Int64CallDart>(n),
      'tg_bridge_load_stars_options',
    );
    _loadStarsRevenue = tryLookup(
      (n) => lib.lookupFunction<_Int64Int32Native, _Int64Int32Dart>(n),
      'tg_bridge_load_stars_revenue',
    );
    _withdrawStarsRevenue = tryLookup(
      (n) => lib.lookupFunction<_WithdrawStarsRevenueNative,
          _WithdrawStarsRevenueDart>(n),
      'tg_bridge_withdraw_stars_revenue',
    );
    _starsSubscriptions = tryLookup(
      (n) => lib.lookupFunction<_SetSearchNative, _SetSearchDart>(n),
      'tg_bridge_stars_subscriptions',
    );
    _paymentAction = tryLookup(
      (n) => lib.lookupFunction<_SetSearchNative, _SetSearchDart>(n),
      'tg_bridge_payment_action',
    );
    _paidReactionAction = tryLookup(
      (n) => lib.lookupFunction<_SetSearchNative, _SetSearchDart>(n),
      'tg_bridge_paid_reaction_action',
    );

    // Wave D bindings
    _loadInstantView = tryLookup(
      (n) => lib.lookupFunction<_PtrUtf8Int64Native, _PtrUtf8Int64Dart>(n),
      'tg_bridge_load_instant_view',
    );
    _exportAction = tryLookup(
      (n) => lib.lookupFunction<_SetSearchNative, _SetSearchDart>(n),
      'tg_bridge_export_action',
    );
    _pasteClipboardRich = tryLookup(
      (n) => lib.lookupFunction<_VoidCall2Native, _VoidCall2Dart>(n),
      'tg_bridge_paste_clipboard_rich',
    );
    _storageAction = tryLookup(
      (n) => lib.lookupFunction<_SetSearchNative, _SetSearchDart>(n),
      'tg_bridge_storage_action',
    );
    _proxyAction = tryLookup(
      (n) => lib.lookupFunction<_SetSearchNative, _SetSearchDart>(n),
      'tg_bridge_proxy_action',
    );
    _setAutoLock = tryLookup(
      (n) => lib.lookupFunction<_Int32CallNative, _Int32CallDart>(n),
      'tg_bridge_set_auto_lock',
    );
    _cloudPasswordExtra = tryLookup(
      (n) => lib.lookupFunction<_SetSearchNative, _SetSearchDart>(n),
      'tg_bridge_cloud_password_extra',
    );
    _loadWebsites = tryLookup(
      (n) => lib.lookupFunction<_VoidCall2Native, _VoidCall2Dart>(n),
      'tg_bridge_load_websites',
    );
    _terminateWebsite = tryLookup(
      (n) => lib.lookupFunction<_Uint64Int32Native, _Uint64Int32Dart>(n),
      'tg_bridge_terminate_website',
    );
    _sensitiveContentAction = tryLookup(
      (n) => lib.lookupFunction<_PairInt32Native, _PairInt32Dart>(n),
      'tg_bridge_sensitive_content',
    );
    _globalPrivacyAction = tryLookup(
      (n) => lib.lookupFunction<_SetSearchNative, _SetSearchDart>(n),
      'tg_bridge_global_privacy_action',
    );
    _passkeysAction = tryLookup(
      (n) => lib.lookupFunction<_SetSearchNative, _SetSearchDart>(n),
      'tg_bridge_passkeys_action',
    );
    _businessAction = tryLookup(
      (n) => lib.lookupFunction<_SetSearchNative, _SetSearchDart>(n),
      'tg_bridge_business_action',
    );
    _spellcheckAction = tryLookup(
      (n) => lib.lookupFunction<_SetSearchNative, _SetSearchDart>(n),
      'tg_bridge_spellcheck_action',
    );
    _hotkeysAction = tryLookup(
      (n) => lib.lookupFunction<_SetSearchNative, _SetSearchDart>(n),
      'tg_bridge_hotkeys_action',
    );
    _ayuDbAction = tryLookup(
      (n) => lib.lookupFunction<_SetSearchNative, _SetSearchDart>(n),
      'tg_bridge_ayu_db_action',
    );
    _setDownloadBoost = tryLookup(
      (n) => lib.lookupFunction<_Int32CallNative, _Int32CallDart>(n),
      'tg_bridge_set_download_boost',
    );
    _pickSavePath = tryLookup(
      (n) => lib.lookupFunction<_Int64PtrUtf8Native, _Int64PtrUtf8Dart>(n),
      'tg_bridge_pick_save_path',
    );
    _saveMediaToPath = tryLookup(
      (n) => lib.lookupFunction<_EditMessageNative, _EditMessageDart>(n),
      'tg_bridge_save_media_to_path',
    );
    _readTextFile = tryLookup(
      (n) => lib.lookupFunction<_Int64PtrUtf8Native, _Int64PtrUtf8Dart>(n),
      'tg_bridge_read_text_file',
    );
    _writeTextFile = tryLookup(
      (n) =>
          lib.lookupFunction<_Int64TwoPtrUtf8Native, _Int64TwoPtrUtf8Dart>(n),
      'tg_bridge_write_text_file',
    );

    // Phase 2 bindings
    _loadMessageReactionsList = tryLookup(
      (n) => lib.lookupFunction<_LoadMessageReactionsListNative,
          _LoadMessageReactionsListDart>(n),
      'tg_bridge_load_message_reactions_list',
    );
    _loadStickerSetPreview = tryLookup(
      (n) => lib.lookupFunction<_LoadStickerSetPreviewNative,
          _LoadStickerSetPreviewDart>(n),
      'tg_bridge_load_sticker_set_preview',
    );
    _toggleStickerSetInstalled = tryLookup(
      (n) => lib.lookupFunction<_ToggleStickerSetInstalledNative,
          _ToggleStickerSetInstalledDart>(n),
      'tg_bridge_toggle_sticker_set_installed',
    );
    _searchStickerSets = tryLookup(
      (n) => lib.lookupFunction<_SetSearchNative, _SetSearchDart>(n),
      'tg_bridge_search_sticker_sets',
    );
    _loadAvailableEffects = tryLookup(
      (n) => lib.lookupFunction<_VoidCall2Native, _VoidCall2Dart>(n),
      'tg_bridge_load_available_effects',
    );
    _sendMessageWithEffect = tryLookup(
      (n) => lib.lookupFunction<_SendMessageWithEffectNative,
          _SendMessageWithEffectDart>(n),
      'tg_bridge_send_message_with_effect',
    );
    _loadSavedReactionTags = tryLookup(
      (n) => lib.lookupFunction<_Uint64CallNative, _Uint64CallDart>(n),
      'tg_bridge_load_saved_reaction_tags',
    );
    _searchSavedByTag = tryLookup(
      (n) =>
          lib.lookupFunction<_SearchSavedByTagNative, _SearchSavedByTagDart>(n),
      'tg_bridge_search_saved_by_tag',
    );
    _toggleFavedSticker = tryLookup(
      (n) => lib.lookupFunction<_Uint64Int32Native, _Uint64Int32Dart>(n),
      'tg_bridge_toggle_faved_sticker',
    );
    _saveMediaBatch = tryLookup(
      (n) => lib.lookupFunction<_SaveMediaBatchNative, _SaveMediaBatchDart>(n),
      'tg_bridge_save_media_batch',
    );

    // Phase 3 bindings
    _accountProfileAction = tryLookup(
      (n) => lib.lookupFunction<_SetSearchNative, _SetSearchDart>(n),
      'tg_bridge_account_profile_action',
    );
    _peerNotifyAction = tryLookup(
      (n) => lib.lookupFunction<_SetSearchNative, _SetSearchDart>(n),
      'tg_bridge_peer_notify_action',
    );
    _ringtonesAction = tryLookup(
      (n) => lib.lookupFunction<_SetSearchNative, _SetSearchDart>(n),
      'tg_bridge_ringtones_action',
    );
    _sessionSettingsAction = tryLookup(
      (n) => lib.lookupFunction<_SetSearchNative, _SetSearchDart>(n),
      'tg_bridge_session_settings_action',
    );
    _repostStory = tryLookup(
      (n) => lib.lookupFunction<_RepostStoryNative, _RepostStoryDart>(n),
      'tg_bridge_repost_story',
    );

    // Overhaul bindings
    _loadStarsTransactions = tryLookup(
      (n) => lib.lookupFunction<_TwoPtrUtf8Native, _TwoPtrUtf8Dart>(n),
      'tg_bridge_load_stars_transactions',
    );
    _loadAffiliatePrograms = tryLookup(
      (n) => lib.lookupFunction<_TwoPtrUtf8Native, _TwoPtrUtf8Dart>(n),
      'tg_bridge_load_affiliate_programs',
    );
    _sendAsAction = tryLookup(
      (n) => lib.lookupFunction<_SetSearchNative, _SetSearchDart>(n),
      'tg_bridge_send_as_action',
    );
    _messageExtraAction = tryLookup(
      (n) => lib.lookupFunction<_SetSearchNative, _SetSearchDart>(n),
      'tg_bridge_message_extra_action',
    );
    _loadStarGiftsPaged = tryLookup(
      (n) => lib.lookupFunction<_LoadStarGiftsPagedNative,
          _LoadStarGiftsPagedDart>(n),
      'tg_bridge_load_star_gifts_paged',
    );
    _resolveUsernameInfo = tryLookup(
      (n) => lib.lookupFunction<_SetSearchNative, _SetSearchDart>(n),
      'tg_bridge_resolve_username_info',
    );
    _markFolderRead = tryLookup(
      (n) => lib.lookupFunction<_SelectFolderNative, _SelectFolderDart>(n),
      'tg_bridge_mark_folder_read',
    );
  }
}
