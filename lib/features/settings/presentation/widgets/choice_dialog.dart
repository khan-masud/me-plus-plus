import 'package:flutter/material.dart';
import '../../../../core/l10n/tr.dart';

/// Asks for one of [options] and marks the current one.
Future<T?> showChoice<T>(
  BuildContext context, {
  required String title,
  required T current,
  required Map<T, String> options,
}) =>
    showDialog<T>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        contentPadding: const EdgeInsets.symmetric(vertical: 12),
        content: SizedBox(
          width: 320,
          child: RadioGroup<T>(
            groupValue: current,
            onChanged: (value) => Navigator.pop(context, value),
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final MapEntry(key: value, value: label) in options.entries)
                  RadioListTile<T>(value: value, title: Text(label)),
              ],
            ),
          ),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('Cancel')))],
      ),
    );
