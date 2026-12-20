import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../theme/extera_theme.dart';

class IconPackScope extends InheritedWidget {
  const IconPackScope({
    super.key,
    required this.pack,
    required super.child,
  });

  final IconPack pack;

  static IconPack of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<IconPackScope>();
    return scope?.pack ?? IconPack.solar;
  }

  @override
  bool updateShouldNotify(covariant IconPackScope oldWidget) {
    return oldWidget.pack != pack;
  }
}

class SolarIcon extends StatelessWidget {
  const SolarIcon(
    this.name, {
    super.key,
    this.size = 20.0,
    required this.color,
    this.pack,
  });

  final String name;
  final double size;
  final Color color;
  final IconPack? pack;

  @override
  Widget build(BuildContext context) {
    final resolvedPack = pack ?? IconPackScope.of(context);
    final folder = switch (resolvedPack) {
      IconPack.solar => 'solar',
      IconPack.remix => 'remix',
      IconPack.defaultPack => 'default',
    };
    return SizedBox.square(
      dimension: size,
      child: SvgPicture.asset(
        'assets/icons/$folder/$name.svg',
        width: size,
        height: size,
        fit: BoxFit.contain,
        alignment: Alignment.center,
        colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
      ),
    );
  }
}
