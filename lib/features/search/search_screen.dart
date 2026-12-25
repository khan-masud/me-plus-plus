import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/theme/app_typography.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/form_sheet.dart';
import '../../core/widgets/main_shell.dart';
import '../diary/presentation/screens/diary_preview_screen.dart';
import '../money/presentation/widgets/add_transaction_sheet.dart';
import '../notes/presentation/screens/note_editor_screen.dart';
import '../todo/presentation/screens/todo_screen.dart' show AddEditTodoSheet;
import 'search_provider.dart';
import '../../core/l10n/tr.dart';

class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key});

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  final _controller = TextEditingController();
  SearchResults _last = const SearchResults();

  String get _query => _controller.text.trim();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _open(Widget screen) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));

  static String _snippet(String text) => text.replaceAll(RegExp(r'[#*_>`\n\r]+'), ' ').trim();

  List<Widget> _section(String title, IconData icon, List<({String title, String? detail, VoidCallback onTap})> rows) {
    if (rows.isEmpty) return const [];
    final scheme = Theme.of(context).colorScheme;
    return [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
        child: Semantics(
          header: true,
          child: Text(title, style: AppTypography.labelLarge.copyWith(color: scheme.primary)),
        ),
      ),
      for (final row in rows)
        ListTile(
          leading: Icon(icon, color: scheme.onSurfaceVariant),
          title: Text(row.title, maxLines: 1, overflow: TextOverflow.ellipsis),
          subtitle: row.detail == null || row.detail!.isEmpty
              ? null
              : Text(row.detail!, maxLines: 1, overflow: TextOverflow.ellipsis),
          onTap: row.onTap,
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final query = _query;
    final results = query.isEmpty ? null : ref.watch(searchResultsProvider(query));
    final found = results?.valueOrNull;
    if (found != null) _last = found;
    if (query.isEmpty) _last = const SearchResults();
    final r = _last;
    final day = DateFormat.yMMMd();

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: TextField(
          controller: _controller,
          autofocus: true,
          textInputAction: TextInputAction.search,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            hintText: tr('Search everything'),
            filled: false,
            border: InputBorder.none,
            contentPadding: EdgeInsets.symmetric(vertical: 12),
          ),
        ),
        actions: [
          if (query.isNotEmpty)
            IconButton(
              tooltip: tr('Clear'),
              icon: const Icon(Icons.close_rounded),
              onPressed: () => setState(_controller.clear),
            ),
        ],
      ),
      body: r.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Text(
                  query.isEmpty
                      ? tr('Tasks, notes, money, links, diary and more. Locked diary entries are not searched.')
                      : found == null
                          ? ''
                          : tr('Nothing found'),
                  textAlign: TextAlign.center,
                  style: AppTypography.bodyMedium.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
                ),
              ),
            )
          : ListView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.only(bottom: 24),
              children: [
                ..._section(tr('Tasks'), Icons.check_circle_outline_rounded, [
                  for (final t in r.todos)
                    (
                      title: t.title,
                      detail: t.isCompleted ? tr('Done') : (t.dueDate == null ? t.description : day.format(t.dueDate!)),
                      onTap: () => showFormSheet<void>(context, AddEditTodoSheet(todo: t)),
                    ),
                ]),
                ..._section(tr('Notes'), Icons.note_alt_outlined, [
                  for (final n in r.notes)
                    (title: n.title, detail: _snippet(n.content), onTap: () => _open(NoteEditorScreen(note: n))),
                ]),
                ..._section(tr('Money'), Icons.receipt_long_outlined, [
                  for (final t in r.transactions)
                    (
                      title: t.title,
                      detail: '${formatMoney(t.type == 'income' ? t.amount : -t.amount, plus: true)} · ${day.format(t.date)}',
                      onTap: () => showFormSheet<void>(context, AddTransactionSheet(transaction: t)),
                    ),
                ]),
                ..._section(tr('Diary'), Icons.menu_book_outlined, [
                  for (final d in r.diary)
                    (
                      title: (d.title ?? '').trim().isEmpty ? day.format(d.date) : d.title!,
                      detail: _snippet(d.content),
                      onTap: () => _open(DiaryPreviewScreen(entry: d)),
                    ),
                ]),
                ..._section(tr('Links'), Icons.link_rounded, [
                  for (final l in r.links)
                    (
                      title: l.title,
                      detail: l.url,
                      onTap: () async {
                        final uri = Uri.tryParse(l.url);
                        if (uri != null) await launchUrl(uri, mode: LaunchMode.externalApplication);
                      },
                    ),
                ]),
                ..._section(tr('Debts'), Icons.handshake_outlined, [
                  for (final d in r.debts)
                    (
                      title: d.personName,
                      detail: '${d.type == 'given' ? tr('Lent') : tr('Borrowed')} ${formatMoney(d.amount)}',
                      onTap: () => Navigator.of(context).pushNamed('/debts'),
                    ),
                ]),
                ..._section(tr('Routines'), Icons.loop_rounded, [
                  for (final x in r.routines)
                    (
                      title: x.title,
                      detail: x.description,
                      onTap: () {
                        ref.read(shellTabProvider.notifier).state = 2;
                        Navigator.of(context).popUntil((route) => route.isFirst);
                      },
                    ),
                ]),
                ..._section(tr('Habits'), Icons.trending_up_rounded, [
                  for (final h in r.habits)
                    (title: h.title, detail: null, onTap: () => Navigator.of(context).pushNamed('/habits')),
                ]),
                ..._section(tr('Birthdays'), Icons.cake_outlined, [
                  for (final b in r.birthdays)
                    (
                      title: b.personName,
                      detail: DateFormat.MMMMd().format(b.dateOfBirth),
                      onTap: () => Navigator.of(context).pushNamed('/birthdays'),
                    ),
                ]),
              ],
            ),
    );
  }
}
