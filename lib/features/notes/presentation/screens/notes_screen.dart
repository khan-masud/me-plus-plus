import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_staggered_grid_view/flutter_staggered_grid_view.dart';
import 'package:intl/intl.dart';

import '../../../../core/database/app_database.dart';
import '../../../../core/database/database_provider.dart';
import '../../../../core/l10n/tr.dart';
import '../../../../core/providers/activity_log_provider.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/delete_with_undo.dart';
import '../../../../core/widgets/me_widgets.dart';
import '../../data/note_colors.dart';
import '../../data/notes_provider.dart';
import 'note_editor_screen.dart';
import 'note_preview_screen.dart';

/// True shows tiles, false a list.
final noteViewModeProvider = StateProvider<bool>((ref) => false);

class NotesScreen extends ConsumerStatefulWidget {
  const NotesScreen({super.key});

  @override
  ConsumerState<NotesScreen> createState() => _NotesScreenState();
}

class _NotesScreenState extends ConsumerState<NotesScreen> {
  late final _search = TextEditingController(text: ref.read(noteSearchProvider));

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _open(Widget page) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));

  void _togglePin(Note note) {
    ref.read(databaseProvider).toggleNotePin(note.id, !note.isPinned);
    ref.read(activityLogProvider.notifier).log(type: 'update', entityType: 'note', entityTitle: note.title);
  }

  void _delete(Note note) => deleteWithUndo(
        context,
        ref,
        type: 'note',
        id: note.id,
        title: note.title,
        message: tr('Note deleted'),
        delete: (db) => db.deleteNote(note.id),
      );

  @override
  Widget build(BuildContext context) {
    final me = context.me;
    final notes = ref.watch(filteredNotesProvider);
    final folders = ref.watch(noteFoldersProvider).valueOrNull ?? const <String>[];
    final folder = ref.watch(noteFolderFilterProvider);
    final search = ref.watch(noteSearchProvider);
    final grid = ref.watch(noteViewModeProvider);
    void add() => _open(NoteEditorScreen(folder: folder));

    Widget list(List<Note> notes) {
      final pinned = [for (final n in notes) if (n.isPinned) n];
      final others = [for (final n in notes) if (!n.isPinned) n];
      Widget part(List<Note> notes) => grid
          ? SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: pagePadding),
              sliver: SliverMasonryGrid.count(
                crossAxisCount: 2,
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childCount: notes.length,
                itemBuilder: (context, i) => _NoteTile(
                  note: notes[i],
                  onTap: () => _open(NotePreviewScreen(note: notes[i])),
                  menu: _menu(notes[i]),
                ),
              ),
            )
          : SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: pagePadding),
              sliver: SliverList.builder(
                itemCount: notes.length,
                itemBuilder: (context, i) => SwipeToDelete(
                  id: notes[i].id,
                  onDelete: () => _delete(notes[i]),
                  child: _NoteRow(
                    note: notes[i],
                    onTap: () => _open(NotePreviewScreen(note: notes[i])),
                    menu: _menu(notes[i]),
                  ),
                ),
              ),
            );
      Widget head(String title) => SliverPadding(
            padding: const EdgeInsets.fromLTRB(pagePadding, 8, pagePadding, 0),
            sliver: SliverToBoxAdapter(child: SectionHead(title)),
          );
      return CustomScrollView(
        slivers: [
          if (pinned.isNotEmpty) ...[head(tr('Pinned')), part(pinned)],
          if (pinned.isNotEmpty && others.isNotEmpty) head(tr('Others')),
          if (pinned.isEmpty) const SliverToBoxAdapter(child: SizedBox(height: 4)),
          part(others),
          const SliverToBoxAdapter(child: SizedBox(height: 100)),
        ],
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(tr('Notes')),
        actions: [
          IconButton(
            icon: Icon(grid ? Icons.view_list_rounded : Icons.grid_view_rounded),
            tooltip: grid ? tr('List view') : tr('Grid view'),
            onPressed: () => ref.read(noteViewModeProvider.notifier).state = !grid,
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(pagePadding, 4, pagePadding, 8),
            child: TextField(
              controller: _search,
              onChanged: (v) => ref.read(noteSearchProvider.notifier).state = v,
              decoration: InputDecoration(
                hintText: tr('Search your notes'),
                prefixIcon: Icon(Icons.search_rounded, color: me.mute),
                suffixIcon: search.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.close_rounded),
                        tooltip: tr('Clear search'),
                        onPressed: () {
                          _search.clear();
                          ref.read(noteSearchProvider.notifier).state = '';
                          FocusScope.of(context).unfocus();
                        },
                      ),
              ),
            ),
          ),
          if (folders.isNotEmpty)
            ChipStrip(
              chips: [
                (
                  label: tr('All'),
                  selected: !folders.contains(folder),
                  onTap: () => ref.read(noteFolderFilterProvider.notifier).state = null,
                ),
                for (final f in folders)
                  (
                    label: f,
                    selected: folder == f,
                    onTap: () => ref.read(noteFolderFilterProvider.notifier).state = f,
                  ),
              ],
            ),
          Expanded(
            child: notes.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (_, __) => EmptyNote(title: tr('Could not load notes')),
              data: (notes) => notes.isNotEmpty
                  ? list(notes)
                  : search.trim().isNotEmpty
                      ? EmptyNote(title: tr('No notes match'))
                      : EmptyNote(
                          title: tr('No notes yet'),
                          text: tr('Lists, ideas, things to remember: write them here.'),
                          action: tr('New note'),
                          onAction: add,
                        ),
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        heroTag: 'notes_fab',
        tooltip: tr('New note'),
        onPressed: add,
        child: const Icon(Icons.add_rounded),
      ),
    );
  }

  Widget _menu(Note note) => PopupMenuButton<VoidCallback>(
        icon: Icon(Icons.more_horiz_rounded, color: noteColor(context, note.colorIndex) == null ? context.me.mute : null),
        tooltip: tr('More for {0}', [_title(note)]),
        onSelected: (pick) => pick(),
        itemBuilder: (_) => [
          PopupMenuItem(value: () => _togglePin(note), child: Text(note.isPinned ? tr('Unpin') : tr('Pin'))),
          PopupMenuItem(value: () => _open(NoteEditorScreen(note: note)), child: Text(tr('Edit'))),
          PopupMenuItem(
            value: () => _delete(note),
            child: Text(tr('Delete'), style: TextStyle(color: context.me.bad)),
          ),
        ],
      );
}

