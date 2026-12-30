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

part 'star_gift_detail_parts/star_gift_detail_hero_regular.dart';
part 'star_gift_detail_parts/star_gift_detail_main_view.dart';
part 'star_gift_detail_parts/star_gift_detail_dialogs.dart';
part 'star_gift_detail_parts/star_gift_detail_upgrade_transfer.dart';
part 'star_gift_detail_parts/star_gift_detail_resale_craft.dart';
part 'star_gift_detail_parts/star_gift_detail_widgets.dart';
part 'star_gift_detail_parts/star_gift_detail_value_and_craft_tiles.dart';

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
  final GlobalKey _dialogCardKey = GlobalKey();
  final GlobalKey _moreBtnKey = GlobalKey();
  final ScrollController _overflowScrollCtrl = ScrollController();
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
    _overflowScrollCtrl.dispose();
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
    final dialogBox =
        _dialogCardKey.currentContext?.findRenderObject() as RenderBox?;
    final dialogRect = (dialogBox != null && dialogBox.hasSize)
        ? (dialogBox.localToGlobal(Offset.zero) & dialogBox.size)
        : null;

    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (ctx) {
        final screen = MediaQuery.sizeOf(ctx);
        const menuW = 224.0;
        const margin = 12.0;
        const bottomReserve = 16.0;
        final boundsLeft = dialogRect != null
            ? math.max(margin, dialogRect.left + margin)
            : margin;
        final boundsRight = dialogRect != null
            ? math.min(screen.width - margin, dialogRect.right - margin)
            : screen.width - margin;
        final boundsTop = dialogRect != null
            ? math.max(margin, dialogRect.top + margin)
            : margin;
        final rawBottom = dialogRect != null
            ? math.min(
                screen.height - margin,
                dialogRect.bottom - bottomReserve,
              )
            : screen.height - margin;
        final boundsBottom = math.max(boundsTop + 80.0, rawBottom);
        final maxMenuH = math.max(60.0, boundsBottom - boundsTop);
        final estH = (items.length * 37.0 + 2.0).clamp(60.0, maxMenuH);
        final left = (btnBottomRight.dx - menuW)
            .clamp(boundsLeft, math.max(boundsLeft, boundsRight - menuW))
            .toDouble();
        final top = btnBottomRight.dy
            .clamp(boundsTop, math.max(boundsTop, boundsBottom - estH))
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
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxHeight: maxMenuH),
                    child: _buildOverflowGlassMenu(
                      p,
                      config,
                      fontFamily,
                      items,
                      maxHeight: maxMenuH,
                      scrollController: _overflowScrollCtrl,
                    ),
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
                    key: _dialogCardKey,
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

  void _setState(VoidCallback fn) => setState(fn);
}
