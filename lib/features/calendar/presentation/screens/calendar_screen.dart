import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/utils/money.dart';
import '../../../../core/utils/phone.dart';
import '../../../../core/widgets/task_checkbox.dart';
import '../../../../core/database/database_provider.dart';
import '../../../todo/presentation/widgets/add_edit_todo_sheet.dart';
import '../../../money/presentation/widgets/add_transaction_sheet.dart';
import '../../../money/presentation/screens/debts_screen.dart' show showAddEditDebtModal;
import '../../../money/presentation/widgets/debt_share_reminder_sheet.dart';
import '../../../diary/data/diary_lock.dart';
import '../../../diary/presentation/screens/diary_editor_screen.dart';
import '../../../diary/presentation/screens/diary_preview_screen.dart';
import '../../../../core/l10n/tr.dart';
import '../../../../core/utils/recurrence.dart';
import '../../../../core/widgets/form_sheet.dart';
import '../../../../core/widgets/me_widgets.dart';

final calendarMonthProvider = FutureProvider.family<Map<DateTime, List<Map<String, dynamic>>>, DateTime>(
  (ref, month) {
    final db = ref.watch(databaseProvider);
    return db.getMonthEvents(month.year, month.month);
  },
);

final calendarDayEventsProvider = FutureProvider.family<List<Map<String, dynamic>>, DateTime>(
  (ref, day) {
    final db = ref.watch(databaseProvider);
    return db.getDayEvents(day);
  },
);

enum EventFilter { all, todo, diary, transaction, habit, routine, focus, debt, birthday }
enum DayEventLayout { grouped, timeline }

final calendarFilterProvider = StateProvider<EventFilter>((ref) => EventFilter.all);
final dayEventLayoutProvider = StateProvider<DayEventLayout>((ref) => DayEventLayout.grouped);

const _sections = ['todo', 'birthday', 'diary', 'transaction', 'debt', 'habit', 'routine', 'focus'];

String _sectionTitle(String type) => switch (type) {
      'todo' => tr('Tasks'),
      'diary' => tr('Diary'),
      'transaction' => tr('Money'),
      'habit' => tr('Habits'),
      'routine' => tr('Routines'),
      'focus' => tr('Focus'),
      'debt' => tr('Debts'),
      _ => tr('Birthdays'),
    };

class CalendarScreen extends ConsumerStatefulWidget {
  const CalendarScreen({super.key});

