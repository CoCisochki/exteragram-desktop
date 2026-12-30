part of '../wallet_modal.dart';

class _TonConnectPendingCard extends StatelessWidget {
  const _TonConnectPendingCard({
    required this.req,
    required this.palette,
    required this.fontFamily,
    required this.passcodeCtrl,
    required this.busy,
    required this.onApprove,
    required this.onReject,
  });

  final TonConnectPendingRequest req;
  final ExteraPalette palette;
  final String fontFamily;
  final TextEditingController passcodeCtrl;
  final bool busy;
  final VoidCallback onApprove;
  final VoidCallback onReject;

  String _formatEmulationAmount(dynamic raw) {
    if (raw == null) {
      return '';
    }
    int? nano;
    if (raw is int ||
        (raw is num && raw.isFinite && raw == raw.truncateToDouble())) {
      nano = parseUint64Id(raw);
    } else if (raw is String) {
      final trimmed = raw.trim();
      if (RegExp(r'^-?\d+$').hasMatch(trimmed)) {
        nano = parseUint64Id(trimmed);
        if (!trimmed.startsWith('-') && nano < 0) {
          nano = null;
        }
      }
    }
    if (nano != null) {
      return ' (${_WalletModalState._formatTon(nano, maxDecimals: 9)} TON)';
    }
    final text = raw.toString().trim();
    return text.isEmpty ? '' : ' ($text)';
  }

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final rawActions = req.raw['emulationActions'] ?? req.raw['actions'];
    final emulations = rawActions is List
        ? rawActions.whereType<Map<String, dynamic>>().toList(growable: false)
        : const <Map<String, dynamic>>[];

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: p.settingsCard,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              const SolarIcon('link', size: 16, color: _kActionBlue),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  req.appName.isNotEmpty
                      ? req.appName
                      : (req.domain.isNotEmpty ? req.domain : 'TON Connect'),
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    fontFamily: fontFamily,
                  ),
                ),
              ),
              if (req.amountNano > 0)
                Text(
                  '${_WalletModalState._formatTon(req.amountNano)} TON',
                  style: TextStyle(
                    color: _kActionBlue,
                    fontSize: 12.8,
                    fontWeight: FontWeight.w700,
                    fontFamily: fontFamily,
                  ),
                ),
            ],
          ),
          if (req.summary.isNotEmpty || req.recipient.isNotEmpty) ...<Widget>[
            const SizedBox(height: 5),
            Text(
              req.summary.isNotEmpty
                  ? req.summary
                  : 'To: ${_WalletModalState._shortAddress(req.recipient)}'
                      '${req.feeNano > 0 ? ' · Fee ~${_WalletModalState._formatTon(req.feeNano, maxDecimals: 4)} TON' : ''}',
              style: TextStyle(
                color: p.textSecondary,
                fontSize: 11.8,
                fontFamily: fontFamily,
              ),
            ),
          ],
          if (emulations.isNotEmpty) ...<Widget>[
            const SizedBox(height: 6),
            for (final em in emulations.take(4))
              Padding(
                padding: const EdgeInsets.only(bottom: 3),
                child: Text(
                  '• ${(em['title'] ?? em['type'] ?? em['action'] ?? 'Action').toString()}'
                  '${_formatEmulationAmount(em['amountNano'] ?? em['amount'])}',
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 11.5,
                    fontFamily: fontFamily,
                  ),
                ),
              ),
          ],
          const SizedBox(height: 8),
          ExteraTextField(
            controller: passcodeCtrl,
            palette: p,
            fontFamily: fontFamily,
            hintText: 'Vault passcode (if locked)',
            obscureText: true,
          ),
          const SizedBox(height: 8),
          Row(
            children: <Widget>[
              Expanded(
                child: ExteraDangerButton(
                  palette: p,
                  fontFamily: fontFamily,
                  height: 36,
                  radius: 10,
                  label: 'Reject',
                  onTap: busy ? null : onReject,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ExteraPrimaryButton(
                  palette: p,
                  fontFamily: fontFamily,
                  height: 36,
                  radius: 10,
                  label: 'Approve',
                  onTap: busy ? null : onApprove,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CollectiblePreview extends StatelessWidget {
  const _CollectiblePreview({
    required this.store,
    required this.item,
    required this.size,
    required this.animate,
  });

  final ChatStore store;
  final WalletCollectibleItem item;
  final double size;
  final bool animate;

  @override
  Widget build(BuildContext context) {
    if (item.docId != 0) {
      return ValueListenableBuilder<int>(
        valueListenable: store.docThumbByIdNotifier(item.docId),
        builder: (context, _, __) {
          final thumb = store.docThumbById(item.docId);
          final fallback = thumb != null
              ? Image.memory(
                  thumb,
                  width: size,
                  height: size,
                  cacheWidth: (size * 2).round(),
                  cacheHeight: (size * 2).round(),
                  fit: BoxFit.contain,
                  gaplessPlayback: true,
                  errorBuilder: (_, __, ___) =>
                      SolarIcon('gift', size: size * 0.45, color: _kActionBlue),
                )
              : SolarIcon('gift', size: size * 0.45, color: _kActionBlue);
          if (!animate) {
            return fallback;
          }
          return AnimatedMediaFrame(
            store: store,
            streamKey: 'wallet_nft:${item.docId}',
            docId: item.docId,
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
    if (item.imageUrl.isNotEmpty) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: Image.network(
          item.imageUrl,
          width: size,
          height: size,
          cacheWidth: (size * 2).round(),
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) =>
              SolarIcon('gift', size: size * 0.45, color: _kActionBlue),
        ),
      );
    }
    return SolarIcon('gift', size: size * 0.45, color: _kActionBlue);
  }
}

class _CollectibleCard extends StatelessWidget {
  const _CollectibleCard({
    required this.store,
    required this.item,
    required this.palette,
    required this.animate,
    required this.fontFamily,
  });

  final ChatStore store;
  final WalletCollectibleItem item;
  final ExteraPalette palette;
  final bool animate;
  final String fontFamily;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final title = item.title.trim().isNotEmpty
        ? item.title.trim()
        : (item.collectionTitle.trim().isNotEmpty
            ? item.collectionTitle.trim()
            : 'Collectible');

    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: p.settingsCard,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: <Widget>[
          Expanded(
            child: Center(
              child: _CollectiblePreview(
                store: store,
                item: item,
                size: 66,
                animate: animate,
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
              fontFamily: fontFamily,
            ),
          ),
          if (item.onSale || item.onCard) ...<Widget>[
            const SizedBox(height: 2),
            Text(
              item.onSale ? 'On Sale' : 'On Card',
              style: TextStyle(
                color: _kActionBlue,
                fontSize: 10.0,
                fontWeight: FontWeight.w600,
                fontFamily: fontFamily,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _TonConnectRow extends StatelessWidget {
  const _TonConnectRow({
    required this.session,
    required this.palette,
    required this.fontFamily,
    required this.dateLabel,
    required this.onDisconnect,
  });

  final TonConnectSessionItem session;
  final ExteraPalette palette;
  final String fontFamily;
  final String dateLabel;
  final VoidCallback onDisconnect;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final name = session.appName.trim().isNotEmpty
        ? session.appName.trim()
        : (session.appUrl.trim().isNotEmpty ? session.appUrl.trim() : 'TON App');

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        children: <Widget>[
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: _kActionBlue.withValues(alpha: 0.16),
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: const SolarIcon('link', size: 17, color: _kActionBlue),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: GestureDetector(
              onTap: session.appUrl.isNotEmpty
                  ? () => openExternalUrl(session.appUrl)
                  : null,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: p.textPrimary,
                      fontSize: 13.8,
                      fontWeight: FontWeight.w600,
                      fontFamily: fontFamily,
                    ),
                  ),
                  if (session.appUrl.isNotEmpty || dateLabel.isNotEmpty)
                    Text(
                      [
                        if (session.appUrl.isNotEmpty) session.appUrl,
                        if (dateLabel.isNotEmpty) dateLabel,
                      ].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: p.textSecondary,
                        fontSize: 11.8,
                        fontFamily: fontFamily,
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          GestureDetector(
            onTap: onDisconnect,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: p.danger.withValues(alpha: 0.13),
                borderRadius: BorderRadius.circular(9),
              ),
              child: Text(
                'Disconnect',
                style: TextStyle(
                  color: p.danger,
                  fontSize: 11.2,
                  fontWeight: FontWeight.w600,
                  fontFamily: fontFamily,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _WalletErrorBanner extends StatelessWidget {
  const _WalletErrorBanner({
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
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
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
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyWalletCard extends StatelessWidget {
  const _EmptyWalletCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.palette,
    required this.fontFamily,
  });

  final String icon;
  final String title;
  final String subtitle;
  final ExteraPalette palette;
  final String fontFamily;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
      decoration: BoxDecoration(
        color: p.settingsCard,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: _kActionBlue.withValues(alpha: 0.14),
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: SolarIcon(icon, size: 22, color: _kActionBlue),
          ),
          const SizedBox(height: 10),
          Text(
            title,
            style: TextStyle(
              color: p.textPrimary,
              fontSize: 14.5,
              fontWeight: FontWeight.w600,
              fontFamily: fontFamily,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: p.textSecondary,
              fontSize: 12.5,
              fontFamily: fontFamily,
            ),
          ),
        ],
      ),
    );
  }
}

class _RefreshVectorIcon extends StatelessWidget {
  const _RefreshVectorIcon({
    required this.size,
    required this.color,
  });

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _RefreshVectorPainter(color),
    );
  }
}

class _RefreshVectorPainter extends CustomPainter {
  const _RefreshVectorPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.7
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final rect = Rect.fromLTWH(
      size.width * 0.14,
      size.height * 0.14,
      size.width * 0.72,
      size.height * 0.72,
    );
    canvas.drawArc(rect, -math.pi * 0.25, math.pi * 1.45, false, paint);

    final tipX = size.width * 0.80;
    final tipY = size.height * 0.30;
    final arrow = Path()
      ..moveTo(tipX - size.width * 0.16, tipY + size.height * 0.02)
      ..lineTo(tipX, tipY)
      ..lineTo(tipX + size.width * 0.02, tipY - size.height * 0.16);
    canvas.drawPath(arrow, paint);
  }

  @override
  bool shouldRepaint(covariant _RefreshVectorPainter oldDelegate) {
    return oldDelegate.color != color;
  }
}
