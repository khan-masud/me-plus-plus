import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// A 22 px box with a 48 px touch area, announced as a checkbox.
class TaskCheckbox extends StatelessWidget {
  const TaskCheckbox({super.key, required this.checked, required this.label, required this.onTap, this.color});

  final bool checked;
  final String label;
  final VoidCallback onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final active = color ?? AppColors.success;
    return Semantics(
      checked: checked,
      label: label,
      button: true,
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          width: 44,
          height: 44,
          child: Center(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                color: checked ? active : Colors.transparent,
                border: Border.all(color: checked ? active : Theme.of(context).colorScheme.outline, width: 1.8),
                borderRadius: BorderRadius.circular(7),
              ),
              child: checked ? const Icon(Icons.check_rounded, size: 15, color: Colors.white) : null,
            ),
          ),
        ),
      ),
    );
  }
}
