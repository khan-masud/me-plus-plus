import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

typedef LocalBackup = ({String name, DateTime modified, int size});

const _backupsDir = 'backups';

Future<List<Map<String, dynamic>>> collectAppFilesForBackup() async {
  final docs = await getApplicationDocumentsDirectory();
  final files = <Map<String, dynamic>>[];
  await for (final file in _userFiles(docs)) {
    files.add({
      'path': p.relative(file.path, from: docs.path).replaceAll('\\', '/'),
      'data': base64Encode(await file.readAsBytes()),
    });
  }
  files.sort((a, b) => (a['path'] as String).compareTo(b['path'] as String));
  return files;
}

/// Replaces the user's files with [files].
///
/// Everything is decoded into a staging folder first, so a damaged backup or a
/// full disk fails before any current file is touched.
Future<void> restoreAppFilesFromBackup(List<dynamic> files) async {
  final docs = await getApplicationDocumentsDirectory();
  final staging = Directory(p.join(docs.path, _backupsDir, 'restore_staging'));
  if (await staging.exists()) await staging.delete(recursive: true);
  await staging.create(recursive: true);

  try {
    final relativePaths = <String>[];
    for (final item in files) {
      if (item is! Map) continue;
      final rawPath = item['path'];
      final data = item['data'];
      if (rawPath is! String || data is! String) continue;
      final relative = p.normalize(rawPath.replaceAll('\\', '/').trim());
      if (relative == '.' || p.isAbsolute(relative) || p.split(relative).contains('..')) continue;
      if (_isExcluded(relative)) continue;
      final staged = File(p.join(staging.path, relative));
      await staged.parent.create(recursive: true);
      await staged.writeAsBytes(base64Decode(data), flush: true);
      relativePaths.add(relative);
    }

    for (final file in await _userFiles(docs).toList()) {
      await file.delete();
    }
    for (final relative in relativePaths) {
      final target = File(p.join(docs.path, relative));
      await target.parent.create(recursive: true);
      await File(p.join(staging.path, relative)).rename(target.path);
    }
  } finally {
    if (await staging.exists()) await staging.delete(recursive: true);
  }
}

Stream<File> _userFiles(Directory docs) async* {
  await for (final entity in docs.list(recursive: true, followLinks: false)) {
    if (entity is File && !_isExcluded(p.relative(entity.path, from: docs.path))) yield entity;
  }
}

bool _isExcluded(String relativePath) {
  final parts = p.split(p.normalize(relativePath));
  // flutter_assets and similar engine files live next to the user's files on
  // some platforms; the database is backed up as rows, not as a file.
  return parts.first == _backupsDir || parts.first == 'flutter_assets' || parts.first.startsWith('tod.sqlite');
}

Future<Directory> _localDirectory() async {
  final docs = await getApplicationDocumentsDirectory();
  return Directory(p.join(docs.path, _backupsDir)).create(recursive: true);
}

Future<void> writeLocalBackup(String name, Uint8List bytes) async {
  final dir = await _localDirectory();
  // Written aside and renamed, so an interrupted write never replaces a good copy.
  final temp = File(p.join(dir.path, '$name.tmp'));
  await temp.writeAsBytes(bytes, flush: true);
  await temp.rename(p.join(dir.path, name));
}

Future<List<LocalBackup>> listLocalBackups() async {
  final dir = await _localDirectory();
  final result = <LocalBackup>[];
  await for (final entity in dir.list()) {
    if (entity is! File || p.extension(entity.path) != '.mepp') continue;
    final stat = await entity.stat();
    result.add((name: p.basename(entity.path), modified: stat.modified, size: stat.size));
  }
  return result..sort((a, b) => b.modified.compareTo(a.modified));
}

Future<Uint8List> readLocalBackup(String name) async =>
    File(p.join((await _localDirectory()).path, p.basename(name))).readAsBytes();

Future<void> deleteLocalBackup(String name) async {
  final file = File(p.join((await _localDirectory()).path, p.basename(name)));
  if (await file.exists()) await file.delete();
}

Future<String> writeShareableBackup(String name, Uint8List bytes) async {
  final file = File(p.join((await getTemporaryDirectory()).path, name));
  await file.writeAsBytes(bytes, flush: true);
  return file.path;
}
