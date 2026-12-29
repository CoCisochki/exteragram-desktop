part of '../channel_stats_modal.dart';

extension _ChannelStatsOverviewTab on _ChannelStatsDialogState {
  Widget _buildOverviewTab(
    ChannelStatsData? stats,
    ExteraPalette p,
    String fontFamily,
  ) {
    if (stats == null || stats.loading) {
      return Center(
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
                'Loading statistics…',
                style: TextStyle(
                  color: p.textSecondary,
                  fontSize: 13.4,
                  fontFamily: fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (stats.error.isNotEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: p.danger.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(16),
                ),
                alignment: Alignment.center,
                child: SolarIcon('info', size: 22, color: p.danger),
              ),
              const SizedBox(height: 12),
              Text(
                stats.error,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: p.textSecondary,
                  fontSize: 13.4,
                  fontFamily: fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
              const SizedBox(height: 14),
              ExteraTonalButton(
                palette: p,
                fontFamily: fontFamily,
                label: 'Retry',
                expanded: false,
                onTap: () => widget.store.loadChannelStats(widget.peerId),
              ),
            ],
          ),
        ),
      );
    }

    final rangeText = _formatDateRange(stats.periodFrom, stats.periodTo);
    final kpis = _buildKpiSpecs(stats);
    final hasAnyData = kpis.isNotEmpty ||
        stats.graphs.isNotEmpty ||
        stats.recentPosts.isNotEmpty ||
        stats.topPosters.isNotEmpty;

    if (!hasAnyData) {
      return Center(
        child: Text(
          'No statistics available yet.',
          style: TextStyle(
            color: p.textSecondary,
            fontSize: 13.4,
            fontFamily: fontFamily,
          ),
        ),
      );
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (rangeText.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 2, 4, 10),
              child: Row(
                children: <Widget>[
                  SolarIcon('history', size: 14, color: p.textSecondary),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      rangeText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: p.textSecondary,
                        fontSize: 12.4,
                        fontWeight: FontWeight.w500,
                        fontFamily: fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          if (kpis.isNotEmpty) ...<Widget>[
            ExteraSectionHeader(
              title: 'Overview',
              palette: p,
              fontFamily: fontFamily,
              padding: const EdgeInsets.fromLTRB(4, 2, 4, 8),
            ),
            LayoutBuilder(
              builder: (context, constraints) {
                final columns = constraints.maxWidth >= 520 ? 3 : 2;
                const spacing = 8.0;
                final cardWidth =
                    (constraints.maxWidth - spacing * (columns - 1)) / columns;
                return Wrap(
                  spacing: spacing,
                  runSpacing: spacing,
                  children: kpis
                      .map(
                        (kpi) => SizedBox(
                          width: cardWidth,
                          child: _KpiCard(
                            spec: kpi,
                            palette: p,
                            fontFamily: fontFamily,
                          ),
                        ),
                      )
                      .toList(growable: false),
                );
              },
            ),
            const SizedBox(height: 14),
          ],
          if (stats.graphs.isNotEmpty) ...<Widget>[
            ExteraSectionHeader(
              title: 'Trends',
              palette: p,
              fontFamily: fontFamily,
              padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
            ),
            for (var i = 0; i < stats.graphs.length; i++) ...<Widget>[
              if (i > 0) const SizedBox(height: 10),
              _StatsGraphCard(
                graph: stats.graphs[i],
                palette: p,
                fontFamily: fontFamily,
              ),
            ],
            const SizedBox(height: 14),
          ],
          if (stats.recentPosts.isNotEmpty) ...<Widget>[
            ExteraSectionHeader(
              title: 'Recent Posts',
              palette: p,
              fontFamily: fontFamily,
              padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
            ),
            ExteraSectionCard(
              palette: p,
              margin: EdgeInsets.zero,
              showDividers: true,
              dividerIndent: 16,
              children: stats.recentPosts
                  .map(
                    (post) => _RecentPostRow(
                      post: post,
                      palette: p,
                      fontFamily: fontFamily,
                      onTap: !post.isStory && post.msgId != 0
                          ? () {
                              Navigator.of(context).pop();
                              widget.store.jumpToMessage(
                                widget.peerId,
                                post.msgId,
                              );
                            }
                          : null,
                    ),
                  )
                  .toList(growable: false),
            ),
            const SizedBox(height: 14),
          ],
          if (stats.topPosters.isNotEmpty) ...<Widget>[
            ExteraSectionHeader(
              title: 'Top Posters',
              palette: p,
              fontFamily: fontFamily,
              padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
            ),
            ExteraSectionCard(
              palette: p,
              margin: EdgeInsets.zero,
              showDividers: true,
              dividerIndent: 60,
              children: stats.topPosters
                  .map(
                    (poster) => _TopPosterRow(
                      poster: poster,
                      store: widget.store,
                      palette: p,
                      fontFamily: fontFamily,
                    ),
                  )
                  .toList(growable: false),
            ),
          ],
        ],
      ),
    );
  }

  List<_KpiSpec> _buildKpiSpecs(ChannelStatsData stats) {
    final notifPct = stats.enabledNotificationsTotal > 0
        ? (stats.enabledNotificationsPart /
                stats.enabledNotificationsTotal *
                100.0)
            .clamp(0.0, 100.0)
        : (stats.enabledNotificationsPart > 0
            ? stats.enabledNotificationsPart.clamp(0.0, 100.0)
            : 0.0);

    if (stats.isMegagroup) {
      return <_KpiSpec>[
        _KpiSpec(
          label: 'Members',
          icon: 'group',
          current: stats.followersCurrent,
          previous: stats.followersPrevious,
        ),
        _KpiSpec(
          label: 'Messages',
          icon: 'chat_bubble',
          current: stats.messagesCurrent,
          previous: stats.messagesPrevious,
        ),
        _KpiSpec(
          label: 'Viewers',
          icon: 'eye',
          current: stats.viewersCurrent,
          previous: stats.viewersPrevious,
        ),
        _KpiSpec(
          label: 'Posters',
          icon: 'profile',
          current: stats.postersCurrent,
          previous: stats.postersPrevious,
        ),
      ];
    }

    return <_KpiSpec>[
      _KpiSpec(
        label: 'Followers',
        icon: 'group',
        current: stats.followersCurrent,
        previous: stats.followersPrevious,
      ),
      _KpiSpec(
        label: 'Views/post',
        icon: 'eye',
        current: stats.viewsPerPostCurrent,
        previous: stats.viewsPerPostPrevious,
      ),
      _KpiSpec(
        label: 'Shares/post',
        icon: 'forward',
        current: stats.sharesPerPostCurrent,
        previous: stats.sharesPerPostPrevious,
      ),
      _KpiSpec(
        label: 'Reactions/post',
        icon: 'reactions',
        current: stats.reactionsPerPostCurrent,
        previous: stats.reactionsPerPostPrevious,
      ),
      _KpiSpec(
        label: 'Enabled notifications %',
        icon: 'notifications',
        current: notifPct,
        previous: 0,
        isPercent: true,
        subtitleOverride: stats.enabledNotificationsTotal > 0
            ? '${_formatCompactNumber(stats.enabledNotificationsPart)} / '
                '${_formatCompactNumber(stats.enabledNotificationsTotal)}'
            : null,
      ),
    ];
  }
}
