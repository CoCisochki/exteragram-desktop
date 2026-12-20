import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/chat_models.dart';
import '../state/chat_store.dart';
import '../theme/extera_theme.dart';
import 'glass_surface.dart';
import 'solar_icon.dart';

const List<String> _kQuickReactions = <String>[
  '👍',
  '❤️',
  '🔥',
  '😂',
  '😮',
  '😢',
  '🙏',
];

class ChatViewActionScope extends InheritedWidget {
  const ChatViewActionScope({
    super.key,
    this.onMessagePinned,
    this.onSelectMessage,
    required super.child,
  });

  final ValueChanged<ChatMessage>? onMessagePinned;
  final ValueChanged<ChatMessage>? onSelectMessage;

  static ChatViewActionScope? maybeOf(BuildContext context) {
    return context.dependOnInheritedWidgetOfExactType<ChatViewActionScope>();
  }

  @override
  bool updateShouldNotify(covariant ChatViewActionScope oldWidget) {
    return oldWidget.onMessagePinned != onMessagePinned ||
        oldWidget.onSelectMessage != onSelectMessage;
  }
}

Future<void> showMessageContextMenu({
  required BuildContext context,
  required Offset globalPosition,
  required Rect? bubbleRect,
  required Widget bubblePreview,
  required ChatMessage message,
  required ChatStore store,
  required VoidCallback onReply,
  VoidCallback? onEdit,
  VoidCallback? onForward,
  VoidCallback? onPin,
  ValueChanged<String>? onReact,
  VoidCallback? onTranslate,
  VoidCallback? onEditHistory,
  VoidCallback? onSaveToDownloads,
  VoidCallback? onSelect,
}) {
  final scope = ChatViewActionScope.maybeOf(context);
  final config = store.config;
  final palette = store.palette;
  final hasText = message.text.isNotEmpty;
  final isElevated = config.elevatedMessageMenu && bubbleRect != null;

  final effectivePin = onPin == null
      ? null
      : () {
          onPin();
          scope?.onMessagePinned?.call(message);
        };
  final effectiveSave = onSaveToDownloads ??
      (message.mediaType != 'none'
          ? () => store.saveMediaToDownloads(message)
          : null);
  final effectiveSelect = onSelect ??
      (scope?.onSelectMessage != null
          ? () => scope!.onSelectMessage!(message)
          : null);

  final duration = Material3Tokens.durationFor(
    config.transitionMode,
    springMs: 240,
    standardMs: 150,
  );

  final canDeleteAll = message.isOut ||
      (store.peerInfo?.peerId == message.peerId &&
          store.peerInfo?.peerKind == 'user');
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Dismiss message menu',
    barrierColor: Colors.transparent,
    transitionDuration: duration,
    pageBuilder: (dialogCtx, _, __) {
      return _MessageContextMenuOverlay(
        dialogContext: dialogCtx,
        globalPosition: globalPosition,
        bubbleRect: bubbleRect,
        bubblePreview: bubblePreview,
        message: message,
        palette: palette,
        hasText: hasText,
        isElevated: isElevated,
        menuStyle: config.messageMenuStyle,
        glassSurfaceStyle: config.glassSurfaceStyle,
        glassOutlineStyle: config.glassOutlineStyle,
        transitionMode: config.transitionMode,
        groupMenu: config.groupMessageMenu,
        fontFamily: ExteraTypography.fontFamily(config.fontMode),
        onReply: onReply,
        onCopy: () {
          Clipboard.setData(ClipboardData(text: message.text));
          store.showToast('Copied to clipboard');
        },
        onEdit: onEdit,
        onForward: onForward,
        onPin: effectivePin,
        onReact: onReact,
        onTranslate: onTranslate,
        onEditHistory: onEditHistory,
        onSaveToDownloads: effectiveSave,
        onSelect: effectiveSelect,
        onDeleteMe: () => store.deleteMessage(message, revoke: false),
        onDeleteAll: canDeleteAll
            ? () => store.deleteMessage(message, revoke: true)
            : null,
      );
    },
    transitionBuilder: (dialogCtx, animation, secondaryAnimation, child) {
      return FadeTransition(
        opacity: animation,
        child: child,
      );
    },
  );
}

