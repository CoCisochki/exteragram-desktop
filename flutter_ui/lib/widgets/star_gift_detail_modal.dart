import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../kit/extera_kit.dart';
import '../models/chat_models.dart';
import '../state/chat_store.dart';
import '../state/extera_config.dart';
import '../theme/extera_theme.dart';
import '../utils/url_launcher.dart';
import 'animated_media_frame.dart';
import 'extera_m3_controls.dart';
import 'peer_avatar.dart';
import 'solar_icon.dart';

const Color _kStarGold = Color(0xFFF59E0B);
const Color _kTonBlue = Color(0xFF0098EA);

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
    final config = store.config;
    final duration = Material3Tokens.durationFor(
      config.transitionMode,
      springMs: 230,
      standardMs: 160,
    );
    final curve = Material3Tokens.curveFor(config.transitionMode);

    return showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Close Star Gift details',
      barrierColor: Colors.black54,
      transitionDuration: duration,
      pageBuilder: (_, __, ___) {
        return _StarGiftDetailDialog(
          store: store,
          initialGift: gift,
          peerId: peerId,
          isOwner: isOwner,
        );
      },
      transitionBuilder: (_, animation, __, child) {
        final curved = CurvedAnimation(parent: animation, curve: curve);
        return FadeTransition(
          opacity: curved,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.95, end: 1.0).animate(curved),
            child: child,
          ),
        );
      },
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
        final numVal = gift.num > 0 ? gift.num : gift.number;
        final title = numVal > 0 ? '${gift.title} #$numVal' : gift.title;

        return ExteraDialogShell(
          palette: p,
          config: config,
          title: _panel == _DetailPanel.main
              ? title
              : switch (_panel) {
                  _DetailPanel.upgrade => 'Upgrade to Collectible',
                  _DetailPanel.transfer => 'Transfer Gift',
                  _DetailPanel.resale => 'Resale Listing',
                  _DetailPanel.offer => 'Make an Offer',
                  _DetailPanel.collections => 'Gift Collections',
                  _DetailPanel.main => title,
                },
          width: 438,
          maxHeight: 620,
          fontFamily: fontFamily,
          headerActions: _panel != _DetailPanel.main
              ? <Widget>[
                  _SmallActionButton(
                    palette: p,
                    icon: 'back',
                    tooltip: 'Back',
                    onTap: () => setState(() {
                      _panel = _DetailPanel.main;
                      _errorText = '';
                    }),
                  ),
                ]
              : const <Widget>[],
          child: switch (_panel) {
            _DetailPanel.main => _buildMainView(
                context,
                store,
                gift,
                p,
                config,
                fontFamily,
              ),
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
          },
        );
      },
    );
  }

  Widget _buildHeroHeader(
    ChatStore store,
    StarGiftItem gift,
    ExteraPalette p,
    String fontFamily,
  ) {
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
            ? Color.lerp(p.settingsCard, Colors.white, 0.06)!
            : Color.lerp(p.settingsCard, p.accent, 0.06)!);
    final edgeColor = hasBackdrop
        ? _resolveColor(gift.backdropEdgeColor != 0
            ? gift.backdropEdgeColor
            : (gift.backdropEdge != 0
                ? gift.backdropEdge
                : gift.backdropCenter))
        : (p.isDark
            ? Color.lerp(p.settingsCard, Colors.black, 0.16)!
            : Color.lerp(p.settingsCard, p.accent, 0.14)!);

    final numVal = gift.num > 0 ? gift.num : gift.number;
    final subtitleParts = <String>[
      if (gift.isUnique) 'Unique Collectible',
      if (numVal > 0) '#$numVal',
      if (gift.availabilityTotal > 0)
        '${_formatCount(gift.availabilityIssued > 0 ? gift.availabilityIssued : gift.availabilityTotal - gift.limitedLeft)} / ${_formatCount(gift.availabilityTotal)}',
    ];

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: RadialGradient(
          center: const Alignment(0, -0.2),
          radius: 1.15,
          colors: <Color>[centerColor, edgeColor],
        ),
      ),
      child: Column(
        children: <Widget>[
          SizedBox(
            width: 112,
            height: 112,
            child: _GiftArtPreview(
              store: store,
              docId: gift.docId,
              size: 102,
              animate: animateGift,
              fallbackColor: hasBackdrop ? Colors.white : _kStarGold,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            gift.title,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: hasBackdrop ? Colors.white : p.textPrimary,
              fontSize: 17.5,
              fontWeight: FontWeight.w700,
              fontFamily: fontFamily,
              fontFamilyFallback: ExteraTypography.fallbackChain,
            ),
          ),
          if (subtitleParts.isNotEmpty) ...<Widget>[
            const SizedBox(height: 3),
            Text(
              subtitleParts.join(' · '),
              textAlign: TextAlign.center,
              style: TextStyle(
                color: hasBackdrop
                    ? Colors.white.withValues(alpha: 0.85)
                    : p.textSecondary,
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
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.24),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                [
                  'Listed for Resale',
                  if (gift.resaleStars > 0)
                    '${_formatCount(gift.resaleStars)} Stars',
                  if (gift.resaleNanoTon > 0)
                    '${_formatTon(gift.resaleNanoTon)} TON',
                ].join(' · '),
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 11.2,
                  fontWeight: FontWeight.w600,
                  fontFamily: fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
            ),
          ],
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
    final hasTraits = gift.modelName.isNotEmpty ||
        gift.patternName.isNotEmpty ||
        gift.backdropName.isNotEmpty;
    final canOffer = !widget.isOwner &&
        gift.slug.isNotEmpty &&
        (gift.ownerPeerId != 0 || pid != 0);
    final canUpgrade = canManage && !gift.isUnique && (gift.canUpgrade || gift.upgradable);
    final collections = store.starGiftCollectionsFor(pid);

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _buildHeroHeader(store, gift, p, fontFamily),
          if (hasTraits) ...<Widget>[
            const SizedBox(height: 12),
            ExteraSectionCard(
              palette: p,
              margin: EdgeInsets.zero,
              radius: config.sectionRadius,
              showDividers: config.dividerStyle == DividerStyle.line,
              children: <Widget>[
                if (gift.modelName.isNotEmpty)
                  _TraitRow(
                    palette: p,
                    fontFamily: fontFamily,
                    label: 'Model',
                    value: gift.modelName,
                    rarityText: _formatPermille(gift.modelRarity),
                  ),
                if (gift.patternName.isNotEmpty)
                  _TraitRow(
                    palette: p,
                    fontFamily: fontFamily,
                    label: 'Symbol',
                    value: gift.patternName,
                    rarityText: _formatPermille(gift.patternRarity),
                  ),
                if (gift.backdropName.isNotEmpty)
                  _TraitRow(
                    palette: p,
                    fontFamily: fontFamily,
                    label: 'Backdrop',
                    value: gift.backdropName,
                    swatchColor: gift.backdropCenterColor != 0
                        ? _resolveColor(gift.backdropCenterColor)
                        : null,
                  ),
              ],
            ),
          ],
          const SizedBox(height: 12),
          ExteraSectionCard(
            palette: p,
            margin: EdgeInsets.zero,
            radius: config.sectionRadius,
            showDividers: config.dividerStyle == DividerStyle.line,
            children: <Widget>[
              ExteraSettingsRow(
                palette: p,
                fontFamily: fontFamily,
                title: 'From',
                trailingText: sender,
                minHeight: 42,
              ),
              if (gift.ownerName.isNotEmpty)
                ExteraSettingsRow(
                  palette: p,
                  fontFamily: fontFamily,
                  title: 'Owner',
                  trailingText: gift.ownerName,
                  minHeight: 42,
                ),
              if (dateText.isNotEmpty)
                ExteraSettingsRow(
                  palette: p,
                  fontFamily: fontFamily,
                  title: 'Date',
                  trailingText: dateText,
                  minHeight: 42,
                ),
              if (gift.stars > 0)
                ExteraSettingsRow(
                  palette: p,
                  fontFamily: fontFamily,
                  title: 'Value',
                  trailingText: '${_formatCount(gift.stars)} Stars',
                  minHeight: 42,
                ),
              if (gift.pinned || gift.hidden)
                ExteraSettingsRow(
                  palette: p,
                  fontFamily: fontFamily,
                  title: 'Visibility',
                  trailingText:
                      gift.hidden ? 'Hidden from Profile' : 'Pinned on Profile',
                  minHeight: 42,
                ),
              if (gift.message.trim().isNotEmpty)
                ExteraSettingsRow(
                  palette: p,
                  fontFamily: fontFamily,
                  title: 'Message',
                  subtitle: gift.message.trim(),
                  minHeight: 44,
                ),
            ],
          ),
          if (_errorText.isNotEmpty) ...<Widget>[
            const SizedBox(height: 10),
            _ErrorBanner(palette: p, fontFamily: fontFamily, text: _errorText),
          ],
          if (gift.slug.isNotEmpty) ...<Widget>[
            const SizedBox(height: 10),
            ExteraTonalButton(
              palette: p,
              fontFamily: fontFamily,
              icon: 'external',
              label: 'Open Collectible Page',
              onTap: () => unawaited(
                openExternalUrl('https://t.me/nft/${gift.slug}'),
              ),
            ),
          ],
          if (canOffer) ...<Widget>[
            const SizedBox(height: 8),
            ExteraPrimaryButton(
              palette: p,
              fontFamily: fontFamily,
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
            const SizedBox(height: 10),
            Row(
              children: <Widget>[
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
                const SizedBox(width: 8),
                Expanded(
                  child: ExteraTonalButton(
                    palette: p,
                    fontFamily: fontFamily,
                    icon: 'filter_money',
                    label: (gift.resaleStars > 0 || gift.resaleNanoTon > 0)
                        ? 'Edit Resale'
                        : 'Sell Gift',
                    onTap: () => setState(() {
                      _errorText = '';
                      _panel = _DetailPanel.resale;
                    }),
                  ),
                ),
              ],
            ),
            if (gift.uniqueId != 0) ...<Widget>[
              const SizedBox(height: 8),
              Row(
                children: <Widget>[
                  Expanded(
                    child: ExteraTonalButton(
                      palette: p,
                      fontFamily: fontFamily,
                      icon: 'emoji_custom',
                      label: gift.worn ? 'Clear Status' : 'Wear Status',
                      onTap: () {
                        store.wearStarGift(
                          gift.worn ? 0 : gift.uniqueId,
                          'status',
                        );
                        store.showToast(
                          gift.worn
                              ? 'Emoji status cleared'
                              : 'Applied as emoji status',
                        );
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: ExteraTonalButton(
                      palette: p,
                      fontFamily: fontFamily,
                      icon: 'palette',
                      label: 'Profile Color',
                      onTap: () {
                        store.wearStarGift(gift.uniqueId, 'profile_color');
                        store.showToast('Applied as profile color');
                      },
                    ),
                  ),
                ],
              ),
            ],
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
                    : 'Collections (${gift.collectionIds.length})',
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
    final manualId = int.tryParse(_transferPeerIdCtrl.text.trim()) ?? 0;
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

class _GiftArtPreview extends StatelessWidget {
  const _GiftArtPreview({
    required this.store,
    required this.docId,
    required this.size,
    required this.animate,
    required this.fallbackColor,
  });

  final ChatStore store;
  final int docId;
  final double size;
  final bool animate;
  final Color fallbackColor;

  @override
  Widget build(BuildContext context) {
    if (docId == 0) {
      return SolarIcon('gift', size: size * 0.5, color: fallbackColor);
    }
    return ValueListenableBuilder<int>(
      valueListenable: store.docThumbByIdNotifier(docId),
      builder: (context, _, __) {
        final thumb = store.docThumbById(docId);
        final fallback = thumb != null
            ? Image.memory(
                thumb,
                width: size,
                height: size,
                cacheWidth: (size * 2).round(),
                cacheHeight: (size * 2).round(),
                fit: BoxFit.contain,
                gaplessPlayback: true,
              )
            : SolarIcon('gift', size: size * 0.5, color: fallbackColor);
        if (!animate) {
          return fallback;
        }
        return AnimatedMediaFrame(
          store: store,
          streamKey: 'gift_detail:$docId',
          docId: docId,
          targetSize: (size * 2).round(),
          width: size,
          height: size,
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
    this.rarityText = '',
    this.swatchColor,
  });

  final ExteraPalette palette;
  final String fontFamily;
  final String label;
  final String value;
  final String rarityText;
  final Color? swatchColor;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        children: <Widget>[
          Text(
            label,
            style: TextStyle(
              color: p.textSecondary,
              fontSize: 13.0,
              fontFamily: fontFamily,
              fontFamilyFallback: ExteraTypography.fallbackChain,
            ),
          ),
          const Spacer(),
          if (swatchColor != null) ...<Widget>[
            Container(
              width: 14,
              height: 14,
              decoration: BoxDecoration(
                color: swatchColor,
                shape: BoxShape.circle,
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.35),
                  width: 1,
                ),
              ),
            ),
            const SizedBox(width: 6),
          ],
          Flexible(
            child: Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: p.textPrimary,
                fontSize: 13.2,
                fontWeight: FontWeight.w500,
                fontFamily: fontFamily,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
            ),
          ),
          if (rarityText.isNotEmpty) ...<Widget>[
            const SizedBox(width: 7),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: _kTonBlue.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                rarityText,
                style: TextStyle(
                  color: _kTonBlue,
                  fontSize: 10.8,
                  fontWeight: FontWeight.w600,
                  fontFamily: fontFamily,
                ),
              ),
            ),
          ],
        ],
      ),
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

class _SmallActionButton extends StatefulWidget {
  const _SmallActionButton({
    required this.palette,
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final ExteraPalette palette;
  final String icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  State<_SmallActionButton> createState() => _SmallActionButtonState();
}

class _SmallActionButtonState extends State<_SmallActionButton> {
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
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: _hovered ? widget.palette.hoverRow : Colors.transparent,
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: SolarIcon(
              widget.icon,
              size: 16,
              color: widget.palette.iconSecondary,
            ),
          ),
        ),
      ),
    );
  }
}
