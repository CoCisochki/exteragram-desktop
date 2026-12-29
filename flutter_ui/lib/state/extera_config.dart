import 'dart:convert';
import 'dart:io';

import '../models/chat_models.dart';
import '../theme/extera_theme.dart';
import 'controllers/performance_controller.dart';

enum ActionBarTitleMode { appName, firstName, username, chats }

enum TabStyle { rounded, chips, pills, textOnly, defaultStyle }

class ExteraConfig {
  const ExteraConfig({
    required this.themeMode,
    required this.monetSeedIndex,
    required this.showWindowButtons,
    required this.dividerStyle,
    required this.glassOutlineStyle,
    required this.glassSurfaceStyle,
    required this.headerBlurStyle,
    required this.chatHeaderStyle,
    required this.showWallpaperPattern,
    required this.wallpaperPatternIntensity,
    required this.wallpaperPresetId,
    required this.customWallpaperPath,
    required this.iconPack,
    required this.settingsIconStyle,
    required this.profileActionsStyle,
    required this.drawerBlur,
    required this.showChatTypeIcons,
    required this.photoBorder,
    required this.newLoadingStyle,
    required this.newSliderStyle,
    required this.tabIcons,
    required this.tabCounterMode,
    required this.hideAllChats,
    required this.useThreeLinesLayout,
    required this.senderMiniAvatars,
    required this.selectedRowStyle,
    required this.avatarCorners,
    required this.sectionRadius,
    required this.sectionsSeparatedHeaders,
    required this.hideDialogsSearchBar,
    required this.showStories,
    required this.dialogsWidth,
    required this.hideArchiveFolder,
    required this.showChatHeaderAvatar,
    required this.centerTitle,
    required this.bubbleRadius,
    required this.removeMessageTail,
    required this.wideChat,
    required this.desktopLeftAlign,
    required this.replaceEditedWithIcon,
    required this.doubleTapAction,
    required this.messageMenuStyle,
    required this.elevatedMessageMenu,
    required this.groupMessageMenu,
    required this.replyColors,
    required this.replyBackground,
    required this.stickerShape,
    required this.stickerSize,
    required this.stickerTimeMode,
    required this.composerStyle,
    required this.squareFab,
    required this.md3Controls,
    required this.fontMode,
    required this.messageFontSize,
    required this.transitionMode,
    required this.showIdMode,
    required this.hidePhoneNumber,
    required this.disableNumberRounding,
    required this.formatTimeWithSeconds,
    required this.drawerItems,
    required this.hiddenDrawerItems,
    required this.ayuSaveDeletedMessages,
    required this.ayuSaveDeletedMedia,
    required this.ayuMediaCacheAuto,
    required this.ayuMediaCacheAutoGroups,
    required this.ayuMediaQuotaMb,
    required this.ayuSaveEditHistory,
    required this.ayuGhostEnabled,
    required this.ayuDontReadMessages,
    required this.ayuReadOnSendReply,
    required this.ayuDontSendTyping,
    required this.ayuDontSendOnline,
    required this.ayuOfflineAfterSend,
    required this.ayuRegexFilters,
    required this.ayuStreamerMode,
    required this.ayuDontReadStories,
    required this.ayuDontIncrementViews,
    required this.perChatWallpapers,
    required this.customThemeName,
    required this.customThemeColors,
    required this.downloadBoostLevel,
    required this.swipeRightAction,
    required this.swipeChatAction,
    required this.actionBarTitle,
    required this.tabStyle,
    required this.forceSnowflakes,
    required this.singleCornerRadius,
    required this.recentEmojis,
    required this.recentCustomEmojis,
    required this.emojiSkinTones,
    required this.inlineCurrencyEnabled,
    required this.inlineDefaultCurrency,
    required this.inlineHighlightMessages,
    required this.filterZalgo,
    required this.hideKeyboardOnScroll,
    required this.interfaceScale,
    required this.disableNotificationDelay,
    required this.performanceTier,
    required this.translationProvider,
    required this.targetLanguage,
    required this.doNotTranslate,
    required this.inAppVibration,
    required this.uploadSpeedBoost,
    required this.customSaveFolder,
    required this.relativeLastSeen,
    required this.showIdAndDc,
    required this.idFormatApi,
    required this.disableUnarchiveSwipe,
    required this.pillStack,
    required this.gooeyAvatarAnimation,
    required this.customThemesInChats,
    required this.hideFloatingButton,
    required this.hideStatusInHeader,
    required this.alwaysSendInHd,
    required this.hideSendAsButton,
    required this.addCommaAfterMention,
    required this.disableGreetingSticker,
    required this.runWidgetsAutomatically,
    required this.quickAdminShortcuts,
    required this.widePosts,
    required this.quickSwipeTransition,
    required this.inlineResults,
    required this.videoDoubleTapSkipSec,
    required this.preferOriginalQuality,
    required this.swipeToPip,
    required this.autoPauseOnMinimize,
    required this.cameraRememberLast,
    required this.cameraZoomSlider,
    required this.cameraStaticZoom,
  });

  factory ExteraConfig.defaults() {
    return ExteraConfig(
      themeMode: ExteraThemeMode.darkBlue,
      monetSeedIndex: 0,
      showWindowButtons: !Platform.isLinux,
      dividerStyle: DividerStyle.line,
      glassOutlineStyle: GlassOutlineStyle.glare,
      glassSurfaceStyle: GlassSurfaceStyle.frosted,
      headerBlurStyle: HeaderBlurStyle.progressive,
      chatHeaderStyle: ChatHeaderStyle.floatingPills,
      showWallpaperPattern: true,
      wallpaperPatternIntensity: 0.28,
      wallpaperPresetId: 0,
      customWallpaperPath: '',
      iconPack: IconPack.solar,
      settingsIconStyle: SettingsIconStyle.classicSquircle,
      profileActionsStyle: ProfileActionsStyle.m3Expressive,
      drawerBlur: true,
      showChatTypeIcons: false,
      photoBorder: false,
      newLoadingStyle: true,
      newSliderStyle: true,
      tabIcons: TabIconsMode.iconsAndTitles,
      tabCounterMode: TabCounterMode.unmuted,
      hideAllChats: false,
      useThreeLinesLayout: false,
      senderMiniAvatars: true,
      selectedRowStyle: SelectedRowStyle.exteraSoft,
      avatarCorners: 28.0,
      sectionRadius: 20.0,
      sectionsSeparatedHeaders: true,
      hideDialogsSearchBar: false,
      showStories: true,
      dialogsWidth: 310.0,
      hideArchiveFolder: false,
      showChatHeaderAvatar: true,
      centerTitle: false,
      bubbleRadius: 17.0,
      removeMessageTail: true,
      wideChat: true,
      desktopLeftAlign: false,
      replaceEditedWithIcon: true,
      doubleTapAction: DoubleTapAction.reply,
      messageMenuStyle: MessageMenuStyle.glass,
      elevatedMessageMenu: true,
      groupMessageMenu: true,
      replyColors: true,
      replyBackground: true,
      stickerShape: StickerShape.rounded,
      stickerSize: 12.0,
      stickerTimeMode: StickerTimeMode.standard,
      composerStyle: ComposerStyle.floatingOverBlur,
      squareFab: true,
      md3Controls: true,
      fontMode: FontMode.builtIn,
      messageFontSize: 14.0,
      transitionMode: TransitionMode.spring,
      showIdMode: ShowIdMode.telegramApi,
      hidePhoneNumber: true,
      disableNumberRounding: true,
      formatTimeWithSeconds: false,
      drawerItems: defaultDrawerOrder,
      hiddenDrawerItems: const <DrawerMenuItemId>{},
      ayuSaveDeletedMessages: true,
      ayuSaveDeletedMedia: true,
      ayuMediaCacheAuto: true,
      ayuMediaCacheAutoGroups: true,
      ayuMediaQuotaMb: 2048,
      ayuSaveEditHistory: true,
      ayuGhostEnabled: false,
      ayuDontReadMessages: true,
      ayuReadOnSendReply: false,
      ayuDontSendTyping: true,
      ayuDontSendOnline: true,
      ayuOfflineAfterSend: true,
      ayuRegexFilters: const <String>[],
      ayuStreamerMode: false,
      ayuDontReadStories: true,
      ayuDontIncrementViews: true,
      perChatWallpapers: const <int, Map<String, dynamic>>{},
      customThemeName: '',
      customThemeColors: const <String, int>{},
      downloadBoostLevel: 0,
      swipeRightAction: 'reply',
      swipeChatAction: 'archive',
      actionBarTitle: ActionBarTitleMode.appName,
      tabStyle: TabStyle.rounded,
      forceSnowflakes: false,
      singleCornerRadius: false,
      recentEmojis: const <String>[],
      recentCustomEmojis: const <int>[],
      emojiSkinTones: const <String, String>{},
      inlineCurrencyEnabled: true,
      inlineDefaultCurrency: 'auto',
      inlineHighlightMessages: true,
      filterZalgo: true,
      hideKeyboardOnScroll: false,
      interfaceScale: 1.0,
      disableNotificationDelay: false,
      performanceTier: PerformanceTier.auto,
      translationProvider: 'telegram',
      targetLanguage: 'follow',
      doNotTranslate: const <String>[],
      inAppVibration: true,
      uploadSpeedBoost: 0,
      customSaveFolder: '',
      relativeLastSeen: false,
      showIdAndDc: true,
      idFormatApi: 'telegram',
      disableUnarchiveSwipe: false,
      pillStack: false,
      gooeyAvatarAnimation: true,
      customThemesInChats: true,
      hideFloatingButton: false,
      hideStatusInHeader: false,
      alwaysSendInHd: false,
      hideSendAsButton: false,
      addCommaAfterMention: false,
      disableGreetingSticker: false,
      runWidgetsAutomatically: false,
      quickAdminShortcuts: true,
      widePosts: false,
      quickSwipeTransition: true,
      inlineResults: true,
      videoDoubleTapSkipSec: 10,
      preferOriginalQuality: false,
      swipeToPip: true,
      autoPauseOnMinimize: true,
      cameraRememberLast: true,
      cameraZoomSlider: true,
      cameraStaticZoom: false,
    );
  }

