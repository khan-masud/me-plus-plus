import 'package:drift/drift.dart' hide Column;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../core/database/app_database.dart';
import '../../../../core/database/database_provider.dart';
import '../../../../core/l10n/tr.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/utils/recurrence.dart';
import '../../../../core/widgets/form_sheet.dart';
import '../../../../core/widgets/me_widgets.dart';
import '../../../../core/widgets/notice.dart';
import '../../../../providers/notification_preferences_provider.dart';
import '../../data/birthday_provider.dart';

class BirthdayCalendarScreen extends ConsumerWidget {
  const BirthdayCalendarScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = startOfDay(DateTime.now());
    void add() => showFormSheet<void>(context, const _BirthdaySheet());

    return Scaffold(
      appBar: AppBar(title: Text(tr('Birthdays'))),
      body: ref.watch(birthdaysProvider).when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (_, __) => EmptyNote(title: tr('Could not load birthdays')),
            data: (birthdays) {
              if (birthdays.isEmpty) {
                return EmptyNote(
                  title: tr('No birthdays yet'),
                  text: tr('Add the people you care about. Me++ reminds you in time.'),
                  action: tr('Add Birthday'),
                  onAction: add,
                );
              }
              final next = [for (final b in birthdays) (b, nextBirthday(b.dateOfBirth.toLocal(), today))]
                ..sort((a, b) => a.$2.compareTo(b.$2));
              return ListView.builder(
                padding: const EdgeInsets.fromLTRB(pagePadding, 0, pagePadding, 100),
                itemCount: next.length,
                itemBuilder: (context, i) {
                  final (birthday, day) = next[i];
                  final newMonth = i == 0 || next[i - 1].$2.month != day.month || next[i - 1].$2.year != day.year;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (newMonth)
                        Padding(
                          padding: EdgeInsets.only(top: i == 0 ? 0 : 14),
                          child: SectionHead(
                            (day.year == today.year ? DateFormat.MMMM() : DateFormat.yMMMM()).format(day),
                          ),
                        ),
                      _BirthdayRow(birthday, next: day, today: today),
                    ],
                  );
                },
              );
            },
          ),
      floatingActionButton: FloatingActionButton(
        heroTag: 'birthday_fab',
        tooltip: tr('Add Birthday'),
        onPressed: add,
        child: const Icon(Icons.add_rounded),
      ),
    );
  }
}

class _BirthdayRow extends ConsumerWidget {
  const _BirthdayRow(this.birthday, {required this.next, required this.today});

  final Birthday birthday;
  final DateTime next;
  final DateTime today;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = context.me;
    // In UTC, so a change to summer time does not take a day away.
    final left = DateTime.utc(next.year, next.month, next.day)
        .difference(DateTime.utc(today.year, today.month, today.day))
        .inDays;
    final age = next.year - birthday.dateOfBirth.toLocal().year;
    final small = AppTypography.bodyMedium.copyWith(fontSize: 14, color: me.mute);
    final note = birthday.note?.trim() ?? '';
    return SwipeToDelete(
      id: birthday.id,
      confirm: () => _delete(context, ref, birthday),
      onDelete: () {},
      child: LineRow(
        onTap: () => showFormSheet<void>(context, _BirthdaySheet(birthday: birthday)),
        child: Row(
          children: [
            PersonMark(birthday.personName),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    birthday.personName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.bodyLarge.copyWith(fontWeight: FontWeight.w600, color: me.ink),
                  ),
                  Text(
                    [
                      DateFormat.MMMd().format(next),
                      if (age > 0) tr('turns {0}', [age]),
                    ].join(', '),
                    style: small,
                  ),
                  if (note.isNotEmpty) Text(note, maxLines: 1, overflow: TextOverflow.ellipsis, style: small),
                ],
              ),
            ),
            const SizedBox(width: 12),
            if (left < 2)
              Text(
                left == 0 ? tr('Today') : tr('Tomorrow'),
                style: AppTypography.labelLarge.copyWith(color: me.accent),
              )
            else
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text('$left', style: AppTypography.headingMedium.copyWith(color: me.ink, height: 1.1)),
                  Text(tr('days'), style: small),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

/// True when it is gone.
Future<bool> _delete(BuildContext context, WidgetRef ref, Birthday birthday) async {
  final messenger = ScaffoldMessenger.of(context);
  final db = ref.read(databaseProvider);
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(tr('Delete birthday?')),
      content: Text(tr('Delete {0}\'s birthday reminder?', [birthday.personName])),
      actions: [
        TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: Text(tr('Cancel'))),
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          child: Text(tr('Delete'), style: TextStyle(color: context.me.bad)),
        ),
      ],
    ),
  );
  if (ok != true) return false;
  await db.deleteBirthday(birthday.id);
  messenger.showSnackBar(SnackBar(content: Text(tr('Birthday deleted'))));
  return true;
}

