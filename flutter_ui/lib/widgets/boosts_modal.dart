import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../kit/extera_kit.dart';
import '../models/chat_models.dart';
import '../state/chat_store.dart';
import '../state/extera_config.dart';
import '../theme/extera_motion.dart';
import '../theme/extera_theme.dart';
import 'settings/settings_routes.dart';
import 'solar_icon.dart';

const List<String> _kBoostMonths = <String>[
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

String _formatBoostDate(int unixSeconds) {
  if (unixSeconds <= 0) {
    return '';
  }
  final dt = DateTime.fromMillisecondsSinceEpoch(unixSeconds * 1000);
  final month = _kBoostMonths[dt.month - 1];
  return '$month ${dt.day}, ${dt.year}';
}

String _formatCooldownRemaining(int secondsRemaining) {
  if (secondsRemaining <= 60) {
    return 'in <1 min';
  }
  final totalMinutes = (secondsRemaining / 60).ceil();
  if (totalMinutes < 60) {
    return 'in ${totalMinutes}m';
  }
  final hours = totalMinutes ~/ 60;
  final mins = totalMinutes % 60;
  if (hours < 24) {
    return mins > 0 ? 'in ${hours}h ${mins}m' : 'in ${hours}h';
  }
  final days = hours ~/ 24;
  final remHours = hours % 24;
  return remHours > 0 ? 'in ${days}d ${remHours}h' : 'in ${days}d';
}

Future<void> showBoostsModal(
  BuildContext context,
  ChatStore store,
  int peerId,
) {
  return showExteraDialog<void>(
    context: context,
    barrierColor: Colors.black54,
    builder: (_) => _BoostsDialog(store: store, peerId: peerId),
  );
}

class _BoostsDialog extends StatefulWidget {
  const _BoostsDialog({
    required this.store,
    required this.peerId,
  });

  final ChatStore store;
  final int peerId;

  @override
  State<_BoostsDialog> createState() => _BoostsDialogState();
}

class _BoostsDialogState extends State<_BoostsDialog> {
  @override
  void initState() {
    super.initState();
    widget.store.loadBoosts(widget.peerId);
  }

  Future<void> _confirmReassign(
    BoostSlotItem slot,
    String targetTitle,
    ExteraPalette p,
    ExteraConfig cfg,
    String fontFamily,
  ) async {
    final sourceName =
        slot.peerName.isNotEmpty ? slot.peerName : 'Chat #${slot.peerId}';
    final destName = targetTitle.isNotEmpty ? targetTitle : 'this chat';
    final confirmed = await showExteraConfirmDialog(
      context,
      palette: p,
      config: cfg,
      fontFamily: fontFamily,
      title: 'Reassign Boost',
      message:
          'Move boost slot #${slot.slot} from "$sourceName" to "$destName"? '
          'A reassigned boost cannot be moved again for 24 hours.',
      confirmLabel: 'Reassign',
    );
    if (confirmed && mounted) {
      widget.store.applyBoost(widget.peerId, <int>[slot.slot]);
    }
  }

  void _copyBoostUrl(String url) {
    final trimmed = url.trim();
    if (trimmed.isEmpty) {
      return;
    }
    Clipboard.setData(ClipboardData(text: trimmed));
    widget.store.showToast('Boost link copied');
  }

  double _computeProgress(BoostsState bs) {
    if (bs.nextLevelBoosts <= 0) {
      return bs.level > 0 ? 1.0 : 0.0;
    }
    if (bs.nextLevelBoosts > bs.currentLevelBoosts) {
      final span = bs.nextLevelBoosts - bs.currentLevelBoosts;
      return ((bs.boosts - bs.currentLevelBoosts) / span).clamp(0.0, 1.0);
    }
    return (bs.boosts / bs.nextLevelBoosts).clamp(0.0, 1.0);
  }

  Widget _buildSummaryCard(
    BoostsState bs,
    ExteraPalette p,
    double cardRadius,
    String fontFamily,
  ) {
    final progress = _computeProgress(bs);
    final isMaxLevel = bs.nextLevelBoosts <= 0 && bs.level > 0;
    final progressText = isMaxLevel
        ? '${bs.boosts} boosts · Max level reached'
        : (bs.nextLevelBoosts > 0
            ? '${bs.boosts} / ${bs.nextLevelBoosts} boosts'
            : '${bs.boosts} boosts');
    final remaining = bs.nextLevelBoosts - bs.boosts;
    final nextHint = isMaxLevel
        ? 'All level perks unlocked'
        : (remaining > 0
            ? '$remaining more to Level ${bs.level + 1}'
            : 'Level ${bs.level}');

    return ExteraSectionCard(
      palette: p,
      radius: cardRadius,
      showDividers: false,
      padding: const EdgeInsets.all(16),
      children: <Widget>[
        Row(
          children: <Widget>[
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: p.accent.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(13),
              ),
              child: Center(
                child: SolarIcon('premium', size: 23, color: p.accent),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Flexible(
                        child: Text(
                          'Level ${bs.level}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: p.textPrimary,
                            fontSize: 16.0,
                            fontWeight: FontWeight.w600,
                            fontFamily: fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                      ),
                      if (bs.myBoostsHere > 0) ...<Widget>[
                        const SizedBox(width: 8),
                        Flexible(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: p.accent.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              bs.myBoostsHere == 1
                                  ? '1 boost from you'
                                  : '${bs.myBoostsHere} boosts from you',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: p.accent,
                                fontSize: 11.2,
                                fontWeight: FontWeight.w500,
                                fontFamily: fontFamily,
                                fontFamilyFallback:
                                    ExteraTypography.fallbackChain,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  if (bs.peerTitle.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 2),
                    Text(
                      bs.peerTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: p.textSecondary,
                        fontSize: 12.6,
                        fontFamily: fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: Container(
            height: 8,
            width: double.infinity,
            color: p.isDark
                ? Colors.white.withValues(alpha: 0.08)
                : Colors.black.withValues(alpha: 0.07),
            alignment: Alignment.centerLeft,
            child: FractionallySizedBox(
              widthFactor: progress,
              heightFactor: 1.0,
              child: Container(
                decoration: BoxDecoration(
                  color: p.accent,
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: <Widget>[
            Expanded(
              child: Text(
                progressText,
                style: TextStyle(
                  color: p.textPrimary,
                  fontSize: 12.6,
                  fontWeight: FontWeight.w500,
                  fontFamily: fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
            ),
            Text(
              nextHint,
              style: TextStyle(
                color: p.textSecondary,
                fontSize: 12.2,
                fontFamily: fontFamily,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildBoostUrlCard(
    BoostsState bs,
    ExteraPalette p,
    double cardRadius,
    String fontFamily,
  ) {
    final url = bs.boostUrl.trim();
    if (url.isEmpty) {
      return const SizedBox.shrink();
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        ExteraSectionHeader(
          title: 'Boost Link',
          palette: p,
          fontFamily: fontFamily,
          padding: const EdgeInsets.fromLTRB(22, 12, 22, 6),
        ),
        ExteraSectionCard(
          palette: p,
          radius: cardRadius,
          showDividers: false,
          padding: const EdgeInsets.fromLTRB(14, 10, 12, 10),
          children: <Widget>[
            Row(
              children: <Widget>[
                SolarIcon('link', size: 18, color: p.accent),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    url,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: p.textPrimary,
                      fontSize: 13.0,
                      fontFamily: fontFamily,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                ExteraTonalButton(
                  palette: p,
                  fontFamily: fontFamily,
                  label: 'Copy Link',
                  icon: 'copy',
                  height: 32,
                  radius: 10,
                  expanded: false,
                  onTap: () => _copyBoostUrl(url),
                ),
              ],
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildSlotRow(
    BoostSlotItem slot,
    BoostsState bs,
    ExteraPalette p,
    ExteraConfig cfg,
    String fontFamily,
  ) {
    final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final onCooldown = slot.cooldownUntil > nowSec;
    final expiresLabel = _formatBoostDate(slot.expires);

    final String title;
    final String subtitle;
    final Widget trailing;
    final Color iconColor;

    if (slot.isFree) {
      title = 'Free slot';
      subtitle = expiresLabel.isNotEmpty
          ? 'Slot #${slot.slot} · Expires $expiresLabel'
          : 'Slot #${slot.slot} · Ready to assign';
      iconColor = p.accent;
      trailing = ExteraTonalButton(
        palette: p,
        fontFamily: fontFamily,
        label: 'Boost',
        height: 30,
        radius: 9,
        expanded: false,
        onTap: () => widget.store.applyBoost(widget.peerId, <int>[slot.slot]),
      );
    } else if (slot.isHere) {
      title = 'Slot #${slot.slot}';
      subtitle = expiresLabel.isNotEmpty
          ? 'Boosting this chat · Expires $expiresLabel'
          : 'Boosting this chat';
      iconColor = p.accent;
      trailing = Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4.5),
        decoration: BoxDecoration(
          color: p.accent.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            SolarIcon('check', size: 13, color: p.accent),
            const SizedBox(width: 4),
            Text(
              'Assigned here',
              style: TextStyle(
                color: p.accent,
                fontSize: 11.8,
                fontWeight: FontWeight.w600,
                fontFamily: fontFamily,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
            ),
          ],
        ),
      );
    } else {
      final assignedName = slot.peerName.isNotEmpty
          ? slot.peerName
          : (slot.peerId != 0 ? 'Chat #${slot.peerId}' : 'Slot #${slot.slot}');
      title = assignedName;
      iconColor = p.textSecondary;

      if (onCooldown) {
        final remaining = _formatCooldownRemaining(slot.cooldownUntil - nowSec);
        subtitle = 'Cooldown · Available $remaining';
        trailing = Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: p.isDark
                ? Colors.white.withValues(alpha: 0.06)
                : Colors.black.withValues(alpha: 0.05),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            'Cooldown',
            style: TextStyle(
              color: p.textMuted,
              fontSize: 11.5,
              fontWeight: FontWeight.w500,
              fontFamily: fontFamily,
              fontFamilyFallback: ExteraTypography.fallbackChain,
            ),
          ),
        );
      } else {
        subtitle = expiresLabel.isNotEmpty
            ? 'Slot #${slot.slot} · Expires $expiresLabel'
            : 'Slot #${slot.slot} · Can be reassigned';
        trailing = ExteraTonalButton(
          palette: p,
          fontFamily: fontFamily,
          label: 'Reassign',
          height: 30,
          radius: 9,
          expanded: false,
          onTap: () => _confirmReassign(slot, bs.peerTitle, p, cfg, fontFamily),
        );
      }
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        children: <Widget>[
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: iconColor.withValues(alpha: 0.13),
              borderRadius: BorderRadius.circular(9),
            ),
            child: Center(
              child: SolarIcon('premium', size: 17, color: iconColor),
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 13.8,
                    fontWeight: FontWeight.w500,
                    fontFamily: fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: p.textSecondary,
                    fontSize: 12.0,
                    fontFamily: fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          trailing,
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final p = widget.store.palette;
        final cfg = widget.store.config;
        final fontFamily = ExteraTypography.fontFamily(cfg.fontMode);
        final cardRadius = cfg.sectionRadius.clamp(14.0, 22.0);
        final bs = widget.store.boostsFor(widget.peerId);

        Widget body;
        if (bs == null) {
          body = Padding(
            padding: const EdgeInsets.fromLTRB(24, 34, 24, 42),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: p.accent.withValues(alpha: 0.13),
                    shape: BoxShape.circle,
                  ),
                  child: Center(
                    child: SolarIcon('premium', size: 26, color: p.accent),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'Loading Boosts...',
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w500,
                    fontFamily: fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
              ],
            ),
          );
        } else if (bs.error.isNotEmpty) {
          body = Padding(
            padding: const EdgeInsets.fromLTRB(24, 28, 24, 32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: p.danger.withValues(alpha: 0.13),
                    shape: BoxShape.circle,
                  ),
                  child: Center(
                    child: SolarIcon('info', size: 26, color: p.danger),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'Unable to Load Boosts',
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 15.0,
                    fontWeight: FontWeight.w500,
                    fontFamily: fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  bs.error,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: p.textSecondary,
                    fontSize: 12.8,
                    height: 1.35,
                    fontFamily: fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
                const SizedBox(height: 16),
                ExteraTonalButton(
                  palette: p,
                  fontFamily: fontFamily,
                  label: 'Retry',
                  expanded: false,
                  onTap: () => widget.store.loadBoosts(widget.peerId),
                ),
              ],
            ),
          );
        } else {
          BoostSlotItem? foundFreeSlot;
          for (final slot in bs.slots) {
            if (slot.isFree) {
              foundFreeSlot = slot;
              break;
            }
          }
          final freeSlot = foundFreeSlot;

          body = Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.only(top: 4, bottom: 10),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      _buildSummaryCard(bs, p, cardRadius, fontFamily),
                      _buildBoostUrlCard(bs, p, cardRadius, fontFamily),
                      ExteraSectionHeader(
                        title: 'My Boost Slots',
                        palette: p,
                        fontFamily: fontFamily,
                        padding: const EdgeInsets.fromLTRB(22, 12, 22, 6),
                      ),
                      if (bs.slots.isEmpty)
                        ExteraSectionCard(
                          palette: p,
                          radius: cardRadius,
                          showDividers: false,
                          children: <Widget>[
                            ExteraSettingsRow(
                              palette: p,
                              fontFamily: fontFamily,
                              icon: 'info',
                              title: 'No boost slots available',
                              subtitle:
                                  'Telegram Premium includes boost slots you can assign to channels and groups.',
                            ),
                          ],
                        )
                      else
                        ExteraSectionCard(
                          palette: p,
                          radius: cardRadius,
                          dividerIndent: 57,
                          children: bs.slots
                              .map(
                                (s) => _buildSlotRow(
                                  s,
                                  bs,
                                  p,
                                  cfg,
                                  fontFamily,
                                ),
                              )
                              .toList(growable: false),
                        ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 6, 14, 14),
                child: ExteraPrimaryButton(
                  palette: p,
                  fontFamily: fontFamily,
                  icon: 'premium',
                  label: freeSlot != null
                      ? 'Boost This Chat'
                      : 'No Free Boost Slots',
                  onTap: freeSlot != null
                      ? () => widget.store.applyBoost(
                            widget.peerId,
                            <int>[freeSlot.slot],
                          )
                      : null,
                ),
              ),
            ],
          );
        }

        return ExteraDialogShell(
          palette: p,
          config: cfg,
          title: 'Boosts',
          fontFamily: fontFamily,
          width: 440,
          maxHeight: 620,
          child: body,
        );
      },
    );
  }
}
