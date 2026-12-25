import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// A round tick with a 44 px touch area, announced as a checkbox.
class TaskCheckbox extends StatelessWidget {
  const TaskCheckbox({
    super.key,
    required this.checked,
    required this.label,
    required this.onTap,
    this.color,
    this.size = 26,
  });

  final bool checked;
  final String label;
  final VoidCallback onTap;
  final Color? color;
  final double size;

  @override
  Widget build(BuildContext context) {
    final active = color ?? context.me.accent;
    return Semantics(
      checked: checked,
      label: label,
      button: true,
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox.square(
          dimension: 44,
          child: Center(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              width: size,
              height: size,
              decoration: BoxDecoration(
                color: checked ? active : Colors.transparent,
                border: Border.all(color: checked ? active : (color ?? context.me.mute), width: 2),
                shape: BoxShape.circle,
              ),
              child: checked ? Icon(Icons.check_rounded, size: size * .65, color: context.me.onAccent) : null,
            ),
          ),
        ),
      ),
    );
  }
}