  static ExteraConfig resetToDefaults() => ExteraConfig.defaults();

  static const List<DrawerMenuItemId> defaultDrawerOrder = <DrawerMenuItemId>[
    DrawerMenuItemId.profile,
    DrawerMenuItemId.newGroup,
    DrawerMenuItemId.newChannel,
    DrawerMenuItemId.contacts,
    DrawerMenuItemId.calls,
    DrawerMenuItemId.saved,
    DrawerMenuItemId.ghostMode,
    DrawerMenuItemId.settings,
  ];

  final ExteraThemeMode themeMode;
  final int monetSeedIndex;
  final bool showWindowButtons;
  final DividerStyle dividerStyle;
  final GlassOutlineStyle glassOutlineStyle;
  final GlassSurfaceStyle glassSurfaceStyle;
  final HeaderBlurStyle headerBlurStyle;
  final ChatHeaderStyle chatHeaderStyle;
  final bool showWallpaperPattern;
  final double wallpaperPatternIntensity;
  final int wallpaperPresetId;
  final String customWallpaperPath;
  final IconPack iconPack;
  final SettingsIconStyle settingsIconStyle;
  final ProfileActionsStyle profileActionsStyle;
  final bool drawerBlur;
  final bool showChatTypeIcons;
  final bool photoBorder;
  final bool newLoadingStyle;
  final bool newSliderStyle;
  final TabIconsMode tabIcons;
  final TabCounterMode tabCounterMode;
  final bool hideAllChats;
  final bool useThreeLinesLayout;
  final bool senderMiniAvatars;
  final SelectedRowStyle selectedRowStyle;
  final double avatarCorners;
  final double sectionRadius;
  final bool sectionsSeparatedHeaders;
  final bool hideDialogsSearchBar;
  final bool showStories;
  final double dialogsWidth;
  final bool hideArchiveFolder;
  final bool showChatHeaderAvatar;
  final bool centerTitle;
  final double bubbleRadius;
  final bool removeMessageTail;
  final bool wideChat;
  final bool desktopLeftAlign;
  final bool replaceEditedWithIcon;
  final DoubleTapAction doubleTapAction;
  final MessageMenuStyle messageMenuStyle;
  final bool elevatedMessageMenu;
  final bool groupMessageMenu;
  final bool replyColors;
  final bool replyBackground;
  final StickerShape stickerShape;
  final double stickerSize;
  final StickerTimeMode stickerTimeMode;
  final ComposerStyle composerStyle;
  final bool squareFab;
  final bool md3Controls;
  final FontMode fontMode;
  final double messageFontSize;
  final TransitionMode transitionMode;
  final ShowIdMode showIdMode;
  final bool hidePhoneNumber;
  final bool disableNumberRounding;
  final bool formatTimeWithSeconds;
  final List<DrawerMenuItemId> drawerItems;
  final Set<DrawerMenuItemId> hiddenDrawerItems;
  final bool ayuSaveDeletedMessages;
  final bool ayuSaveDeletedMedia;
  final bool ayuMediaCacheAuto;
  final bool ayuMediaCacheAutoGroups;
  final int ayuMediaQuotaMb;
  final bool ayuSaveEditHistory;
  final bool ayuGhostEnabled;
  final bool ayuDontReadMessages;
  final bool ayuReadOnSendReply;
  final bool ayuDontSendTyping;
  final bool ayuDontSendOnline;
  final bool ayuOfflineAfterSend;
  final List<String> ayuRegexFilters;
  final bool ayuStreamerMode;
  final bool ayuDontReadStories;
  final bool ayuDontIncrementViews;
  final Map<int, Map<String, dynamic>> perChatWallpapers;
  final String customThemeName;
  final Map<String, int> customThemeColors;
  final int downloadBoostLevel;
  final String swipeRightAction;
  final String swipeChatAction;
  final ActionBarTitleMode actionBarTitle;
  final TabStyle tabStyle;
  final bool forceSnowflakes;
  final bool singleCornerRadius;
  final List<String> recentEmojis;
  final List<int> recentCustomEmojis;
  final Map<String, String> emojiSkinTones;
  final bool inlineCurrencyEnabled;
  final String inlineDefaultCurrency;
  final bool inlineHighlightMessages;
  final bool filterZalgo;
  final bool hideKeyboardOnScroll;
  final double interfaceScale;
  final bool disableNotificationDelay;
  final PerformanceTier performanceTier;
  final String translationProvider;
  final String targetLanguage;
  final List<String> doNotTranslate;
  final bool inAppVibration;
  final int uploadSpeedBoost;
  final String customSaveFolder;
  final bool relativeLastSeen;
  final bool showIdAndDc;
  final String idFormatApi;
  final bool disableUnarchiveSwipe;
  final bool pillStack;
  final bool gooeyAvatarAnimation;
  final bool customThemesInChats;
  final bool hideFloatingButton;
  final bool hideStatusInHeader;
  final bool alwaysSendInHd;
  final bool hideSendAsButton;
  final bool addCommaAfterMention;
  final bool disableGreetingSticker;
  final bool runWidgetsAutomatically;
  final bool quickAdminShortcuts;
  final bool widePosts;
  final bool quickSwipeTransition;
  final bool inlineResults;
  final int videoDoubleTapSkipSec;
  final bool preferOriginalQuality;
  final bool swipeToPip;
  final bool autoPauseOnMinimize;
  final bool cameraRememberLast;
  final bool cameraZoomSlider;
  final bool cameraStaticZoom;

