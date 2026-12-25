import '../../data/mood.dart';
import '../mood_slider.dart';
import '../../../../core/widgets/me_widgets.dart';
import '../../../../core/widgets/reading_style.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/database/app_database.dart';
import '../../../../core/database/database_provider.dart';
import '../../../../core/widgets/delete_with_undo.dart';
import 'diary_editor_screen.dart';
import '../../../../core/l10n/tr.dart';

class DiaryPreviewScreen extends ConsumerStatefulWidget {
  final DiaryEntry entry;

  const DiaryPreviewScreen({super.key, required this.entry});

  @override
  ConsumerState<DiaryPreviewScreen> createState() => _DiaryPreviewScreenState();
}

class _DiaryPreviewScreenState extends ConsumerState<DiaryPreviewScreen> {
  late DiaryEntry _entry;

  @override
  void initState() {
    super.initState();
    _entry = widget.entry;
  }

  Future<void> _edit() async {
    await Navigator.push(context, MaterialPageRoute<void>(builder: (_) => DiaryEditorScreen(entry: _entry)));
    final db = ref.read(databaseProvider);
    final updated = await (db.select(db.diaryEntries)..where((d) => d.id.equals(_entry.id))).getSingleOrNull();
    if (updated != null && mounted) setState(() => _entry = updated);
  }

  Future<void> _toggleBookmark() async {
    final next = !_entry.isFavorite;
    await ref.read(databaseProvider).toggleDiaryFavorite(_entry.id, next);
    if (mounted) setState(() => _entry = _entry.copyWith(isFavorite: next));
  }

  @override
  Widget build(BuildContext context) {
    final me = context.me;
    final mood = Mood.of(_entry.mood);
    final title = _entry.title?.trim() ?? '';
    final about = [
      if ((_entry.location ?? '').isNotEmpty) _entry.location!,
      for (final t in (_entry.tags ?? '').split(','))
        if (t.trim().isNotEmpty) '#${t.trim().replaceAll('#', '')}',
      if (_entry.wordCount > 0) tr('{0} words', [_entry.wordCount]),
    ].join('  ');

    return Scaffold(
      appBar: AppBar(
        actions: [
          IconButton(
            icon: Icon(
              _entry.isFavorite ? Icons.bookmark_rounded : Icons.bookmark_border_rounded,
              color: _entry.isFavorite ? me.accent : me.ink,
            ),
            tooltip: _entry.isFavorite ? tr('Remove bookmark') : tr('Bookmark'),
            onPressed: _toggleBookmark,
          ),
          IconButton(
            icon: const Icon(Icons.edit_outlined),
            tooltip: tr('Edit Diary Entry'),
            onPressed: _edit,
          ),
          PopupMenuButton<VoidCallback>(
            tooltip: tr('More options'),
            onSelected: (pick) => pick(),
            itemBuilder: (_) => [
              PopupMenuItem(
                value: () => Share.share(
                  '${title.isEmpty ? '' : '$title\n\n'}${_entry.content}',
                  subject: title.isEmpty ? tr('Diary Entry') : title,
                ),
                child: Text(tr('Share')),
              ),
              PopupMenuItem(
                value: () {
                  Clipboard.setData(ClipboardData(text: _entry.content));
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('Text copied'))));
                },
                child: Text(tr('Copy Text')),
              ),
              PopupMenuItem(
                value: () => _confirmDelete(context, ref),
                child: Text(tr('Delete'), style: TextStyle(color: me.bad)),
              ),
            ],
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(pagePadding, 4, pagePadding, 40),
        child: SizedBox(
          width: double.infinity,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  if (mood != null) ...[MoodFace(mood, size: 44), const SizedBox(width: 12)],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          DateFormat.yMMMMEEEEd().format(_entry.date),
                          style: AppTypography.labelLarge.copyWith(color: me.ink),
                        ),
                        if (about.isNotEmpty)
                          Text(about, style: AppTypography.bodyMedium.copyWith(fontSize: 14, color: me.mute)),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              if (title.isNotEmpty) ...[
                Text(title, style: AppTypography.displayMedium.copyWith(fontSize: 26, color: me.ink)),
                const SizedBox(height: 10),
              ],
              MarkdownBody(data: _entry.content, selectable: true, styleSheet: readingStyle(context)),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _confirmDelete(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('Delete diary entry?')),
        content: Text(tr('It stays in Trash for 30 days.')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Cancel'))),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: context.me.bad),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(tr('Delete')),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    deleteWithUndo(
      context,
      ref,
      type: 'diary',
      id: _entry.id,
      message: tr('Diary entry deleted'),
      delete: (db) => db.deleteDiaryEntry(_entry.id),
    );
    Navigator.pop(context);
  }
}
