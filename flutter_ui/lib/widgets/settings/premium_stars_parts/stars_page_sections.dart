part of '../premium_stars_pages.dart';

extension _TelegramStarsPageSections on _TelegramStarsPageState {
  Widget _buildBalanceCard(
    ExteraPalette p,
    ExteraConfig cfg,
    PremiumStarsState ps,
  ) {
    final animationsEnabled = ExteraMotion.animationsEnabled(context) &&
        widget.store.coreSettings
            .isAnimationEnabled(PowerSavingBits.animations);
    final targetBalance = ps.starsBalance + (ps.starsBalanceNano / 1e9);

    return ExteraSectionCard(
      palette: p,
      radius: cfg.sectionRadius,
      showDividers: false,
      padding: const EdgeInsets.fromLTRB(18, 22, 18, 18),
      children: <Widget>[
        Center(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: <Widget>[
              SizedBox(
                width: 58,
                height: 58,
                child: Stack(
                  alignment: Alignment.center,
                  children: <Widget>[
                    CustomPaint(
                      size: const Size(58, 58),
                      painter: _BalanceStarOrbitPainter(isDark: p.isDark),
                    ),
                    Premium3dHeroWidget(
                      kind: Premium3dKind.goldenStar,
                      size: 42,
                      interactive: false,
                      animationsEnabled: animationsEnabled,
                      isDark: p.isDark,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              if (!ps.loaded)
                Text(
                  '—',
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 34.0,
                    fontWeight: FontWeight.w700,
                    height: 1.05,
                    fontFamily: widget.fontFamily,
                  ),
                )
              else
                TweenAnimationBuilder<double>(
                  tween: Tween<double>(begin: 0.0, end: targetBalance),
                  duration: animationsEnabled
                      ? const Duration(milliseconds: 520)
                      : Duration.zero,
                  curve: ExteraMotion.curve(context, smooth: true),
                  builder: (context, animatedVal, _) {
                    final settled = (animatedVal - targetBalance).abs() < 1e-6;
                    final bal = settled
                        ? _splitStarsBalance(
                            ps.starsBalance,
                            ps.starsBalanceNano,
                          )
                        : _splitStarsBalance(
                            animatedVal.truncate(),
                            ps.starsBalanceNano != 0
                                ? ((animatedVal - animatedVal.truncate())
                                            .abs() *
                                        1e9)
                                    .round()
                                : 0,
                          );
                    return RichText(
                      text: TextSpan(
                        style: TextStyle(
                          fontFamily: widget.fontFamily,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
                        children: <InlineSpan>[
                          TextSpan(
                            text: bal.whole,
                            style: TextStyle(
                              color: p.textPrimary,
                              fontSize: 35.0,
                              fontWeight: FontWeight.w700,
                              height: 1.05,
                              fontFeatures: const <FontFeature>[
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                          if (bal.frac.isNotEmpty)
                            TextSpan(
                              text: bal.frac,
                              style: TextStyle(
                                color: p.textPrimary,
                                fontSize: 22.0,
                                fontWeight: FontWeight.w600,
                                height: 1.05,
                                fontFeatures: const <FontFeature>[
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                        ],
                      ),
                    );
                  },
                ),
            ],
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'your balance',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: p.textSecondary,
            fontSize: 13.5,
            fontFamily: widget.fontFamily,
            fontFamilyFallback: ExteraTypography.fallbackChain,
          ),
        ),
        const SizedBox(height: 18),
        Row(
          children: <Widget>[
            Expanded(
              child: _PillActionButton(
                label: 'Top Up',
                color: const Color(0xFF2EA6FF),
                fontFamily: widget.fontFamily,
                leading: Container(
                  width: 18,
                  height: 18,
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                  ),
                  child: const Center(
                    child: SolarIcon(
                      'add',
                      size: 13,
                      color: Color(0xFF2EA6FF),
                    ),
                  ),
                ),
                onTap: _openTopupModal,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _PillActionButton(
                label: 'Stats',
                color: const Color(0xFF2EA6FF),
                fontFamily: widget.fontFamily,
                leading: const SizedBox(
                  width: 17,
                  height: 17,
                  child: CustomPaint(
                    painter: _MiniBarChartPainter(Colors.white),
                  ),
                ),
                onTap: _openStatsModal,
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Center(
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _openGiftStarsModal,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    SolarIcon('list_group', size: 20, color: p.accent),
                    const SizedBox(width: 7),
                    Text(
                      'Gift Stars to Friends',
                      style: TextStyle(
                        color: p.accent,
                        fontSize: 13.8,
                        fontWeight: FontWeight.w500,
                        fontFamily: widget.fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildEarnStarsCard(ExteraPalette p) {
    return ExteraSectionCard(
      palette: p,
      radius: widget.config.sectionRadius,
      showDividers: false,
      children: <Widget>[
        _InteractiveCardRow(
          palette: p,
          onTap: _openAffiliateModal,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
          child: Row(
            children: <Widget>[
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: const Color(0xFF2FC852),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Center(
                  child: SolarIcon(
                    'premium',
                    size: 20,
                    color: Colors.white,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Text(
                          'Earn Stars',
                          style: TextStyle(
                            color: p.textPrimary,
                            fontSize: 14.8,
                            fontWeight: FontWeight.w600,
                            fontFamily: widget.fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                        const SizedBox(width: 7),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFF2EA6FF),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: const Text(
                            'NEW',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 9.8,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.4,
                              height: 1.0,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'Distribute links to mini apps and earn a share of their revenue in Stars.',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: p.textSecondary,
                        fontSize: 12.6,
                        height: 1.3,
                        fontFamily: widget.fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              SolarIcon(
                'chevron_right',
                size: 17,
                color: p.textSecondary.withValues(alpha: 0.65),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSubscriptionsCard(
    ExteraPalette p,
    List<StarSubscriptionItem> subs,
  ) {
    return ExteraSectionCard(
      palette: p,
      radius: widget.config.sectionRadius,
      dividerIndent: 68,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Text(
            'My subscriptions',
            style: TextStyle(
              color: p.accent,
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              fontFamily: widget.fontFamily,
              fontFamilyFallback: ExteraTypography.fallbackChain,
            ),
          ),
        ),
        for (final sub in subs) _buildSubscriptionRow(p, sub),
      ],
    );
  }

  Widget _buildSubscriptionRow(ExteraPalette p, StarSubscriptionItem sub) {
    final name = sub.title.trim().isNotEmpty
        ? sub.title.trim()
        : (sub.peerName.trim().isNotEmpty
            ? sub.peerName.trim()
            : 'Subscription');
    final isCanceled = sub.canceled || sub.botCanceled;
    final dateText = _formatShortMonthDay(sub.untilDate);
    final subLine = dateText.isNotEmpty
        ? 'expires on $dateText'
        : (isCanceled ? 'canceled' : 'active');

    return _InteractiveCardRow(
      palette: p,
      onTap: () => _openSubscriptionDetail(sub),
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
      child: Row(
        children: <Widget>[
          PeerAvatar(
            size: 40,
            colorIndex: sub.peerId.abs(),
            initials: name.isNotEmpty ? name[0].toUpperCase() : '?',
            avatarCorners: 999,
            store: widget.store,
            peerId: sub.peerId,
            hasAvatar: sub.peerId != 0,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                    fontFamily: widget.fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subLine,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: p.textSecondary,
                    fontSize: 12.6,
                    fontFamily: widget.fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Text(
            isCanceled ? 'canceled' : 'active',
            style: TextStyle(
              color: isCanceled ? const Color(0xFFF25555) : _kIncomingGreen,
              fontSize: 13.0,
              fontWeight: FontWeight.w500,
              fontFamily: widget.fontFamily,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(
    ExteraPalette p,
    ExteraConfig cfg, {
    required String icon,
    required String title,
    required String subtitle,
  }) {
    return ExteraSectionCard(
      palette: p,
      radius: cfg.sectionRadius,
      showDividers: false,
      padding: const EdgeInsets.fromLTRB(24, 30, 24, 32),
      children: <Widget>[
        Center(
          child: Container(
            width: 50,
            height: 50,
            decoration: BoxDecoration(
              color: _kStarsGold.withValues(alpha: 0.14),
              shape: BoxShape.circle,
            ),
            child: Center(
              child: SolarIcon(icon, size: 24, color: _kStarsGold),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          title,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: p.textPrimary,
            fontSize: 14.5,
            fontWeight: FontWeight.w500,
            fontFamily: widget.fontFamily,
            fontFamilyFallback: ExteraTypography.fallbackChain,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          subtitle,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: p.textSecondary,
            fontSize: 12.8,
            height: 1.35,
            fontFamily: widget.fontFamily,
            fontFamilyFallback: ExteraTypography.fallbackChain,
          ),
        ),
      ],
    );
  }
}