  ExteraConfig copyWith({
    ExteraThemeMode? themeMode,
    int? monetSeedIndex,
    bool? showWindowButtons,
    DividerStyle? dividerStyle,
    GlassOutlineStyle? glassOutlineStyle,
    GlassSurfaceStyle? glassSurfaceStyle,
    HeaderBlurStyle? headerBlurStyle,
    ChatHeaderStyle? chatHeaderStyle,
    bool? showWallpaperPattern,
    double? wallpaperPatternIntensity,
    int? wallpaperPresetId,
    String? customWallpaperPath,
    IconPack? iconPack,
    SettingsIconStyle? settingsIconStyle,
    ProfileActionsStyle? profileActionsStyle,
    bool? drawerBlur,
    bool? showChatTypeIcons,
    bool? photoBorder,
    bool? newLoadingStyle,
    bool? newSliderStyle,
    TabIconsMode? tabIcons,
    TabCounterMode? tabCounterMode,
    bool? hideAllChats,
    bool? useThreeLinesLayout,
    bool? senderMiniAvatars,
    SelectedRowStyle? selectedRowStyle,
    double? avatarCorners,
    double? sectionRadius,
    bool? sectionsSeparatedHeaders,
    bool? hideDialogsSearchBar,
    bool? showStories,
    double? dialogsWidth,
    bool? hideArchiveFolder,
    bool? showChatHeaderAvatar,
    bool? centerTitle,
    double? bubbleRadius,
    bool? removeMessageTail,
    bool? wideChat,
    bool? desktopLeftAlign,
    bool? replaceEditedWithIcon,
    DoubleTapAction? doubleTapAction,
    MessageMenuStyle? messageMenuStyle,
    bool? elevatedMessageMenu,
    bool? groupMessageMenu,
    bool? replyColors,
    bool? replyBackground,
    StickerShape? stickerShape,
    double? stickerSize,
    StickerTimeMode? stickerTimeMode,
    ComposerStyle? composerStyle,
    bool? squareFab,
    bool? md3Controls,
    FontMode? fontMode,
    double? messageFontSize,
    TransitionMode? transitionMode,
    ShowIdMode? showIdMode,
    bool? hidePhoneNumber,
    bool? disableNumberRounding,
    bool? formatTimeWithSeconds,
    List<DrawerMenuItemId>? drawerItems,
    Set<DrawerMenuItemId>? hiddenDrawerItems,
    bool? ayuSaveDeletedMessages,
    bool? ayuSaveDeletedMedia,
    bool? ayuMediaCacheAuto,
    bool? ayuMediaCacheAutoGroups,
    int? ayuMediaQuotaMb,
    bool? ayuSaveEditHistory,
    bool? ayuGhostEnabled,
    bool? ayuDontReadMessages,
    bool? ayuReadOnSendReply,
    bool? ayuDontSendTyping,
    bool? ayuDontSendOnline,
    bool? ayuOfflineAfterSend,
    List<String>? ayuRegexFilters,
    bool? ayuStreamerMode,
    bool? ayuDontReadStories,
    bool? ayuDontIncrementViews,
    Map<int, Map<String, dynamic>>? perChatWallpapers,
    String? customThemeName,
    Map<String, int>? customThemeColors,
    int? downloadBoostLevel,
    String? swipeRightAction,
    String? swipeChatAction,
    ActionBarTitleMode? actionBarTitle,
    TabStyle? tabStyle,
    bool? forceSnowflakes,
    bool? singleCornerRadius,
    List<String>? recentEmojis,
    List<int>? recentCustomEmojis,
    Map<String, String>? emojiSkinTones,
    bool? inlineCurrencyEnabled,
    String? inlineDefaultCurrency,
    bool? inlineHighlightMessages,
    bool? filterZalgo,
    bool? hideKeyboardOnScroll,
    double? interfaceScale,
    bool? disableNotificationDelay,
    PerformanceTier? performanceTier,
    String? translationProvider,
    String? targetLanguage,
    List<String>? doNotTranslate,
    bool? inAppVibration,
    int? uploadSpeedBoost,
    String? customSaveFolder,
    bool? relativeLastSeen,
    bool? showIdAndDc,
    String? idFormatApi,
    bool? disableUnarchiveSwipe,
    bool? pillStack,
    bool? gooeyAvatarAnimation,
    bool? customThemesInChats,
    bool? hideFloatingButton,
    bool? hideStatusInHeader,
    bool? alwaysSendInHd,
    bool? hideSendAsButton,
    bool? addCommaAfterMention,
    bool? disableGreetingSticker,
    bool? runWidgetsAutomatically,
    bool? quickAdminShortcuts,
    bool? widePosts,
    bool? quickSwipeTransition,
    bool? inlineResults,
    int? videoDoubleTapSkipSec,
    bool? preferOriginalQuality,
    bool? swipeToPip,
    bool? autoPauseOnMinimize,
    bool? cameraRememberLast,
    bool? cameraZoomSlider,
    bool? cameraStaticZoom,
  }) {
    return ExteraConfig(
      themeMode: themeMode ?? this.themeMode,
      monetSeedIndex: monetSeedIndex ?? this.monetSeedIndex,
      showWindowButtons: showWindowButtons ?? this.showWindowButtons,
      dividerStyle: dividerStyle ?? this.dividerStyle,
      glassOutlineStyle: glassOutlineStyle ?? this.glassOutlineStyle,
      glassSurfaceStyle: glassSurfaceStyle ?? this.glassSurfaceStyle,
      headerBlurStyle: headerBlurStyle ?? this.headerBlurStyle,
      chatHeaderStyle: chatHeaderStyle ?? this.chatHeaderStyle,
      showWallpaperPattern: showWallpaperPattern ?? this.showWallpaperPattern,
      wallpaperPatternIntensity: (wallpaperPatternIntensity ??
              this.wallpaperPatternIntensity)
          .clamp(0.0, 0.65),
      wallpaperPresetId: wallpaperPresetId ?? this.wallpaperPresetId,
      customWallpaperPath: customWallpaperPath ?? this.customWallpaperPath,
      iconPack: iconPack ?? this.iconPack,
      settingsIconStyle: settingsIconStyle ?? this.settingsIconStyle,
      profileActionsStyle: profileActionsStyle ?? this.profileActionsStyle,
      drawerBlur: drawerBlur ?? this.drawerBlur,
      showChatTypeIcons: showChatTypeIcons ?? this.showChatTypeIcons,
      photoBorder: photoBorder ?? this.photoBorder,
      newLoadingStyle: newLoadingStyle ?? this.newLoadingStyle,
      newSliderStyle: newSliderStyle ?? this.newSliderStyle,
      tabIcons: tabIcons ?? this.tabIcons,
      tabCounterMode: tabCounterMode ?? this.tabCounterMode,
      hideAllChats: hideAllChats ?? this.hideAllChats,
      useThreeLinesLayout: useThreeLinesLayout ?? this.useThreeLinesLayout,
      senderMiniAvatars: senderMiniAvatars ?? this.senderMiniAvatars,
      selectedRowStyle: selectedRowStyle ?? this.selectedRowStyle,
      avatarCorners: (avatarCorners ?? this.avatarCorners).clamp(0.0, 28.0),
      sectionRadius: (sectionRadius ?? this.sectionRadius).clamp(0.0, 28.0),
      sectionsSeparatedHeaders:
          sectionsSeparatedHeaders ?? this.sectionsSeparatedHeaders,
      hideDialogsSearchBar: hideDialogsSearchBar ?? this.hideDialogsSearchBar,
      showStories: showStories ?? this.showStories,
      dialogsWidth: (dialogsWidth ?? this.dialogsWidth).clamp(72.0, 560.0),
      hideArchiveFolder: hideArchiveFolder ?? this.hideArchiveFolder,
      showChatHeaderAvatar: showChatHeaderAvatar ?? this.showChatHeaderAvatar,
      centerTitle: centerTitle ?? this.centerTitle,
      bubbleRadius: (bubbleRadius ?? this.bubbleRadius).clamp(0.0, 17.0),
      removeMessageTail: removeMessageTail ?? this.removeMessageTail,
      wideChat: wideChat ?? this.wideChat,
      desktopLeftAlign: desktopLeftAlign ?? this.desktopLeftAlign,
      replaceEditedWithIcon:
          replaceEditedWithIcon ?? this.replaceEditedWithIcon,
      doubleTapAction: doubleTapAction ?? this.doubleTapAction,
      messageMenuStyle: messageMenuStyle ?? this.messageMenuStyle,
      elevatedMessageMenu: elevatedMessageMenu ?? this.elevatedMessageMenu,
      groupMessageMenu: groupMessageMenu ?? this.groupMessageMenu,
      replyColors: replyColors ?? this.replyColors,
      replyBackground: replyBackground ?? this.replyBackground,
      stickerShape: stickerShape ?? this.stickerShape,
      stickerSize: (stickerSize ?? this.stickerSize).clamp(4.0, 20.0),
      stickerTimeMode: stickerTimeMode ?? this.stickerTimeMode,
      composerStyle: composerStyle ?? this.composerStyle,
      squareFab: squareFab ?? this.squareFab,
      md3Controls: md3Controls ?? this.md3Controls,
      fontMode: fontMode ?? this.fontMode,
      messageFontSize:
          (messageFontSize ?? this.messageFontSize).clamp(12.0, 20.0),
      transitionMode: transitionMode ?? this.transitionMode,
      showIdMode: showIdMode ?? this.showIdMode,
      hidePhoneNumber: hidePhoneNumber ?? this.hidePhoneNumber,
      disableNumberRounding:
          disableNumberRounding ?? this.disableNumberRounding,
      formatTimeWithSeconds:
          formatTimeWithSeconds ?? this.formatTimeWithSeconds,
      drawerItems: drawerItems ?? this.drawerItems,
      hiddenDrawerItems: hiddenDrawerItems ?? this.hiddenDrawerItems,
      ayuSaveDeletedMessages:
          ayuSaveDeletedMessages ?? this.ayuSaveDeletedMessages,
      ayuSaveDeletedMedia: ayuSaveDeletedMedia ?? this.ayuSaveDeletedMedia,
      ayuMediaCacheAuto: ayuMediaCacheAuto ?? this.ayuMediaCacheAuto,
      ayuMediaCacheAutoGroups:
          ayuMediaCacheAutoGroups ?? this.ayuMediaCacheAutoGroups,
      ayuMediaQuotaMb: (ayuMediaQuotaMb ?? this.ayuMediaQuotaMb).clamp(256, 16384),
      ayuSaveEditHistory: ayuSaveEditHistory ?? this.ayuSaveEditHistory,
      ayuGhostEnabled: ayuGhostEnabled ?? this.ayuGhostEnabled,
      ayuDontReadMessages: ayuDontReadMessages ?? this.ayuDontReadMessages,
      ayuReadOnSendReply: ayuReadOnSendReply ?? this.ayuReadOnSendReply,
      ayuDontSendTyping: ayuDontSendTyping ?? this.ayuDontSendTyping,
      ayuDontSendOnline: ayuDontSendOnline ?? this.ayuDontSendOnline,
      ayuOfflineAfterSend: ayuOfflineAfterSend ?? this.ayuOfflineAfterSend,
      ayuRegexFilters: ayuRegexFilters ?? this.ayuRegexFilters,
      ayuStreamerMode: ayuStreamerMode ?? this.ayuStreamerMode,
      ayuDontReadStories: ayuDontReadStories ?? this.ayuDontReadStories,
      ayuDontIncrementViews:
          ayuDontIncrementViews ?? this.ayuDontIncrementViews,
      perChatWallpapers: perChatWallpapers != null
          ? Map<int, Map<String, dynamic>>.unmodifiable(perChatWallpapers)
          : this.perChatWallpapers,
      customThemeName: customThemeName ?? this.customThemeName,
      customThemeColors: customThemeColors != null
          ? Map<String, int>.unmodifiable(customThemeColors)
          : this.customThemeColors,
      downloadBoostLevel:
          (downloadBoostLevel ?? this.downloadBoostLevel).clamp(0, 2),
      swipeRightAction: swipeRightAction ?? this.swipeRightAction,
      swipeChatAction: swipeChatAction ?? this.swipeChatAction,
      actionBarTitle: actionBarTitle ?? this.actionBarTitle,
      tabStyle: tabStyle ?? this.tabStyle,
      forceSnowflakes: forceSnowflakes ?? this.forceSnowflakes,
      singleCornerRadius: singleCornerRadius ?? this.singleCornerRadius,
      recentEmojis: recentEmojis != null
          ? List<String>.unmodifiable(recentEmojis.take(maxRecentEmojis))
          : this.recentEmojis,
      recentCustomEmojis: recentCustomEmojis != null
          ? List<int>.unmodifiable(recentCustomEmojis.take(maxRecentEmojis))
          : this.recentCustomEmojis,
      emojiSkinTones: emojiSkinTones != null
          ? Map<String, String>.unmodifiable(emojiSkinTones)
          : this.emojiSkinTones,
      inlineCurrencyEnabled:
          inlineCurrencyEnabled ?? this.inlineCurrencyEnabled,
      inlineDefaultCurrency: inlineDefaultCurrency != null
          ? _parseInlineCurrency(
              inlineDefaultCurrency,
              this.inlineDefaultCurrency,
            )
          : this.inlineDefaultCurrency,
      inlineHighlightMessages:
          inlineHighlightMessages ?? this.inlineHighlightMessages,
      filterZalgo: filterZalgo ?? this.filterZalgo,
      hideKeyboardOnScroll:
          hideKeyboardOnScroll ?? this.hideKeyboardOnScroll,
      interfaceScale: interfaceScale != null
          ? interfaceScale.clamp(0.75, 3.0).toDouble()
          : this.interfaceScale,
      disableNotificationDelay:
          disableNotificationDelay ?? this.disableNotificationDelay,
      performanceTier: performanceTier ?? this.performanceTier,
      translationProvider: translationProvider != null
          ? _parseAllowedString(
              translationProvider,
              _allowedTranslationProviders,
              this.translationProvider,
            )
          : this.translationProvider,
      targetLanguage: targetLanguage != null
          ? _parseTrimmedOrFallback(targetLanguage, this.targetLanguage)
          : this.targetLanguage,
      doNotTranslate: doNotTranslate != null
          ? _normalizeStringList(doNotTranslate)
          : this.doNotTranslate,
      inAppVibration: inAppVibration ?? this.inAppVibration,
      uploadSpeedBoost: (uploadSpeedBoost ?? this.uploadSpeedBoost).clamp(0, 2),
      customSaveFolder: customSaveFolder != null
          ? customSaveFolder.trim()
          : this.customSaveFolder,
      relativeLastSeen: relativeLastSeen ?? this.relativeLastSeen,
      showIdAndDc: showIdAndDc ?? this.showIdAndDc,
      idFormatApi: idFormatApi != null
          ? _parseAllowedString(
              idFormatApi,
              _allowedIdFormatApis,
              this.idFormatApi,
            )
          : this.idFormatApi,
      disableUnarchiveSwipe:
          disableUnarchiveSwipe ?? this.disableUnarchiveSwipe,
      pillStack: pillStack ?? this.pillStack,
      gooeyAvatarAnimation: gooeyAvatarAnimation ?? this.gooeyAvatarAnimation,
      customThemesInChats: customThemesInChats ?? this.customThemesInChats,
      hideFloatingButton: hideFloatingButton ?? this.hideFloatingButton,
      hideStatusInHeader: hideStatusInHeader ?? this.hideStatusInHeader,
      alwaysSendInHd: alwaysSendInHd ?? this.alwaysSendInHd,
      hideSendAsButton: hideSendAsButton ?? this.hideSendAsButton,
      addCommaAfterMention: addCommaAfterMention ?? this.addCommaAfterMention,
      disableGreetingSticker:
          disableGreetingSticker ?? this.disableGreetingSticker,
      runWidgetsAutomatically:
          runWidgetsAutomatically ?? this.runWidgetsAutomatically,
      quickAdminShortcuts: quickAdminShortcuts ?? this.quickAdminShortcuts,
      widePosts: widePosts ?? this.widePosts,
      quickSwipeTransition: quickSwipeTransition ?? this.quickSwipeTransition,
      inlineResults: inlineResults ?? this.inlineResults,
      videoDoubleTapSkipSec:
          (videoDoubleTapSkipSec ?? this.videoDoubleTapSkipSec).clamp(5, 60),
      preferOriginalQuality:
          preferOriginalQuality ?? this.preferOriginalQuality,
      swipeToPip: swipeToPip ?? this.swipeToPip,
      autoPauseOnMinimize: autoPauseOnMinimize ?? this.autoPauseOnMinimize,
      cameraRememberLast: cameraRememberLast ?? this.cameraRememberLast,
      cameraZoomSlider: cameraZoomSlider ?? this.cameraZoomSlider,
      cameraStaticZoom: cameraStaticZoom ?? this.cameraStaticZoom,
    );
  }

