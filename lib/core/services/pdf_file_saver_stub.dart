import 'dart:typed_data';
import '../l10n/tr.dart';

Future<String?> savePdfFile(Uint8List bytes, String fileName) {
  throw UnsupportedError(tr('PDF save is not supported on this platform'));
}