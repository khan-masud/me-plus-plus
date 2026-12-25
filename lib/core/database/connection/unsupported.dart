import 'package:drift/drift.dart';

QueryExecutor connect() {
  throw UnsupportedError('This platform is not supported');
}

Future<bool> databaseExists() async => true;