  @override
  ConsumerState<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends ConsumerState<CalendarScreen> {
  late DateTime _day = startOfDay(DateTime.now());
  late DateTime _month = DateTime(_day.year, _day.month);

  void _goToToday() => setState(() {
        _day = startOfDay(DateTime.now());
        _month = DateTime(_day.year, _day.month);
      });

  void _refresh() {
    ref.invalidate(calendarMonthProvider(_month));
    ref.invalidate(calendarDayEventsProvider(_day));
  }

  @override
  Widget build(BuildContext context) {
    final me = context.me;
    final marks = ref.watch(calendarMonthProvider(_month)).valueOrNull ?? const {};
    final events = ref.watch(calendarDayEventsProvider(_day));
    final filter = ref.watch(calendarFilterProvider);
    final layout = ref.watch(dayEventLayoutProvider);
    final today = startOfDay(DateTime.now());

    return Scaffold(
      appBar: AppBar(
        title: Text(tr('Calendar')),
        actions: [
          if (_day != today || _month != DateTime(today.year, today.month))
            TextButton(onPressed: _goToToday, child: Text(tr('Today'))),
          PopupMenuButton<DayEventLayout>(
            tooltip: tr('Layout Mode'),
            onSelected: (l) => ref.read(dayEventLayoutProvider.notifier).state = l,
            itemBuilder: (_) => [
              for (final (value, label) in [
                (DayEventLayout.grouped, tr('Sorted by kind')),
                (DayEventLayout.timeline, tr('Sorted by time')),
              ])
                PopupMenuItem(
                  value: value,
                  child: Row(
                    children: [
                      Expanded(child: Text(label)),
                      if (layout == value) Icon(Icons.check_rounded, size: 20, color: me.accent),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 100),
        children: [
          GestureDetector(
            onHorizontalDragEnd: (d) {
              final speed = d.primaryVelocity ?? 0;
              if (speed.abs() > 250) {
                setState(() => _month = DateTime(_month.year, _month.month + (speed < 0 ? 1 : -1)));
              }
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: pagePadding),
              child: MonthGrid(
                month: _month,
                onMonth: (m) => setState(() => _month = m),
                cellHeight: 50,
                day: (day) => _DayCell(
                  day: day,
                  events: marks[day]?.length ?? 0,
                  selected: day == _day,
                  today: day == today,
                  onTap: () => setState(() => _day = day),
                  onLongPress: () {
                    setState(() => _day = day);
                    _showQuickAdd();
                  },
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: pagePadding),
            child: SectionHead(DateFormat.MMMMEEEEd().format(_day)),
          ),
          const SizedBox(height: 4),
          ChipStrip(
            chips: [
              for (final (value, label) in [
                (EventFilter.all, tr('All')),
                (EventFilter.todo, tr('Tasks')),
                (EventFilter.diary, tr('Diary')),
                (EventFilter.transaction, tr('Money')),
                (EventFilter.habit, tr('Habits')),
                (EventFilter.routine, tr('Routines')),
                (EventFilter.focus, tr('Focus')),
                (EventFilter.debt, tr('Debts')),
                (EventFilter.birthday, tr('Birthdays')),
              ])
                (
                  label: label,
                  selected: filter == value,
                  onTap: () => ref.read(calendarFilterProvider.notifier).state = value,
                ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: pagePadding),
            child: events.when(
              skipLoadingOnRefresh: true,
              loading: () => const SizedBox(height: 160, child: Center(child: CircularProgressIndicator())),
              error: (_, __) => EmptyNote(title: tr('Could not load events')),
              data: (all) => _dayList(
                [for (final e in all) if (filter == EventFilter.all || e['type'] == filter.name) e],
                layout,
              ),
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        heroTag: 'calendar_fab',
        onPressed: _showQuickAdd,
        tooltip: tr('Quick Add Event'),
        child: const Icon(Icons.add_rounded),
      ),
    );
  }

  Widget _dayList(List<Map<String, dynamic>> events, DayEventLayout layout) {
    if (events.isEmpty) {
      return EmptyNote(title: tr('Nothing on this day'), action: tr('Add something'), onAction: _showQuickAdd);
    }
    if (layout == DayEventLayout.timeline) {
      final sorted = [...events]..sort((a, b) {
          final x = _time(a), y = _time(b);
          return x == null ? (y == null ? 0 : -1) : (y == null ? 1 : x.compareTo(y));
        });
      return Column(
        children: [
          const SizedBox(height: 4),
          for (final e in sorted) _EventRow(event: e, onRefresh: _refresh, showTime: true),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final type in _sections)
          if (events.any((e) => e['type'] == type)) ...[
            Padding(
              padding: const EdgeInsets.only(top: 14),
              child: Text(
                _sectionTitle(type),
                style: AppTypography.bodyMedium.copyWith(fontSize: 14, color: context.me.mute),
              ),
            ),
            for (final e in events)
              if (e['type'] == type) _EventRow(event: e, onRefresh: _refresh),
          ],
      ],
    );
  }

  void _showQuickAdd() {
    final day = _day;
    final kinds = <(IconData, String, Future<void> Function())>[
      (
        Icons.check_circle_outline_rounded,
        tr('Task'),
        () => showFormSheet<void>(context, AddEditTodoSheet(initialDueDate: day)),
      ),
      (
        Icons.payments_outlined,
        tr('Money in or out'),
        () => showFormSheet<void>(context, AddTransactionSheet(initialDate: day)),
      ),
      (
        Icons.edit_note_rounded,
        tr('Diary entry'),
        () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => DiaryEditorScreen(initialDate: day))),
      ),
      (
        Icons.handshake_outlined,
        tr('Lent or borrowed'),
        () async => showAddEditDebtModal(context, initialDueDate: day),
      ),
    ];
    showFormSheet<void>(
      context,
      Builder(
        builder: (sheet) => FormSheet(
          title: tr('Add for {0}', [DateFormat.MMMMd().format(day)]),
          children: [
            for (final (icon, label, open) in kinds)
              LineRow(
                last: label == kinds.last.$2,
                onTap: () async {
                  Navigator.pop(sheet);
                  await open();
                  if (mounted) _refresh();
                },
                child: Row(
                  children: [
                    Icon(icon, color: context.me.mute),
                    const SizedBox(width: 14),
                    Expanded(child: Text(label, style: AppTypography.bodyLarge.copyWith(color: context.me.ink))),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// A date with one small bar for each thing on it, three at most.
class _DayCell extends StatelessWidget {
  const _DayCell({
    required this.day,
    required this.events,
    required this.selected,
    required this.today,
    required this.onTap,
    required this.onLongPress,
  });

  final DateTime day;
  final int events;
  final bool selected;
  final bool today;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final me = context.me;
    return Semantics(
      button: true,
      selected: selected,
      label: '${DateFormat.MMMMd().format(day)}${events == 0 ? '' : ', ${tr('{0} events', [events])}'}',
      excludeSemantics: true,
      onTap: onTap,
      onLongPress: onLongPress,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        onLongPress: onLongPress,
        child: Center(
          child: Container(
            width: 42,
            height: 46,
            decoration: BoxDecoration(
              color: selected ? me.accent : null,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                MediaQuery.withClampedTextScaling(
                  maxScaleFactor: 1.2,
                  child: Text(
                    '${day.day}',
                    style: AppTypography.bodyLarge.copyWith(
                      height: 1.2,
                      fontWeight: selected || today ? FontWeight.w700 : FontWeight.w400,
                      color: selected ? me.onAccent : (today ? me.accent : me.ink),
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                SizedBox(
                  height: 4,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (var i = 0; i < events.clamp(0, 3); i++)
                        Container(
                          width: 7,
                          margin: const EdgeInsets.symmetric(horizontal: 1),
                          decoration: BoxDecoration(
                            color: selected ? me.onAccent : me.accent,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// When it happened or is due. Null for things of the whole day.
DateTime? _time(Map<String, dynamic> event) {
  final time = switch (event['type']) {
    'todo' => event['remindAt'],
    'transaction' => event['date'],
    'focus' => event['startTime'],
    _ => null,
  } as DateTime?;
  return time == null || (time.hour == 0 && time.minute == 0) ? null : time;
}

class _EventRow extends ConsumerWidget {
  const _EventRow({required this.event, required this.onRefresh, this.showTime = false});

  final Map<String, dynamic> event;
  final VoidCallback onRefresh;
  final bool showTime;

  String get _type => event['type'] as String;
  bool get _done => event['isCompleted'] == true;

  String get _title => switch (_type) {
        'debt' => event['personName'] as String? ?? '',
        'birthday' => event['personName'] as String? ?? '',
        'focus' => tr('{0} min of focus', [((event['durationSeconds'] as int? ?? 0) / 60).ceil()]),
        _ => event['title'] as String? ?? '',
      };

  String get _about => switch (_type) {
        'todo' => (event['description'] as String? ?? '').trim(),
        'diary' => tr('{0} words', [event['wordCount'] ?? 0]),
        'transaction' => event['category'] == null ? '' : tr(event['category'] as String),
        'debt' => event['isSettled'] == true ? tr('Settled') : tr('Due on this day'),
        'birthday' => tr('Birthday'),
        _ => '',
      };

  IconData get _icon => switch (_type) {
        'diary' => Icons.edit_note_rounded,
        'transaction' => event['txType'] == 'income' ? Icons.south_west_rounded : Icons.north_east_rounded,
        'habit' => Icons.check_rounded,
        'routine' => Icons.check_rounded,
        'focus' => Icons.timer_outlined,
        'debt' => Icons.handshake_outlined,
        _ => Icons.cake_outlined,
      };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = context.me;
    final time = showTime ? _time(event) : null;
    final amount = (event['amount'] as num?)?.toDouble();
    final phone = event['phone'] as String? ?? '';
    final about = [
      if (time != null) DateFormat.jm().format(time),
      if (showTime && _type != 'birthday') _sectionTitle(_type),
      if (_about.isNotEmpty) _about,
    ].join(', ');
    return LineRow(
      onTap: _type == 'todo' || _type == 'diary' || _type == 'debt' || _type == 'transaction'
          ? () => _handleEventTap(context, ref)
          : null,
      child: Row(
        children: [
          SizedBox(
            width: 44,
            child: _type == 'todo'
                ? TaskCheckbox(
                    checked: _done,
                    label: _title,
                    onTap: () async {
                      final id = event['id'] as int?;
                      if (id == null) return;
                      await ref.read(databaseProvider).completeTodoWithRecurrence(id, !_done);
                      onRefresh();
                    },
                  )
                : Icon(_icon, color: me.mute, size: 22),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.bodyLarge.copyWith(
                    color: _done ? me.mute : me.ink,
                    decoration: _done ? TextDecoration.lineThrough : null,
                  ),
                ),
                if (about.isNotEmpty)
                  Text(
                    about,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.bodyMedium.copyWith(fontSize: 14, color: me.mute),
                  ),
              ],
            ),
          ),
          if (amount != null)
            Padding(
              padding: const EdgeInsets.only(left: 10),
              child: Text(
                _type == 'transaction'
                    ? formatMoney(event['txType'] == 'income' ? amount : -amount, plus: true)
                    : formatMoney(amount),
                style: AppTypography.labelLarge.copyWith(color: me.ink),
              ),
            ),
          if (_type == 'birthday' && phone.isNotEmpty)
            IconButton(
              icon: Icon(Icons.send_rounded, size: 20, color: me.accent),
              tooltip: tr('Send Birthday Wish'),
              onPressed: () => _launchBirthdayWish(phone),
            ),
        ],
      ),
    );
  }

  void _handleEventTap(BuildContext context, WidgetRef ref) async {
    final type = event['type'] as String;
    final id = event['id'] as int?;

    if (type == 'todo' && id != null) {
      final db = ref.read(databaseProvider);
      final todo = await (db.select(db.todos)..where((t) => t.id.equals(id))).getSingleOrNull();
      if (todo != null && context.mounted) {
        showFormSheet<void>(context, AddEditTodoSheet(todo: todo)).then((_) => onRefresh());
      }
    } else if (type == 'diary' && id != null) {
      final db = ref.read(databaseProvider);
      final entry = await (db.select(db.diaryEntries)..where((d) => d.id.equals(id))).getSingleOrNull();
      if (entry != null && context.mounted && await confirmDiaryAccess(context, ref, entry) && context.mounted) {
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => DiaryPreviewScreen(entry: entry)),
        ).then((_) => onRefresh());
      }
    } else if (type == 'transaction' && id != null) {
      final db = ref.read(databaseProvider);
      final transaction = await (db.select(db.transactions)..where((t) => t.id.equals(id))).getSingleOrNull();
      if (transaction != null && context.mounted) {
        showFormSheet<void>(context, AddTransactionSheet(transaction: transaction)).then((_) => onRefresh());
      }
    } else if (type == 'debt' && id != null) {
      final db = ref.read(databaseProvider);
      final debt = await (db.select(db.debts)..where((d) => d.id.equals(id))).getSingleOrNull();
      if (debt != null && context.mounted) {
        showFormSheet<void>(context, DebtShareReminderSheet(debt: debt)).then((_) => onRefresh());
      }
    }
  }

  void _launchBirthdayWish(String? phone) async {
    if (phone == null || phone.isEmpty) return;
    final uri = Uri.parse('https://wa.me/${whatsAppNumber(phone) ?? ''}?text=${Uri.encodeComponent(tr('Happy Birthday! Wishing you a wonderful year ahead! 🎂🎉'))}');
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {}
  }
}
