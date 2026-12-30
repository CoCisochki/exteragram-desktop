part of '../channel_stats_modal.dart';

extension _ChannelStatsBoostsTab on _ChannelStatsDialogState {
  Widget _buildBoostsTab(ExteraPalette p, String fontFamily) {
    final bs = widget.store.boostsFor(widget.peerId);
    if (bs == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(36),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              ExteraM3Loader(
                color: const Color(0xFFEC4899),
                size: 30,
                enabled: widget.store.config.newLoadingStyle,
              ),
              const SizedBox(height: 14),
              Text(
                'Loading boosts…',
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
    }

    if (bs.error.isNotEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              SolarIcon('info', size: 28, color: p.danger),
              const SizedBox(height: 10),
              Text(
                bs.error,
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
                onTap: () => widget.store.loadBoosts(widget.peerId),
              ),
            ],
          ),
        ),
      );
    }

    final isMax = bs.nextLevelBoosts <= 0 && bs.level > 0;
    final progress = isMax
        ? 1.0
        : (bs.nextLevelBoosts > bs.currentLevelBoosts
            ? ((bs.boosts - bs.currentLevelBoosts) /
                    (bs.nextLevelBoosts - bs.currentLevelBoosts))
                .clamp(0.0, 1.0)
            : (bs.nextLevelBoosts > 0
                ? (bs.boosts / bs.nextLevelBoosts).clamp(0.0, 1.0)
                : 0.0));

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          ExteraSectionCard(
            palette: p,
            margin: EdgeInsets.zero,
            showDividers: false,
            padding: const EdgeInsets.all(16),
            children: <Widget>[
              Row(
                children: <Widget>[
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(colors: _ChannelStatsDialogState._kBoostGradient),
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: const Center(
                      child: SolarIcon('premium', size: 22, color: Colors.white),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          'Boost Level ${bs.level}',
                          style: TextStyle(
                            color: p.textPrimary,
                            fontSize: 16.0,
                            fontWeight: FontWeight.w600,
                            fontFamily: fontFamily,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          isMax
                              ? '${formatGroupedInt(bs.boosts)} active boosts · Max level'
                              : '${formatGroupedInt(bs.boosts)} / ${formatGroupedInt(bs.nextLevelBoosts)} boosts to Level ${bs.level + 1}',
                          style: TextStyle(
                            color: p.textSecondary,
                            fontSize: 12.6,
                            fontFamily: fontFamily,
                          ),
                        ),
                      ],
                    ),
                  ),
                  ExteraTonalButton(
                    palette: p,
                    fontFamily: fontFamily,
                    label: 'Manage',
                    icon: 'premium',
                    height: 34,
                    radius: 10,
                    expanded: false,
                    onTap: () => showBoostsModal(
                      context,
                      widget.store,
                      widget.peerId,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              ClipRRect(
                borderRadius: BorderRadius.circular(7),
                child: Container(
                  height: 11,
                  color: p.isDark
                      ? Colors.white.withValues(alpha: 0.08)
                      : Colors.black.withValues(alpha: 0.07),
                  alignment: Alignment.centerLeft,
                  child: FractionallySizedBox(
                    widthFactor: progress,
                    heightFactor: 1.0,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(colors: _ChannelStatsDialogState._kBoostGradient),
                        borderRadius: BorderRadius.circular(7),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (bs.boostUrl.trim().isNotEmpty) ...<Widget>[
            const SizedBox(height: 12),
            ExteraSectionCard(
              palette: p,
              margin: EdgeInsets.zero,
              showDividers: false,
              padding: const EdgeInsets.fromLTRB(14, 10, 12, 10),
              children: <Widget>[
                Row(
                  children: <Widget>[
                    SolarIcon('link', size: 17, color: p.accent),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        bs.boostUrl,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: p.textPrimary,
                          fontSize: 13.0,
                          fontFamily: fontFamily,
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
                      onTap: () {
                        Clipboard.setData(ClipboardData(text: bs.boostUrl));
                        widget.store.showToast('Boost link copied');
                      },
                    ),
                  ],
                ),
              ],
            ),
          ],
          const SizedBox(height: 12),
          ExteraSectionCard(
            palette: p,
            margin: EdgeInsets.zero,
            showDividers: false,
            children: <Widget>[
              ExteraSettingsRow(
                palette: p,
                fontFamily: fontFamily,
                icon: 'premium',
                title: 'Your boosts on this chat',
                trailingText: '${bs.myBoostsHere}',
              ),
              ExteraSettingsRow(
                palette: p,
                fontFamily: fontFamily,
                icon: 'group',
                title: 'Available boost slots',
                trailingText: '${bs.slots.where((s) => s.isFree).length}',
              ),
            ],
          ),
        ],
      ),
    );
  }
}
