import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

enum ExteraThemeMode {
  darkBlue,
  night,
  amoled,
  day,
  arcticBlue,
  monetDark,
  monetBlack,
  monetLight,
}

enum HeaderBlurStyle {
  solid,
  defaultBlur,
  progressive,
  fade,
}

enum GlassSurfaceStyle {
  frosted,
  liquid,
  macosSubtle,
  solid,
}

enum ChatHeaderStyle {
  classicBar,
  floatingPills,
  m3Minimal,
}

enum GlassOutlineStyle {
  hidden,
  solid,
  glare,
}

enum DividerStyle {
  hidden,
  line,
  segments,
}

enum IconPack {
  solar,
  remix,
  defaultPack,
}

enum SettingsIconStyle {
  classicSquircle,
  m3Circles,
  monochrome,
}

enum ProfileActionsStyle {
  m3Expressive,
  classicTiles,
}

enum TabIconsMode {
  iconsAndTitles,
  iconsOnly,
  titlesOnly,
}

enum TabCounterMode {
  all,
  unmuted,
  hidden,
}

enum ComposerStyle {
  classic,
  floating,
  floatingOverBlur,
}

enum SelectedRowStyle {
  exteraSoft,
  telegramSolid,
}

enum FontMode {
  system,
  builtIn,
  inter,
}

enum TransitionMode {
  spring,
  standard,
}

enum MessageMenuStyle {
  defaultSolid,
  frosted,
  glass,
}

enum DoubleTapAction {
  reply,
  copy,
  reactions,
  delete,
}

enum StickerShape {
  sharp,
  rounded,
  bubble,
}

enum StickerTimeMode {
  standard,
  side,
  hidden,
}

enum ShowIdMode {
  hidden,
  telegramApi,
  botApi,
}

enum DrawerMenuItemId {
  profile,
  newGroup,
  newChannel,
  contacts,
  calls,
  saved,
  ghostMode,
  settings,
}

class SpringPreset {
  const SpringPreset({
    required this.id,
    required this.stiffness,
    required this.dampingRatio,
  });

  final String id;
  final double stiffness;
  final double dampingRatio;

  SpringDescription toDescription({double mass = 1.0}) {
    final damping = 2.0 * dampingRatio * math.sqrt(stiffness * mass);
    return SpringDescription(
      mass: mass,
      stiffness: stiffness,
      damping: damping,
    );
  }
}

/// Verified motion & geometry tokens from exteraGram-new (`Material3Tokens`, `ExteraConfig`).
abstract final class Material3Tokens {
  static const SpringPreset fastSpatial = SpringPreset(
    id: 'fast_spatial',
    stiffness: 800.0,
    dampingRatio: 0.6,
  );
  static const SpringPreset defaultSpatial = SpringPreset(
    id: 'default_spatial',
    stiffness: 380.0,
    dampingRatio: 0.8,
  );
  static const SpringPreset standardSpatial = SpringPreset(
    id: 'standard_spatial',
    stiffness: 700.0,
    dampingRatio: 0.9,
  );
  static const SpringPreset effects = SpringPreset(
    id: 'effects',
    stiffness: 1600.0,
    dampingRatio: 1.0,
  );

  static const Curve springCurve = Curves.easeOutCubic;
  static const Curve standardCurve = Curves.easeOut;

  static Curve curveFor(TransitionMode mode) {
    return mode == TransitionMode.spring ? springCurve : standardCurve;
  }

  static Duration durationFor(
    TransitionMode mode, {
    int springMs = 240,
    int standardMs = 150,
  }) {
    return Duration(
      milliseconds: mode == TransitionMode.spring ? springMs : standardMs,
    );
  }
}

abstract final class ExteraTypography {
  static const String systemFamily = 'Adwaita Sans';
  static const String builtInFamily = 'Roboto';
  static const String interFamily = 'Inter';
  static const String monoFamily = 'RobotoMono';

