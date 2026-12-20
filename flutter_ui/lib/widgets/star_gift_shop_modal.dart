import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../kit/extera_kit.dart';
import '../models/chat_models.dart';
import '../state/chat_store.dart';
import '../state/extera_config.dart';
import '../theme/extera_theme.dart';
import 'animated_media_frame.dart';
import 'extera_m3_controls.dart';
import 'glass_surface.dart';
import 'solar_icon.dart';

const Color _kStarGold = Color(0xFFF59E0B);
const Color _kGiftRose = Color(0xFFFF4D6D);

Future<void> showSendStarGiftModal(
  BuildContext context,
  ChatStore store, {
  required int peerId,
  String? peerTitle,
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
    barrierLabel: 'Close Star Gifts shop',
    barrierColor: Colors.black54,
    transitionDuration: duration,
    pageBuilder: (dialogCtx, _, __) {
      return _StarGiftShopModal(
        store: store,
        peerId: peerId,
        peerTitle: peerTitle,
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

enum _GiftFilter { all, limited, upgradable }

class _StarGiftShopModal extends StatefulWidget {
  const _StarGiftShopModal({
    required this.store,
    required this.peerId,
    this.peerTitle,
  });

  final ChatStore store;
  final int peerId;
  final String? peerTitle;

  @override
  State<_StarGiftShopModal> createState() => _StarGiftShopModalState();
}

class _StarGiftShopModalState extends State<_StarGiftShopModal> {
  final TextEditingController _captionCtrl = TextEditingController();
  final FocusNode _dialogFocus = FocusNode();

  _GiftFilter _filter = _GiftFilter.all;
  StarGiftCatalogItem? _selectedGift;
  bool _hideName = false;
  bool _includeUpgrade = false;
  bool _sending = false;
  String _sendError = '';
  int _lastSeenSendSeq = 0;

  int get _targetPeerId =>
      widget.peerId != 0 ? widget.peerId : widget.store.session.selfId;

  @override
  void initState() {
    super.initState();
    _lastSeenSendSeq = widget.store.starGiftSendResultNotifier.value?.seq ?? 0;
    widget.store.starGiftSendResultNotifier.addListener(_onSendResult);
    widget.store.loadStarGiftCatalog();
    widget.store.loadPremiumStars();
  }

  @override
  void dispose() {
    widget.store.starGiftSendResultNotifier.removeListener(_onSendResult);
    _captionCtrl.dispose();
    _dialogFocus.dispose();
    super.dispose();
  }

  void _onSendResult() {
    final res = widget.store.starGiftSendResultNotifier.value;
    if (!mounted || res == null || res.seq <= _lastSeenSendSeq) {
      return;
    }
    _lastSeenSendSeq = res.seq;
    if (!_sending) {
      return;
    }
    if (res.ok) {
      setState(() {
        _sending = false;
        _sendError = '';
      });
      widget.store.loadPremiumStars();
      if (_targetPeerId != 0) {
        widget.store.loadStarGifts(peerId: _targetPeerId);
      }
      Navigator.of(context).pop();
    } else {
      setState(() {
        _sending = false;
        _sendError = res.error.isNotEmpty
            ? res.error
            : 'Unable to send Star Gift';
      });
    }
  }

  void _selectGift(StarGiftCatalogItem gift) {
    if (gift.soldOut) {
      return;
    }
    setState(() {
      _selectedGift = gift;
      _captionCtrl.clear();
      _hideName = false;
      _includeUpgrade = false;
      _sending = false;
      _sendError = '';
    });
  }

  void _backToCatalog() {
    if (_sending) {
      return;
    }
    setState(() {
      _selectedGift = null;
      _sendError = '';
    });
  }

  void _submitSend() {
    final gift = _selectedGift;
    final pid = _targetPeerId;
    if (gift == null || pid == 0 || gift.id == 0 || _sending) {
      return;
    }
    setState(() {
      _sending = true;
      _sendError = '';
    });
    widget.store.sendStarGift(
      pid,
      gift.id,
      message: _captionCtrl.text.trim(),
      hideName: _hideName,
      includeUpgrade: _includeUpgrade && gift.upgradeStars > 0,
    );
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

  List<StarGiftCatalogItem> _filteredCatalog(List<StarGiftCatalogItem> all) {
    switch (_filter) {
      case _GiftFilter.all:
        return all;
      case _GiftFilter.limited:
        return all.where((g) => g.limited).toList(growable: false);
      case _GiftFilter.upgradable:
        return all.where((g) => g.upgradeStars > 0).toList(growable: false);
    }
  }

  String _headerTitle() {
    final pid = _targetPeerId;
    final isSelf = pid != 0 && pid == widget.store.session.selfId;
    final cleanTitle = widget.peerTitle?.trim() ?? '';
    if (_selectedGift != null) {
      final gt = _selectedGift!.title.trim();
      return gt.isNotEmpty ? gt : 'Send Star Gift';
    }
    if (isSelf) {
      return 'Gift to Myself';
    }
    if (cleanTitle.isNotEmpty) {
      return 'Gift · $cleanTitle';
    }
    return 'Send a Gift';
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Material(
        type: MaterialType.transparency,
        child: Focus(
          focusNode: _dialogFocus,
          autofocus: true,
          onKeyEvent: (_, event) {
            if (event is KeyDownEvent &&
                event.logicalKey == LogicalKeyboardKey.escape) {
              if (_selectedGift != null && !_sending) {
                _backToCatalog();
              } else {
                Navigator.of(context).pop();
              }
              return KeyEventResult.handled;
            }
            return KeyEventResult.ignored;
          },
          child: ListenableBuilder(
            listenable: widget.store,
            builder: (context, _) {
              final store = widget.store;
              final p = store.palette;
              final config = store.config;
              final fontFamily = ExteraTypography.fontFamily(config.fontMode);
              final surfaceStyle =
                  config.glassSurfaceStyle == GlassSurfaceStyle.solid
                      ? GlassSurfaceStyle.frosted
                      : config.glassSurfaceStyle;
              final outlineStyle =
                  config.glassOutlineStyle == GlassOutlineStyle.hidden
                      ? GlassOutlineStyle.glare
                      : config.glassOutlineStyle;

              final starsBalance = store.premiumStars.starsBalance;
              final catalog = store.starGiftCatalog;
              final filtered = _filteredCatalog(catalog);
              final animateStickers = store.coreSettings
                  .isAnimationEnabled(PowerSavingBits.stickersPanel);

              return SelectionContainer.disabled(
                child: GlassSurface(
                  palette: p,
                  baseColor: p.settingsCanvas,
                  surfaceStyle: surfaceStyle,
                  outlineStyle: outlineStyle,
                  borderRadius: BorderRadius.circular(24),
                  width: 472,
                  height: 600,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 14, 14, 10),
                        child: Row(
                          children: <Widget>[
                            if (_selectedGift != null) ...<Widget>[
                              _CircleHeaderButton(
                                palette: p,
                                icon: 'back',
                                tooltip: 'Back to gifts',
                                onTap: _backToCatalog,
                              ),
                              const SizedBox(width: 8),
                            ] else ...<Widget>[
                              Container(
                                width: 32,
                                height: 32,
                                decoration: BoxDecoration(
                                  color: _kGiftRose.withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                alignment: Alignment.center,
                                child: const SolarIcon(
                                  'gift',
                                  size: 17,
                                  color: _kGiftRose,
                                ),
                              ),
                              const SizedBox(width: 10),
                            ],
                            Expanded(
                              child: Text(
                                _headerTitle(),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: p.textPrimary,
                                  fontSize: 16.5,
                                  fontWeight: FontWeight.w600,
                                  fontFamily: fontFamily,
                                  fontFamilyFallback:
                                      ExteraTypography.fallbackChain,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: _kStarGold.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: <Widget>[
                                  const SolarIcon(
                                    'star',
                                    size: 14,
                                    color: _kStarGold,
                                  ),
                                  const SizedBox(width: 5),
                                  Text(
                                    'My Stars: ${_formatCount(starsBalance)}',
                                    style: TextStyle(
                                      color: _kStarGold,
                                      fontSize: 12.0,
                                      fontWeight: FontWeight.w600,
                                      fontFamily: fontFamily,
                                      fontFamilyFallback:
                                          ExteraTypography.fallbackChain,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 6),
                            _CircleHeaderButton(
                              palette: p,
                              icon: 'close',
                              tooltip: 'Close (Esc)',
                              onTap: () => Navigator.of(context).pop(),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: AnimatedSwitcher(
                          duration: Material3Tokens.durationFor(
                            config.transitionMode,
                            springMs: 200,
                            standardMs: 140,
                          ),
                          child: _selectedGift != null
                              ? _buildSendSheet(
                                  p: p,
                                  config: config,
                                  fontFamily: fontFamily,
                                  gift: _selectedGift!,
                                  starsBalance: starsBalance,
                                  animateStickers: animateStickers,
                                )
                              : _buildCatalogView(
                                  p: p,
                                  config: config,
                                  fontFamily: fontFamily,
                                  catalog: catalog,
                                  filtered: filtered,
                                  animateStickers: animateStickers,
                                ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildCatalogView({
    required ExteraPalette p,
    required ExteraConfig config,
    required String fontFamily,
    required List<StarGiftCatalogItem> catalog,
    required List<StarGiftCatalogItem> filtered,
    required bool animateStickers,
  }) {
    return Column(
      key: const ValueKey<String>('catalog'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
          child: ExteraPillSelector<_GiftFilter>(
            palette: p,
            fontFamily: fontFamily,
            value: _filter,
            options: const <({ _GiftFilter value, String label })>[
              (value: _GiftFilter.all, label: 'All'),
              (value: _GiftFilter.limited, label: 'Limited'),
              (value: _GiftFilter.upgradable, label: 'Upgradable'),
            ],
            onChanged: (next) => setState(() => _filter = next),
          ),
        ),
        Expanded(
          child: catalog.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      ExteraM3Loader(
                        color: p.accent,
                        size: 32,
                        enabled: config.newLoadingStyle,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Loading Star Gifts...',
                        style: TextStyle(
                          color: p.textSecondary,
                          fontSize: 13.0,
                          fontFamily: fontFamily,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
                      ),
                    ],
                  ),
                )
              : filtered.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          SolarIcon('gift', size: 32, color: p.textMuted),
                          const SizedBox(height: 10),
                          Text(
                            'No gifts in this category',
                            style: TextStyle(
                              color: p.textSecondary,
                              fontSize: 13.5,
                              fontFamily: fontFamily,
                              fontFamilyFallback:
                                  ExteraTypography.fallbackChain,
                            ),
                          ),
                        ],
                      ),
                    )
                  : GridView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 2, 16, 16),
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 3,
                        crossAxisSpacing: 10,
                        mainAxisSpacing: 10,
                        childAspectRatio: 0.78,
                      ),
                      itemCount: filtered.length,
                      itemBuilder: (context, index) {
                        final item = filtered[index];
                        return _GiftCatalogTile(
                          store: widget.store,
                          palette: p,
                          item: item,
                          animate: animateStickers,
                          fontFamily: fontFamily,
                          onTap: () => _selectGift(item),
                        );
                      },
                    ),
        ),
      ],
    );
  }

  Widget _buildSendSheet({
    required ExteraPalette p,
    required ExteraConfig config,
    required String fontFamily,
    required StarGiftCatalogItem gift,
    required int starsBalance,
    required bool animateStickers,
  }) {
    final totalStars =
        gift.stars + (_includeUpgrade && gift.upgradeStars > 0 ? gift.upgradeStars : 0);
    final recipientLabel = _targetPeerId == widget.store.session.selfId
        ? 'Yourself'
        : (widget.peerTitle?.trim().isNotEmpty == true
            ? widget.peerTitle!.trim()
            : 'Recipient');

    return ListView(
      key: ValueKey<int>(gift.id),
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 18),
      children: <Widget>[
        Center(
          child: Container(
            width: 140,
            height: 140,
            decoration: BoxDecoration(
              color: p.isDark
                  ? Colors.white.withValues(alpha: 0.05)
                  : Colors.black.withValues(alpha: 0.04),
              borderRadius: BorderRadius.circular(26),
            ),
            alignment: Alignment.center,
            child: _CatalogStickerPreview(
              store: widget.store,
              docId: gift.docId,
              size: 106,
              animate: animateStickers,
            ),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          gift.title.trim().isNotEmpty ? gift.title.trim() : 'Star Gift',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: p.textPrimary,
            fontSize: 17.0,
            fontWeight: FontWeight.w600,
            fontFamily: fontFamily,
            fontFamilyFallback: ExteraTypography.fallbackChain,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'To: $recipientLabel'
          '${gift.limited && gift.availabilityTotal > 0 ? '  ·  ${_formatCount(gift.availabilityRemains)} of ${_formatCount(gift.availabilityTotal)} left' : ''}',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: p.textSecondary,
            fontSize: 12.5,
            fontFamily: fontFamily,
            fontFamilyFallback: ExteraTypography.fallbackChain,
          ),
        ),
        const SizedBox(height: 14),
        ExteraTextField(
          controller: _captionCtrl,
          palette: p,
          fontFamily: fontFamily,
          hintText: 'Add a message (optional)',
          maxLines: 3,
        ),
        const SizedBox(height: 10),
        ExteraSectionCard(
          palette: p,
          margin: EdgeInsets.zero,
          radius: config.sectionRadius,
          showDividers: config.dividerStyle == DividerStyle.line,
          children: <Widget>[
            ExteraSettingsRow(
              palette: p,
              fontFamily: fontFamily,
              icon: 'eye_off',
              title: 'Hide my name',
              subtitle: 'Show sender as Anonymous on profile',
              switchValue: _hideName,
              md3Controls: config.md3Controls,
              transitionMode: config.transitionMode,
              onSwitchChanged: (val) => setState(() => _hideName = val),
            ),
            if (gift.upgradeStars > 0)
              ExteraSettingsRow(
                palette: p,
                fontFamily: fontFamily,
                icon: 'settings_premium',
                title: 'Upgrade to Collectible',
                subtitle: '+${_formatCount(gift.upgradeStars)} Stars',
                switchValue: _includeUpgrade,
                md3Controls: config.md3Controls,
                transitionMode: config.transitionMode,
                onSwitchChanged: (val) => setState(() => _includeUpgrade = val),
              ),
          ],
        ),
        if (_sendError.isNotEmpty) ...<Widget>[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: p.danger.withValues(alpha: 0.13),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: <Widget>[
                SolarIcon('info', size: 16, color: p.danger),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _sendError,
                    style: TextStyle(
                      color: p.danger,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                      fontFamily: fontFamily,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ] else if (starsBalance > 0 && totalStars > starsBalance) ...<Widget>[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              color: _kStarGold.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              'Requires ${_formatCount(totalStars)} Stars (balance: ${_formatCount(starsBalance)})',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: _kStarGold,
                fontSize: 12.2,
                fontWeight: FontWeight.w500,
                fontFamily: fontFamily,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
            ),
          ),
        ],
        const SizedBox(height: 14),
        ExteraPrimaryButton(
          palette: p,
          fontFamily: fontFamily,
          icon: _sending ? null : 'gift',
          label: _sending
              ? 'Sending Gift...'
              : 'Send Gift for ${_formatCount(totalStars)} Stars',
          onTap: _sending ? null : _submitSend,
        ),
      ],
    );
  }
}

class _CatalogStickerPreview extends StatelessWidget {
  const _CatalogStickerPreview({
    required this.store,
    required this.docId,
    required this.size,
    required this.animate,
  });

  final ChatStore store;
  final int docId;
  final double size;
  final bool animate;

  @override
  Widget build(BuildContext context) {
    if (docId == 0) {
      return SolarIcon('gift', size: size * 0.48, color: _kStarGold);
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
            : SolarIcon('gift', size: size * 0.46, color: _kStarGold);
        if (!animate) {
          return fallback;
        }
        return AnimatedMediaFrame(
          store: store,
          streamKey: 'gift_cat:$docId',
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

class _GiftCatalogTile extends StatefulWidget {
  const _GiftCatalogTile({
    required this.store,
    required this.palette,
    required this.item,
    required this.animate,
    required this.fontFamily,
    required this.onTap,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final StarGiftCatalogItem item;
  final bool animate;
  final String fontFamily;
  final VoidCallback onTap;

  @override
  State<_GiftCatalogTile> createState() => _GiftCatalogTileState();
}

class _GiftCatalogTileState extends State<_GiftCatalogTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final item = widget.item;
    final soldOut = item.soldOut;
    final title = item.title.trim().isNotEmpty
        ? item.title.trim()
        : (item.limited ? 'Limited Gift' : 'Star Gift');

    return MouseRegion(
      cursor: soldOut ? SystemMouseCursors.basic : SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: soldOut ? null : widget.onTap,
        child: AnimatedScale(
          scale: (!soldOut && _hovered) ? 1.03 : 1.0,
          duration: const Duration(milliseconds: 120),
          child: Opacity(
            opacity: soldOut ? 0.52 : 1.0,
            child: Container(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
              decoration: BoxDecoration(
                color: p.isDark
                    ? Colors.white.withValues(alpha: _hovered && !soldOut ? 0.09 : 0.05)
                    : Colors.black.withValues(alpha: _hovered && !soldOut ? 0.06 : 0.035),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: item.upgradeStars > 0
                      ? p.accent.withValues(alpha: 0.25)
                      : Colors.transparent,
                  width: 1,
                ),
              ),
              child: Stack(
                children: <Widget>[
                  Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      Expanded(
                        child: Center(
                          child: _CatalogStickerPreview(
                            store: widget.store,
                            docId: item.docId,
                            size: 68,
                            animate: widget.animate && !soldOut,
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: p.textPrimary,
                          fontSize: 11.2,
                          fontWeight: FontWeight.w500,
                          fontFamily: widget.fontFamily,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: soldOut
                              ? p.textMuted.withValues(alpha: 0.16)
                              : _kStarGold.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: soldOut
                            ? Text(
                                'Sold out',
                                style: TextStyle(
                                  color: p.textSecondary,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w600,
                                  fontFamily: widget.fontFamily,
                                  fontFamilyFallback:
                                      ExteraTypography.fallbackChain,
                                ),
                              )
                            : Row(
                                mainAxisSize: MainAxisSize.min,
                                children: <Widget>[
                                  const SolarIcon(
                                    'star',
                                    size: 11,
                                    color: _kStarGold,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    _StarGiftShopModalState._formatCount(
                                      item.stars,
                                    ),
                                    style: TextStyle(
                                      color: _kStarGold,
                                      fontSize: 11.0,
                                      fontWeight: FontWeight.w700,
                                      fontFamily: widget.fontFamily,
                                      fontFamilyFallback:
                                          ExteraTypography.fallbackChain,
                                    ),
                                  ),
                                ],
                              ),
                      ),
                    ],
                  ),
                  if (item.limited && !soldOut && item.availabilityRemains > 0)
                    Positioned(
                      top: 0,
                      left: 0,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: p.accentSoft,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          '${_StarGiftShopModalState._formatCount(item.availabilityRemains)} left',
                          style: TextStyle(
                            color: p.accent,
                            fontSize: 9.5,
                            fontWeight: FontWeight.w600,
                            fontFamily: widget.fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                      ),
                    ),
                  if (item.upgradeStars > 0 && !soldOut)
                    Positioned(
                      top: 0,
                      right: 0,
                      child: Container(
                        width: 20,
                        height: 20,
                        decoration: BoxDecoration(
                          color: const Color(0xFF8B5CF6).withValues(alpha: 0.18),
                          shape: BoxShape.circle,
                        ),
                        alignment: Alignment.center,
                        child: const SolarIcon(
                          'settings_premium',
                          size: 11,
                          color: Color(0xFF8B5CF6),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CircleHeaderButton extends StatefulWidget {
  const _CircleHeaderButton({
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
  State<_CircleHeaderButton> createState() => _CircleHeaderButtonState();
}

class _CircleHeaderButtonState extends State<_CircleHeaderButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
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
              color: _hovered ? p.hoverRow : Colors.transparent,
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: SolarIcon(
              widget.icon,
              size: 16,
              color: _hovered ? p.textPrimary : p.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}
