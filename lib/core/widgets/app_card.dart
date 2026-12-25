import 'package:flutter/material.dart';
import '../theme/app_dimensions.dart';

/// A flat tile.
class AppCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final VoidCallback? onTap;
  final Color? color;

  const AppCard({super.key, required this.child, this.padding, this.onTap, this.color});

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(AppDimensions.radiusLg);
    return Material(
      color: color ?? Theme.of(context).cardTheme.color,
      borderRadius: radius,
      child: InkWell(
        onTap: onTap,
        borderRadius: radius,
        child: Padding(padding: padding ?? const EdgeInsets.all(AppDimensions.base), child: child),
      ),
    );
  }
}