  static const List<String> fallbackChain = <String>[
    'Roboto',
    'Inter',
    'Noto Sans',
    'Adwaita Sans',
    'Segoe UI',
    'Noto Color Emoji',
    'Segoe UI Emoji',
    'Noto Sans Symbols',
    'Noto Sans Symbols 2',
    'Noto Sans Math',
    'Segoe UI Symbol',
    'DejaVu Sans',
    'Noto Sans CJK SC',
    'Noto Sans CJK TC',
    'Noto Sans CJK JP',
    'Noto Sans CJK KR',
    'Microsoft YaHei UI',
    'Yu Gothic UI',
    'Malgun Gothic',
    'Noto Sans Arabic',
    'Noto Sans Hebrew',
    'Noto Sans Devanagari',
    'Noto Sans Thai',
    'Noto Sans Armenian',
    'Noto Sans Georgian',
    'Iosevka Nerd Font',
    'JetBrainsMono Nerd Font Mono',
    'JetBrainsMono Nerd Font',
    'FiraCode Nerd Font',
    'DejaVu Serif',
  ];

  static String fontFamily(FontMode mode) {
    switch (mode) {
      case FontMode.system:
        return systemFamily;
      case FontMode.builtIn:
        return builtInFamily;
      case FontMode.inter:
        return interFamily;
    }
  }
}

abstract final class ExteraTokens {
  static const double railWidth = 72.0;
  static const double topBarHeight = 54.0;
  static const double floatingPillHeight = 46.0;
  static const double dialogAvatarSize = 52.0;
  static const double dialogRowTwoLineHeight = 70.0;
  static const double dialogRowThreeLineHeight = 82.0;
  static const double bubbleJoinedRadius = 6.0;
  static const double replyRadius = 5.0;
  static const double classicComposerHeight = 48.0;
  static const double floatingComposerHeight = 48.0;
  static const double maxBubbleWidth = 440.0;
  static const double wideCenterMaxWidth = 780.0;

  static const List<Color> peerColors = <Color>[
    Color(0xFFE17076),
    Color(0xFFEAA368),
    Color(0xFFA695E7),
    Color(0xFF7BC862),
    Color(0xFF6EC9CB),
    Color(0xFF65AADD),
    Color(0xFFEE7AAE),
  ];

  static Color peerColor(int colorIndex) {
    return peerColors[colorIndex.abs() % peerColors.length];
  }

  static const List<Color> monetSeedColors = <Color>[
    Color(0xFF399EF3), // Telegram Blue
    Color(0xFF2AA89B), // Ocean Teal
    Color(0xFF7D7BE6), // Iris Violet
    Color(0xFFD96B8A), // Berry Rose
    Color(0xFFD69445), // Warm Amber
    Color(0xFF5CA86A), // Forest Sage
  ];
}

class ExteraPalette {
  const ExteraPalette({
    required this.mode,
    required this.brightness,
    required this.windowBg,
    required this.settingsCanvas,
    required this.settingsCard,
    required this.railBg,
    required this.railActiveBg,
    required this.headerBg,
    required this.composerBg,
    required this.searchBg,
    required this.cardBg,
    required this.elevatedBg,
    required this.chatCanvas,
    required this.wallpaperColors,
    required this.inBubble,
    required this.outBubble,
    required this.outBubbleGradientTop,
    required this.serviceBg,
    required this.serviceText,
    required this.selectedRowSoft,
    required this.selectedRowSolid,
    required this.hoverRow,
    required this.pinnedRow,
    required this.divider,
    required this.hairlineGlare,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.inTime,
    required this.outTime,
    required this.outCheck,
    required this.outText,
    required this.inReplyLine,
    required this.outReplyLine,
    required this.accent,
    required this.accentSoft,
    required this.unreadBadge,
    required this.mutedBadge,
    required this.onlineDot,
    required this.danger,
  });

  final ExteraThemeMode mode;
  final Brightness brightness;
  final Color windowBg;
  final Color settingsCanvas;
  final Color settingsCard;
  final Color railBg;
  final Color railActiveBg;
  final Color headerBg;
  final Color composerBg;
  final Color searchBg;
  final Color cardBg;
  final Color elevatedBg;
  final Color chatCanvas;
  final List<Color> wallpaperColors;
  final Color inBubble;
  final Color outBubble;
  final Color? outBubbleGradientTop;
  final Color serviceBg;
  final Color serviceText;
  final Color selectedRowSoft;
  final Color selectedRowSolid;
  final Color hoverRow;
  final Color pinnedRow;
  final Color divider;
  final Color hairlineGlare;
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;
  final Color inTime;
  final Color outTime;
  final Color outCheck;
  final Color outText;
  final Color inReplyLine;
  final Color outReplyLine;
  final Color accent;
  final Color accentSoft;
  final Color unreadBadge;
  final Color mutedBadge;
  final Color onlineDot;
  final Color danger;

