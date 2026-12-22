import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../kit/extera_kit.dart';
import '../models/chat_models.dart';
import '../services/extera_badges_service.dart';
import '../state/chat_store.dart';
import '../state/extera_config.dart';
import '../theme/extera_motion.dart';
import '../theme/extera_theme.dart';
import '../utils/url_launcher.dart';
import 'animated_media_frame.dart';
import 'apple_emoji_atlas.dart';
import 'extera_m3_controls.dart';
import 'gift_visual_helpers.dart';
import 'glass_surface.dart';
import 'peer_avatar.dart';
import 'profile_modal.dart';
import 'solar_icon.dart';
import 'star_gift_shop_modal.dart';

const Color _kStarGold = Color(0xFFF5B73E);
const Color _kTonBlue = Color(0xFF3390EC);

enum _DetailPanel {
  main,
  upgrade,
  transfer,
  resale,
  offer,
  collections,
  craft,
}

class StarGiftDetailModal {
  const StarGiftDetailModal._();

  static Future<void> show(
    BuildContext context,
    ChatStore store,
    StarGiftItem gift, {
    required int peerId,
    bool isOwner = false,
    String? initialPanel,
  }) {
    return showExteraDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Close Star Gift details',
      barrierColor: Colors.black54,
      builder: (_) => _StarGiftDetailDialog(
        store: store,
        initialGift: gift,
        peerId: peerId,
        isOwner: isOwner,
        initialPanel: initialPanel,
      ),
    );
  }
}

class _StarGiftDetailDialog extends StatefulWidget {
  const _StarGiftDetailDialog({
    required this.store,
    required this.initialGift,
    required this.peerId,
    required this.isOwner,
    this.initialPanel,
  });

  final ChatStore store;
  final StarGiftItem initialGift;
  final int peerId;
  final bool isOwner;
  final String? initialPanel;

  @override
  State<_StarGiftDetailDialog> createState() => _StarGiftDetailDialogState();
}

class _StarGiftDetailDialogState extends State<_StarGiftDetailDialog> {
  final TextEditingController _transferSearchCtrl = TextEditingController();
  final TextEditingController _transferPeerIdCtrl = TextEditingController();
  final TextEditingController _resaleAmountCtrl = TextEditingController();
  final TextEditingController _offerAmountCtrl = TextEditingController();

  _DetailPanel _panel = _DetailPanel.main;
  final GlobalKey _moreBtnKey = GlobalKey();
  OverlayEntry? _overflowEntry;
  bool _keepOriginalDetails = true;
  bool _upgradePayStars = true;
  bool _transferPayStars = true;
  bool _resaleIsTon = false;
  bool _offerIsTon = false;
  int _offerDurationSec = 86400;
  int _selectedTransferPeerId = 0;
  final Set<String> _craftSelectedIds = <String>{};
  bool _busy = false;
  String _errorText = '';
  int _lastActionSeq = 0;

  int get _effectivePeerId =>
      widget.peerId != 0 ? widget.peerId : widget.store.session.selfId;

  @override
  void initState() {
    super.initState();
    _lastActionSeq = widget.store.starGiftActionNotifier.value?['seq'] as int? ?? 0;
    widget.store.starGiftActionNotifier.addListener(_onGiftAction);
    _resaleAmountCtrl.addListener(_onResaleInputChanged);
    if (widget.store.starGiftCatalog.isEmpty) {
      widget.store.loadStarGiftCatalog();
    }
    if (widget.isOwner && _effectivePeerId != 0) {
      widget.store.starGiftCollectionsAction(<String, dynamic>{
        'action': 'load',
        'peerId': _effectivePeerId.toString(),
      });
    }
    if (widget.initialGift.resaleTonOnly ||
        (widget.initialGift.resaleNanoTon > 0 &&
            widget.initialGift.resaleStars <= 0)) {
      _resaleIsTon = true;
      if (widget.initialGift.resaleNanoTon > 0) {
        _resaleAmountCtrl.text = _formatTon(widget.initialGift.resaleNanoTon);
      }
    } else if (widget.initialGift.resaleStars > 0) {
      _resaleAmountCtrl.text = widget.initialGift.resaleStars.toString();
    }
    if (widget.initialPanel == 'upgrade' &&
        widget.isOwner &&
        !widget.initialGift.isUnique &&
        (widget.initialGift.canUpgrade || widget.initialGift.upgradable)) {
      _panel = _DetailPanel.upgrade;
      widget.store.loadStarGiftUpgradePreview(widget.initialGift.id);
    }
  }

  @override
  void dispose() {
    _dismissOverflowMenu();
    _resaleAmountCtrl.removeListener(_onResaleInputChanged);
    widget.store.starGiftActionNotifier.removeListener(_onGiftAction);
    _transferSearchCtrl.dispose();
    _transferPeerIdCtrl.dispose();
    _resaleAmountCtrl.dispose();
    _offerAmountCtrl.dispose();
    super.dispose();
  }

  void _onResaleInputChanged() {
    if (mounted && _panel == _DetailPanel.resale) {
      setState(() {
        if (_errorText.isNotEmpty) {
          _errorText = '';
        }
      });
    }
  }

  void _dismissOverflowMenu() {
    _overflowEntry?.remove();
    _overflowEntry = null;
  }

