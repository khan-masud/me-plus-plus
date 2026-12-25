import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../core/database/app_database.dart';
import '../../../../core/database/database_provider.dart';
import '../../../../core/l10n/tr.dart';
import '../../../../core/providers/today_provider.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/utils/recurrence.dart';
import '../../../../core/widgets/form_sheet.dart';
import '../../../../core/widgets/me_widgets.dart';
import '../../data/diary_lock.dart';
import '../../data/diary_provider.dart';
import '../../data/mood.dart';
import '../mood_slider.dart';
import 'diary_editor_screen.dart';
import 'diary_preview_screen.dart';

class DiaryScreen extends ConsumerStatefulWidget {
  const DiaryScreen({super.key});

  @override
  ConsumerState<DiaryScreen> createState() => _DiaryScreenState();
}

class _DiaryScreenState extends ConsumerState<DiaryScreen> {
  bool _isSearching = false;
  final _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _toggleSearch() {
    setState(() => _isSearching = !_isSearching);
    if (!_isSearching) {
      _searchCtrl.clear();
      ref.read(diarySearchProvider.notifier).state = '';
    }
  }

  void _write() => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => const DiaryEditorScreen()));

  Future<void> _read(DiaryEntry entry) async {
    if (!await confirmDiaryAccess(context, ref, entry) || !mounted) return;
    Navigator.push(context, MaterialPageRoute<void>(builder: (_) => DiaryPreviewScreen(entry: entry)));
  }

  @override
  Widget build(BuildContext context) {
    final me = context.me;
    final entries = ref.watch(diaryEntriesProvider);
    final streak = ref.watch(diaryStreakProvider).valueOrNull ?? 0;
    final memories = ref.watch(diaryOnThisDayProvider).valueOrNull ?? const <DiaryEntry>[];
    final tags = ref.watch(diaryAllTagsProvider);
    final tag = ref.watch(diaryTagFilterProvider);
    final saved = ref.watch(diaryFavoriteOnlyProvider);
    final unlocked = ref.watch(diaryUnlockedProvider);
    final filtered = _isSearching || tag != null || saved;
    final empty = !filtered && (entries.valueOrNull?.isEmpty ?? false);

    // Months, and the entries under each of them.
    final rows = <Object>[];
    for (final entry in entries.valueOrNull ?? const <DiaryEntry>[]) {
      final month = DateTime(entry.date.year, entry.date.month);
      final last = rows.lastOrNull;
      if (last is! DiaryEntry || DateTime(last.date.year, last.date.month) != month) rows.add(month);
      rows.add(entry);
    }

    return Scaffold(
      appBar: AppBar(
        title: _isSearching
            ? TextField(
                controller: _searchCtrl,
                autofocus: true,
                decoration: InputDecoration(hintText: tr('Search your diary')),
                onChanged: (v) => ref.read(diarySearchProvider.notifier).state = v,
              )
            : Text(tr('Diary')),
        actions: [
          IconButton(
            icon: Icon(_isSearching ? Icons.close_rounded : Icons.search_rounded),
            tooltip: _isSearching ? tr('Close Search') : tr('Search Diary'),
            onPressed: _toggleSearch,
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: empty
          ? EmptyNote(
              title: tr('Your diary is empty'),
              text: tr('One line about today is enough to start.'),
              action: tr('Write'),
              onAction: _write,
            )
          : CustomScrollView(
              slivers: [
                if (!_isSearching)
                  SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(pagePadding, 4, pagePadding, 16),
                          child: _MoodStrip(
                            streak: streak,
                            onTap: () => showFormSheet<void>(context, const _InsightsSheet()),
                          ),
                        ),
                        if (memories.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(pagePadding, 0, pagePadding, 16),
                            child: _Memory(
                              entry: memories.first,
                              hidden: memories.first.isLocked && !unlocked,
                              onTap: () => _read(memories.first),
                            ),
                          ),
                        ChipStrip(
                          chips: [
                            (
                              label: tr('All'),
                              selected: tag == null && !saved,
                              onTap: () {
                                ref.read(diaryTagFilterProvider.notifier).state = null;
                                ref.read(diaryFavoriteOnlyProvider.notifier).state = false;
                              },
                            ),
                            (
                              label: tr('Bookmarks'),
                              selected: saved,
                              onTap: () => ref.read(diaryFavoriteOnlyProvider.notifier).state = !saved,
                            ),
                            for (final t in tags)
                              (
                                label: '#$t',
                                selected: tag == t,
                                onTap: () => ref.read(diaryTagFilterProvider.notifier).state = tag == t ? null : t,
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                if (entries.hasError)
                  SliverFillRemaining(hasScrollBody: false, child: EmptyNote(title: tr('Could not load journal entries')))
                else if (!entries.hasValue)
                  const SliverFillRemaining(hasScrollBody: false, child: Center(child: CircularProgressIndicator()))
                else if (rows.isEmpty)
                  SliverFillRemaining(hasScrollBody: false, child: EmptyNote(title: tr('No matching diary entries')))
                else
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(pagePadding, 8, pagePadding, 100),
                    sliver: SliverList.builder(
                      itemCount: rows.length,
                      itemBuilder: (context, i) => switch (rows[i]) {
                        final DiaryEntry entry => _EntryRow(
                            entry: entry,
                            hidden: entry.isLocked && !unlocked,
                            onTap: () => _read(entry),
                            onSave: () => ref.read(databaseProvider).toggleDiaryFavorite(entry.id, !entry.isFavorite),
                          ),
                        final DateTime month => Padding(
                            padding: const EdgeInsets.only(top: 10),
                            child: SectionHead(DateFormat.yMMMM().format(month)),
                          ),
                        _ => const SizedBox.shrink(),
                      },
                    ),
                  ),
              ],
            ),
      floatingActionButton: FloatingActionButton(
        heroTag: 'diary_fab',
        tooltip: tr('Write Diary'),
        onPressed: _write,
        backgroundColor: me.accent,
        child: const Icon(Icons.edit_rounded),
      ),
    );
  }
}

/// Two weeks of days. The better the day, the higher the bar.
class _MoodStrip extends ConsumerWidget {
  const _MoodStrip({required this.streak, required this.onTap});

  final int streak;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = context.me;
    final today = ref.watch(todayProvider);
    final unlocked = ref.watch(diaryUnlockedProvider);
    final byDay = <DateTime, DiaryEntry>{};
    for (final e in ref.watch(allDiaryEntriesProvider).valueOrNull ?? const <DiaryEntry>[]) {
      final day = startOfDay(e.date);
      if (byDay[day]?.mood == null) byDay[day] = e;
    }
    Widget bar(DateTime day) {
      final entry = byDay[day];
      final mood = entry == null || (entry.isLocked && !unlocked) ? null : entry.mood;
      return Container(
        height: mood == null ? 8 : 8 + mood * 10,
        decoration: BoxDecoration(
          color: entry == null ? me.dot : (mood == null ? me.bar : me.accent),
          borderRadius: BorderRadius.circular(4),
        ),
      );
    }

    return Semantics(
      button: true,
      child: Tile(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(tr('Last two weeks'), style: AppTypography.labelLarge.copyWith(color: me.ink)),
                ),
                if (streak > 1)
                  Text(
                    tr('{0} days in a row', [streak]),
                    style: AppTypography.bodyMedium.copyWith(fontSize: 14, color: me.mute),
                  ),
                Icon(Icons.chevron_right_rounded, color: me.mute),
              ],
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 58,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (var i = 13; i >= 0; i--)
                    Expanded(
                      child: Padding(
                        padding: EdgeInsets.only(right: i == 0 ? 0 : 5),
                        child: bar(addDays(today, -i)),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Memory extends StatelessWidget {
  const _Memory({required this.entry, required this.hidden, required this.onTap});

  final DiaryEntry entry;
  final bool hidden;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final me = context.me;
    final years = DateTime.now().year - entry.date.year;
    return Tile(
      color: me.soft,
      onTap: onTap,
      child: SizedBox(
        width: double.infinity,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              years == 1 ? tr('A year ago today') : tr('{0} years ago today', [years]),
              style: AppTypography.bodyMedium.copyWith(fontSize: 14, color: me.onSoft),
            ),
            Text(
              hidden ? entry.publicTitle : entry.title ?? entry.content,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.labelLarge.copyWith(color: me.onSoft),
            ),
          ],
        ),
      ),
    );
  }
}

class _EntryRow extends StatelessWidget {
  const _EntryRow({required this.entry, required this.hidden, required this.onTap, required this.onSave});

  final DiaryEntry entry;

  /// Shows only that a locked entry exists.
  final bool hidden;
  final VoidCallback onTap;
  final VoidCallback onSave;

  static String _plain(String text) => text
      .replaceAll(RegExp(r'#{1,6}\s'), '')
      .replaceAll(RegExp(r'\*\*|\*|__|_|`|>|- \[ \]|-\s'), '')
      .replaceAll('\n', ' ')
      .trim();

  @override
  Widget build(BuildContext context) {
    final me = context.me;
    final small = AppTypography.bodyMedium.copyWith(fontSize: 14, color: me.mute);
    final title = entry.title?.trim() ?? '';
    final text = _plain(entry.content);
    final mood = hidden ? null : Mood.of(entry.mood);
    final about = [
      if (!hidden && (entry.location ?? '').isNotEmpty) entry.location!,
      if (!hidden)
        for (final t in (entry.tags ?? '').split(','))
          if (t.trim().isNotEmpty) '#${t.trim().replaceAll('#', '')}',
    ].join('  ');

    return LineRow(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 46,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.topLeft,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${entry.date.day}', style: AppTypography.headingLarge.copyWith(color: me.ink, height: 1.1)),
                    Text(DateFormat.E().format(entry.date), style: small),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (hidden || title.isNotEmpty || text.isEmpty)
                    Text(
                      hidden ? entry.publicTitle : (title.isEmpty ? (mood?.label ?? tr('Diary entry')) : title),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.bodyLarge.copyWith(fontWeight: FontWeight.w600, color: me.ink),
                    ),
                  if (hidden)
                    Text(tr('Enter your PIN to read it'), style: small)
                  else if (text.isNotEmpty)
                    Text(
                      text,
                      maxLines: title.isEmpty ? 3 : 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.bodyMedium.copyWith(color: title.isEmpty ? me.ink : me.mute),
                    ),
                  if (about.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(about, maxLines: 1, overflow: TextOverflow.ellipsis, style: small),
                    ),
                ],
              ),
            ),
            if (mood != null) Padding(padding: const EdgeInsets.fromLTRB(8, 6, 0, 0), child: MoodFace(mood)),
            if (hidden)
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 8, 0, 0),
                child: Icon(Icons.lock_outline_rounded, size: 20, color: me.mute),
              ),
            Transform.translate(
              offset: const Offset(8, 0),
              child: IconButton(
                tooltip: entry.isFavorite ? tr('Remove bookmark') : tr('Bookmark'),
                icon: Icon(
                  entry.isFavorite ? Icons.bookmark_rounded : Icons.bookmark_border_rounded,
                  size: 22,
                  color: entry.isFavorite ? me.accent : me.dot,
                ),
                constraints: const BoxConstraints.tightFor(width: 40, height: 40),
                padding: EdgeInsets.zero,
                onPressed: onSave,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _InsightsSheet extends ConsumerWidget {
  const _InsightsSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = context.me;
    final stats = ref.watch(diaryStatsProvider).valueOrNull;
    final moods = stats?['moods'] as Map<int, int>? ?? const {};
    final most = moods.values.fold(0, (a, b) => a > b ? a : b);
    Widget number(Object? value, String label) => Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text('${value ?? 0}', style: AppTypography.headingLarge.copyWith(color: me.ink)),
              ),
              Text(label, style: AppTypography.bodyMedium.copyWith(fontSize: 14, color: me.mute)),
            ],
          ),
        );
    return FormSheet(
      title: tr('Your diary so far'),
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            number(stats?['totalEntries'], tr('entries')),
            number(stats?['totalWords'], tr('words')),
            number(stats?['streak'], tr('days in a row')),
          ],
        ),
        if (moods.isNotEmpty) ...[
          SheetLabel(tr('Mood, last 30 days')),
          for (final m in Mood.values.reversed)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: MergeSemantics(
                child: Row(
                  children: [
                    MoodFace(m, size: 30),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: FractionallySizedBox(
                          widthFactor: ((moods[m.value] ?? 0) / most).clamp(.02, 1.0),
                          child: Container(
                            height: 14,
                            decoration: BoxDecoration(
                              color: (moods[m.value] ?? 0) == 0 ? me.dot : me.accent,
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text('${moods[m.value] ?? 0}', style: AppTypography.labelLarge.copyWith(color: me.ink)),
                  ],
                ),
              ),
            ),
        ],
      ],
    );
  }
}