  bool get isDark => brightness == Brightness.dark;

  Color get onAccent =>
      accent.computeLuminance() > 0.42 ? const Color(0xFF0E1621) : Colors.white;

  Color get iconPrimary => textPrimary.withValues(alpha: 0.92);

  Color get iconSecondary => Color.lerp(textPrimary, textSecondary, 0.30)!;

  // darkblue.attheme — official default dark theme in exteraGram-new.
  static const ExteraPalette darkBlue = ExteraPalette(
    mode: ExteraThemeMode.darkBlue,
    brightness: Brightness.dark,
    windowBg: Color(0xFF1D2733),
    settingsCanvas: Color(0xFF0E141B),
    settingsCard: Color(0xFF17212B),
    railBg: Color(0xFF1B242F),
    railActiveBg: Color(0xFF25303E),
    headerBg: Color(0xFF242D39),
    composerBg: Color(0xFF212D3B),
    searchBg: Color(0xFF2A394B),
    cardBg: Color(0xFF17212B),
    elevatedBg: Color(0xFF263344),
    chatCanvas: Color(0xFF151E27),
    wallpaperColors: <Color>[
      Color(0xFF2E547A),
      Color(0xFF214262),
      Color(0xFF396794),
      Color(0xFF1D354F),
    ],
    inBubble: Color(0xFF232E3B),
    outBubble: Color(0xFF3E618A),
    outBubbleGradientTop: null,
    serviceBg: Color(0x82354251),
    serviceText: Color(0xFFFFFFFF),
    selectedRowSoft: Color(0x16FFFFFF),
    selectedRowSolid: Color(0xFF2B5278),
    hoverRow: Color(0x14E6F7FF),
    pinnedRow: Color(0x08FFFFFF),
    divider: Color(0x66000000),
    hairlineGlare: Color(0x22FFFFFF),
    textPrimary: Color(0xFFFFFFFF),
    textSecondary: Color(0xFF7D8B99),
    textMuted: Color(0xFF737F8B),
    inTime: Color(0xD98091A0),
    outTime: Color(0xFF8FBCDF),
    outCheck: Color(0xFF87C7FF),
    outText: Color(0xFFFAFAFA),
    inReplyLine: Color(0xFF79C4FC),
    outReplyLine: Color(0xFF9ACDFF),
    accent: Color(0xFF79C4FC),
    accentSoft: Color(0x2279C4FC),
    unreadBadge: Color(0xFF64B5EF),
    mutedBadge: Color(0xFF3E5263),
    onlineDot: Color(0xFF64B5EF),
    danger: Color(0xFFEE686F),
  );

  // night.attheme — clean charcoal dark theme with subtle vertical out-bubble gradient.
  static const ExteraPalette night = ExteraPalette(
    mode: ExteraThemeMode.night,
    brightness: Brightness.dark,
    windowBg: Color(0xFF181819),
    settingsCanvas: Color(0xFF0B0D10),
    settingsCard: Color(0xFF15181E),
    railBg: Color(0xFF242426),
    railActiveBg: Color(0xFF2E2E32),
    headerBg: Color(0xFF232326),
    composerBg: Color(0xFF1E1E1F),
    searchBg: Color(0xFF2D2D2D),
    cardBg: Color(0xFF15181E),
    elevatedBg: Color(0xFF252528),
    chatCanvas: Color(0xFF0F0F10),
    wallpaperColors: <Color>[
      Color(0xFF2C3B57),
      Color(0xFF1D232E),
      Color(0xFF3A4E73),
      Color(0xFF202A3C),
    ],
    inBubble: Color(0xFF1F2123),
    outBubble: Color(0xFF366CAF),
    outBubbleGradientTop: Color(0xFF3B8CB9),
    serviceBg: Color(0x96373737),
    serviceText: Color(0xFFFFFFFF),
    selectedRowSoft: Color(0x14FFFFFF),
    selectedRowSolid: Color(0xFF2C5B8B),
    hoverRow: Color(0x0DFFFFFF),
    pinnedRow: Color(0x08FFFFFF),
    divider: Color(0x70000000),
    hairlineGlare: Color(0x20FFFFFF),
    textPrimary: Color(0xFFFFFFFF),
    textSecondary: Color(0xFF7D7D7D),
    textMuted: Color(0xFF6A6A6A),
    inTime: Color(0xFF7D7F81),
    outTime: Color(0xFF94D3F6),
    outCheck: Color(0xE1C9F0FF),
    outText: Color(0xFFFAFAFA),
    inReplyLine: Color(0xFF79C4FC),
    outReplyLine: Color(0xFF7ECEFF),
    accent: Color(0xFF6CB6F8),
    accentSoft: Color(0x22399EF3),
    unreadBadge: Color(0xFF399EF3),
    mutedBadge: Color(0xFF454545),
    onlineDot: Color(0xFF37A4F9),
    danger: Color(0xFFEE686F),
  );

