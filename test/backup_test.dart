import 'dart:convert';
import 'dart:typed_data';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tod/core/database/app_database.dart';
import 'package:tod/core/services/backup_app_files.dart';
import 'package:tod/core/services/backup_codec.dart';
import 'package:tod/core/services/backup_service.dart';

import 'dart:io';

import 'support/test_database.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  final now = DateTime.now();
  late AppDatabase db;
  late AppBackupService service;
  late Directory docs;

  setUp(() async {
    db = memoryDatabase();
    service = AppBackupService(db);
    docs = await Directory.systemTemp.createTemp('mepp');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (_) async => docs.path,
    );
    SharedPreferences.setMockInitialValues({'theme_mode': 'dark'});
    FlutterSecureStorage.setMockInitialValues({'user_pin_hash': 'h', 'user_pin_salt': 's'});
  });
  tearDown(() async {
    await db.close();
    await docs.delete(recursive: true);
  });

  Future<void> seed() async {
    final id = await db.addNote(NotesCompanion.insert(title: 'নোট', createdAt: now, updatedAt: now));
    await db.addNoteVersion(NoteVersionsCompanion.insert(noteId: id, title: 'v1', createdAt: now));
    await File('${docs.path}/profile/a.png').create(recursive: true).then((f) => f.writeAsBytes([1, 2, 3]));
  }

  test('an encrypted backup needs the right password and hides the content', () async {
    final bytes = await BackupCodec.encode({'secret': 'my diary'}, password: 'correct horse');
    expect(BackupCodec.isEncrypted(bytes), isTrue);
    expect(latin1.decode(bytes).contains('diary'), isFalse);
    await expectLater(BackupCodec.decode(bytes), throwsA(isA<BackupPasswordException>()));
    await expectLater(BackupCodec.decode(bytes, password: 'wrong'), throwsA(isA<BackupPasswordException>()));
    expect(await BackupCodec.decode(bytes, password: 'correct horse'), {'secret': 'my diary'});
    bytes[bytes.length ~/ 2] ^= 1;
    await expectLater(BackupCodec.decode(bytes, password: 'correct horse'), throwsA(isA<BackupException>()));
  });

  test('full round trip restores rows, files and settings, and keeps the PIN', () async {
    await seed();
    final bytes = await BackupCodec.encode(await service.buildPayload());
    expect(utf8.decode(utf8.encode(jsonEncode(await service.buildPayload()))).contains('user_pin'), isFalse);

    await db.deleteNote(1);
    await File('${docs.path}/profile/a.png').delete();
    await File('${docs.path}/profile/new.png').writeAsBytes([9]);
    await (await SharedPreferences.getInstance()).setString('theme_mode', 'light');

    final notes = db.watchAllNotes();
    final preview = await service.open(bytes);
    expect(preview.counts['notes'], 1);
    final seen = expectLater(notes.map((n) => n.length), emitsThrough(1));
    await service.restore(preview);
    await seen;

    expect((await db.select(db.noteVersions).get()).single.title, 'v1');
    expect(await File('${docs.path}/profile/a.png').readAsBytes(), [1, 2, 3]);
    expect(File('${docs.path}/profile/new.png').existsSync(), isFalse);
    expect((await SharedPreferences.getInstance()).getString('theme_mode'), 'dark');
    expect(await const FlutterSecureStorage().read(key: 'user_pin_hash'), 'h');

    // The state from just before the restore can be brought back.
    await service.restore(await service.open(await readLocalBackup(AppBackupService.beforeRestoreName)));
    expect(await db.select(db.notes).get(), isEmpty);
  });

  test('a failed database restore leaves the data unchanged', () async {
    await seed();
    await expectLater(
      service.restoreDatabase({
        'todos': [
          {'id': 1, 'title': null},
        ],
      }),
      throwsA(anything),
    );
    expect((await db.select(db.notes).get()).length, 1);
  });

  test('reads backups from version 2.0, including orphan rows', () async {
    final d = now.millisecondsSinceEpoch ~/ 1000;
    final old = {
      'magic': 'tod-backup-v1',
      'database': {
        'todos': [
          {'id': 1, 'title': 'old', 'sub_tasks': '[]', 'created_at': d, 'updated_at': d},
        ],
        'note_versions': [
          {'id': 1, 'note_id': 77, 'title': 'x', 'content': '', 'created_at': d},
        ],
      },
    };
    await service.restore(await service.open(Uint8List.fromList(utf8.encode(jsonEncode(old)))));
    expect((await db.select(db.todos).get()).single.title, 'old');
    expect(await db.select(db.noteVersions).get(), isEmpty);
  });

  test('rejects other files and newer versions', () async {
    for (final bad in ['hello', '[1]', '{"magic":"x"}']) {
      await expectLater(service.open(Uint8List.fromList(utf8.encode(bad))), throwsA(isA<BackupException>()));
    }
    final newer = await BackupCodec.encode({'schemaVersion': 999, 'database': {'todos': <Object>[]}});
    await expectLater(service.open(newer), throwsA(isA<BackupException>()));
  });

  test('automatic copies run once a day and only five are kept', () async {
    for (var day = 1; day <= 7; day++) {
      await service.runAutoBackupIfDue(now: DateTime(2026, 1, day));
      await service.runAutoBackupIfDue(now: DateTime(2026, 1, day, 20));
    }
    final names = (await listLocalBackups()).map((b) => b.name).toList()..sort();
    expect(names.length, 5);
    expect(names.first, 'auto_2026-01-03.mepp');
  });
}
