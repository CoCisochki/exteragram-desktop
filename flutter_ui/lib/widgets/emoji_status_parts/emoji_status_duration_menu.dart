part of '../emoji_status_picker.dart';

class _StatusDurationOverlay extends StatefulWidget {
  const _StatusDurationOverlay({
    required this.store,
    required this.entry,
    required this.animate,
  });

  final ChatStore store;
  final EmojiStatusEntryItem entry;
  final bool animate;

  @override
  State<_StatusDurationOverlay> createState() => _StatusDurationOverlayState();
}

class _StatusDurationOverlayState extends State<_StatusDurationOverlay> {
  static const List<({int seconds, String label})> _customPresets =
      <({int seconds, String label})>[
    (seconds: 900, label: '15m'),
    (seconds: 1800, label: '30m'),
    (seconds: 14400, label: '4h'),
    (seconds: 43200, label: '12h'),
    (seconds: 86400, label: '1d'),
    (seconds: 259200, label: '3d'),
    (seconds: 604800, label: '1w'),
    (seconds: 2592000, label: '1mo'),
  ];

  bool _customMode = false;
  int _days = 0;
  int _hours = 1;
  int _minutes = 0;

  int get _customSeconds => math.max(
        60,
        _days * 86400 + _hours * 3600 + _minutes * 60,
      );

  String _formatUntilPreview(int durationSeconds) {
    final dt = DateTime.now()
        .add(Duration(seconds: durationSeconds))
        .toLocal();
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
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
    return '${months[dt.month - 1]} ${dt.day}, $hh:$mm';
  }

