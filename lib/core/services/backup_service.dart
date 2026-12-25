import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../providers/auth_provider.dart';
import '../database/app_database.dart';
import 'backup_app_files.dart';
import 'backup_codec.dart';
import 'backup_file_saver.dart';
import '../l10n/tr.dart';

/// A backup that was read and checked, but not applied yet.
class BackupPreview {
  const BackupPreview._(this._payload, this.createdAt, this.counts);

  final Map<String, dynamic> _payload;
  final DateTime? createdAt;

  /// Rows per table, for the confirmation dialog.
  final Map<String, int> counts;
}

class AppBackupService {
  AppBackupService(this._db);

  final AppDatabase _db;
  final _secureStorage = const FlutterSecureStorage();

  static const beforeRestoreName = 'before_restore.mepp';
  static const _autoPrefix = 'auto_';
  static const _autoKeep = 5;
  static const lastExportKey = 'last_backup_export';

  /// Secrets the user typed in; only worth carrying in an encrypted file.
  static const _secretPreferences = {'custom_weather_api_key', 'weather_api_key'};

  String _fileName() => 'meplusplus_${DateFormat('yyyy-MM-dd_HHmm').format(DateTime.now())}.mepp';

  /// Lets the user choose where to save. Returns null when cancelled.
  Future<String?> exportToFile({String? password}) async {
    final bytes = await BackupCodec.encode(await buildPayload(includeSecrets: password != null), password: password);
    final path = await saveBackupFile(bytes, _fileName());
    if (path == null || path.trim().isEmpty) return null;
    await _rememberExport();
    return path;
  }

  /// Hands the file to another app, such as Google Drive or an email client.
  Future<bool> exportToShareSheet({String? password}) async {
    final bytes = await BackupCodec.encode(await buildPayload(includeSecrets: password != null), password: password);
    final path = await writeShareableBackup(_fileName(), bytes);
    final result = await Share.shareXFiles([XFile(path, mimeType: 'application/octet-stream')]);
    if (result.status == ShareResultStatus.dismissed) return false;
    await _rememberExport();
    return true;
  }

  Future<void> _rememberExport() async =>
      (await SharedPreferences.getInstance()).setInt(lastExportKey, DateTime.now().millisecondsSinceEpoch);

  Future<Uint8List?> pickBackupFile() async {
    // Some file managers grey out unknown extensions, so any file can be
    // picked and its content decides.
    final picked = await FilePicker.platform.pickFiles(
      dialogTitle: tr('Select a Me++ backup'),
      type: FileType.any,
      withData: true,
    );
    if (picked == null || picked.files.isEmpty) return null;
    final bytes = picked.files.single.bytes;
    if (bytes == null || bytes.isEmpty) throw BackupException(tr('The selected file is empty.'));
    return bytes;
  }

  /// Reads and validates a backup without changing anything.
  Future<BackupPreview> open(Uint8List bytes, {String? password}) async {
    final payload = await BackupCodec.decode(bytes, password: password);
    final version = payload['schemaVersion'];
    if (version is int && version > _db.schemaVersion) {
      throw BackupException(tr('This backup comes from a newer version of Me++. Update the app first.'));
    }
    final database = payload['database'];
    if (database is! Map || !database.containsKey('todos')) {
      throw BackupException(tr('This backup file has no app data in it.'));
    }
    final counts = <String, int>{};
    for (final entry in database.entries) {
      final rows = entry.value;
      if (rows is! List || rows.any((r) => r is! Map)) {
        throw BackupException(tr('This backup file is damaged.'));
      }
      counts['${entry.key}'] = rows.length;
    }
    return BackupPreview._(payload, DateTime.tryParse('${payload['createdAt']}'), counts);
  }

  /// Replaces all data with [backup], after keeping a copy of the current data
  /// that [beforeRestoreName] can bring back.
  Future<void> restore(BackupPreview backup) async {
    final payload = backup._payload;
    final current = await buildPayload(includeSecrets: true);
    if (!kIsWeb) await writeLocalBackup(beforeRestoreName, await BackupCodec.encode(current));

    await restoreDatabase(payload['database'] as Map);
    final files = payload['appFiles'];
    if (files is List) {
      try {
        await restoreAppFilesFromBackup(files);
      } catch (_) {
        await restoreDatabase(current['database'] as Map);
        rethrow;
      }
    }
    await _restorePreferences(payload['sharedPreferences']);
    await _restoreSecureStorage(payload['secureStorage']);
  }