  // AMOLED / Monet Black — true black canvas with crisp tonal elevation.
  static const ExteraPalette amoled = ExteraPalette(
    mode: ExteraThemeMode.amoled,
    brightness: Brightness.dark,
    windowBg: Color(0xFF090A0C),
    settingsCanvas: Color(0xFF000000),
    settingsCard: Color(0xFF141517),
    railBg: Color(0xFF000000),
    railActiveBg: Color(0xFF17191E),
    headerBg: Color(0xFF0C0D10),
    composerBg: Color(0xFF0A0B0D),
    searchBg: Color(0xFF181A1F),
    cardBg: Color(0xFF141517),
    elevatedBg: Color(0xFF1B1D23),
    chatCanvas: Color(0xFF000000),
    wallpaperColors: <Color>[
      Color(0xFF21364F),
      Color(0xFF182233),
      Color(0xFF294466),
      Color(0xFF151E2B),
    ],
    inBubble: Color(0xFF17191E),
    outBubble: Color(0xFF2B5A94),
    outBubbleGradientTop: null,
    serviceBg: Color(0x9024262C),
    serviceText: Color(0xFFFFFFFF),
    selectedRowSoft: Color(0x14FFFFFF),
    selectedRowSolid: Color(0xFF27548A),
    hoverRow: Color(0x0CFFFFFF),
    pinnedRow: Color(0x06FFFFFF),
    divider: Color(0x1EFFFFFF),
    hairlineGlare: Color(0x1FFFFFFF),
    textPrimary: Color(0xFFF3F4F6),
    textSecondary: Color(0xFF8A8E96),
    textMuted: Color(0xFF6F747D),
    inTime: Color(0xFF7D828A),
    outTime: Color(0xFF9ED4F8),
    outCheck: Color(0xFF9ED4F8),
    outText: Color(0xFFFAFAFA),
    inReplyLine: Color(0xFF64B5EF),
    outReplyLine: Color(0xFF9DD7FA),
    accent: Color(0xFF64B5EF),
    accentSoft: Color(0x22399EF3),
    unreadBadge: Color(0xFF399EF3),
    mutedBadge: Color(0xFF353840),
    onlineDot: Color(0xFF399EF3),
    danger: Color(0xFFF28B82),
  );

