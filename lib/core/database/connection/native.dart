import 'dart:io';
import 'package:drift/native.dart';
import 'package:drift/drift.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;

QueryExecutor connect() {
  return LazyDatabase(() async {
    final dbFolder = await getApplicationDocumentsDirectory();
    final file = File(p.join(dbFolder.path, 'tod.sqlite'));
    return NativeDatabase.createInBackground(file);
  });
}

Future<bool> databaseExists() async =>
    File(p.join((await getApplicationDocumentsDirectory()).path, 'tod.sqlite')).existsSync();