  /// Keeps a daily copy of the data (without photos) inside the app, as a way
  /// back from mistakes. It does not survive uninstalling the app.
  Future<void> runAutoBackupIfDue({DateTime? now}) async {
    if (kIsWeb) return;
    final name = '$_autoPrefix${DateFormat('yyyy-MM-dd').format(now ?? DateTime.now())}.mepp';
    final existing = (await listLocalBackups()).where((b) => b.name.startsWith(_autoPrefix)).toList();
    if (existing.any((b) => b.name == name)) return;
    await writeLocalBackup(
      name,
      await BackupCodec.encode(await buildPayload(includeFiles: false, includeSecrets: true)),
    );
    final old = existing.map((b) => b.name).toList()..sort((a, b) => b.compareTo(a));
    for (final stale in old.skip(_autoKeep - 1)) {
      await deleteLocalBackup(stale);
    }
  }

  Future<Map<String, dynamic>> buildPayload({bool includeFiles = true, bool includeSecrets = false}) async {
    final prefs = await SharedPreferences.getInstance();
    final secure = Map.of(await _secureStorage.readAll())
      ..removeWhere((key, _) => AuthNotifier.deviceOnlyKeys.contains(key));
    return {
      'magic': 'meplusplus-backup',
      'schemaVersion': _db.schemaVersion,
      'createdAt': DateTime.now().toIso8601String(),
      'database': {
        for (final table in _db.allTables)
          table.actualTableName: [
            for (final row in await _db.customSelect('SELECT * FROM "${table.actualTableName}"').get()) row.data,
          ],
      },
      if (includeFiles) 'appFiles': await collectAppFilesForBackup(),
      'sharedPreferences': [
        for (final key in prefs.getKeys().toList()..sort())
          if (includeSecrets || !_secretPreferences.contains(key)) _describePreference(key, prefs.get(key)),
      ],
      if (includeSecrets) 'secureStorage': secure,
    };
  }

  Map<String, Object?> _describePreference(String key, Object? value) => {
        'key': key,
        'type': switch (value) {
          bool() => 'bool',
          int() => 'int',
          double() => 'double',
          String() => 'string',
          _ => 'stringList',
        },
        'value': value,
      };

  /// Swaps the content of every table in one transaction: it either finishes
  /// completely or leaves the current data as it was.
  Future<void> restoreDatabase(Map<dynamic, dynamic> incoming) async {
    await _db.transaction(() async {
      await _db.customStatement('PRAGMA defer_foreign_keys = ON');
      for (final table in _db.allTables) {
        await _db.customStatement('DELETE FROM "${table.actualTableName}"');
      }
      for (final table in _db.allTables) {
        final rows = incoming[table.actualTableName];
        if (rows is! List) continue;
        final known = table.$columns.map((c) => c.name).toSet();
        for (final row in rows) {
          final values = <String, Object?>{
            for (final entry in (row as Map).entries)
              if (known.contains(entry.key)) entry.key as String: _columnValue(entry.value),
          };
          if (values.isNotEmpty) await _db.insertRawRow(table.actualTableName, values);
        }
      }
      await _db.repairImportedData();
    });
    _db.markTablesUpdated(_db.allTables);
  }

  Object? _columnValue(Object? value) => value is bool ? (value ? 1 : 0) : value;

  Future<void> _restorePreferences(Object? section) async {
    if (section is! List) return;
    final prefs = await SharedPreferences.getInstance();
    final lastExport = prefs.getInt(lastExportKey);
    await prefs.clear();
    for (final item in section.whereType<Map<dynamic, dynamic>>()) {
      final key = item['key'];
      final value = item['value'];
      if (key is! String) continue;
      switch ((item['type'], value)) {
        case ('bool', bool v):
          await prefs.setBool(key, v);
        case ('int', num v):
          await prefs.setInt(key, v.toInt());
        case ('double', num v):
          await prefs.setDouble(key, v.toDouble());
        case ('string', String v):
          await prefs.setString(key, v);
        case ('stringList', List<dynamic> v):
          await prefs.setStringList(key, [for (final e in v) '$e']);
      }
    }
    if (lastExport != null) await prefs.setInt(lastExportKey, lastExport);
  }

  /// The PIN on this phone stays in force whatever the backup contains.
  Future<void> _restoreSecureStorage(Object? section) async {
    if (section is! Map) return;
    for (final entry in section.entries) {
      if (entry.value == null || AuthNotifier.deviceOnlyKeys.contains(entry.key)) continue;
      await _secureStorage.write(key: '${entry.key}', value: '${entry.value}');
    }
  }
}