class _MessageContextMenuOverlay extends StatefulWidget {
  const _MessageContextMenuOverlay({
    required this.dialogContext,
    required this.globalPosition,
    required this.bubbleRect,
    required this.bubblePreview,
    required this.message,
    required this.palette,
    required this.hasText,
    required this.isElevated,
    required this.menuStyle,
    required this.glassSurfaceStyle,
    required this.glassOutlineStyle,
    required this.transitionMode,
    required this.groupMenu,
    required this.fontFamily,
    required this.onReply,
    required this.onCopy,
    required this.onEdit,
    required this.onForward,
    required this.onPin,
    required this.onReact,
    required this.onTranslate,
    required this.onEditHistory,
    required this.onSaveToDownloads,
    required this.onSelect,
    required this.onDeleteMe,
    required this.onDeleteAll,
  });

  final BuildContext dialogContext;
  final Offset globalPosition;
  final Rect? bubbleRect;
  final Widget bubblePreview;
  final ChatMessage message;
  final ExteraPalette palette;
  final bool hasText;
  final bool isElevated;
  final MessageMenuStyle menuStyle;
  final GlassSurfaceStyle glassSurfaceStyle;
  final GlassOutlineStyle glassOutlineStyle;
  final TransitionMode transitionMode;
  final bool groupMenu;
  final String fontFamily;
  final VoidCallback onReply;
  final VoidCallback onCopy;
  final VoidCallback? onEdit;
  final VoidCallback? onForward;
  final VoidCallback? onPin;
  final ValueChanged<String>? onReact;
  final VoidCallback? onTranslate;
  final VoidCallback? onEditHistory;
  final VoidCallback? onSaveToDownloads;
  final VoidCallback? onSelect;
  final VoidCallback onDeleteMe;
  final VoidCallback? onDeleteAll;

  @override
  State<_MessageContextMenuOverlay> createState() =>
      _MessageContextMenuOverlayState();
}

