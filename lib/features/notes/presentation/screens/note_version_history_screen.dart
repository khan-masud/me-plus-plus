import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../core/database/app_database.dart';
import '../../../../core/database/database_provider.dart';
import '../../../../core/l10n/tr.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/form_sheet.dart';
import '../../../../core/widgets/me_widgets.dart';
import '../../data/notes_provider.dart';

String _when(DateTime time) => DateFormat.yMMMd().add_jm().format(time);
String _title(String title) => title.trim().isEmpty ? tr('Untitled note') : title.trim();

/// Earlier versions of a note. A tap opens one, to read it or bring it back.
class NoteVersionHistoryScreen extends ConsumerWidget {
  const NoteVersionHistoryScreen({super.key, required this.note});

  final Note note;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = context.me;
    final small = AppTypography.bodyMedium.copyWith(fontSize: 14, color: me.mute);

    Future<void> open(NoteVersion version) async {
      final restored = await showFormSheet<bool>(context, _VersionSheet(note: note, version: version));
      if (restored == true && context.mounted) Navigator.pop(context);
    }

    return Scaffold(
      appBar: AppBar(title: Text(tr('Version history'))),
      body: ref.watch(noteVersionsProvider(note.id)).when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (_, __) => EmptyNote(title: tr('Could not load the history')),
            data: (versions) => versions.isEmpty
                ? EmptyNote(
                    title: tr('No earlier versions yet'),
                    text: tr('When you change this note, the version before is kept here. The last 10 stay.'),
                  )
                : ListView(
                    padding: const EdgeInsets.fromLTRB(pagePadding, 0, pagePadding, 40),
                    children: [
                      Tile(
                        color: me.soft,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(tr('Now'), style: small.copyWith(color: me.onSoft)),
                            Text(_title(note.title), style: AppTypography.labelLarge.copyWith(color: me.onSoft)),
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                      for (final version in versions)
                        LineRow(
                          onTap: () => open(version),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      _when(version.createdAt),
                                      style: AppTypography.labelLarge.copyWith(color: me.ink),
                                    ),
                                    Text(
                                      version.content.trim().isEmpty ? _title(version.title) : version.content.trim(),
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: small,
                                    ),
                                  ],
                                ),
                              ),
                              Icon(Icons.chevron_right_rounded, color: me.mute),
                            ],
                          ),
                        ),
                    ],
                  ),
          ),
    );
  }
}

class _VersionSheet extends ConsumerWidget {
  const _VersionSheet({required this.note, required this.version});

  final Note note;
  final NoteVersion version;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = context.me;
    final messenger = ScaffoldMessenger.of(context);

    Future<void> restore() async {
      final navigator = Navigator.of(context);
      final ok = await ref.read(databaseProvider).restoreNoteVersion(note.id, version.id);
      messenger.showSnackBar(
        SnackBar(content: Text(ok ? tr('This version is back. The one before is in the history.') : tr('Failed to restore version'))),
      );
      navigator.pop(ok);
    }

    Future<void> remove() async {
      final navigator = Navigator.of(context);
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(tr('Delete Version?')),
          content: Text(tr('It cannot be brought back.')),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Cancel'))),
            TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(tr('Delete'), style: TextStyle(color: me.bad)),
            ),
          ],
        ),
      );
      if (ok != true) return;
      await ref.read(databaseProvider).deleteNoteVersion(version.id);
      navigator.pop();
    }

    return FormSheet(
      title: _title(version.title),
      subtitle: _when(version.createdAt),
      actions: [
        IconButton(
          icon: const Icon(Icons.delete_outline_rounded),
          tooltip: tr('Delete this version'),
          onPressed: remove,
        ),
      ],
      children: [
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
          onPressed: restore,
          child: Text(tr('Bring this version back')),
        ),
        const SizedBox(height: 16),
        SelectableText(
          version.content.isEmpty ? tr('Empty note') : version.content,
          style: AppTypography.noteContent.copyWith(color: me.ink),
        ),
      ],
    );
  }
}
