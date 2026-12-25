import 'package:drift/drift.dart' hide Column;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/database/app_database.dart';
import '../../../../core/database/database_provider.dart';
import '../../../../core/providers/activity_log_provider.dart';
import '../../../../core/services/reminder_planner.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/delete_with_undo.dart';
import '../../../../core/widgets/form_sheet.dart';
import '../../../../core/widgets/notice.dart';

String _hhmm(TimeOfDay t) => '${'${t.hour}'.padLeft(2, '0')}:${'${t.minute}'.padLeft(2, '0')}';

/// "7:00 AM - 7:30 AM", or an empty string when the step has no time.
String stepTimeLabel(BuildContext context, RoutineItem item) => [
      for (final raw in [item.startTime, item.endTime])
        for (final time in parseReminderTimes(raw).take(1)) time.format(context),
    ].join(' - ');

class PrioritySegments extends StatelessWidget {
  const PrioritySegments({super.key, required this.value, required this.onChanged, this.allowNone = true});

  final int value;
  final ValueChanged<int> onChanged;
  final bool allowNone;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: double.infinity,
        child: SegmentedButton<int>(
          showSelectedIcon: false,
          style: const ButtonStyle(visualDensity: VisualDensity.compact),
          segments: [
            if (allowNone) const ButtonSegment(value: 0, label: Text('None')),
            const ButtonSegment(value: 1, label: Text('Low')),
            const ButtonSegment(value: 2, label: Text('Medium', softWrap: false)),
            const ButtonSegment(value: 3, label: Text('High')),
          ],
          selected: {value},
          onSelectionChanged: (s) => onChanged(s.first),
        ),
      );
}

class _Draft {
  _Draft({this.id, String title = '', this.done = false}) : title = TextEditingController(text: title);

  final int? id;
  final bool done;
  final TextEditingController title;
}

/// A list of text rows that can be added, removed and dragged into order.
class _DraftList extends StatelessWidget {
  const _DraftList({required this.drafts, required this.hint, required this.onChanged, required this.onAdd});

  final List<_Draft> drafts;
  final String hint;
  final VoidCallback onChanged;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) => ReorderableListView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        buildDefaultDragHandles: false,
        itemCount: drafts.length,
        onReorderItem: (from, to) {
          drafts.insert(to, drafts.removeAt(from));
          onChanged();
        },
        itemBuilder: (context, i) => Padding(
          key: ObjectKey(drafts[i]),
          padding: const EdgeInsets.only(bottom: 6),
          child: Row(
            children: [
              ReorderableDragStartListener(
                index: i,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(0, 10, 10, 10),
                  child: Icon(
                    Icons.drag_indicator_rounded,
                    semanticLabel: 'Drag to reorder',
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              Expanded(
                child: TextField(
                  controller: drafts[i].title,
                  autofocus: drafts[i].id == null && drafts[i].title.text.isEmpty && i > 0,
                  textInputAction: TextInputAction.next,
                  onSubmitted: (_) => onAdd(),
                  decoration: InputDecoration(hintText: hint, isDense: true),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close_rounded, size: 18),
                color: AppColors.error,
                tooltip: 'Remove',
                onPressed: () {
                  drafts.removeAt(i);
                  onChanged();
                },
              ),
            ],
          ),
        ),
      );
}

/// Creates a routine with its steps, or edits one.
class RoutineSheet extends ConsumerStatefulWidget {
  const RoutineSheet({super.key, this.routine});

  final Routine? routine;

  @override
  ConsumerState<RoutineSheet> createState() => _RoutineSheetState();
}