  // day.attheme — clean light theme with soft vertical out-bubble gradient.
  static const ExteraPalette day = ExteraPalette(
    mode: ExteraThemeMode.day,
    brightness: Brightness.light,
    windowBg: Color(0xFFFFFFFF),
    settingsCanvas: Color(0xFFF0F2F5),
    settingsCard: Color(0xFFFFFFFF),
    railBg: Color(0xFFF5F6F8),
    railActiveBg: Color(0xFFE6EEF6),
    headerBg: Color(0xFFFFFFFF),
    composerBg: Color(0xFFFFFFFF),
    searchBg: Color(0xFFF2F4F5),
    cardBg: Color(0xFFFFFFFF),
    elevatedBg: Color(0xFFF1F1F3),
    chatCanvas: Color(0xFFEAF0F6),
    wallpaperColors: <Color>[
      Color(0xFFDBDDBB),
      Color(0xFF6BA587),
      Color(0xFFD5D88D),
      Color(0xFF88B884),
    ],
    inBubble: Color(0xFFFFFFFF),
    outBubble: Color(0xFF2D7ED5),
    outBubbleGradientTop: Color(0xFF5CB6E0),
    serviceBg: Color(0xD8FFFFFF),
    serviceText: Color(0xFF383838),
    selectedRowSoft: Color(0x10000000),
    selectedRowSolid: Color(0xFF419FD9),
    hoverRow: Color(0x0A000000),
    pinnedRow: Color(0x06000000),
    divider: Color(0xFFE6E6E6),
    hairlineGlare: Color(0x1A000000),
    textPrimary: Color(0xFF1A1D21),
    textSecondary: Color(0xFF75787A),
    textMuted: Color(0xFF808080),
    inTime: Color(0xFF939599),
    outTime: Color(0xFFC7E6FF),
    outCheck: Color(0xF5FFFFFF),
    outText: Color(0xFFFFFFFF),
    inReplyLine: Color(0xFF3E91E0),
    outReplyLine: Color(0xFFFFFFFF),
    accent: Color(0xFF298ACF),
    accentSoft: Color(0x1C298ACF),
    unreadBadge: Color(0xFF24AEF7),
    mutedBadge: Color(0xFFBEC3C7),
    onlineDot: Color(0xFF29A8E7),
    danger: Color(0xFFE6555E),
  );

  // arctic.attheme — cool blue-tinted light theme.
  static const ExteraPalette arcticBlue = ExteraPalette(
    mode: ExteraThemeMode.arcticBlue,
    brightness: Brightness.light,
    windowBg: Color(0xFFFFFFFF),
    settingsCanvas: Color(0xFFF0F3F8),
    settingsCard: Color(0xFFFFFFFF),
    railBg: Color(0xFFF3F6FA),
    railActiveBg: Color(0xFFE2ECF7),
    headerBg: Color(0xFFFFFFFF),
    composerBg: Color(0xFFFFFFFF),
    searchBg: Color(0xFFF2F4F5),
    cardBg: Color(0xFFFFFFFF),
    elevatedBg: Color(0xFFEFF3F8),
    chatCanvas: Color(0xFFD8E4F3),
    wallpaperColors: <Color>[
      Color(0xFFE0E7ED),
      Color(0xFFBED7F3),
      Color(0xFFE0E8F3),
      Color(0xFFC8DBF3),
    ],
    inBubble: Color(0xFFFFFFFF),
    outBubble: Color(0xFF3490EB),
    outBubbleGradientTop: null,
    serviceBg: Color(0x66547897),
    serviceText: Color(0xFFFFFFFF),
    selectedRowSoft: Color(0x12000000),
    selectedRowSolid: Color(0xFF3490EB),
    hoverRow: Color(0x0A000000),
    pinnedRow: Color(0x06000000),
    divider: Color(0xFFE4E8EE),
    hairlineGlare: Color(0x1A000000),
    textPrimary: Color(0xFF1A1D21),
    textSecondary: Color(0xFF75787A),
    textMuted: Color(0xFF848688),
    inTime: Color(0xFFA1AAB3),
    outTime: Color(0xC0FFFFFF),
    outCheck: Color(0xD8FFFFFF),
    outText: Color(0xFFFFFFFF),
    inReplyLine: Color(0xFF4197E9),
    outReplyLine: Color(0xFFFFFFFF),
    accent: Color(0xFF2187EF),
    accentSoft: Color(0x1E2187EF),
    unreadBadge: Color(0xFF0BABFF),
    mutedBadge: Color(0xFFBEC3C7),
    onlineDot: Color(0xFF309EED),
    danger: Color(0xFFE6555E),
  );

