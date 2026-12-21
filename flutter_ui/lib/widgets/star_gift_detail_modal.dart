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
import 'extera_m3_controls.dart';
import 'gift_visual_helpers.dart';
import 'glass_surface.dart';
import 'peer_avatar.dart';
import 'profile_modal.dart';
import 'solar_icon.dart';

const Color _kStarGold = Color(0xFFF5B73E);
const Color _kTonBlue = Color(0xFF3390EC);

enum _DetailPanel {
  main,
  upgrade,
  transfer,
  resale,
  offer,
  collections,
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
  bool _moreMenuOpen = false;
  bool _keepOriginalDetails = true;
  bool _upgradePayStars = true;
  bool _transferPayStars = true;
  bool _resaleIsTon = false;
  bool _offerIsTon = false;
  int _offerDurationSec = 86400;
  int _selectedTransferPeerId = 0;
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
    if (widget.isOwner && _effectivePeerId != 0) {
      widget.store.starGiftCollectionsAction(<String, dynamic>{
        'action': 'load',
        'peerId': _effectivePeerId.toString(),
      });
    }
    if (widget.initialGift.resaleNanoTon > 0 && widget.initialGift.resaleStars <= 0) {
      _resaleIsTon = true;
      _resaleAmountCtrl.text = _formatTon(widget.initialGift.resaleNanoTon);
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
    widget.store.starGiftActionNotifier.removeListener(_onGiftAction);
    _transferSearchCtrl.dispose();
    _transferPeerIdCtrl.dispose();
    _resaleAmountCtrl.dispose();
    _offerAmountCtrl.dispose();
    super.dispose();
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
    setState(() {
      _busy = false;
      if (ok) {
        _errorText = '';
        if (_panel == _DetailPanel.upgrade ||
            _panel == _DetailPanel.transfer ||
            _panel == _DetailPanel.resale ||
            _panel == _DetailPanel.offer) {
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

  static String _formatCount(int value) {
    final s = value.abs().toString();
    final buf = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) {
        buf.write(',');
      }
      buf.write(s[i]);
    }
    return value < 0 ? '-${buf.toString()}' : buf.toString();
  }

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
    if (trimmed.length <= 14) {
      return trimmed;
    }
    return '${trimmed.substring(0, 6)}...${trimmed.substring(trimmed.length - 5)}';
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
          _DetailPanel.main => '',
        };

        return Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: const EdgeInsets.all(20),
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
                          padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
                          child: Row(
                            children: <Widget>[
                              _CircleFloatingBtn(
                                icon: 'back',
                                tooltip: 'Back',
                                bg: p.settingsCard,
                                fg: p.textPrimary,
                                onTap: () => setState(() {
                                  _panel = _DetailPanel.main;
                                  _errorText = '';
                                }),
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
                                onTap: () => Navigator.of(context).pop(),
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
                            _DetailPanel.collections => _buildCollectionsView(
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
        );
      },
    );
  }

  Widget _buildHeroHeader(
    BuildContext context,
    ChatStore store,
    StarGiftItem gift,
    ExteraPalette p,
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

    final heroActions = <({String icon, String label, VoidCallback onTap})>[];
    if (canManage && gift.isUnique) {
      heroActions.add((
        icon: 'forward',
        label: 'Transfer',
        onTap: () => setState(() {
          _moreMenuOpen = false;
          _errorText = '';
          _panel = _DetailPanel.transfer;
        }),
      ));
      heroActions.add((
        icon: 'filter_money',
        label: (gift.resaleStars > 0 || gift.resaleNanoTon > 0)
            ? 'Resale'
            : 'Sell',
        onTap: () => setState(() {
          _moreMenuOpen = false;
          _errorText = '';
          _panel = _DetailPanel.resale;
        }),
      ));
      heroActions.add((
        icon: 'emoji_custom',
        label: gift.worn ? 'Unwear' : 'Wear',
        onTap: () {
          setState(() => _moreMenuOpen = false);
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
        onTap: shareGift,
      ));
    } else if (canManage) {
      if (canUpgrade) {
        heroActions.add((
          icon: 'settings_premium',
          label: 'Upgrade',
          onTap: () {
            setState(() => _moreMenuOpen = false);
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
          onTap: () {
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
        onTap: shareGift,
      ));
    } else {
      if (canOffer) {
        heroActions.add((
          icon: 'filter_trade',
          label: 'Offer',
          onTap: () => setState(() {
            _moreMenuOpen = false;
            _errorText = '';
            _panel = _DetailPanel.offer;
          }),
        ));
      }
      if (gift.slug.isNotEmpty) {
        heroActions.add((
          icon: 'external',
          label: 'Open',
          onTap: () =>
              unawaited(openExternalUrl('https://t.me/nft/${gift.slug}')),
        ));
      }
      heroActions.add((
        icon: 'share',
        label: 'Share',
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
                    icon: 'more',
                    tooltip: 'More actions',
                    bg: Colors.black.withValues(alpha: 0.26),
                    fg: Colors.white,
                    onTap: () =>
                        setState(() => _moreMenuOpen = !_moreMenuOpen),
                  ),
                  const SizedBox(width: 8),
                ],
                _CircleFloatingBtn(
                  icon: 'close',
                  tooltip: 'Close',
                  bg: Colors.black.withValues(alpha: 0.26),
                  fg: Colors.white,
                  onTap: () => Navigator.of(context).pop(),
                ),
              ],
            ),
          ),
          if (_moreMenuOpen && overflowItems.isNotEmpty)
            Positioned(
              top: 56,
              right: 14,
              child: Container(
                width: 216,
                decoration: BoxDecoration(
                  color: p.settingsCard,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: p.divider.withValues(alpha: 0.6),
                    width: 0.8,
                  ),
                  boxShadow: <BoxShadow>[
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.30),
                      blurRadius: 18,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    for (final item in overflowItems)
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () {
                          setState(() => _moreMenuOpen = false);
                          item.onTap();
                        },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10.5,
                          ),
                          child: Row(
                            children: <Widget>[
                              SolarIcon(
                                item.icon,
                                size: 16,
                                color: item.destructive
                                    ? p.danger
                                    : p.iconPrimary,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  item.label,
                                  style: TextStyle(
                                    color: item.destructive
                                        ? p.danger
                                        : p.textPrimary,
                                    fontSize: 13.0,
                                    fontWeight: FontWeight.w500,
                                    fontFamily: fontFamily,
                                    fontFamilyFallback:
                                        ExteraTypography.fallbackChain,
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
            ),
        ],
      ),
    );
  }

  Widget _buildMainView(
    BuildContext context,
    ChatStore store,
    StarGiftItem gift,
    ExteraPalette p,
    ExteraConfig config,
    String fontFamily,
  ) {
    final sender = gift.anonymous ? 'Anonymous' : gift.fromName;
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

    final modelRarity = giftRarityLabelText(
      gift.modelRarityLabel,
      gift.modelRarity,
    );
    final modelRarityColor = giftRarityColor(
      gift.modelRarityLabel,
      gift.modelRarity,
    );
    final backdropRarity = giftRarityLabelText(
      gift.backdropRarityLabel,
      gift.backdropRarity,
    );
    final backdropRarityColor = giftRarityColor(
      gift.backdropRarityLabel,
      gift.backdropRarity,
    );
    final patternRarity = giftRarityLabelText(
      gift.patternRarityLabel,
      gift.patternRarity,
    );
    final patternRarityColor = giftRarityColor(
      gift.patternRarityLabel,
      gift.patternRarity,
    );
    final ownerLabel = gift.ownerName.isNotEmpty
        ? gift.ownerName
        : (gift.ownerAddress.isNotEmpty
            ? _shortAddress(gift.ownerAddress)
            : (gift.ownerPeerId != 0
                ? 'Peer ${ExteraBadgesService.peerIdToBareId(gift.ownerPeerId)}'
                : ''));
    final valueText = gift.valueAmount > 0
        ? formatGiftCurrencyValue(gift.valueAmount, gift.valueCurrency)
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
    if (canManage && gift.canConvert && !gift.isUnique) {
      overflowItems.add((
        icon: 'star',
        label: gift.stars > 0
            ? 'Convert to ${_formatCount(gift.stars)} Stars'
            : 'Convert to Stars',
        destructive: true,
        onTap: () {
          showExteraDialog<void>(
            context: context,
            builder: (dlgCtx) => Dialog(
              backgroundColor: Colors.transparent,
              insetPadding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 340),
                child: GlassSurface(
                  palette: p,
                  surfaceStyle: config.glassSurfaceStyle,
                  outlineStyle: GlassOutlineStyle.hidden,
                  baseColor: p.settingsCard,
                  borderRadius: BorderRadius.circular(20),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        Text(
                          'Convert Gift',
                          style: TextStyle(
                            color: p.textPrimary,
                            fontSize: 16.5,
                            fontWeight: FontWeight.w600,
                            fontFamily: fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          gift.stars > 0
                              ? 'This gift will be permanently exchanged for ${_formatCount(gift.stars)} Stars.'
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
                                  store.showToast(
                                    'Converting gift to Stars...',
                                  );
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
              ),
            ),
          );
        },
      ));
    }

    final tableRows = <Widget>[
      if (ownerLabel.isNotEmpty)
        _TraitRow(
          palette: p,
          fontFamily: fontFamily,
          label: 'Owner',
          value: ownerLabel,
          ownerPeerId: gift.ownerPeerId,
          isTonWallet: gift.ownerPeerId == 0 && gift.ownerAddress.isNotEmpty,
          store: store,
          onTap: gift.ownerPeerId != 0
              ? () {
                  final targetId = gift.ownerPeerId;
                  Navigator.of(context).pop();
                  showPeerProfileModal(context, store, peerId: targetId);
                }
              : (gift.ownerAddress.isNotEmpty
                  ? () {
                      Clipboard.setData(ClipboardData(text: gift.ownerAddress));
                      store.showToast('Owner address copied');
                    }
                  : null),
        ),
      if (sender.isNotEmpty && (!gift.isUnique || ownerLabel.isEmpty))
        _TraitRow(
          palette: p,
          fontFamily: fontFamily,
          label: 'From',
          value: sender,
          ownerPeerId: !gift.anonymous ? gift.fromPeerId : 0,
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
          valueAccent: true,
          rarityText: modelRarity,
          rarityColor: modelRarityColor,
        ),
      if (gift.backdropName.isNotEmpty)
        _TraitRow(
          palette: p,
          fontFamily: fontFamily,
          label: 'Backdrop',
          value: gift.backdropName,
          valueAccent: true,
          rarityText: backdropRarity,
          rarityColor: backdropRarityColor,
          swatchColor: gift.backdropCenterColor != 0
              ? _resolveColor(gift.backdropCenterColor)
              : (gift.backdropCenter != 0
                  ? _resolveColor(gift.backdropCenter)
                  : null),
        ),
      if (gift.patternName.isNotEmpty)
        _TraitRow(
          palette: p,
          fontFamily: fontFamily,
          label: 'Symbol',
          value: gift.patternName,
          valueAccent: true,
          rarityText: patternRarity,
          rarityColor: patternRarityColor,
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
          actionPillLabel: gift.valueAmount > 0 ? 'Learn more' : '',
          onActionPillTap: gift.valueAmount > 0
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

    final showHiddenFooter =
        canManage && (gift.hidden || gift.canSave || !gift.saved);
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
        if (gift.slug.isNotEmpty) {
          unawaited(openExternalUrl('https://t.me/nft/${gift.slug}'));
        } else {
          store.showToast('Listing link unavailable');
        }
      };
    } else if (showHiddenFooter) {
      footerLabel = 'Show on Profile';
      footerIcon = 'eye';
      footerAction = () {
        store.manageStarGift(pid, gift.savedId, 'save');
        store.showToast('Gift displayed on profile');
        Navigator.of(context).pop();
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
                  fontFamily,
                  canManage: canManage,
                  canOffer: canOffer,
                  canUpgrade: canUpgrade,
                  overflowItems: overflowItems,
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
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
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
          decoration: BoxDecoration(
            color: p.settingsCanvas,
            border: Border(
              top: BorderSide(
                color: p.divider.withValues(alpha: 0.45),
                width: 0.8,
              ),
            ),
          ),
          child: ExteraPrimaryButton(
            palette: p,
            fontFamily: fontFamily,
            radius: 12,
            height: 44,
            icon: footerIcon,
            label: footerLabel,
            onTap: footerAction,
          ),
        ),
      ],
    );
  }

  void _showValueInfoDialog(
    BuildContext context,
    ExteraPalette p,
    ExteraConfig config,
    String fontFamily,
    StarGiftItem gift,
  ) {
    final floorStr = gift.valueFloorAmount > 0
        ? formatGiftCurrencyValue(gift.valueFloorAmount, gift.valueCurrency)
        : '';
    final avgStr = gift.valueAverageAmount > 0
        ? formatGiftCurrencyValue(gift.valueAverageAmount, gift.valueCurrency)
        : '';
    showExteraDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (dlgCtx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 340),
          child: GlassSurface(
            palette: p,
            surfaceStyle: config.glassSurfaceStyle,
            outlineStyle: GlassOutlineStyle.hidden,
            baseColor: p.settingsCard,
            borderRadius: BorderRadius.circular(20),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Text(
                    'Estimated Gift Value',
                    style: TextStyle(
                      color: p.textPrimary,
                      fontSize: 16.5,
                      fontWeight: FontWeight.w600,
                      fontFamily: fontFamily,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Estimates are based on recent Telegram and Fragment marketplace listings for similar gifts.',
                    style: TextStyle(
                      color: p.textSecondary,
                      fontSize: 13.0,
                      height: 1.38,
                      fontFamily: fontFamily,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                  ),
                  if (floorStr.isNotEmpty || avgStr.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: p.settingsCanvas,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          if (floorStr.isNotEmpty)
                            Text(
                              'Floor price: $floorStr',
                              style: TextStyle(
                                color: p.textPrimary,
                                fontSize: 12.6,
                                fontWeight: FontWeight.w500,
                                fontFamily: fontFamily,
                              ),
                            ),
                          if (avgStr.isNotEmpty) ...<Widget>[
                            if (floorStr.isNotEmpty) const SizedBox(height: 4),
                            Text(
                              'Average sale: $avgStr',
                              style: TextStyle(
                                color: p.textPrimary,
                                fontSize: 12.6,
                                fontWeight: FontWeight.w500,
                                fontFamily: fontFamily,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  ExteraPrimaryButton(
                    palette: p,
                    fontFamily: fontFamily,
                    radius: 12,
                    label: 'OK',
                    onTap: () => Navigator.of(dlgCtx).pop(),
                  ),
                ],
              ),
            ),
          ),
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

  Widget _buildResaleView(
    ChatStore store,
    StarGiftItem gift,
    ExteraPalette p,
    ExteraConfig config,
    String fontFamily,
  ) {
    final currentlyListed = gift.resaleStars > 0 || gift.resaleNanoTon > 0;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          ExteraPillSelector<bool>(
            palette: p,
            fontFamily: fontFamily,
            value: _resaleIsTon,
            options: const <({bool value, String label})>[
              (value: false, label: 'Price in Stars'),
              (value: true, label: 'Price in TON'),
            ],
            onChanged: (v) => setState(() => _resaleIsTon = v),
          ),
          const SizedBox(height: 12),
          ExteraTextField(
            controller: _resaleAmountCtrl,
            palette: p,
            fontFamily: fontFamily,
            labelText: _resaleIsTon ? 'Resale Price (TON)' : 'Resale Price (Stars)',
            hintText: _resaleIsTon ? '1.5' : '500',
            prefixIcon: _resaleIsTon ? 'filter_money' : 'star',
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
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
                : (currentlyListed ? 'Update Resale Price' : 'List for Resale'),
            onTap: _busy
                ? null
                : () {
                    final amount = _resaleIsTon
                        ? _parseTonNano(_resaleAmountCtrl.text)
                        : int.tryParse(_resaleAmountCtrl.text.trim());
                    if (amount == null || amount <= 0) {
                      setState(() => _errorText = 'Enter a valid positive price');
                      return;
                    }
                    setState(() {
                      _busy = true;
                      _errorText = '';
                    });
                    store.updateStarGiftPrice(
                      gift.savedId,
                      amount,
                      isTon: _resaleIsTon,
                    );
                  },
          ),
          if (currentlyListed) ...<Widget>[
            const SizedBox(height: 8),
            ExteraDangerButton(
              palette: p,
              fontFamily: fontFamily,
              icon: 'close',
              label: 'Unlist from Resale',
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
    this.isTonWallet = false,
    this.valueAccent = false,
    this.actionPillLabel = '',
    this.onActionPillTap,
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
  final bool isTonWallet;
  final bool valueAccent;
  final String actionPillLabel;
  final VoidCallback? onActionPillTap;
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
    final valueColor = (onTap != null || valueAccent) ? p.accent : p.textPrimary;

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
                      if (ownerPeerId != 0 && store != null) ...<Widget>[
                        PeerAvatar(
                          size: 20,
                          colorIndex: ownerPeerId % 7,
                          initials: value.isNotEmpty
                              ? value.characters.first.toUpperCase()
                              : '?',
                          store: store,
                          peerId: ownerPeerId,
                          avatarCorners: 10,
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
                        child: Text(
                          value,
                          maxLines: maxLines,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.left,
                          style: TextStyle(
                            color: valueColor,
                            fontSize: 13.0,
                            fontWeight: FontWeight.w500,
                            height: 1.28,
                            fontFamily: fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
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
  });

  final String icon;
  final String label;
  final Color fgColor;
  final Color bgColor;
  final String fontFamily;
  final VoidCallback onTap;

  @override
  State<_HeroGlassPillButton> createState() => _HeroGlassPillButtonState();
}

class _HeroGlassPillButtonState extends State<_HeroGlassPillButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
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
              SolarIcon(widget.icon, size: 20, color: widget.fgColor),
              const SizedBox(height: 3.5),
              Text(
                widget.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: widget.fgColor,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w500,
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

class _CircleFloatingBtn extends StatefulWidget {
  const _CircleFloatingBtn({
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