  void _pickDurationSeconds(int seconds) {
    final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    Navigator.of(context).pop(nowSec + seconds);
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final p = store.palette;
    final cfg = store.config;
    final ff = ExteraTypography.fontFamily(cfg.fontMode);
    final effectiveStyle = cfg.glassSurfaceStyle == GlassSurfaceStyle.solid
        ? GlassSurfaceStyle.frosted
        : cfg.glassSurfaceStyle;
    final allowStaticBlur =
        PerformanceController.instance.policy.allowStaticBlur;

    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.escape): () =>
            Navigator.of(context).pop(),
      },
      child: Material(
        type: MaterialType.transparency,
        child: Stack(
          children: <Widget>[
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => Navigator.of(context).pop(),
                onSecondaryTap: () => Navigator.of(context).pop(),
                child: exteraOptionalBlur(
                  enabled: allowStaticBlur,
                  sigmaX: 16,
                  sigmaY: 16,
                  tileMode: TileMode.clamp,
                  child: ColoredBox(
                    color: Colors.black.withValues(
                      alpha: allowStaticBlur
                          ? (p.isDark ? 0.56 : 0.42)
                          : (p.isDark ? 0.78 : 0.62),
                    ),
                  ),
                ),
              ),
            ),
            Center(
              child: TweenAnimationBuilder<double>(
                tween: Tween<double>(begin: 0.90, end: 1.0),
                duration: ExteraMotion.duration(
                  context,
                  const Duration(milliseconds: 220),
                ),
                curve: ExteraMotion.curve(context),
                builder: (_, s, child) => Transform.scale(scale: s, child: child),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    GestureDetector(
                      onTap: () => Navigator.of(context).pop(),
                      child: SizedBox(
                        width: 128,
                        height: 128,
                        child: Center(
                          child: AnimatedCustomEmoji(
                            store: store,
                            docId: widget.entry.docId,
                            size: 112,
                            animate: widget.animate,
                            color: widget.entry.isColored ? p.accent : null,
                            fallbackEmoji: widget.entry.emoji,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                    GlassSurface(
                      palette: p,
                      baseColor: p.elevatedBg,
                      surfaceStyle: effectiveStyle,
                      outlineStyle: cfg.glassOutlineStyle,
                      borderRadius: BorderRadius.circular(18),
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: AnimatedContainer(
                        duration: ExteraMotion.duration(
                          context,
                          const Duration(milliseconds: 170),
                        ),
                        curve: Curves.easeOutCubic,
                        width: _customMode ? 276 : 220,
                        child: AnimatedSwitcher(
                          duration: ExteraMotion.duration(
                            context,
                            const Duration(milliseconds: 170),
                          ),
                          switchInCurve: Curves.easeOutCubic,
                          switchOutCurve: Curves.easeOutCubic,
                          layoutBuilder: (currentChild, previousChildren) =>
                              Stack(
                            alignment: Alignment.topCenter,
                            children: <Widget>[
                              for (final prev in previousChildren)
                                IgnorePointer(child: prev),
                              if (currentChild != null) currentChild,
                            ],
                          ),
                          child: _customMode
                              ? _buildCustomPicker(p, ff)
                              : _buildMenuOptions(p, ff),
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
    );
  }

  Widget _buildMenuOptions(ExteraPalette p, String? ff) {
    final opts = <({String label, VoidCallback onTap})>[
      (label: 'Set for 1 hour', onTap: () => _pickDurationSeconds(3600)),
      (label: 'Set for 2 hours', onTap: () => _pickDurationSeconds(7200)),
      (label: 'Set for 8 hours', onTap: () => _pickDurationSeconds(28800)),
      (label: 'Set for 2 days', onTap: () => _pickDurationSeconds(172800)),
      (
        label: 'Other...',
        onTap: () => setState(() => _customMode = true),
      ),
    ];
    return Column(
      key: const ValueKey<String>('menu'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        for (final opt in opts)
          _DurationMenuRow(
            label: opt.label,
            palette: p,
            fontFamily: ff,
            onTap: opt.onTap,
          ),
      ],
    );
  }

  Widget _buildCustomPicker(ExteraPalette p, String? ff) {
    final sec = _customSeconds;
    return Padding(
      key: const ValueKey<String>('custom'),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  onTap: () => setState(() => _customMode = false),
                  child: SolarIcon('back', size: 17, color: p.iconSecondary),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Set Status Until',
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 13.8,
                    fontWeight: FontWeight.w600,
                    fontFamily: ff,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: <Widget>[
              for (final preset in _customPresets)
                MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: GestureDetector(
                    onTap: () => _pickDurationSeconds(preset.seconds),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: p.isDark
                            ? Colors.white.withValues(alpha: 0.08)
                            : Colors.black.withValues(alpha: 0.06),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        preset.label,
                        style: TextStyle(
                          color: p.textPrimary,
                          fontSize: 12.2,
                          fontWeight: FontWeight.w600,
                          fontFamily: ff,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: <Widget>[
              Expanded(
                child: _StepperColumn(
                  label: 'Days',
                  value: _days,
                  min: 0,
                  max: 365,
                  palette: p,
                  fontFamily: ff,
                  onChanged: (v) => setState(() => _days = v),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: _StepperColumn(
                  label: 'Hours',
                  value: _hours,
                  min: 0,
                  max: 23,
                  palette: p,
                  fontFamily: ff,
                  onChanged: (v) => setState(() => _hours = v),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: _StepperColumn(
                  label: 'Min',
                  value: _minutes,
                  min: 0,
                  max: 59,
                  palette: p,
                  fontFamily: ff,
                  onChanged: (v) => setState(() => _minutes = v),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              onTap: () => _pickDurationSeconds(sec),
              child: Container(
                height: 36,
                decoration: BoxDecoration(
                  color: p.accent,
                  borderRadius: BorderRadius.circular(12),
                ),
                alignment: Alignment.center,
                child: Text(
                  'Until ${_formatUntilPreview(sec)}',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 13.0,
                    fontWeight: FontWeight.w600,
                    fontFamily: ff,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DurationMenuRow extends StatefulWidget {
  const _DurationMenuRow({
    required this.label,
    required this.palette,
    required this.fontFamily,
    required this.onTap,
  });

  final String label;
  final ExteraPalette palette;
  final String? fontFamily;
  final VoidCallback onTap;

  @override
  State<_DurationMenuRow> createState() => _DurationMenuRowState();
}

class _DurationMenuRowState extends State<_DurationMenuRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Container(
          height: 40,
          padding: const EdgeInsets.symmetric(horizontal: 18),
          color: _hovered
              ? (p.isDark
                  ? Colors.white.withValues(alpha: 0.08)
                  : Colors.black.withValues(alpha: 0.05))
              : Colors.transparent,
          alignment: Alignment.centerLeft,
          child: Text(
            widget.label,
            style: TextStyle(
              color: p.textPrimary,
              fontSize: 14.0,
              fontWeight: FontWeight.w500,
              fontFamily: widget.fontFamily,
            ),
          ),
        ),
      ),
    );
  }
}

class _StepperColumn extends StatelessWidget {
  const _StepperColumn({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.palette,
    required this.fontFamily,
    required this.onChanged,
  });

  final String label;
  final int value;
  final int min;
  final int max;
  final ExteraPalette palette;
  final String? fontFamily;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final cardBg = p.isDark
        ? Colors.white.withValues(alpha: 0.07)
        : Colors.black.withValues(alpha: 0.05);
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(
            label,
            style: TextStyle(
              color: p.textMuted,
              fontSize: 10.8,
              fontFamily: fontFamily,
            ),
          ),
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: <Widget>[
              _StepBtn(
                label: '-',
                palette: p,
                onTap: () => onChanged(value > min ? value - 1 : max),
              ),
              Text(
                value.toString().padLeft(2, '0'),
                style: TextStyle(
                  color: p.textPrimary,
                  fontSize: 14.2,
                  fontWeight: FontWeight.w600,
                  fontFamily: fontFamily,
                ),
              ),
              _StepBtn(
                label: '+',
                palette: p,
                onTap: () => onChanged(value < max ? value + 1 : min),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _StepBtn extends StatelessWidget {
  const _StepBtn({
    required this.label,
    required this.palette,
    required this.onTap,
  });

  final String label;
  final ExteraPalette palette;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          width: 22,
          height: 24,
          child: Center(
            child: Text(
              label,
              style: TextStyle(
                color: palette.accent,
                fontSize: 15.0,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