  static const int maxRecentEmojis = 48;

  ExteraConfig withRecentEmoji(String emoji, {int maxEntries = maxRecentEmojis}) {
    final trimmed = emoji.trim();
    if (trimmed.isEmpty) {
      return this;
    }
    final cap = maxEntries.clamp(1, maxRecentEmojis);
    final next = <String>[
      trimmed,
      ...recentEmojis.where((e) => e != trimmed),
    ].take(cap).toList(growable: false);
    return copyWith(recentEmojis: next);
  }

  ExteraConfig withRecentCustomEmoji(
    int docId, {
    int maxEntries = maxRecentEmojis,
  }) {
    if (docId == 0) {
      return this;
    }
    final cap = maxEntries.clamp(1, maxRecentEmojis);
    final next = <int>[
      docId,
      ...recentCustomEmojis.where((id) => id != docId),
    ].take(cap).toList(growable: false);
    return copyWith(recentCustomEmojis: next);
  }

  ExteraConfig withEmojiSkinTone(String baseEmoji, String variant) {
    final baseKey = baseEmoji.trim();
    final value = variant.trim();
    if (baseKey.isEmpty) {
      return this;
    }
    final next = Map<String, String>.from(emojiSkinTones);
    if (value.isEmpty || value == baseKey) {
      next.remove(baseKey);
    } else {
      next[baseKey] = value;
    }
    return copyWith(emojiSkinTones: next);
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'version': 3,
      'themeMode': themeMode.name,
      'monetSeedIndex': monetSeedIndex,
      'showWindowButtons': showWindowButtons,
      'dividerStyle': dividerStyle.name,
      'glassOutlineStyle': glassOutlineStyle.name,
      'glassSurfaceStyle': glassSurfaceStyle.name,
      'headerBlurStyle': headerBlurStyle.name,
      'chatHeaderStyle': chatHeaderStyle.name,
      'showWallpaperPattern': showWallpaperPattern,
      'wallpaperPatternIntensity': wallpaperPatternIntensity,
      'wallpaperPresetId': wallpaperPresetId,
      'customWallpaperPath': customWallpaperPath,
      'iconPack': iconPack.name,
      'settingsIconStyle': settingsIconStyle.name,
      'profileActionsStyle': profileActionsStyle.name,
      'drawerBlur': drawerBlur,
      'showChatTypeIcons': showChatTypeIcons,
      'photoBorder': photoBorder,
      'newLoadingStyle': newLoadingStyle,
      'newSliderStyle': newSliderStyle,
      'tabIcons': tabIcons.name,
      'tabCounterMode': tabCounterMode.name,
      'hideAllChats': hideAllChats,
      'useThreeLinesLayout': useThreeLinesLayout,
      'senderMiniAvatars': senderMiniAvatars,
      'selectedRowStyle': selectedRowStyle.name,
      'avatarCorners': avatarCorners,
      'sectionRadius': sectionRadius,
      'sectionsSeparatedHeaders': sectionsSeparatedHeaders,
      'hideDialogsSearchBar': hideDialogsSearchBar,
      'showStories': showStories,
      'dialogsWidth': dialogsWidth,
      'hideArchiveFolder': hideArchiveFolder,
      'showChatHeaderAvatar': showChatHeaderAvatar,
      'centerTitle': centerTitle,
      'bubbleRadius': bubbleRadius,
      'removeMessageTail': removeMessageTail,
      'wideChat': wideChat,
      'desktopLeftAlign': desktopLeftAlign,
      'replaceEditedWithIcon': replaceEditedWithIcon,
      'doubleTapAction': doubleTapAction.name,
      'messageMenuStyle': messageMenuStyle.name,
      'elevatedMessageMenu': elevatedMessageMenu,
      'groupMessageMenu': groupMessageMenu,
      'replyColors': replyColors,
      'replyBackground': replyBackground,
      'stickerShape': stickerShape.name,
      'stickerSize': stickerSize,
      'stickerTimeMode': stickerTimeMode.name,
      'composerStyle': composerStyle.name,
      'squareFab': squareFab,
      'md3Controls': md3Controls,
      'fontMode': fontMode.name,
      'messageFontSize': messageFontSize,
      'transitionMode': transitionMode.name,
      'showIdMode': showIdMode.name,
      'hidePhoneNumber': hidePhoneNumber,
      'disableNumberRounding': disableNumberRounding,
      'formatTimeWithSeconds': formatTimeWithSeconds,
      'drawerItems': drawerItems.map((e) => e.name).toList(growable: false),
      'hiddenDrawerItems':
          hiddenDrawerItems.map((e) => e.name).toList(growable: false),
      'ayuSaveDeletedMessages': ayuSaveDeletedMessages,
      'ayuSaveDeletedMedia': ayuSaveDeletedMedia,
      'ayuMediaCacheAuto': ayuMediaCacheAuto,
      'ayuMediaCacheAutoGroups': ayuMediaCacheAutoGroups,
      'ayuMediaQuotaMb': ayuMediaQuotaMb,
      'ayuSaveEditHistory': ayuSaveEditHistory,
      'ayuGhostEnabled': ayuGhostEnabled,
      'ayuDontReadMessages': ayuDontReadMessages,
      'ayuReadOnSendReply': ayuReadOnSendReply,
      'ayuDontSendTyping': ayuDontSendTyping,
      'ayuDontSendOnline': ayuDontSendOnline,
      'ayuOfflineAfterSend': ayuOfflineAfterSend,
      'ayuRegexFilters': ayuRegexFilters,
      'ayuStreamerMode': ayuStreamerMode,
      'ayuDontReadStories': ayuDontReadStories,
      'ayuDontIncrementViews': ayuDontIncrementViews,
      'perChatWallpapers': <String, Map<String, dynamic>>{
        for (final entry in perChatWallpapers.entries)
          '${entry.key}': entry.value,
      },
      'customThemeName': customThemeName,
      'customThemeColors': customThemeColors,
      'downloadBoostLevel': downloadBoostLevel,
      'swipeRightAction': swipeRightAction,
      'swipeChatAction': swipeChatAction,
      'actionBarTitle': actionBarTitle.name,
      'tabStyle': tabStyle.name,
      'forceSnowflakes': forceSnowflakes,
      'singleCornerRadius': singleCornerRadius,
      'recentEmojis': recentEmojis,
      'recentCustomEmojis': recentCustomEmojis
          .map((id) => '$id')
          .toList(growable: false),
      'emojiSkinTones': emojiSkinTones,
      'inlineCurrencyEnabled': inlineCurrencyEnabled,
      'inlineDefaultCurrency': inlineDefaultCurrency,
      'inlineHighlightMessages': inlineHighlightMessages,
      'filterZalgo': filterZalgo,
      'hideKeyboardOnScroll': hideKeyboardOnScroll,
      'interfaceScale': interfaceScale,
      'disableNotificationDelay': disableNotificationDelay,
      'performanceTier': performanceTier.name,
      'translationProvider': translationProvider,
      'targetLanguage': targetLanguage,
      'doNotTranslate': doNotTranslate,
      'inAppVibration': inAppVibration,
      'uploadSpeedBoost': uploadSpeedBoost,
      'customSaveFolder': customSaveFolder,
      'relativeLastSeen': relativeLastSeen,
      'showIdAndDc': showIdAndDc,
      'idFormatApi': idFormatApi,
      'disableUnarchiveSwipe': disableUnarchiveSwipe,
      'pillStack': pillStack,
      'gooeyAvatarAnimation': gooeyAvatarAnimation,
      'customThemesInChats': customThemesInChats,
      'hideFloatingButton': hideFloatingButton,
      'hideStatusInHeader': hideStatusInHeader,
      'alwaysSendInHd': alwaysSendInHd,
      'hideSendAsButton': hideSendAsButton,
      'addCommaAfterMention': addCommaAfterMention,
      'disableGreetingSticker': disableGreetingSticker,
      'runWidgetsAutomatically': runWidgetsAutomatically,
      'quickAdminShortcuts': quickAdminShortcuts,
      'widePosts': widePosts,
      'quickSwipeTransition': quickSwipeTransition,
      'inlineResults': inlineResults,
      'videoDoubleTapSkipSec': videoDoubleTapSkipSec,
      'preferOriginalQuality': preferOriginalQuality,
      'swipeToPip': swipeToPip,
      'autoPauseOnMinimize': autoPauseOnMinimize,
      'cameraRememberLast': cameraRememberLast,
      'cameraZoomSlider': cameraZoomSlider,
      'cameraStaticZoom': cameraStaticZoom,
    };
  }

  static T _parseEnum<T extends Enum>(
    List<T> values,
    Object? raw,
    T fallback,
  ) {
    if (raw is String) {
      for (final value in values) {
        if (value.name == raw) {
          return value;
        }
      }
    }
    return fallback;
  }

  static bool _asBool(Object? raw, bool fallback) => raw is bool ? raw : fallback;

  static int _asInt(Object? raw, int fallback) =>
      raw is int ? raw : (raw is num && raw.isFinite ? raw.toInt() : fallback);

  static double _asDouble(Object? raw, double fallback) =>
      raw is num && raw.isFinite ? raw.toDouble() : fallback;

  static String _asString(Object? raw, String fallback) =>
      raw is String ? raw : fallback;

  factory ExteraConfig.fromJson(Map<String, dynamic> json) {
    final base = ExteraConfig.defaults();
    final version = _asInt(json['version'], 1);
    if (version < 2) {
      // Upgrade old v1 defaults cleanly to v2 user-approved defaults while
      // keeping themeMode & drawer item customizations.
      final rawFilters = json['ayuRegexFilters'] is List ? json['ayuRegexFilters'] as List<dynamic> : null;
    final parsedFilters = rawFilters != null
        ? List<String>.unmodifiable(
            rawFilters.whereType<String>().where((s) => s.trim().isNotEmpty),
          )
        : base.ayuRegexFilters;

    return base.copyWith(
        themeMode: _parseEnum(
          ExteraThemeMode.values,
          json['themeMode'],
          base.themeMode,
        ),
        monetSeedIndex: _asInt(json['monetSeedIndex'], base.monetSeedIndex),
        ayuRegexFilters: parsedFilters,
      );
    }

    final rawOrder = json['drawerItems'] is List ? json['drawerItems'] as List<dynamic> : null;
    List<DrawerMenuItemId> parsedOrder = base.drawerItems;
    if (rawOrder != null) {
      final list = <DrawerMenuItemId>[];
      for (final item in rawOrder) {
        for (final v in DrawerMenuItemId.values) {
          if (v.name == item && !list.contains(v)) {
            list.add(v);
          }
        }
      }
      for (final v in DrawerMenuItemId.values) {
        if (!list.contains(v)) {
          list.add(v);
        }
      }
      parsedOrder = List<DrawerMenuItemId>.unmodifiable(list);
    }

    final rawHidden = json['hiddenDrawerItems'] is List ? json['hiddenDrawerItems'] as List<dynamic> : null;
    final parsedHidden = <DrawerMenuItemId>{};
    if (rawHidden != null) {
      for (final item in rawHidden) {
        for (final v in DrawerMenuItemId.values) {
          if (v.name == item) {
            parsedHidden.add(v);
          }
        }
      }
    }

    final rawFilters = json['ayuRegexFilters'] is List ? json['ayuRegexFilters'] as List<dynamic> : null;
    final parsedFilters = rawFilters != null
        ? List<String>.unmodifiable(
            rawFilters.whereType<String>().where((s) => s.trim().isNotEmpty),
          )
        : base.ayuRegexFilters;

    return base.copyWith(
      themeMode: _parseEnum(
        ExteraThemeMode.values,
        json['themeMode'],
        base.themeMode,
      ),
      monetSeedIndex: _asInt(json['monetSeedIndex'], base.monetSeedIndex),
      showWindowButtons:
          _asBool(json['showWindowButtons'], base.showWindowButtons),
      dividerStyle: _parseEnum(
        DividerStyle.values,
        json['dividerStyle'],
        base.dividerStyle,
      ),
      glassOutlineStyle: _parseEnum(
        GlassOutlineStyle.values,
        json['glassOutlineStyle'],
        base.glassOutlineStyle,
      ),
      glassSurfaceStyle: _parseEnum(
        GlassSurfaceStyle.values,
        json['glassSurfaceStyle'],
        base.glassSurfaceStyle,
      ),
      headerBlurStyle: _parseEnum(
        HeaderBlurStyle.values,
        json['headerBlurStyle'],
        base.headerBlurStyle,
      ),
      chatHeaderStyle: _parseEnum(
        ChatHeaderStyle.values,
        json['chatHeaderStyle'],
        base.chatHeaderStyle,
      ),
      showWallpaperPattern:
          _asBool(json['showWallpaperPattern'], base.showWallpaperPattern),
      wallpaperPatternIntensity:
          _asDouble(json['wallpaperPatternIntensity'], base.wallpaperPatternIntensity),
      wallpaperPresetId:
          _asInt(json['wallpaperPresetId'], base.wallpaperPresetId),
      customWallpaperPath:
          _asString(json['customWallpaperPath'], base.customWallpaperPath),
      iconPack: _parseEnum(IconPack.values, json['iconPack'], base.iconPack),
      settingsIconStyle: _parseEnum(
        SettingsIconStyle.values,
        json['settingsIconStyle'],
        base.settingsIconStyle,
      ),
      profileActionsStyle: _parseEnum(
        ProfileActionsStyle.values,
        json['profileActionsStyle'],
        base.profileActionsStyle,
      ),
      drawerBlur: _asBool(json['drawerBlur'], base.drawerBlur),
      showChatTypeIcons:
          _asBool(json['showChatTypeIcons'], base.showChatTypeIcons),
      photoBorder: _asBool(json['photoBorder'], base.photoBorder),
      newLoadingStyle:
          _asBool(json['newLoadingStyle'], base.newLoadingStyle),
      newSliderStyle: _asBool(json['newSliderStyle'], base.newSliderStyle),
      tabIcons: _parseEnum(TabIconsMode.values, json['tabIcons'], base.tabIcons),
      tabCounterMode: _parseEnum(
        TabCounterMode.values,
        json['tabCounterMode'],
        base.tabCounterMode,
      ),
      hideAllChats: _asBool(json['hideAllChats'], base.hideAllChats),
      useThreeLinesLayout:
          _asBool(json['useThreeLinesLayout'], base.useThreeLinesLayout),
      senderMiniAvatars:
          _asBool(json['senderMiniAvatars'], base.senderMiniAvatars),
      selectedRowStyle: _parseEnum(
        SelectedRowStyle.values,
        json['selectedRowStyle'],
        base.selectedRowStyle,
      ),
      avatarCorners:
          _asDouble(json['avatarCorners'], base.avatarCorners),
      sectionRadius:
          _asDouble(json['sectionRadius'], base.sectionRadius),
      sectionsSeparatedHeaders: _asBool(json['sectionsSeparatedHeaders'], base.sectionsSeparatedHeaders),
      hideDialogsSearchBar:
          _asBool(json['hideDialogsSearchBar'], base.hideDialogsSearchBar),
      showStories: version < 3
          ? true
          : (_asBool(json['showStories'], base.showStories)),
      dialogsWidth:
          _asDouble(json['dialogsWidth'], base.dialogsWidth),
      hideArchiveFolder:
          _asBool(json['hideArchiveFolder'], base.hideArchiveFolder),
      showChatHeaderAvatar:
          _asBool(json['showChatHeaderAvatar'], base.showChatHeaderAvatar),
      centerTitle: _asBool(json['centerTitle'], base.centerTitle),
      bubbleRadius:
          _asDouble(json['bubbleRadius'], base.bubbleRadius),
      removeMessageTail:
          _asBool(json['removeMessageTail'], base.removeMessageTail),
      wideChat: json.containsKey('desktopLeftAlign')
          ? (_asBool(json['wideChat'], true))
          : true,
      desktopLeftAlign: _asBool(json['desktopLeftAlign'], false),
      replaceEditedWithIcon:
          _asBool(json['replaceEditedWithIcon'], base.replaceEditedWithIcon),
      doubleTapAction: _parseEnum(
        DoubleTapAction.values,
        json['doubleTapAction'],
        base.doubleTapAction,
      ),
      messageMenuStyle: _parseEnum(
        MessageMenuStyle.values,
        json['messageMenuStyle'],
        base.messageMenuStyle,
      ),
      elevatedMessageMenu:
          _asBool(json['elevatedMessageMenu'], base.elevatedMessageMenu),
      groupMessageMenu:
          _asBool(json['groupMessageMenu'], base.groupMessageMenu),
      replyColors: _asBool(json['replyColors'], base.replyColors),
      replyBackground:
          _asBool(json['replyBackground'], base.replyBackground),
      stickerShape: _parseEnum(
        StickerShape.values,
        json['stickerShape'],
        base.stickerShape,
      ),
      stickerSize:
          _asDouble(json['stickerSize'], base.stickerSize),
      stickerTimeMode: _parseEnum(
        StickerTimeMode.values,
        json['stickerTimeMode'],
        base.stickerTimeMode,
      ),
      composerStyle: _parseEnum(
        ComposerStyle.values,
        json['composerStyle'],
        base.composerStyle,
      ),
      squareFab: _asBool(json['squareFab'], base.squareFab),
      md3Controls: _asBool(json['md3Controls'], base.md3Controls),
      fontMode: _parseEnum(FontMode.values, json['fontMode'], base.fontMode),
      messageFontSize:
          _asDouble(json['messageFontSize'], base.messageFontSize),
      transitionMode: _parseEnum(
        TransitionMode.values,
        json['transitionMode'],
        base.transitionMode,
      ),
      showIdMode: _parseEnum(
        ShowIdMode.values,
        json['showIdMode'],
        base.showIdMode,
      ),
      hidePhoneNumber:
          _asBool(json['hidePhoneNumber'], base.hidePhoneNumber),
      disableNumberRounding: version < 3
          ? true
          : (_asBool(json['disableNumberRounding'], base.disableNumberRounding)),
      formatTimeWithSeconds:
          _asBool(json['formatTimeWithSeconds'], base.formatTimeWithSeconds),
      drawerItems: parsedOrder,
      hiddenDrawerItems: Set<DrawerMenuItemId>.unmodifiable(parsedHidden),
      ayuSaveDeletedMessages: _asBool(json['ayuSaveDeletedMessages'], base.ayuSaveDeletedMessages),
      ayuSaveDeletedMedia:
          _asBool(json['ayuSaveDeletedMedia'], base.ayuSaveDeletedMedia),
      ayuMediaCacheAuto:
          _asBool(json['ayuMediaCacheAuto'], base.ayuMediaCacheAuto),
      ayuMediaCacheAutoGroups: _asBool(json['ayuMediaCacheAutoGroups'], base.ayuMediaCacheAutoGroups),
      ayuMediaQuotaMb:
          _asInt(json['ayuMediaQuotaMb'], base.ayuMediaQuotaMb),
      ayuSaveEditHistory:
          _asBool(json['ayuSaveEditHistory'], base.ayuSaveEditHistory),
      ayuGhostEnabled:
          _asBool(json['ayuGhostEnabled'], base.ayuGhostEnabled),
      ayuDontReadMessages:
          _asBool(json['ayuDontReadMessages'], base.ayuDontReadMessages),
      ayuReadOnSendReply:
          _asBool(json['ayuReadOnSendReply'], base.ayuReadOnSendReply),
      ayuDontSendTyping:
          _asBool(json['ayuDontSendTyping'], base.ayuDontSendTyping),
      ayuDontSendOnline:
          _asBool(json['ayuDontSendOnline'], base.ayuDontSendOnline),
      ayuOfflineAfterSend:
          _asBool(json['ayuOfflineAfterSend'], base.ayuOfflineAfterSend),
      ayuRegexFilters: parsedFilters,
      ayuStreamerMode:
          _asBool(json['ayuStreamerMode'], base.ayuStreamerMode),
      ayuDontReadStories:
          _asBool(json['ayuDontReadStories'], base.ayuDontReadStories),
      ayuDontIncrementViews:
          _asBool(json['ayuDontIncrementViews'], base.ayuDontIncrementViews),
      perChatWallpapers: _parsePerChatWallpapers(json['perChatWallpapers']),
      customThemeName:
          _asString(json['customThemeName'], base.customThemeName),
      customThemeColors: _parseCustomThemeColors(json['customThemeColors']),
      downloadBoostLevel:
          (_asInt(json['downloadBoostLevel'], base.downloadBoostLevel))
              .clamp(0, 2),
      swipeRightAction: _parseAllowedString(
        json['swipeRightAction'],
        const <String>{'reply', 'forward', 'none'},
        base.swipeRightAction,
      ),
      swipeChatAction: _parseAllowedString(
        json['swipeChatAction'],
        const <String>{'archive', 'mute', 'pin', 'read', 'none'},
        base.swipeChatAction,
      ),
      actionBarTitle: _parseEnum(
        ActionBarTitleMode.values,
        json['actionBarTitle'],
        base.actionBarTitle,
      ),
      tabStyle: _parseEnum(
        TabStyle.values,
        json['tabStyle'],
        base.tabStyle,
      ),
      forceSnowflakes:
          _asBool(json['forceSnowflakes'], base.forceSnowflakes),
      singleCornerRadius:
          _asBool(json['singleCornerRadius'], base.singleCornerRadius),
      recentEmojis: _parseRecentEmojis(json['recentEmojis']),
      recentCustomEmojis: _parseRecentCustomEmojis(json['recentCustomEmojis']),
      emojiSkinTones: _parseEmojiSkinTones(json['emojiSkinTones']),
      inlineCurrencyEnabled: _asBool(json['inlineCurrencyEnabled'], base.inlineCurrencyEnabled),
      inlineDefaultCurrency: _parseInlineCurrency(
        json['inlineDefaultCurrency'],
        base.inlineDefaultCurrency,
      ),
      inlineHighlightMessages: _asBool(json['inlineHighlightMessages'], base.inlineHighlightMessages),
      filterZalgo: _asBool(json['filterZalgo'], base.filterZalgo),
      hideKeyboardOnScroll: _asBool(json['hideKeyboardOnScroll'], base.hideKeyboardOnScroll),
      interfaceScale: _asDouble(json['interfaceScale'], base.interfaceScale).clamp(0.75, 3.0).toDouble(),
      disableNotificationDelay: _asBool(json['disableNotificationDelay'], base.disableNotificationDelay),
      performanceTier: _parseEnum(
        PerformanceTier.values,
        json['performanceTier'],
        base.performanceTier,
      ),
      translationProvider: _parseAllowedString(
        json['translationProvider'],
        _allowedTranslationProviders,
        base.translationProvider,
      ),
      targetLanguage: _parseTrimmedOrFallback(
        json['targetLanguage'],
        base.targetLanguage,
      ),
      doNotTranslate: _parseStringList(json['doNotTranslate']),
      inAppVibration: _asBool(json['inAppVibration'], base.inAppVibration),
      uploadSpeedBoost:
          (_asInt(json['uploadSpeedBoost'], base.uploadSpeedBoost))
              .clamp(0, 2),
      customSaveFolder:
          _asString(json['customSaveFolder'], base.customSaveFolder).trim(),
      relativeLastSeen:
          _asBool(json['relativeLastSeen'], base.relativeLastSeen),
      showIdAndDc: _asBool(json['showIdAndDc'], base.showIdAndDc),
      idFormatApi: _parseAllowedString(
        json['idFormatApi'],
        _allowedIdFormatApis,
        base.idFormatApi,
      ),
      disableUnarchiveSwipe: _asBool(json['disableUnarchiveSwipe'], base.disableUnarchiveSwipe),
      pillStack: _asBool(json['pillStack'], base.pillStack),
      gooeyAvatarAnimation:
          _asBool(json['gooeyAvatarAnimation'], base.gooeyAvatarAnimation),
      customThemesInChats:
          _asBool(json['customThemesInChats'], base.customThemesInChats),
      hideFloatingButton:
          _asBool(json['hideFloatingButton'], base.hideFloatingButton),
      hideStatusInHeader:
          _asBool(json['hideStatusInHeader'], base.hideStatusInHeader),
      alwaysSendInHd: _asBool(json['alwaysSendInHd'], base.alwaysSendInHd),
      hideSendAsButton:
          _asBool(json['hideSendAsButton'], base.hideSendAsButton),
      addCommaAfterMention:
          _asBool(json['addCommaAfterMention'], base.addCommaAfterMention),
      disableGreetingSticker: _asBool(json['disableGreetingSticker'], base.disableGreetingSticker),
      runWidgetsAutomatically: _asBool(json['runWidgetsAutomatically'], base.runWidgetsAutomatically),
      quickAdminShortcuts:
          _asBool(json['quickAdminShortcuts'], base.quickAdminShortcuts),
      widePosts: _asBool(json['widePosts'], base.widePosts),
      quickSwipeTransition:
          _asBool(json['quickSwipeTransition'], base.quickSwipeTransition),
      inlineResults: _asBool(json['inlineResults'], base.inlineResults),
      videoDoubleTapSkipSec:
          (_asInt(json['videoDoubleTapSkipSec'], base.videoDoubleTapSkipSec))
              .clamp(5, 60),
      preferOriginalQuality:
          _asBool(json['preferOriginalQuality'], base.preferOriginalQuality),
      swipeToPip: _asBool(json['swipeToPip'], base.swipeToPip),
      autoPauseOnMinimize:
          _asBool(json['autoPauseOnMinimize'], base.autoPauseOnMinimize),
      cameraRememberLast:
          _asBool(json['cameraRememberLast'], base.cameraRememberLast),
      cameraZoomSlider:
          _asBool(json['cameraZoomSlider'], base.cameraZoomSlider),
      cameraStaticZoom:
          _asBool(json['cameraStaticZoom'], base.cameraStaticZoom),
    );
  }

  static const Set<String> _allowedTranslationProviders = <String>{
    'telegram',
    'google',
    'yandex',
    'deepl',
    'lingva',
  };

  static const Set<String> _allowedIdFormatApis = <String>{
    'telegram',
    'bot',
  };

  static String _parseTrimmedOrFallback(Object? raw, String fallback) {
    if (raw is String) {
      final s = raw.trim();
      if (s.isNotEmpty) {
        return s;
      }
    }
    return fallback;
  }

  static List<String> _normalizeStringList(List<String> input) {
    final seen = <String>{};
    final out = <String>[];
    for (final item in input) {
      final s = item.trim();
      if (s.isNotEmpty && seen.add(s)) {
        out.add(s);
      }
    }
    return List<String>.unmodifiable(out);
  }

  static List<String> _parseStringList(Object? raw) {
    if (raw is! List) {
      return const <String>[];
    }
    return _normalizeStringList(raw.whereType<String>().toList(growable: false));
  }

  static String _parseInlineCurrency(Object? raw, String fallback) {
    if (raw is! String) {
      return fallback;
    }
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      return fallback;
    }
    if (trimmed.toLowerCase() == 'auto') {
      return 'auto';
    }
    return trimmed.toUpperCase();
  }

  static List<String> _parseRecentEmojis(Object? raw) {
    if (raw is! List) {
      return const <String>[];
    }
    final seen = <String>{};
    final out = <String>[];
    for (final item in raw) {
      if (item is String) {
        final s = item.trim();
        if (s.isNotEmpty && seen.add(s)) {
          out.add(s);
          if (out.length >= maxRecentEmojis) {
            break;
          }
        }
      }
    }
    return List<String>.unmodifiable(out);
  }

  static List<int> _parseRecentCustomEmojis(Object? raw) {
    if (raw is! List) {
      return const <int>[];
    }
    final seen = <int>{};
    final out = <int>[];
    for (final item in raw) {
      final id = parseUint64Id(item);
      if (id != 0 && seen.add(id)) {
        out.add(id);
        if (out.length >= maxRecentEmojis) {
          break;
        }
      }
    }
    return List<int>.unmodifiable(out);
  }

  static Map<String, String> _parseEmojiSkinTones(Object? raw) {
    if (raw is! Map) {
      return const <String, String>{};
    }
    final out = <String, String>{};
    raw.forEach((k, v) {
      final key = '$k'.trim();
      if (key.isNotEmpty && v is String) {
        final val = v.trim();
        if (val.isNotEmpty) {
          out[key] = val;
        }
      }
    });
    return Map<String, String>.unmodifiable(out);
  }

  static String _parseAllowedString(
    Object? raw,
    Set<String> allowed,
    String fallback,
  ) {
    if (raw is String && allowed.contains(raw)) {
      return raw;
    }
    return fallback;
  }

  static Map<int, Map<String, dynamic>> _parsePerChatWallpapers(Object? raw) {
    if (raw is! Map) {
      return const <int, Map<String, dynamic>>{};
    }
    final result = <int, Map<String, dynamic>>{};
    raw.forEach((k, v) {
      final peerId = parseUint64Id(k);
      if (peerId != 0 && v is Map) {
        final cfg = <String, dynamic>{};
        v.forEach((ck, cv) {
          cfg['$ck'] = cv;
        });
        result[peerId] = Map<String, dynamic>.unmodifiable(cfg);
      }
    });
    return Map<int, Map<String, dynamic>>.unmodifiable(result);
  }

  static Map<String, int> _parseCustomThemeColors(Object? raw) {
    if (raw is! Map) {
      return const <String, int>{};
    }
    final result = <String, int>{};
    raw.forEach((k, v) {
      final key = '$k';
      if (v is num) {
        result[key] = v.toInt() & 0xFFFFFFFF;
      } else if (v is String) {
        final parsed = int.tryParse(v);
        if (parsed != null) {
          result[key] = parsed & 0xFFFFFFFF;
        }
      }
    });
    return Map<String, int>.unmodifiable(result);
  }

  static File? _prefsFile() {
    final sep = Platform.pathSeparator;
    try {
      final env = Platform.environment;
      if (Platform.isWindows) {
        final appData = env['APPDATA'];
        final localAppData = env['LOCALAPPDATA'];
        final userProfile = env['USERPROFILE'];
        final baseDir = (appData != null && appData.isNotEmpty)
            ? appData
            : (localAppData != null && localAppData.isNotEmpty)
                ? localAppData
                : (userProfile != null && userProfile.isNotEmpty)
                    ? '$userProfile${sep}AppData${sep}Roaming'
                    : null;
        if (baseDir == null) {
          return null;
        }
        return File('$baseDir${sep}exteragram${sep}ui_prefs.json');
      }
      final xdg = env['XDG_CONFIG_HOME'];
      final home = env['HOME'];
      final baseDir = (xdg != null && xdg.isNotEmpty)
          ? xdg
          : (home != null && home.isNotEmpty)
              ? '$home$sep.config'
              : null;
      if (baseDir == null) {
        return null;
      }
      return File('$baseDir${sep}exteragram${sep}ui_prefs.json');
    } catch (_) {
      return null;
    }
  }

  static ExteraConfig loadSync() {
    try {
      final file = _prefsFile();
      if (file == null || !file.existsSync()) {
        return ExteraConfig.defaults();
      }
      final raw = jsonDecode(file.readAsStringSync());
      if (raw is Map<String, dynamic>) {
        return ExteraConfig.fromJson(raw);
      }
    } catch (_) {}
    return ExteraConfig.defaults();
  }

  void saveSync() {
    File? tmp;
    try {
      final file = _prefsFile();
      if (file == null) {
        return;
      }
      file.parent.createSync(recursive: true);
      tmp = File('${file.path}.tmp');
      tmp.writeAsStringSync(jsonEncode(toJson()), flush: true);
      tmp.renameSync(file.path);
    } catch (_) {
      if (tmp != null) {
        try {
          if (tmp.existsSync()) {
            tmp.deleteSync();
          }
        } catch (_) {}
      }
    }
  }
}

final RegExp _kZalgoRunRe = RegExp(
  r'[\u0300-\u036f\u0483-\u0489\u1ab0-\u1aff\u1dc0-\u1dff\u20d0-\u20ff\ufe20-\ufe2f]{2,}',
);

/// Strips excessive stacked combining diacritics (Zalgo spam) while
/// preserving single normal combining marks.
String stripZalgo(String input) {
  if (input.length < 3 || !_kZalgoRunRe.hasMatch(input)) {
    return input;
  }
  return input.replaceAll(_kZalgoRunRe, '');
}