class _RoutineSheetState extends ConsumerState<RoutineSheet> {
  late final _title = TextEditingController(text: widget.routine?.title);
  late final _description = TextEditingController(text: widget.routine?.description);
  late final Set<int> _days =
      widget.routine?.days.split(',').map(int.tryParse).whereType<int>().toSet() ?? {1, 2, 3, 4, 5, 6, 7};
  late final List<TimeOfDay> _times = parseReminderTimes(widget.routine?.reminderTime);
  late int _priority = widget.routine?.priority ?? 2;
  final _steps = <_Draft>[];
  final _removable = <int, String>{};
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final routine = widget.routine;
    if (routine == null) {
      _steps.add(_Draft());
    } else {
      ref.read(databaseProvider).watchRoutineItems(routine.id).first.then((items) {
        if (!mounted) return;
        setState(() {
          for (final item in items) {
            _removable[item.id] = item.title;
            _steps.add(_Draft(id: item.id, title: item.title));
          }
        });
      });
    }
  }

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    for (final d in _steps) {
      d.title.dispose();
    }
    super.dispose();
  }

  Future<void> _addTime() async {
    final time = await showTimePicker(
      context: context,
      initialTime: _times.lastOrNull ?? const TimeOfDay(hour: 7, minute: 0),
    );
    if (time == null || !mounted) return;
    setState(() {
      if (!_times.contains(time)) _times.add(time);
      _times.sort((a, b) => _hhmm(a).compareTo(_hhmm(b)));
    });
  }

  Future<void> _save() async {
    if (_saving) return;
    final title = _title.text.trim();
    final steps = [for (final d in _steps) if (d.title.text.trim().isNotEmpty) d];
    if (title.isEmpty) return showNotice(context, 'Enter a name for the routine');
    if (_days.isEmpty) return showNotice(context, 'Choose at least one day');
    if (steps.isEmpty) return showNotice(context, 'Add at least one step');
    final removed = _removable.keys.toSet().difference({for (final d in steps) d.id});
    if (removed.isNotEmpty) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(removed.length == 1 ? 'Remove a step?' : 'Remove ${removed.length} steps?'),
          content: Text('${removed.map((id) => '"${_removable[id]}"').join(', ')} and its history go to the trash.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Remove')),
          ],
        ),
      );
      if (ok != true || !mounted) return;
    }
    _saving = true;

    final description = _description.text.trim();
    final entry = RoutinesCompanion(
      title: Value(title),
      description: Value(description.isEmpty ? null : description),
      priority: Value(_priority),
      days: Value((_days.toList()..sort()).join(',')),
      reminderTime: Value(_times.isEmpty ? null : _times.map(_hhmm).join(',')),
    );
    final db = ref.read(databaseProvider);
    await db.transaction(() async {
      final int id;
      if (widget.routine == null) {
        id = await db.addRoutine(entry.copyWith(createdAt: Value(DateTime.now())));
      } else {
        id = widget.routine!.id;
        await db.updateRoutine(entry.copyWith(id: Value(id)));
        for (final itemId in removed) {
          await db.deleteRoutineItem(itemId);
        }
      }
      for (final (i, step) in steps.indexed) {
        final item = RoutineItemsCompanion(title: Value(step.title.text.trim()), sortOrder: Value(i));
        if (step.id == null) {
          await db.addRoutineItem(item.copyWith(routineId: Value(id)));
        } else {
          await db.updateRoutineItem(item.copyWith(id: Value(step.id!)));
        }
      }
    });
    ref.read(activityLogProvider.notifier).log(
          type: widget.routine == null ? 'add' : 'update',
          entityType: 'routine',
          entityTitle: title,
        );
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    const names = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    return FormSheet(
      title: widget.routine == null ? 'New Routine' : 'Edit Routine',
      actions: [FilledButton(onPressed: _save, child: const Text('Save'))],
      children: [
        TextField(
          controller: _title,
          autofocus: widget.routine == null,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(hintText: 'Name, e.g. Morning routine'),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _description,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(hintText: 'Description (optional)'),
        ),
        SheetLabel(
          'Days',
          trailing: TextButton(
            onPressed: () => setState(() => _days.length == 7 ? _days.clear() : _days.addAll([1, 2, 3, 4, 5, 6, 7])),
            child: Text(_days.length == 7 ? 'Clear' : 'Every day'),
          ),
        ),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final (i, name) in names.indexed)
              FilterChip(
                label: Text(name),
                showCheckmark: false,
                selected: _days.contains(i + 1),
                onSelected: (on) => setState(() => on ? _days.add(i + 1) : _days.remove(i + 1)),
              ),
          ],
        ),
        const SheetLabel('Priority'),
        PrioritySegments(value: _priority, allowNone: false, onChanged: (v) => setState(() => _priority = v)),
        const SheetLabel('Reminders'),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final time in _times)
              InputChip(
                label: Text(time.format(context)),
                onDeleted: () => setState(() => _times.remove(time)),
              ),
            ActionChip(
              avatar: const Icon(Icons.add_alarm_rounded, size: 18),
              label: const Text('Add time'),
              onPressed: _addTime,
            ),
          ],
        ),
        const SheetLabel('Steps'),
        _DraftList(
          drafts: _steps,
          hint: 'e.g. Drink water',
          onChanged: () => setState(() {}),
          onAdd: () => setState(() => _steps.add(_Draft())),
        ),
        TextButton.icon(
          onPressed: () => setState(() => _steps.add(_Draft())),
          icon: const Icon(Icons.add_rounded),
          label: const Text('Add step'),
        ),
      ],
    );
  }
}

/// One step of a routine: its time, priority and subtasks.
class RoutineItemSheet extends ConsumerStatefulWidget {
  const RoutineItemSheet({super.key, required this.routine, this.item});

  final Routine routine;
  final RoutineItem? item;

  @override
  ConsumerState<RoutineItemSheet> createState() => _RoutineItemSheetState();
}