class _MessageContextMenuOverlayState extends State<_MessageContextMenuOverlay>
    with SingleTickerProviderStateMixin {
  static const double _menuWidth = 252.0;
  static const double _capsuleHeight = 44.0;
  static const double _capsuleGap = 8.0;
  static const double _rowHeight = 38.0;
  static const double _margin = 14.0;
  static const double _gap = 8.0;

  late final AnimationController _entryController;
  final FocusNode _focusNode = FocusNode();

  @override
  void initState() {
    super.initState();
    _entryController = AnimationController(
      vsync: this,
      duration: Material3Tokens.durationFor(
        widget.transitionMode,
        springMs: 260,
        standardMs: 160,
      ),
    )..forward();
  }

  @override
  void dispose() {
    _entryController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _closeAndRun(VoidCallback? action) {
    Navigator.of(widget.dialogContext).pop();
    action?.call();
  }

  GlassSurfaceStyle get _effectiveSurfaceStyle {
    return switch (widget.menuStyle) {
      MessageMenuStyle.defaultSolid => GlassSurfaceStyle.solid,
      MessageMenuStyle.frosted => GlassSurfaceStyle.frosted,
      MessageMenuStyle.glass =>
        widget.glassSurfaceStyle == GlassSurfaceStyle.solid
            ? GlassSurfaceStyle.frosted
            : widget.glassSurfaceStyle,
    };
  }

  GlassOutlineStyle get _effectiveOutlineStyle {
    return widget.menuStyle == MessageMenuStyle.glass
        ? widget.glassOutlineStyle
        : GlassOutlineStyle.hidden;
  }

  List<_MenuActionSpec> _buildPrimarySpecs() {
    final p = widget.palette;
    final grouped = widget.groupMenu;
    return <_MenuActionSpec>[
      if (!grouped)
        _MenuActionSpec(
          icon: 'reply',
          label: 'Reply',
          color: p.textPrimary,
          hoverColor: p.hoverRow,
          onTap: () => _closeAndRun(widget.onReply),
        ),
      if (!grouped && widget.hasText)
        _MenuActionSpec(
          icon: 'copy',
          label: 'Copy Text',
          color: p.textPrimary,
          hoverColor: p.hoverRow,
          onTap: () => _closeAndRun(widget.onCopy),
        ),
      if (!grouped && widget.onForward != null)
        _MenuActionSpec(
          icon: 'forward',
          label: 'Forward',
          color: p.textPrimary,
          hoverColor: p.hoverRow,
          onTap: () => _closeAndRun(widget.onForward),
        ),
      if (!grouped && widget.onPin != null)
        _MenuActionSpec(
          icon: 'pin',
          label: 'Pin',
          color: p.textPrimary,
          hoverColor: p.hoverRow,
          onTap: () => _closeAndRun(widget.onPin),
        ),
      if (widget.onEdit != null)
        _MenuActionSpec(
          icon: 'edit',
          label: 'Edit',
          color: p.textPrimary,
          hoverColor: p.hoverRow,
          onTap: () => _closeAndRun(widget.onEdit),
        ),
      if (widget.onTranslate != null)
        _MenuActionSpec(
          icon: 'translate',
          label: 'Translate',
          color: p.textPrimary,
          hoverColor: p.hoverRow,
          onTap: () => _closeAndRun(widget.onTranslate),
        ),
      if (widget.onEditHistory != null)
        _MenuActionSpec(
          icon: 'history',
          label: 'Edit History',
          color: p.textPrimary,
          hoverColor: p.hoverRow,
          onTap: () => _closeAndRun(widget.onEditHistory),
        ),
      if (widget.onSaveToDownloads != null)
        _MenuActionSpec(
          icon: 'download',
          label: 'Save to Downloads',
          color: p.textPrimary,
          hoverColor: p.hoverRow,
          onTap: () => _closeAndRun(widget.onSaveToDownloads),
        ),
      if (widget.onSelect != null)
        _MenuActionSpec(
          icon: 'check',
          label: 'Select',
          color: p.textPrimary,
          hoverColor: p.hoverRow,
          onTap: () => _closeAndRun(widget.onSelect),
        ),
    ];
  }

  List<_MenuActionSpec> _buildDestructiveSpecs() {
    final p = widget.palette;
    return <_MenuActionSpec>[
      if (!widget.groupMenu || widget.onDeleteAll != null)
        _MenuActionSpec(
          icon: 'delete',
          label: 'Delete for me',
          color: p.danger,
          hoverColor: p.danger.withValues(alpha: 0.12),
          onTap: () => _closeAndRun(widget.onDeleteMe),
        ),
      if (widget.onDeleteAll != null)
        _MenuActionSpec(
          icon: 'delete',
          label: 'Delete for everyone',
          color: p.danger,
          hoverColor: p.danger.withValues(alpha: 0.12),
          onTap: () => _closeAndRun(widget.onDeleteAll!),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    final primarySpecs = _buildPrimarySpecs();
    final destructiveSpecs = _buildDestructiveSpecs();
    final totalItems = primarySpecs.length + destructiveSpecs.length;
    final rawMenuHeight = (totalItems * _rowHeight) +
        21.0 +
        (widget.groupMenu ? 49.0 : 0.0);
    final maxPopupHeight = math.max(180.0, screen.height - (_margin * 2));
    final maxMenuHeight =
        math.max(120.0, maxPopupHeight - _capsuleHeight - _capsuleGap);
    final menuHeight = math.min(rawMenuHeight, maxMenuHeight);
    final popupHeight = _capsuleHeight + _capsuleGap + menuHeight;

    double? liftedLeft;
    double? liftedTop;
    double popupLeft;
    double popupTop;

    if (widget.isElevated && widget.bubbleRect != null) {
      final rect = widget.bubbleRect!;
      final maxBubbleLeft =
          math.max(_margin, screen.width - rect.width - _margin);
      liftedLeft = rect.left.clamp(_margin, maxBubbleLeft);

      if (rect.height + _gap + popupHeight <= screen.height - (_margin * 2)) {
        final maxTop =
            screen.height - _margin - rect.height - _gap - popupHeight;
        liftedTop = rect.top.clamp(_margin, math.max(_margin, maxTop));
        popupTop = liftedTop + rect.height + _gap;
      } else {
        liftedTop = _margin;
        final maxMenuTop =
            math.max(_margin, screen.height - _margin - popupHeight);
        popupTop = maxMenuTop.clamp(_margin, maxMenuTop);
      }

      if (widget.message.isOut) {
        popupLeft = (liftedLeft + rect.width - _menuWidth).clamp(
          _margin,
          math.max(_margin, screen.width - _menuWidth - _margin),
        );
      } else {
        popupLeft = liftedLeft.clamp(
          _margin,
          math.max(_margin, screen.width - _menuWidth - _margin),
        );
      }
    } else {
      final fitsRight =
          widget.globalPosition.dx + _menuWidth + _margin <= screen.width;
      popupLeft = fitsRight
          ? widget.globalPosition.dx.clamp(
              _margin,
              math.max(_margin, screen.width - _menuWidth - _margin),
            )
          : (widget.globalPosition.dx - _menuWidth).clamp(
              _margin,
              math.max(_margin, screen.width - _menuWidth - _margin),
            );

      final fitsBelow =
          widget.globalPosition.dy + popupHeight + _margin <= screen.height;
      popupTop = fitsBelow
          ? widget.globalPosition.dy.clamp(
              _margin,
              math.max(_margin, screen.height - popupHeight - _margin),
            )
          : (widget.globalPosition.dy - popupHeight).clamp(
              _margin,
              math.max(_margin, screen.height - popupHeight - _margin),
            );
    }

    final curve = Material3Tokens.curveFor(widget.transitionMode);
    final capsuleAnim = CurvedAnimation(
      parent: _entryController,
      curve: Interval(0.0, 0.72, curve: curve),
    );
    final menuAnim = CurvedAnimation(
      parent: _entryController,
      curve: Interval(0.06, 0.88, curve: curve),
    );

    final reactionCapsule = FadeTransition(
      opacity: capsuleAnim,
      child: ScaleTransition(
        scale: Tween<double>(begin: 0.86, end: 1.0).animate(capsuleAnim),
        alignment:
            widget.message.isOut ? Alignment.bottomRight : Alignment.bottomLeft,
        child: _buildReactionCapsule(),
      ),
    );

    final menuCard = FadeTransition(
      opacity: menuAnim,
      child: ScaleTransition(
        scale: Tween<double>(begin: 0.90, end: 1.0).animate(menuAnim),
        alignment:
            widget.message.isOut ? Alignment.topRight : Alignment.topLeft,
        child: _buildMenuCard(
          primarySpecs,
          destructiveSpecs,
          curve,
          maxMenuHeight,
        ),
      ),
    );

    return Focus(
      focusNode: _focusNode,
      autofocus: true,
      onKeyEvent: (_, event) {
        if (event is KeyDownEvent &&
            event.logicalKey == LogicalKeyboardKey.escape) {
          Navigator.of(widget.dialogContext).pop();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: Material(
        type: MaterialType.transparency,
        child: Stack(
          children: <Widget>[
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => Navigator.of(widget.dialogContext).pop(),
                onSecondaryTap: () => Navigator.of(widget.dialogContext).pop(),
                child: widget.isElevated
                    ? ClipRect(
                        child: BackdropFilter(
                          filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                          child: ColoredBox(
                            color: Colors.black.withValues(alpha: 0.36),
                          ),
                        ),
                      )
                    : const SizedBox.expand(),
              ),
            ),
            if (widget.isElevated &&
                widget.bubbleRect != null &&
                liftedLeft != null &&
                liftedTop != null)
              Positioned(
                left: liftedLeft,
                top: liftedTop,
                width: widget.bubbleRect!.width,
                child: IgnorePointer(
                  child: SelectionContainer.disabled(
                    child: widget.bubblePreview,
                  ),
                ),
              ),
            Positioned(
              left: popupLeft,
              top: popupTop,
              width: _menuWidth,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  reactionCapsule,
                  const SizedBox(height: _capsuleGap),
                  menuCard,
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildReactionCapsule() {
    final p = widget.palette;
    final curve = Material3Tokens.curveFor(widget.transitionMode);
    final duration = Material3Tokens.durationFor(
      widget.transitionMode,
      springMs: 180,
      standardMs: 120,
    );
    final chosenSet = widget.message.reactions
        .where((r) => r.chosen && r.emoji.isNotEmpty)
        .map((r) => r.emoji)
        .toSet();

    return GlassSurface(
      palette: p,
      baseColor: p.elevatedBg,
      surfaceStyle: _effectiveSurfaceStyle,
      outlineStyle: _effectiveOutlineStyle,
      borderRadius: BorderRadius.circular(_capsuleHeight / 2),
      height: _capsuleHeight,
      padding: const EdgeInsets.symmetric(horizontal: 7),
      shadows: <BoxShadow>[
        BoxShadow(
          color: p.isDark ? const Color(0x42000000) : const Color(0x24000000),
          blurRadius: 20,
          offset: const Offset(0, 6),
        ),
      ],
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: <Widget>[
          for (final emoji in _kQuickReactions)
            _QuickReactionButton(
              emoji: emoji,
              selected: chosenSet.contains(emoji),
              accentSoft: p.accentSoft,
              hoverColor: p.hoverRow,
              duration: duration,
              curve: curve,
              onTap: () => _closeAndRun(() => widget.onReact?.call(emoji)),
            ),
        ],
      ),
    );
  }

  Widget _buildMenuCard(
    List<_MenuActionSpec> primarySpecs,
    List<_MenuActionSpec> destructiveSpecs,
    Curve curve,
    double maxHeight,
  ) {
    final p = widget.palette;
    final radius = widget.menuStyle == MessageMenuStyle.glass ? 22.0 : 16.0;
    final totalCount = primarySpecs.length + destructiveSpecs.length;

    return GlassSurface(
      palette: p,
      baseColor: p.elevatedBg,
      surfaceStyle: _effectiveSurfaceStyle,
      outlineStyle: _effectiveOutlineStyle,
      borderRadius: BorderRadius.circular(radius),
      padding: const EdgeInsets.symmetric(vertical: 6),
      shadows: <BoxShadow>[
        BoxShadow(
          color: p.isDark ? const Color(0x46000000) : const Color(0x26000000),
          blurRadius: 24,
          offset: const Offset(0, 8),
        ),
      ],
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (widget.groupMenu) ...<Widget>[
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 2, 8, 6),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: <Widget>[
                      _QuickIconButton(
                        icon: 'reply',
                        tooltip: 'Reply',
                        color: p.textPrimary,
                        hoverColor: p.hoverRow,
                        onTap: () => _closeAndRun(widget.onReply),
                      ),
                      _QuickIconButton(
                        icon: 'copy',
                        tooltip: 'Copy',
                        enabled: widget.hasText,
                        color: p.textPrimary,
                        hoverColor: p.hoverRow,
                        onTap: () => _closeAndRun(widget.onCopy),
                      ),
                      _QuickIconButton(
                        icon: 'forward',
                        tooltip: 'Forward',
                        enabled: widget.onForward != null,
                        color: p.textPrimary,
                        hoverColor: p.hoverRow,
                        onTap: () => _closeAndRun(widget.onForward),
                      ),
                      _QuickIconButton(
                        icon: 'pin',
                        tooltip: 'Pin',
                        enabled: widget.onPin != null,
                        color: p.textPrimary,
                        hoverColor: p.hoverRow,
                        onTap: () => _closeAndRun(widget.onPin),
                      ),
                      _QuickIconButton(
                        icon: 'delete',
                        tooltip: 'Delete',
                        color: p.danger,
                        hoverColor: p.danger.withValues(alpha: 0.12),
                        onTap: () => _closeAndRun(widget.onDeleteMe),
                      ),
                    ],
                  ),
                ),
                Container(
                  height: 0.75,
                  margin: const EdgeInsets.fromLTRB(12, 0, 12, 4),
                  color: p.divider.withValues(alpha: p.isDark ? 0.42 : 0.72),
                ),
              ],
              for (var i = 0; i < primarySpecs.length; i++)
                _CascadeMenuItem(
                  controller: _entryController,
                  index: i,
                  totalCount: totalCount,
                  curve: curve,
                  child: _MenuActionRow(
                    icon: primarySpecs[i].icon,
                    label: primarySpecs[i].label,
                    color: primarySpecs[i].color,
                    hoverColor: primarySpecs[i].hoverColor,
                    fontFamily: widget.fontFamily,
                    onTap: primarySpecs[i].onTap,
                  ),
                ),
              if (primarySpecs.isNotEmpty &&
                  destructiveSpecs.isNotEmpty)
                Container(
                  height: 0.75,
                  margin: const EdgeInsets.fromLTRB(44, 4, 12, 4),
                  color: p.divider.withValues(alpha: p.isDark ? 0.42 : 0.72),
                ),
              for (var j = 0; j < destructiveSpecs.length; j++)
                _CascadeMenuItem(
                  controller: _entryController,
                  index: primarySpecs.length + j,
                  totalCount: totalCount,
                  curve: curve,
                  child: _MenuActionRow(
                    icon: destructiveSpecs[j].icon,
                    label: destructiveSpecs[j].label,
                    color: destructiveSpecs[j].color,
                    hoverColor: destructiveSpecs[j].hoverColor,
                    fontFamily: widget.fontFamily,
                    onTap: destructiveSpecs[j].onTap,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MenuActionSpec {
  const _MenuActionSpec({
    required this.icon,
    required this.label,
    required this.color,
    required this.hoverColor,
    required this.onTap,
  });

  final String icon;
  final String label;
  final Color color;
  final Color hoverColor;
  final VoidCallback onTap;
}

class _CascadeMenuItem extends StatelessWidget {
  const _CascadeMenuItem({
    required this.controller,
    required this.index,
    required this.totalCount,
    required this.curve,
    required this.child,
  });

  final Animation<double> controller;
  final int index;
  final int totalCount;
  final Curve curve;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final step = totalCount > 1 ? 0.36 / totalCount : 0.0;
    final start = (0.08 + index * step).clamp(0.0, 0.72);
    final end = (start + 0.48).clamp(start + 0.05, 1.0);
    final span = math.max(0.01, end - start);
    return AnimatedBuilder(
      animation: controller,
      builder: (_, itemChild) {
        final raw = ((controller.value - start) / span).clamp(0.0, 1.0);
        final t = curve.transform(raw).clamp(0.0, 1.0);
        return Opacity(
          opacity: t,
          child: Transform.translate(
            offset: Offset(0, (1.0 - t) * 6.0),
            child: itemChild,
          ),
        );
      },
      child: child,
    );
  }
}

class _QuickReactionButton extends StatefulWidget {
  const _QuickReactionButton({
    required this.emoji,
    required this.selected,
    required this.accentSoft,
    required this.hoverColor,
    required this.duration,
    required this.curve,
    required this.onTap,
  });

  final String emoji;
  final bool selected;
  final Color accentSoft;
  final Color hoverColor;
  final Duration duration;
  final Curve curve;
  final VoidCallback onTap;

  @override
  State<_QuickReactionButton> createState() => _QuickReactionButtonState();
}

class _QuickReactionButtonState extends State<_QuickReactionButton> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final scale = _pressed ? 0.88 : (_hovered ? 1.24 : 1.0);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() {
        _hovered = false;
        _pressed = false;
      }),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => _pressed = true),
        onTapUp: (_) {
          setState(() => _pressed = false);
          widget.onTap();
        },
        onTapCancel: () => setState(() => _pressed = false),
        child: Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: widget.selected
                ? widget.accentSoft
                : (_hovered ? widget.hoverColor : Colors.transparent),
            shape: BoxShape.circle,
          ),
          alignment: Alignment.center,
          child: AnimatedScale(
            scale: scale,
            duration: widget.duration,
            curve: widget.curve,
            child: Text(
              widget.emoji,
              style: const TextStyle(
                fontSize: 18,
                height: 1.1,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _QuickIconButton extends StatefulWidget {
  const _QuickIconButton({
    required this.icon,
    required this.tooltip,
    required this.color,
    required this.hoverColor,
    required this.onTap,
    this.enabled = true,
  });

  final String icon;
  final String tooltip;
  final Color color;
  final Color hoverColor;
  final VoidCallback onTap;
  final bool enabled;

  @override
  State<_QuickIconButton> createState() => _QuickIconButtonState();
}

class _QuickIconButtonState extends State<_QuickIconButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final effectiveColor = widget.enabled
        ? widget.color
        : widget.color.withValues(alpha: 0.36);

    return Tooltip(
      message: widget.tooltip,
      child: MouseRegion(
        cursor:
            widget.enabled ? SystemMouseCursors.click : MouseCursor.defer,
        onEnter: (_) {
          if (widget.enabled) {
            setState(() => _hovered = true);
          }
        },
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.enabled ? widget.onTap : null,
          child: Container(
            width: 40,
            height: 36,
            decoration: BoxDecoration(
              color: (_hovered && widget.enabled)
                  ? widget.hoverColor
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(100),
            ),
            alignment: Alignment.center,
            child: SolarIcon(
              widget.icon,
              size: 19,
              color: effectiveColor,
            ),
          ),
        ),
      ),
    );
  }
}

class _MenuActionRow extends StatefulWidget {
  const _MenuActionRow({
    required this.icon,
    required this.label,
    required this.color,
    required this.hoverColor,
    required this.fontFamily,
    required this.onTap,
  });

  final String icon;
  final String label;
  final Color color;
  final Color hoverColor;
  final String fontFamily;
  final VoidCallback onTap;

  @override
  State<_MenuActionRow> createState() => _MenuActionRowState();
}

class _MenuActionRowState extends State<_MenuActionRow> {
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
        child: Container(
          height: 38,
          margin: const EdgeInsets.symmetric(horizontal: 5),
          padding: const EdgeInsets.symmetric(horizontal: 11),
          decoration: BoxDecoration(
            color: _hovered ? widget.hoverColor : Colors.transparent,
            borderRadius: BorderRadius.circular(100),
          ),
          child: Row(
            children: <Widget>[
              SolarIcon(widget.icon, size: 20, color: widget.color),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  widget.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: widget.color,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w500,
                    fontFamily: widget.fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
