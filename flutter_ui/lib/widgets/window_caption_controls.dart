import 'package:flutter/material.dart';

import '../bridge/native_bridge.dart';
import '../theme/extera_theme.dart';
import 'solar_icon.dart';

class WindowCaptionControls extends StatelessWidget {
  const WindowCaptionControls({
    super.key,
    required this.bridge,
    required this.palette,
    this.visible = true,
    this.isMaximized = false,
  });

  final NativeBridge bridge;
  final ExteraPalette palette;
  final bool visible;
  final bool isMaximized;

  @override
  Widget build(BuildContext context) {
    if (!visible) {
      return const SizedBox.shrink();
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        _CaptionButton(
          tooltip: 'Minimize',
          icon: 'minimize',
          palette: palette,
          onPressed: bridge.minimizeWindow,
        ),
        const SizedBox(width: 4),
        _CaptionButton(
          tooltip: isMaximized ? 'Restore' : 'Maximize',
          icon: isMaximized ? 'copy' : 'maximize',
          palette: palette,
          onPressed: bridge.toggleMaximizeWindow,
        ),
        const SizedBox(width: 4),
        _CaptionButton(
          tooltip: 'Close',
          icon: 'close',
          palette: palette,
          hoverColor: palette.danger.withValues(alpha: 0.20),
          onPressed: bridge.closeWindow,
        ),
      ],
    );
  }
}

class _CaptionButton extends StatefulWidget {
  const _CaptionButton({
    required this.tooltip,
    required this.icon,
    required this.palette,
    required this.onPressed,
    this.hoverColor,
  });

  final String tooltip;
  final String icon;
  final ExteraPalette palette;
  final VoidCallback onPressed;
  final Color? hoverColor;

  @override
  State<_CaptionButton> createState() => _CaptionButtonState();
}

class _CaptionButtonState extends State<_CaptionButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onPressed,
        child: Tooltip(
          message: widget.tooltip,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            curve: Curves.easeOutCubic,
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: _hovered
                  ? (widget.hoverColor ?? widget.palette.hoverRow)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(8),
            ),
            alignment: Alignment.center,
            child: SolarIcon(
              widget.icon,
              size: 14.0,
              color: _hovered
                  ? widget.palette.iconPrimary
                  : widget.palette.iconSecondary,
            ),
          ),
        ),
      ),
    );
  }
}
