import 'dart:ui';

import 'extera_theme.dart';

/// Codec for Telegram `.attheme` (signed ARGB32) and `.tdesktop-theme`
/// (`#RRGGBB` / `#RRGGBBAA`) theme files, mapped onto Extera custom theme tokens.
abstract final class AtThemeCodec {
  static const List<String> tokenKeys = <String>[
    'accent',
    'windowBg',
    'chatBg',
    'bubbleOut',
    'bubbleIn',
    'panelBg',
    'textPrimary',
    'textSecondary',
    'glassSurface',
  ];

  static const Map<String, List<String>> _tokenCandidates =
      <String, List<String>>{
    'accent': <String>[
      'chats_actionBackground',
      'windowBackgroundWhiteBlueText4',
      'windowBackgroundWhiteBlueHeader',
      'switch2TrackChecked',
      'checkboxCheck',
      'featuredStickers_addButton',
      'actionBarDefault',
      // .tdesktop-theme
      'windowBgActive',
      'activeButtonBg',
      'dialogsUnreadBg',
      'lightButtonFg',
    ],
    'windowBg': <String>[
      'windowBackgroundWhite',
      'windowBackgroundGray',
      'chats_background',
      // .tdesktop-theme
      'windowBg',
      'dialogsBg',
      'mainMenuBg',
    ],
    'chatBg': <String>[
      'chat_wallpaper',
      'chat_wallpaper_gradient_to',
      'chat_wallpaper_gradient_to1',
      // .tdesktop-theme
      'historyBg',
      'wallpaperBg',
      'boxBg',
      'windowBg',
    ],
    'bubbleOut': <String>[
      'chat_outBubble',
      'chat_outBubbleSelected',
      'chat_outBubbleGradient',
      // .tdesktop-theme
      'msgOutBg',
      'msgOutBgSelected',
    ],
    'bubbleIn': <String>[
      'chat_inBubble',
      'chat_inBubbleSelected',
      // .tdesktop-theme
      'msgInBg',
      'msgInBgSelected',
    ],
    'panelBg': <String>[
      'chat_messagePanelBackground',
      'actionBarDefault',
      'dialogBackground',
      // .tdesktop-theme
      'historyComposeAreaBg',
      'topBarBg',
      'sideBarBg',
      'dialogsBg',
    ],
    'textPrimary': <String>[
      'windowBackgroundWhiteBlackText',
      'chat_messageTextIn',
      'chats_name',
      'actionBarDefaultTitle',
      // .tdesktop-theme
      'windowFg',
      'historyTextInFg',
      'dialogsNameFg',
    ],
    'textSecondary': <String>[
      'windowBackgroundWhiteGrayText',
      'windowBackgroundWhiteGrayText2',
      'chats_message',
      'chat_inTimeText',
      // .tdesktop-theme
      'windowSubTextFg',
      'dialogsTextFg',
      'msgInDateFg',
    ],
    'glassSurface': <String>[
      'chat_serviceBackground',
      'chat_messagePanelBackground',
      'windowBackgroundGray',
      // .tdesktop-theme
      'msgServiceBg',
      'windowBgOver',
      'dialogsBgOver',
    ],
  };

  /// Extracts a human-readable theme name from header comments if present.
  static String parseName(String content) {
    final lines = content.split(RegExp(r'\r?\n'));
    for (final rawLine in lines.take(8)) {
      final trimmed = rawLine.trim();
      if (trimmed.startsWith('//')) {
        final candidate = trimmed.substring(2).trim();
        if (candidate.isNotEmpty) {
          return candidate;
        }
      } else if (trimmed.startsWith('#') && !RegExp(r'^#[0-9a-fA-F]{6,8}$').hasMatch(trimmed)) {
        final candidate = trimmed.substring(1).trim();
        if (candidate.isNotEmpty) {
          return candidate;
        }
      }
    }
    return '';
  }

  /// Parses `.attheme` or `.tdesktop-theme` source text into normalized
  /// `customThemeColors` ARGB32 integers keyed by [tokenKeys].
  static Map<String, int> parse(String content) {
    if (content.trim().isEmpty) {
      return const <String, int>{};
    }

    final stripped = _stripBlockComments(content);
    final rawPairs = <String, String>{};
    final lines = stripped.split(RegExp(r'\r?\n'));

    for (final rawLine in lines) {
      final line = _stripLineComment(rawLine).trim();
      if (line.isEmpty) {
        continue;
      }

      // .attheme uses `key=value`; .tdesktop-theme uses `key: value;`
      final eqIdx = line.indexOf('=');
      final colonIdx = line.indexOf(':');

      if (eqIdx > 0 && (colonIdx < 0 || eqIdx < colonIdx)) {
        final key = line.substring(0, eqIdx).trim();
        final value = line.substring(eqIdx + 1).trim();
        if (key.isNotEmpty && value.isNotEmpty) {
          rawPairs[key] = value;
        }
      } else if (colonIdx > 0) {
        final key = line.substring(0, colonIdx).trim();
        var value = line.substring(colonIdx + 1).trim();
        if (value.endsWith(';')) {
          value = value.substring(0, value.length - 1).trim();
        }
        if (key.isNotEmpty && value.isNotEmpty) {
          rawPairs[key] = value;
        }
      }
    }

    final resolved = <String, int>{};
    for (final key in rawPairs.keys) {
      final color = _resolveColorValue(key, rawPairs, <String>{});
      if (color != null) {
        resolved[key] = color;
      }
    }

    final normalized = <String, int>{};
    for (final entry in _tokenCandidates.entries) {
      for (final candidate in entry.value) {
        final val = resolved[candidate];
        if (val != null) {
          normalized[entry.key] = val;
          break;
        }
      }
    }

    // Fallback: accept directly named customThemeColors keys if supplied.
    for (final key in tokenKeys) {
      if (!normalized.containsKey(key) && resolved.containsKey(key)) {
        normalized[key] = resolved[key]!;
      }
    }

    return Map<String, int>.unmodifiable(normalized);
  }

