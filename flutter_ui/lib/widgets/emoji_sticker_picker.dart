import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/apple_emoji_catalog.dart';
import '../kit/extera_kit.dart';
import '../models/chat_models.dart';
import '../state/chat_store.dart';
import '../state/extera_config.dart';
import '../theme/extera_motion.dart';
import '../theme/extera_theme.dart';
import 'animated_custom_emoji.dart';
import 'animated_media_frame.dart';
import 'apple_emoji_atlas.dart';
import 'extera_m3_controls.dart';
import 'glass_surface.dart';
import 'solar_icon.dart';
import 'sticker_pack_preview_modal.dart';

enum _PickerTab {
  emoji,
  custom,
  stickers,
  gif,
}

class EmojiStickerPicker extends StatefulWidget {
  const EmojiStickerPicker({
    super.key,
    required this.palette,
    required this.config,
    required this.store,
    required this.onEmojiSelected,
    this.onCustomEmojiSelected,
    required this.onClose,
  });

  final ExteraPalette palette;
  final ExteraConfig config;
  final ChatStore store;
  final ValueChanged<String> onEmojiSelected;
  final void Function(int docId, String fallbackEmoji)? onCustomEmojiSelected;
  final VoidCallback onClose;

  @override
  State<EmojiStickerPicker> createState() => _EmojiStickerPickerState();
}

