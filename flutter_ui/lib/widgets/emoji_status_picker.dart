import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../models/chat_models.dart';
import '../state/chat_store.dart';
import '../state/controllers/performance_controller.dart';
import '../theme/extera_motion.dart';
import '../theme/extera_theme.dart';
import 'animated_custom_emoji.dart';
import 'extera_settings_modal.dart';
import 'glass_surface.dart';
import 'solar_icon.dart';

part 'emoji_status_parts/emoji_status_tabs.dart';
part 'emoji_status_parts/emoji_status_grid.dart';
part 'emoji_status_parts/emoji_status_duration_menu.dart';

const String _kGemDiamondSvg =
    '<svg viewBox="0 0 24 24" fill="none" xmlns="http://www.w3.org/2000/svg">'
    '<path d="M6.2 4.5H17.8L21.5 9.5L12 20L2.5 9.5L6.2 4.5Z" '
    'stroke="currentColor" stroke-width="1.8" stroke-linejoin="round"/>'
    '<path d="M2.5 9.5H21.5M8.5 4.5L7 9.5L12 20L17 9.5L15.5 4.5" '
    'stroke="currentColor" stroke-width="1.5" stroke-linejoin="round"/>'
    '</svg>';

Future<void> showEmojiStatusPicker(
  BuildContext context,
  ChatStore store, {
  required Offset anchorGlobal,
  required int peerId,
  int currentDocId = 0,
  int currentCollectibleId = 0,
  bool isChannel = false,
  bool centered = false,
}) {
  store.loadEmojiStatuses();
  if (peerId != 0) {
    store.loadStarGifts(peerId: peerId);
  }
  return showExteraDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Close emoji status picker',
    barrierColor: centered ? Colors.black45 : Colors.transparent,
    transitionDuration: const Duration(milliseconds: 190),
    reverseTransitionDuration: const Duration(milliseconds: 135),
    builder: (dlgCtx) => _EmojiStatusPickerOverlay(
      store: store,
      anchorGlobal: anchorGlobal,
      peerId: peerId,
      currentDocId: currentDocId,
      currentCollectibleId: currentCollectibleId,
      isChannel: isChannel,
      centered: centered,
    ),
    transitionBuilder: (dlgCtx, anim, _, child) => FadeTransition(
      opacity: CurvedAnimation(
        parent: anim,
        curve: ExteraMotion.curve(dlgCtx, smooth: true),
      ),
      child: IgnorePointer(
        ignoring: anim.status == AnimationStatus.reverse,
        child: child,
      ),
    ),
  );
}

Future<void> showEmojiStatusPopover(
  BuildContext context,
  ChatStore store, {
  required Offset anchorGlobal,
  required int peerId,
  int currentDocId = 0,
  int currentCollectibleId = 0,
  bool isChannel = false,
}) =>
    showEmojiStatusPicker(
      context,
      store,
      anchorGlobal: anchorGlobal,
      peerId: peerId,
      currentDocId: currentDocId,
      currentCollectibleId: currentCollectibleId,
      isChannel: isChannel,
    );

class _EmojiStatusPickerOverlay extends StatefulWidget {
  const _EmojiStatusPickerOverlay({
    required this.store,
    required this.anchorGlobal,
    required this.peerId,
    required this.currentDocId,
    required this.currentCollectibleId,
    required this.isChannel,
    required this.centered,
  });

  final ChatStore store;
  final Offset anchorGlobal;
  final int peerId;
  final int currentDocId;
  final int currentCollectibleId;
  final bool isChannel;
  final bool centered;

  @override
  State<_EmojiStatusPickerOverlay> createState() =>
      _EmojiStatusPickerOverlayState();
}

class _EmojiStatusPickerOverlayState extends State<_EmojiStatusPickerOverlay> {
  static const String _tabRecent = 'recent';
  static const String _tabCollectibles = 'collectibles';
  static const int _recentCollapsedMax = 40;
  static const int _packCollapsedMax = 24;

  final TextEditingController _searchCtrl = TextEditingController();
  final FocusNode _searchFocus = FocusNode();
  final ScrollController _gridCtrl = ScrollController();
  final ScrollController _tabsCtrl = ScrollController();
  final GlobalKey _viewportKey = GlobalKey();
  final Map<String, GlobalKey> _sectionKeys = <String, GlobalKey>{};

  Timer? _searchDebounce;
  String _query = '';
  int? _selectedGroupIdx;
  String _activeTab = _tabRecent;
  bool _recentExpanded = false;
  final Set<int> _expandedPackIds = <int>{};
  bool _programmaticScroll = false;

