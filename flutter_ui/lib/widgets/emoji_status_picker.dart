import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../models/chat_models.dart';
import '../state/chat_store.dart';
import '../theme/extera_motion.dart';
import '../theme/extera_theme.dart';
import 'animated_custom_emoji.dart';
import 'extera_settings_modal.dart';
import 'glass_surface.dart';
import 'solar_icon.dart';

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
      child: child,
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
        child: child,
      ),
    );
    if (!mounted || pickedUntil == null) {
      return;
    }
    _applyStatus(entry, until: pickedUntil, forceApply: true);
  }

  List<EmojiStatusEntryItem> _buildCollectiblesList(
    EmojiStatusesData statuses,
  ) {
    final merged = <EmojiStatusEntryItem>[];
    final seenCols = <int>{};
    final seenDocs = <int>{};
    for (final c in statuses.collectibles) {
      if (c.docId == 0 && c.collectibleId == 0) {
        continue;
      }
      if (c.collectibleId != 0 && !seenCols.add(c.collectibleId)) {
        continue;
      }
      if (c.docId != 0) {
        seenDocs.add(c.docId);
      }
      merged.add(c);
    }
    for (final g in widget.store.starGiftsFor(widget.peerId)) {
      if (!g.isUnique || g.refunded || g.docId == 0) {
        continue;
      }
      final cid = g.uniqueId != 0 ? g.uniqueId : g.id;
      if (cid != 0 && seenCols.contains(cid)) {
        continue;
      }
      if (seenDocs.contains(g.docId)) {
        continue;
      }
      if (cid != 0) {
        seenCols.add(cid);
      }
      seenDocs.add(g.docId);
      merged.add(
        EmojiStatusEntryItem(
          docId: g.docId,
          collectibleId: cid,
          title: g.num > 0 ? '${g.title} #${g.num}' : g.title,
          slug: g.slug,
          patternDocId: g.patternDocId,
          centerColor:
              g.backdropCenter != 0 ? g.backdropCenter : g.backdropCenterColor,
          edgeColor:
              g.backdropEdge != 0 ? g.backdropEdge : g.backdropEdgeColor,
          patternColor: g.backdropPattern,
          textColor: g.backdropText,
        ),
      );
    }
    return merged;
  }

  List<EmojiStatusEntryItem> _buildRecentSection(
    EmojiStatusesData statuses,
    List<CustomEmojiSetItem> sets,
  ) {
    final result = <EmojiStatusEntryItem>[];
    final seenDoc = <int>{};
    final seenCol = <int>{};

    void addItem(EmojiStatusEntryItem item) {
      if (item.docId == 0 && item.collectibleId == 0) {
        return;
      }
      if (item.collectibleId != 0) {
        if (!seenCol.add(item.collectibleId)) {
          return;
        }
      } else if (!seenDoc.add(item.docId)) {
        return;
      }
      result.add(item);
    }

    for (final c in statuses.colored) {
      addItem(
        EmojiStatusEntryItem(
          docId: c.docId,
          emoji: c.emoji,
          isColored: true,
        ),
      );
    }
    for (final r in statuses.recent) {
      addItem(r);
    }
    for (final d in statuses.defaultList) {
      addItem(d);
    }
    if (result.length <= statuses.colored.length) {
      for (final id in widget.store.config.recentCustomEmojis) {
        if (id != 0) {
          addItem(EmojiStatusEntryItem(docId: id));
        }
      }
      for (final s in sets.take(3)) {
        for (final it in s.items.take(16)) {
          addItem(
            EmojiStatusEntryItem(
              docId: it.docId,
              emoji: it.emoji,
              isColored: it.isColored,
            ),
          );
        }
      }
    }
    return result;
  }

  List<EmojiStatusEntryItem> _buildLocalAndCloudSearch(
    EmojiStatusesData statuses,
    List<EmojiStatusEntryItem> collectibles,
    List<CustomEmojiSetItem> sets,
  ) {
    final q = _query.trim().toLowerCase();
    final activeGroups = statuses.groups;
    final grp = (_selectedGroupIdx != null &&
            _selectedGroupIdx! >= 0 &&
            _selectedGroupIdx! < activeGroups.length)
        ? activeGroups[_selectedGroupIdx!]
        : null;
    final emoticonSet = grp != null ? grp.emoticons.toSet() : const <String>{};

    bool matchesEmoji(String emoji) {
      if (emoticonSet.isNotEmpty && !emoticonSet.contains(emoji)) {
        return false;
      }
      if (q.isNotEmpty && !emoji.toLowerCase().contains(q)) {
        return false;
      }
      return true;
    }

    final merged = <EmojiStatusEntryItem>[];
    final seenDoc = <int>{};
    final seenCol = <int>{};

    void push(EmojiStatusEntryItem item) {
      if (item.docId == 0 && item.collectibleId == 0) {
        return;
      }
      if (item.collectibleId != 0) {
        if (!seenCol.add(item.collectibleId)) {
          return;
        }
      } else if (!seenDoc.add(item.docId)) {
        return;
      }
      merged.add(item);
    }

    for (final c in collectibles) {
      final hitText = q.isEmpty ||
          c.title.toLowerCase().contains(q) ||
          c.slug.toLowerCase().contains(q);
      if (emoticonSet.isEmpty && hitText) {
        push(c);
      }
    }
    for (final e in widget.store.emojiStatusSearchResults) {
      push(e);
    }
    for (final e in statuses.colored) {
      if (matchesEmoji(e.emoji)) {
        push(
          EmojiStatusEntryItem(
            docId: e.docId,
            emoji: e.emoji,
            isColored: true,
          ),
        );
      }
    }
    for (final e in <EmojiStatusEntryItem>[
      ...statuses.recent,
      ...statuses.defaultList,
    ]) {
      if (matchesEmoji(e.emoji)) {
        push(e);
      }
    }
    for (final s in sets) {
      final setHit = q.isNotEmpty &&
          emoticonSet.isEmpty &&
          (s.title.toLowerCase().contains(q) ||
              s.shortName.toLowerCase().contains(q));
      for (final it in s.items) {
        if (setHit || matchesEmoji(it.emoji)) {
          push(
            EmojiStatusEntryItem(
              docId: it.docId,
              emoji: it.emoji,
              isColored: it.isColored,
            ),
          );
        }
      }
    }
    return merged;
  }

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
                            : (store.peerInfo?.emojiStatusUntil ?? 0);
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

  Widget _buildTopTabStrip(
    BuildContext context, {
    required ExteraPalette p,
    required String? ff,
    required List<EmojiStatusEntryItem> collectibles,
    required List<CustomEmojiSetItem> sets,
    required bool animateEmojis,
  }) {
    final pillFill = p.isDark
        ? Colors.white.withValues(alpha: 0.13)
        : Colors.black.withValues(alpha: 0.08);
    return Container(
      height: 44,
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 4),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: p.divider.withValues(alpha: 0.35),
            width: 0.7,
          ),
        ),
      ),
      child: Row(
        children: <Widget>[
          _TabStripButton(
            selected: _activeTab == _tabRecent,
            pillColor: pillFill,
            tooltip: 'Recent & Default',
            onTap: () => _jumpToSection(_tabRecent),
            child: SolarIcon(
              'emoji_recent',
              size: 18,
              color: _activeTab == _tabRecent ? p.textPrimary : p.iconSecondary,
            ),
          ),
          if (collectibles.isNotEmpty) ...<Widget>[
            const SizedBox(width: 2),
            _TabStripButton(
              selected: _activeTab == _tabCollectibles,
              pillColor: pillFill,
              tooltip: 'Collectibles',
              onTap: () => _jumpToSection(_tabCollectibles),
              child: SvgPicture.string(
                _kGemDiamondSvg,
                width: 18,
                height: 18,
                colorFilter: ColorFilter.mode(
                  _activeTab == _tabCollectibles
                      ? p.textPrimary
                      : p.iconSecondary,
                  BlendMode.srcIn,
                ),
              ),
            ),
          ],
          Container(
            width: 1,
            height: 18,
            margin: const EdgeInsets.symmetric(horizontal: 6),
            color: p.divider.withValues(alpha: 0.45),
          ),
          Expanded(
            child: ListView.separated(
              controller: _tabsCtrl,
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              itemCount: sets.length,
              separatorBuilder: (_, __) => const SizedBox(width: 2),
              itemBuilder: (_, idx) {
                final s = sets[idx];
                final sectionId = 'set:${s.id}';
                final thumbDocId = s.thumbDocId != 0
                    ? s.thumbDocId
                    : (s.items.isNotEmpty ? s.items.first.docId : 0);
                final firstColored = s.items.isNotEmpty && s.items.first.isColored;
                return _TabStripButton(
                  selected: _activeTab == sectionId,
                  pillColor: pillFill,
                  tooltip: s.title,
                  onTap: () => _jumpToSection(sectionId),
                  child: Opacity(
                    opacity: s.isInstalled ? 1.0 : 0.62,
                    child: AnimatedCustomEmoji(
                      store: widget.store,
                      docId: thumbDocId,
                      size: 21,
                      animate: animateEmojis,
                      color: firstColored ? p.accent : null,
                      fallbackEmoji:
                          s.items.isNotEmpty ? s.items.first.emoji : '',
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(width: 4),
          _TabStripButton(
            selected: false,
            pillColor: pillFill,
            tooltip: 'Emoji Packs Settings',
            onTap: () {
              final nav = Navigator.of(context);
              nav.pop();
              showExteraSettingsModal(
                context,
                widget.store,
                initialPage: 'stickers',
              );
            },
            child: SolarIcon(
              'settings',
              size: 18,
              color: p.accent,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchPill(
    BuildContext context, {
    required ExteraPalette p,
    required String? ff,
    required List<EmojiStatusGroupItem> groups,
  }) {
    final pillBg = p.isDark
        ? Colors.white.withValues(alpha: 0.08)
        : Colors.black.withValues(alpha: 0.06);
    final showGroupStrip = _query.trim().isEmpty && groups.isNotEmpty;
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 4),
      child: Container(
        height: 36,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: pillBg,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(
          children: <Widget>[
            SolarIcon('search', size: 16, color: p.iconSecondary),
            const SizedBox(width: 7),
            Expanded(
              child: TextField(
                controller: _searchCtrl,
                focusNode: _searchFocus,
                onChanged: _onQueryChanged,
                style: TextStyle(
                  color: p.textPrimary,
                  fontSize: 13.0,
                  fontFamily: ff,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
                decoration: InputDecoration(
                  isDense: true,
                  contentPadding: EdgeInsets.zero,
                  border: InputBorder.none,
                  hintText: 'Search',
                  hintStyle: TextStyle(
                    color: p.textMuted,
                    fontSize: 13.0,
                    fontFamily: ff,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
              ),
            ),
            if (showGroupStrip)
              SizedBox(
                width: math.min(160.0, groups.length * 30.0),
                height: 28,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  physics: const BouncingScrollPhysics(),
                  itemCount: groups.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 2),
                  itemBuilder: (_, idx) {
                    final g = groups[idx];
                    final active = _selectedGroupIdx == idx;
                    final chipColor = active ? p.accent : p.iconSecondary;
                    return Tooltip(
                      message: g.emoticons.first,
                      child: MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => _toggleGroup(idx, groups),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 140),
                            width: 28,
                            height: 28,
                            decoration: BoxDecoration(
                              color:
                                  active ? p.accentSoft : Colors.transparent,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            alignment: Alignment.center,
                            child: AnimatedCustomEmoji(
                              store: widget.store,
                              docId: g.iconDocId,
                              size: 18,
                              animate: true,
                              color: chipColor,
                              fallbackEmoji: g.emoticons.first,
                              fallbackStyle: TextStyle(
                                color: chipColor,
                                fontFamilyFallback:
                                    ExteraTypography.fallbackChain,
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            if (_isSearching) ...<Widget>[
              const SizedBox(width: 4),
              MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _clearSearch,
                  child: Container(
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      color: p.isDark
                          ? Colors.white.withValues(alpha: 0.12)
                          : Colors.black.withValues(alpha: 0.08),
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: SolarIcon('close', size: 12, color: p.textSecondary),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildTimerHintRow(
    BuildContext context, {
    required ExteraPalette p,
    required String? ff,
    required bool hasExpiry,
    required int activeUntil,
  }) {
    return SizedBox(
      height: 22,
      child: Center(
        child: hasExpiry
            ? Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    'Expires ${_formatExpiry(activeUntil)}',
                    style: TextStyle(
                      color: p.textSecondary,
                      fontSize: 11.8,
                      fontFamily: ff,
                    ),
                  ),
                  const SizedBox(width: 6),
                  MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: _clearStatus,
                      child: Text(
                        'Clear',
                        style: TextStyle(
                          color: p.accent,
                          fontSize: 11.8,
                          fontWeight: FontWeight.w600,
                          fontFamily: ff,
                        ),
                      ),
                    ),
                  ),
                ],
              )
            : Text(
                'Right-click or hold an emoji to set a timer',
                style: TextStyle(
                  color: p.textMuted,
                  fontSize: 11.8,
                  fontFamily: ff,
                ),
              ),
      ),
    );
  }

  Widget _buildSearchGrid(
    BuildContext context, {
    required ExteraPalette p,
    required String? ff,
    required EmojiStatusesData statuses,
    required List<EmojiStatusEntryItem> collectibles,
    required List<CustomEmojiSetItem> sets,
    required bool animateEmojis,
  }) {
    final results = _buildLocalAndCloudSearch(statuses, collectibles, sets);
    if (results.isEmpty && widget.store.emojiStatusSearchLoading) {
      return Center(
        child: SizedBox(
          width: 22,
          height: 22,
          child: CircularProgressIndicator(
            strokeWidth: 2.0,
            valueColor: AlwaysStoppedAnimation<Color>(p.accent),
          ),
        ),
      );
    }
    if (results.isEmpty) {
      return Center(
        child: Text(
          'No emoji statuses found',
          style: TextStyle(
            color: p.textMuted,
            fontSize: 12.6,
            fontFamily: ff,
          ),
        ),
      );
    }
    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(10, 4, 10, 10),
      physics: const BouncingScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 8,
        crossAxisSpacing: 3,
        mainAxisSpacing: 3,
      ),
      itemCount: results.length,
      itemBuilder: (_, idx) => _buildEmojiCell(
        results[idx],
        p: p,
        animateEmojis: animateEmojis,
      ),
    );
  }

  Widget _buildBrowseSlivers(
    BuildContext context, {
    required ExteraPalette p,
    required String? ff,
    required List<EmojiStatusEntryItem> recentItems,
    required List<EmojiStatusEntryItem> collectibles,
    required List<CustomEmojiSetItem> sets,
    required bool animateEmojis,
  }) {
    // Total recent cells = 1 (clear/star slot) + recentItems
    final totalRecentSlots = 1 + recentItems.length;
    final hasMoreRecent =
        !_recentExpanded && totalRecentSlots > _recentCollapsedMax;
    final shownRecentCount = hasMoreRecent ? _recentCollapsedMax : totalRecentSlots;

    return CustomScrollView(
      controller: _gridCtrl,
      physics: const BouncingScrollPhysics(),
      slivers: <Widget>[
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(10, 4, 10, 6),
          sliver: SliverGrid(
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 8,
              crossAxisSpacing: 3,
              mainAxisSpacing: 3,
            ),
            delegate: SliverChildBuilderDelegate(
              (_, idx) {
                if (idx == 0) {
                  return _buildResetCell(p: p);
                }
                if (hasMoreRecent && idx == _recentCollapsedMax - 1) {
                  final extra = totalRecentSlots - (_recentCollapsedMax - 1);
                  return _ExpandCountCell(
                    count: extra,
                    palette: p,
                    fontFamily: ff,
                    onTap: () => setState(() => _recentExpanded = true),
                  );
                }
                final item = recentItems[idx - 1];
                return _buildEmojiCell(
                  item,
                  p: p,
                  animateEmojis: animateEmojis,
                );
              },
              childCount: shownRecentCount,
            ),
          ),
        ),
        if (collectibles.isNotEmpty) ...<Widget>[
          SliverToBoxAdapter(
            child: Container(
              key: _keyForSection(_tabCollectibles),
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
              alignment: Alignment.center,
              child: Text(
                'Collectibles',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: p.textSecondary,
                  fontSize: 12.6,
                  fontWeight: FontWeight.w600,
                  fontFamily: ff,
                ),
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
            sliver: SliverGrid(
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 8,
                crossAxisSpacing: 3,
                mainAxisSpacing: 3,
              ),
              delegate: SliverChildBuilderDelegate(
                (_, idx) => _buildEmojiCell(
                  collectibles[idx],
                  p: p,
                  animateEmojis: animateEmojis,
                ),
                childCount: collectibles.length,
              ),
            ),
          ),
        ],
        for (final set in sets) ...<Widget>[
          SliverToBoxAdapter(
            child: _PackSectionHeader(
              key: _keyForSection('set:${set.id}'),
              set: set,
              palette: p,
              fontFamily: ff,
              onToggleInstall: () => widget.store.toggleCustomEmojiSet(
                set.id,
                install: !set.isInstalled,
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
            sliver: _buildPackGridSliver(
              set,
              p: p,
              ff: ff,
              animateEmojis: animateEmojis,
            ),
          ),
        ],
        const SliverToBoxAdapter(child: SizedBox(height: 6)),
      ],
    );
  }

  Widget _buildPackGridSliver(
    CustomEmojiSetItem set, {
    required ExteraPalette p,
    required String? ff,
    required bool animateEmojis,
  }) {
    final expanded = _expandedPackIds.contains(set.id);
    final hasMore = !expanded && set.items.length > _packCollapsedMax;
    final count = hasMore ? _packCollapsedMax : set.items.length;
    return SliverGrid(
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 8,
        crossAxisSpacing: 3,
        mainAxisSpacing: 3,
      ),
      delegate: SliverChildBuilderDelegate(
        (_, idx) {
          if (hasMore && idx == _packCollapsedMax - 1) {
            final extra = set.items.length - (_packCollapsedMax - 1);
            return _ExpandCountCell(
              count: extra,
              palette: p,
              fontFamily: ff,
              onTap: () => setState(() => _expandedPackIds.add(set.id)),
            );
          }
          final it = set.items[idx];
          return _buildEmojiCell(
            EmojiStatusEntryItem(
              docId: it.docId,
              emoji: it.emoji,
              isColored: it.isColored,
            ),
            p: p,
            animateEmojis: animateEmojis,
          );
        },
        childCount: count,
      ),
    );
  }

  Widget _buildResetCell({required ExteraPalette p}) {
    final isClearActive =
        widget.currentDocId == 0 && widget.currentCollectibleId == 0;
    return Tooltip(
      message: 'Remove Status',
      child: _StatusGridTile(
        selected: isClearActive,
        palette: p,
        onTap: _clearStatus,
        child: SolarIcon(
          widget.isChannel ? 'block' : 'premium',
          size: 23,
          color: p.accent,
        ),
      ),
    );
  }

  Widget _buildEmojiCell(
    EmojiStatusEntryItem entry, {
    required ExteraPalette p,
    required bool animateEmojis,
  }) {
    final selected = _isSameAsCurrent(entry);
    final tip = entry.title.isNotEmpty
        ? entry.title
        : (entry.emoji.isNotEmpty ? entry.emoji : null);
    final cell = _StatusGridTile(
      selected: selected,
      palette: p,
      onTap: () => _applyStatus(entry),
      onSecondaryOrLongPress: () => _openDurationOverlay(entry),
      child: AnimatedCustomEmoji(
        store: widget.store,
        docId: entry.docId,
        size: 28,
        animate: animateEmojis,
        color: entry.isColored ? p.accent : null,
        fallbackEmoji: entry.emoji,
      ),
    );
    if (tip == null || tip.isEmpty) {
      return cell;
    }
    return Tooltip(message: tip, child: cell);
  }
}

class _TabStripButton extends StatefulWidget {
  const _TabStripButton({
    required this.selected,
    required this.pillColor,
    required this.tooltip,
    required this.onTap,
    required this.child,
  });

  final bool selected;
  final Color pillColor;
  final String tooltip;
  final VoidCallback onTap;
  final Widget child;

  @override
  State<_TabStripButton> createState() => _TabStripButtonState();
}

class _TabStripButtonState extends State<_TabStripButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: widget.tooltip,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: widget.selected
                  ? widget.pillColor
                  : (_hovered
                      ? widget.pillColor.withValues(alpha: 0.48)
                      : Colors.transparent),
              borderRadius: BorderRadius.circular(10),
            ),
            alignment: Alignment.center,
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

class _StatusGridTile extends StatefulWidget {
  const _StatusGridTile({
    required this.selected,
    required this.palette,
    required this.onTap,
    this.onSecondaryOrLongPress,
    required this.child,
  });

  final bool selected;
  final ExteraPalette palette;
  final VoidCallback onTap;
  final VoidCallback? onSecondaryOrLongPress;
  final Widget child;

  @override
  State<_StatusGridTile> createState() => _StatusGridTileState();
}

class _StatusGridTileState extends State<_StatusGridTile> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final bg = widget.selected
        ? (p.isDark
            ? Colors.white.withValues(alpha: 0.14)
            : p.accent.withValues(alpha: 0.15))
        : (_hovered
            ? (p.isDark
                ? Colors.white.withValues(alpha: 0.08)
                : Colors.black.withValues(alpha: 0.06))
            : Colors.transparent);
    final border = widget.selected
        ? Border.all(color: p.accent.withValues(alpha: 0.65), width: 1.0)
        : null;
    return RepaintBoundary(
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() {
          _hovered = false;
          _pressed = false;
        }),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => setState(() => _pressed = true),
          onTapUp: (_) => setState(() => _pressed = false),
          onTapCancel: () => setState(() => _pressed = false),
          onTap: widget.onTap,
          onSecondaryTap: widget.onSecondaryOrLongPress,
          onLongPress: widget.onSecondaryOrLongPress,
          child: AnimatedScale(
            scale: _pressed ? 0.88 : (_hovered ? 1.06 : 1.0),
            duration: const Duration(milliseconds: 120),
            curve: Curves.easeOutCubic,
            child: Container(
              decoration: BoxDecoration(
                color: bg,
                borderRadius: BorderRadius.circular(9),
                border: border,
              ),
              alignment: Alignment.center,
              child: widget.child,
            ),
          ),
        ),
      ),
    );
  }
}

class _ExpandCountCell extends StatelessWidget {
  const _ExpandCountCell({
    required this.count,
    required this.palette,
    required this.fontFamily,
    required this.onTap,
  });

  final int count;
  final ExteraPalette palette;
  final String? fontFamily;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Center(
          child: Container(
            height: 24,
            padding: const EdgeInsets.symmetric(horizontal: 6),
            decoration: BoxDecoration(
              color: p.isDark
                  ? Colors.white.withValues(alpha: 0.14)
                  : Colors.black.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(999),
            ),
            alignment: Alignment.center,
            child: Text(
              '+$count',
              maxLines: 1,
              style: TextStyle(
                color: p.textPrimary,
                fontSize: 11.2,
                fontWeight: FontWeight.w600,
                fontFamily: fontFamily,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PackSectionHeader extends StatelessWidget {
  const _PackSectionHeader({
    super.key,
    required this.set,
    required this.palette,
    required this.fontFamily,
    required this.onToggleInstall,
  });

  final CustomEmojiSetItem set;
  final ExteraPalette palette;
  final String? fontFamily;
  final VoidCallback onToggleInstall;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final showAction = !set.isInstalled;
    if (!showAction) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
        child: Text(
          set.title,
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: p.textSecondary,
            fontSize: 12.6,
            fontWeight: FontWeight.w600,
            fontFamily: fontFamily,
            fontFamilyFallback: ExteraTypography.fallbackChain,
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 10, 6),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              set.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: p.textSecondary,
                fontSize: 12.6,
                fontWeight: FontWeight.w600,
                fontFamily: fontFamily,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
            ),
          ),
          const SizedBox(width: 8),
          MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onToggleInstall,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 3.5),
                decoration: BoxDecoration(
                  color: set.isInstalled
                      ? (p.isDark
                          ? Colors.white.withValues(alpha: 0.10)
                          : Colors.black.withValues(alpha: 0.06))
                      : p.accent,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  set.isInstalled ? 'Added' : 'Add',
                  style: TextStyle(
                    color: set.isInstalled ? p.textSecondary : Colors.white,
                    fontSize: 11.2,
                    fontWeight: FontWeight.w600,
                    fontFamily: fontFamily,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusDurationOverlay extends StatefulWidget {
  const _StatusDurationOverlay({
    required this.store,
    required this.entry,
    required this.animate,
  });

  final ChatStore store;
  final EmojiStatusEntryItem entry;
  final bool animate;

  @override
  State<_StatusDurationOverlay> createState() => _StatusDurationOverlayState();
}

class _StatusDurationOverlayState extends State<_StatusDurationOverlay> {
  static const List<({int seconds, String label})> _customPresets =
      <({int seconds, String label})>[
    (seconds: 900, label: '15m'),
    (seconds: 1800, label: '30m'),
    (seconds: 14400, label: '4h'),
    (seconds: 43200, label: '12h'),
    (seconds: 86400, label: '1d'),
    (seconds: 259200, label: '3d'),
    (seconds: 604800, label: '1w'),
    (seconds: 2592000, label: '1mo'),
  ];

  bool _customMode = false;
  int _days = 0;
  int _hours = 1;
  int _minutes = 0;

  int get _customSeconds => math.max(
        60,
        _days * 86400 + _hours * 3600 + _minutes * 60,
      );

  String _formatUntilPreview(int durationSeconds) {
    final dt = DateTime.now()
        .add(Duration(seconds: durationSeconds))
        .toLocal();
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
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
    return '${months[dt.month - 1]} ${dt.day}, $hh:$mm';
  }

  void _pickDurationSeconds(int seconds) {
    final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    Navigator.of(context).pop(nowSec + seconds);
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final p = store.palette;
    final cfg = store.config;
    final ff = ExteraTypography.fontFamily(cfg.fontMode);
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
                child: BackdropFilter(
                  filter: ui.ImageFilter.blur(
                    sigmaX: 16,
                    sigmaY: 16,
                    tileMode: TileMode.clamp,
                  ),
                  child: ColoredBox(
                    color: Colors.black.withValues(alpha: p.isDark ? 0.56 : 0.42),
                  ),
                ),
              ),
            ),
            Center(
              child: TweenAnimationBuilder<double>(
                tween: Tween<double>(begin: 0.90, end: 1.0),
                duration: ExteraMotion.duration(
                  context,
                  const Duration(milliseconds: 220),
                ),
                curve: ExteraMotion.curve(context),
                builder: (_, s, child) => Transform.scale(scale: s, child: child),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    GestureDetector(
                      onTap: () => Navigator.of(context).pop(),
                      child: SizedBox(
                        width: 128,
                        height: 128,
                        child: Center(
                          child: AnimatedCustomEmoji(
                            store: store,
                            docId: widget.entry.docId,
                            size: 112,
                            animate: widget.animate,
                            color: widget.entry.isColored ? p.accent : null,
                            fallbackEmoji: widget.entry.emoji,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                    GlassSurface(
                      palette: p,
                      baseColor: p.elevatedBg,
                      surfaceStyle: effectiveStyle,
                      outlineStyle: cfg.glassOutlineStyle,
                      borderRadius: BorderRadius.circular(18),
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: SizedBox(
                        width: _customMode ? 276 : 220,
                        child: AnimatedSwitcher(
                          duration: ExteraMotion.duration(
                            context,
                            const Duration(milliseconds: 170),
                          ),
                          child: _customMode
                              ? _buildCustomPicker(p, ff)
                              : _buildMenuOptions(p, ff),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMenuOptions(ExteraPalette p, String? ff) {
    final opts = <({String label, VoidCallback onTap})>[
      (label: 'Set for 1 hour', onTap: () => _pickDurationSeconds(3600)),
      (label: 'Set for 2 hours', onTap: () => _pickDurationSeconds(7200)),
      (label: 'Set for 8 hours', onTap: () => _pickDurationSeconds(28800)),
      (label: 'Set for 2 days', onTap: () => _pickDurationSeconds(172800)),
      (
        label: 'Other...',
        onTap: () => setState(() => _customMode = true),
      ),
    ];
    return Column(
      key: const ValueKey<String>('menu'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        for (final opt in opts)
          _DurationMenuRow(
            label: opt.label,
            palette: p,
            fontFamily: ff,
            onTap: opt.onTap,
          ),
      ],
    );
  }

  Widget _buildCustomPicker(ExteraPalette p, String? ff) {
    final sec = _customSeconds;
    return Padding(
      key: const ValueKey<String>('custom'),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  onTap: () => setState(() => _customMode = false),
                  child: SolarIcon('back', size: 17, color: p.iconSecondary),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Set Status Until',
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 13.8,
                    fontWeight: FontWeight.w600,
                    fontFamily: ff,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: <Widget>[
              for (final preset in _customPresets)
                MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: GestureDetector(
                    onTap: () => _pickDurationSeconds(preset.seconds),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: p.isDark
                            ? Colors.white.withValues(alpha: 0.08)
                            : Colors.black.withValues(alpha: 0.06),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        preset.label,
                        style: TextStyle(
                          color: p.textPrimary,
                          fontSize: 12.2,
                          fontWeight: FontWeight.w600,
                          fontFamily: ff,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: <Widget>[
              Expanded(
                child: _StepperColumn(
                  label: 'Days',
                  value: _days,
                  min: 0,
                  max: 365,
                  palette: p,
                  fontFamily: ff,
                  onChanged: (v) => setState(() => _days = v),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: _StepperColumn(
                  label: 'Hours',
                  value: _hours,
                  min: 0,
                  max: 23,
                  palette: p,
                  fontFamily: ff,
                  onChanged: (v) => setState(() => _hours = v),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: _StepperColumn(
                  label: 'Min',
                  value: _minutes,
                  min: 0,
                  max: 59,
                  palette: p,
                  fontFamily: ff,
                  onChanged: (v) => setState(() => _minutes = v),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              onTap: () => _pickDurationSeconds(sec),
              child: Container(
                height: 36,
                decoration: BoxDecoration(
                  color: p.accent,
                  borderRadius: BorderRadius.circular(12),
                ),
                alignment: Alignment.center,
                child: Text(
                  'Until ${_formatUntilPreview(sec)}',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 13.0,
                    fontWeight: FontWeight.w600,
                    fontFamily: ff,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DurationMenuRow extends StatefulWidget {
  const _DurationMenuRow({
    required this.label,
    required this.palette,
    required this.fontFamily,
    required this.onTap,
  });

  final String label;
  final ExteraPalette palette;
  final String? fontFamily;
  final VoidCallback onTap;

  @override
  State<_DurationMenuRow> createState() => _DurationMenuRowState();
}

class _DurationMenuRowState extends State<_DurationMenuRow> {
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
          height: 40,
          padding: const EdgeInsets.symmetric(horizontal: 18),
          color: _hovered
              ? (p.isDark
                  ? Colors.white.withValues(alpha: 0.08)
                  : Colors.black.withValues(alpha: 0.05))
              : Colors.transparent,
          alignment: Alignment.centerLeft,
          child: Text(
            widget.label,
            style: TextStyle(
              color: p.textPrimary,
              fontSize: 14.0,
              fontWeight: FontWeight.w500,
              fontFamily: widget.fontFamily,
            ),
          ),
        ),
      ),
    );
  }
}

class _StepperColumn extends StatelessWidget {
  const _StepperColumn({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.palette,
    required this.fontFamily,
    required this.onChanged,
  });

  final String label;
  final int value;
  final int min;
  final int max;
  final ExteraPalette palette;
  final String? fontFamily;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final cardBg = p.isDark
        ? Colors.white.withValues(alpha: 0.07)
        : Colors.black.withValues(alpha: 0.05);
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(
            label,
            style: TextStyle(
              color: p.textMuted,
              fontSize: 10.8,
              fontFamily: fontFamily,
            ),
          ),
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: <Widget>[
              _StepBtn(
                label: '-',
                palette: p,
                onTap: () => onChanged(value > min ? value - 1 : max),
              ),
              Text(
                value.toString().padLeft(2, '0'),
                style: TextStyle(
                  color: p.textPrimary,
                  fontSize: 14.2,
                  fontWeight: FontWeight.w600,
                  fontFamily: fontFamily,
                ),
              ),
              _StepBtn(
                label: '+',
                palette: p,
                onTap: () => onChanged(value < max ? value + 1 : min),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _StepBtn extends StatelessWidget {
  const _StepBtn({
    required this.label,
    required this.palette,
    required this.onTap,
  });

  final String label;
  final ExteraPalette palette;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          width: 22,
          height: 24,
          child: Center(
            child: Text(
              label,
              style: TextStyle(
                color: palette.accent,
                fontSize: 15.0,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
