import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../database/app_database.dart';
import '../database/database_provider.dart';
import '../providers/activity_log_provider.dart';
import '../l10n/tr.dart';

/// Deletes right away and offers Undo.
///
/// The row goes to the trash inside the same transaction, so nothing depends
/// on the app staying open until the message disappears.
Future<void> deleteWithUndo(
  BuildContext context,
  WidgetRef ref, {
  required String type,
  required int id,
  required String message,
  required Future<void> Function(AppDatabase db) delete,
  String? entityType,
  String? title,
}) async {
  final db = ref.read(databaseProvider);
  final log = ref.read(activityLogProvider.notifier);
  final messenger = ScaffoldMessenger.of(context);
  await delete(db);
  if (title != null) log.log(type: 'delete', entityType: entityType ?? type, entityTitle: title);
  messenger
    ..clearSnackBars()
    ..showSnackBar(SnackBar(
      content: Text(message),
      duration: const Duration(seconds: 5),
      persist: false,
      action: SnackBarAction(label: tr('UNDO'), onPressed: () => db.undoDelete(type, id)),
    ));
}
