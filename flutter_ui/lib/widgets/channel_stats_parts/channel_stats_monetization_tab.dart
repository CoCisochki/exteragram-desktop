part of '../channel_stats_modal.dart';

extension _ChannelStatsMonetizationTab on _ChannelStatsDialogState {
  Widget _buildMonetizationTab(ExteraPalette p, String fontFamily) {
    final raw = widget.store.starsRevenueStats;
    final data = (raw != null &&
            raw.peerId == widget.peerId &&
            raw.isTon == _revenueIsTon)
        ? raw
        : null;
    final unit = _revenueIsTon ? 'TON' : 'Stars';

    Widget content;
    if (data == null) {
      content = Center(
        child: Padding(
          padding: const EdgeInsets.all(36),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              ExteraM3Loader(
                color: p.accent,
                size: 30,
                enabled: widget.store.config.newLoadingStyle,
              ),
              const SizedBox(height: 14),
              Text(
                'Loading monetization data…',
                style: TextStyle(
                  color: p.textSecondary,
                  fontSize: 13.4,
                  fontFamily: fontFamily,
                ),
              ),
            ],
          ),
        ),
      );
    } else if (data.error.isNotEmpty) {
      content = Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              SolarIcon('info', size: 28, color: p.danger),
              const SizedBox(height: 10),
              Text(
                data.error,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: p.textSecondary,
                  fontSize: 13.2,
                  fontFamily: fontFamily,
                ),
              ),
              const SizedBox(height: 14),
              ExteraTonalButton(
                palette: p,
                fontFamily: fontFamily,
                label: 'Retry',
                expanded: false,
                onTap: () => widget.store.loadStarsRevenue(
                  widget.peerId,
                  isTon: _revenueIsTon,
                ),
              ),
            ],
          ),
        ),
      );
    } else {
      String formatTon(int nanoTon) {
        final v = nanoTon / 1e9;
        final raw = v.toStringAsFixed(v.abs() >= 1 ? 4 : 9);
        if (!raw.contains('.')) return raw;
        return raw.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
      }

      String formatValue(int amount, {required bool isTon}) =>
          isTon ? formatTon(amount) : _formatCompactNumber(amount.toDouble());

      String usdHint(int amount) {
        if (data.usdRate <= 0) return '';
        final scaled = data.isTon ? amount / 1e9 : amount.toDouble();
        final usd = scaled * data.usdRate;
        return '~\$${usd.toStringAsFixed(2)}';
      }

      content = SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            LayoutBuilder(
              builder: (context, constraints) {
                const spacing = 8.0;
                final cardWidth = (constraints.maxWidth - spacing * 2) / 3;
                final specs = <({String label, String val, String sub})>[
                  (
                    label: 'Current Balance',
                    val: '${formatValue(data.currentBalance, isTon: data.isTon)} $unit',
                    sub: usdHint(data.currentBalance),
                  ),
                  (
                    label: 'Available',
                    val: '${formatValue(data.availableBalance, isTon: data.isTon)} $unit',
                    sub: data.withdrawalEnabled
                        ? 'Eligible for withdrawal'
                        : 'Withdrawal locked',
                  ),
                  (
                    label: 'Total Revenue',
                    val: '${formatValue(data.overallRevenue, isTon: data.isTon)} $unit',
                    sub: usdHint(data.overallRevenue),
                  ),
                ];
                return Wrap(
                  spacing: spacing,
                  runSpacing: spacing,
                  children: specs.map((s) {
                    return SizedBox(
                      width: cardWidth,
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: p.settingsCard,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              s.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: p.textSecondary,
                                fontSize: 11.4,
                                fontWeight: FontWeight.w500,
                                fontFamily: fontFamily,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              s.val,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: p.textPrimary,
                                fontSize: 17.0,
                                fontWeight: FontWeight.w700,
                                fontFamily: fontFamily,
                              ),
                            ),
                            if (s.sub.isNotEmpty) ...<Widget>[
                              const SizedBox(height: 3),
                              Text(
                                s.sub,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: p.textMuted,
                                  fontSize: 11.0,
                                  fontFamily: fontFamily,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    );
                  }).toList(growable: false),
                );
              },
            ),
            if (data.graphs.isNotEmpty) ...<Widget>[
              const SizedBox(height: 12),
              for (var i = 0; i < data.graphs.length; i++) ...<Widget>[
                if (i > 0) const SizedBox(height: 10),
                _StatsGraphCard(
                  graph: data.graphs[i],
                  palette: p,
                  fontFamily: fontFamily,
                ),
              ],
            ],
            if (data.transactions.isNotEmpty) ...<Widget>[
              ExteraSectionHeader(
                title: 'Recent Transactions',
                palette: p,
                fontFamily: fontFamily,
                padding: const EdgeInsets.fromLTRB(4, 14, 4, 8),
              ),
              ExteraSectionCard(
                palette: p,
                margin: EdgeInsets.zero,
                showDividers: true,
                dividerIndent: 16,
                children: data.transactions.take(15).map((tx) {
                  final prefix = tx.incoming ? '+' : '-';
                  final color = tx.failed
                      ? p.danger
                      : (tx.incoming ? p.onlineDot : p.textPrimary);
                  return Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    child: Row(
                      children: <Widget>[
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                tx.title.isNotEmpty
                                    ? tx.title
                                    : (tx.description.isNotEmpty
                                        ? tx.description
                                        : 'Transaction'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: p.textPrimary,
                                  fontSize: 13.2,
                                  fontWeight: FontWeight.w500,
                                  fontFamily: fontFamily,
                                ),
                              ),
                              if (tx.description.isNotEmpty &&
                                  tx.title.isNotEmpty)
                                Text(
                                  tx.description,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: p.textSecondary,
                                    fontSize: 11.4,
                                    fontFamily: fontFamily,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '$prefix${tx.isTon ? formatTon(tx.amount) : tx.amount} ${tx.isTon ? 'TON' : 'Stars'}',
                          style: TextStyle(
                            color: color,
                            fontSize: 13.0,
                            fontWeight: FontWeight.w600,
                            fontFamily: fontFamily,
                          ),
                        ),
                      ],
                    ),
                  );
                }).toList(growable: false),
              ),
            ] else if (data.graphs.isEmpty) ...<Widget>[
              const SizedBox(height: 18),
              Center(
                child: Text(
                  'No monetization transactions recorded yet.',
                  style: TextStyle(
                    color: p.textSecondary,
                    fontSize: 13.0,
                    fontFamily: fontFamily,
                  ),
                ),
              ),
            ],
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: ExteraPillSelector<bool>(
            palette: p,
            fontFamily: fontFamily,
            options: const <({bool value, String label})>[
              (value: false, label: 'Telegram Stars'),
              (value: true, label: 'TON Ad Revenue'),
            ],
            value: _revenueIsTon,
            onChanged: (isTon) {
              if (_revenueIsTon == isTon) return;
              _setState(() => _revenueIsTon = isTon);
              widget.store.loadStarsRevenue(widget.peerId, isTon: isTon);
            },
          ),
        ),
        Expanded(child: content),
      ],
    );
  }
}
