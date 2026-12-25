import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/database/app_database.dart';
import '../../../core/database/database_provider.dart';

// Active folder filter
final noteFolderFilterProvider = StateProvider<String?>((ref) => null);

// Search query
final noteSearchProvider = StateProvider<String>((ref) => '');

final notesProvider = StreamProvider<List<Note>>((ref) => ref.watch(databaseProvider).watchAllNotes());

/// The visible notes: the chosen folder, or all notes that match the search.
final filteredNotesProvider = Provider<AsyncValue<List<Note>>>((ref) {
  final folder = ref.watch(noteFolderFilterProvider);
  final search = ref.watch(noteSearchProvider).toLowerCase().trim();
  return ref.watch(notesProvider).whenData((notes) {
    if (search.isNotEmpty) {
      return notes.where((n) => '${n.title}\n${n.content}'.toLowerCase().contains(search)).toList();
    }
    // The last note of the chosen folder may just have left it.
    if (folder == null || !notes.any((n) => n.folder == folder)) return notes;
    return notes.where((n) => n.folder == folder).toList();
  });
});

// Folders list
final noteFoldersProvider = StreamProvider<List<String>>((ref) {
  final db = ref.watch(databaseProvider);
  return db.watchNoteFolders();
});

// Note versions list (revision history by noteId)
final noteVersionsProvider = StreamProvider.family<List<NoteVersion>, int>((ref, noteId) {
  final db = ref.watch(databaseProvider);
  return db.watchNoteVersions(noteId);
});