  static ExteraPalette of(ExteraThemeMode mode, {int monetSeedIndex = 0}) {
    switch (mode) {
      case ExteraThemeMode.darkBlue:
        return darkBlue;
      case ExteraThemeMode.night:
        return night;
      case ExteraThemeMode.amoled:
        return amoled;
      case ExteraThemeMode.day:
        return day;
      case ExteraThemeMode.arcticBlue:
        return arcticBlue;
      case ExteraThemeMode.monetDark:
        return _buildMonet(
          mode: mode,
          brightness: Brightness.dark,
          amoled: false,
          seed: ExteraTokens.monetSeedColors[
              monetSeedIndex.abs() % ExteraTokens.monetSeedColors.length],
        );
      case ExteraThemeMode.monetBlack:
        return _buildMonet(
          mode: mode,
          brightness: Brightness.dark,
          amoled: true,
          seed: ExteraTokens.monetSeedColors[
              monetSeedIndex.abs() % ExteraTokens.monetSeedColors.length],
        );
      case ExteraThemeMode.monetLight:
        return _buildMonet(
          mode: mode,
          brightness: Brightness.light,
          amoled: false,
          seed: ExteraTokens.monetSeedColors[
              monetSeedIndex.abs() % ExteraTokens.monetSeedColors.length],
        );
    }
  }

  static ExteraPalette _buildMonet({
    required ExteraThemeMode mode,
    required Brightness brightness,
    required bool amoled,
    required Color seed,
  }) {
    final hsl = HSLColor.fromColor(seed);
    Color tone(double saturation, double lightness) {
      return hsl
          .withSaturation(saturation.clamp(0.0, 1.0))
          .withLightness(lightness.clamp(0.0, 1.0))
          .toColor();
    }

    if (brightness == Brightness.dark) {
      final accent = tone((hsl.saturation * 0.85).clamp(0.38, 0.85), 0.72);
      final outBubble = tone((hsl.saturation * 0.65).clamp(0.30, 0.68), 0.36);
      final windowBg = amoled ? const Color(0xFF0A0B0D) : tone(0.14, 0.11);
      final settingsCanvas =
          amoled ? const Color(0xFF000000) : tone(0.14, 0.065);
      final settingsCard = amoled ? tone(0.12, 0.095) : tone(0.15, 0.125);
      final railBg = amoled ? const Color(0xFF000000) : tone(0.14, 0.09);
      final headerBg = amoled ? const Color(0xFF0D0E12) : tone(0.15, 0.13);
      final chatCanvas = amoled ? const Color(0xFF000000) : tone(0.15, 0.07);
      return ExteraPalette(
        mode: mode,
        brightness: Brightness.dark,
        windowBg: windowBg,
        settingsCanvas: settingsCanvas,
        settingsCard: settingsCard,
        railBg: railBg,
        railActiveBg: tone(0.24, amoled ? 0.13 : 0.18),
        headerBg: headerBg,
        composerBg: amoled ? const Color(0xFF0B0C0F) : tone(0.14, 0.12),
        searchBg: tone(0.16, amoled ? 0.11 : 0.17),
        cardBg: settingsCard,
        elevatedBg: tone(0.16, amoled ? 0.13 : 0.19),
        chatCanvas: chatCanvas,
        wallpaperColors: amoled
            ? <Color>[
                tone(0.38, 0.28),
                tone(0.24, 0.16),
                tone(0.42, 0.32),
                tone(0.22, 0.14),
              ]
            : <Color>[
                tone(0.40, 0.32),
                tone(0.28, 0.22),
                tone(0.44, 0.36),
                tone(0.26, 0.20),
              ],
        inBubble: tone(0.15, amoled ? 0.10 : 0.15),
        outBubble: outBubble,
        outBubbleGradientTop: null,
        serviceBg: tone(0.16, 0.22).withValues(alpha: 0.65),
        serviceText: const Color(0xFFFFFFFF),
        selectedRowSoft: accent.withValues(alpha: 0.14),
        selectedRowSolid: tone(0.45, 0.34),
        hoverRow: const Color(0x0DFFFFFF),
        pinnedRow: const Color(0x07FFFFFF),
        divider: amoled ? const Color(0x1EFFFFFF) : const Color(0x48000000),
        hairlineGlare: const Color(0x20FFFFFF),
        textPrimary: const Color(0xFFF1F2F4),
        textSecondary: tone(0.10, 0.62),
        textMuted: tone(0.08, 0.52),
        inTime: tone(0.08, 0.55),
        outTime: tone(0.42, 0.80),
        outCheck: tone(0.45, 0.84),
        outText: const Color(0xFFFAFAFA),
        inReplyLine: accent,
        outReplyLine: tone(0.48, 0.84),
        accent: accent,
        accentSoft: accent.withValues(alpha: 0.18),
        unreadBadge: accent,
        mutedBadge: tone(0.10, 0.28),
        onlineDot: accent,
        danger: const Color(0xFFF28B82),
      );
    }

    final accent = tone((hsl.saturation * 0.82).clamp(0.40, 0.85), 0.48);
    final outBubble = tone((hsl.saturation * 0.72).clamp(0.40, 0.78), 0.48);
    return ExteraPalette(
      mode: mode,
      brightness: Brightness.light,
      windowBg: tone(0.18, 0.98),
      settingsCanvas: tone(0.20, 0.94),
      settingsCard: const Color(0xFFFFFFFF),
      railBg: tone(0.20, 0.95),
      railActiveBg: tone(0.32, 0.89),
      headerBg: tone(0.18, 0.98),
      composerBg: tone(0.18, 0.98),
      searchBg: tone(0.22, 0.93),
      cardBg: const Color(0xFFFFFFFF),
      elevatedBg: tone(0.20, 0.94),
      chatCanvas: tone(0.26, 0.91),
      wallpaperColors: <Color>[
        tone(0.24, 0.92),
        tone(0.30, 0.86),
        tone(0.22, 0.93),
        tone(0.28, 0.88),
      ],
      inBubble: const Color(0xFFFFFFFF),
      outBubble: outBubble,
      outBubbleGradientTop: null,
      serviceBg: const Color(0xCCFFFFFF),
      serviceText: const Color(0xFF282B30),
      selectedRowSoft: accent.withValues(alpha: 0.13),
      selectedRowSolid: accent,
      hoverRow: const Color(0x0A000000),
      pinnedRow: const Color(0x05000000),
      divider: tone(0.12, 0.88),
      hairlineGlare: const Color(0x1A000000),
      textPrimary: const Color(0xFF1A1D21),
      textSecondary: tone(0.08, 0.45),
      textMuted: tone(0.06, 0.54),
      inTime: tone(0.06, 0.58),
      outTime: const Color(0xD8FFFFFF),
      outCheck: const Color(0xF5FFFFFF),
      outText: const Color(0xFFFFFFFF),
      inReplyLine: accent,
      outReplyLine: const Color(0xFFFFFFFF),
      accent: accent,
      accentSoft: accent.withValues(alpha: 0.16),
      unreadBadge: accent,
      mutedBadge: const Color(0xFFBDC3C9),
      onlineDot: accent,
      danger: const Color(0xFFE6555E),
    );
  }

