import 'dart:typed_data';
import '../l10n/tr.dart';

Future<String?> saveBackupFile(Uint8List bytes, String fileName) {
  throw UnsupportedError(tr('Backup save is not supported on this platform'));
}
