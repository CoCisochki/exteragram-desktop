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

part 'picker_parts/picker_emoji_tab.dart';
part 'picker_parts/picker_stickers_tab.dart';
part 'picker_parts/picker_gif_tab.dart';
part 'picker_parts/picker_emoji_widgets.dart';
part 'picker_parts/picker_media_widgets.dart';

enum _PickerTab {
  emoji,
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
  final ScrollController _stickerScrollController = ScrollController();
  final ScrollController _packRailController = ScrollController();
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

  void _setState(VoidCallback fn) => setState(fn);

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
    for (final st in widget.store.favedStickers.take(12)) {
      widget.store.ensureDocThumbById(st.docId);
    }
    for (final st in widget.store.recentStickers.take(12)) {
      widget.store.ensureDocThumbById(st.docId);
    }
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
    _stickerScrollController.dispose();
    _packRailController.dispose();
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
    if (tab == _PickerTab.stickers || tab == _PickerTab.gif) {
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
                            switchOutCurve: Curves.easeOutCubic,
                            layoutBuilder: (currentChild, previousChildren) =>
                                Stack(
                              alignment: Alignment.topCenter,
                              children: <Widget>[
                                for (final prev in previousChildren)
                                  IgnorePointer(child: prev),
                                if (currentChild != null) currentChild,
                              ],
                            ),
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

  static final RegExp _invisiblePackTitleChars = RegExp(
    r'[\p{Z}\p{Cf}\p{Cc}\p{Cn}\u034F\u115F\u1160\u17B4\u17B5\u180E\u2800\u3164\uFE00-\uFE0F\uFFA0]+',
    unicode: true,
  );

  static bool _hasVisiblePackTitle(String title) {
    return title.replaceAll(_invisiblePackTitleChars, '').isNotEmpty;
  }
}