  void _toggleOverflowMenu(
    BuildContext context,
    ExteraPalette p,
    ExteraConfig config,
    String fontFamily,
    List<({String icon, String label, bool destructive, VoidCallback onTap})>
        items,
  ) {
    if (_overflowEntry != null) {
      _dismissOverflowMenu();
      return;
    }
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null || items.isEmpty) {
      return;
    }
    final box = _moreBtnKey.currentContext?.findRenderObject() as RenderBox?;
    final btnBottomRight = box != null
        ? box.localToGlobal(Offset(box.size.width, box.size.height + 6.0))
        : const Offset(400, 120);

    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (ctx) {
        final screen = MediaQuery.sizeOf(ctx);
        const menuW = 224.0;
        final estH = (items.length * 41.0 + 16.0).clamp(60.0, screen.height - 24.0);
        final left = (btnBottomRight.dx - menuW)
            .clamp(12.0, math.max(12.0, screen.width - menuW - 12.0))
            .toDouble();
        final top = btnBottomRight.dy
            .clamp(12.0, math.max(12.0, screen.height - estH - 12.0))
            .toDouble();

        return Material(
          type: MaterialType.transparency,
          child: Stack(
            children: <Widget>[
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onTap: _dismissOverflowMenu,
                ),
              ),
              Positioned(
                left: left,
                top: top,
                width: menuW,
                child: TweenAnimationBuilder<double>(
                  tween: Tween<double>(begin: 0.0, end: 1.0),
                  duration: ExteraMotion.duration(
                    ctx,
                    const Duration(milliseconds: 140),
                  ),
                  curve: Curves.easeOutCubic,
                  builder: (_, opacity, child) => Opacity(
                    opacity: opacity,
                    child: child,
                  ),
                  child: _buildOverflowGlassMenu(
                    p,
                    config,
                    fontFamily,
                    items,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
    _overflowEntry = entry;
    overlay.insert(entry);
  }

  void _onGiftAction() {
    final res = widget.store.starGiftActionNotifier.value;
    if (!mounted || res == null) {
      return;
    }
    final seq = (res['seq'] as num?)?.toInt() ?? 0;
    if (seq <= _lastActionSeq) {
      return;
    }
    _lastActionSeq = seq;
    final ok = res['ok'] as bool? ?? false;
    final err = res['error'] as String? ?? '';
    final action = res['action'] as String? ?? '';
    final amount = (res['amount'] as num?)?.toInt() ?? 0;
    if (ok &&
        (action == 'upgrade' ||
            action == 'transfer' ||
            action == 'buy_resale' ||
            action == 'craft' ||
            (action == 'update_price' && amount > 0))) {
      GiftCelebrationOverlay.show(context);
    }
    setState(() {
      _busy = false;
      if (ok) {
        _errorText = '';
        if (action == 'craft') {
          _craftSelectedIds.clear();
          widget.store.showToast('Gift crafted');
        } else if (action == 'buy_resale') {
          widget.store.showToast('Gift purchased');
        }
        if (_panel == _DetailPanel.upgrade ||
            _panel == _DetailPanel.transfer ||
            _panel == _DetailPanel.resale ||
            _panel == _DetailPanel.offer ||
            _panel == _DetailPanel.craft) {
          _panel = _DetailPanel.main;
        }
      } else {
        _errorText = err.isNotEmpty ? err : 'Action failed';
      }
    });
  }

  StarGiftItem _resolveCurrentGift() {
    final list = widget.store.starGiftsFor(_effectivePeerId);
    for (final item in list) {
      if (widget.initialGift.savedId.isNotEmpty &&
          item.savedId == widget.initialGift.savedId) {
        return item;
      }
      if (widget.initialGift.uniqueId != 0 &&
          item.uniqueId == widget.initialGift.uniqueId) {
        return item;
      }
      if (widget.initialGift.slug.isNotEmpty &&
          item.slug == widget.initialGift.slug) {
        return item;
      }
    }
    return widget.initialGift;
  }

  static Color _resolveColor(int raw) {
    if ((raw & 0xFF000000) == 0) {
      return Color(0xFF000000 | raw);
    }
    return Color(raw);
  }

  static String _formatCount(int value) => formatGroupedInt(value);

  static String _formatPermille(int permille) {
    if (permille <= 0) {
      return '';
    }
    final pct = permille / 10.0;
    return pct == pct.roundToDouble()
        ? '${pct.toInt()}%'
        : '${pct.toStringAsFixed(1)}%';
  }

  static String _formatTon(int nano) {
    if (nano <= 0) {
      return '0';
    }
    final whole = nano ~/ 1000000000;
    final frac = nano % 1000000000;
    if (frac == 0) {
      return '$whole';
    }
    var fracStr = frac.toString().padLeft(9, '0').substring(0, 4);
    fracStr = fracStr.replaceFirst(RegExp(r'0+$'), '');
    return fracStr.isEmpty ? '$whole' : '$whole.$fracStr';
  }

  static int? _parseTonNano(String raw) {
    final normalized = raw.trim().replaceAll(',', '.');
    final val = double.tryParse(normalized);
    if (val == null || val <= 0 || val.isNaN || val.isInfinite) {
      return null;
    }
    return (val * 1000000000.0).round();
  }

  static String _formatExportCountdown(int exportAtSec) {
    if (exportAtSec <= 0) {
      return '';
    }
    final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final rem = exportAtSec - nowSec;
    if (rem <= 0) {
      return 'Available now';
    }
    final days = rem ~/ 86400;
    final hours = (rem % 86400) ~/ 3600;
    final mins = (rem % 3600) ~/ 60;
    if (days > 0) {
      return hours > 0 ? 'In ${days}d ${hours}h' : 'In ${days}d';
    }
    if (hours > 0) {
      return mins > 0 ? 'In ${hours}h ${mins}m' : 'In ${hours}h';
    }
    return 'In ${math.max(1, mins)}m';
  }

  static String _shortAddress(String address) {
    final trimmed = address.trim();
    if (trimmed.endsWith('.ton') || trimmed.length <= 24) {
      return trimmed;
    }
    return '${trimmed.substring(0, 8)}...${trimmed.substring(trimmed.length - 6)}';
  }

  static String _formatTraitRarity(String label, int permille) {
    if (permille > 0) {
      return _formatPermille(permille);
    }
    return giftRarityLabelText(label, permille);
  }

  static String _formatDate(int unixSec) {
    if (unixSec <= 0) {
      return '';
    }
    final dt = DateTime.fromMillisecondsSinceEpoch(unixSec * 1000).toLocal();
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
    return '${months[(dt.month - 1).clamp(0, 11)]} ${dt.day}, ${dt.year}';
  }

  static String _formatDateTime(int unixSec) {
    if (unixSec <= 0) {
      return '';
    }
    final dt = DateTime.fromMillisecondsSinceEpoch(unixSec * 1000).toLocal();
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
    final m = months[(dt.month - 1).clamp(0, 11)];
    final h24 = dt.hour;
    final amPm = h24 >= 12 ? 'PM' : 'AM';
    final h12 = h24 % 12 == 0 ? 12 : h24 % 12;
    final min = dt.minute.toString().padLeft(2, '0');
    return '${dt.day} $m ${dt.year} at $h12:$min $amPm';
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final store = widget.store;
        final p = store.palette;
        final config = store.config;
        final fontFamily = ExteraTypography.fontFamily(config.fontMode);
        final gift = _resolveCurrentGift();
        final screenH = MediaQuery.of(context).size.height;
        final maxH = math.min(780.0, screenH * 0.92);

        final panelTitle = switch (_panel) {
          _DetailPanel.upgrade => 'Upgrade to Collectible',
          _DetailPanel.transfer => 'Transfer Gift',
          _DetailPanel.resale => 'Resale Listing',
          _DetailPanel.offer => 'Make an Offer',
          _DetailPanel.collections => 'Gift Collections',
          _DetailPanel.craft => 'Craft Unique Gift',
          _DetailPanel.main => '',
        };

        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Center(
              child: Material(
                type: MaterialType.transparency,
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: 440, maxHeight: maxH),
                  child: GlassSurface(
                    palette: p,
                    surfaceStyle: config.glassSurfaceStyle,
                    outlineStyle: GlassOutlineStyle.hidden,
                    baseColor: p.settingsCanvas,
                    borderRadius: BorderRadius.circular(24),
                    child: _panel == _DetailPanel.main
                        ? _buildMainView(
                            context,
                            store,
                            gift,
                            p,
                            config,
                            fontFamily,
                          )
                        : Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: <Widget>[
                              Padding(
                                padding:
                                    const EdgeInsets.fromLTRB(14, 14, 14, 10),
                                child: Row(
                                  children: <Widget>[
                                    _CircleFloatingBtn(
                                      icon: 'back',
                                      tooltip: 'Back',
                                      bg: p.settingsCard,
                                      fg: p.textPrimary,
                                      onTap: () {
                                        _dismissOverflowMenu();
                                        setState(() {
                                          _panel = _DetailPanel.main;
                                          _errorText = '';
                                        });
                                      },
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Text(
                                        panelTitle,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: p.textPrimary,
                                          fontSize: 17.0,
                                          fontWeight: FontWeight.w600,
                                          fontFamily: fontFamily,
                                          fontFamilyFallback:
                                              ExteraTypography.fallbackChain,
                                        ),
                                      ),
                                    ),
                                    _CircleFloatingBtn(
                                      icon: 'close',
                                      tooltip: 'Close',
                                      bg: p.settingsCard,
                                      fg: p.textPrimary,
                                      onTap: () {
                                        _dismissOverflowMenu();
                                        Navigator.of(context).pop();
                                      },
                                    ),
                                  ],
                                ),
                              ),
                              Flexible(
                                child: switch (_panel) {
                                  _DetailPanel.upgrade => _buildUpgradeView(
                                      store,
                                      gift,
                                      p,
                                      config,
                                      fontFamily,
                                    ),
                                  _DetailPanel.transfer => _buildTransferView(
                                      store,
                                      gift,
                                      p,
                                      config,
                                      fontFamily,
                                    ),
                                  _DetailPanel.resale => _buildResaleView(
                                      store,
                                      gift,
                                      p,
                                      config,
                                      fontFamily,
                                    ),
                                  _DetailPanel.offer => _buildOfferView(
                                      store,
                                      gift,
                                      p,
                                      config,
                                      fontFamily,
                                    ),
                                  _DetailPanel.collections =>
                                    _buildCollectionsView(
                                      store,
                                      gift,
                                      p,
                                      config,
                                      fontFamily,
                                    ),
                                  _DetailPanel.craft => _buildCraftView(
                                      store,
                                      gift,
                                      p,
                                      config,
                                      fontFamily,
                                    ),
                                  _DetailPanel.main => const SizedBox.shrink(),
                                },
                              ),
                            ],
                          ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildHeroHeader(
    BuildContext context,
    ChatStore store,
    StarGiftItem gift,
    ExteraPalette p,
    ExteraConfig config,
    String fontFamily, {
    required bool canManage,
    required bool canOffer,
    required bool canUpgrade,
    required List<({String icon, String label, bool destructive, VoidCallback onTap})> overflowItems,
  }) {
    final animateGift =
        store.coreSettings.isAnimationEnabled(PowerSavingBits.stickersPanel);
    final hasBackdrop = gift.isUnique &&
        (gift.backdropCenterColor != 0 ||
            gift.backdropEdgeColor != 0 ||
            gift.backdropCenter != 0 ||
            gift.backdropEdge != 0);
    final centerColor = hasBackdrop
        ? _resolveColor(gift.backdropCenterColor != 0
            ? gift.backdropCenterColor
            : (gift.backdropCenter != 0
                ? gift.backdropCenter
                : gift.backdropEdge))
        : (p.isDark
            ? Color.lerp(p.settingsCard, Colors.white, 0.08)!
            : Color.lerp(p.settingsCard, p.accent, 0.14)!);
    final edgeColor = hasBackdrop
        ? _resolveColor(gift.backdropEdgeColor != 0
            ? gift.backdropEdgeColor
            : (gift.backdropEdge != 0
                ? gift.backdropEdge
                : gift.backdropCenter))
        : (p.isDark
            ? Color.lerp(p.settingsCard, Colors.black, 0.25)!
            : Color.lerp(p.settingsCard, p.accent, 0.24)!);

    final numVal = gift.num > 0 ? gift.num : gift.number;
    final fgColor = hasBackdrop || p.isDark ? Colors.white : p.textPrimary;
    final subColor = fgColor.withValues(alpha: 0.80);
    final patternColor = gift.backdropPattern != 0
        ? _resolveColor(gift.backdropPattern)
        : fgColor;
    final pillBackdrop = (Color.lerp(edgeColor, Colors.black, 0.22) ?? edgeColor)
        .withValues(alpha: hasBackdrop ? 0.60 : 0.22);

    void shareGift() {
      if (gift.slug.isNotEmpty) {
        final url = 'https://t.me/nft/${gift.slug}';
        Clipboard.setData(ClipboardData(text: url));
        store.showToast('Link copied: t.me/nft/${gift.slug}');
      } else {
        final copyTitle = numVal > 0 ? '${gift.title} #$numVal' : gift.title;
        Clipboard.setData(ClipboardData(text: copyTitle));
        store.showToast('Gift name copied');
      }
    }

    final isTonNft = gift.ownerAddress.isNotEmpty;
    final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final canTransfer = !isTonNft &&
        (gift.canTransferAt == 0 || gift.canTransferAt <= nowSec);

    final heroActions =
        <({String icon, String label, bool locked, VoidCallback onTap})>[];
    if (canManage && gift.isUnique) {
      heroActions.add((
        icon: 'forward',
        label: 'Transfer',
        locked: !canTransfer,
        onTap: () {
          _dismissOverflowMenu();
          if (!canTransfer) {
            store.showToast(
              isTonNft
                  ? 'TON Blockchain gifts must be transferred via TON'
                  : 'Transfer available ${_formatExportCountdown(gift.canTransferAt).toLowerCase()}',
            );
            return;
          }
          setState(() {
            _errorText = '';
            _panel = _DetailPanel.transfer;
          });
        },
      ));
      if (!isTonNft) {
        heroActions.add((
          icon: 'filter_money',
          label: (gift.resaleStars > 0 || gift.resaleNanoTon > 0)
              ? 'Manage Sale'
              : 'Sell',
          locked: false,
          onTap: () => _openResalePanel(gift),
        ));
      }
      heroActions.add((
        icon: 'emoji_custom',
        label: gift.worn ? 'Take Off' : 'Wear',
        locked: false,
        onTap: () {
          _dismissOverflowMenu();
          if (gift.uniqueId != 0) {
            store.wearStarGift(gift.worn ? 0 : gift.uniqueId, 'status');
            store.showToast(
              gift.worn ? 'Emoji status cleared' : 'Applied as emoji status',
            );
          } else {
            store.showToast('Collectible status unavailable');
          }
        },
      ));
      heroActions.add((
        icon: 'share',
        label: 'Share',
        locked: false,
        onTap: shareGift,
      ));
    } else if (canManage) {
      if (canUpgrade) {
        heroActions.add((
          icon: 'settings_premium',
          label: 'Upgrade',
          locked: false,
          onTap: () {
            _dismissOverflowMenu();
            store.loadStarGiftUpgradePreview(gift.id);
            setState(() {
              _errorText = '';
              _panel = _DetailPanel.upgrade;
            });
          },
        ));
      }
      if (!gift.hidden) {
        heroActions.add((
          icon: gift.pinned ? 'unpin' : 'pin',
          label: gift.pinned ? 'Unpin' : 'Pin',
          locked: false,
          onTap: () {
            _dismissOverflowMenu();
            store.manageStarGift(
              _effectivePeerId,
              gift.savedId,
              gift.pinned ? 'unpin' : 'pin',
            );
            store.showToast(gift.pinned ? 'Gift unpinned' : 'Gift pinned');
            Navigator.of(context).pop();
          },
        ));
      }
      heroActions.add((
        icon: 'share',
        label: 'Share',
        locked: false,
        onTap: shareGift,
      ));
    } else {
      if (canOffer) {
        heroActions.add((
          icon: 'filter_trade',
          label: 'Offer',
          locked: false,
          onTap: () {
            _dismissOverflowMenu();
            setState(() {
              _errorText = '';
              _panel = _DetailPanel.offer;
            });
          },
        ));
      }
      if (gift.slug.isNotEmpty) {
        heroActions.add((
          icon: 'external',
          label: 'Open',
          locked: false,
          onTap: () =>
              unawaited(openExternalUrl('https://t.me/nft/${gift.slug}')),
        ));
      }
      heroActions.add((
        icon: 'share',
        label: 'Share',
        locked: false,
        onTap: shareGift,
      ));
    }

    final subtitleBadgeText = gift.modelName.isNotEmpty
        ? gift.modelName
        : (gift.availabilityTotal > 0
            ? 'Issued ${_formatCount(gift.availabilityIssued > 0 ? gift.availabilityIssued : gift.availabilityTotal - gift.limitedLeft)} of ${_formatCount(gift.availabilityTotal)}'
            : (gift.isUnique ? 'Collectible' : 'Star Gift'));

    return Container(
      decoration: BoxDecoration(
        gradient: RadialGradient(
          center: const Alignment(0, -0.25),
          radius: 1.15,
          colors: <Color>[centerColor, edgeColor],
        ),
      ),
      child: Stack(
        children: <Widget>[
          Positioned.fill(
            child: TelegramGiftPatternOverlay(
              store: store,
              patternDocId: gift.patternDocId,
              patternColor: patternColor,
              small: false,
              opacityScale: gift.patternDocId != 0 ? 1.0 : 0.45,
              showFallbackWhenEmpty: gift.isUnique,
            ),
          ),
          if (gift.isUnique && animateGift)
            const Positioned.fill(
              child: GiftSheenOverlay(
                enabled: true,
                opacity: 0.14,
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
            child: Column(
              children: <Widget>[
                const SizedBox(height: 10),
                SizedBox(
                  width: 114,
                  height: 114,
                  child: _GiftArtPreview(
                    store: store,
                    streamKey:
                        'gift_detail_hero:${gift.savedId.isNotEmpty ? gift.savedId : gift.slug}:${gift.docId}',
                    docId: gift.docId,
                    size: 114,
                    animate: animateGift,
                    fallbackColor: hasBackdrop ? Colors.white : _kStarGold,
                  ),
                ),
                const SizedBox(height: 8),
                Text.rich(
                  TextSpan(
                    children: <InlineSpan>[
                      TextSpan(text: gift.title),
                      if (numVal > 0)
                        TextSpan(
                          text: '  #$numVal',
                          style: TextStyle(
                            color: fgColor.withValues(alpha: 0.72),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                    ],
                  ),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: fgColor,
                    fontSize: 20.5,
                    fontWeight: FontWeight.w700,
                    fontFamily: fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 6,
                  runSpacing: 4,
                  children: <Widget>[
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 3.5,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.24),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        gift.isUnique && gift.ownerName.isNotEmpty && gift.modelName.isEmpty
                            ? 'Released by ${gift.ownerName}'
                            : subtitleBadgeText,
                        style: TextStyle(
                          color: subColor,
                          fontSize: 11.6,
                          fontWeight: FontWeight.w600,
                          fontFamily: fontFamily,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
                      ),
                    ),
                    if (gift.resaleStars > 0 || gift.resaleNanoTon > 0)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 3.5,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFF1F9D55).withValues(alpha: 0.85),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          [
                            'On Sale',
                            if (gift.resaleStars > 0)
                              '${_formatCount(gift.resaleStars)} Stars',
                            if (gift.resaleNanoTon > 0)
                              '${_formatTon(gift.resaleNanoTon)} TON',
                          ].join(' · '),
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 11.4,
                            fontWeight: FontWeight.w600,
                            fontFamily: fontFamily,
                          ),
                        ),
                      ),
                  ],
                ),
                if (heroActions.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 12),
                  Row(
                    children: <Widget>[
                      for (var i = 0; i < heroActions.length; i++) ...<Widget>[
                        if (i > 0) const SizedBox(width: 8),
                        Expanded(
                          child: _HeroGlassPillButton(
                            icon: heroActions[i].icon,
                            label: heroActions[i].label,
                            locked: heroActions[i].locked,
                            fgColor: fgColor,
                            bgColor: pillBackdrop,
                            fontFamily: fontFamily,
                            onTap: heroActions[i].onTap,
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ],
            ),
          ),
          Positioned(
            top: 12,
            right: 14,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                if (overflowItems.isNotEmpty) ...<Widget>[
                  _CircleFloatingBtn(
                    key: _moreBtnKey,
                    icon: 'more',
                    tooltip: 'More actions',
                    bg: Colors.black.withValues(alpha: 0.26),
                    fg: Colors.white,
                    onTap: () => _toggleOverflowMenu(
                      context,
                      p,
                      config,
                      fontFamily,
                      overflowItems,
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
                _CircleFloatingBtn(
                  icon: 'close',
                  tooltip: 'Close',
                  bg: Colors.black.withValues(alpha: 0.26),
                  fg: Colors.white,
                  onTap: () {
                    _dismissOverflowMenu();
                    Navigator.of(context).pop();
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _resolvePeerTitle(
    ChatStore store,
    int peerId, {
    String explicitName = '',
  }) {
    final explicit = explicitName.trim();
    if (explicit.isNotEmpty) {
      return explicit;
    }
    if (peerId == 0) {
      return '';
    }
    final info = store.profileFor(peerId) ??
        (store.peerInfo?.peerId == peerId ? store.peerInfo : null);
    if (info != null && info.title.trim().isNotEmpty) {
      return info.title.trim();
    }
    for (final d in store.dialogs) {
      if (d.peerId == peerId && d.title.trim().isNotEmpty) {
        return d.title.trim();
      }
    }
    if (peerId == store.session.selfId &&
        store.session.selfName.trim().isNotEmpty) {
      return store.session.selfName.trim();
    }
    return '';
  }

  Widget _buildMainView(
    BuildContext context,
    ChatStore store,
    StarGiftItem gift,
    ExteraPalette p,
    ExteraConfig config,
    String fontFamily,
  ) {
    final sender = gift.anonymous
        ? 'Anonymous'
        : _resolvePeerTitle(
            store,
            gift.fromPeerId,
            explicitName: gift.fromName,
          );
    final dateText = _formatDate(gift.date);
    final pid = _effectivePeerId;
    final canManage = widget.isOwner && gift.savedId.isNotEmpty;
    final canOffer = !widget.isOwner &&
        gift.slug.isNotEmpty &&
        (gift.ownerPeerId != 0 || pid != 0);
    final canUpgrade =
        canManage && !gift.isUnique && (gift.canUpgrade || gift.upgradable);
    final collections = store.starGiftCollectionsFor(pid);
    final giftCollectionTitles = collections
        .where((c) => gift.collectionIds.contains(c.collectionId))
        .map((c) => c.title)
        .toList(growable: false);
    final issuedCount = gift.availabilityIssued > 0
        ? gift.availabilityIssued
        : (gift.availabilityTotal > 0
            ? gift.availabilityTotal - gift.limitedLeft
            : 0);

    final modelRarity = _formatTraitRarity(
      gift.modelRarityLabel,
      gift.modelRarity,
    );
    final backdropRarity = _formatTraitRarity(
      gift.backdropRarityLabel,
      gift.backdropRarity,
    );
    final patternRarity = _formatTraitRarity(
      gift.patternRarityLabel,
      gift.patternRarity,
    );
    final isTonNft = gift.ownerAddress.isNotEmpty;
    final hasTonNotice = isTonNft || gift.giftAddress.isNotEmpty;
    final tonViewerId =
        gift.giftAddress.isNotEmpty ? gift.giftAddress : gift.giftAddress.isEmpty && isTonNft ? gift.ownerAddress : '';
    final tgPeerId =
        gift.ownerPeerId != 0 ? gift.ownerPeerId : (widget.isOwner ? pid : 0);
    final resolvedTgOwner = _resolvePeerTitle(
      store,
      tgPeerId,
      explicitName: gift.ownerName,
    );
    final tgOwnerName = resolvedTgOwner.isNotEmpty
        ? resolvedTgOwner
        : (tgPeerId != 0
            ? 'Peer ${ExteraBadgesService.peerIdToBareId(tgPeerId)}'
            : '');
    final resolvedOwner = _resolvePeerTitle(
      store,
      gift.ownerPeerId,
      explicitName: gift.ownerName,
    );
    final ownerLabel = isTonNft
        ? _shortAddress(gift.ownerAddress)
        : (resolvedOwner.isNotEmpty
            ? resolvedOwner
            : (gift.ownerPeerId != 0
                ? 'Peer ${ExteraBadgesService.peerIdToBareId(gift.ownerPeerId)}'
                : ''));
    final valueText = gift.valueAmount > 0
        ? '~${formatGiftCurrencyValue(gift.valueAmount, gift.valueCurrency)}'
        : (gift.stars > 0 ? '${_formatCount(gift.stars)} Stars' : '');
    final valueSubParts = <String>[
      if (gift.valueFloorAmount > 0)
        'Floor ${formatGiftCurrencyValue(gift.valueFloorAmount, gift.valueCurrency)}',
      if (gift.valueAverageAmount > 0)
        'Avg ${formatGiftCurrencyValue(gift.valueAverageAmount, gift.valueCurrency)}',
    ];
    final exportCountdown = _formatExportCountdown(gift.canExportAt);

    final overflowItems =
        <({String icon, String label, bool destructive, VoidCallback onTap})>[];
    if (canManage && gift.isUnique && gift.uniqueId != 0) {
      overflowItems.add((
        icon: 'palette',
        label: 'Apply Profile Color',
        destructive: false,
        onTap: () {
          store.wearStarGift(gift.uniqueId, 'profile_color');
          store.showToast('Applied as profile color');
        },
      ));
      overflowItems.add((
        icon: 'check_circle',
        label: 'Apply Status & Color',
        destructive: false,
        onTap: () {
          store.wearStarGift(gift.uniqueId, 'both');
          store.showToast('Applied status & color');
        },
      ));
    }
    if (canManage && !gift.hidden) {
      overflowItems.add((
        icon: gift.pinned ? 'unpin' : 'pin',
        label: gift.pinned ? 'Unpin from Profile' : 'Pin to Profile',
        destructive: false,
        onTap: () {
          store.manageStarGift(
            pid,
            gift.savedId,
            gift.pinned ? 'unpin' : 'pin',
          );
          store.showToast(gift.pinned ? 'Gift unpinned' : 'Gift pinned');
          Navigator.of(context).pop();
        },
      ));
    }
    if (canManage) {
      final showOnProfile = gift.hidden || gift.canSave || !gift.saved;
      overflowItems.add((
        icon: showOnProfile ? 'eye' : 'eye_off',
        label: showOnProfile ? 'Show on Profile' : 'Hide from Profile',
        destructive: false,
        onTap: () {
          store.manageStarGift(
            pid,
            gift.savedId,
            showOnProfile ? 'save' : 'unsave',
          );
          store.showToast(
            showOnProfile
                ? 'Gift displayed on profile'
                : 'Gift hidden from profile',
          );
          Navigator.of(context).pop();
        },
      ));
      if (collections.isNotEmpty || gift.collectionIds.isNotEmpty) {
        overflowItems.add((
          icon: 'folder',
          label: 'Collections',
          destructive: false,
          onTap: () => setState(() {
            _errorText = '';
            _panel = _DetailPanel.collections;
          }),
        ));
      }
    }
    if (canManage && gift.isUnique && !isTonNft) {
      overflowItems.add((
        icon: 'filter_money',
        label: (gift.resaleStars > 0 || gift.resaleNanoTon > 0)
            ? 'Manage Sale'
            : 'Sell',
        destructive: false,
        onTap: () => _openResalePanel(gift),
      ));
      if (!gift.burned) {
        overflowItems.add((
          icon: 'settings_gift',
          label: 'Craft',
          destructive: false,
          onTap: () => _openCraftPanel(gift),
        ));
      }
    }
    if (gift.slug.isNotEmpty) {
      overflowItems.add((
        icon: 'copy',
        label: 'Copy Link',
        destructive: false,
        onTap: () {
          Clipboard.setData(
            ClipboardData(text: 'https://t.me/nft/${gift.slug}'),
          );
          store.showToast('Link copied');
        },
      ));
      overflowItems.add((
        icon: 'share',
        label: 'Share',
        destructive: false,
        onTap: () => _showShareGiftDialog(
          context,
          store,
          p,
          config,
          fontFamily,
          gift,
        ),
      ));
      overflowItems.add((
        icon: 'external',
        label: 'Open in Fragment',
        destructive: false,
        onTap: () => unawaited(
          openExternalUrl('https://fragment.com/gift/${gift.slug}'),
        ),
      ));
    }
    if (gift.giftAddress.isNotEmpty) {
      overflowItems.add((
        icon: 'external',
        label: 'TON Explorer',
        destructive: false,
        onTap: () => unawaited(
          openExternalUrl('https://tonviewer.com/${gift.giftAddress}'),
        ),
      ));
    }
    final effConvertStars =
        gift.convertStars > 0 ? gift.convertStars : gift.stars;
    if (canManage &&
        !gift.isUnique &&
        !gift.converted &&
        !gift.refunded &&
        (gift.canConvert || gift.convertStars > 0)) {
      overflowItems.add((
        icon: 'star',
        label: effConvertStars > 0
            ? 'Convert to ${_formatCount(effConvertStars)} Stars'
            : 'Convert to Stars',
        destructive: true,
        onTap: () => _showConvertGiftConfirmDialog(
          context,
          store,
          p,
          config,
          fontFamily,
          gift,
          pid,
          effConvertStars,
        ),
      ));
    }

    if (!gift.isUnique) {
      return _buildRegularMainView(
        context,
        store,
        gift,
        p,
        config,
        fontFamily,
        pid: pid,
        sender: sender,
        canManage: canManage,
        canUpgrade: canUpgrade,
        overflowItems: overflowItems,
      );
    }

    final tableRows = <Widget>[
      if (isTonNft) ...<Widget>[
        _TraitRow(
          palette: p,
          fontFamily: fontFamily,
          label: 'Owner',
          value: ownerLabel,
          valueAccent: false,
          onTap: () {
            Clipboard.setData(ClipboardData(text: gift.ownerAddress));
            store.showToast('Owner address copied');
          },
        ),
        if (tgOwnerName.isNotEmpty)
          _TraitRow(
            palette: p,
            fontFamily: fontFamily,
            label: 'Telegram',
            value: tgOwnerName,
            ownerPeerId: tgPeerId,
            valueAccent: true,
            store: store,
            onTap: tgPeerId != 0
                ? () {
                    Navigator.of(context).pop();
                    showPeerProfileModal(context, store, peerId: tgPeerId);
                  }
                : null,
          ),
      ] else if (ownerLabel.isNotEmpty)
        _TraitRow(
          palette: p,
          fontFamily: fontFamily,
          label: 'Owner',
          value: ownerLabel,
          ownerPeerId: gift.ownerPeerId,
          valueAccent: gift.ownerPeerId != 0,
          store: store,
          onTap: gift.ownerPeerId != 0
              ? () {
                  final targetId = gift.ownerPeerId;
                  Navigator.of(context).pop();
                  showPeerProfileModal(context, store, peerId: targetId);
                }
              : null,
        ),
      if (sender.isNotEmpty && (!gift.isUnique || ownerLabel.isEmpty))
        _TraitRow(
          palette: p,
          fontFamily: fontFamily,
          label: 'From',
          value: sender,
          ownerPeerId: !gift.anonymous ? gift.fromPeerId : 0,
          valueAccent: !gift.anonymous && gift.fromPeerId != 0,
          store: store,
          onTap: !gift.anonymous && gift.fromPeerId != 0
              ? () {
                  final targetId = gift.fromPeerId;
                  Navigator.of(context).pop();
                  showPeerProfileModal(context, store, peerId: targetId);
                }
              : null,
        ),
      if (gift.modelName.isNotEmpty)
        _TraitRow(
          palette: p,
          fontFamily: fontFamily,
          label: 'Model',
          value: gift.modelName,
          valueAccent: false,
          rarityText: modelRarity,
          rarityColor: _kTonBlue,
        ),
      if (gift.patternName.isNotEmpty)
        _TraitRow(
          palette: p,
          fontFamily: fontFamily,
          label: 'Symbol',
          value: gift.patternName,
          valueAccent: false,
          rarityText: patternRarity,
          rarityColor: _kTonBlue,
        ),
      if (gift.backdropName.isNotEmpty)
        _TraitRow(
          palette: p,
          fontFamily: fontFamily,
          label: 'Backdrop',
          value: gift.backdropName,
          valueAccent: false,
          rarityText: backdropRarity,
          rarityColor: _kTonBlue,
        ),
      if (gift.availabilityTotal > 0)
        _TraitRow(
          palette: p,
          fontFamily: fontFamily,
          label: 'Quantity',
          value:
              '${_formatCount(issuedCount)}/${_formatCount(gift.availabilityTotal)} issued',
        ),
      if (valueText.isNotEmpty)
        _TraitRow(
          palette: p,
          fontFamily: fontFamily,
          label: 'Value',
          value: valueText,
          subtitle: valueSubParts.join(' · '),
          actionPillLabel:
              (gift.valueAmount > 0 || gift.slug.isNotEmpty)
                  ? 'learn more'
                  : '',
          onActionPillTap: (gift.valueAmount > 0 || gift.slug.isNotEmpty)
              ? () => _showValueInfoDialog(
                    context,
                    p,
                    config,
                    fontFamily,
                    gift,
                  )
              : null,
        ),
      if (giftCollectionTitles.isNotEmpty || (canManage && collections.isNotEmpty))
        _TraitRow(
          palette: p,
          fontFamily: fontFamily,
          label: 'Collection',
          value: giftCollectionTitles.isNotEmpty
              ? giftCollectionTitles.join(', ')
              : 'None',
          valueAccent: canManage,
          onTap: canManage
              ? () => setState(() {
                    _errorText = '';
                    _panel = _DetailPanel.collections;
                  })
              : null,
        ),
      if (exportCountdown.isNotEmpty)
        _TraitRow(
          palette: p,
          fontFamily: fontFamily,
          label: 'Export',
          value: exportCountdown,
        ),
      if (dateText.isNotEmpty)
        _TraitRow(
          palette: p,
          fontFamily: fontFamily,
          label: 'Date',
          value: dateText,
        ),
      if (gift.message.trim().isNotEmpty)
        _TraitRow(
          palette: p,
          fontFamily: fontFamily,
          label: 'Original details',
          value: gift.message.trim(),
          maxLines: 4,
        ),
    ];

    final isVisibleOnProfile = gift.saved && !gift.hidden;
    final isForSaleViewer =
        !widget.isOwner && (gift.resaleStars > 0 || gift.resaleNanoTon > 0);
    final String footerLabel;
    final String? footerIcon;
    final VoidCallback footerAction;
    if (canUpgrade) {
      footerLabel = gift.upgradeStars > 0
          ? 'Upgrade (${_formatCount(gift.upgradeStars)} Stars)'
          : 'Upgrade to Unique';
      footerIcon = 'settings_premium';
      footerAction = () {
        store.loadStarGiftUpgradePreview(gift.id);
        setState(() {
          _errorText = '';
          _panel = _DetailPanel.upgrade;
        });
      };
    } else if (isForSaleViewer) {
      final priceStr = gift.resaleStars > 0 && !gift.resaleTonOnly
          ? '${_formatCount(gift.resaleStars)} Stars'
          : '${_formatTon(gift.resaleNanoTon)} TON';
      footerLabel = 'Buy for $priceStr';
      footerIcon = gift.resaleStars > 0 && !gift.resaleTonOnly ? 'star' : null;
      footerAction = () {
        if (gift.slug.isEmpty) {
          store.showToast('Listing unavailable');
          return;
        }
        _showBuyResaleConfirmDialog(context, store, p, config, fontFamily, gift);
      };
    } else if (canOffer) {
      footerLabel = 'Make an Offer';
      footerIcon = 'filter_trade';
      footerAction = () => setState(() {
            _errorText = '';
            _panel = _DetailPanel.offer;
          });
    } else {
      footerLabel = 'OK';
      footerIcon = null;
      footerAction = () => Navigator.of(context).pop();
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Flexible(
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                _buildHeroHeader(
                  context,
                  store,
                  gift,
                  p,
                  config,
                  fontFamily,
                  canManage: canManage,
                  canOffer: canOffer,
                  canUpgrade: canUpgrade,
                  overflowItems: overflowItems,
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      if (hasTonNotice && tonViewerId.isNotEmpty) ...<Widget>[
                        Center(
                          child: MouseRegion(
                            cursor: SystemMouseCursors.click,
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () => unawaited(
                                openExternalUrl(
                                  'https://tonviewer.com/$tonViewerId',
                                ),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: Text.rich(
                                  TextSpan(
                                    style: TextStyle(
                                      fontSize: 12.4,
                                      fontFamily: fontFamily,
                                      fontFamilyFallback:
                                          ExteraTypography.fallbackChain,
                                    ),
                                    children: <InlineSpan>[
                                      TextSpan(
                                        text:
                                            'This gift is on the TON Blockchain. ',
                                        style: TextStyle(
                                          color: p.textSecondary,
                                        ),
                                      ),
                                      TextSpan(
                                        text: 'View >',
                                        style: TextStyle(
                                          color: p.accent,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                    ],
                                  ),
                                  textAlign: TextAlign.center,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                      if (tableRows.isNotEmpty)
                        Container(
                          decoration: BoxDecoration(
                            color: p.settingsCard,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: p.divider.withValues(alpha: 0.72),
                              width: 1.0,
                            ),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: Column(
                            children: <Widget>[
                              for (var i = 0; i < tableRows.length; i++) ...<Widget>[
                                if (i > 0)
                                  Container(
                                    height: 1.0,
                                    color: p.divider.withValues(alpha: 0.65),
                                  ),
                                tableRows[i],
                              ],
                            ],
                          ),
                        ),
                      if (_errorText.isNotEmpty) ...<Widget>[
                        const SizedBox(height: 10),
                        _ErrorBanner(
                          palette: p,
                          fontFamily: fontFamily,
                          text: _errorText,
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        Container(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
          decoration: BoxDecoration(
            color: p.settingsCanvas,
            border: Border(
              top: BorderSide(
                color: p.divider.withValues(alpha: 0.45),
                width: 0.8,
              ),
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (canManage) ...<Widget>[
                Center(
                  child: MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        store.manageStarGift(
                          pid,
                          gift.savedId,
                          isVisibleOnProfile ? 'unsave' : 'save',
                        );
                        store.showToast(
                          isVisibleOnProfile
                              ? 'Gift hidden from profile'
                              : 'Gift displayed on profile',
                        );
                        Navigator.of(context).pop();
                      },
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Text.rich(
                          TextSpan(
                            style: TextStyle(
                              fontSize: 12.4,
                              fontFamily: fontFamily,
                              fontFamilyFallback:
                                  ExteraTypography.fallbackChain,
                            ),
                            children: <InlineSpan>[
                              TextSpan(
                                text: isVisibleOnProfile
                                    ? 'This gift is visible. '
                                    : 'This gift is hidden. ',
                                style: TextStyle(color: p.textSecondary),
                              ),
                              TextSpan(
                                text: isVisibleOnProfile
                                    ? 'Hide from profile >'
                                    : 'Show on profile >',
                                style: TextStyle(
                                  color: p.accent,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
              ExteraPrimaryButton(
                palette: p,
                fontFamily: fontFamily,
                radius: 24,
                height: 44,
                icon: footerIcon,
                label: footerLabel,
                onTap: footerAction,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildOverflowGlassMenu(
    ExteraPalette p,
    ExteraConfig config,
    String fontFamily,
    List<({String icon, String label, bool destructive, VoidCallback onTap})>
        overflowItems,
  ) {
    return Container(
      width: 218,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.30),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: GlassSurface(
        palette: p,
        surfaceStyle: config.glassSurfaceStyle,
        outlineStyle: config.glassOutlineStyle,
        baseColor: p.settingsCard,
        borderRadius: BorderRadius.circular(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            for (var i = 0; i < overflowItems.length; i++) ...<Widget>[
              if (i > 0)
                Container(
                  height: 0.6,
                  color: p.divider.withValues(alpha: 0.38),
                ),
              MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    _dismissOverflowMenu();
                    overflowItems[i].onTap();
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10.5,
                    ),
                    child: Row(
                      children: <Widget>[
                        SolarIcon(
                          overflowItems[i].icon,
                          size: 16,
                          color: overflowItems[i].destructive
                              ? p.danger
                              : p.iconPrimary,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            overflowItems[i].label,
                            style: TextStyle(
                              color: overflowItems[i].destructive
                                  ? p.danger
                                  : p.textPrimary,
                              fontSize: 13.0,
                              fontWeight: FontWeight.w500,
                              fontFamily: fontFamily,
                              fontFamilyFallback: ExteraTypography.fallbackChain,
                            ),
                          ),
                        ),
                      ],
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

  Widget _buildRegularMainView(
    BuildContext context,
    ChatStore store,
    StarGiftItem gift,
    ExteraPalette p,
    ExteraConfig config,
    String fontFamily, {
    required int pid,
    required String sender,
    required bool canManage,
    required bool canUpgrade,
    required List<({String icon, String label, bool destructive, VoidCallback onTap})>
        overflowItems,
  }) {
    final animateGift =
        store.coreSettings.isAnimationEnabled(PowerSavingBits.stickersPanel);
    final isVisibleOnProfile = gift.saved && !gift.hidden;
    final dateText = _formatDateTime(gift.date);
    final hasSenderPeer = !gift.anonymous && gift.fromPeerId != 0;
    final resolvedSender = sender.isNotEmpty
        ? sender
        : (hasSenderPeer ? _resolvePeerTitle(store, gift.fromPeerId) : '');
    final senderLabel = gift.anonymous
        ? 'Anonymous'
        : (resolvedSender.isNotEmpty
            ? resolvedSender
            : (hasSenderPeer
                ? 'Peer ${ExteraBadgesService.peerIdToBareId(gift.fromPeerId)}'
                : ''));
    final canSellForStars = widget.isOwner &&
        gift.convertStars > 0 &&
        !gift.isUnique &&
        !gift.converted &&
        !gift.refunded &&
        gift.savedId.isNotEmpty;

    final rows = <Widget>[
      if (senderLabel.isNotEmpty)
        _TraitRow(
          palette: p,
          fontFamily: fontFamily,
          label: 'From',
          value: senderLabel,
          ownerPeerId: hasSenderPeer ? gift.fromPeerId : 0,
          avatarSize: 22,
          valueAccent: hasSenderPeer,
          store: store,
          onTap: hasSenderPeer
              ? () {
                  final targetId = gift.fromPeerId;
                  final navCtx = Navigator.of(context).context;
                  Navigator.of(context).pop();
                  showPeerProfileModal(navCtx, store, peerId: targetId);
                }
              : null,
          actionPillLabel: hasSenderPeer ? 'send a gift' : '',
          onActionPillTap: hasSenderPeer
              ? () {
                  final targetId = gift.fromPeerId;
                  final targetTitle = resolvedSender;
                  final navCtx = Navigator.of(context).context;
                  Navigator.of(context).pop();
                  showSendStarGiftModal(
                    navCtx,
                    store,
                    peerId: targetId,
                    peerTitle: targetTitle.isNotEmpty ? targetTitle : null,
                  );
                }
              : null,
        ),
      if (dateText.isNotEmpty)
        _TraitRow(
          palette: p,
          fontFamily: fontFamily,
          label: 'Date',
          value: dateText,
        ),
      if (gift.stars > 0)
        _TraitRow(
          palette: p,
          fontFamily: fontFamily,
          label: 'Value',
          value: _formatCount(gift.stars),
          leadingWidget: const Padding(
            padding: EdgeInsets.only(right: 5),
            child: SolarIcon('star', size: 15, color: _kStarGold),
          ),
          actionPillLabel: canSellForStars
              ? 'sell for ${_formatCount(gift.convertStars)} Stars'
              : '',
          onActionPillTap: canSellForStars
              ? () => _showConvertGiftConfirmDialog(
                    context,
                    store,
                    p,
                    config,
                    fontFamily,
                    gift,
                    pid,
                    gift.convertStars,
                  )
              : null,
        ),
      if (gift.message.trim().isNotEmpty)
        _TraitRow(
          palette: p,
          fontFamily: fontFamily,
          label: 'Message',
          value: gift.message.trim(),
          maxLines: 4,
        ),
    ];

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Flexible(
          child: Stack(
            children: <Widget>[
              SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(18, 18, 18, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    const SizedBox(height: 10),
                    Center(
                      child: SizedBox(
                        width: 124,
                        height: 124,
                        child: _GiftArtPreview(
                          store: store,
                          streamKey:
                              'gift_detail_regular:${gift.savedId.isNotEmpty ? gift.savedId : gift.id}:${gift.docId}',
                          docId: gift.docId,
                          size: 124,
                          animate: animateGift,
                          fallbackColor: _kStarGold,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Received Gift',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 21.0,
                        fontWeight: FontWeight.w600,
                        fontFamily: fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      child: Text.rich(
                        TextSpan(
                          style: TextStyle(
                            color: p.textSecondary,
                            fontSize: 13.0,
                            height: 1.38,
                            fontFamily: fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                          children: <InlineSpan>[
                            TextSpan(
                              text: gift.convertStars > 0
                                  ? 'You can add this gift to your profile or convert it to ${_formatCount(gift.convertStars)} Stars. '
                                  : 'You received this gift on Telegram. ',
                            ),
                            WidgetSpan(
                              alignment: PlaceholderAlignment.baseline,
                              baseline: TextBaseline.alphabetic,
                              child: MouseRegion(
                                cursor: SystemMouseCursors.click,
                                child: GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onTap: () => _showAboutStarsDialog(
                                    context,
                                    p,
                                    config,
                                    fontFamily,
                                  ),
                                  child: Text(
                                    'More about Stars >',
                                    style: TextStyle(
                                      color: p.accent,
                                      fontSize: 13.0,
                                      fontWeight: FontWeight.w500,
                                      fontFamily: fontFamily,
                                      fontFamilyFallback:
                                          ExteraTypography.fallbackChain,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ),
                    if (canUpgrade) ...<Widget>[
                      const SizedBox(height: 12),
                      Center(
                        child: MouseRegion(
                          cursor: SystemMouseCursors.click,
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () {
                              store.loadStarGiftUpgradePreview(gift.id);
                              setState(() {
                                _errorText = '';
                                _panel = _DetailPanel.upgrade;
                              });
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: p.accentSoft,
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: <Widget>[
                                  SolarIcon(
                                    'settings_premium',
                                    size: 14,
                                    color: p.accent,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    gift.upgradeStars > 0
                                        ? 'Upgrade to Collectible (${_formatCount(gift.upgradeStars)} Stars)'
                                        : 'Upgrade to Collectible',
                                    style: TextStyle(
                                      color: p.accent,
                                      fontSize: 12.2,
                                      fontWeight: FontWeight.w600,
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
                      ),
                    ],
                    if (rows.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 16),
                      Container(
                        decoration: BoxDecoration(
                          color: p.settingsCard,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: p.divider.withValues(alpha: 0.72),
                            width: 1.0,
                          ),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: Column(
                          children: <Widget>[
                            for (var i = 0; i < rows.length; i++) ...<Widget>[
                              if (i > 0)
                                Container(
                                  height: 1.0,
                                  color: p.divider.withValues(alpha: 0.65),
                                ),
                              rows[i],
                            ],
                          ],
                        ),
                      ),
                    ],
                    if (_errorText.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 10),
                      _ErrorBanner(
                        palette: p,
                        fontFamily: fontFamily,
                        text: _errorText,
                      ),
                    ],
                  ],
                ),
              ),
              Positioned(
                top: 12,
                right: 14,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    if (overflowItems.isNotEmpty) ...<Widget>[
                      _CircleFloatingBtn(
                        key: _moreBtnKey,
                        icon: 'more',
                        tooltip: 'More actions',
                        bg: p.settingsCard,
                        fg: p.textPrimary,
                        onTap: () => _toggleOverflowMenu(
                          context,
                          p,
                          config,
                          fontFamily,
                          overflowItems,
                        ),
                      ),
                      const SizedBox(width: 8),
                    ],
                    _CircleFloatingBtn(
                      icon: 'close',
                      tooltip: 'Close',
                      bg: p.settingsCard,
                      fg: p.textPrimary,
                      onTap: () {
                        _dismissOverflowMenu();
                        Navigator.of(context).pop();
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        Container(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
          decoration: BoxDecoration(
            color: p.settingsCanvas,
            border: Border(
              top: BorderSide(
                color: p.divider.withValues(alpha: 0.45),
                width: 0.8,
              ),
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (widget.isOwner && gift.savedId.isNotEmpty) ...<Widget>[
                Center(
                  child: MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        store.manageStarGift(
                          pid,
                          gift.savedId,
                          isVisibleOnProfile ? 'unsave' : 'save',
                        );
                        store.showToast(
                          isVisibleOnProfile
                              ? 'Gift hidden from profile'
                              : 'Gift displayed on profile',
                        );
                        Navigator.of(context).pop();
                      },
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Text.rich(
                          TextSpan(
                            style: TextStyle(
                              fontSize: 12.4,
                              fontFamily: fontFamily,
                              fontFamilyFallback:
                                  ExteraTypography.fallbackChain,
                            ),
                            children: <InlineSpan>[
                              TextSpan(
                                text: isVisibleOnProfile
                                    ? 'This gift is visible. '
                                    : 'This gift is hidden. ',
                                style: TextStyle(color: p.textSecondary),
                              ),
                              TextSpan(
                                text: isVisibleOnProfile
                                    ? 'Hide from profile >'
                                    : 'Show on profile >',
                                style: TextStyle(
                                  color: p.accent,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
              ExteraPrimaryButton(
                palette: p,
                fontFamily: fontFamily,
                radius: 24,
                height: 44,
                label: 'OK',
                onTap: () => Navigator.of(context).pop(),
              ),
            ],
          ),
        ),
      ],
    );
  }

  void _showAboutStarsDialog(
    BuildContext context,
    ExteraPalette p,
    ExteraConfig config,
    String fontFamily,
  ) {
    showExteraDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierColor: Colors.black54,
      builder: (dlgCtx) => ExteraDialogShell(
        palette: p,
        config: config,
        title: 'About Telegram Stars',
        width: 390,
        maxHeight: 360,
        fontFamily: fontFamily,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                'Telegram Stars pay for digital goods and services inside bots and mini apps, star reactions, paid messages, channel subscriptions, and Star Gifts.',
                style: TextStyle(
                  color: p.textSecondary,
                  fontSize: 13.2,
                  height: 1.4,
                  fontFamily: fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                'Gifts received from users can be displayed on your profile, upgraded to collectibles, or converted into Stars.',
                style: TextStyle(
                  color: p.textSecondary,
                  fontSize: 13.2,
                  height: 1.4,
                  fontFamily: fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
              const SizedBox(height: 18),
              ExteraPrimaryButton(
                palette: p,
                fontFamily: fontFamily,
                radius: 22,
                height: 42,
                label: 'Got It',
                onTap: () => Navigator.of(dlgCtx).pop(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showConvertGiftConfirmDialog(
    BuildContext context,
    ChatStore store,
    ExteraPalette p,
    ExteraConfig config,
    String fontFamily,
    StarGiftItem gift,
    int pid,
    int convertStars,
  ) {
    showExteraDialog<void>(
      context: context,
      builder: (dlgCtx) => ExteraDialogShell(
        palette: p,
        config: config,
        title: 'Convert Gift',
        width: 360,
        maxHeight: 280,
        fontFamily: fontFamily,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 6, 20, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                convertStars > 0
                    ? 'This gift will be permanently exchanged for ${_formatCount(convertStars)} Stars.'
                    : 'This gift will be permanently exchanged for Stars.',
                style: TextStyle(
                  color: p.textSecondary,
                  fontSize: 13.0,
                  height: 1.35,
                  fontFamily: fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: <Widget>[
                  Expanded(
                    child: ExteraTonalButton(
                      palette: p,
                      fontFamily: fontFamily,
                      label: 'Cancel',
                      onTap: () => Navigator.of(dlgCtx).pop(),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ExteraDangerButton(
                      palette: p,
                      fontFamily: fontFamily,
                      label: 'Convert',
                      onTap: () {
                        Navigator.of(dlgCtx).pop();
                        store.manageStarGift(
                          pid,
                          gift.savedId,
                          'convert',
                        );
                        store.showToast('Converting gift to Stars...');
                        Navigator.of(context).pop();
                      },
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showShareGiftDialog(
    BuildContext context,
    ChatStore store,
    ExteraPalette p,
    ExteraConfig config,
    String fontFamily,
    StarGiftItem gift,
  ) {
    final link = gift.slug.isNotEmpty ? 'https://t.me/nft/${gift.slug}' : '';
    if (link.isEmpty) {
      store.showToast('Gift link unavailable');
      return;
    }
    final dialogs = store.dialogs.take(40).toList(growable: false);
    showExteraDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierColor: Colors.black54,
      builder: (dlgCtx) => ExteraDialogShell(
        palette: p,
        config: config,
        title: 'Share Gift',
        width: 380,
        maxHeight: 500,
        fontFamily: fontFamily,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              ExteraTonalButton(
                palette: p,
                fontFamily: fontFamily,
                icon: 'copy',
                label: 'Copy Link',
                onTap: () {
                  Clipboard.setData(ClipboardData(text: link));
                  store.showToast('Link copied');
                  Navigator.of(dlgCtx).pop();
                },
              ),
              if (dialogs.isNotEmpty) ...<Widget>[
                const SizedBox(height: 12),
                Text(
                  'Send to chat',
                  style: TextStyle(
                    color: p.textSecondary,
                    fontSize: 12.2,
                    fontWeight: FontWeight.w600,
                    fontFamily: fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
                const SizedBox(height: 6),
                Flexible(
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: dialogs.length,
                    itemBuilder: (_, idx) {
                      final d = dialogs[idx];
                      return MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () {
                            store.sendMessageEx(d.peerId, link);
                            store.showToast('Shared to ${d.title}');
                            Navigator.of(dlgCtx).pop();
                          },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 7,
                            ),
                            child: Row(
                              children: <Widget>[
                                PeerAvatar(
                                  size: 34,
                                  colorIndex: d.colorIndex,
                                  initials: d.initials,
                                  store: store,
                                  peerId: d.peerId,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    d.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: p.textPrimary,
                                      fontSize: 13.6,
                                      fontWeight: FontWeight.w500,
                                      fontFamily: fontFamily,
                                      fontFamilyFallback:
                                          ExteraTypography.fallbackChain,
                                    ),
                                  ),
                                ),
                                SolarIcon(
                                  'send',
                                  size: 16,
                                  color: p.accent,
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  void _showValueInfoDialog(
    BuildContext context,
    ExteraPalette p,
    ExteraConfig config,
    String fontFamily,
    StarGiftItem gift,
  ) {
    if (gift.slug.isNotEmpty) {
      widget.store.requestUniqueGiftValueInfo(gift.slug);
    }
    showExteraDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierColor: Colors.black54,
      builder: (dlgCtx) => ExteraDialogShell(
        palette: p,
        config: config,
        title: '',
        width: 420,
        maxHeight: 680,
        fontFamily: fontFamily,
        child: _UniqueGiftValueDialogBody(
          store: widget.store,
          palette: p,
          fontFamily: fontFamily,
          gift: gift,
          effectivePeerId: _effectivePeerId,
          onOpenTelegramResale: () {
            final navCtx = Navigator.of(context).context;
            Navigator.of(dlgCtx).pop();
            Navigator.of(context).pop();
            widget.store.loadResaleStarGifts(gift.id);
            showSendStarGiftModal(
              navCtx,
              widget.store,
              peerId: _effectivePeerId,
            );
          },
          onClose: () => Navigator.of(dlgCtx).pop(),
        ),
      ),
    );
  }

  Widget _buildUpgradeView(
    ChatStore store,
    StarGiftItem gift,
    ExteraPalette p,
    ExteraConfig config,
    String fontFamily,
  ) {
    final preview = store.starGiftUpgradePreview;
    final hasPreview = preview != null &&
        (preview.giftId == 0 || preview.giftId == gift.id);
    final upgradeCost = (hasPreview && preview.upgradeStars > 0)
        ? preview.upgradeStars
        : gift.upgradeStars;
    final animateGift =
        store.coreSettings.isAnimationEnabled(PowerSavingBits.stickersPanel);

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            'Upgrading converts this Star Gift into a unique collectible NFT with randomized model, symbol, and backdrop.',
            style: TextStyle(
              color: p.textSecondary,
              fontSize: 12.8,
              height: 1.4,
              fontFamily: fontFamily,
              fontFamilyFallback: ExteraTypography.fallbackChain,
            ),
          ),
          const SizedBox(height: 12),
          if (!hasPreview)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 28),
              child: Center(
                child: ExteraM3Loader(
                  color: p.accent,
                  size: 30,
                  enabled: config.newLoadingStyle,
                ),
              ),
            )
          else ...<Widget>[
            if (preview.models.isNotEmpty) ...<Widget>[
              ExteraSectionHeader(
                title: 'Sample Models (${preview.models.length})',
                palette: p,
                fontFamily: fontFamily,
              ),
              SizedBox(
                height: 92,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: preview.models.length.clamp(0, 16),
                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                  itemBuilder: (_, idx) {
                    final m = preview.models[idx];
                    return Container(
                      width: 82,
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: p.isDark
                            ? Colors.white.withValues(alpha: 0.05)
                            : Colors.black.withValues(alpha: 0.04),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Column(
                        children: <Widget>[
                          Expanded(
                            child: _GiftArtPreview(
                              store: store,
                              streamKey: 'gift_upgrade_model:$idx:${m.docId}',
                              docId: m.docId,
                              size: 40,
                              animate: animateGift,
                              fallbackColor: p.accent,
                            ),
                          ),
                          Text(
                            m.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: p.textPrimary,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w500,
                              fontFamily: fontFamily,
                            ),
                          ),
                          if (m.rarityPermille > 0)
                            Text(
                              _formatPermille(m.rarityPermille),
                              style: TextStyle(
                                color: p.accent,
                                fontSize: 9.8,
                                fontWeight: FontWeight.w600,
                                fontFamily: fontFamily,
                              ),
                            ),
                        ],
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 10),
            ],
            if (preview.backdrops.isNotEmpty) ...<Widget>[
              ExteraSectionHeader(
                title: 'Possible Backdrops (${preview.backdrops.length})',
                palette: p,
                fontFamily: fontFamily,
              ),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: preview.backdrops.take(12).map((b) {
                  return Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(999),
                      gradient: LinearGradient(
                        colors: <Color>[
                          _resolveColor(b.centerColor),
                          _resolveColor(b.edgeColor),
                        ],
                      ),
                    ),
                    child: Text(
                      b.rarityPermille > 0
                          ? '${b.name} (${_formatPermille(b.rarityPermille)})'
                          : b.name,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 10.8,
                        fontWeight: FontWeight.w600,
                        fontFamily: fontFamily,
                      ),
                    ),
                  );
                }).toList(growable: false),
              ),
              const SizedBox(height: 12),
            ],
          ],
          ExteraSectionCard(
            palette: p,
            margin: EdgeInsets.zero,
            radius: config.sectionRadius,
            children: <Widget>[
              ExteraSettingsRow(
                palette: p,
                fontFamily: fontFamily,
                icon: 'info',
                title: 'Keep original details',
                subtitle: 'Preserve sender, date, and gift message',
                switchValue: _keepOriginalDetails,
                md3Controls: config.md3Controls,
                transitionMode: config.transitionMode,
                onSwitchChanged: (v) =>
                    setState(() => _keepOriginalDetails = v),
              ),
              if (upgradeCost > 0)
                ExteraSettingsRow(
                  palette: p,
                  fontFamily: fontFamily,
                  icon: 'star',
                  title: 'Pay with Stars',
                  subtitle: '${_formatCount(upgradeCost)} Stars',
                  switchValue: _upgradePayStars,
                  md3Controls: config.md3Controls,
                  transitionMode: config.transitionMode,
                  onSwitchChanged: (v) =>
                      setState(() => _upgradePayStars = v),
                ),
            ],
          ),
          if (_errorText.isNotEmpty) ...<Widget>[
            const SizedBox(height: 10),
            _ErrorBanner(palette: p, fontFamily: fontFamily, text: _errorText),
          ],
          const SizedBox(height: 14),
          ExteraPrimaryButton(
            palette: p,
            fontFamily: fontFamily,
            icon: 'settings_premium',
            label: _busy
                ? 'Upgrading...'
                : (upgradeCost > 0 && _upgradePayStars
                    ? 'Upgrade for ${_formatCount(upgradeCost)} Stars'
                    : 'Confirm Upgrade'),
            onTap: _busy
                ? null
                : () {
                    setState(() {
                      _busy = true;
                      _errorText = '';
                    });
                    store.upgradeStarGift(
                      gift.savedId,
                      keepOriginalDetails: _keepOriginalDetails,
                      payStars: _upgradePayStars,
                    );
                  },
          ),
        ],
      ),
    );
  }

  Widget _buildTransferView(
    ChatStore store,
    StarGiftItem gift,
    ExteraPalette p,
    ExteraConfig config,
    String fontFamily,
  ) {
    final query = _transferSearchCtrl.text.trim().toLowerCase();
    final peers = store.dialogs
        .where((d) =>
            d.peerId != 0 &&
            d.peerId != store.session.selfId &&
            d.peerKind == 'user' &&
            (query.isEmpty || d.title.toLowerCase().contains(query)))
        .take(20)
        .toList(growable: false);
    final manualId = parseUint64Id(_transferPeerIdCtrl.text.trim());
    final resolvedPeerId =
        manualId != 0 ? manualId : _selectedTransferPeerId;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          ExteraSearchBar(
            controller: _transferSearchCtrl,
            palette: p,
            hintText: 'Filter chats...',
            fontFamily: fontFamily,
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 8),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 190),
            child: peers.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text(
                        'No matching users in recent chats',
                        style: TextStyle(
                          color: p.textSecondary,
                          fontSize: 12.5,
                          fontFamily: fontFamily,
                        ),
                      ),
                    ),
                  )
                : ListView.builder(
                    shrinkWrap: true,
                    itemCount: peers.length,
                    itemBuilder: (_, idx) {
                      final d = peers[idx];
                      final selected = _selectedTransferPeerId == d.peerId &&
                          manualId == 0;
                      return GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => setState(() {
                          _selectedTransferPeerId = d.peerId;
                          _transferPeerIdCtrl.clear();
                        }),
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 4),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 7,
                          ),
                          decoration: BoxDecoration(
                            color: selected
                                ? p.accent.withValues(alpha: 0.16)
                                : (p.isDark
                                    ? Colors.white.withValues(alpha: 0.04)
                                    : Colors.black.withValues(alpha: 0.03)),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            children: <Widget>[
                              PeerAvatar(
                                size: 32,
                                colorIndex: d.colorIndex,
                                initials: d.initials,
                                store: store,
                                peerId: d.peerId,
                                hasAvatar: d.hasAvatar,
                                avatarCorners: config.avatarCorners,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  d.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: p.textPrimary,
                                    fontSize: 13.2,
                                    fontWeight: FontWeight.w500,
                                    fontFamily: fontFamily,
                                  ),
                                ),
                              ),
                              if (selected)
                                SolarIcon(
                                  'check_circle',
                                  size: 18,
                                  color: p.accent,
                                ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
          const SizedBox(height: 8),
          ExteraTextField(
            controller: _transferPeerIdCtrl,
            palette: p,
            fontFamily: fontFamily,
            labelText: 'Or Peer ID',
            hintText: 'Numeric user ID',
            keyboardType: TextInputType.number,
            onChanged: (_) => setState(() {}),
          ),
          if (gift.transferStars > 0) ...<Widget>[
            const SizedBox(height: 10),
            ExteraSectionCard(
              palette: p,
              margin: EdgeInsets.zero,
              radius: config.sectionRadius,
              children: <Widget>[
                ExteraSettingsRow(
                  palette: p,
                  fontFamily: fontFamily,
                  icon: 'star',
                  title: 'Transfer Fee',
                  subtitle: '${_formatCount(gift.transferStars)} Stars',
                  switchValue: _transferPayStars,
                  md3Controls: config.md3Controls,
                  transitionMode: config.transitionMode,
                  onSwitchChanged: (v) =>
                      setState(() => _transferPayStars = v),
                ),
              ],
            ),
          ],
          if (_errorText.isNotEmpty) ...<Widget>[
            const SizedBox(height: 10),
            _ErrorBanner(palette: p, fontFamily: fontFamily, text: _errorText),
          ],
          const SizedBox(height: 14),
          ExteraPrimaryButton(
            palette: p,
            fontFamily: fontFamily,
            icon: 'forward',
            label: _busy ? 'Transferring...' : 'Confirm Transfer',
            onTap: _busy || resolvedPeerId == 0
                ? null
                : () {
                    setState(() {
                      _busy = true;
                      _errorText = '';
                    });
                    store.transferStarGift(
                      gift.savedId,
                      resolvedPeerId,
                      payStars: _transferPayStars,
                    );
                  },
          ),
        ],
      ),
    );
  }

  void _openResalePanel(StarGiftItem gift) {
    _dismissOverflowMenu();
    if (widget.store.starGiftCatalog.isEmpty) {
      widget.store.loadStarGiftCatalog();
    }
    setState(() {
      _errorText = '';
      if (gift.resaleTonOnly) {
        _resaleIsTon = true;
      } else if (gift.resaleNanoTon > 0 && gift.resaleStars <= 0) {
        _resaleIsTon = true;
      } else if (gift.resaleStars > 0) {
        _resaleIsTon = false;
      }
      if (_resaleAmountCtrl.text.trim().isEmpty) {
        if (_resaleIsTon && gift.resaleNanoTon > 0) {
          _resaleAmountCtrl.text = _formatTon(gift.resaleNanoTon);
        } else if (!_resaleIsTon && gift.resaleStars > 0) {
          _resaleAmountCtrl.text = gift.resaleStars.toString();
        }
      }
      _panel = _DetailPanel.resale;
    });
  }

  void _openCraftPanel(StarGiftItem gift) {
    _dismissOverflowMenu();
    setState(() {
      _errorText = '';
      _craftSelectedIds.clear();
      if (gift.savedId.isNotEmpty) {
        _craftSelectedIds.add(gift.savedId);
      }
      _panel = _DetailPanel.craft;
    });
    widget.store.starGiftCraftAction(<String, dynamic>{
      'action': 'load',
      'giftId': gift.id.toString(),
    });
  }

  StarGiftCatalog? _catalogItemFor(ChatStore store, int giftId) {
    final list = store.starGiftCatalog;
    for (final item in list) {
      if (item.id == giftId) {
        return item;
      }
    }
    return list.isNotEmpty ? list.first : null;
  }

  void _showBuyResaleConfirmDialog(
    BuildContext context,
    ChatStore store,
    ExteraPalette p,
    ExteraConfig config,
    String fontFamily,
    StarGiftItem gift,
  ) {
    final hasStars = gift.resaleStars > 0 && !gift.resaleTonOnly;
    final hasTon = gift.resaleNanoTon > 0;
    var payTon = gift.resaleTonOnly || (!hasStars && hasTon);
    var showName = true;
    final msgCtrl = TextEditingController();
    final numVal = gift.num > 0 ? gift.num : gift.number;
    final giftTitle = numVal > 0
        ? '${gift.title} #$numVal'
        : gift.title;

    showExteraDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierColor: Colors.black54,
      builder: (dlgCtx) => StatefulBuilder(
        builder: (dlgCtx, setDlgState) {
          final starsBal = store.premiumStars.starsBalance;
          final tonBal = store.walletState.balanceNano;
          final insufficient = payTon
              ? (tonBal > 0 && gift.resaleNanoTon > tonBal)
              : (starsBal > 0 && gift.resaleStars > starsBal);
          final priceLabel = payTon
              ? '${_formatTon(gift.resaleNanoTon)} TON'
              : '${formatGroupedInt(gift.resaleStars)} Stars';
          return ExteraDialogShell(
            palette: p,
            config: config,
            title: 'Buy Collectible Gift',
            width: 400,
            maxHeight: 480,
            fontFamily: fontFamily,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 6, 20, 18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Text(
                    'Buy $giftTitle for $priceLabel and add it to your profile?',
                    style: TextStyle(
                      color: p.textSecondary,
                      fontSize: 13.0,
                      height: 1.38,
                      fontFamily: fontFamily,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                  ),
                  if (hasStars && hasTon) ...<Widget>[
                    const SizedBox(height: 12),
                    ExteraPillSelector<bool>(
                      palette: p,
                      fontFamily: fontFamily,
                      value: payTon,
                      options: <({bool value, String label})>[
                        (
                          value: false,
                          label: '${formatGroupedInt(gift.resaleStars)} Stars',
                        ),
                        (
                          value: true,
                          label: '${_formatTon(gift.resaleNanoTon)} TON',
                        ),
                      ],
                      onChanged: (v) => setDlgState(() => payTon = v),
                    ),
                  ],
                  const SizedBox(height: 12),
                  ExteraTextField(
                    controller: msgCtrl,
                    palette: p,
                    fontFamily: fontFamily,
                    hintText: 'Message (optional)',
                    maxLines: 2,
                  ),
                  const SizedBox(height: 10),
                  ExteraSectionCard(
                    palette: p,
                    margin: EdgeInsets.zero,
                    radius: config.sectionRadius,
                    children: <Widget>[
                      ExteraSettingsRow(
                        palette: p,
                        fontFamily: fontFamily,
                        icon: 'eye',
                        title: 'Show my name',
                        subtitle: 'Display your profile as buyer',
                        switchValue: showName,
                        md3Controls: config.md3Controls,
                        transitionMode: config.transitionMode,
                        onSwitchChanged: (v) =>
                            setDlgState(() => showName = v),
                      ),
                    ],
                  ),
                  if (insufficient) ...<Widget>[
                    const SizedBox(height: 10),
                    Text(
                      payTon
                          ? 'Insufficient TON balance (${_formatTon(tonBal)} TON available)'
                          : 'Insufficient Stars balance (${formatGroupedInt(starsBal)} available)',
                      style: TextStyle(
                        color: p.danger,
                        fontSize: 12.2,
                        fontWeight: FontWeight.w500,
                        fontFamily: fontFamily,
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: ExteraTonalButton(
                          palette: p,
                          fontFamily: fontFamily,
                          height: 42,
                          label: 'Cancel',
                          onTap: () => Navigator.of(dlgCtx).pop(),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 2,
                        child: ExteraPrimaryButton(
                          palette: p,
                          fontFamily: fontFamily,
                          height: 42,
                          icon: payTon ? 'filter_money' : 'star',
                          label: 'Buy · $priceLabel',
                          onTap: () {
                            final msg = msgCtrl.text.trim();
                            Navigator.of(dlgCtx).pop();
                            setState(() {
                              _busy = true;
                              _errorText = '';
                            });
                            store.buyResaleStarGift(
                              gift.slug,
                              toPeerId: store.session.selfId,
                              payTon: payTon,
                              message: msg,
                              showName: showName,
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    ).whenComplete(msgCtrl.dispose);
  }

  Widget _buildResaleView(
    ChatStore store,
    StarGiftItem gift,
    ExteraPalette p,
    ExteraConfig config,
    String fontFamily,
  ) {
    final currentlyListed = gift.resaleStars > 0 || gift.resaleNanoTon > 0;
    final catalog = _catalogItemFor(store, gift.id);
    final starsMin = (catalog != null && catalog.resaleStarsMin > 0)
        ? catalog.resaleStarsMin
        : 125;
    final starsMax = (catalog != null && catalog.resaleStarsMax > 0)
        ? catalog.resaleStarsMax
        : 100000;
    final nanoTonMin = (catalog != null && catalog.resaleNanoTonMin > 0)
        ? catalog.resaleNanoTonMin
        : 1000000000;
    final nanoTonMax = (catalog != null && catalog.resaleNanoTonMax > 0)
        ? catalog.resaleNanoTonMax
        : 1000000000000;
    final starsThousandths =
        (catalog != null && catalog.resaleStarsThousandths > 0)
            ? catalog.resaleStarsThousandths
            : 800;
    final nanoTonThousandths =
        (catalog != null && catalog.resaleNanoTonThousandths > 0)
            ? catalog.resaleNanoTonThousandths
            : 900;

    final useTon = gift.resaleTonOnly || _resaleIsTon;
    final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final inCooldown = !currentlyListed && gift.canResellAt > nowSec;
    final rawText = _resaleAmountCtrl.text.trim();
    final parsedAmount = useTon
        ? _parseTonNano(rawText)
        : int.tryParse(rawText);

    final int? validAmount;
    final String helperText;
    final bool helperIsError;
    if (rawText.isEmpty) {
      validAmount = null;
      helperIsError = false;
      final thousandths = useTon ? nanoTonThousandths : starsThousandths;
      final pct = (thousandths / 10.0);
      final pctStr = pct == pct.roundToDouble()
          ? '${pct.toInt()}%'
          : '${pct.toStringAsFixed(1)}%';
      helperText = useTon
          ? 'Min ${_formatTon(nanoTonMin)} TON · You receive $pctStr after fee.'
          : 'Min ${formatGroupedInt(starsMin)} Stars · You receive $pctStr after fee.';
    } else if (parsedAmount == null || parsedAmount <= 0) {
      validAmount = null;
      helperIsError = true;
      helperText = 'Enter a valid positive price';
    } else if (useTon) {
      if (parsedAmount < nanoTonMin) {
        validAmount = null;
        helperIsError = true;
        helperText = 'Minimum price is ${_formatTon(nanoTonMin)} TON';
      } else if (parsedAmount > nanoTonMax) {
        validAmount = null;
        helperIsError = true;
        helperText = 'Maximum price is ${_formatTon(nanoTonMax)} TON';
      } else {
        validAmount = parsedAmount;
        helperIsError = false;
        final receiveNano = (parsedAmount * nanoTonThousandths) ~/ 1000;
        helperText = 'You will receive ~${_formatTon(receiveNano)} TON';
      }
    } else {
      if (parsedAmount < starsMin) {
        validAmount = null;
        helperIsError = true;
        helperText = 'Minimum price is ${formatGroupedInt(starsMin)} Stars';
      } else if (parsedAmount > starsMax) {
        validAmount = null;
        helperIsError = true;
        helperText = 'Maximum price is ${formatGroupedInt(starsMax)} Stars';
      } else {
        validAmount = parsedAmount;
        helperIsError = false;
        final receiveStars = (parsedAmount * starsThousandths) ~/ 1000;
        helperText =
            'You will receive ~${formatGroupedInt(receiveStars)} Stars';
      }
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (inCooldown) ...<Widget>[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(
                color: _kStarGold.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: <Widget>[
                  const SolarIcon('history', size: 16, color: _kStarGold),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      'Resale available ${_formatExportCountdown(gift.canResellAt).toLowerCase()} (${_formatDateTime(gift.canResellAt)}).',
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 12.2,
                        fontWeight: FontWeight.w500,
                        fontFamily: fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (gift.resaleTonOnly)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                color: _kTonBlue.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: <Widget>[
                  const TonDiamondIcon(size: 15, color: _kTonBlue),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'TON only · This collectible can only be listed for TON.',
                      style: TextStyle(
                        color: _kTonBlue,
                        fontSize: 12.2,
                        fontWeight: FontWeight.w600,
                        fontFamily: fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                  ),
                ],
              ),
            )
          else
            ExteraPillSelector<bool>(
              palette: p,
              fontFamily: fontFamily,
              value: useTon,
              options: const <({bool value, String label})>[
                (value: false, label: 'Price in Stars'),
                (value: true, label: 'Price in TON'),
              ],
              onChanged: (v) => setState(() {
                _resaleIsTon = v;
                _errorText = '';
              }),
            ),
          const SizedBox(height: 12),
          ExteraTextField(
            controller: _resaleAmountCtrl,
            palette: p,
            fontFamily: fontFamily,
            labelText: useTon ? 'Resale Price (TON)' : 'Resale Price (Stars)',
            hintText: useTon
                ? _formatTon(nanoTonMin)
                : starsMin.toString(),
            prefixIcon: useTon ? 'filter_money' : 'star',
            keyboardType: TextInputType.numberWithOptions(decimal: useTon),
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text(
              helperText,
              style: TextStyle(
                color: helperIsError ? p.danger : p.textSecondary,
                fontSize: 12.2,
                fontWeight: helperIsError ? FontWeight.w500 : FontWeight.w400,
                fontFamily: fontFamily,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
            ),
          ),
          if (_errorText.isNotEmpty) ...<Widget>[
            const SizedBox(height: 10),
            _ErrorBanner(palette: p, fontFamily: fontFamily, text: _errorText),
          ],
          const SizedBox(height: 14),
          ExteraPrimaryButton(
            palette: p,
            fontFamily: fontFamily,
            icon: 'check',
            label: _busy
                ? 'Updating Listing...'
                : (currentlyListed
                    ? 'Update Resale Price'
                    : (useTon ? 'Sell for TON' : 'Sell for Stars')),
            onTap: _busy || inCooldown || validAmount == null
                ? null
                : () {
                    setState(() {
                      _busy = true;
                      _errorText = '';
                    });
                    store.updateStarGiftPrice(
                      gift.savedId,
                      validAmount!,
                      isTon: useTon,
                    );
                  },
          ),
          if (currentlyListed) ...<Widget>[
            const SizedBox(height: 8),
            ExteraDangerButton(
              palette: p,
              fontFamily: fontFamily,
              icon: 'close',
              label: 'Remove from Sale',
              onTap: _busy
                  ? null
                  : () {
                      setState(() {
                        _busy = true;
                        _errorText = '';
                      });
                      store.updateStarGiftPrice(gift.savedId, 0, isTon: false);
                    },
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildCraftView(
    ChatStore store,
    StarGiftItem gift,
    ExteraPalette p,
    ExteraConfig config,
    String fontFamily,
  ) {
    final animateStickers =
        store.coreSettings.isAnimationEnabled(PowerSavingBits.stickersPanel);
    final rawEligible = store.craftEligibleGifts;
    final hasCurrent = gift.savedId.isNotEmpty &&
        rawEligible.any((g) => g.savedId == gift.savedId);
    final eligible = <StarGiftItem>[
      if (!hasCurrent && gift.savedId.isNotEmpty && !gift.burned) gift,
      ...rawEligible,
    ];
    final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final inCooldown = gift.canCraftAt > nowSec;
    var combinedChance = 0;
    for (final g in eligible) {
      if (_craftSelectedIds.contains(g.savedId)) {
        combinedChance += g.craftChancePermille;
      }
    }
    combinedChance = combinedChance.clamp(0, 1000);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: p.settingsCard,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: <Widget>[
                SolarIcon('settings_gift', size: 18, color: p.accent),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    inCooldown
                        ? 'Craft available ${_formatExportCountdown(gift.canCraftAt).toLowerCase()}.'
                        : 'Select gifts to combine in the forge. Higher chance increases craft odds.',
                    style: TextStyle(
                      color: p.textSecondary,
                      fontSize: 12.2,
                      height: 1.32,
                      fontFamily: fontFamily,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                  ),
                ),
                if (combinedChance > 0) ...<Widget>[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: _kStarGold.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '${(combinedChance / 10.0).toStringAsFixed(1)}%',
                      style: TextStyle(
                        color: _kStarGold,
                        fontSize: 11.4,
                        fontWeight: FontWeight.w700,
                        fontFamily: fontFamily,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        Expanded(
          child: eligible.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      SolarIcon('settings_gift', size: 32, color: p.textMuted),
                      const SizedBox(height: 10),
                      Text(
                        'No eligible gifts available for crafting',
                        style: TextStyle(
                          color: p.textSecondary,
                          fontSize: 13.0,
                          fontFamily: fontFamily,
                        ),
                      ),
                    ],
                  ),
                )
              : GridView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 2, 16, 12),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 3,
                    crossAxisSpacing: 8,
                    mainAxisSpacing: 8,
                    childAspectRatio: 0.80,
                  ),
                  itemCount: eligible.length,
                  itemBuilder: (_, idx) {
                    final g = eligible[idx];
                    final selected = g.savedId.isNotEmpty &&
                        _craftSelectedIds.contains(g.savedId);
                    final cooldown = g.canCraftAt > nowSec;
                    return _CraftGiftGridTile(
                      store: store,
                      palette: p,
                      gift: g,
                      selected: selected,
                      disabled: g.savedId.isEmpty || cooldown,
                      animate: animateStickers,
                      fontFamily: fontFamily,
                      onTap: () {
                        setState(() {
                          if (selected) {
                            _craftSelectedIds.remove(g.savedId);
                          } else {
                            _craftSelectedIds.add(g.savedId);
                          }
                        });
                      },
                    );
                  },
                ),
        ),
        if (_errorText.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: _ErrorBanner(
              palette: p,
              fontFamily: fontFamily,
              text: _errorText,
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
          child: ExteraPrimaryButton(
            palette: p,
            fontFamily: fontFamily,
            icon: 'settings_gift',
            label: _busy
                ? 'Crafting...'
                : (_craftSelectedIds.isEmpty
                    ? 'Select Gifts to Craft'
                    : 'Craft (${_craftSelectedIds.length} selected'
                        '${combinedChance > 0 ? ' · ${(combinedChance / 10.0).toStringAsFixed(1)}%' : ''})'),
            onTap: _busy || inCooldown || _craftSelectedIds.isEmpty
                ? null
                : () {
                    setState(() {
                      _busy = true;
                      _errorText = '';
                    });
                    store.starGiftCraftAction(<String, dynamic>{
                      'action': 'craft',
                      'savedIds': _craftSelectedIds.toList(growable: false),
                    });
                  },
          ),
        ),
      ],
    );
  }

  Widget _buildOfferView(
    ChatStore store,
    StarGiftItem gift,
    ExteraPalette p,
    ExteraConfig config,
    String fontFamily,
  ) {
    final targetOwnerId =
        gift.ownerPeerId != 0 ? gift.ownerPeerId : _effectivePeerId;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          ExteraPillSelector<bool>(
            palette: p,
            fontFamily: fontFamily,
            value: _offerIsTon,
            options: const <({bool value, String label})>[
              (value: false, label: 'Offer Stars'),
              (value: true, label: 'Offer TON'),
            ],
            onChanged: (v) => setState(() => _offerIsTon = v),
          ),
          const SizedBox(height: 10),
          ExteraTextField(
            controller: _offerAmountCtrl,
            palette: p,
            fontFamily: fontFamily,
            labelText: _offerIsTon ? 'Offer Amount (TON)' : 'Offer Amount (Stars)',
            hintText: _offerIsTon ? '2.0' : '1000',
            prefixIcon: _offerIsTon ? 'filter_money' : 'star',
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
          ),
          const SizedBox(height: 10),
          ExteraPillSelector<int>(
            palette: p,
            fontFamily: fontFamily,
            value: _offerDurationSec,
            options: const <({int value, String label})>[
              (value: 86400, label: '24h'),
              (value: 172800, label: '48h'),
              (value: 259200, label: '72h'),
            ],
            onChanged: (v) => setState(() => _offerDurationSec = v),
          ),
          if (_errorText.isNotEmpty) ...<Widget>[
            const SizedBox(height: 10),
            _ErrorBanner(palette: p, fontFamily: fontFamily, text: _errorText),
          ],
          const SizedBox(height: 14),
          ExteraPrimaryButton(
            palette: p,
            fontFamily: fontFamily,
            icon: 'send',
            label: _busy ? 'Sending Offer...' : 'Send Offer',
            onTap: _busy || targetOwnerId == 0
                ? null
                : () {
                    final amount = _offerIsTon
                        ? _parseTonNano(_offerAmountCtrl.text)
                        : int.tryParse(_offerAmountCtrl.text.trim());
                    if (amount == null || amount <= 0) {
                      setState(() => _errorText = 'Enter a valid offer amount');
                      return;
                    }
                    setState(() {
                      _busy = true;
                      _errorText = '';
                    });
                    store.starGiftOfferAction(<String, dynamic>{
                      'action': 'send',
                      'peerId': targetOwnerId.toString(),
                      'slug': gift.slug,
                      'amount': amount,
                      'isTon': _offerIsTon,
                      'duration': _offerDurationSec,
                    });
                  },
          ),
        ],
      ),
    );
  }

  Widget _buildCollectionsView(
    ChatStore store,
    StarGiftItem gift,
    ExteraPalette p,
    ExteraConfig config,
    String fontFamily,
  ) {
    final pid = _effectivePeerId;
    final collections = store.starGiftCollectionsFor(pid);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (collections.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 28),
              child: Text(
                'No gift collections created yet.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: p.textSecondary,
                  fontSize: 13.0,
                  fontFamily: fontFamily,
                ),
              ),
            )
          else
            ExteraSectionCard(
              palette: p,
              margin: EdgeInsets.zero,
              radius: config.sectionRadius,
              showDividers: config.dividerStyle == DividerStyle.line,
              children: collections.map((col) {
                final member = gift.collectionIds.contains(col.collectionId);
                return ExteraSettingsRow(
                  palette: p,
                  fontFamily: fontFamily,
                  icon: 'folder',
                  title: col.title,
                  subtitle: '${col.giftsCount} gifts',
                  trailing: SolarIcon(
                    member ? 'check_circle' : 'add',
                    size: 18,
                    color: member ? p.accent : p.iconSecondary,
                  ),
                  onTap: () {
                    store.starGiftCollectionsAction(<String, dynamic>{
                      'action': 'update',
                      'peerId': pid.toString(),
                      'collectionId': col.collectionId,
                      if (member)
                        'deleteSavedIds': <String>[gift.savedId]
                      else
                        'addSavedIds': <String>[gift.savedId],
                    });
                    store.showToast(
                      member
                          ? 'Removed from ${col.title}'
                          : 'Added to ${col.title}',
                    );
                  },
                );
              }).toList(growable: false),
            ),
        ],
      ),
    );
  }
}

class _GiftArtPreview extends StatefulWidget {
  const _GiftArtPreview({
    required this.store,
    required this.streamKey,
    required this.docId,
    required this.size,
    required this.animate,
    required this.fallbackColor,
  });

  final ChatStore store;
  final String streamKey;
  final int docId;
  final double size;
  final bool animate;
  final Color fallbackColor;

  @override
  State<_GiftArtPreview> createState() => _GiftArtPreviewState();
}

class _GiftArtPreviewState extends State<_GiftArtPreview> {
  @override
  void initState() {
    super.initState();
    if (widget.docId != 0) {
      widget.store.ensureDocThumbById(widget.docId);
    }
  }

  @override
  void didUpdateWidget(covariant _GiftArtPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.docId != 0 &&
        (oldWidget.store != widget.store || oldWidget.docId != widget.docId)) {
      widget.store.ensureDocThumbById(widget.docId);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.docId == 0) {
      return SolarIcon(
        'gift',
        size: widget.size * 0.5,
        color: widget.fallbackColor,
      );
    }
    return ValueListenableBuilder<int>(
      valueListenable: widget.store.docThumbByIdNotifier(widget.docId),
      builder: (context, _, __) {
        final thumb = widget.store.docThumbById(widget.docId);
        final fallback = thumb != null
            ? Image.memory(
                thumb,
                width: widget.size,
                height: widget.size,
                cacheWidth: (widget.size * 2).round(),
                cacheHeight: (widget.size * 2).round(),
                fit: BoxFit.contain,
                gaplessPlayback: true,
              )
            : SolarIcon(
                'gift',
                size: widget.size * 0.5,
                color: widget.fallbackColor,
              );
        if (!widget.animate) {
          return fallback;
        }
        return AnimatedMediaFrame(
          store: widget.store,
          streamKey: widget.streamKey,
          docId: widget.docId,
          targetSize: (widget.size * 2).round(),
          width: widget.size,
          height: widget.size,
          fit: BoxFit.contain,
          fallbackBytes: thumb,
          placeholder: fallback,
        );
      },
    );
  }
}

class _TraitRow extends StatelessWidget {
  const _TraitRow({
    required this.palette,
    required this.fontFamily,
    required this.label,
    required this.value,
    this.subtitle = '',
    this.rarityText = '',
    this.rarityColor,
    this.swatchColor,
    this.ownerPeerId = 0,
    this.avatarSize = 20.0,
    this.leadingWidget,
    this.isTonWallet = false,
    this.valueAccent = false,
    this.actionPillLabel = '',
    this.onActionPillTap,
    this.trailingHelpTap,
    this.maxLines = 2,
    this.store,
    this.onTap,
  });

  final ExteraPalette palette;
  final String fontFamily;
  final String label;
  final String value;
  final String subtitle;
  final String rarityText;
  final Color? rarityColor;
  final Color? swatchColor;
  final int ownerPeerId;
  final double avatarSize;
  final Widget? leadingWidget;
  final bool isTonWallet;
  final bool valueAccent;
  final String actionPillLabel;
  final VoidCallback? onActionPillTap;
  final VoidCallback? trailingHelpTap;
  final int maxLines;
  final ChatStore? store;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final pillColor = rarityColor ?? _kTonBlue;
    final labelBg = p.isDark
        ? Colors.white.withValues(alpha: 0.04)
        : Colors.black.withValues(alpha: 0.03);
    final valueColor = valueAccent
        ? p.accent
        : (p.isDark ? Colors.white : p.textPrimary);

    final row = IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Container(
            width: 108,
            color: labelBg,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            alignment: Alignment.centerLeft,
            child: Text(
              label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: p.textSecondary,
                fontSize: 12.8,
                fontWeight: FontWeight.w500,
                fontFamily: fontFamily,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
            ),
          ),
          Container(
            width: 1.0,
            color: p.divider.withValues(alpha: 0.65),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9.5),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: <Widget>[
                      if (leadingWidget != null) leadingWidget!,
                      if (ownerPeerId != 0 && store != null) ...<Widget>[
                        PeerAvatar(
                          size: avatarSize,
                          colorIndex: ownerPeerId % 7,
                          initials: value.isNotEmpty
                              ? value.characters.first.toUpperCase()
                              : '?',
                          store: store,
                          peerId: ownerPeerId,
                          avatarCorners: avatarSize / 2,
                        ),
                        const SizedBox(width: 7),
                      ] else if (isTonWallet) ...<Widget>[
                        const TonDiamondIcon(size: 16, color: _kTonBlue),
                        const SizedBox(width: 6),
                      ],
                      if (swatchColor != null) ...<Widget>[
                        Container(
                          width: 11,
                          height: 11,
                          decoration: BoxDecoration(
                            color: swatchColor,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.25),
                              width: 0.7,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                      ],
                      Flexible(
                        child: Text.rich(
                          TextSpan(
                            children: buildAppleEmojiSpans(
                              value,
                              style: TextStyle(
                                color: valueColor,
                                fontSize: 13.0,
                                fontWeight: FontWeight.w500,
                                height: 1.28,
                                fontFamily: fontFamily,
                                fontFamilyFallback:
                                    ExteraTypography.fallbackChain,
                              ),
                            ),
                          ),
                          maxLines: maxLines,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.left,
                        ),
                      ),
                      if (rarityText.isNotEmpty) ...<Widget>[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 1.8,
                          ),
                          decoration: BoxDecoration(
                            color: pillColor.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            rarityText,
                            style: TextStyle(
                              color: pillColor,
                              fontSize: 10.6,
                              fontWeight: FontWeight.w600,
                              fontFamily: fontFamily,
                            ),
                          ),
                        ),
                      ],
                      if (actionPillLabel.isNotEmpty &&
                          onActionPillTap != null) ...<Widget>[
                        const SizedBox(width: 8),
                        MouseRegion(
                          cursor: SystemMouseCursors.click,
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: onActionPillTap,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: p.accentSoft,
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                actionPillLabel,
                                style: TextStyle(
                                  color: p.accent,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w600,
                                  fontFamily: fontFamily,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                      if (trailingHelpTap != null) ...<Widget>[
                        const SizedBox(width: 6),
                        MouseRegion(
                          cursor: SystemMouseCursors.click,
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: trailingHelpTap,
                            child: Padding(
                              padding: const EdgeInsets.all(2),
                              child: SolarIcon(
                                'help',
                                size: 15,
                                color: p.textSecondary,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  if (subtitle.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.left,
                      style: TextStyle(
                        color: p.textSecondary,
                        fontSize: 11.2,
                        fontFamily: fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
    if (onTap == null) {
      return row;
    }
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: row,
      ),
    );
  }
}

class _HeroGlassPillButton extends StatefulWidget {
  const _HeroGlassPillButton({
    required this.icon,
    required this.label,
    required this.fgColor,
    required this.bgColor,
    required this.fontFamily,
    required this.onTap,
    this.locked = false,
  });

  final String icon;
  final String label;
  final Color fgColor;
  final Color bgColor;
  final String fontFamily;
  final VoidCallback onTap;
  final bool locked;

  @override
  State<_HeroGlassPillButton> createState() => _HeroGlassPillButtonState();
}

class _HeroGlassPillButtonState extends State<_HeroGlassPillButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final effectiveFg = widget.locked
        ? widget.fgColor.withValues(alpha: 0.68)
        : widget.fgColor;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          height: 56,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          decoration: BoxDecoration(
            color: _hovered
                ? Color.lerp(widget.bgColor, widget.fgColor, 0.14)!
                : widget.bgColor,
            borderRadius: BorderRadius.circular(18.6),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              SolarIcon(widget.icon, size: 20, color: effectiveFg),
              const SizedBox(height: 3.5),
              Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  if (widget.locked) ...<Widget>[
                    SolarIcon('privacy', size: 11, color: effectiveFg),
                    const SizedBox(width: 3),
                  ],
                  Flexible(
                    child: Text(
                      widget.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: effectiveFg,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                        fontFamily: widget.fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CircleFloatingBtn extends StatefulWidget {
  const _CircleFloatingBtn({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.bg,
    required this.fg,
    required this.onTap,
  });

  final String icon;
  final String tooltip;
  final Color bg;
  final Color fg;
  final VoidCallback onTap;

  @override
  State<_CircleFloatingBtn> createState() => _CircleFloatingBtnState();
}

class _CircleFloatingBtnState extends State<_CircleFloatingBtn> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Tooltip(
        message: widget.tooltip,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 110),
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: _hovered
                  ? Color.lerp(widget.bg, widget.fg, 0.14)!
                  : widget.bg,
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: SolarIcon(widget.icon, size: 17, color: widget.fg),
          ),
        ),
      ),
    );
  }
}

String giftRarityLabelText(String label, int permille) {
  final clean = label.trim();
  if (clean.isNotEmpty) {
    if (permille > 0 && !clean.contains('%')) {
      final pct = permille / 10.0;
      final pctStr = pct == pct.roundToDouble()
          ? '${pct.toInt()}%'
          : '${pct.toStringAsFixed(1)}%';
      return '$clean · $pctStr';
    }
    return clean;
  }
  if (permille > 0) {
    final pct = permille / 10.0;
    return pct == pct.roundToDouble()
        ? '${pct.toInt()}%'
        : '${pct.toStringAsFixed(1)}%';
  }
  return '';
}

Color giftRarityColor(String label, int permille) {
  final lower = label.trim().toLowerCase();
  if (lower.startsWith('legendary')) {
    return const Color(0xFFE09B1F);
  }
  if (lower.startsWith('epic')) {
    return const Color(0xFF8E5CD9);
  }
  if (lower.startsWith('rare')) {
    return const Color(0xFF3390EC);
  }
  if (lower.startsWith('uncommon')) {
    return const Color(0xFF2EA44F);
  }
  if (permille > 0) {
    if (permille <= 5) return const Color(0xFFE09B1F);
    if (permille <= 20) return const Color(0xFF8E5CD9);
    if (permille <= 50) return const Color(0xFF3390EC);
    if (permille <= 150) return const Color(0xFF2EA44F);
  }
  return _kTonBlue;
}

String formatGiftCurrencyValue(int amount, String currency) {
  if (amount <= 0) {
    return '';
  }
  final cur = currency.trim().toUpperCase();
  if (cur.isEmpty || cur == 'XTR' || cur == 'STARS') {
    return '${_StarGiftDetailDialogState._formatCount(amount)} Stars';
  }
  if (cur == 'TON') {
    return '${_StarGiftDetailDialogState._formatTon(amount)} TON';
  }
  final major = amount / 100.0;
  final formatted = major.truncateToDouble() == major
      ? _StarGiftDetailDialogState._formatCount(major.toInt())
      : major.toStringAsFixed(2);
  return switch (cur) {
    'USD' => '\$$formatted',
    'EUR' => '€$formatted',
    'GBP' => '£$formatted',
    'RUB' => '$formatted ₽',
    _ => '$formatted $cur',
  };
}

class GiftBackdropPatternOverlay extends StatelessWidget {
  const GiftBackdropPatternOverlay({
    super.key,
    required this.store,
    required this.patternDocId,
    required this.color,
    this.opacity = 0.24,
    this.scatter = true,
    this.fallbackSparkles = true,
  });

  final ChatStore store;
  final int patternDocId;
  final Color color;
  final double opacity;
  final bool scatter;
  final bool fallbackSparkles;

  @override
  Widget build(BuildContext context) {
    return TelegramGiftPatternOverlay(
      store: store,
      patternDocId: patternDocId,
      patternColor: color,
      small: !scatter,
      opacityScale: (opacity / 0.25).clamp(0.2, 2.0),
      showFallbackWhenEmpty: fallbackSparkles,
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({
    required this.palette,
    required this.fontFamily,
    required this.text,
  });

  final ExteraPalette palette;
  final String fontFamily;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: palette.danger.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: <Widget>[
          SolarIcon('info', size: 16, color: palette.danger),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                color: palette.danger,
                fontSize: 12.2,
                fontWeight: FontWeight.w500,
                fontFamily: fontFamily,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
            ),
          ),
        ],
      ),
    );
  }
}



class _UniqueGiftValueDialogBody extends StatefulWidget {
  const _UniqueGiftValueDialogBody({
    required this.store,
    required this.palette,
    required this.fontFamily,
    required this.gift,
    required this.effectivePeerId,
    required this.onOpenTelegramResale,
    required this.onClose,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final String fontFamily;
  final StarGiftItem gift;
  final int effectivePeerId;
  final VoidCallback onOpenTelegramResale;
  final VoidCallback onClose;

  @override
  State<_UniqueGiftValueDialogBody> createState() =>
      _UniqueGiftValueDialogBodyState();
}

class _UniqueGiftValueDialogBodyState
    extends State<_UniqueGiftValueDialogBody> {
  String? _activeHelpKey;

  String _formatPercentDelta(int initialPrice, int lastPrice) {
    if (initialPrice <= 0 || lastPrice <= 0) {
      return '';
    }
    final pct = ((lastPrice - initialPrice) * 100.0) / initialPrice;
    final rounded = pct.abs() >= 10
        ? '${pct.round()}'
        : pct.toStringAsFixed(pct.truncateToDouble() == pct ? 0 : 1);
    return pct > 0 ? '+$rounded%' : '$rounded%';
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final ff = widget.fontFamily;
    final gift = widget.gift;
    final animateGift = widget.store.coreSettings
        .isAnimationEnabled(PowerSavingBits.stickersPanel);

    return ValueListenableBuilder<int>(
      valueListenable: widget.store.uniqueGiftValueTick,
      builder: (context, _, __) {
        final info = gift.slug.isNotEmpty
            ? widget.store.uniqueGiftValueFor(gift.slug)
            : null;
        final currency = (info != null && info.currency.isNotEmpty)
            ? info.currency
            : gift.valueCurrency;
        final pillAmount = (info != null && info.valuePrice > 0)
            ? info.valuePrice
            : ((info != null && info.averagePrice > 0)
                ? info.averagePrice
                : (gift.valueAmount > 0
                    ? gift.valueAmount
                    : gift.valueAverageAmount));
        final pillText = pillAmount > 0
            ? formatGiftCurrencyValue(pillAmount, currency)
            : (gift.stars > 0
                ? '${_StarGiftDetailDialogState._formatCount(gift.stars)} Stars'
                : 'N/A');

        final minAmount = (info != null && info.minimumPrice > 0)
            ? info.minimumPrice
            : gift.valueFloorAmount;
        final avgAmount = (info != null && info.averagePrice > 0)
            ? info.averagePrice
            : gift.valueAverageAmount;
        final minStr = minAmount > 0
            ? formatGiftCurrencyValue(minAmount, currency)
            : '';
        final avgStr = avgAmount > 0
            ? formatGiftCurrencyValue(avgAmount, currency)
            : '';

        final initialSaleStr = info != null && info.initialSaleDate > 0
            ? _StarGiftDetailDialogState._formatDateTime(info.initialSaleDate)
            : '';
        final lastSaleStr = info != null && info.lastSaleDate > 0
            ? _StarGiftDetailDialogState._formatDateTime(info.lastSaleDate)
            : '';
        final initialFiatStr = info != null && info.initialSalePrice > 0
            ? formatGiftCurrencyValue(info.initialSalePrice, currency)
            : '';
        final lastFiatStr = info != null && info.lastSalePrice > 0
            ? formatGiftCurrencyValue(info.lastSalePrice, currency)
            : '';
        final lastDeltaStr = info != null
            ? _formatPercentDelta(info.initialSalePrice, info.lastSalePrice)
            : '';

        final rows = <Widget>[
          if (initialSaleStr.isNotEmpty)
            _TraitRow(
              palette: p,
              fontFamily: ff,
              label: 'Initial Sale',
              value: initialSaleStr,
            ),
          if (info != null &&
              (info.initialPriceStars > 0 || initialFiatStr.isNotEmpty))
            _TraitRow(
              palette: p,
              fontFamily: ff,
              label: 'Initial Price',
              leadingWidget: info.initialPriceStars > 0
                  ? const Padding(
                      padding: EdgeInsets.only(right: 5),
                      child: SolarIcon('star', size: 15, color: _kStarGold),
                    )
                  : null,
              value: info.initialPriceStars > 0
                  ? (initialFiatStr.isNotEmpty
                      ? '${_StarGiftDetailDialogState._formatCount(info.initialPriceStars)} (~$initialFiatStr)'
                      : _StarGiftDetailDialogState._formatCount(
                          info.initialPriceStars,
                        ))
                  : initialFiatStr,
            ),
          if (lastSaleStr.isNotEmpty)
            _TraitRow(
              palette: p,
              fontFamily: ff,
              label: 'Last Sale',
              value: lastSaleStr,
            ),
          if (lastFiatStr.isNotEmpty)
            _TraitRow(
              palette: p,
              fontFamily: ff,
              label: 'Last Price',
              value: lastFiatStr,
              rarityText: lastDeltaStr,
              rarityColor: lastDeltaStr.startsWith('-')
                  ? p.danger
                  : const Color(0xFF2EA44F),
            ),
          if (minStr.isNotEmpty)
            _TraitRow(
              palette: p,
              fontFamily: ff,
              label: 'Minimum Price',
              value: minStr,
              trailingHelpTap: () => setState(() {
                _activeHelpKey = _activeHelpKey == 'min' ? null : 'min';
              }),
            ),
          if (avgStr.isNotEmpty)
            _TraitRow(
              palette: p,
              fontFamily: ff,
              label: 'Average Price',
              value: avgStr,
              trailingHelpTap: () => setState(() {
                _activeHelpKey = _activeHelpKey == 'avg' ? null : 'avg';
              }),
            ),
        ];

        final helpText = switch (_activeHelpKey) {
          'min' =>
            '$minStr is the floor price for ${gift.title} gifts listed on Telegram and Fragment.',
          'avg' =>
            '$avgStr is the average sale price of ${gift.title} gifts on Telegram and Fragment over the past month.',
          _ => '',
        };

        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Center(
                child: SizedBox(
                  width: 116,
                  height: 116,
                  child: _GiftArtPreview(
                    store: widget.store,
                    streamKey: 'gift_value_info:${gift.slug}:${gift.docId}',
                    docId: gift.docId,
                    size: 116,
                    animate: animateGift,
                    fallbackColor: _kStarGold,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF2A82F0),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    pillText,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 17.0,
                      fontWeight: FontWeight.w700,
                      height: 1.15,
                      fontFamily: ff,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Text.rich(
                TextSpan(
                  style: TextStyle(
                    color: p.textSecondary,
                    fontSize: 13.0,
                    height: 1.38,
                    fontFamily: ff,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                  children: <InlineSpan>[
                    const TextSpan(text: 'The average sale price of '),
                    TextSpan(
                      text: gift.title,
                      style: TextStyle(
                        color: p.textPrimary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const TextSpan(
                      text:
                          ' gifts on Telegram and Fragment over the past month.',
                    ),
                  ],
                ),
                textAlign: TextAlign.center,
              ),
              if (rows.isNotEmpty) ...<Widget>[
                const SizedBox(height: 16),
                Container(
                  decoration: BoxDecoration(
                    color: p.settingsCard,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: p.divider.withValues(alpha: 0.72),
                      width: 1.0,
                    ),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    children: <Widget>[
                      for (var i = 0; i < rows.length; i++) ...<Widget>[
                        if (i > 0)
                          Container(
                            height: 1.0,
                            color: p.divider.withValues(alpha: 0.65),
                          ),
                        rows[i],
                      ],
                    ],
                  ),
                ),
              ] else if (info == null && gift.slug.isNotEmpty) ...<Widget>[
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: p.settingsCard,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: p.divider.withValues(alpha: 0.72),
                      width: 1.0,
                    ),
                  ),
                  child: Text(
                    'Loading market breakdown...',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: p.textSecondary,
                      fontSize: 12.8,
                      fontFamily: ff,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                  ),
                ),
              ],
              if (helpText.isNotEmpty) ...<Widget>[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: p.accentSoft,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    helpText,
                    style: TextStyle(
                      color: p.textPrimary,
                      fontSize: 12.2,
                      height: 1.35,
                      fontFamily: ff,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                  ),
                ),
              ],
              if (info != null && info.hasError) ...<Widget>[
                const SizedBox(height: 10),
                _ErrorBanner(
                  palette: p,
                  fontFamily: ff,
                  text: info.error,
                ),
              ],
              if (info != null &&
                  (info.forSaleOnTelegram > 0 ||
                      info.forSaleOnFragment > 0)) ...<Widget>[
                const SizedBox(height: 14),
                if (info.forSaleOnTelegram > 0)
                  _buildAvailabilityLink(
                    p,
                    ff,
                    gift,
                    count: info.forSaleOnTelegram,
                    platform: 'Telegram',
                    onTap: widget.onOpenTelegramResale,
                  ),
                if (info.forSaleOnFragment > 0) ...<Widget>[
                  if (info.forSaleOnTelegram > 0) const SizedBox(height: 6),
                  _buildAvailabilityLink(
                    p,
                    ff,
                    gift,
                    count: info.forSaleOnFragment,
                    platform: 'Fragment',
                    onTap: () {
                      final url = info.fragmentUrl.isNotEmpty
                          ? info.fragmentUrl
                          : 'https://fragment.com/gifts';
                      unawaited(openExternalUrl(url));
                    },
                  ),
                ],
              ],
              const SizedBox(height: 16),
              ExteraPrimaryButton(
                palette: p,
                fontFamily: ff,
                radius: 24,
                height: 44,
                label: 'OK',
                onTap: widget.onClose,
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildAvailabilityLink(
    ExteraPalette p,
    String fontFamily,
    StarGiftItem gift, {
    required int count,
    required String platform,
    required VoidCallback onTap,
  }) {
    final countStr = _StarGiftDetailDialogState._formatCount(count);
    return Center(
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: <Widget>[
                Text(
                  '$countStr ',
                  style: TextStyle(
                    color: p.accent,
                    fontSize: 13.0,
                    fontWeight: FontWeight.w500,
                    fontFamily: fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
                TelegramGiftStickerThumb(
                  store: widget.store,
                  docId: gift.docId,
                  size: 20,
                  animate: false,
                  streamKey: 'value_thumb_${gift.docId}_$platform',
                ),
                Text(
                  ' for sale on $platform >',
                  style: TextStyle(
                    color: p.accent,
                    fontSize: 13.0,
                    fontWeight: FontWeight.w500,
                    fontFamily: fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CraftGiftGridTile extends StatefulWidget {
  const _CraftGiftGridTile({
    required this.store,
    required this.palette,
    required this.gift,
    required this.selected,
    required this.disabled,
    required this.animate,
    required this.fontFamily,
    required this.onTap,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final StarGiftItem gift;
  final bool selected;
  final bool disabled;
  final bool animate;
  final String fontFamily;
  final VoidCallback onTap;

  @override
  State<_CraftGiftGridTile> createState() => _CraftGiftGridTileState();
}

class _CraftGiftGridTileState extends State<_CraftGiftGridTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final g = widget.gift;
    final numVal = g.num > 0 ? g.num : g.number;
    final hasBackdrop = g.isUnique &&
        (g.backdropCenterColor != 0 ||
            g.backdropEdgeColor != 0 ||
            g.backdropCenter != 0 ||
            g.backdropEdge != 0);
    final centerColor = hasBackdrop
        ? _StarGiftDetailDialogState._resolveColor(
            g.backdropCenterColor != 0
                ? g.backdropCenterColor
                : (g.backdropCenter != 0 ? g.backdropCenter : g.backdropEdge),
          )
        : p.settingsCard;
    final edgeColor = hasBackdrop
        ? _StarGiftDetailDialogState._resolveColor(
            g.backdropEdgeColor != 0
                ? g.backdropEdgeColor
                : (g.backdropEdge != 0 ? g.backdropEdge : g.backdropCenter),
          )
        : p.settingsCard;
    final patternColor = g.backdropPattern != 0
        ? _StarGiftDetailDialogState._resolveColor(g.backdropPattern)
        : Colors.white;

    return RepaintBoundary(
      child: MouseRegion(
        cursor: widget.disabled
            ? SystemMouseCursors.basic
            : SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.disabled ? null : widget.onTap,
          child: Opacity(
            opacity: widget.disabled ? 0.50 : 1.0,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  gradient: hasBackdrop
                      ? RadialGradient(
                          center: Alignment.center,
                          radius: 0.95,
                          colors: <Color>[centerColor, edgeColor],
                        )
                      : null,
                  color: hasBackdrop ? null : p.settingsCard,
                  border: widget.selected
                      ? Border.all(color: p.accent, width: 2.0)
                      : null,
                ),
                child: Stack(
                  children: <Widget>[
                    if (g.patternDocId != 0)
                      Positioned.fill(
                        child: TelegramGiftPatternOverlay(
                          store: widget.store,
                          patternDocId: g.patternDocId,
                          patternColor: patternColor,
                          small: true,
                          opacityScale: 0.90,
                        ),
                      ),
                    if (hasBackdrop && _hovered && widget.animate)
                      const Positioned.fill(
                        child: GiftSheenOverlay(enabled: true, opacity: 0.14),
                      ),
                    Padding(
                      padding: const EdgeInsets.all(8),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: <Widget>[
                          Expanded(
                            child: Center(
                              child: TelegramGiftStickerThumb(
                                store: widget.store,
                                docId: g.docId,
                                size: 60,
                                animate: widget.animate && _hovered,
                                streamKey:
                                    'craft_tile:${g.savedId.isNotEmpty ? g.savedId : g.docId}',
                                fallbackColor: hasBackdrop
                                    ? Colors.white
                                    : _kStarGold,
                              ),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            numVal > 0
                                ? '${g.title} #$numVal'
                                : g.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: hasBackdrop ? Colors.white : p.textPrimary,
                              fontSize: 10.6,
                              fontWeight: FontWeight.w600,
                              fontFamily: widget.fontFamily,
                              fontFamilyFallback:
                                  ExteraTypography.fallbackChain,
                            ),
                          ),
                          if (g.craftChancePermille > 0) ...<Widget>[
                            const SizedBox(height: 2),
                            Text(
                              '+${(g.craftChancePermille / 10.0).toStringAsFixed(1)}%',
                              style: TextStyle(
                                color: _kStarGold,
                                fontSize: 10.0,
                                fontWeight: FontWeight.w700,
                                fontFamily: widget.fontFamily,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (widget.selected)
                      Positioned(
                        top: 6,
                        right: 6,
                        child: Container(
                          width: 20,
                          height: 20,
                          decoration: BoxDecoration(
                            color: p.accent,
                            shape: BoxShape.circle,
                          ),
                          alignment: Alignment.center,
                          child: const SolarIcon(
                            'check',
                            size: 12,
                            color: Colors.white,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
