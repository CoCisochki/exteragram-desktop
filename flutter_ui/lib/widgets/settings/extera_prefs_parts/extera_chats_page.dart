part of '../extera_prefs_pages.dart';

class ExteraChatsPage extends StatelessWidget {
  const ExteraChatsPage({
    super.key,
    required this.store,
    required this.palette,
    required this.config,
    required this.fontFamily,
    required this.onNavigate,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final ExteraConfig config;
  final String? fontFamily;
  final ValueChanged<SettingsPageId> onNavigate;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final radius = config.sectionRadius;

    return ListView(
      key: const PageStorageKey<SettingsPageId>(SettingsPageId.exteraChats),
      padding: _kPagePadding,
      children: <Widget>[
        ExteraSectionCard(
          palette: p,
          radius: radius,
          showDividers: false,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Text(
                        'Sticker Size',
                        style: TextStyle(
                          color: p.accent,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          fontFamily: fontFamily,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2.5,
                        ),
                        decoration: BoxDecoration(
                          color: p.accentSoft,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          '${config.stickerSize.round()}',
                          style: TextStyle(
                            color: p.accent,
                            fontSize: 11.0,
                            fontWeight: FontWeight.w700,
                            fontFamily: fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: <Widget>[
                      Text(
                        'Small',
                        style: TextStyle(
                          color: p.textSecondary,
                          fontSize: 12.5,
                          fontFamily: fontFamily,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
                      ),
                      Text(
                        'Large',
                        style: TextStyle(
                          color: p.textSecondary,
                          fontSize: 12.5,
                          fontFamily: fontFamily,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  ExteraM3Slider(
                    palette: p,
                    value: config.stickerSize.clamp(4.0, 20.0),
                    min: 4,
                    max: 20,
                    divisions: 16,
                    md3: config.newSliderStyle,
                    onChanged: (v) => store.updateConfig(
                      (c) => c.copyWith(stickerSize: v),
                    ),
                  ),
                ],
              ),
            ),
            _StickerLiveWallpaperPreview(
              palette: p,
              config: config,
              fontFamily: fontFamily,
            ),
            ExteraSettingsPickerRow<StickerTimeMode>(
              palette: p,
              config: config,
              fontFamily: fontFamily,
              title: 'Time on Stickers',
              value: config.stickerTimeMode,
              options: const <ExteraPickerOption<StickerTimeMode>>[
                ExteraPickerOption(
                  value: StickerTimeMode.standard,
                  label: 'Default',
                ),
                ExteraPickerOption(value: StickerTimeMode.side, label: 'Side'),
                ExteraPickerOption(
                  value: StickerTimeMode.hidden,
                  label: 'Hidden',
                ),
              ],
              onChanged: (v) => store.updateConfig(
                (c) => c.copyWith(stickerTimeMode: v),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(left: 16),
              child: ColoredBox(
                color: (p.isDark ? Colors.white : Colors.black)
                    .withValues(alpha: 0.05),
                child: const SizedBox(width: double.infinity, height: 0.75),
              ),
            ),
            ExteraSettingsRow(
              palette: p,
              fontFamily: fontFamily,
              title: 'Replies',
              subtitle: config.replyColors && config.replyBackground
                  ? 'Colors & background'
                  : (config.replyColors ? 'Colors only' : 'Standard'),
              splitSwitch: true,
              switchValue: config.replyBackground,
              md3Controls: config.md3Controls,
              transitionMode: config.transitionMode,
              onTap: () => store.updateConfig(
                (c) => c.copyWith(replyColors: !c.replyColors),
              ),
              onSwitchChanged: (v) => store.updateConfig(
                (c) => c.copyWith(replyBackground: v),
              ),
            ),
          ],
        ),
        ExteraSectionHeader(
          title: 'Sticker Shape',
          palette: p,
          fontFamily: fontFamily,
        ),
        ExteraSectionCard(
          palette: p,
          radius: radius,
          showDividers: false,
          children: <Widget>[
            _StickerShapeSelector(
              palette: p,
              config: config,
              fontFamily: fontFamily,
              selected: config.stickerShape,
              onSelect: (shape) => store.updateConfig(
                (c) => c.copyWith(stickerShape: shape),
              ),
            ),
          ],
        ),
        ExteraSectionHeader(
          title: 'Messages',
          palette: p,
          fontFamily: fontFamily,
        ),
        ExteraSectionCard(
          palette: p,
          radius: radius,
          showDividers: false,
          children: <Widget>[
            MessagesPreviewCell(
              palette: p,
              config: config,
              fontFamily: fontFamily,
              embedded: true,
            ),
            ExteraSliderRow(
              palette: p,
              fontFamily: fontFamily,
              title: 'Bubble Radius',
              valueLabel: '${config.bubbleRadius.round()} dp',
              value: config.bubbleRadius,
              min: 0,
              max: 17,
              divisions: 17,
              md3Controls: config.newSliderStyle,
              onChanged: (v) => store.updateConfig(
                (c) => c.copyWith(bubbleRadius: v),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(left: 16),
              child: ColoredBox(
                color: (p.isDark ? Colors.white : Colors.black)
                    .withValues(alpha: 0.05),
                child: const SizedBox(width: double.infinity, height: 0.75),
              ),
            ),
            ExteraSliderRow(
              palette: p,
              fontFamily: fontFamily,
              title: 'Font Size',
              valueLabel: '${config.messageFontSize.toStringAsFixed(1)} sp',
              value: config.messageFontSize,
              min: 12.0,
              max: 20.0,
              divisions: 16,
              md3Controls: config.newSliderStyle,
              onChanged: (v) => store.updateConfig(
                (c) => c.copyWith(messageFontSize: v),
              ),
            ),
            _switchRow(
              palette: p,
              config: config,
              fontFamily: fontFamily,
              title: 'Remove Tail',
              value: config.removeMessageTail,
              onChanged: (v) => store.updateConfig(
                (c) => c.copyWith(removeMessageTail: v),
              ),
            ),
            _switchRow(
              palette: p,
              config: cfgOrDefault(config),
              fontFamily: fontFamily,
              title: 'Photo Border',
              value: config.photoBorder,
              onChanged: (v) => store.updateConfig(
                (c) => c.copyWith(photoBorder: v),
              ),
            ),
            _switchRow(
              palette: p,
              config: config,
              fontFamily: fontFamily,
              title: 'Wide Chat',
              value: config.wideChat,
              onChanged: (v) => store.updateConfig(
                (c) => c.copyWith(wideChat: v),
              ),
            ),
            _switchRow(
              palette: p,
              config: config,
              fontFamily: fontFamily,
              title: 'Left-Aligned Messages (Desktop)',
              subtitle: 'Align outgoing messages to the left side',
              value: config.desktopLeftAlign,
              onChanged: (v) => store.updateConfig(
                (c) => c.copyWith(desktopLeftAlign: v),
              ),
            ),
            _switchRow(
              palette: p,
              config: config,
              fontFamily: fontFamily,
              title: 'Reply Colors',
              value: config.replyColors,
              onChanged: (v) => store.updateConfig(
                (c) => c.copyWith(replyColors: v),
              ),
            ),
            _switchRow(
              palette: p,
              config: config,
              fontFamily: fontFamily,
              title: 'Replace Edited With Icon',
              value: config.replaceEditedWithIcon,
              onChanged: (v) => store.updateConfig(
                (c) => c.copyWith(replaceEditedWithIcon: v),
              ),
            ),
          ],
        ),
        ExteraSectionHeader(
          title: 'Interactions & Composer',
          palette: p,
          fontFamily: fontFamily,
        ),
        ExteraSectionCard(
          palette: p,
          radius: radius,
          dividerIndent: 16,
          children: <Widget>[
            ExteraSettingsPickerRow<DoubleTapAction>(
              palette: p,
              config: config,
              fontFamily: fontFamily,
              title: 'Double Tap',
              value: config.doubleTapAction,
              options: const <ExteraPickerOption<DoubleTapAction>>[
                ExteraPickerOption(value: DoubleTapAction.reply, label: 'Reply'),
                ExteraPickerOption(value: DoubleTapAction.copy, label: 'Copy'),
                ExteraPickerOption(
                  value: DoubleTapAction.reactions,
                  label: 'Reactions',
                ),
                ExteraPickerOption(
                  value: DoubleTapAction.delete,
                  label: 'Delete',
                ),
              ],
              onChanged: (v) => store.updateConfig(
                (c) => c.copyWith(doubleTapAction: v),
              ),
            ),
            ExteraSettingsPickerRow<MessageMenuStyle>(
              palette: p,
              config: config,
              fontFamily: fontFamily,
              title: 'Message Menu',
              value: config.messageMenuStyle,
              options: const <ExteraPickerOption<MessageMenuStyle>>[
                ExteraPickerOption(
                  value: MessageMenuStyle.glass,
                  label: 'Glass',
                ),
                ExteraPickerOption(
                  value: MessageMenuStyle.frosted,
                  label: 'Frosted',
                ),
                ExteraPickerOption(
                  value: MessageMenuStyle.defaultSolid,
                  label: 'Solid',
                ),
              ],
              onChanged: (v) => store.updateConfig(
                (c) => c.copyWith(messageMenuStyle: v),
              ),
            ),
            _switchRow(
              palette: p,
              config: config,
              fontFamily: fontFamily,
              title: 'Elevated Message Menu',
              value: config.elevatedMessageMenu,
              onChanged: (v) => store.updateConfig(
                (c) => c.copyWith(elevatedMessageMenu: v),
              ),
            ),
            _switchRow(
              palette: p,
              config: config,
              fontFamily: fontFamily,
              title: 'Group Message Menu Actions',
              value: config.groupMessageMenu,
              onChanged: (v) => store.updateConfig(
                (c) => c.copyWith(groupMessageMenu: v),
              ),
            ),
            ExteraSettingsPickerRow<ComposerStyle>(
              palette: p,
              config: config,
              fontFamily: fontFamily,
              title: 'Composer Style',
              value: config.composerStyle,
              options: const <ExteraPickerOption<ComposerStyle>>[
                ExteraPickerOption(
                  value: ComposerStyle.classic,
                  label: 'Classic',
                ),
                ExteraPickerOption(
                  value: ComposerStyle.floating,
                  label: 'Floating',
                ),
                ExteraPickerOption(
                  value: ComposerStyle.floatingOverBlur,
                  label: 'Floating Over Blur',
                ),
              ],
              onChanged: (v) => store.updateConfig(
                (c) => c.copyWith(composerStyle: v),
              ),
            ),
            ExteraSettingsPickerRow<String>(
              palette: p,
              config: config,
              fontFamily: fontFamily,
              title: 'Message Swipe Right',
              value: config.swipeRightAction,
              options: const <ExteraPickerOption<String>>[
                ExteraPickerOption(value: 'reply', label: 'Reply'),
                ExteraPickerOption(value: 'forward', label: 'Forward'),
                ExteraPickerOption(value: 'none', label: 'None'),
              ],
              onChanged: (v) => store.updateConfig(
                (c) => c.copyWith(swipeRightAction: v),
              ),
            ),
            ExteraSettingsPickerRow<String>(
              palette: p,
              config: config,
              fontFamily: fontFamily,
              title: 'Chat List Swipe',
              value: config.swipeChatAction,
              options: const <ExteraPickerOption<String>>[
                ExteraPickerOption(value: 'archive', label: 'Archive'),
                ExteraPickerOption(value: 'mute', label: 'Mute'),
                ExteraPickerOption(value: 'pin', label: 'Pin'),
                ExteraPickerOption(value: 'read', label: 'Read'),
                ExteraPickerOption(value: 'none', label: 'None'),
              ],
              onChanged: (v) => store.updateConfig(
                (c) => c.copyWith(swipeChatAction: v),
              ),
            ),
            _switchRow(
              palette: p,
              config: config,
              fontFamily: fontFamily,
              title: 'Square FAB',
              value: config.squareFab,
              onChanged: (v) => store.updateConfig(
                (c) => c.copyWith(squareFab: v),
              ),
            ),
            _switchRow(
              palette: p,
              config: config,
              fontFamily: fontFamily,
              title: 'Hide Keyboard on Scroll',
              subtitle: 'Unfocus input box when scrolling message history',
              value: config.hideKeyboardOnScroll,
              onChanged: (v) => store.updateConfig(
                (c) => c.copyWith(hideKeyboardOnScroll: v),
              ),
            ),
          ],
        ),
        ExteraChatsExtrasSections(
          store: store,
          palette: p,
          config: config,
          fontFamily: fontFamily,
        ),
        ExteraSectionHeader(
          title: 'Media & Downloads',
          palette: p,
          fontFamily: fontFamily,
        ),
        ExteraSectionCard(
          palette: p,
          radius: radius,
          dividerIndent: 16,
          children: <Widget>[
            ExteraSettingsPickerRow<int>(
              palette: p,
              config: config,
              fontFamily: fontFamily,
              title: 'Download Speed Boost',
              subtitle: 'Increase parallel MTProto download connections',
              value: config.downloadBoostLevel.clamp(0, 2),
              options: const <ExteraPickerOption<int>>[
                ExteraPickerOption(value: 0, label: 'Off'),
                ExteraPickerOption(value: 1, label: 'Fast'),
                ExteraPickerOption(value: 2, label: 'Extreme'),
              ],
              onChanged: (level) {
                store.updateConfig(
                  (c) => c.copyWith(downloadBoostLevel: level),
                );
                store.setDownloadBoost(level);
              },
            ),
          ],
        ),
        ExteraSectionHeader(
          title: 'Inline Currencies & Calculator',
          palette: p,
          fontFamily: fontFamily,
        ),
        ExteraSectionCard(
          palette: p,
          radius: radius,
          dividerIndent: 16,
          children: <Widget>[
            _switchRow(
              palette: p,
              config: config,
              fontFamily: fontFamily,
              title: 'Currency & Math Converter',
              subtitle: "Show live conversion after '=' in input box",
              value: config.inlineCurrencyEnabled,
              onChanged: (v) => store.updateConfig(
                (c) => c.copyWith(inlineCurrencyEnabled: v),
              ),
            ),
            _switchRow(
              palette: p,
              config: config,
              fontFamily: fontFamily,
              title: 'Highlight Prices in Messages',
              subtitle: 'Tap any price to convert & copy',
              value: config.inlineHighlightMessages,
              onChanged: (v) => store.updateConfig(
                (c) => c.copyWith(inlineHighlightMessages: v),
              ),
            ),
            Builder(
              builder: (context) {
                const codes = CurrencyConverterService.defaultCurrencyOptions;
                final currentValue = codes.contains(config.inlineDefaultCurrency)
                    ? config.inlineDefaultCurrency
                    : 'auto';
                final resolved =
                    CurrencyConverterService.instance.resolveTargetCurrency(
                  config,
                  selfPhone: store.session.selfPhone,
                );
                return ExteraSettingsPickerRow<String>(
                  palette: p,
                  config: config,
                  fontFamily: fontFamily,
                  title: 'Default Currency',
                  subtitle: currentValue == 'auto'
                      ? 'Auto ($resolved)'
                      : 'Target currency for inline & tapped prices',
                  value: currentValue,
                  valueLabel: currentValue == 'auto' ? 'Auto' : currentValue,
                  options: codes
                      .map(
                        (code) => ExteraPickerOption<String>(
                          value: code,
                          label: code == 'auto' ? 'Auto' : code,
                        ),
                      )
                      .toList(growable: false),
                  onChanged: (next) => store.updateConfig(
                    (c) => c.copyWith(inlineDefaultCurrency: next),
                  ),
                );
              },
            ),
            _CurrencyRatesStatusRow(
              store: store,
              palette: p,
              config: config,
              fontFamily: fontFamily,
            ),
          ],
        ),
        ExteraSectionCaption(
          text:
              "Type an amount or expression ending with '=' in the composer (e.g. 100 usd =), or tap highlighted prices in messages.",
          palette: p,
          fontFamily: fontFamily,
        ),
      ],
    );
  }

  static ExteraConfig cfgOrDefault(ExteraConfig c) => c;
}

class _CurrencyRatesStatusRow extends StatefulWidget {
  const _CurrencyRatesStatusRow({
    required this.store,
    required this.palette,
    required this.config,
    required this.fontFamily,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final ExteraConfig config;
  final String? fontFamily;

  @override
  State<_CurrencyRatesStatusRow> createState() =>
      _CurrencyRatesStatusRowState();
}

class _CurrencyRatesStatusRowState extends State<_CurrencyRatesStatusRow> {
  bool _wasRefreshing = false;

  double? get _tonUsd {
    final rate = widget.store.walletState.tonUsdRate;
    return rate > 0 ? rate : null;
  }

  @override
  void initState() {
    super.initState();
    final svc = CurrencyConverterService.instance;
    if (svc.lastUpdatedAt == null && !svc.isRefreshing) {
      svc.ensureFresh(tonUsd: _tonUsd);
    }
    _wasRefreshing = svc.isRefreshing;
    svc.addListener(_onRatesChanged);
  }

  @override
  void dispose() {
    CurrencyConverterService.instance.removeListener(_onRatesChanged);
    super.dispose();
  }

  void _onRatesChanged() {
    final svc = CurrencyConverterService.instance;
    final wasRefreshing = _wasRefreshing;
    _wasRefreshing = svc.isRefreshing;
    if (!mounted) {
      return;
    }
    if (wasRefreshing && !svc.isRefreshing && svc.lastUpdatedAt != null) {
      widget.store.showToast('Exchange rates updated');
    }
    setState(() {});
  }

  void _triggerRefresh() {
    final svc = CurrencyConverterService.instance;
    svc.ensureFresh(tonUsd: _tonUsd, force: true);
    if (mounted) {
      setState(() {});
    }
  }

  static String _formatUpdated(DateTime? dt) {
    if (dt == null) {
      return 'Rates not yet synced · Tap to fetch';
    }
    final diff = DateTime.now().difference(dt);
    if (diff.inSeconds < 60) {
      return 'Updated just now';
    }
    if (diff.inMinutes < 60) {
      return 'Updated ${diff.inMinutes}m ago';
    }
    final local = dt.toLocal();
    final hh = local.hour.toString().padLeft(2, '0');
    final mm = local.minute.toString().padLeft(2, '0');
    return 'Updated $hh:$mm';
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final svc = CurrencyConverterService.instance;
    final refreshing = svc.isRefreshing;
    return ExteraSettingsRow(
      palette: p,
      fontFamily: widget.fontFamily,
      title: 'Refresh Rates',
      subtitle: refreshing
          ? 'Updating live fiat & TON/Stars rates…'
          : _formatUpdated(svc.lastUpdatedAt),
      trailing: refreshing
          ? ExteraM3Loader(
              color: p.accent,
              size: 18,
              enabled: widget.config.newLoadingStyle,
            )
          : Text(
              'Refresh',
              style: TextStyle(
                color: p.accent,
                fontSize: 14.5,
                fontWeight: FontWeight.w500,
                fontFamily: widget.fontFamily,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
            ),
      onTap: refreshing ? null : _triggerRefresh,
    );
  }
}