  static ExteraPalette resolve(
    ExteraThemeMode mode, {
    int monetSeedIndex = 0,
    Map<String, int> customColors = const <String, int>{},
  }) {
    final base = of(mode, monetSeedIndex: monetSeedIndex);
    if (customColors.isEmpty) {
      return base;
    }

    Color? colorFor(String key) {
      final raw = customColors[key];
      return raw != null ? Color(raw & 0xFFFFFFFF) : null;
    }

    final windowBg = colorFor('windowBg') ?? base.windowBg;
    final brightness = colorFor('windowBg') != null
        ? (windowBg.computeLuminance() < 0.45
            ? Brightness.dark
            : Brightness.light)
        : base.brightness;
    final isDarkResolved = brightness == Brightness.dark;
    final chatCanvas = colorFor('chatBg') ?? base.chatCanvas;
    final panelBg = colorFor('panelBg');
    final glassSurface = colorFor('glassSurface');
    final headerBg = panelBg ?? glassSurface ?? base.headerBg;
    final composerBg = panelBg ?? glassSurface ?? base.composerBg;
    final elevatedBg = panelBg ??
        (glassSurface != null
            ? Color.alphaBlend(glassSurface.withValues(alpha: 0.45), windowBg)
            : base.elevatedBg);
    final inBubble = colorFor('bubbleIn') ?? base.inBubble;
    final outBubbleRaw = colorFor('bubbleOut');
    final outBubble = outBubbleRaw ?? base.outBubble;
    final textPrimary = colorFor('textPrimary') ?? base.textPrimary;
    final textSecondary = colorFor('textSecondary') ?? base.textSecondary;
    final accent = colorFor('accent') ?? base.accent;
    final accentChanged = colorFor('accent') != null;

    final outLuminance = outBubble.computeLuminance();
    final outText = outBubbleRaw != null
        ? (outLuminance > 0.48 ? const Color(0xFF1A1D21) : const Color(0xFFFAFAFA))
        : base.outText;
    final outTime = outBubbleRaw != null
        ? outText.withValues(alpha: 0.72)
        : base.outTime;
    final serviceBg = glassSurface ?? base.serviceBg;
    final serviceText = glassSurface != null
        ? (serviceBg.computeLuminance() > 0.48
            ? const Color(0xFF282B30)
            : const Color(0xFFFFFFFF))
        : base.serviceText;

    return ExteraPalette(
      mode: base.mode,
      brightness: brightness,
      windowBg: windowBg,
      settingsCanvas: colorFor('windowBg') != null
          ? (isDarkResolved
                  ? Color.lerp(windowBg, Colors.black, 0.28)!
                  : Color.lerp(windowBg, const Color(0xFFE9EDF2), 0.55)!)
              .withValues(alpha: 1.0)
          : base.settingsCanvas.withValues(alpha: 1.0),
      settingsCard: colorFor('windowBg') != null ? windowBg : base.settingsCard,
      railBg: colorFor('windowBg') != null
          ? (isDarkResolved
              ? Color.lerp(windowBg, Colors.black, 0.14)!
              : Color.lerp(windowBg, const Color(0xFFEFF2F6), 0.65)!)
          : base.railBg,
      railActiveBg: panelBg ??
          (accentChanged
              ? accent.withValues(alpha: 0.16)
              : base.railActiveBg),
      headerBg: headerBg,
      composerBg: composerBg,
      searchBg: panelBg ?? base.searchBg,
      cardBg: colorFor('windowBg') != null ? windowBg : base.cardBg,
      elevatedBg: elevatedBg,
      chatCanvas: chatCanvas,
      wallpaperColors: colorFor('chatBg') != null
          ? <Color>[
              chatCanvas,
              Color.lerp(chatCanvas, accent, 0.14)!,
              Color.lerp(chatCanvas, windowBg, 0.35)!,
              Color.lerp(chatCanvas, Colors.black, isDarkResolved ? 0.22 : 0.06)!,
            ]
          : base.wallpaperColors,
      inBubble: inBubble,
      outBubble: outBubble,
      outBubbleGradientTop:
          outBubbleRaw != null ? null : base.outBubbleGradientTop,
      serviceBg: serviceBg,
      serviceText: serviceText,
      selectedRowSoft:
          accentChanged ? accent.withValues(alpha: 0.14) : base.selectedRowSoft,
      selectedRowSolid: accentChanged ? accent : base.selectedRowSolid,
      hoverRow: base.hoverRow,
      pinnedRow: base.pinnedRow,
      divider: colorFor('windowBg') != null
          ? (isDarkResolved
              ? const Color(0x24FFFFFF)
              : const Color(0x18000000))
          : base.divider,
      hairlineGlare: base.hairlineGlare,
      textPrimary: textPrimary,
      textSecondary: textSecondary,
      textMuted: colorFor('textSecondary') != null
          ? textSecondary.withValues(alpha: 0.78)
          : base.textMuted,
      inTime: colorFor('textSecondary') != null
          ? textSecondary.withValues(alpha: 0.85)
          : base.inTime,
      outTime: outTime,
      outCheck: outBubbleRaw != null ? outText.withValues(alpha: 0.88) : base.outCheck,
      outText: outText,
      inReplyLine: accentChanged ? accent : base.inReplyLine,
      outReplyLine: outBubbleRaw != null ? outText : base.outReplyLine,
      accent: accent,
      accentSoft: accentChanged ? accent.withValues(alpha: 0.18) : base.accentSoft,
      unreadBadge: accentChanged ? accent : base.unreadBadge,
      mutedBadge: base.mutedBadge,
      onlineDot: accentChanged ? accent : base.onlineDot,
      danger: base.danger,
    );
  }
}