class _BirthdaySheet extends ConsumerStatefulWidget {
  const _BirthdaySheet({this.birthday});

  final Birthday? birthday;

  @override
  ConsumerState<_BirthdaySheet> createState() => _BirthdaySheetState();
}

class _BirthdaySheetState extends ConsumerState<_BirthdaySheet> {
  late final _old = widget.birthday;
  late final _name = TextEditingController(text: _old?.personName);
  late final _phone = TextEditingController(text: _old?.phone);
  late final _note = TextEditingController(text: _old?.note);
  late DateTime? _date = _old?.dateOfBirth.toLocal();
  late bool _dayBefore = _old?.remindDayBefore ?? true;
  late bool _onDay = _old?.remindOnDay ?? true;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date ?? DateTime(DateTime.now().year - 20),
      firstDate: DateTime(1900),
      lastDate: DateTime.now(),
      initialDatePickerMode: _date == null ? DatePickerMode.year : DatePickerMode.day,
    );
    if (picked != null) setState(() => _date = picked);
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty) return showNotice(context, tr('Enter a name'));
    if (_date == null) return showNotice(context, tr('Choose the date of birth'));
    String? text(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();
    final now = DateTime.now();
    final db = ref.read(databaseProvider);
    final entry = BirthdaysCompanion(
      personName: Value(name),
      phone: Value(text(_phone)),
      note: Value(text(_note)),
      dateOfBirth: Value(_date!),
      remindDayBefore: Value(_dayBefore),
      remindOnDay: Value(_onDay),
      createdAt: Value(_old?.createdAt ?? now),
      updatedAt: Value(now),
    );
    if (_old == null) {
      await db.addBirthday(entry);
    } else {
      await db.updateBirthday(entry.copyWith(id: Value(_old.id)));
    }
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final me = context.me;
    final time = formatClock(context, ref.watch(notificationPreferencesProvider).birthdayReminderTime);
    return FormSheet(
      title: _old == null ? tr('Add Birthday') : tr('Edit Birthday'),
      actions: [
        if (_old != null)
          IconButton(
            icon: const Icon(Icons.delete_outline_rounded),
            tooltip: tr('Delete'),
            onPressed: () async {
              final navigator = Navigator.of(context);
              if (await _delete(context, ref, _old)) navigator.pop();
            },
          ),
      ],
      children: [
        TextField(
          controller: _name,
          autofocus: _old == null,
          textCapitalization: TextCapitalization.words,
          decoration: InputDecoration(hintText: tr('Name')),
        ),
        const SizedBox(height: 8),
        Tile(
          onTap: _pick,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  _date == null ? tr('Date of birth') : DateFormat.yMMMMd().format(_date!),
                  style: AppTypography.bodyLarge.copyWith(color: _date == null ? me.mute : me.ink),
                ),
              ),
              Icon(Icons.calendar_today_rounded, size: 20, color: me.mute),
            ],
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _phone,
          keyboardType: TextInputType.phone,
          decoration: InputDecoration(hintText: tr('Phone (optional)')),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _note,
          minLines: 1,
          maxLines: 3,
          decoration: InputDecoration(hintText: tr('Note, like a gift idea')),
        ),
        SheetLabel(tr('Remind me')),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: _onDay,
          title: Text(tr('On the day, at {0}', [time])),
          onChanged: (v) => setState(() => _onDay = v),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: _dayBefore,
          title: Text(tr('The day before')),
          onChanged: (v) => setState(() => _dayBefore = v),
        ),
        const SizedBox(height: 16),
        SizedBox(width: double.infinity, child: FilledButton(onPressed: _save, child: Text(tr('Save')))),
      ],
    );
  }
}
