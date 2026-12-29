import 'package:flutter/material.dart';

import '../../kit/extera_kit.dart';
import '../../state/chat_store.dart';
import '../../state/controllers/performance_controller.dart';
import '../../state/extera_config.dart';
import '../../theme/extera_theme.dart';
import '../solar_icon.dart';

class PerformanceModeSection extends StatelessWidget {
  const PerformanceModeSection({
    super.key,
    required this.store,
    required this.palette,
    required this.config,
    required this.fontFamily,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final ExteraConfig config;
  final String? fontFamily;

  static const List<({PerformanceTier tier, String icon, Color color})> _modes =
      <({PerformanceTier tier, String icon, Color color})>[
    (
      tier: PerformanceTier.auto,
      icon: 'settings_advanced',
      color: Color(0xFF399EF3),
    ),
    (
      tier: PerformanceTier.ultra,
      icon: 'speed',
      color: Color(0xFF22B8CF),
    ),
    (
      tier: PerformanceTier.balanced,
      icon: 'settings_power',
      color: Color(0xFF4CAF50),
    ),
    (
      tier: PerformanceTier.potato,
      icon: 'battery',
      color: Color(0xFFEAA368),
    ),
  ];

  String _subtitleFor(PerformanceTier tier, PerformancePolicy policy) {
    switch (tier) {
      case PerformanceTier.auto:
        final detected = PerformancePolicy.detectTier(
          cpuCores: policy.cpuCores,
          totalRamMb: policy.totalRamMb,
          softwareGl: policy.softwareGl,
          glRenderer: policy.glRenderer,
        );
        return 'Detected: ${PerformancePolicy.tierLabel(detected)} · '
            '${policy.hardwareSummary}';
      case PerformanceTier.ultra:
        return 'Full blur, liquid glass shader, 60fps stickers, 192 MB cache';
      case PerformanceTier.balanced:
        return 'Static blur only, 30fps stickers, 96 MB cache';
      case PerformanceTier.potato:
        return 'Zero blur, reduced motion, 15fps/static emojis, 48 MB cache';
    }
  }

  Widget _buildIndicator(bool selected, ExteraPalette p) {
    if (selected) {
      return SolarIcon('check_circle', size: 20, color: p.accent);
    }
    return Container(
      width: 20,
      height: 20,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: p.textSecondary.withValues(alpha: 0.35),
          width: 1.6,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = palette;
    return ValueListenableBuilder<PerformancePolicy>(
      valueListenable: PerformanceController.instance,
      builder: (context, policy, _) {
        final selectedTier = config.performanceTier;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            ExteraSectionHeader(
              title: 'Performance Mode',
              palette: p,
              fontFamily: fontFamily,
            ),
            ExteraSectionCard(
              palette: p,
              radius: config.sectionRadius,
              dividerIndent: 60,
              children: _modes.map((mode) {
                final selected = selectedTier == mode.tier;
                return ExteraSettingsRow(
                  palette: p,
                  fontFamily: fontFamily,
                  leading: ExteraIconBadge(
                    icon: mode.icon,
                    color: mode.color,
                    palette: p,
                    style: config.settingsIconStyle,
                  ),
                  title: PerformancePolicy.tierLabel(mode.tier),
                  subtitle: _subtitleFor(mode.tier, policy),
                  trailing: _buildIndicator(selected, p),
                  onTap: () {
                    store.updateConfig(
                      (c) => c.copyWith(performanceTier: mode.tier),
                    );
                    PerformanceController.instance.configure(tier: mode.tier);
                  },
                );
              }).toList(growable: false),
            ),
            ExteraSectionCaption(
              text: 'Controls backdrop blur, shaders, animation frame rate, '
                  'and image cache limits. Active: '
                  '${PerformancePolicy.tierLabel(policy.effectiveTier)}.',
              palette: p,
              fontFamily: fontFamily,
            ),
          ],
        );
      },
    );
  }
}