class _RoutineItemSheetState extends ConsumerState<RoutineItemSheet> {
  late final _title = TextEditingController(text: widget.item?.title);
  late int _priority = widget.item?.priority ?? 0;
  late TimeOfDay? _start = parseReminderTimes(widget.item?.startTime).firstOrNull;
  late TimeOfDay? _end = parseReminderTimes(widget.item?.endTime).firstOrNull;
  final _subTasks = <_Draft>[];
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final item = widget.item;
    if (item == null) return;
    ref.read(databaseProvider).watchRoutineSubTasks(item.id).first.then((all) {
      if (!mounted) return;
      setState(() => _subTasks.insertAll(
          0, [for (final st in all) _Draft(id: st.id, title: st.title, done: st.isCompleted)]));
    });
  }

  @override
  void dispose() {
    _title.dispose();
    for (final d in _subTasks) {
      d.title.dispose();
    }
    super.dispose();
  }

  Future<void> _pickTime({required bool start}) async {
    final initial = start ? _start : _end ?? _start;
    final time = await showTimePicker(
      context: context,
      initialTime: initial ?? const TimeOfDay(hour: 7, minute: 0),
    );
    if (time != null && mounted) setState(() => start ? _start = time : _end = time);
  }

  Future<void> _save() async {
    if (_saving) return;
    final title = _title.text.trim();
    if (title.isEmpty) return showNotice(context, 'Enter a name for the step');
    if (_start != null && _end != null && _hhmm(_end!).compareTo(_hhmm(_start!)) <= 0) {
      return showNotice(context, 'The end must be after the start');
    }
    _saving = true;
    final db = ref.read(databaseProvider);
    final entry = RoutineItemsCompanion(
      title: Value(title),
      priority: Value(_priority),
      startTime: Value(_start == null ? null : _hhmm(_start!)),
      endTime: Value(_start == null || _end == null ? null : _hhmm(_end!)),
    );
    await db.transaction(() async {
      final int id;
      if (widget.item == null) {
        final steps = await db.watchRoutineItems(widget.routine.id).first;
        id = await db.addRoutineItem(entry.copyWith(
          routineId: Value(widget.routine.id),
          sortOrder: Value(steps.isEmpty ? 0 : steps.last.sortOrder + 1),
        ));
      } else {
        id = widget.item!.id;
        await db.updateRoutineItem(entry.copyWith(id: Value(id)));
        final kept = {for (final d in _subTasks) if (d.title.text.trim().isNotEmpty) d.id};
        for (final st in await db.watchRoutineSubTasks(id).first) {
          if (!kept.contains(st.id)) await db.deleteRoutineSubTask(st.id);
        }
      }
      for (final (i, draft) in _subTasks.indexed) {
        final text = draft.title.text.trim();
        if (text.isEmpty) continue;
        final subTask = RoutineSubTasksCompanion(title: Value(text), sortOrder: Value(i));
        if (draft.id == null) {
          await db.addRoutineSubTask(
              subTask.copyWith(routineItemId: Value(id), createdAt: Value(DateTime.now())));
        } else {
          await db.updateRoutineSubTask(subTask.copyWith(id: Value(draft.id!)));
        }
      }
    });
    ref.read(activityLogProvider.notifier).log(
          type: widget.item == null ? 'add' : 'update',
          entityType: 'routine',
          entityTitle: title,
        );
    if (mounted) Navigator.pop(context);
  }

  Widget _timeChip(String label, TimeOfDay? time, {required bool start}) => InputChip(
        avatar: const Icon(Icons.schedule_rounded, size: 18),
        label: Text(time == null ? label : '$label ${time.format(context)}'),
        onPressed: () => _pickTime(start: start),
        onDeleted: time == null ? null : () => setState(() => start ? _start = null : _end = null),
      );

  @override
  Widget build(BuildContext context) => FormSheet(
        title: widget.item == null ? 'New Step' : 'Edit Step',
        subtitle: widget.routine.title,
        actions: [
          if (widget.item != null)
            IconButton(
              icon: const Icon(Icons.delete_outline_rounded),
              color: AppColors.error,
              tooltip: 'Delete step',
              onPressed: () {
                final item = widget.item!;
                deleteWithUndo(
                  context,
                  ref,
                  type: 'routine_item',
                  entityType: 'routine',
                  id: item.id,
                  title: item.title,
                  message: '"${item.title}" deleted',
                  delete: (db) => db.deleteRoutineItem(item.id),
                );
                Navigator.pop(context);
              },
            ),
          FilledButton(onPressed: _save, child: const Text('Save')),
        ],
        children: [
          TextField(
            controller: _title,
            autofocus: widget.item == null,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(hintText: 'What needs to be done?'),
          ),
          const SheetLabel('Time (optional)'),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              _timeChip('From', _start, start: true),
              if (_start != null) _timeChip('To', _end, start: false),
            ],
          ),
          if (_start != null && _end != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                'Start Flow gives this step the time between the two.',
                style: AppTypography.bodySmall.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
              ),
            ),
          const SheetLabel('Priority'),
          PrioritySegments(value: _priority, onChanged: (v) => setState(() => _priority = v)),
          const SheetLabel('Subtasks'),
          _DraftList(
            drafts: _subTasks,
            hint: 'Subtask',
            onChanged: () => setState(() {}),
            onAdd: () => setState(() => _subTasks.add(_Draft())),
          ),
          TextButton.icon(
            onPressed: () => setState(() => _subTasks.add(_Draft())),
            icon: const Icon(Icons.add_rounded),
            label: const Text('Add subtask'),
          ),
        ],
      );
}
