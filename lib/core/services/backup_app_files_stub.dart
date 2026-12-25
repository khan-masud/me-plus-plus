import 'dart:typed_data';
import '../l10n/tr.dart';

// Browsers have no app documents directory, so there is nothing to back up
// and nowhere to keep local copies.

typedef LocalBackup = ({String name, DateTime modified, int size});

Future<List<Map<String, dynamic>>> collectAppFilesForBackup() async => const [];

Future<void> restoreAppFilesFromBackup(List<dynamic> files) async {}

Future<void> writeLocalBackup(String name, Uint8List bytes) async {}

Future<List<LocalBackup>> listLocalBackups() async => const [];

Future<Uint8List> readLocalBackup(String name) => throw UnsupportedError(tr('No local backups on this platform'));

Future<void> deleteLocalBackup(String name) async {}

Future<String> writeShareableBackup(String name, Uint8List bytes) =>
    throw UnsupportedError(tr('Sharing is not available on this platform'));