  @override
  void initState() {
    super.initState();
    _gridCtrl.addListener(_onGridScroll);
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _gridCtrl.removeListener(_onGridScroll);
    _gridCtrl.dispose();
    _tabsCtrl.dispose();
    _searchCtrl.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  GlobalKey _keyForSection(String id) =>
      _sectionKeys.putIfAbsent(id, GlobalKey.new);

  bool get _isSearching => _query.trim().isNotEmpty || _selectedGroupIdx != null;

  void _onGridScroll() {
    if (_programmaticScroll || _isSearching) {
      return;
    }
    final vpBox = _viewportKey.currentContext?.findRenderObject() as RenderBox?;
    if (vpBox == null || !vpBox.attached) {
      return;
    }
    final vpTop = vpBox.localToGlobal(Offset.zero).dy;
    String nextTab = _tabRecent;
    double bestY = double.negativeInfinity;
    for (final entry in _sectionKeys.entries) {
      final box = entry.value.currentContext?.findRenderObject() as RenderBox?;
      if (box == null || !box.attached) {
        continue;
      }
      final relY = box.localToGlobal(Offset.zero).dy - vpTop;
      if (relY <= 36.0 && relY > bestY) {
        bestY = relY;
        nextTab = entry.key;
      }
    }
    if (_gridCtrl.hasClients && _gridCtrl.offset < 18.0) {
      nextTab = _tabRecent;
    }
    if (nextTab != _activeTab && mounted) {
      setState(() => _activeTab = nextTab);
    }
  }

  Future<void> _jumpToSection(String id) async {
    setState(() => _activeTab = id);
    if (id == _tabRecent) {
      if (_gridCtrl.hasClients) {
        _programmaticScroll = true;
        await _gridCtrl.animateTo(
          0.0,
          duration: ExteraMotion.duration(
            context,
            const Duration(milliseconds: 210),
          ),
          curve: ExteraMotion.curve(context, smooth: true),
        );
        _programmaticScroll = false;
      }
      return;
    }
    final targetCtx = _sectionKeys[id]?.currentContext;
    if (targetCtx == null) {
      return;
    }
    _programmaticScroll = true;
    await Scrollable.ensureVisible(
      targetCtx,
      alignment: 0.0,
      duration: ExteraMotion.duration(
        context,
        const Duration(milliseconds: 220),
      ),
      curve: ExteraMotion.curve(context, smooth: true),
    );
    _programmaticScroll = false;
  }

  void _onQueryChanged(String value) {
    setState(() => _query = value);
    _triggerSearch();
  }

  void _toggleGroup(int index, List<EmojiStatusGroupItem> groups) {
    setState(() {
      if (_selectedGroupIdx == index) {
        _selectedGroupIdx = null;
      } else {
        _selectedGroupIdx = index;
      }
    });
    _triggerSearch(groups: groups);
  }

  void _clearSearch() {
    _searchDebounce?.cancel();
    _searchCtrl.clear();
    setState(() {
      _query = '';
      _selectedGroupIdx = null;
    });
    widget.store.searchEmojiStatuses();
  }

  void _triggerSearch({List<EmojiStatusGroupItem>? groups}) {
    _searchDebounce?.cancel();
    final q = _query.trim();
    final activeGroups = groups ?? widget.store.emojiStatuses.groups;
    final grp = (_selectedGroupIdx != null &&
            _selectedGroupIdx! >= 0 &&
            _selectedGroupIdx! < activeGroups.length)
        ? activeGroups[_selectedGroupIdx!]
        : null;
    final emoticon =
        (grp != null && grp.emoticons.isNotEmpty) ? grp.emoticons.first : '';
    final emoticons = grp?.emoticons ?? const <String>[];
    if (q.isEmpty && emoticon.isEmpty && emoticons.isEmpty) {
      widget.store.searchEmojiStatuses();
      return;
    }
    _searchDebounce = Timer(const Duration(milliseconds: 180), () {
      if (!mounted) {
        return;
      }
      widget.store.searchEmojiStatuses(
        query: q,
        emoticon: emoticon,
        emoticons: emoticons,
      );
    });
  }

  bool _isSameAsCurrent(EmojiStatusEntryItem entry) {
    if (entry.collectibleId != 0) {
      return widget.currentCollectibleId == entry.collectibleId ||
          (widget.currentCollectibleId == 0 &&
              entry.docId != 0 &&
              entry.docId == widget.currentDocId);
    }
    return entry.docId != 0 &&
        widget.currentCollectibleId == 0 &&
        entry.docId == widget.currentDocId;
  }

  void _applyStatus(
    EmojiStatusEntryItem entry, {
    int until = 0,
    bool forceApply = false,
  }) {
    final store = widget.store;
    if (!forceApply && _isSameAsCurrent(entry)) {
      _clearStatus();
      return;
    }
    final isSelfPeer =
        widget.peerId == 0 || widget.peerId == store.session.selfId;
    store.updateEmojiStatus(
      documentId: entry.docId != 0 ? formatUint64Id(entry.docId) : '0',
      until: until,
      collectibleId: entry.collectibleId != 0
          ? formatUint64Id(entry.collectibleId)
          : null,
      peerId: isSelfPeer ? null : widget.peerId,
    );
    store.showToast('Emoji status updated');
    Navigator.of(context).pop();
  }

  void _clearStatus() {
    final store = widget.store;
    final isSelfPeer =
        widget.peerId == 0 || widget.peerId == store.session.selfId;
    store.updateEmojiStatus(
      documentId: '0',
      until: 0,
      peerId: isSelfPeer ? null : widget.peerId,
    );
    store.showToast('Emoji status cleared');
    Navigator.of(context).pop();
  }

  Future<void> _openDurationOverlay(EmojiStatusEntryItem entry) async {
    if (entry.docId == 0 && entry.collectibleId == 0) {
      return;
    }
    final pickedUntil = await showExteraDialog<int>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Cancel status timer',
      barrierColor: Colors.transparent,
      transitionDuration: const Duration(milliseconds: 210),
      reverseTransitionDuration: const Duration(milliseconds: 140),
      builder: (dlgCtx) => _StatusDurationOverlay(
        store: widget.store,
        entry: entry,
        animate: widget.store.coreSettings
            .isAnimationEnabled(PowerSavingBits.emojiStatus),
      ),
      transitionBuilder: (dlgCtx, anim, _, child) => FadeTransition(
        opacity: CurvedAnimation(
          parent: anim,
          curve: ExteraMotion.curve(dlgCtx, smooth: true),
        ),
        child: IgnorePointer(
          ignoring: anim.status == AnimationStatus.reverse,
          child: child,
        ),
      ),
    );
    if (!mounted || pickedUntil == null) {
      return;
    }
    _applyStatus(entry, until: pickedUntil, forceApply: true);
  }

