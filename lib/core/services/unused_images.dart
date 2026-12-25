import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../database/app_database.dart';

/// Deletes note pictures and receipts that nothing refers to any more. Older
/// note versions and the trash count as references, and recent files are left
/// alone because their note may not be saved yet.
Future<int> deleteUnusedImages(AppDatabase db, {Directory? root, DateTime? now}) async {
  final documents = root ?? await getApplicationDocumentsDirectory();
  final limit = (now ?? DateTime.now()).subtract(const Duration(days: 1));
  final candidates = <File>[];
  for (final folder in ['note_images', 'receipts']) {
    final dir = Directory(p.join(documents.path, folder));
    if (!dir.existsSync()) continue;
    candidates.addAll(dir.listSync().whereType<File>().where((f) => f.lastModifiedSync().isBefore(limit)));
  }
  if (candidates.isEmpty) return 0;

  final references = await db.textsWithImages();
  var deleted = 0;
  for (final file in candidates) {
    final name = p.basename(file.path);
    if (references.any((text) => text.contains(name))) continue;
    await file.delete();
    deleted++;
  }
  return deleted;
}
