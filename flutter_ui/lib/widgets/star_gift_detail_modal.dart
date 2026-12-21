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
  });

  final ChatStore store;
  final StarGiftItem initialGift;
  final int peerId;
  final bool isOwner;

  @override
  State<_StarGiftDetailDialog> createState() => _StarGiftDetailDialogState();
}

class _StarGiftDetailDialogState extends State<_StarGiftDetailDialog> {
  final TextEditingController _transferSearchCtrl = TextEditingController();
  final TextEditingController _transferPeerIdCtrl = TextEditingController();
  final TextEditingController _resaleAmountCtrl = TextEditingController();
  final TextEditingController _offerAmountCtrl = TextEditingController();

  _DetailPanel _panel = _DetailPanel.main;
  bool _confirmingConvert = false;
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
        final maxH = math.min(680.0, screenH * 0.90);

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
            constraints: BoxConstraints(maxWidth: 438, maxHeight: maxH),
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
    final titleText = numVal > 0 ? '${gift.title} #$numVal' : gift.title;
    final fgColor = hasBackdrop || p.isDark ? Colors.white : p.textPrimary;
    final subColor = fgColor.withValues(alpha: 0.78);

    void shareGift() {
      if (gift.slug.isNotEmpty) {
        final url = 'https://t.me/nft/${gift.slug}';
        Clipboard.setData(ClipboardData(text: url));
        store.showToast('Link copied: t.me/nft/${gift.slug}');
      } else {
        Clipboard.setData(ClipboardData(text: titleText));
        store.showToast('Gift name copied');
      }
    }

