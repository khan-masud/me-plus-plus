import 'dart:io';

import 'package:drift/native.dart';
import 'package:tod/core/database/app_database.dart';

AppDatabase memoryDatabase() => AppDatabase.forExecutor(NativeDatabase.memory());

/// Opens the schema of an older release, seeded with [seed], and lets the app
/// upgrade it.
AppDatabase databaseFromFixture(int version, {List<String> seed = const []}) {
  final schema = File('test/fixtures/schema_v$version.sql').readAsStringSync();
  return AppDatabase.forExecutor(NativeDatabase.memory(setup: (raw) {
    raw.execute(schema);
    seed.forEach(raw.execute);
  }));
}