class _EmojiStickerPickerState extends State<EmojiStickerPicker>
    with SingleTickerProviderStateMixin {
  static const List<String> _kDefaultRecentEmojis = <String>[
    '👍',
    '❤️',
    '🔥',
    '😂',
    '😍',
    '😭',
    '🥳',
    '🙏',
    '👏',
    '🤔',
    '🤩',
    '🤯',
    '💯',
    '⚡',
    '👀',
    '🫡',
  ];

  static const Map<String, String> _kEmojiKeywords = <String, String>{
    '😀': 'grin smile happy face',
    '😃': 'smile happy grin joy',
    '😄': 'laugh happy smile grin',
    '😁': 'beam grin teeth smile',
    '😅': 'sweat nervous laugh haha',
    '😂': 'laugh joy tears funny lol lmao',
    '🤣': 'rofl laugh rolling lmao funny',
    '😊': 'blush smile warm cute',
    '😇': 'angel halo innocent good',
    '🙂': 'slight smile fine',
    '😉': 'wink flirt',
    '😍': 'heart eyes love crush',
    '🥰': 'love hearts adore cute',
    '😘': 'kiss love mwah',
    '😎': 'cool sunglasses swag',
    '🤓': 'nerd glasses geek smart',
    '🧐': 'monocle inspect hmm',
    '🙄': 'eyeroll annoyed bruh',
    '😴': 'sleep tired zzz nap',
    '😪': 'sleepy tired tear',
    '🤯': 'mind blown explode shocked',
    '🥳': 'party celebrate birthday hooray',
    '😭': 'cry sob loud sad tears',
    '😢': 'sad cry tear upset',
    '😤': 'angry huff triumph mad',
    '😡': 'angry mad rage furious red',
    '🤬': 'cursing swear angry mad',
    '🥺': 'pleading puppy eyes cute',
    '🫠': 'melting melt awkward',
    '🫡': 'salute respect yes sir',
    '🤔': 'think thinking hmm',
    '🫣': 'peek shy hide',
    '😱': 'scream shock omg scared',
    '🤮': 'vomit sick puke gross',
    '🤒': 'sick fever ill',
    '😈': 'devil evil grin purple',
    '💀': 'skull dead rip skeleton',
    '👻': 'ghost boo halloween',
    '👽': 'alien ufo space',
    '🤖': 'robot bot ai',
    '💩': 'poop shit',
    '🤡': 'clown',
    '👋': 'wave hello hi bye',
    '👌': 'ok okay hand perfect',
    '✌️': 'peace victory two',
    '🤞': 'fingers crossed luck hope',
    '🤙': 'call shaka hang loose',
    '👍': 'thumbs up like approve yes good',
    '👎': 'thumbs down dislike no bad',
    '✊': 'fist punch power',
    '👏': 'clap applause bravo',
    '🙌': 'raised hands hooray praise',
    '🤝': 'handshake deal agree',
    '🙏': 'pray please thanks high five',
    '💪': 'muscle strong flex gym',
    '🫶': 'heart hands love',
    '👀': 'eyes look watch see',
    '❤️': 'heart love red like',
    '❤': 'heart love red like',
    '🧡': 'orange heart love',
    '💛': 'yellow heart love',
    '💚': 'green heart love',
    '💙': 'blue heart love',
    '💜': 'purple heart love',
    '🖤': 'black heart dark',
    '🤍': 'white heart',
    '💔': 'broken heart sad',
    '❤️‍🔥': 'fire heart burn passion',
    '🔥': 'fire lit flame hot burn',
    '✨': 'sparkles shine magic stars',
    '⭐': 'star favorite gold',
    '🌟': 'glowing star bright',
    '⚡': 'lightning bolt flash zap fast',
    '💥': 'boom bang explosion',
    '💯': '100 hundred perfect real',
    '🎉': 'party celebrate confetti tada',
    '🎊': 'confetti celebrate',
    '🎁': 'gift present birthday',
    '🏆': 'trophy win winner champion',
    '🥇': 'gold medal first win',
    '💎': 'gem diamond crystal rich',
    '👑': 'crown king queen royal',
    '🚀': 'rocket launch moon space fast',
    '💰': 'money bag cash rich',
    '💸': 'money wings spend',
    '🎵': 'music note song',
    '🎶': 'music notes song',
    '🌞': 'sun sunny',
    '🌙': 'moon night crescent',
    '❄️': 'snow snowflake cold winter',
    '🌈': 'rainbow pride color',
    '🐶': 'dog puppy pet',
    '🐱': 'cat kitty pet',
    '🐸': 'frog pepe',
    '🦊': 'fox',
    '🐻': 'bear',
    '🐼': 'panda',
    '🦄': 'unicorn',
    '✅': 'check done yes ok tick',
    '❌': 'cross x no wrong cancel',
    '⚠️': 'warning alert caution',
    '⚠': 'warning alert caution',
    '❗': 'exclamation important alert',
    '❓': 'question mark why what',
    '🔒': 'lock private secure',
    '🔓': 'unlock open',
    '📌': 'pin',
    '📍': 'pin location map',
    '🔔': 'bell notification',
    '🔕': 'mute muted bell silent',
    '☕': 'coffee tea cafe',
    '🍺': 'beer drink cheers',
    '🍕': 'pizza food',
    '🍔': 'burger food',
    '🎂': 'cake birthday',
    '🎮': 'game gaming controller',
    '💻': 'laptop computer code dev',
    '📱': 'phone mobile',
    '🎧': 'headphones music audio listen',
    '🎬': 'movie film cinema clapper',
    '📷': 'camera photo picture',
    '🎤': 'mic microphone sing karaoke voice',
    '📚': 'books study read library',
    '📝': 'note memo write text edit',
    '📅': 'calendar date schedule',
    '⏰': 'alarm clock time wake',
    '⏳': 'hourglass wait timer',
    '💡': 'idea bulb light tip',
    '🔧': 'wrench fix tool settings',
    '⚙️': 'gear settings cog config',
    '⚙': 'gear settings cog config',
    '🔑': 'key password secret auth',
    '🛡️': 'shield security protect guard',
    '🛡': 'shield security protect guard',
    '📎': 'paperclip attach file',
    '📁': 'folder directory files',
    '🗑️': 'trash delete bin remove',
    '🗑': 'trash delete bin remove',
    '🔍': 'search magnifying glass find',
    '💬': 'speech bubble chat message talk',
    '📢': 'megaphone announce channel broadcast',
    '❤️‍🩹': 'healing heart bandaged recover',
    '🥹': 'holding back tears touched proud emotional',
    '💤': 'sleep zzz snooze tired',
    '🍵': 'tea matcha green drink',
    '🍣': 'sushi food japanese',
    '🍜': 'ramen noodles soup food',
    '🌮': 'taco food mexican',
    '🍩': 'donut dessert sweet',
    '🍎': 'apple fruit red',
    '🥑': 'avocado fruit green',
    '⚽': 'soccer football ball sport',
    '🏀': 'basketball sport ball',
    '✈️': 'airplane flight travel plane',
    '✈': 'airplane flight travel plane',
    '🚗': 'car drive auto vehicle',
    '🏠': 'house home building',
    '🌍': 'earth world globe planet',
    '🌊': 'wave ocean sea water',
    '☀️': 'sun sunny weather bright',
    '☀': 'sun sunny weather bright',
    '🌧️': 'rain cloud weather storm',
    '🌧': 'rain cloud weather storm',
    '🐈': 'cat kitty pet',
    '🦋': 'butterfly nature insect',
    '🌸': 'cherry blossom flower spring',
    '🌿': 'leaf herb plant nature',
  };

  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocus = FocusNode();
  final ScrollController _emojiScrollController = ScrollController();
  final ScrollController _customScrollController = ScrollController();
  final ScrollController _stickerScrollController = ScrollController();
  final ScrollController _packRailController = ScrollController();
  final ScrollController _customPackRailController = ScrollController();
  final GlobalKey _pickerBoxKey = GlobalKey();
  final GlobalKey _recentSectionKey = GlobalKey();
  final List<GlobalKey> _categorySectionKeys = List<GlobalKey>.generate(
    kAppleEmojiCategories.length,
    (_) => GlobalKey(),
  );
  final Map<int, GlobalKey> _customPackSectionKeys = <int, GlobalKey>{};

  _PickerTab _activeTab = _PickerTab.emoji;
  String _query = '';
  int _selectedSetIndex = 0;
  int _selectedCustomPackId = -1; // -1 = recent
  int _activeCategoryNavIndex = 0; // -2=recent, 0..7=apple, >=100=custom pack
  Timer? _gifDebounce;
  Timer? _stickerSearchDebounce;

  GlobalKey _keyForCustomPack(int setId) =>
      _customPackSectionKeys.putIfAbsent(setId, GlobalKey.new);

  late final AnimationController _entryCtrl;
  bool _closing = false;

  String? _toneMenuBaseEmoji;
  Offset? _toneMenuLocalPos;
  int? _previewStickerDocId;
  String _previewStickerEmoji = '';
  bool _previewStickerAnimated = false;
  Timer? _stickerPreviewTimer;
  List<({int navIdx, double offset})> _emojiSectionStops =
      const <({int navIdx, double offset})>[];
  List<({int idx, double offset})> _stickerSectionStops =
      const <({int idx, double offset})>[];

  List<String> get _recentEmojis => widget.store.config.recentEmojis.isNotEmpty
      ? widget.store.config.recentEmojis
      : _kDefaultRecentEmojis;

  Map<String, String> get _skinTonePrefs => widget.store.config.emojiSkinTones;

  void _scheduleStickerPreview(StickerEntry st) {
    _stickerPreviewTimer?.cancel();
    _stickerPreviewTimer = Timer(const Duration(milliseconds: 220), () {
      if (!mounted || st.docId == 0) return;
      setState(() {
        _previewStickerDocId = st.docId;
        _previewStickerEmoji = st.emoji;
        _previewStickerAnimated = st.isLottie || st.isWebm;
      });
    });
  }

  void _showStickerPreviewImmediate(StickerEntry st) {
    _stickerPreviewTimer?.cancel();
    if (st.docId == 0 || !mounted) return;
    setState(() {
      _previewStickerDocId = st.docId;
      _previewStickerEmoji = st.emoji;
      _previewStickerAnimated = st.isLottie || st.isWebm;
    });
  }

  void _hideStickerPreview() {
    _stickerPreviewTimer?.cancel();
    if (_previewStickerDocId != null && mounted) {
      setState(() {
        _previewStickerDocId = null;
        _previewStickerEmoji = '';
        _previewStickerAnimated = false;
      });
    }
  }

  void _handleEmojiScroll(ScrollNotification notification) {
    if (_query.trim().isNotEmpty || _emojiSectionStops.isEmpty) {
      return;
    }
    final px = notification.metrics.pixels + 12.0;
    var active = _emojiSectionStops.first.navIdx;
    for (final stop in _emojiSectionStops) {
      if (px >= stop.offset) {
        active = stop.navIdx;
      } else {
        break;
      }
    }
    if (active != _activeCategoryNavIndex) {
      setState(() => _activeCategoryNavIndex = active);
    }
  }

  void _handleStickerScroll(ScrollNotification notification) {
    if (_query.trim().isNotEmpty || _stickerSectionStops.isEmpty) {
      return;
    }
    final px = notification.metrics.pixels + 16.0;
    var active = _stickerSectionStops.first.idx;
    for (final stop in _stickerSectionStops) {
      if (px >= stop.offset) {
        active = stop.idx;
      } else {
        break;
      }
    }
    if (active != _selectedSetIndex) {
      setState(() => _selectedSetIndex = active);
      if (_packRailController.hasClients) {
        final railTarget = (active * 42.0 - 80.0)
            .clamp(0.0, _packRailController.position.maxScrollExtent);
        _packRailController.animateTo(
          railTarget,
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
        );
      }
    }
  }

  @override
  void initState() {
    super.initState();
    _entryCtrl = AnimationController(
      vsync: this,
      duration: ExteraSprings.snappyDuration,
      reverseDuration: ExteraSprings.dismissDuration,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      if (ExteraMotion.animationsEnabled(context)) {
        _entryCtrl.forward();
      } else {
        _entryCtrl.value = 1.0;
      }
    });
    widget.store.loadStickers();
  }

  Future<void> _handleClose() async {
    if (_closing) {
      return;
    }
    _closing = true;
    if (ExteraMotion.animationsEnabled(context) && _entryCtrl.value > 0.0) {
      await _entryCtrl.reverse();
    }
    if (mounted) {
      widget.onClose();
    }
  }

  @override
  void dispose() {
    _entryCtrl.dispose();
    _gifDebounce?.cancel();
    _stickerSearchDebounce?.cancel();
    _stickerPreviewTimer?.cancel();
    _searchController.dispose();
    _searchFocus.dispose();
    _emojiScrollController.dispose();
    _customScrollController.dispose();
    _stickerScrollController.dispose();
    _packRailController.dispose();
    _customPackRailController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    setState(() {
      _query = value;
      _toneMenuBaseEmoji = null;
    });
    if (_activeTab == _PickerTab.gif) {
      _gifDebounce?.cancel();
      _gifDebounce = Timer(const Duration(milliseconds: 250), () {
        if (mounted && _activeTab == _PickerTab.gif) {
          widget.store.searchGifs(_searchController.text);
        }
      });
    } else if (_activeTab == _PickerTab.stickers) {
      _stickerSearchDebounce?.cancel();
      _stickerSearchDebounce = Timer(const Duration(milliseconds: 280), () {
        if (mounted && _activeTab == _PickerTab.stickers) {
          widget.store.searchStickerSets(_searchController.text);
        }
      });
    }
  }

  void _clearSearch() {
    _searchController.clear();
    _gifDebounce?.cancel();
    _stickerSearchDebounce?.cancel();
    setState(() {
      _query = '';
      _toneMenuBaseEmoji = null;
    });
    if (_activeTab == _PickerTab.gif) {
      widget.store.searchGifs('');
    } else if (_activeTab == _PickerTab.stickers) {
      widget.store.searchStickerSets('');
    }
  }

  void _selectTab(_PickerTab tab) {
    if (_activeTab == tab) {
      return;
    }
    _gifDebounce?.cancel();
    _stickerSearchDebounce?.cancel();
    if (_activeTab == _PickerTab.stickers) {
      widget.store.searchStickerSets('');
    }
    if (tab == _PickerTab.stickers ||
        tab == _PickerTab.gif ||
        tab == _PickerTab.custom) {
      widget.store.loadStickers();
    }
    _searchController.clear();
    _stickerPreviewTimer?.cancel();
    setState(() {
      _activeTab = tab;
      _query = '';
      _toneMenuBaseEmoji = null;
      _previewStickerDocId = null;
    });
  }

  void _pickStandardEmoji(String emoji) {
    widget.store.updateConfig((c) => c.withRecentEmoji(emoji));
    widget.onEmojiSelected(emoji);
  }

  void _pickCustomEmoji(CustomEmojiEntryItem item) {
    if (item.docId != 0) {
      widget.store.updateConfig((c) => c.withRecentCustomEmoji(item.docId));
    }
    final fallback = item.emoji.isNotEmpty ? item.emoji : '✨';
    if (widget.onCustomEmojiSelected != null) {
      widget.onCustomEmojiSelected!(item.docId, fallback);
    } else {
      widget.onEmojiSelected(fallback);
    }
  }

  String _applySkinTone(String base, String tone) {
    final clean = normalizeAppleEmojiKey(base);
    if (tone.isEmpty) {
      return clean;
    }
    final zwjIdx = clean.indexOf('\u{200d}');
    if (zwjIdx > 0) {
      final cand =
          '${clean.substring(0, zwjIdx)}$tone${clean.substring(zwjIdx)}';
      if (kAppleEmojiIndex.containsKey(cand)) {
        return cand;
      }
    }
    final simple = '$clean$tone';
    return simple;
  }

  List<String> _skinToneOptions(String base) {
    final clean = normalizeAppleEmojiKey(base);
    final options = <String>[clean];
    for (final tone in kSkinToneModifiers) {
      final toned = _applySkinTone(clean, tone);
      if (kAppleEmojiIndex.containsKey(toned)) {
        options.add(toned);
      }
    }
    return options;
  }

  void _openSkinToneMenu(String base, BuildContext tileContext) {
    final boxObj = _pickerBoxKey.currentContext?.findRenderObject();
    final tileObj = tileContext.findRenderObject();
    if (boxObj is! RenderBox || tileObj is! RenderBox) {
      return;
    }
    final globalCenter =
        tileObj.localToGlobal(Offset(tileObj.size.width * 0.5, 0));
    final localPos = boxObj.globalToLocal(globalCenter);
    setState(() {
      _toneMenuBaseEmoji = normalizeAppleEmojiKey(base);
      _toneMenuLocalPos = localPos;
    });
  }

  void _jumpToSection(int navIndex, double offset, {GlobalKey? targetKey}) {
    setState(() {
      _activeCategoryNavIndex = navIndex;
      _toneMenuBaseEmoji = null;
    });
    final ctx = targetKey?.currentContext;
    if (ctx != null) {
      Scrollable.ensureVisible(
        ctx,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        alignment: 0.0,
      );
      return;
    }
    if (!_emojiScrollController.hasClients) {
      return;
    }
    final target = offset.clamp(
      0.0,
      _emojiScrollController.position.maxScrollExtent,
    );
    _emojiScrollController.animateTo(
      target,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
    );
  }

  List<ChatMessage> _observedStickers(List<ChatMessage> messages) {
    final seen = <String>{};
    final result = <ChatMessage>[];
    for (var i = messages.length - 1; i >= 0; i--) {
      final msg = messages[i];
      if (!msg.isSticker) {
        continue;
      }
      final dedupKey = '${msg.peerId}:${msg.msgId}';
      if (seen.add(dedupKey)) {
        result.add(msg);
      }
    }
    return result;
  }

  List<ChatMessage> _observedGifs(List<ChatMessage> messages) {
    final seen = <String>{};
    final result = <ChatMessage>[];
    for (var i = messages.length - 1; i >= 0; i--) {
      final msg = messages[i];
      final isGif = msg.mediaType == 'gif' ||
          msg.mimeType == 'image/gif' ||
          (msg.mediaType == 'video' &&
              msg.mediaLabel.toLowerCase().contains('gif'));
      if (!isGif) {
        continue;
      }
      final dedupKey = '${msg.peerId}:${msg.msgId}';
      if (seen.add(dedupKey)) {
        result.add(msg);
      }
    }
    return result;
  }

  Widget _buildSearchField(
    ExteraPalette p,
    String fontFamily, {
    required String hintText,
  }) {
    return SizedBox(
      height: 36,
      child: ExteraTextField(
        controller: _searchController,
        palette: p,
        fontFamily: fontFamily,
        prefixIcon: 'search',
        hintText: hintText,
        onChanged: _onSearchChanged,
        trailing: _query.isNotEmpty
            ? MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _clearSearch,
                  child: Padding(
                    padding: const EdgeInsets.all(3),
                    child: SolarIcon(
                      'close',
                      size: 14,
                      color: p.iconSecondary,
                    ),
                  ),
                ),
              )
            : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final config = widget.config;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final surfaceStyle = config.glassSurfaceStyle == GlassSurfaceStyle.solid
        ? GlassSurfaceStyle.frosted
        : config.glassSurfaceStyle;

    final entryScale = Tween<double>(begin: 0.88, end: 1.0).animate(
      CurvedAnimation(
        parent: _entryCtrl,
        curve: ExteraSprings.snappy,
        reverseCurve: Curves.easeIn,
      ),
    );
    final entryOpacity = CurvedAnimation(
      parent: _entryCtrl,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeIn,
    );

    return FadeTransition(
      opacity: entryOpacity,
      child: ScaleTransition(
        scale: entryScale,
        alignment: Alignment.bottomRight,
        child: SelectionContainer.disabled(
          child: GlassSurface(
            key: _pickerBoxKey,
            palette: p,
            baseColor: p.elevatedBg,
            surfaceStyle: surfaceStyle,
            outlineStyle: config.glassOutlineStyle == GlassOutlineStyle.solid
                ? GlassOutlineStyle.glare
                : config.glassOutlineStyle,
            borderRadius: BorderRadius.circular(22),
            width: 376,
            height: 450,
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            child: Stack(
              clipBehavior: Clip.none,
              children: <Widget>[
                Column(
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: ExteraSlidingPillBar<_PickerTab>(
                            items: const <ExteraPillTabItem<_PickerTab>>[
                              ExteraPillTabItem<_PickerTab>(
                                value: _PickerTab.emoji,
                                label: 'Emoji',
                              ),
                              ExteraPillTabItem<_PickerTab>(
                                value: _PickerTab.custom,
                                label: 'Custom',
                              ),
                              ExteraPillTabItem<_PickerTab>(
                                value: _PickerTab.stickers,
                                label: 'Stickers',
                              ),
                              ExteraPillTabItem<_PickerTab>(
                                value: _PickerTab.gif,
                                label: 'GIFs',
                              ),
                            ],
                            selected: _activeTab,
                            onSelected: _selectTab,
                            pillColor: p.accentSoft,
                            backgroundColor: p.searchBg.withValues(alpha: 0.55),
                            activeTextColor: p.accent,
                            inactiveTextColor: p.textSecondary,
                            height: 32,
                            fontFamily: fontFamily,
                          ),
                        ),
                        const SizedBox(width: 6),
                        _CloseIconBtn(
                          palette: p,
                          onTap: _handleClose,
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Expanded(
                      child: ValueListenableBuilder<int>(
                        valueListenable: widget.store.composerTick,
                        builder: (context, _, __) {
                          final tabBody = switch (_activeTab) {
                            _PickerTab.emoji =>
                              _buildEmojiTab(p, config, fontFamily),
                            _PickerTab.custom =>
                              _buildCustomTab(p, config, fontFamily),
                            _PickerTab.stickers =>
                              _buildStickersTab(p, config, fontFamily),
                            _PickerTab.gif =>
                              _buildGifTab(p, config, fontFamily),
                          };
                          return AnimatedSwitcher(
                            duration: ExteraMotion.duration(
                              context,
                              const Duration(milliseconds: 140),
                            ),
                            switchInCurve: Curves.easeOutCubic,
                            switchOutCurve: Curves.easeOut,
                            child: KeyedSubtree(
                              key: ValueKey<_PickerTab>(_activeTab),
                              child: ClipRect(
                                child: tabBody,
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
                if (_toneMenuBaseEmoji != null && _toneMenuLocalPos != null)
                  _buildSkinToneOverlay(p),
                if (_previewStickerDocId != null)
                  _buildStickerPreviewOverlay(p, config, fontFamily),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStickerPreviewOverlay(
    ExteraPalette p,
    ExteraConfig config,
    String fontFamily,
  ) {
    final docId = _previewStickerDocId!;
    final bytes = widget.store.docThumbById(docId);
    final animatePanel = widget.store.coreSettings
        .isAnimationEnabled(PowerSavingBits.stickersPanel);
    return Positioned.fill(
      child: IgnorePointer(
        child: Center(
          child: GlassSurface(
            palette: p,
            baseColor: p.cardBg,
            surfaceStyle: GlassSurfaceStyle.frosted,
            outlineStyle: GlassOutlineStyle.glare,
            borderRadius: BorderRadius.circular(20),
            padding: const EdgeInsets.all(14),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                SizedBox(
                  width: 156,
                  height: 156,
                  child: (animatePanel && _previewStickerAnimated)
                      ? AnimatedMediaFrame(
                          store: widget.store,
                          streamKey: 'sprev_ov:$docId',
                          docId: docId,
                          targetSize: 180,
                          loop: true,
                          enabled: true,
                          fallbackBytes: bytes,
                          fit: BoxFit.contain,
                        )
                      : (bytes != null
                          ? Image.memory(
                              bytes,
                              fit: BoxFit.contain,
                              filterQuality: FilterQuality.high,
                              gaplessPlayback: true,
                            )
                          : Center(
                              child: ExteraM3Loader(
                                color: p.accent,
                                size: 24,
                                enabled: config.newLoadingStyle,
                              ),
                            )),
                ),
                if (_previewStickerEmoji.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 6),
                  AppleEmojiGlyph(emoji: _previewStickerEmoji, size: 22),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSkinToneOverlay(ExteraPalette p) {
    final base = _toneMenuBaseEmoji!;
    final anchor = _toneMenuLocalPos!;
    final variants = _skinToneOptions(base);
    if (variants.length <= 1) {
      return const SizedBox.shrink();
    }
    final width = variants.length * 36.0 + 12.0;
    final left = (anchor.dx - width * 0.5).clamp(4.0, 352.0 - width);
    final top = (anchor.dy - 54.0).clamp(44.0, 380.0);

    return Positioned.fill(
      child: Stack(
        children: <Widget>[
          GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTap: () => setState(() => _toneMenuBaseEmoji = null),
          ),
          Positioned(
            left: left,
            top: top,
            child: GlassSurface(
              palette: p,
              baseColor: p.cardBg,
              surfaceStyle: GlassSurfaceStyle.frosted,
              outlineStyle: GlassOutlineStyle.glare,
              borderRadius: BorderRadius.circular(14),
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  for (final variant in variants)
                    MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () {
                          widget.store.updateConfig(
                            (c) => c.withEmojiSkinTone(base, variant),
                          );
                          setState(() => _toneMenuBaseEmoji = null);
                          _pickStandardEmoji(variant);
                        },
                        child: SizedBox(
                          width: 34,
                          height: 34,
                          child: Center(
                            child: AppleEmojiGlyph(emoji: variant, size: 24),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmojiTab(
    ExteraPalette p,
    ExteraConfig config,
    String fontFamily,
  ) {
    final normalized = _query.trim().toLowerCase();
    final customSets = widget.store.customEmojiSets;
    final animatePanel = widget.store.coreSettings
        .isAnimationEnabled(PowerSavingBits.stickersPanel);

    final matchingCustomSets = <CustomEmojiSetItem>[];
    for (final set in customSets) {
      if (normalized.isEmpty ||
          set.title.toLowerCase().contains(normalized) ||
          set.shortName.toLowerCase().contains(normalized)) {
        matchingCustomSets.add(set);
      } else {
        final matchedItems = set.items
            .where((it) => it.emoji.contains(normalized))
            .toList(growable: false);
        if (matchedItems.isNotEmpty) {
          matchingCustomSets.add(
            CustomEmojiSetItem(
              id: set.id,
              title: set.title,
              shortName: set.shortName,
              thumbDocId: set.thumbDocId,
              items: matchedItems,
              isInstalled: set.isInstalled,
              isFeatured: set.isFeatured,
            ),
          );
        }
      }
    }

    final categories = <AppleEmojiCategory>[];
    for (final cat in kAppleEmojiCategories) {
      if (normalized.isEmpty) {
        categories.add(cat);
      } else {
        final catMatch = cat.label.toLowerCase().contains(normalized);
        final matched = catMatch
            ? cat.emojis
            : cat.emojis.where((e) {
                if (e.contains(normalized)) {
                  return true;
                }
                final kw = _kEmojiKeywords[normalizeAppleEmojiKey(e)];
                return kw != null && kw.contains(normalized);
              }).toList(growable: false);
        if (matched.isNotEmpty) {
          categories.add(
            AppleEmojiCategory(
              id: cat.id,
              label: cat.label,
              icon: cat.icon,
              emojis: matched,
            ),
          );
        }
      }
    }

    const double kCellExtent = 42.25;
    const double kRowGap = 2.0;
    const double kHeaderHeight = 22.0;
    const double kBottomSpacer = 10.0;
    double sectionHeight(int count) {
      if (count <= 0) return 0.0;
      final rows = (count + 7) ~/ 8;
      final gridH = rows * kCellExtent + math.max(0, rows - 1) * kRowGap;
      return kHeaderHeight + gridH + kBottomSpacer;
    }

    final recentEmojis = _recentEmojis;
    var runningOffset = 0.0;
    final recentOffset = runningOffset;
    final stops = <({int navIdx, double offset})>[];
    if (normalized.isEmpty && recentEmojis.isNotEmpty) {
      stops.add((navIdx: -2, offset: recentOffset));
      runningOffset += sectionHeight(recentEmojis.length);
    }
    final categoryOffsets = <double>[];
    for (var i = 0; i < categories.length; i++) {
      final cat = categories[i];
      categoryOffsets.add(runningOffset);
      if (normalized.isEmpty) {
        stops.add((navIdx: i, offset: runningOffset));
      }
      runningOffset += sectionHeight(cat.emojis.length);
    }
    final customPackOffsets = <double>[];
    for (var i = 0; i < matchingCustomSets.length; i++) {
      final s = matchingCustomSets[i];
      customPackOffsets.add(runningOffset);
      if (normalized.isEmpty) {
        stops.add((navIdx: 100 + i, offset: runningOffset));
      }
      runningOffset += sectionHeight(s.items.length);
    }
    _emojiSectionStops = stops;

    return Column(
      children: <Widget>[
        _buildSearchField(p, fontFamily, hintText: 'Search emoji'),
        const SizedBox(height: 6),
        if (normalized.isEmpty) ...<Widget>[
          SizedBox(
            height: 30,
            child: Row(
              children: <Widget>[
                _CategoryJumpIcon(
                  palette: p,
                  icon: 'emoji_recent',
                  tooltip: 'Recent',
                  size: 25,
                  selected: _activeCategoryNavIndex == -2,
                  onTap: () => _jumpToSection(
                    -2,
                    recentOffset,
                    targetKey: _recentSectionKey,
                  ),
                ),
                for (var i = 0; i < kAppleEmojiCategories.length; i++) ...<Widget>[
                  const SizedBox(width: 2),
                  _CategoryJumpIcon(
                    palette: p,
                    icon: kAppleEmojiCategories[i].icon,
                    tooltip: kAppleEmojiCategories[i].label,
                    size: 25,
                    selected: _activeCategoryNavIndex == i,
                    onTap: () => _jumpToSection(
                      i,
                      categoryOffsets[i],
                      targetKey: _categorySectionKeys[i],
                    ),
                  ),
                ],
                if (customSets.isNotEmpty) ...<Widget>[
                  Container(
                    width: 1,
                    height: 18,
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    color: p.divider.withValues(alpha: p.isDark ? 0.34 : 0.55),
                  ),
                  Expanded(
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: customSets.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 2),
                      itemBuilder: (context, idx) {
                        final set = customSets[idx];
                        final thumbDocId = set.thumbDocId != 0
                            ? set.thumbDocId
                            : (set.items.isNotEmpty ? set.items.first.docId : 0);
                        final fallbackEmoji =
                            set.items.isNotEmpty ? set.items.first.emoji : '';
                        final navIdx = 100 + idx;
                        return _CustomPackJumpThumb(
                          palette: p,
                          store: widget.store,
                          docId: thumbDocId,
                          fallbackEmoji: fallbackEmoji,
                          tooltip: set.title,
                          selected: _activeCategoryNavIndex == navIdx,
                          onTap: () => _jumpToSection(
                            navIdx,
                            customPackOffsets[idx],
                            targetKey: _keyForCustomPack(set.id),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 6),
        ],
        Expanded(
          child: (categories.isEmpty && matchingCustomSets.isEmpty)
              ? Center(
                  child: Text(
                    'No matching emoji',
                    style: TextStyle(
                      color: p.textSecondary,
                      fontSize: 12.5,
                      fontFamily: fontFamily,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                  ),
                )
              : NotificationListener<ScrollNotification>(
                  onNotification: (n) {
                    _handleEmojiScroll(n);
                    return false;
                  },
                  child: CustomScrollView(
                    controller: _emojiScrollController,
                    slivers: <Widget>[
                      if (normalized.isEmpty &&
                          recentEmojis.isNotEmpty) ...<Widget>[
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: SizedBox(
                              height: 18,
                              child: KeyedSubtree(
                                key: _recentSectionKey,
                                child: _SectionLabel(
                                  title: 'Recent',
                                  palette: p,
                                  fontFamily: fontFamily,
                                ),
                              ),
                            ),
                          ),
                        ),
                        SliverGrid(
                          gridDelegate:
                              const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 8,
                            mainAxisSpacing: 2,
                            crossAxisSpacing: 2,
                            mainAxisExtent: kCellExtent,
                          ),
                          delegate: SliverChildBuilderDelegate(
                            (context, idx) {
                              final emoji = recentEmojis[idx];
                              return _AppleEmojiCell(
                                emoji: emoji,
                                palette: p,
                                onTap: () => _pickStandardEmoji(emoji),
                              );
                            },
                            childCount: recentEmojis.length,
                          ),
                        ),
                        const SliverToBoxAdapter(child: SizedBox(height: 10)),
                      ],
                    for (var c = 0; c < categories.length; c++) ...<Widget>[
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: SizedBox(
                            height: 18,
                            child: KeyedSubtree(
                              key: normalized.isEmpty &&
                                      c < _categorySectionKeys.length
                                  ? _categorySectionKeys[c]
                                  : null,
                              child: _SectionLabel(
                                title: categories[c].label,
                                palette: p,
                                fontFamily: fontFamily,
                              ),
                            ),
                          ),
                        ),
                      ),
                      SliverGrid(
                        gridDelegate:
                            const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 8,
                          mainAxisSpacing: 2,
                          crossAxisSpacing: 2,
                          mainAxisExtent: kCellExtent,
                        ),
                        delegate: SliverChildBuilderDelegate(
                          (context, idx) {
                            final rawEmoji = categories[c].emojis[idx];
                            final norm = normalizeAppleEmojiKey(rawEmoji);
                            final hasTones =
                                kSkinToneCapableEmojis.contains(norm);
                            final effective = _skinTonePrefs[norm] ?? rawEmoji;
                            return Builder(
                              builder: (tileCtx) => _AppleEmojiCell(
                                emoji: effective,
                                palette: p,
                                hasSkinTones: hasTones,
                                onTap: () => _pickStandardEmoji(effective),
                                onSecondaryOrLongPress: hasTones
                                    ? () => _openSkinToneMenu(rawEmoji, tileCtx)
                                    : null,
                              ),
                            );
                          },
                          childCount: categories[c].emojis.length,
                        ),
                      ),
                      const SliverToBoxAdapter(child: SizedBox(height: 10)),
                    ],
                    if (matchingCustomSets.isNotEmpty) ...<Widget>[
                      for (final set in matchingCustomSets) ...<Widget>[
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: SizedBox(
                              height: 18,
                              child: KeyedSubtree(
                                key: _keyForCustomPack(set.id),
                                child: _SectionLabel(
                                  title: set.title,
                                  palette: p,
                                  fontFamily: fontFamily,
                                ),
                              ),
                            ),
                          ),
                        ),
                        SliverGrid(
                          gridDelegate:
                              const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 8,
                            mainAxisSpacing: 2,
                            crossAxisSpacing: 2,
                            mainAxisExtent: kCellExtent,
                          ),
                          delegate: SliverChildBuilderDelegate(
                            (context, idx) {
                              final item = set.items[idx];
                              return _CustomEmojiCell(
                                store: widget.store,
                                item: item,
                                palette: p,
                                animate: animatePanel,
                                onTap: () => _pickCustomEmoji(item),
                              );
                            },
                            childCount: set.items.length,
                          ),
                        ),
                        const SliverToBoxAdapter(child: SizedBox(height: 10)),
                      ],
                    ],
                  ],
                ),
              ),
        ),
      ],
    );
  }

  static final RegExp _invisiblePackTitleChars = RegExp(
    r'[\p{Z}\p{Cf}\p{Cc}\p{Cn}\u034F\u115F\u1160\u17B4\u17B5\u180E\u2800\u3164\uFE00-\uFE0F\uFFA0]+',
    unicode: true,
  );

  static bool _hasVisiblePackTitle(String title) {
    return title.replaceAll(_invisiblePackTitleChars, '').isNotEmpty;
  }

  ({
    List<_CustomEmojiPackSection> installed,
    List<_CustomEmojiPackSection> featured,
  }) _collectCustomEmojiPacks() {
    final byId = <int, _CustomEmojiPackSection>{};
    final order = <int>[];

    // Seed from stickerSets(isEmoji) first to capture isInstalled/isFeatured metadata.
    for (final s in widget.store.stickerSets) {
      if (!s.isEmoji || s.stickers.isEmpty || !_hasVisiblePackTitle(s.title)) {
        continue;
      }
      final items = s.stickers
          .where((st) => st.docId != 0)
          .map(
            (st) => CustomEmojiEntryItem(
              docId: st.docId,
              emoji: st.emoji,
            ),
          )
          .toList(growable: false);
      if (items.isEmpty) {
        continue;
      }
      if (!byId.containsKey(s.id)) {
        order.add(s.id);
      }
      byId[s.id] = _CustomEmojiPackSection(
        id: s.id,
        accessHash: s.accessHash,
        title: s.title,
        shortName: s.shortName,
        thumbDocId: s.thumbDocId != 0 ? s.thumbDocId : items.first.docId,
        items: items,
        isInstalled: s.isInstalled,
        isFeatured: s.isFeatured,
      );
    }

    for (final c in widget.store.customEmojiSets) {
      final validItems = c.items
          .where((it) => it.docId != 0)
          .toList(growable: false);
      if (validItems.isEmpty) {
        continue;
      }
      final existing = byId[c.id];
      if (existing != null) {
        final mergedItems = validItems.length >= existing.items.length
            ? validItems
            : existing.items;
        byId[c.id] = _CustomEmojiPackSection(
          id: existing.id,
          accessHash: existing.accessHash,
          title: _hasVisiblePackTitle(c.title) ? c.title : existing.title,
          shortName: c.shortName.isNotEmpty ? c.shortName : existing.shortName,
          thumbDocId: c.thumbDocId != 0 ? c.thumbDocId : existing.thumbDocId,
          items: mergedItems,
          isInstalled: existing.isInstalled,
          isFeatured: existing.isFeatured,
        );
      } else {
        if (!_hasVisiblePackTitle(c.title)) {
          continue;
        }
        order.add(c.id);
        byId[c.id] = _CustomEmojiPackSection(
          id: c.id,
          accessHash: 0,
          title: c.title,
          shortName: c.shortName,
          thumbDocId:
              c.thumbDocId != 0 ? c.thumbDocId : validItems.first.docId,
          items: validItems,
          isInstalled: c.isInstalled,
          isFeatured: c.isFeatured,
        );
      }
    }

    final installed = <_CustomEmojiPackSection>[];
    final featured = <_CustomEmojiPackSection>[];
    for (final id in order) {
      final pack = byId[id]!;
      if (!_hasVisiblePackTitle(pack.title) || pack.items.isEmpty) {
        continue;
      }
      if (pack.isInstalled) {
        installed.add(pack);
      } else if (pack.isFeatured) {
        featured.add(pack);
      } else {
        installed.add(pack);
      }
    }
    return (installed: installed, featured: featured);
  }

  void _scrollToCustomSection(double offset, int packId) {
    setState(() => _selectedCustomPackId = packId);
    if (!_customScrollController.hasClients) {
      return;
    }
    final target = offset.clamp(
      0.0,
      _customScrollController.position.maxScrollExtent,
    );
    _customScrollController.animateTo(
      target,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
    );
  }

  Widget _buildCustomTab(
    ExteraPalette p,
    ExteraConfig config,
    String fontFamily,
  ) {
    final grouped = _collectCustomEmojiPacks();
    final installed = grouped.installed;
    final featured = grouped.featured;
    final allPacks = <_CustomEmojiPackSection>[...installed, ...featured];
    final byDocId = <int, CustomEmojiEntryItem>{};
    for (final pack in allPacks) {
      for (final item in pack.items) {
        if (item.docId != 0) {
          byDocId.putIfAbsent(item.docId, () => item);
        }
      }
    }
    final recent = <CustomEmojiEntryItem>[
      for (final docId in config.recentCustomEmojis)
        byDocId[docId] ?? CustomEmojiEntryItem(docId: docId, emoji: ''),
    ];
    final animatePanel = widget.store.coreSettings
        .isAnimationEnabled(PowerSavingBits.stickersPanel);
    final normalized = _query.trim().toLowerCase();

    if (allPacks.isEmpty && recent.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _buildSearchField(p, fontFamily, hintText: 'Search custom emoji'),
          const SizedBox(height: 8),
          Expanded(
            child: _EmptyMediaTab(
              palette: p,
              fontFamily: fontFamily,
              icon: 'emoji_custom',
              title: 'No custom emoji packs yet',
              subtitle:
                  'Your installed Telegram custom emoji packs will appear here once synced.',
              actionLabel: 'Reload Packs',
              onAction: widget.store.loadStickers,
            ),
          ),
        ],
      );
    }

    if (normalized.isNotEmpty) {
      final seenIds = <int>{};
      final matchingItems = <CustomEmojiEntryItem>[];
      for (final pack in allPacks) {
        final packMatch = pack.title.toLowerCase().contains(normalized) ||
            pack.shortName.toLowerCase().contains(normalized);
        for (final item in pack.items) {
          if (item.docId == 0 || seenIds.contains(item.docId)) {
            continue;
          }
          if (packMatch || item.emoji.contains(normalized)) {
            seenIds.add(item.docId);
            matchingItems.add(item);
          }
        }
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _buildSearchField(p, fontFamily, hintText: 'Search custom emoji'),
          const SizedBox(height: 8),
          Text(
            'Matches (${matchingItems.length})',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: p.textSecondary,
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              fontFamily: fontFamily,
              fontFamilyFallback: ExteraTypography.fallbackChain,
            ),
          ),
          const SizedBox(height: 6),
          Expanded(
            child: matchingItems.isEmpty
                ? Center(
                    child: Text(
                      'No matching custom emoji',
                      style: TextStyle(
                        color: p.textSecondary,
                        fontSize: 12.5,
                        fontFamily: fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                  )
                : GridView.builder(
                    padding: const EdgeInsets.only(bottom: 4),
                    itemCount: matchingItems.length,
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 8,
                      mainAxisSpacing: 2,
                      crossAxisSpacing: 2,
                    ),
                    itemBuilder: (context, index) {
                      final item = matchingItems[index];
                      return _CustomEmojiCell(
                        store: widget.store,
                        item: item,
                        palette: p,
                        animate: animatePanel,
                        onTap: () => _pickCustomEmoji(item),
                      );
                    },
                  ),
          ),
        ],
      );
    }

    final activePackId = _selectedCustomPackId == -1 && recent.isEmpty && allPacks.isNotEmpty
        ? allPacks.first.id
        : _selectedCustomPackId;

    const double kRecentHeaderH = 24.0;
    const double kGroupHeaderH = 30.0;
    const double kPackHeaderH = 34.0;

    Widget buildPackHeader(_CustomEmojiPackSection pack, {required bool isFeatured}) {
      return SizedBox(
        height: kPackHeaderH,
        child: Padding(
          padding: const EdgeInsets.only(top: 10, bottom: 4),
          child: Row(
            children: <Widget>[
            Expanded(
              child: Text(
                pack.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: p.textPrimary,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  fontFamily: fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
            ),
            const SizedBox(width: 6),
            Text(
              '${pack.items.length}',
              style: TextStyle(
                color: p.textMuted,
                fontSize: 11,
                fontWeight: FontWeight.w500,
                fontFamily: fontFamily,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
            ),
            if (isFeatured && pack.accessHash != 0) ...<Widget>[
              const SizedBox(width: 8),
              MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => widget.store.toggleStickerSetInstalled(
                    pack.id,
                    pack.accessHash,
                    true,
                  ),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2.5,
                    ),
                    decoration: BoxDecoration(
                      color: p.accentSoft,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      'Add',
                      style: TextStyle(
                        color: p.accent,
                        fontSize: 10.8,
                        fontWeight: FontWeight.w600,
                        fontFamily: fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                  ),
                ),
              ),
            ],
            ],
          ),
        ),
      );
    }

    Widget buildEmojiGridSliver(List<CustomEmojiEntryItem> items) {
      return SliverGrid(
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 8,
          mainAxisSpacing: 2,
          crossAxisSpacing: 2,
        ),
        delegate: SliverChildBuilderDelegate(
          (context, index) {
            final item = items[index];
            return _CustomEmojiCell(
              store: widget.store,
              item: item,
              palette: p,
              animate: animatePanel,
              onTap: () => _pickCustomEmoji(item),
            );
          },
          childCount: items.length,
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final gridWidth = constraints.maxWidth.isFinite &&
                constraints.maxWidth > 0
            ? constraints.maxWidth
            : 320.0;
        final cellExtent = math.max(1.0, (gridWidth - 7 * 2.0) / 8.0);
        double gridHeight(int count) {
          if (count <= 0) {
            return 0.0;
          }
          final rows = (count + 7) ~/ 8;
          return rows * cellExtent + math.max(0, rows - 1) * 2.0;
        }

        var runningOffset = 0.0;
        final recentOffset = runningOffset;
        if (recent.isNotEmpty) {
          runningOffset += kRecentHeaderH + gridHeight(recent.length);
        }
        final packOffsets = <int, double>{};
        if (installed.isNotEmpty) {
          runningOffset += kGroupHeaderH;
          for (final pack in installed) {
            packOffsets[pack.id] = runningOffset;
            runningOffset += kPackHeaderH + gridHeight(pack.items.length);
          }
        }
        if (featured.isNotEmpty) {
          runningOffset += kGroupHeaderH;
          for (final pack in featured) {
            packOffsets[pack.id] = runningOffset;
            runningOffset += kPackHeaderH + gridHeight(pack.items.length);
          }
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            _buildSearchField(p, fontFamily, hintText: 'Search custom emoji'),
            const SizedBox(height: 8),
            SizedBox(
              height: 36,
              child: ListView(
                controller: _customPackRailController,
                scrollDirection: Axis.horizontal,
                children: <Widget>[
                  if (recent.isNotEmpty) ...<Widget>[
                    _CategoryJumpIcon(
                      icon: 'emoji_recent',
                      tooltip: 'Recent',
                      palette: p,
                      selected: activePackId == -1,
                      onTap: () => _scrollToCustomSection(recentOffset, -1),
                    ),
                    const SizedBox(width: 4),
                  ],
                  for (final pack in installed) ...<Widget>[
                    _CustomPackJumpThumb(
                      palette: p,
                      store: widget.store,
                      docId: pack.thumbDocId,
                      fallbackEmoji:
                          pack.items.isNotEmpty ? pack.items.first.emoji : '',
                      tooltip: pack.title,
                      selected: activePackId == pack.id,
                      onTap: () => _scrollToCustomSection(
                        packOffsets[pack.id] ?? 0.0,
                        pack.id,
                      ),
                    ),
                    const SizedBox(width: 4),
                  ],
                  if (installed.isNotEmpty && featured.isNotEmpty)
                    Container(
                      width: 1,
                      margin: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 8,
                      ),
                      color: p.divider.withValues(alpha: 0.6),
                    ),
                  for (final pack in featured) ...<Widget>[
                    _CustomPackJumpThumb(
                      palette: p,
                      store: widget.store,
                      docId: pack.thumbDocId,
                      fallbackEmoji:
                          pack.items.isNotEmpty ? pack.items.first.emoji : '',
                      tooltip: pack.title,
                      selected: activePackId == pack.id,
                      onTap: () => _scrollToCustomSection(
                        packOffsets[pack.id] ?? 0.0,
                        pack.id,
                      ),
                    ),
                    const SizedBox(width: 4),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 6),
            Expanded(
              child: CustomScrollView(
                controller: _customScrollController,
                slivers: <Widget>[
                  if (recent.isNotEmpty) ...<Widget>[
                    SliverToBoxAdapter(
                      child: SizedBox(
                        height: kRecentHeaderH,
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Align(
                            alignment: Alignment.bottomLeft,
                            child: _SectionLabel(
                              title: 'Recent',
                              palette: p,
                              fontFamily: fontFamily,
                            ),
                          ),
                        ),
                      ),
                    ),
                    buildEmojiGridSliver(recent),
                  ],
                  if (installed.isNotEmpty) ...<Widget>[
                    SliverToBoxAdapter(
                      child: SizedBox(
                        height: kGroupHeaderH,
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 2),
                          child: Align(
                            alignment: Alignment.bottomLeft,
                            child: _SectionLabel(
                              title: 'Installed Packs',
                              palette: p,
                              fontFamily: fontFamily,
                            ),
                          ),
                        ),
                      ),
                    ),
                    for (final pack in installed) ...<Widget>[
                      SliverToBoxAdapter(
                        child: buildPackHeader(pack, isFeatured: false),
                      ),
                      buildEmojiGridSliver(pack.items),
                    ],
                  ],
                  if (featured.isNotEmpty) ...<Widget>[
                    SliverToBoxAdapter(
                      child: SizedBox(
                        height: kGroupHeaderH,
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 2),
                          child: Align(
                            alignment: Alignment.bottomLeft,
                            child: _SectionLabel(
                              title: 'Trending / Featured',
                              palette: p,
                              fontFamily: fontFamily,
                            ),
                          ),
                        ),
                      ),
                    ),
                    for (final pack in featured) ...<Widget>[
                      SliverToBoxAdapter(
                        child: buildPackHeader(pack, isFeatured: true),
                      ),
                      buildEmojiGridSliver(pack.items),
                    ],
                  ],
                  const SliverToBoxAdapter(child: SizedBox(height: 8)),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Future<void> _openStickerPackPreview(
    BuildContext context,
    StickerSetSearchResultItem item,
  ) async {
    await showStickerPackPreviewModal(
      context,
      widget.store,
      setId: item.setId,
      accessHash: item.accessHash,
      shortName: item.shortName,
    );
  }

  Widget _buildStickerGridSliver(
    List<StickerEntry> stickers,
    Set<int> favedIds,
    ExteraPalette p,
    ExteraConfig config,
    bool animatePanel,
  ) {
    final validStickers = stickers
        .where((s) => s.docId != 0)
        .toList(growable: false);
    return SliverGrid(
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 5,
        mainAxisSpacing: 4,
        crossAxisSpacing: 4,
        childAspectRatio: 1.0,
      ),
      delegate: SliverChildBuilderDelegate(
        (context, index) {
          final st = validStickers[index];
          final isAnimated = st.isLottie || st.isWebm;
          final isFaved = st.docId != 0 && favedIds.contains(st.docId);
          return ValueListenableBuilder<int>(
            valueListenable: widget.store.docThumbByIdNotifier(st.docId),
            builder: (context, _, __) {
              final bytes = widget.store.docThumbById(st.docId);
              return _StickerTile(
                palette: p,
                config: config,
                bytes: bytes,
                isFaved: isFaved,
                onToggleFaved: st.docId != 0
                    ? () => widget.store.toggleFavedSticker(st.docId, !isFaved)
                    : null,
                onPreviewStart: () => _scheduleStickerPreview(st),
                onPreviewImmediate: () => _showStickerPreviewImmediate(st),
                onPreviewEnd: _hideStickerPreview,
                animatedChild: (animatePanel && isAnimated)
                    ? AnimatedMediaFrame(
                        store: widget.store,
                        streamKey: 'pst:${st.docId}',
                        docId: st.docId,
                        targetSize: 128,
                        loop: widget.store.coreSettings.loopAnimatedStickers,
                        enabled: true,
                        fallbackBytes: bytes,
                        fit: BoxFit.contain,
                        placeholder: Center(
                          child: ExteraM3Loader(
                            color: p.accent,
                            size: 16,
                            enabled: config.newLoadingStyle,
                          ),
                        ),
                      )
                    : null,
                onTap: () {
                  _hideStickerPreview();
                  widget.store.sendSticker(st.docId);
                  widget.onClose();
                },
              );
            },
          );
        },
        childCount: validStickers.length,
      ),
    );
  }

  Widget _buildStickersTab(
    ExteraPalette p,
    ExteraConfig config,
    String fontFamily,
  ) {
    final sets = widget.store.stickerSets
        .where((s) => !s.isEmoji)
        .toList(growable: false);
    final faved = widget.store.favedStickers;
    final recent = widget.store.recentStickers;
    final favedIds = <int>{
      for (final s in faved)
        if (s.docId != 0) s.docId,
    };
    final observed = _observedStickers(widget.store.messages);
    final core = widget.store.coreSettings;
    final animatePanel =
        core.isAnimationEnabled(PowerSavingBits.stickersPanel);
    final normalized = _query.trim().toLowerCase();

    if (normalized.isNotEmpty) {
      final seenDocIds = <int>{};
      final matchingStickers = <StickerEntry>[];
      void collectFrom(Iterable<StickerEntry> list, {bool forceMatch = false}) {
        for (final st in list) {
          if (st.docId == 0) continue;
          if ((forceMatch || st.emoji.contains(normalized)) &&
              seenDocIds.add(st.docId)) {
            matchingStickers.add(st);
          }
        }
      }

      collectFrom(faved);
      collectFrom(recent);
      for (final s in sets) {
        final packHit = s.title.toLowerCase().contains(normalized);
        collectFrom(s.stickers, forceMatch: packHit);
      }

      final remotePacks = widget.store.stickerSearchResults;
      final remoteLoading = widget.store.stickerSearchLoading;

      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _buildSearchField(
            p,
            fontFamily,
            hintText: 'Search stickers & remote packs',
          ),
          const SizedBox(height: 8),
          Expanded(
            child: CustomScrollView(
              slivers: <Widget>[
                if (matchingStickers.isNotEmpty) ...<Widget>[
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: _SectionLabel(
                        title: 'Matches (${matchingStickers.length})',
                        palette: p,
                        fontFamily: fontFamily,
                      ),
                    ),
                  ),
                  _buildStickerGridSliver(
                    matchingStickers,
                    favedIds,
                    p,
                    config,
                    animatePanel,
                  ),
                  const SliverToBoxAdapter(child: SizedBox(height: 10)),
                ],
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(
                      children: <Widget>[
                        Expanded(
                          child: _SectionLabel(
                            title: 'Remote Sticker Packs',
                            palette: p,
                            fontFamily: fontFamily,
                          ),
                        ),
                        if (remoteLoading)
                          ExteraM3Loader(
                            color: p.accent,
                            size: 14,
                            enabled: config.newLoadingStyle,
                          ),
                      ],
                    ),
                  ),
                ),
                if (remotePacks.isEmpty && !remoteLoading)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      child: Center(
                        child: Text(
                          matchingStickers.isEmpty
                              ? 'No matching stickers or packs'
                              : 'No remote packs found',
                          style: TextStyle(
                            color: p.textSecondary,
                            fontSize: 12.5,
                            fontFamily: fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                      ),
                    ),
                  )
                else
                  SliverList(
                    delegate: SliverChildBuilderDelegate(
                      (context, idx) {
                        final pack = remotePacks[idx];
                        return _StickerSearchResultRow(
                          store: widget.store,
                          item: pack,
                          palette: p,
                          fontFamily: fontFamily,
                          onPreview: () =>
                              _openStickerPackPreview(context, pack),
                          onToggleInstall: () =>
                              widget.store.toggleStickerSetInstalled(
                            pack.setId,
                            pack.accessHash,
                            !pack.isInstalled,
                          ),
                        );
                      },
                      childCount: remotePacks.length,
                    ),
                  ),
                const SliverToBoxAdapter(child: SizedBox(height: 6)),
              ],
            ),
          ),
        ],
      );
    }

    final hasAnyGridContent =
        sets.isNotEmpty || faved.isNotEmpty || recent.isNotEmpty;

    if (hasAnyGridContent) {
      final safeIdx =
          sets.isNotEmpty ? _selectedSetIndex.clamp(0, sets.length - 1) : 0;

      return LayoutBuilder(
        builder: (context, constraints) {
          const double kStickerHeaderH = 26.0;
          const double kStickerSectionGap = 10.0;
          final gridWidth = constraints.maxWidth.isFinite &&
                  constraints.maxWidth > 0
              ? constraints.maxWidth
              : 320.0;
          final cellExtent = math.max(1.0, (gridWidth - 4 * 4.0) / 5.0);
          double stickerGridHeight(int count) {
            if (count <= 0) {
              return 0.0;
            }
            final rows = (count + 4) ~/ 5;
            return rows * cellExtent + math.max(0, rows - 1) * 4.0;
          }

          final validFavedCount = faved.where((s) => s.docId != 0).length;
          final validRecentCount = recent.where((s) => s.docId != 0).length;
          var runningOffset = 0.0;
          if (faved.isNotEmpty) {
            runningOffset += kStickerHeaderH +
                stickerGridHeight(validFavedCount) +
                kStickerSectionGap;
          }
          if (recent.isNotEmpty) {
            runningOffset += kStickerHeaderH +
                stickerGridHeight(validRecentCount) +
                kStickerSectionGap;
          }
          final packOffsets = <int, double>{};
          final stops = <({int idx, double offset})>[];
          for (var i = 0; i < sets.length; i++) {
            packOffsets[i] = runningOffset;
            stops.add((idx: i, offset: runningOffset));
            final validCount =
                sets[i].stickers.where((s) => s.docId != 0).length;
            runningOffset += kStickerHeaderH +
                (validCount > 0 ? stickerGridHeight(validCount) : 44.0) +
                kStickerSectionGap;
          }
          _stickerSectionStops = stops;

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              _buildSearchField(
                p,
                fontFamily,
                hintText: 'Search stickers & remote packs',
              ),
              const SizedBox(height: 8),
              Expanded(
                child: NotificationListener<ScrollNotification>(
                  onNotification: (n) {
                    _handleStickerScroll(n);
                    return false;
                  },
                  child: CustomScrollView(
                    controller: _stickerScrollController,
                    slivers: <Widget>[
                      if (faved.isNotEmpty) ...<Widget>[
                        SliverToBoxAdapter(
                          child: SizedBox(
                            height: kStickerHeaderH,
                            child: Padding(
                              padding: const EdgeInsets.only(bottom: 6),
                              child: Row(
                                children: <Widget>[
                                  SolarIcon('star', size: 12.5, color: p.accent),
                                  const SizedBox(width: 5),
                                  Expanded(
                                    child: _SectionLabel(
                                      title: 'Favorites',
                                      palette: p,
                                      fontFamily: fontFamily,
                                    ),
                                  ),
                                  Text(
                                    '${faved.length}',
                                    style: TextStyle(
                                      color: p.textMuted,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w500,
                                      fontFamily: fontFamily,
                                      fontFamilyFallback:
                                          ExteraTypography.fallbackChain,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        _buildStickerGridSliver(
                          faved,
                          favedIds,
                          p,
                          config,
                          animatePanel,
                        ),
                        const SliverToBoxAdapter(
                          child: SizedBox(height: kStickerSectionGap),
                        ),
                      ],
                      if (recent.isNotEmpty) ...<Widget>[
                        SliverToBoxAdapter(
                          child: SizedBox(
                            height: kStickerHeaderH,
                            child: Padding(
                              padding: const EdgeInsets.only(bottom: 6),
                              child: Row(
                                children: <Widget>[
                                  SolarIcon(
                                    'history',
                                    size: 12.5,
                                    color: p.textSecondary,
                                  ),
                                  const SizedBox(width: 5),
                                  Expanded(
                                    child: _SectionLabel(
                                      title: 'Recent',
                                      palette: p,
                                      fontFamily: fontFamily,
                                    ),
                                  ),
                                  Text(
                                    '${recent.length}',
                                    style: TextStyle(
                                      color: p.textMuted,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w500,
                                      fontFamily: fontFamily,
                                      fontFamilyFallback:
                                          ExteraTypography.fallbackChain,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        _buildStickerGridSliver(
                          recent,
                          favedIds,
                          p,
                          config,
                          animatePanel,
                        ),
                        const SliverToBoxAdapter(
                          child: SizedBox(height: kStickerSectionGap),
                        ),
                      ],
                      for (var i = 0; i < sets.length; i++) ...<Widget>[
                        SliverToBoxAdapter(
                          child: SizedBox(
                            height: kStickerHeaderH,
                            child: Padding(
                              padding: const EdgeInsets.only(bottom: 4),
                              child: Row(
                                children: <Widget>[
                                  Expanded(
                                    child: Text(
                                      sets[i].title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: p.textSecondary,
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w600,
                                        fontFamily: fontFamily,
                                        fontFamilyFallback:
                                            ExteraTypography.fallbackChain,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    '${sets[i].stickers.length}',
                                    style: TextStyle(
                                      color: p.textMuted,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w500,
                                      fontFamily: fontFamily,
                                      fontFamilyFallback:
                                          ExteraTypography.fallbackChain,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        if (sets[i].stickers.isNotEmpty)
                          _buildStickerGridSliver(
                            sets[i].stickers,
                            favedIds,
                            p,
                            config,
                            animatePanel,
                          )
                        else
                          SliverToBoxAdapter(
                            child: SizedBox(
                              height: 44,
                              child: Center(
                                child: ExteraM3Loader(
                                  color: p.accent,
                                  size: 18,
                                  enabled: config.newLoadingStyle,
                                ),
                              ),
                            ),
                          ),
                        const SliverToBoxAdapter(
                          child: SizedBox(height: kStickerSectionGap),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              if (sets.isNotEmpty) ...<Widget>[
                const SizedBox(height: 6),
                ColoredBox(
                  color: p.divider.withValues(alpha: 0.45),
                  child: const SizedBox(height: 0.75),
                ),
                const SizedBox(height: 6),
                SizedBox(
                  height: 36,
                  child: ListView.separated(
                    controller: _packRailController,
                    scrollDirection: Axis.horizontal,
                    itemCount: sets.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 6),
                    itemBuilder: (context, idx) {
                      final s = sets[idx];
                      final thumbDocId = s.thumbDocId != 0
                          ? s.thumbDocId
                          : (s.stickers.isNotEmpty
                              ? s.stickers.first.docId
                              : 0);
                      return ValueListenableBuilder<int>(
                        valueListenable:
                            widget.store.docThumbByIdNotifier(thumbDocId),
                        builder: (context, _, __) {
                          final thumb = widget.store.docThumbById(thumbDocId);
                          return _PackRailTile(
                            palette: p,
                            title: s.title,
                            selected: idx == safeIdx,
                            thumbBytes: thumb,
                            onTap: () {
                              setState(() => _selectedSetIndex = idx);
                              final targetOffset = packOffsets[idx] ?? 0.0;
                              if (!_stickerScrollController.hasClients) {
                                return;
                              }
                              final target = targetOffset.clamp(
                                0.0,
                                _stickerScrollController
                                    .position.maxScrollExtent,
                              );
                              _stickerScrollController.animateTo(
                                target,
                                duration: const Duration(milliseconds: 220),
                                curve: Curves.easeOutCubic,
                              );
                            },
                          );
                        },
                      );
                    },
                  ),
                ),
              ],
            ],
          );
        },
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        _buildSearchField(
          p,
          fontFamily,
          hintText: 'Search stickers & remote packs',
        ),
        const SizedBox(height: 8),
        Text(
          observed.isEmpty
              ? 'Installed Packs'
              : 'Chat Stickers (${observed.length})',
          style: TextStyle(
            color: p.textSecondary,
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            fontFamily: fontFamily,
            fontFamilyFallback: ExteraTypography.fallbackChain,
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: observed.isEmpty
              ? _EmptyMediaTab(
                  palette: p,
                  fontFamily: fontFamily,
                  icon: 'sticker',
                  title: 'Loading installed sticker packs…',
                  subtitle:
                      'Your Telegram sticker packs appear here automatically once synced.',
                  actionLabel: 'Reload Packs',
                  onAction: widget.store.loadStickers,
                )
              : GridView.builder(
                  padding: const EdgeInsets.only(bottom: 4),
                  itemCount: observed.length,
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 5,
                    mainAxisSpacing: 4,
                    crossAxisSpacing: 4,
                  ),
                  itemBuilder: (context, index) {
                    final st = observed[index];
                    final emojiHint = st.mediaLabel.startsWith('Sticker ')
                        ? st.mediaLabel.substring(8).trim()
                        : st.text.trim();
                    return ValueListenableBuilder<int>(
                      valueListenable:
                          widget.store.docThumbNotifier(st.peerId, st.msgId),
                      builder: (context, _, __) {
                        final bytes =
                            widget.store.docThumbFor(st.peerId, st.msgId);
                        return _StickerTile(
                          palette: p,
                          config: config,
                          bytes: bytes,
                          onTap: () {
                            int matchedDocId = 0;
                            if (emojiHint.isNotEmpty) {
                              for (final s in sets) {
                                for (final entry in s.stickers) {
                                  if (entry.emoji == emojiHint &&
                                      entry.docId != 0) {
                                    matchedDocId = entry.docId;
                                    break;
                                  }
                                }
                                if (matchedDocId != 0) break;
                              }
                            }
                            if (matchedDocId != 0) {
                              widget.store.sendSticker(matchedDocId);
                              widget.onClose();
                            } else {
                              widget.store.loadStickers();
                              widget.store.showToast(
                                'Loading sticker packs…',
                              );
                            }
                          },
                        );
                      },
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildGifTab(
    ExteraPalette p,
    ExteraConfig config,
    String fontFamily,
  ) {
    final saved = widget.store.savedGifs;
    final observed = _observedGifs(widget.store.messages);
    final trending = widget.store.gifTrendingEmojis;
    final searchQuery = _query.trim();
    final searchResults = widget.store.gifSearchResults;
    final searching = searchQuery.isNotEmpty;
    final animatePanel = widget.store.coreSettings
        .isAnimationEnabled(PowerSavingBits.animations);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _buildSearchField(p, fontFamily, hintText: 'Search GIFs (@gif)'),
        const SizedBox(height: 6),
        if (trending.isNotEmpty) ...<Widget>[
          SizedBox(
            height: 30,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: trending.length,
              separatorBuilder: (_, __) => const SizedBox(width: 5),
              itemBuilder: (context, idx) {
                final chipEmoji = trending[idx];
                final active = searchQuery == chipEmoji;
                return MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      _gifDebounce?.cancel();
                      _searchController.text = chipEmoji;
                      setState(() => _query = chipEmoji);
                      widget.store.searchGifs(chipEmoji);
                    },
                    child: Container(
                      width: 32,
                      height: 30,
                      decoration: BoxDecoration(
                        color: active
                            ? p.accentSoft
                            : p.searchBg.withValues(alpha: 0.65),
                        borderRadius: BorderRadius.circular(15),
                      ),
                      alignment: Alignment.center,
                      child: AppleEmojiGlyph(emoji: chipEmoji, size: 18),
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 6),
        ],
        Expanded(
          child: searching
              ? _buildInlineGifGrid(
                  p,
                  config,
                  fontFamily,
                  searchResults,
                  animatePanel,
                )
              : _buildSavedOrChatGifs(
                  p,
                  config,
                  fontFamily,
                  saved,
                  observed,
                  animatePanel,
                ),
        ),
      ],
    );
  }

  Widget _buildInlineGifGrid(
    ExteraPalette p,
    ExteraConfig config,
    String fontFamily,
    List<InlineGifResultItem> results,
    bool animatePanel,
  ) {
    if (widget.store.gifSearchLoading && results.isEmpty) {
      return Center(
        child: ExteraM3Loader(
          color: p.accent,
          size: 28,
          enabled: config.newLoadingStyle,
        ),
      );
    }
    if (results.isEmpty) {
      return _EmptyMediaTab(
        palette: p,
        fontFamily: fontFamily,
        icon: 'gif',
        title: 'No GIFs found',
        subtitle: 'Try a different keyword or pick a trending reaction above.',
      );
    }
    final nextOffset = widget.store.gifSearchNextOffset;
    return Column(
      children: <Widget>[
        Expanded(
          child: GridView.builder(
            padding: const EdgeInsets.only(bottom: 4),
            itemCount: results.length,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              childAspectRatio: 1.32,
            ),
            itemBuilder: (context, index) {
              final item = results[index];
              final isSaved = widget.store.savedGifs
                  .any((g) => g.docId != 0 && g.docId == item.docId);
              return ValueListenableBuilder<int>(
                valueListenable: widget.store.docThumbByIdNotifier(item.docId),
                builder: (context, _, __) {
                  final bytes = widget.store.docThumbById(item.docId);
                  return _GifTile(
                    palette: p,
                    config: config,
                    fontFamily: fontFamily,
                    bytes: bytes,
                    isSaved: isSaved,
                    onToggleSaved: item.docId != 0
                        ? () {
                            widget.store.saveGif(item.docId, !isSaved);
                            widget.store.showToast(
                              isSaved ? 'GIF removed' : 'GIF saved',
                            );
                          }
                        : null,
                    animatedChild: animatePanel
                        ? AnimatedMediaFrame(
                            store: widget.store,
                            streamKey: 'igif:${item.docId}',
                            docId: item.docId,
                            targetSize: 180,
                            loop: true,
                            enabled: true,
                            fallbackBytes: bytes,
                            fit: BoxFit.cover,
                          )
                        : null,
                    onTap: () {
                      widget.store.sendInlineGif(item.queryId, item.id);
                      widget.onClose();
                    },
                  );
                },
              );
            },
          ),
        ),
        if (nextOffset.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: _ActionPill(
              palette: p,
              fontFamily: fontFamily,
              icon: 'gif',
              label: widget.store.gifSearchLoading ? 'Loading…' : 'Load more GIFs',
              onTap: () {
                if (!widget.store.gifSearchLoading) {
                  widget.store.searchGifs(
                    widget.store.gifSearchQuery,
                    offset: nextOffset,
                  );
                }
              },
            ),
          ),
      ],
    );
  }

  Widget _buildSavedOrChatGifs(
    ExteraPalette p,
    ExteraConfig config,
    String fontFamily,
    List<SavedGifItem> saved,
    List<ChatMessage> observed,
    bool animatePanel,
  ) {
    if (saved.isNotEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          _SectionLabel(
            title: 'Saved GIFs (${saved.length})',
            palette: p,
            fontFamily: fontFamily,
          ),
          const SizedBox(height: 6),
          Expanded(
            child: GridView.builder(
              padding: const EdgeInsets.only(bottom: 4),
              itemCount: saved.length,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
                childAspectRatio: 1.32,
              ),
              itemBuilder: (context, index) {
                final gif = saved[index];
                return ValueListenableBuilder<int>(
                  valueListenable: widget.store.docThumbByIdNotifier(gif.docId),
                  builder: (context, _, __) {
                    final bytes = widget.store.docThumbById(gif.docId);
                    return _GifTile(
                      palette: p,
                      config: config,
                      fontFamily: fontFamily,
                      bytes: bytes,
                      isSaved: true,
                      onToggleSaved: gif.docId != 0
                          ? () {
                              widget.store.saveGif(gif.docId, false);
                              widget.store.showToast('GIF removed');
                            }
                          : null,
                      animatedChild: animatePanel
                          ? AnimatedMediaFrame(
                              store: widget.store,
                              streamKey: 'pgif:${gif.docId}',
                              docId: gif.docId,
                              targetSize: 180,
                              loop: true,
                              enabled: true,
                              fallbackBytes: bytes,
                              fit: BoxFit.cover,
                            )
                          : null,
                      onTap: () {
                        widget.store.sendGif(gif.docId);
                        widget.onClose();
                      },
                    );
                  },
                );
              },
            ),
          ),
        ],
      );
    }

    if (observed.isEmpty) {
      return _EmptyMediaTab(
        palette: p,
        fontFamily: fontFamily,
        icon: 'gif',
        title: 'No saved GIFs yet',
        subtitle: 'Search @gif above or save GIFs from any chat.',
        actionLabel: 'Reload GIFs',
        onAction: widget.store.loadStickers,
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        _SectionLabel(
          title: 'Chat GIFs (${observed.length})',
          palette: p,
          fontFamily: fontFamily,
        ),
        const SizedBox(height: 6),
        Expanded(
          child: GridView.builder(
            padding: const EdgeInsets.only(bottom: 4),
            itemCount: observed.length,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              childAspectRatio: 1.32,
            ),
            itemBuilder: (context, index) {
              final gif = observed[index];
              return ValueListenableBuilder<int>(
                valueListenable:
                    widget.store.docThumbNotifier(gif.peerId, gif.msgId),
                builder: (context, _, __) {
                  return ValueListenableBuilder<int>(
                    valueListenable:
                        widget.store.photoNotifier(gif.peerId, gif.msgId),
                    builder: (context, _, __) {
                      final bytes =
                          widget.store.docThumbFor(gif.peerId, gif.msgId) ??
                              widget.store.photoFor(gif.peerId, gif.msgId);
                      return _GifTile(
                        palette: p,
                        config: config,
                        fontFamily: fontFamily,
                        bytes: bytes,
                        onTap: () => widget.store.downloadMedia(gif),
                      );
                    },
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }
}

class _CategoryJumpIcon extends StatefulWidget {
  const _CategoryJumpIcon({
    required this.palette,
    required this.icon,
    required this.tooltip,
    required this.selected,
    required this.onTap,
    this.size = 30.0,
  });

  final ExteraPalette palette;
  final String icon;
  final String tooltip;
  final bool selected;
  final VoidCallback onTap;
  final double size;

  @override
  State<_CategoryJumpIcon> createState() => _CategoryJumpIconState();
}

class _CategoryJumpIconState extends State<_CategoryJumpIcon> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final active = widget.selected;
    return Tooltip(
      message: widget.tooltip,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: Container(
            width: widget.size,
            height: 28,
            decoration: BoxDecoration(
              color: active
                  ? p.accentSoft
                  : (_hovered ? p.hoverRow : Colors.transparent),
              borderRadius: BorderRadius.circular(9),
            ),
            alignment: Alignment.center,
            child: SolarIcon(
              widget.icon,
              size: 16,
              color: active
                  ? p.accent
                  : (_hovered ? p.iconPrimary : p.iconSecondary),
            ),
          ),
        ),
      ),
    );
  }
}

class _CustomPackJumpThumb extends StatefulWidget {
  const _CustomPackJumpThumb({
    required this.palette,
    required this.store,
    required this.docId,
    required this.fallbackEmoji,
    required this.tooltip,
    required this.selected,
    required this.onTap,
  });

  final ExteraPalette palette;
  final ChatStore store;
  final int docId;
  final String fallbackEmoji;
  final String tooltip;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_CustomPackJumpThumb> createState() => _CustomPackJumpThumbState();
}

class _CustomPackJumpThumbState extends State<_CustomPackJumpThumb> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final active = widget.selected;
    return Tooltip(
      message: widget.tooltip,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: active
                  ? p.accentSoft
                  : (_hovered ? p.hoverRow : Colors.transparent),
              borderRadius: BorderRadius.circular(9),
            ),
            alignment: Alignment.center,
            child: (widget.docId != 0 || widget.fallbackEmoji.isNotEmpty)
                ? AnimatedCustomEmoji(
                    store: widget.store,
                    docId: widget.docId,
                    fallbackEmoji: widget.fallbackEmoji,
                    size: 20,
                    animate: false,
                  )
                : SolarIcon(
                    'emoji_custom',
                    size: 16,
                    color: active
                        ? p.accent
                        : (_hovered ? p.iconPrimary : p.iconSecondary),
                  ),
          ),
        ),
      ),
    );
  }
}

class _AppleEmojiCell extends StatefulWidget {
  const _AppleEmojiCell({
    required this.emoji,
    required this.palette,
    required this.onTap,
    this.hasSkinTones = false,
    this.onSecondaryOrLongPress,
  });

  final String emoji;
  final ExteraPalette palette;
  final VoidCallback onTap;
  final bool hasSkinTones;
  final VoidCallback? onSecondaryOrLongPress;

  @override
  State<_AppleEmojiCell> createState() => _AppleEmojiCellState();
}

class _AppleEmojiCellState extends State<_AppleEmojiCell> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    return ExteraSpringTap(
      pressScale: 0.92,
      onTap: widget.onTap,
      onLongPress: widget.onSecondaryOrLongPress,
      onSecondaryTapUp: widget.onSecondaryOrLongPress != null
          ? (_) => widget.onSecondaryOrLongPress!()
          : null,
      onHoverChanged: (hovered) => setState(() => _hovered = hovered),
      child: Stack(
        alignment: Alignment.center,
        children: <Widget>[
          Container(
            decoration: BoxDecoration(
              color: _hovered ? p.hoverRow : Colors.transparent,
              borderRadius: BorderRadius.circular(10),
            ),
            alignment: Alignment.center,
            child: AppleEmojiGlyph(
              emoji: widget.emoji,
              size: 26,
            ),
          ),
          if (widget.hasSkinTones)
            Positioned(
              right: 3,
              bottom: 3,
              child: Container(
                width: 4,
                height: 4,
                decoration: BoxDecoration(
                  color: p.textMuted.withValues(alpha: 0.7),
                  shape: BoxShape.circle,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _CustomEmojiCell extends StatefulWidget {
  const _CustomEmojiCell({
    required this.store,
    required this.item,
    required this.palette,
    required this.animate,
    required this.onTap,
  });

  final ChatStore store;
  final CustomEmojiEntryItem item;
  final ExteraPalette palette;
  final bool animate;
  final VoidCallback onTap;

  @override
  State<_CustomEmojiCell> createState() => _CustomEmojiCellState();
}

class _CustomEmojiCellState extends State<_CustomEmojiCell> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    return ExteraSpringTap(
      pressScale: 0.92,
      onTap: widget.onTap,
      onHoverChanged: (hovered) => setState(() => _hovered = hovered),
      child: Container(
        decoration: BoxDecoration(
          color: _hovered ? p.hoverRow : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
        ),
        alignment: Alignment.center,
        child: AnimatedCustomEmoji(
          store: widget.store,
          docId: widget.item.docId,
          fallbackEmoji: widget.item.emoji,
          size: 26,
          animate: widget.animate,
        ),
      ),
    );
  }
}

class _CloseIconBtn extends StatefulWidget {
  const _CloseIconBtn({
    required this.palette,
    required this.onTap,
  });

  final ExteraPalette palette;
  final VoidCallback onTap;

  @override
  State<_CloseIconBtn> createState() => _CloseIconBtnState();
}

class _CloseIconBtnState extends State<_CloseIconBtn> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    return Tooltip(
      message: 'Close',
      child: ExteraSpringTap(
        pressScale: 0.92,
        onTap: widget.onTap,
        onHoverChanged: (hovered) => setState(() => _hovered = hovered),
        child: Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            color: _hovered ? p.hoverRow : Colors.transparent,
            borderRadius: BorderRadius.circular(999),
          ),
          alignment: Alignment.center,
          child: SolarIcon(
            'close',
            size: 15,
            color: _hovered ? p.iconPrimary : p.iconSecondary,
          ),
        ),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel({
    required this.title,
    required this.palette,
    required this.fontFamily,
  });

  final String title;
  final ExteraPalette palette;
  final String fontFamily;

  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      style: TextStyle(
        color: palette.textSecondary,
        fontSize: 11.5,
        fontWeight: FontWeight.w600,
        fontFamily: fontFamily,
        fontFamilyFallback: ExteraTypography.fallbackChain,
      ),
    );
  }
}

class _StickerTile extends StatefulWidget {
  const _StickerTile({
    required this.palette,
    required this.config,
    required this.bytes,
    required this.onTap,
    this.animatedChild,
    this.isFaved = false,
    this.onToggleFaved,
    this.onPreviewStart,
    this.onPreviewImmediate,
    this.onPreviewEnd,
  });

  final ExteraPalette palette;
  final ExteraConfig config;
  final Uint8List? bytes;
  final VoidCallback onTap;
  final Widget? animatedChild;
  final bool isFaved;
  final VoidCallback? onToggleFaved;
  final VoidCallback? onPreviewStart;
  final VoidCallback? onPreviewImmediate;
  final VoidCallback? onPreviewEnd;

  @override
  State<_StickerTile> createState() => _StickerTileState();
}

class _StickerTileState extends State<_StickerTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final showBadge =
        widget.onToggleFaved != null && (_hovered || widget.isFaved);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onLongPressStart: widget.onPreviewImmediate != null
          ? (_) => widget.onPreviewImmediate!()
          : null,
      onLongPressEnd:
          widget.onPreviewEnd != null ? (_) => widget.onPreviewEnd!() : null,
      onLongPressCancel: widget.onPreviewEnd,
      child: ExteraSpringTap(
        pressScale: 0.94,
        onTap: widget.onTap,
        onSecondaryTapUp: widget.onToggleFaved != null
            ? (_) => widget.onToggleFaved!()
            : null,
        onHoverChanged: (hovered) {
          setState(() => _hovered = hovered);
          if (hovered) {
            widget.onPreviewStart?.call();
          } else {
            widget.onPreviewEnd?.call();
          }
        },
        child: Container(
          padding: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            color: _hovered ? p.hoverRow : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
        child: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            widget.animatedChild != null
                ? widget.animatedChild!
                : (widget.bytes != null
                    ? Image.memory(
                        widget.bytes!,
                        fit: BoxFit.contain,
                        filterQuality: FilterQuality.medium,
                        gaplessPlayback: true,
                      )
                    : Center(
                        child: ExteraM3Loader(
                          color: p.accent,
                          size: 18,
                          enabled: widget.config.newLoadingStyle,
                        ),
                      )),
            if (showBadge)
              Positioned(
                top: 1,
                right: 1,
                child: Tooltip(
                  message: widget.isFaved
                      ? 'Remove from Favorites'
                      : 'Add to Favorites',
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: widget.onToggleFaved,
                    child: Container(
                      width: 20,
                      height: 20,
                      decoration: BoxDecoration(
                        color: p.elevatedBg.withValues(alpha: 0.9),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: widget.isFaved
                              ? p.accent.withValues(alpha: 0.45)
                              : p.divider,
                          width: 0.8,
                        ),
                      ),
                      alignment: Alignment.center,
                      child: SolarIcon(
                        'star',
                        size: 11,
                        color: widget.isFaved ? p.accent : p.textSecondary,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
      ),
    );
  }
}

class _StickerSearchResultRow extends StatefulWidget {
  const _StickerSearchResultRow({
    required this.store,
    required this.item,
    required this.palette,
    required this.fontFamily,
    required this.onPreview,
    required this.onToggleInstall,
  });

  final ChatStore store;
  final StickerSetSearchResultItem item;
  final ExteraPalette palette;
  final String fontFamily;
  final VoidCallback onPreview;
  final VoidCallback onToggleInstall;

  @override
  State<_StickerSearchResultRow> createState() =>
      _StickerSearchResultRowState();
}

class _StickerSearchResultRowState extends State<_StickerSearchResultRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final item = widget.item;
    final thumbDocId = item.covers.isNotEmpty
        ? item.covers.first.docId
        : item.thumbDocId;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: ExteraSpringTap(
        pressScale: 0.985,
        onTap: widget.onPreview,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 110),
          margin: const EdgeInsets.only(bottom: 5),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
          decoration: BoxDecoration(
            color: _hovered
                ? p.hoverRow
                : p.searchBg.withValues(alpha: 0.45),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: <Widget>[
              Container(
                width: 38,
                height: 38,
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: p.searchBg,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: thumbDocId != 0
                    ? ValueListenableBuilder<int>(
                        valueListenable:
                            widget.store.docThumbByIdNotifier(thumbDocId),
                        builder: (context, _, __) {
                          final bytes = widget.store.docThumbById(thumbDocId);
                          if (bytes != null) {
                            return Image.memory(
                              bytes,
                              fit: BoxFit.contain,
                              gaplessPlayback: true,
                            );
                          }
                          return Center(
                            child: SolarIcon(
                              'sticker',
                              size: 18,
                              color: p.iconSecondary,
                            ),
                          );
                        },
                      )
                    : Center(
                        child: SolarIcon(
                          'sticker',
                          size: 18,
                          color: p.iconSecondary,
                        ),
                      ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      item.title.isNotEmpty ? item.title : item.shortName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 12.6,
                        fontWeight: FontWeight.w600,
                        fontFamily: widget.fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      '${item.count} ${item.isEmoji ? 'emojis' : 'stickers'}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: p.textSecondary,
                        fontSize: 11.0,
                        fontFamily: widget.fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              ExteraSpringTap(
                pressScale: 0.94,
                onTap: widget.onToggleInstall,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 110),
                  height: 26,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    color: item.isInstalled ? p.searchBg : p.accentSoft,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    item.isInstalled ? 'Added' : 'Add',
                    style: TextStyle(
                      color: item.isInstalled ? p.textSecondary : p.accent,
                      fontSize: 11.4,
                      fontWeight: FontWeight.w600,
                      fontFamily: widget.fontFamily,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GifTile extends StatefulWidget {
  const _GifTile({
    required this.palette,
    required this.config,
    required this.fontFamily,
    required this.bytes,
    required this.onTap,
    this.animatedChild,
    this.isSaved = false,
    this.onToggleSaved,
  });

  final ExteraPalette palette;
  final ExteraConfig config;
  final String fontFamily;
  final Uint8List? bytes;
  final VoidCallback onTap;
  final Widget? animatedChild;
  final bool isSaved;
  final VoidCallback? onToggleSaved;

  @override
  State<_GifTile> createState() => _GifTileState();
}

class _GifTileState extends State<_GifTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    return ExteraSpringTap(
      pressScale: 0.94,
      onTap: widget.onTap,
      onHoverChanged: (hovered) => setState(() => _hovered = hovered),
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: p.searchBg.withValues(alpha: 0.55),
          borderRadius: BorderRadius.circular(12),
          border: _hovered
              ? Border.all(color: p.accent.withValues(alpha: 0.65), width: 1.5)
              : null,
        ),
        child: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            if (widget.animatedChild != null)
              widget.animatedChild!
            else if (widget.bytes != null)
              Image.memory(
                widget.bytes!,
                fit: BoxFit.cover,
                filterQuality: FilterQuality.medium,
                gaplessPlayback: true,
              )
            else
              Center(
                child: SolarIcon(
                  'gif',
                  size: 22,
                  color: p.textSecondary,
                ),
              ),
            Positioned(
              left: 6,
              bottom: 6,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 5,
                  vertical: 2,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xAA000000),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  'GIF',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 9.5,
                    fontWeight: FontWeight.w700,
                    fontFamily: widget.fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
              ),
            ),
            if (_hovered && widget.onToggleSaved != null)
              Positioned(
                top: 6,
                right: 6,
                child: Tooltip(
                  message: widget.isSaved ? 'Remove GIF' : 'Save GIF',
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: widget.onToggleSaved,
                    child: Container(
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        color: const Color(0xCC000000),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      alignment: Alignment.center,
                      child: SolarIcon(
                        widget.isSaved ? 'delete' : 'save',
                        size: 13,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _PackRailTile extends StatefulWidget {
  const _PackRailTile({
    required this.palette,
    required this.title,
    required this.selected,
    required this.thumbBytes,
    required this.onTap,
  });

  final ExteraPalette palette;
  final String title;
  final bool selected;
  final Uint8List? thumbBytes;
  final VoidCallback onTap;

  @override
  State<_PackRailTile> createState() => _PackRailTileState();
}

class _PackRailTileState extends State<_PackRailTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    return Tooltip(
      message: widget.title,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: Container(
            width: 38,
            height: 38,
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: widget.selected
                  ? p.accentSoft
                  : (_hovered
                      ? p.hoverRow
                      : p.searchBg.withValues(alpha: 0.55)),
              borderRadius: BorderRadius.circular(12),
            ),
            child: widget.thumbBytes != null
                ? Image.memory(
                    widget.thumbBytes!,
                    fit: BoxFit.contain,
                    gaplessPlayback: true,
                  )
                : Center(
                    child: SolarIcon(
                      'sticker',
                      size: 16,
                      color: widget.selected ? p.accent : p.iconSecondary,
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}

class _ActionPill extends StatefulWidget {
  const _ActionPill({
    required this.palette,
    required this.fontFamily,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final ExteraPalette palette;
  final String fontFamily;
  final String icon;
  final String label;
  final VoidCallback onTap;

  @override
  State<_ActionPill> createState() => _ActionPillState();
}

class _ActionPillState extends State<_ActionPill> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: _hovered ? p.accent.withValues(alpha: 0.22) : p.accentSoft,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              SolarIcon(widget.icon, size: 13, color: p.accent),
              const SizedBox(width: 5),
              Text(
                widget.label,
                style: TextStyle(
                  color: p.accent,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  fontFamily: widget.fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyMediaTab extends StatelessWidget {
  const _EmptyMediaTab({
    required this.palette,
    required this.fontFamily,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.actionLabel,
    this.onAction,
  });

  final ExteraPalette palette;
  final String fontFamily;
  final String icon;
  final String title;
  final String subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: p.accentSoft,
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: SolarIcon(icon, size: 22, color: p.accent),
            ),
            const SizedBox(height: 12),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: p.textPrimary,
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                fontFamily: fontFamily,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: p.textSecondary,
                fontSize: 12,
                height: 1.35,
                fontFamily: fontFamily,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
            ),
            if (actionLabel != null && onAction != null) ...<Widget>[
              const SizedBox(height: 12),
              _ActionPill(
                palette: p,
                fontFamily: fontFamily,
                icon: icon,
                label: actionLabel!,
                onTap: onAction!,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _CustomEmojiPackSection {
  const _CustomEmojiPackSection({
    required this.id,
    required this.accessHash,
    required this.title,
    required this.shortName,
    required this.thumbDocId,
    required this.items,
    required this.isInstalled,
    required this.isFeatured,
  });

  final int id;
  final int accessHash;
  final String title;
  final String shortName;
  final int thumbDocId;
  final List<CustomEmojiEntryItem> items;
  final bool isInstalled;
  final bool isFeatured;
}