    final heroActions = <({String icon, String label, VoidCallback onTap})>[];
    if (canManage && gift.isUnique) {
      heroActions.add((
        icon: 'forward',
        label: 'Transfer',
        onTap: () => setState(() {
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
          _errorText = '';
          _panel = _DetailPanel.resale;
        }),
      ));
      if (gift.uniqueId != 0) {
        heroActions.add((
          icon: 'emoji_custom',
          label: gift.worn ? 'Unwear' : 'Wear',
          onTap: () {
            store.wearStarGift(gift.worn ? 0 : gift.uniqueId, 'status');
            store.showToast(
              gift.worn ? 'Emoji status cleared' : 'Applied as emoji status',
            );
          },
        ));
      }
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
            _errorText = '';
            _panel = _DetailPanel.offer;
          }),
        ));
      }
      if (gift.slug.isNotEmpty) {
        heroActions.add((
          icon: 'external',
          label: 'Open',
          onTap: () => unawaited(openExternalUrl('https://t.me/nft/${gift.slug}')),
        ));
      }
      heroActions.add((
        icon: 'share',
        label: 'Share',
        onTap: shareGift,
      ));
    }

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
            child: GiftBackdropPatternOverlay(
              store: store,
              patternDocId: gift.patternDocId,
              color: gift.backdropPattern != 0
                  ? _resolveColor(gift.backdropPattern)
                  : fgColor,
              opacity: gift.patternDocId != 0 ? 0.28 : 0.09,
              scatter: true,
              fallbackSparkles: true,
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
            child: Column(
              children: <Widget>[
                const SizedBox(height: 24),
                SizedBox(
                  width: 118,
                  height: 118,
                  child: _GiftArtPreview(
                    store: store,
                    streamKey:
                        'gift_detail_hero:${gift.savedId.isNotEmpty ? gift.savedId : gift.slug}:${gift.docId}',
                    docId: gift.docId,
                    size: 110,
                    animate: animateGift,
                    fallbackColor: hasBackdrop ? Colors.white : _kStarGold,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  titleText,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: fgColor,
                    fontSize: 20.0,
                    fontWeight: FontWeight.w700,
                    fontFamily: fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
                if (gift.isUnique || gift.availabilityTotal > 0) ...<Widget>[
                  const SizedBox(height: 3),
                  Text(
                    [
                      if (gift.isUnique) 'Unique Collectible',
                      if (gift.availabilityTotal > 0)
                        '${_formatCount(gift.availabilityIssued > 0 ? gift.availabilityIssued : gift.availabilityTotal - gift.limitedLeft)} of ${_formatCount(gift.availabilityTotal)}',
                    ].join(' · '),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: subColor,
                      fontSize: 12.2,
                      fontWeight: FontWeight.w500,
                      fontFamily: fontFamily,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                  ),
                ],
                if (gift.resaleStars > 0 || gift.resaleNanoTon > 0) ...<Widget>[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.28),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      [
                        'On Resale',
                        if (gift.resaleStars > 0)
                          '${_formatCount(gift.resaleStars)} Stars',
                        if (gift.resaleNanoTon > 0)
                          '${_formatTon(gift.resaleNanoTon)} TON',
                      ].join(' · '),
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        fontFamily: fontFamily,
                      ),
                    ),
                  ),
                ],
                if (heroActions.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 16),
                  Row(
                    children: <Widget>[
                      for (var i = 0; i < heroActions.length; i++) ...<Widget>[
                        if (i > 0) const SizedBox(width: 8),
                        Expanded(
                          child: _HeroGlassPillButton(
                            icon: heroActions[i].icon,
                            label: heroActions[i].label,
                            fgColor: fgColor,
                            bgColor: fgColor.withValues(alpha: 0.14),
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
            child: _CircleFloatingBtn(
              icon: 'close',
              tooltip: 'Close',
              bg: Colors.black.withValues(alpha: 0.26),
              fg: Colors.white,
              onTap: () => Navigator.of(context).pop(),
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

    final attributeRows = <Widget>[
      if (ownerLabel.isNotEmpty)
        _TraitRow(
          palette: p,
          fontFamily: fontFamily,
          label: 'Owner',
          value: ownerLabel,
          ownerPeerId: gift.ownerPeerId,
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
          rarityText: modelRarity,
          rarityColor: modelRarityColor,
        ),
      if (gift.backdropName.isNotEmpty)
        _TraitRow(
          palette: p,
          fontFamily: fontFamily,
          label: 'Backdrop',
          value: gift.backdropName,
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
          rarityText: patternRarity,
          rarityColor: patternRarityColor,
        ),
      if (gift.availabilityTotal > 0)
        _TraitRow(
          palette: p,
          fontFamily: fontFamily,
          label: 'Quantity',
          value:
              '${_formatCount(issuedCount)} / ${_formatCount(gift.availabilityTotal)}',
        ),
      if (giftCollectionTitles.isNotEmpty || (canManage && collections.isNotEmpty))
        _TraitRow(
          palette: p,
          fontFamily: fontFamily,
          label: 'Collection',
          value: giftCollectionTitles.isNotEmpty
              ? giftCollectionTitles.join(', ')
              : 'None',
          onTap: canManage
              ? () => setState(() {
                    _errorText = '';
                    _panel = _DetailPanel.collections;
                  })
              : null,
        ),
      if (valueText.isNotEmpty)
        _TraitRow(
          palette: p,
          fontFamily: fontFamily,
          label: 'Value',
          value: valueText,
          subtitle: valueSubParts.join(' · '),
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
      if (gift.pinned || gift.hidden || gift.worn)
        _TraitRow(
          palette: p,
          fontFamily: fontFamily,
          label: 'Status',
          value: [
            if (gift.worn) 'Worn',
            if (gift.hidden) 'Hidden from Profile' else if (gift.pinned) 'Pinned on Profile',
          ].join(' · '),
        ),
      if (gift.message.trim().isNotEmpty)
        ExteraSettingsRow(
          palette: p,
          fontFamily: fontFamily,
          title: 'Message',
          subtitle: gift.message.trim(),
          minHeight: 44,
        ),
    ];

    final linkRows = <Widget>[
      if (gift.slug.isNotEmpty) ...<Widget>[
        _TraitRow(
          palette: p,
          fontFamily: fontFamily,
          label: 'Telegram',
          value: 't.me/nft/${gift.slug}',
          onTap: () => unawaited(
            openExternalUrl('https://t.me/nft/${gift.slug}'),
          ),
        ),
        _TraitRow(
          palette: p,
          fontFamily: fontFamily,
          label: 'Fragment',
          value: 'fragment.com/gift/${gift.slug}',
          onTap: () => unawaited(
            openExternalUrl('https://fragment.com/gift/${gift.slug}'),
          ),
        ),
      ],
      if (gift.giftAddress.isNotEmpty)
        _TraitRow(
          palette: p,
          fontFamily: fontFamily,
          label: 'TON Explorer',
          value: _shortAddress(gift.giftAddress),
          onTap: () => unawaited(
            openExternalUrl('https://tonviewer.com/${gift.giftAddress}'),
          ),
        ),
    ];

    return SingleChildScrollView(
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
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                if (attributeRows.isNotEmpty)
                  ExteraSectionCard(
                    palette: p,
                    margin: EdgeInsets.zero,
                    radius: 20,
                    showDividers: config.dividerStyle == DividerStyle.line,
                    dividerIndent: 16,
                    children: attributeRows,
                  ),
                if (linkRows.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 10),
                  ExteraSectionCard(
                    palette: p,
                    margin: EdgeInsets.zero,
                    radius: 20,
                    showDividers: config.dividerStyle == DividerStyle.line,
                    dividerIndent: 16,
                    children: linkRows,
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
                if (canOffer) ...<Widget>[
                  const SizedBox(height: 10),
                  ExteraPrimaryButton(
                    palette: p,
                    fontFamily: fontFamily,
                    radius: 999,
                    icon: 'filter_trade',
                    label: 'Make an Offer',
                    onTap: () => setState(() {
                      _errorText = '';
                      _panel = _DetailPanel.offer;
                    }),
                  ),
                ],
                if (canUpgrade) ...<Widget>[
                  const SizedBox(height: 10),
                  ExteraPrimaryButton(
                    palette: p,
                    fontFamily: fontFamily,
                    radius: 999,
                    icon: 'settings_premium',
                    label: gift.upgradeStars > 0
                        ? 'Upgrade to Unique (${_formatCount(gift.upgradeStars)} Stars)'
                        : 'Upgrade to Unique NFT',
                    onTap: () {
                      store.loadStarGiftUpgradePreview(gift.id);
                      setState(() {
                        _errorText = '';
                        _panel = _DetailPanel.upgrade;
                      });
                    },
                  ),
                ],
                if (canManage && gift.isUnique) ...<Widget>[
                  if (gift.uniqueId != 0) ...<Widget>[
                    const SizedBox(height: 10),
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: ExteraTonalButton(
                            palette: p,
                            fontFamily: fontFamily,
                            icon: 'emoji_custom',
                            label: 'Status',
                            onTap: () {
                              store.wearStarGift(gift.uniqueId, 'status');
                              store.showToast('Applied as emoji status');
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: ExteraTonalButton(
                            palette: p,
                            fontFamily: fontFamily,
                            icon: 'palette',
                            label: 'Color',
                            onTap: () {
                              store.wearStarGift(
                                gift.uniqueId,
                                'profile_color',
                              );
                              store.showToast('Applied as profile color');
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: ExteraTonalButton(
                            palette: p,
                            fontFamily: fontFamily,
                            icon: 'check_circle',
                            label: 'Both',
                            onTap: () {
                              store.wearStarGift(gift.uniqueId, 'both');
                              store.showToast('Applied status & color');
                            },
                          ),
                        ),
                      ],
                    ),
                    if (gift.worn) ...<Widget>[
                      const SizedBox(height: 8),
                      ExteraTonalButton(
                        palette: p,
                        fontFamily: fontFamily,
                        icon: 'close',
                        label: 'Unwear Gift',
                        onTap: () {
                          store.wearStarGift(0, 'status');
                          store.showToast('Emoji status cleared');
                        },
                      ),
                    ],
                  ],
                  const SizedBox(height: 8),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: ExteraTonalButton(
                          palette: p,
                          fontFamily: fontFamily,
                          icon: 'filter_money',
                          label: (gift.resaleStars > 0 ||
                                  gift.resaleNanoTon > 0)
                              ? 'Edit Resale'
                              : 'Sell Gift',
                          onTap: () => setState(() {
                            _errorText = '';
                            _panel = _DetailPanel.resale;
                          }),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: ExteraTonalButton(
                          palette: p,
                          fontFamily: fontFamily,
                          icon: 'forward',
                          label: 'Transfer',
                          onTap: () => setState(() {
                            _errorText = '';
                            _panel = _DetailPanel.transfer;
                          }),
                        ),
                      ),
                    ],
                  ),
                ],
                if (canManage) ...<Widget>[
                  if (collections.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 8),
                    ExteraTonalButton(
                      palette: p,
                      fontFamily: fontFamily,
                      icon: 'folder',
                      label: gift.collectionIds.isEmpty
                          ? 'Add to Collection'
                          : 'Manage Collections (${gift.collectionIds.length})',
                      onTap: () => setState(() {
                        _errorText = '';
                        _panel = _DetailPanel.collections;
                      }),
                    ),
                  ],
                  const SizedBox(height: 8),
                  Row(
                    children: <Widget>[
                      if (!gift.hidden) ...<Widget>[
                        Expanded(
                          child: ExteraTonalButton(
                            palette: p,
                            fontFamily: fontFamily,
                            icon: gift.pinned ? 'unpin' : 'pin',
                            label: gift.pinned ? 'Unpin' : 'Pin',
                            onTap: () {
                              store.manageStarGift(
                                pid,
                                gift.savedId,
                                gift.pinned ? 'unpin' : 'pin',
                              );
                              store.showToast(
                                gift.pinned ? 'Gift unpinned' : 'Gift pinned',
                              );
                              Navigator.of(context).pop();
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                      ],
                      Expanded(
                        child: ExteraTonalButton(
                          palette: p,
                          fontFamily: fontFamily,
                          icon: (gift.hidden || gift.canSave || !gift.saved)
                              ? 'eye'
                              : 'eye_off',
                          label: (gift.hidden || gift.canSave || !gift.saved)
                              ? 'Show on Profile'
                              : 'Hide',
                          onTap: () {
                            final showOnProfile =
                                gift.hidden || gift.canSave || !gift.saved;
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
                        ),
                      ),
                    ],
                  ),
                  if (gift.canConvert && !gift.isUnique) ...<Widget>[
                    const SizedBox(height: 8),
                    ExteraDangerButton(
                      palette: p,
                      fontFamily: fontFamily,
                      icon: 'star',
                      label: _confirmingConvert
                          ? 'Confirm Convert to Stars'
                          : (gift.stars > 0
                              ? 'Convert to ${_formatCount(gift.stars)} Stars'
                              : 'Convert to Stars'),
                      onTap: () {
                        if (!_confirmingConvert) {
                          setState(() => _confirmingConvert = true);
                          return;
                        }
                        store.manageStarGift(pid, gift.savedId, 'convert');
                        store.showToast('Converting gift to Stars...');
                        Navigator.of(context).pop();
                      },
                    ),
                  ],
                ],
              ],
            ),
          ),
        ],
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
  final ChatStore? store;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final pillColor = rarityColor ?? _kTonBlue;
    final row = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
      child: Row(
        children: <Widget>[
          Text(
            label,
            style: TextStyle(
              color: p.textSecondary,
              fontSize: 13.5,
              fontFamily: fontFamily,
              fontFamilyFallback: ExteraTypography.fallbackChain,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: <Widget>[
                    if (ownerPeerId != 0 && store != null) ...<Widget>[
                      ValueListenableBuilder<int>(
                        valueListenable: store!.avatarNotifier(ownerPeerId),
                        builder: (context, _, __) {
                          return PeerAvatar(
                            size: 20,
                            colorIndex: ownerPeerId % 7,
                            initials: value.isNotEmpty
                                ? value.characters.first.toUpperCase()
                                : '?',
                            imageBytes: store!.avatarFor(ownerPeerId),
                            avatarCorners: 10,
                          );
                        },
                      ),
                      const SizedBox(width: 6),
                    ],
                    if (swatchColor != null) ...<Widget>[
                      Container(
                        width: 13,
                        height: 13,
                        decoration: BoxDecoration(
                          color: swatchColor,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                    ],
                    Flexible(
                      child: Text(
                        value,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.right,
                        style: TextStyle(
                          color: onTap != null ? p.accent : p.textPrimary,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w500,
                          fontFamily: fontFamily,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
                      ),
                    ),
                    if (rarityText.isNotEmpty) ...<Widget>[
                      const SizedBox(width: 7),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: pillColor.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          rarityText,
                          style: TextStyle(
                            color: pillColor,
                            fontSize: 11.0,
                            fontWeight: FontWeight.w600,
                            fontFamily: fontFamily,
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
                    textAlign: TextAlign.right,
                    style: TextStyle(
                      color: p.textSecondary,
                      fontSize: 11.4,
                      fontFamily: fontFamily,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                  ),
                ],
              ],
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
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          decoration: BoxDecoration(
            color: _hovered
                ? widget.fgColor.withValues(alpha: 0.22)
                : widget.bgColor,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              SolarIcon(widget.icon, size: 19, color: widget.fgColor),
              const SizedBox(height: 4),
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

class GiftBackdropPatternOverlay extends StatefulWidget {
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
  State<GiftBackdropPatternOverlay> createState() =>
      _GiftBackdropPatternOverlayState();
}

class _GiftBackdropPatternOverlayState
    extends State<GiftBackdropPatternOverlay> {
  static const List<({double fx, double fy, double size, double alpha, double angle})>
      _scatterSlots = <({double fx, double fy, double size, double alpha, double angle})>[
    (fx: 0.12, fy: 0.18, size: 18, alpha: 0.85, angle: -0.22),
    (fx: 0.28, fy: 0.12, size: 15, alpha: 0.72, angle: 0.18),
    (fx: 0.72, fy: 0.12, size: 15, alpha: 0.72, angle: -0.18),
    (fx: 0.88, fy: 0.19, size: 18, alpha: 0.85, angle: 0.24),
    (fx: 0.08, fy: 0.44, size: 17, alpha: 0.78, angle: 0.16),
    (fx: 0.23, fy: 0.36, size: 14, alpha: 0.58, angle: -0.20),
    (fx: 0.77, fy: 0.36, size: 14, alpha: 0.58, angle: 0.20),
    (fx: 0.92, fy: 0.45, size: 17, alpha: 0.78, angle: -0.16),
    (fx: 0.14, fy: 0.72, size: 16, alpha: 0.68, angle: 0.26),
    (fx: 0.86, fy: 0.72, size: 16, alpha: 0.68, angle: -0.24),
    (fx: 0.31, fy: 0.84, size: 13, alpha: 0.52, angle: -0.14),
    (fx: 0.69, fy: 0.84, size: 13, alpha: 0.52, angle: 0.14),
  ];

  @override
  void initState() {
    super.initState();
    if (widget.patternDocId != 0) {
      widget.store.ensureDocThumbById(widget.patternDocId);
    }
  }

  @override
  void didUpdateWidget(covariant GiftBackdropPatternOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.patternDocId != 0 &&
        (oldWidget.store != widget.store ||
            oldWidget.patternDocId != widget.patternDocId)) {
      widget.store.ensureDocThumbById(widget.patternDocId);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.patternDocId == 0) {
      if (!widget.fallbackSparkles) {
        return const SizedBox.shrink();
      }
      return IgnorePointer(
        child: CustomPaint(
          painter: _BackdropPatternPainter(
            color: widget.color.withValues(alpha: widget.opacity),
          ),
        ),
      );
    }
    return IgnorePointer(
      child: ValueListenableBuilder<int>(
        valueListenable: widget.store.docThumbByIdNotifier(widget.patternDocId),
        builder: (context, _, __) {
          final thumb = widget.store.docThumbById(widget.patternDocId);
          if (thumb == null) {
            return const SizedBox.shrink();
          }
          return LayoutBuilder(
            builder: (context, constraints) {
              final w = constraints.maxWidth;
              final h = constraints.maxHeight;
              if (!w.isFinite || !h.isFinite || w <= 0 || h <= 0) {
                return const SizedBox.shrink();
              }
              if (widget.scatter) {
                final scale = (math.min(w, h) / 140.0).clamp(0.55, 1.35);
                return Stack(
                  fit: StackFit.expand,
                  clipBehavior: Clip.hardEdge,
                  children: <Widget>[
                    for (final slot in _scatterSlots)
                      Positioned(
                        left: (w * slot.fx) - (slot.size * scale / 2),
                        top: (h * slot.fy) - (slot.size * scale / 2),
                        child: Transform.rotate(
                          angle: slot.angle,
                          child: Image.memory(
                            thumb,
                            width: slot.size * scale,
                            height: slot.size * scale,
                            cacheWidth: 64,
                            cacheHeight: 64,
                            color: widget.color.withValues(
                              alpha: (widget.opacity * slot.alpha).clamp(0.0, 1.0),
                            ),
                            colorBlendMode: BlendMode.srcIn,
                            fit: BoxFit.contain,
                            gaplessPlayback: true,
                          ),
                        ),
                      ),
                  ],
                );
              }
              const step = 28.0;
              const glyphSize = 15.0;
              final cols = (w / step).ceil() + 1;
              final rows = (h / step).ceil() + 1;
              final tint = widget.color.withValues(alpha: widget.opacity);
              return Stack(
                fit: StackFit.expand,
                clipBehavior: Clip.hardEdge,
                children: <Widget>[
                  for (var r = 0; r < rows; r++)
                    for (var c = 0; c < cols; c++)
                      Positioned(
                        left: c * step + (r.isOdd ? step * 0.5 : 0.0) - 4.0,
                        top: r * step - 4.0,
                        child: Transform.rotate(
                          angle: ((r + c).isEven ? -0.18 : 0.18),
                          child: Image.memory(
                            thumb,
                            width: glyphSize,
                            height: glyphSize,
                            cacheWidth: 48,
                            cacheHeight: 48,
                            color: tint,
                            colorBlendMode: BlendMode.srcIn,
                            fit: BoxFit.contain,
                            gaplessPlayback: true,
                          ),
                        ),
                      ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}

class _BackdropPatternPainter extends CustomPainter {
  const _BackdropPatternPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width * 0.5;
    final cy = size.height * 0.34;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    const rings = <({double rx, double ry, int count, double baseAngle, double r})>[
      (rx: 78, ry: 58, count: 6, baseAngle: 0.25, r: 6.5),
      (rx: 132, ry: 92, count: 10, baseAngle: 0.55, r: 7.5),
      (rx: 184, ry: 122, count: 12, baseAngle: 0.12, r: 6.0),
    ];

    for (final ring in rings) {
      for (var i = 0; i < ring.count; i++) {
        final angle = ring.baseAngle + (i * math.pi * 2 / ring.count);
        final x = cx + math.cos(angle) * ring.rx;
        final y = cy + math.sin(angle) * ring.ry;
        if (y < 10 || y > size.height - 16) continue;
        final r = ring.r;
        final path = Path()
          ..moveTo(x, y - r)
          ..quadraticBezierTo(x + r * 0.2, y - r * 0.2, x + r, y)
          ..quadraticBezierTo(x + r * 0.2, y + r * 0.2, x, y + r)
          ..quadraticBezierTo(x - r * 0.2, y + r * 0.2, x - r, y)
          ..quadraticBezierTo(x - r * 0.2, y - r * 0.2, x, y - r)
          ..close();
        canvas.drawPath(path, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _BackdropPatternPainter oldDelegate) =>
      oldDelegate.color != color;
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