  void _setState(VoidCallback fn) => setState(fn);

  String _formatExpiry(int untilEpochSec) {
    final dt =
        DateTime.fromMillisecondsSinceEpoch(untilEpochSec * 1000).toLocal();
    final now = DateTime.now();
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    if (dt.year == now.year && dt.month == now.month && dt.day == now.day) {
      return 'today at $hh:$mm';
    }
    final tomorrow = now.add(const Duration(days: 1));
    if (dt.year == tomorrow.year &&
        dt.month == tomorrow.month &&
        dt.day == tomorrow.day) {
      return 'tomorrow at $hh:$mm';
    }
    const months = <String>[
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${months[dt.month - 1]} ${dt.day} at $hh:$mm';
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final p = store.palette;
    final cfg = store.config;
    final ff = ExteraTypography.fontFamily(cfg.fontMode);
    final screen = MediaQuery.sizeOf(context);
    final popW = math.min(
      widget.centered ? 368.0 : 352.0,
      math.max(260.0, screen.width - 24.0),
    );
    final popH = math.min(
      widget.centered ? 456.0 : 420.0,
      math.max(280.0, screen.height - 24.0),
    );

    final double left;
    final double top;
    final Alignment scaleAlignment;
    if (widget.centered) {
      left = (screen.width - popW) * 0.5;
      top = (screen.height - popH) * 0.5;
      scaleAlignment = Alignment.center;
    } else {
      left = (widget.anchorGlobal.dx - popW * 0.5)
          .clamp(12.0, math.max(12.0, screen.width - popW - 12.0))
          .toDouble();
      final fitsBelow = widget.anchorGlobal.dy + 8.0 + popH <= screen.height - 12.0;
      if (fitsBelow) {
        top = (widget.anchorGlobal.dy + 8.0)
            .clamp(12.0, math.max(12.0, screen.height - popH - 12.0))
            .toDouble();
        scaleAlignment = Alignment.topCenter;
      } else {
        top = (widget.anchorGlobal.dy - popH - 12.0)
            .clamp(12.0, math.max(12.0, screen.height - popH - 12.0))
            .toDouble();
        scaleAlignment = Alignment.bottomCenter;
      }
    }

    final effectiveStyle = cfg.glassSurfaceStyle == GlassSurfaceStyle.solid
        ? GlassSurfaceStyle.frosted
        : cfg.glassSurfaceStyle;

    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.escape): () =>
            Navigator.of(context).pop(),
      },
      child: Material(
        type: MaterialType.transparency,
        child: Stack(
          children: <Widget>[
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => Navigator.of(context).pop(),
                onSecondaryTap: () => Navigator.of(context).pop(),
              ),
            ),
            Positioned(
              left: left,
              top: top,
              width: popW,
              height: popH,
              child: TweenAnimationBuilder<double>(
                tween: Tween<double>(begin: 0.93, end: 1.0),
                duration: ExteraMotion.duration(
                  context,
                  const Duration(milliseconds: 190),
                ),
                curve: ExteraMotion.curve(context),
                builder: (_, s, child) => Transform.scale(
                  scale: s,
                  alignment: scaleAlignment,
                  child: child,
                ),
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(22),
                    boxShadow: <BoxShadow>[
                      BoxShadow(
                        color: Colors.black.withValues(alpha: p.isDark ? 0.52 : 0.22),
                        blurRadius: 28,
                        offset: const Offset(0, 10),
                      ),
                    ],
                  ),
                  child: GlassSurface(
                    palette: p,
                    baseColor: p.elevatedBg,
                    surfaceStyle: effectiveStyle,
                    outlineStyle: cfg.glassOutlineStyle,
                    borderRadius: BorderRadius.circular(22),
                    padding: EdgeInsets.zero,
                    child: AnimatedBuilder(
                      animation: store,
                      builder: (context, _) {
                        final statuses = store.emojiStatuses;
                        final sets = store.customEmojiSets
                            .where(
                              (s) =>
                                  s.title.trim().isNotEmpty &&
                                  s.items.isNotEmpty,
                            )
                            .toList(growable: false);
                        final collectibles = _buildCollectiblesList(statuses);
                        final recentItems = _buildRecentSection(statuses, sets);
                        final animateEmojis = store.coreSettings
                            .isAnimationEnabled(PowerSavingBits.emojiStatus);
                        final nowSec =
                            DateTime.now().millisecondsSinceEpoch ~/ 1000;
                        final isSelfPeer = widget.peerId == 0 ||
                            widget.peerId == store.session.selfId;
                        final activeUntil = isSelfPeer
                            ? math.max(
                                store.selfEmojiStatusUntil,
                                statuses.selfStatusUntil,
                              )
                            : (store.peerInfo?.peerId == widget.peerId
                                ? (store.peerInfo?.emojiStatusUntil ?? 0)
                                : (store
                                        .profileFor(widget.peerId)
                                        ?.emojiStatusUntil ??
                                    0));
                        final hasExpiry = activeUntil > nowSec &&
                            (widget.currentDocId != 0 ||
                                widget.currentCollectibleId != 0);

                        final visibleGroups = statuses.groups
                            .where(
                              (g) => g.iconDocId != 0 && g.emoticons.isNotEmpty,
                            )
                            .toList(growable: false);

                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: <Widget>[
                            _buildTopTabStrip(
                              context,
                              p: p,
                              ff: ff,
                              collectibles: collectibles,
                              sets: sets,
                              animateEmojis: animateEmojis,
                            ),
                            _buildSearchPill(
                              context,
                              p: p,
                              ff: ff,
                              groups: visibleGroups,
                            ),
                            _buildTimerHintRow(
                              context,
                              p: p,
                              ff: ff,
                              hasExpiry: hasExpiry,
                              activeUntil: activeUntil,
                            ),
                            Expanded(
                              key: _viewportKey,
                              child: ClipRect(
                                child: _isSearching
                                    ? _buildSearchGrid(
                                        context,
                                        p: p,
                                        ff: ff,
                                        statuses: statuses,
                                        collectibles: collectibles,
                                        sets: sets,
                                        animateEmojis: animateEmojis,
                                      )
                                    : _buildBrowseSlivers(
                                        context,
                                        p: p,
                                        ff: ff,
                                        recentItems: recentItems,
                                        collectibles: collectibles,
                                        sets: sets,
                                        animateEmojis: animateEmojis,
                                      ),
                              ),
                            ),
                          ],
                        );
                      },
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
