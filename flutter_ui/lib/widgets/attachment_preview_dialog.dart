import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../state/extera_config.dart';
import '../theme/extera_theme.dart';
import 'extera_m3_controls.dart';
import 'glass_surface.dart';
import 'solar_icon.dart';

class AttachmentPreviewDialog extends StatefulWidget {
  const AttachmentPreviewDialog({
    super.key,
    required this.palette,
    required this.config,
    required this.paths,
    required this.onRemove,
    required this.onSend,
    required this.onCancel,
  });

  final ExteraPalette palette;
  final ExteraConfig config;
  final List<String> paths;
  final ValueChanged<int> onRemove;
  final void Function(String caption, bool compressImages) onSend;
  final VoidCallback onCancel;

  @override
  State<AttachmentPreviewDialog> createState() =>
      _AttachmentPreviewDialogState();
}

class _AttachmentPreviewDialogState extends State<AttachmentPreviewDialog> {
  final TextEditingController _captionCtrl = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  bool _compressImages = true;

  @override
  void dispose() {
    _captionCtrl.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  static bool _isImageFile(String path) {
    final lower = path.toLowerCase();
    return lower.endsWith('.png') ||
        lower.endsWith('.jpg') ||
        lower.endsWith('.jpeg') ||
        lower.endsWith('.webp');
  }

  static String _formatSize(String path) {
    try {
      final bytes = File(path).lengthSync();
      if (bytes < 1024) return '$bytes B';
      if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    } on Object {
      return '';
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final config = widget.config;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final hasAnyImage = widget.paths.any(_isImageFile);

    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.escape): widget.onCancel,
      },
      child: Focus(
        autofocus: true,
        child: Material(
          type: MaterialType.transparency,
          child: Stack(
            children: <Widget>[
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: widget.onCancel,
                  child: Container(color: const Color(0x88000000)),
                ),
              ),
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: GlassSurface(
                    palette: p,
                    baseColor: p.cardBg,
                    surfaceStyle: config.glassSurfaceStyle ==
                            GlassSurfaceStyle.solid
                        ? GlassSurfaceStyle.frosted
                        : config.glassSurfaceStyle,
                    outlineStyle: config.glassOutlineStyle ==
                            GlassOutlineStyle.hidden
                        ? GlassOutlineStyle.glare
                        : config.glassOutlineStyle,
                    borderRadius: BorderRadius.circular(22),
                    padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        Row(
                          children: <Widget>[
                            Expanded(
                              child: Text(
                                widget.paths.length == 1
                                    ? 'Send Media'
                                    : 'Send ${widget.paths.length} Files',
                                style: TextStyle(
                                  color: p.textPrimary,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                  fontFamily: fontFamily,
                                  fontFamilyFallback:
                                      ExteraTypography.fallbackChain,
                                ),
                              ),
                            ),
                            MouseRegion(
                              cursor: SystemMouseCursors.click,
                              child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: widget.onCancel,
                                child: SizedBox(
                                  width: 30,
                                  height: 30,
                                  child: Center(
                                    child: SolarIcon(
                                      'close',
                                      size: 16,
                                      color: p.textSecondary,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxHeight: 240),
                          child: ListView.separated(
                            shrinkWrap: true,
                            itemCount: widget.paths.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: 8),
                            itemBuilder: (context, idx) {
                              final path = widget.paths[idx];
                              final name = path.split(RegExp(r'[/\\]')).last;
                              final isImg = _isImageFile(path);
                              final sizeText = _formatSize(path);
                              return Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: p.searchBg.withValues(alpha: 0.65),
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: Row(
                                  children: <Widget>[
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(10),
                                      child: SizedBox(
                                        width: 56,
                                        height: 56,
                                        child: isImg
                                            ? Image.file(
                                                File(path),
                                                fit: BoxFit.cover,
                                                cacheWidth: 160,
                                                errorBuilder: (_, __, ___) =>
                                                    ColoredBox(
                                                  color: p.accentSoft,
                                                  child: Center(
                                                    child: SolarIcon(
                                                      'photo',
                                                      size: 20,
                                                      color: p.accent,
                                                    ),
                                                  ),
                                                ),
                                              )
                                            : ColoredBox(
                                                color: p.accentSoft,
                                                child: Center(
                                                  child: SolarIcon(
                                                    'file',
                                                    size: 22,
                                                    color: p.accent,
                                                  ),
                                                ),
                                              ),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        mainAxisSize: MainAxisSize.min,
                                        children: <Widget>[
                                          Text(
                                            name,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              color: p.textPrimary,
                                              fontSize: 13.5,
                                              fontWeight: FontWeight.w500,
                                              fontFamily: fontFamily,
                                              fontFamilyFallback:
                                                  ExteraTypography
                                                      .fallbackChain,
                                            ),
                                          ),
                                          if (sizeText.isNotEmpty) ...<Widget>[
                                            const SizedBox(height: 2),
                                            Text(
                                              sizeText,
                                              style: TextStyle(
                                                color: p.textSecondary,
                                                fontSize: 11.5,
                                                fontFamily: fontFamily,
                                                fontFamilyFallback:
                                                    ExteraTypography
                                                        .fallbackChain,
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                    MouseRegion(
                                      cursor: SystemMouseCursors.click,
                                      child: GestureDetector(
                                        behavior: HitTestBehavior.opaque,
                                        onTap: () => widget.onRemove(idx),
                                        child: SizedBox(
                                          width: 30,
                                          height: 30,
                                          child: Center(
                                            child: SolarIcon(
                                              'close',
                                              size: 14,
                                              color: p.textSecondary,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                        ),
                        if (hasAnyImage) ...<Widget>[
                          const SizedBox(height: 12),
                          GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => setState(
                              () => _compressImages = !_compressImages,
                            ),
                            child: Row(
                              children: <Widget>[
                                Expanded(
                                  child: Text(
                                    'Compress images',
                                    style: TextStyle(
                                      color: p.textPrimary,
                                      fontSize: 13.5,
                                      fontFamily: fontFamily,
                                      fontFamilyFallback:
                                          ExteraTypography.fallbackChain,
                                    ),
                                  ),
                                ),
                                ExteraM3Switch(
                                  palette: p,
                                  value: _compressImages,
                                  md3: config.md3Controls,
                                  transitionMode: config.transitionMode,
                                  onChanged: (v) =>
                                      setState(() => _compressImages = v),
                                ),
                              ],
                            ),
                          ),
                        ],
                        const SizedBox(height: 12),
                        Container(
                          decoration: BoxDecoration(
                            color: p.searchBg.withValues(alpha: 0.78),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          child: TextField(
                            controller: _captionCtrl,
                            focusNode: _focusNode,
                            autofocus: true,
                            minLines: 1,
                            maxLines: 4,
                            textInputAction: TextInputAction.send,
                            onSubmitted: (_) => widget.onSend(
                              _captionCtrl.text,
                              _compressImages,
                            ),
                            style: TextStyle(
                              color: p.textPrimary,
                              fontSize: 13.5,
                              fontFamily: fontFamily,
                              fontFamilyFallback: ExteraTypography.fallbackChain,
                            ),
                            cursorColor: p.accent,
                            decoration: InputDecoration(
                              isCollapsed: true,
                              border: InputBorder.none,
                              hintText: 'Add a caption…',
                              hintStyle: TextStyle(
                                color: p.textSecondary,
                                fontSize: 13.5,
                                fontFamily: fontFamily,
                                fontFamilyFallback:
                                    ExteraTypography.fallbackChain,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: <Widget>[
                            _DialogButton(
                              label: 'Cancel',
                              fg: p.textSecondary,
                              bg: p.searchBg.withValues(alpha: 0.65),
                              fontFamily: fontFamily,
                              onTap: widget.onCancel,
                            ),
                            const SizedBox(width: 8),
                            _DialogButton(
                              label: 'Send',
                              fg: Colors.white,
                              bg: p.accent,
                              fontFamily: fontFamily,
                              onTap: () => widget.onSend(
                                _captionCtrl.text,
                                _compressImages,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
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

class _DialogButton extends StatefulWidget {
  const _DialogButton({
    required this.label,
    required this.fg,
    required this.bg,
    required this.fontFamily,
    required this.onTap,
  });

  final String label;
  final Color fg;
  final Color bg;
  final String fontFamily;
  final VoidCallback onTap;

  @override
  State<_DialogButton> createState() => _DialogButtonState();
}

class _DialogButtonState extends State<_DialogButton> {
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
          height: 36,
          padding: const EdgeInsets.symmetric(horizontal: 18),
          decoration: BoxDecoration(
            color: _hovered ? widget.bg.withValues(alpha: 0.88) : widget.bg,
            borderRadius: BorderRadius.circular(18),
          ),
          alignment: Alignment.center,
          child: Text(
            widget.label,
            style: TextStyle(
              color: widget.fg,
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              fontFamily: widget.fontFamily,
              fontFamilyFallback: ExteraTypography.fallbackChain,
            ),
          ),
        ),
      ),
    );
  }
}