  /// Serializes custom token overrides and a base [ExteraPalette] to a valid
  /// `.attheme` string using signed ARGB32 integers.
  static String serialize(
    String name,
    Map<String, int> colors,
    ExteraPalette base,
  ) {
    final resolved = ExteraPalette.resolve(
      base.mode,
      customColors: colors,
    );

    int argb(String key, Color fallback) {
      final raw = colors[key];
      final unsigned = (raw ?? fallback.toARGB32()) & 0xFFFFFFFF;
      return unsigned.toSigned(32);
    }

    final safeName = name.trim().isEmpty ? 'exteraGram Custom' : name.trim();
    final entries = <String, int>{
      'windowBackgroundWhite': argb('windowBg', resolved.windowBg),
      'windowBackgroundGray': argb('windowBg', resolved.settingsCanvas),
      'windowBackgroundWhiteBlackText': argb('textPrimary', resolved.textPrimary),
      'windowBackgroundWhiteGrayText':
          argb('textSecondary', resolved.textSecondary),
      'windowBackgroundWhiteGrayText2':
          argb('textSecondary', resolved.textMuted),
      'windowBackgroundWhiteBlueText4': argb('accent', resolved.accent),
      'windowBackgroundWhiteBlueHeader': argb('accent', resolved.accent),
      'windowBackgroundWhiteRedText2': resolved.danger.toARGB32().toSigned(32),
      'actionBarDefault': argb('panelBg', resolved.headerBg),
      'actionBarDefaultTitle': argb('textPrimary', resolved.textPrimary),
      'chats_background': argb('windowBg', resolved.windowBg),
      'chats_name': argb('textPrimary', resolved.textPrimary),
      'chats_message': argb('textSecondary', resolved.textSecondary),
      'chats_actionBackground': argb('accent', resolved.accent),
      'switch2TrackChecked': argb('accent', resolved.accent),
      'checkboxCheck': argb('accent', resolved.accent),
      'chat_wallpaper': argb('chatBg', resolved.chatCanvas),
      'chat_inBubble': argb('bubbleIn', resolved.inBubble),
      'chat_outBubble': argb('bubbleOut', resolved.outBubble),
      'chat_messagePanelBackground': argb('panelBg', resolved.composerBg),
      'chat_messageTextIn': argb('textPrimary', resolved.textPrimary),
      'chat_messageTextOut': resolved.outText.toARGB32().toSigned(32),
      'chat_inTimeText': argb('textSecondary', resolved.inTime),
      'chat_outTimeText': resolved.outTime.toARGB32().toSigned(32),
      'chat_serviceBackground': argb('glassSurface', resolved.serviceBg),
      'divider': resolved.divider.toARGB32().toSigned(32),
    };

    final buf = StringBuffer()..writeln('// $safeName');
    for (final entry in entries.entries) {
      buf
        ..write(entry.key)
        ..write('=')
        ..writeln(entry.value);
    }
    return buf.toString();
  }

  static String _stripBlockComments(String input) {
    return input.replaceAll(RegExp(r'/\*[\s\S]*?\*/'), '');
  }

  static String _stripLineComment(String line) {
    // Preserve `#RRGGBB` / `#RRGGBBAA`, strip `// ...` comments.
    final idx = line.indexOf('//');
    if (idx < 0) {
      return line;
    }
    return line.substring(0, idx);
  }

  static int? _resolveColorValue(
    String key,
    Map<String, String> rawPairs,
    Set<String> visited,
  ) {
    if (!visited.add(key) || visited.length > 16) {
      return null;
    }
    final raw = rawPairs[key];
    if (raw == null) {
      return null;
    }
    final direct = _parseColorLiteral(raw);
    if (direct != null) {
      return direct;
    }
    if (rawPairs.containsKey(raw)) {
      return _resolveColorValue(raw, rawPairs, visited);
    }
    return null;
  }

  static int? _parseColorLiteral(String raw) {
    final v = raw.trim();
    if (v.isEmpty) {
      return null;
    }

    // .tdesktop-theme hex: #RRGGBB or #RRGGBBAA
    if (v.startsWith('#')) {
      final hex = v.substring(1);
      if (hex.length == 6) {
        final rgb = int.tryParse(hex, radix: 16);
        if (rgb != null) {
          return (0xFF000000 | rgb) & 0xFFFFFFFF;
        }
      } else if (hex.length == 8) {
        final rrggbbaa = int.tryParse(hex, radix: 16);
        if (rrggbbaa != null) {
          final rgb = (rrggbbaa >> 8) & 0x00FFFFFF;
          final alpha = rrggbbaa & 0xFF;
          return ((alpha << 24) | rgb) & 0xFFFFFFFF;
        }
      }
      return null;
    }

    // Explicit 0xAARRGGBB literal
    if (v.startsWith('0x') || v.startsWith('0X')) {
      final parsed = int.tryParse(v.substring(2), radix: 16);
      return parsed != null ? (parsed & 0xFFFFFFFF) : null;
    }

    // .attheme signed 32-bit ARGB integer
    final signed = int.tryParse(v);
    if (signed != null) {
      return signed & 0xFFFFFFFF;
    }
    return null;
  }
}
