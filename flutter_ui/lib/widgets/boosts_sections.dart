part of 'boosts_modal.dart';

extension _BoostsDialogSections on _BoostsDialogState {
  Widget _buildRecentBoostersSection(
    BoostsState bs,
    ExteraPalette p,
    double cardRadius,
    String fontFamily,
  ) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        ExteraSectionHeader(
          title: 'Recent Boosters',
          palette: p,
          fontFamily: fontFamily,
          padding: const EdgeInsets.fromLTRB(22, 12, 22, 6),
        ),
        if (bs.boosters.isEmpty)
          ExteraSectionCard(
            palette: p,
            radius: cardRadius,
            showDividers: false,
            children: <Widget>[
              ExteraSettingsRow(
                palette: p,
                fontFamily: fontFamily,
                icon: 'group',
                title: 'No recent boosters',
                subtitle: 'Recent boosts will appear here when available.',
              ),
            ],
          )
        else
          ExteraSectionCard(
            palette: p,
            radius: cardRadius,
            dividerIndent: 57,
            children: bs.boosters
                .map((b) => _buildBoosterRow(b, p, fontFamily))
                .toList(growable: false),
          ),
      ],
    );
  }

  Widget _buildBoosterRow(
    ChannelBoosterItem booster,
    ExteraPalette p,
    String fontFamily,
  ) {
    final title = booster.name.isNotEmpty
        ? booster.name
        : (booster.isGiveaway
            ? 'Giveaway Boost'
            : (booster.isGift
                ? 'Gift Boost'
                : (booster.userId != 0 ? 'User #${booster.userId}' : 'Boost')));
    final dateLabel = _formatBoostDate(booster.date);
    final expiresLabel = _formatBoostDate(booster.expires);
    final meta = <String>[
      if (booster.isGiveaway)
        'Giveaway'
      else if (booster.isGift)
        'Gift',
      if (booster.stars > 0) '${formatGroupedInt(booster.stars)} Stars',
      if (dateLabel.isNotEmpty)
        dateLabel
      else if (expiresLabel.isNotEmpty)
        'Expires $expiresLabel',
    ].join(' · ');
    final iconColor = booster.isGift || booster.isGiveaway
        ? const Color(0xFF8B5CF6)
        : (booster.stars > 0 ? const Color(0xFFF5B73E) : p.accent);
    final iconName = booster.isGift || booster.isGiveaway
        ? 'gift'
        : (booster.stars > 0 ? 'star' : 'premium');

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
      child: Row(
        children: <Widget>[
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: iconColor.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(9),
            ),
            child: Center(
              child: SolarIcon(iconName, size: 16, color: iconColor),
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
                    fontSize: 13.5,
                    fontWeight: FontWeight.w500,
                    fontFamily: fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
                if (meta.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 1.5),
                  Text(
                    meta,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: p.textSecondary,
                      fontSize: 11.8,
                      fontFamily: fontFamily,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (booster.multiplier > 1) ...<Widget>[
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
              decoration: BoxDecoration(
                color: const Color(0xFF8B5CF6).withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                '+${booster.multiplier}',
                style: TextStyle(
                  color: const Color(0xFF8B5CF6),
                  fontSize: 11.0,
                  fontWeight: FontWeight.w600,
                  fontFamily: fontFamily,
                ),
              ),
            ),
          ],
        ],
      ),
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
      iconColor = const Color(0xFFEC4899);
      trailing = Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4.5),
        decoration: BoxDecoration(
          color: const Color(0xFFEC4899).withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const SolarIcon('check', size: 13, color: Color(0xFFEC4899)),
            const SizedBox(width: 4),
            Text(
              'Assigned here',
              style: TextStyle(
                color: const Color(0xFFEC4899),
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
}
