part of '../premium_stars_pages.dart';

class _WithdrawRevenueDialog extends StatefulWidget {
  const _WithdrawRevenueDialog({
    required this.store,
    required this.peerId,
    required this.isTon,
    required this.stats,
  });

  final ChatStore store;
  final int peerId;
  final bool isTon;
  final StarsRevenueStatsData stats;

  @override
  State<_WithdrawRevenueDialog> createState() => _WithdrawRevenueDialogState();
}

class _WithdrawRevenueDialogState extends State<_WithdrawRevenueDialog> {
  final TextEditingController _amountCtrl = TextEditingController();
  final TextEditingController _passwordCtrl = TextEditingController();

  bool _submitting = false;
  bool _obscurePassword = true;
  String _errorText = '';
  String _fragmentUrl = '';
  int _lastWithdrawalSeq = 0;

  @override
  void initState() {
    super.initState();
    _lastWithdrawalSeq =
        (widget.store.starsWithdrawalNotifier.value?['seq'] as num?)?.toInt() ??
            0;
    widget.store.starsWithdrawalNotifier.addListener(_onWithdrawalResult);
    if (widget.stats.availableBalance > 0 && !widget.isTon) {
      _amountCtrl.text = '${widget.stats.availableBalance}';
    }
  }

  @override
  void dispose() {
    widget.store.starsWithdrawalNotifier.removeListener(_onWithdrawalResult);
    _amountCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  void _onWithdrawalResult() {
    final res = widget.store.starsWithdrawalNotifier.value;
    if (!mounted || res == null) {
      return;
    }
    final seq = (res['seq'] as num?)?.toInt() ?? 0;
    if (seq <= _lastWithdrawalSeq) {
      return;
    }
    _lastWithdrawalSeq = seq;
    if (!_submitting) {
      return;
    }
    final ok = res['ok'] as bool? ?? false;
    final url = res['url'] as String? ?? '';
    final err = res['error'] as String? ?? '';
    if (ok) {
      setState(() {
        _submitting = false;
        _fragmentUrl = url;
        _errorText = '';
      });
      if (url.isNotEmpty) {
        unawaited(openExternalUrl(url));
      }
    } else {
      setState(() {
        _submitting = false;
        _errorText = err.isNotEmpty ? err : 'Withdrawal failed';
      });
    }
  }

  String _formatMaxTonNano(int nano) {
    if (nano <= 0) {
      return '0';
    }
    final whole = nano ~/ 1000000000;
    final frac = nano % 1000000000;
    if (frac == 0) {
      return '$whole';
    }
    final fracStr =
        frac.toString().padLeft(9, '0').replaceFirst(RegExp(r'0+$'), '');
    return '$whole.$fracStr';
  }

  int _parseAmount() {
    final raw = _amountCtrl.text.trim();
    if (raw.isEmpty) {
      return 0;
    }
    if (!widget.isTon) {
      final parsed = int.tryParse(raw.replaceAll(',', ''));
      return (parsed != null && parsed > 0) ? parsed : 0;
    }
    final normalized = raw.replaceAll(',', '');
    if (!RegExp(r'^(?:\d+(?:\.\d*)?|\.\d+)$').hasMatch(normalized)) {
      return 0;
    }
    final dot = normalized.indexOf('.');
    final wholeStr = dot < 0 ? normalized : normalized.substring(0, dot);
    final fracStr = dot < 0 ? '' : normalized.substring(dot + 1);
    if (fracStr.length > 9) {
      return 0;
    }
    const nanoPerTon = 1000000000;
    const maxInt64 = 0x7FFFFFFFFFFFFFFF;
    const maxWhole = maxInt64 ~/ nanoPerTon;
    const maxFrac = maxInt64 % nanoPerTon;
    final whole = wholeStr.isEmpty ? 0 : int.tryParse(wholeStr);
    if (whole == null || whole < 0 || whole > maxWhole) {
      return 0;
    }
    final frac = fracStr.isEmpty ? 0 : int.tryParse(fracStr.padRight(9, '0'));
    if (frac == null || frac < 0) {
      return 0;
    }
    if (whole == maxWhole && frac > maxFrac) {
      return 0;
    }
    final nano = whole * nanoPerTon + frac;
    return nano > 0 ? nano : 0;
  }

  void _submit() {
    if (_submitting) {
      return;
    }
    final amount = _parseAmount();
    if (amount <= 0) {
      setState(() => _errorText = 'Enter a valid withdrawal amount');
      return;
    }
    if (amount > widget.stats.availableBalance) {
      setState(() => _errorText = 'Amount exceeds available balance');
      return;
    }
    setState(() {
      _submitting = true;
      _errorText = '';
      _fragmentUrl = '';
    });
    widget.store.withdrawStarsRevenue(
      widget.peerId,
      isTon: widget.isTon,
      amount: amount,
      cloudPassword: _passwordCtrl.text,
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.store.palette;
    final cfg = widget.store.config;
    final fontFamily = ExteraTypography.fontFamily(cfg.fontMode);
    final availableLabel = widget.isTon
        ? _formatTonNano(widget.stats.availableBalance)
        : '${_formatGroupedInt(widget.stats.availableBalance)} Stars';

    return ExteraDialogShell(
      palette: p,
      config: cfg,
      title: widget.isTon ? 'Withdraw TON' : 'Withdraw Stars',
      fontFamily: fontFamily,
      width: 420,
      maxHeight: 540,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            ExteraSectionCard(
              palette: p,
              margin: EdgeInsets.zero,
              radius: cfg.sectionRadius,
              showDividers: false,
              padding: const EdgeInsets.all(14),
              children: <Widget>[
                Text(
                  'Available: $availableLabel',
                  style: TextStyle(
                    color: p.textSecondary,
                    fontSize: 13.0,
                    fontWeight: FontWeight.w500,
                    fontFamily: fontFamily,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            ExteraTextField(
              controller: _amountCtrl,
              palette: p,
              fontFamily: fontFamily,
              labelText: widget.isTon ? 'Amount (TON)' : 'Amount (Stars)',
              hintText: widget.isTon ? '10.0' : '1000',
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              trailing: GestureDetector(
                onTap: () {
                  setState(() {
                    if (widget.isTon) {
                      _amountCtrl.text =
                          _formatMaxTonNano(widget.stats.availableBalance);
                    } else {
                      _amountCtrl.text = '${widget.stats.availableBalance}';
                    }
                  });
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: p.accentSoft,
                    borderRadius: BorderRadius.circular(7),
                  ),
                  child: Text(
                    'Max',
                    style: TextStyle(
                      color: p.accent,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      fontFamily: fontFamily,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            ExteraTextField(
              controller: _passwordCtrl,
              palette: p,
              fontFamily: fontFamily,
              labelText: '2FA Cloud Password',
              hintText: 'Enter 2FA password (if enabled)',
              prefixIcon: 'two_step',
              obscureText: _obscurePassword,
              trailing: GestureDetector(
                onTap: () =>
                    setState(() => _obscurePassword = !_obscurePassword),
                child: SolarIcon(
                  _obscurePassword ? 'eye' : 'eye_off',
                  size: 18,
                  color: p.iconSecondary,
                ),
              ),
            ),
            if (_errorText.isNotEmpty) ...<Widget>[
              const SizedBox(height: 10),
              Text(
                _errorText,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: p.danger,
                  fontSize: 12.2,
                  fontWeight: FontWeight.w500,
                  fontFamily: fontFamily,
                ),
              ),
            ],
            if (_fragmentUrl.isNotEmpty) ...<Widget>[
              const SizedBox(height: 12),
              ExteraSectionCard(
                palette: p,
                margin: EdgeInsets.zero,
                radius: cfg.sectionRadius,
                children: <Widget>[
                  ExteraSettingsRow(
                    palette: p,
                    fontFamily: fontFamily,
                    icon: 'external',
                    iconColor: _kIncomingGreen,
                    title: 'Fragment Withdrawal Ready',
                    subtitle: _fragmentUrl,
                    onTap: () => unawaited(openExternalUrl(_fragmentUrl)),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 14),
            ExteraPrimaryButton(
              palette: p,
              fontFamily: fontFamily,
              icon: _submitting ? null : 'external',
              label: _submitting
                  ? 'Requesting Fragment Link...'
                  : 'Withdraw on Fragment',
              onTap: _submitting ? null : _submit,
            ),
          ],
        ),
      ),
    );
  }
}

class _RevenueKpiRow extends StatelessWidget {
  const _RevenueKpiRow({
    required this.palette,
    required this.label,
    required this.value,
    required this.fontFamily,
    this.valueColor,
  });

  final ExteraPalette palette;
  final String label;
  final String value;
  final String? fontFamily;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                color: palette.textSecondary,
                fontSize: 13.2,
                fontFamily: fontFamily,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.right,
              style: TextStyle(
                color: valueColor ?? palette.textPrimary,
                fontSize: 14.0,
                fontWeight: FontWeight.w600,
                fontFamily: fontFamily,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RevenueGraphCard extends StatelessWidget {
  const _RevenueGraphCard({
    required this.graph,
    required this.palette,
    required this.accentColor,
    required this.radius,
    required this.fontFamily,
  });

  final ChannelStatsGraph graph;
  final ExteraPalette palette;
  final Color accentColor;
  final double radius;
  final String? fontFamily;

  @override
  Widget build(BuildContext context) {
    return ExteraSectionCard(
      palette: palette,
      radius: radius,
      showDividers: false,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      children: <Widget>[
        Text(
          graph.title.isNotEmpty ? graph.title : 'Revenue',
          style: TextStyle(
            color: palette.textPrimary,
            fontSize: 13.8,
            fontWeight: FontWeight.w600,
            fontFamily: fontFamily,
          ),
        ),
        const SizedBox(height: 10),
        if (graph.series.isEmpty)
          Text(
            graph.error.isNotEmpty ? graph.error : 'No graph data yet.',
            style: TextStyle(
              color: palette.textSecondary,
              fontSize: 12.4,
              fontFamily: fontFamily,
            ),
          )
        else
          SizedBox(
            height: 132,
            child: CustomPaint(
              painter: _RevenueGraphPainter(
                palette: palette,
                graph: graph,
                accentColor: accentColor,
                fontFamily: fontFamily ?? '',
              ),
            ),
          ),
      ],
    );
  }
}

class _RevenueGraphPainter extends CustomPainter {
  const _RevenueGraphPainter({
    required this.palette,
    required this.graph,
    required this.accentColor,
    required this.fontFamily,
  });

  final ExteraPalette palette;
  final ChannelStatsGraph graph;
  final Color accentColor;
  final String fontFamily;

  @override
  void paint(Canvas canvas, Size size) {
    const leftPad = 38.0;
    const rightPad = 10.0;
    const topPad = 8.0;
    const bottomPad = 18.0;

    final plot = Rect.fromLTWH(
      leftPad,
      topPad,
      math.max(1.0, size.width - leftPad - rightPad),
      math.max(1.0, size.height - topPad - bottomPad),
    );

    var minVal = double.infinity;
    var maxVal = double.negativeInfinity;
    var maxLen = 0;
    for (final s in graph.series) {
      if (s.values.length > maxLen) {
        maxLen = s.values.length;
      }
      for (final v in s.values) {
        if (v < minVal) minVal = v;
        if (v > maxVal) maxVal = v;
      }
    }
    if (!minVal.isFinite || !maxVal.isFinite || maxLen <= 0) {
      return;
    }
    if (minVal > 0 && minVal < maxVal * 0.25) {
      minVal = 0;
    }
    if ((maxVal - minVal).abs() < 1e-6) {
      maxVal = minVal + 1.0;
    }

    final gridPaint = Paint()
      ..color = palette.divider.withValues(alpha: palette.isDark ? 0.28 : 0.55)
      ..strokeWidth = 0.75;

    for (var i = 0; i <= 2; i++) {
      final frac = i / 2;
      final y = plot.bottom - frac * plot.height;
      canvas.drawLine(Offset(plot.left, y), Offset(plot.right, y), gridPaint);
      final v = minVal + (maxVal - minVal) * frac;
      final tp = TextPainter(
        text: TextSpan(
          text: v >= 1000 ? '${(v / 1000).toStringAsFixed(1)}K' : '${v.round()}',
          style: TextStyle(
            color: palette.textMuted,
            fontSize: 9.8,
            fontFamily: fontFamily,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: leftPad - 4);
      tp.paint(canvas, Offset(leftPad - tp.width - 4, y - tp.height / 2));
    }

    for (var sIdx = 0; sIdx < graph.series.length; sIdx++) {
      final vals = graph.series[sIdx].values;
      if (vals.isEmpty) continue;
      final color = sIdx == 0 ? accentColor : palette.accent;
      final count = math.max(maxLen, vals.length);
      final pts = <Offset>[
        for (var i = 0; i < vals.length; i++)
          Offset(
            plot.left + (count <= 1 ? 0.5 : i / (count - 1)) * plot.width,
            plot.bottom -
                ((vals[i] - minVal) / (maxVal - minVal)).clamp(0.0, 1.0) *
                    plot.height,
          ),
      ];
      final line = Path()..moveTo(pts.first.dx, pts.first.dy);
      final area = Path()
        ..moveTo(pts.first.dx, plot.bottom)
        ..lineTo(pts.first.dx, pts.first.dy);
      for (var i = 0; i < pts.length - 1; i++) {
        final midX = (pts[i].dx + pts[i + 1].dx) * 0.5;
        line.cubicTo(
          midX,
          pts[i].dy,
          midX,
          pts[i + 1].dy,
          pts[i + 1].dx,
          pts[i + 1].dy,
        );
        area.cubicTo(
          midX,
          pts[i].dy,
          midX,
          pts[i + 1].dy,
          pts[i + 1].dx,
          pts[i + 1].dy,
        );
      }
      area
        ..lineTo(pts.last.dx, plot.bottom)
        ..close();
      canvas.drawPath(
        area,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: <Color>[
              color.withValues(alpha: 0.24),
              color.withValues(alpha: 0.0),
            ],
          ).createShader(plot),
      );
      canvas.drawPath(
        line,
        Paint()
          ..color = color
          ..strokeWidth = 2.0
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _RevenueGraphPainter oldDelegate) =>
      oldDelegate.graph != graph ||
      oldDelegate.accentColor != accentColor ||
      oldDelegate.palette != palette;
}