String _title(Note note) => note.title.trim().isEmpty ? tr('Untitled note') : note.title.trim();

/// The text without its formatting.
String _plain(String text) => text
    .replaceAll(RegExp(r'\[/?(?:color|bg)(?:=#[0-9A-Fa-f]{6})?\]'), '')
    .replaceAll(RegExp(r'^\s*(?:#{1,6}\s+|[-*]\s+(?:\[[ x]\]\s+)?|\d+\.\s+|>\s?|:::.*$)', multiLine: true), '')
    .replaceAll(RegExp(r'\*\*|~~|`'), '')
    .replaceAll(RegExp(r'\n\s*\n'), '\n')
    .trim();

class _NoteRow extends StatelessWidget {
  const _NoteRow({required this.note, required this.onTap, required this.menu});

  final Note note;
  final VoidCallback onTap;
  final Widget menu;

  @override
  Widget build(BuildContext context) {
    final me = context.me;
    final color = noteColor(context, note.colorIndex);
    final text = _plain(note.content).replaceAll('\n', ' ');
    final now = DateTime.now();
    final day = (note.updatedAt.year == now.year ? DateFormat.MMMd() : DateFormat.yMMMd()).format(note.updatedAt);
    return LineRow(
      onTap: onTap,
      child: IntrinsicHeight(
        child: Row(
          children: [
            if (color != null)
              Container(
                width: 5,
                margin: const EdgeInsets.fromLTRB(0, 4, 12, 4),
                decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3)),
              ),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _title(note),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.bodyLarge.copyWith(fontWeight: FontWeight.w600, color: me.ink),
                  ),
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(text: day, style: TextStyle(color: me.ink)),
                        if (text.isNotEmpty) TextSpan(text: '  $text'),
                      ],
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.bodyMedium.copyWith(fontSize: 14, color: me.mute),
                  ),
                ],
              ),
            ),
            menu,
          ],
        ),
      ),
    );
  }
}

class _NoteTile extends StatelessWidget {
  const _NoteTile({required this.note, required this.onTap, required this.menu});

  final Note note;
  final VoidCallback onTap;
  final Widget menu;

  @override
  Widget build(BuildContext context) {
    final me = context.me;
    final color = noteColor(context, note.colorIndex);
    final text = _plain(note.content);
    return Tile(
      color: color,
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(14, 6, 2, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 9),
                  child: Text(
                    _title(note),
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.labelLarge.copyWith(color: me.ink),
                  ),
                ),
              ),
              menu,
            ],
          ),
          if (text.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 2, right: 12),
              child: Text(
                text,
                maxLines: 6,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.bodyMedium.copyWith(
                  fontSize: 14,
                  color: color == null ? me.mute : me.ink.withValues(alpha: .75),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
