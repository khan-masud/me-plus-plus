import 'dart:convert';

import 'package:drift/drift.dart' hide Column;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../core/database/app_database.dart';
import '../../../../core/database/database_provider.dart';
import '../../../../core/l10n/tr.dart';
import '../../../../core/providers/activity_log_provider.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/recurrence.dart';
import '../../../../core/widgets/delete_with_undo.dart';
import '../../../../core/widgets/form_sheet.dart';
import '../../../../core/widgets/notice.dart';
import '../../../pomodoro/data/focus_timer.dart';
import '../../../pomodoro/presentation/screens/pomodoro_screen.dart';
import '../../data/due.dart';
import '../../data/todo_provider.dart';

class AddEditTodoSheet extends ConsumerStatefulWidget {
  final Todo? todo;
  final DateTime? initialDueDate;
  final String? initialTitle;

  const AddEditTodoSheet({super.key, this.todo, this.initialDueDate, this.initialTitle});

  @override
  ConsumerState<AddEditTodoSheet> createState() => _AddEditTodoSheetState();
}

class _SubTaskDraft {
  _SubTaskDraft([SubTask? saved])
      : id = saved?.id,
        done = saved?.isCompleted ?? false,
        title = TextEditingController(text: saved?.title);

  final int? id;
  final bool done;
  final TextEditingController title;
}

class _AddEditTodoSheetState extends ConsumerState<AddEditTodoSheet> {
  final _titleController = TextEditingController();
  final _descController = TextEditingController();
  final _tagController = TextEditingController();

  DateTime? _dueDate;
  DateTime? _remindAt;
  int _priority = 0; // 0=None, 1=Low, 2=Medium, 3=High
  String? _category;
  List<String> _tags = [];
  bool _isRecurring = false;
  String? _recurringPattern = 'daily';
  final List<_SubTaskDraft> _subTasks = [];
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    if (widget.todo != null) {
      _titleController.text = widget.todo!.title;
      _descController.text = widget.todo!.description ?? '';
      _dueDate = widget.todo!.dueDate;
      _remindAt = widget.todo!.remindAt;
      _priority = widget.todo!.priority;
      _category = widget.todo!.category;
      _tags = _parseTagsFromJson(widget.todo!.tags);
      _isRecurring = widget.todo!.isRecurring;
      _recurringPattern = widget.todo!.recurringPattern ?? 'daily';
      _loadSubTasks();
    } else {
      _titleController.text = widget.initialTitle ?? '';
      _dueDate = widget.initialDueDate;
    }
  }

  List<String> _parseTagsFromJson(String? tagsJson) {
    if (tagsJson == null || tagsJson.isEmpty) return [];
    try {
      final decoded = jsonDecode(tagsJson);
      if (decoded is List) return decoded.cast<String>();
      return [];
    } catch (_) {
      return [];
    }
  }

  void _addTag(String tag) {
    final trimmed = tag.trim();
    if (trimmed.isEmpty || _tags.contains(trimmed)) return;
    setState(() => _tags.add(trimmed));
    _tagController.clear();
  }

  void _removeTag(int index) {
    setState(() => _tags.removeAt(index));
  }

  Future<void> _loadSubTasks() async {
    final db = ref.read(databaseProvider);
    final existing = await db.watchSubTasks(widget.todo!.id).first;
    if (mounted) {
      setState(() {
        _subTasks.insertAll(0, [for (final st in existing) _SubTaskDraft(st)]);
      });
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descController.dispose();
    _tagController.dispose();
    for (final draft in _subTasks) {
      draft.title.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    if (_titleController.text.trim().isEmpty) return showNotice(context, tr('Enter a title'));
    _saving = true;

    if (_tagController.text.trim().isNotEmpty) {
      _addTag(_tagController.text);
    }

    final db = ref.read(databaseProvider);
    final companion = TodosCompanion(
      title: Value(_titleController.text.trim()),
      description: Value(_descController.text.trim()),
      dueDate: Value(_dueDate),
      remindAt: Value(_remindAt),
      priority: Value(_priority),
      category: Value(_category),
      tags: Value(jsonEncode(_tags)),
      isRecurring: Value(_isRecurring),
      recurringPattern: Value(_isRecurring ? (_recurringPattern ?? 'daily') : null),
    );

    int todoId;
    if (widget.todo == null) {
      todoId = await db.addTodo(
        companion.copyWith(
          createdAt: Value(DateTime.now()),
          updatedAt: Value(DateTime.now()),
        ),
      );
      ref.read(activityLogProvider.notifier).log(
        type: 'add',
        entityType: 'task',
        entityTitle: _titleController.text.trim(),
      );
    } else {
      todoId = widget.todo!.id;
      await db.updateTodo(
        companion.copyWith(id: Value(todoId), updatedAt: Value(DateTime.now())),
      );
      ref.read(activityLogProvider.notifier).log(
        type: 'update',
        entityType: 'task',
        entityTitle: _titleController.text.trim(),
      );

      final kept = {for (final d in _subTasks) if (d.title.text.trim().isNotEmpty) d.id};
      for (final st in await db.watchSubTasks(todoId).first) {
        if (!kept.contains(st.id)) await db.deleteSubTask(st.id);
      }
    }

    for (final (i, draft) in _subTasks.indexed) {
      final title = draft.title.text.trim();
      if (title.isEmpty) continue;
      if (draft.id == null) {
        await db.addSubTask(SubTasksCompanion.insert(
          todoId: todoId,
          title: title,
          sortOrder: Value(i),
          createdAt: DateTime.now(),
        ));
      } else {
        await db.updateSubTask(SubTasksCompanion(id: Value(draft.id!), title: Value(title), sortOrder: Value(i)));
      }
    }

    if (mounted) {
      Navigator.pop(context);
    }
  }

  void _addSubTask() => setState(() => _subTasks.add(_SubTaskDraft()));

  void _removeSubTask(_SubTaskDraft draft) => setState(() => _subTasks.remove(draft));

  static DateTime _withTime(DateTime day, TimeOfDay time) =>
      DateTime(day.year, day.month, day.day, time.hour, time.minute);

  Future<DateTime?> _pickDay(DateTime? initial, {bool futureOnly = false}) {
    final today = startOfDay(DateTime.now());
    final first = futureOnly ? today : DateTime(2000);
    return showDatePicker(
      context: context,
      initialDate: initial == null || initial.isBefore(first) ? today : initial,
      firstDate: first,
      lastDate: DateTime(today.year + 20),
    );
  }

  /// Keeps the time that was chosen.
  DateTime _onDay(DateTime day) {
    final old = _dueDate;
    return old == null || isAllDay(old) ? day : _withTime(day, TimeOfDay.fromDateTime(old));
  }

  Future<void> _pickDueDate() async {
    final day = await _pickDay(_dueDate);
    if (day != null) setState(() => _dueDate = _onDay(day));
  }

  Future<void> _pickDueTime() async {
    final due = _dueDate!;
    final time = await showTimePicker(
      context: context,
      initialTime: isAllDay(due) ? const TimeOfDay(hour: 18, minute: 0) : TimeOfDay.fromDateTime(due),
    );
    if (time != null) setState(() => _dueDate = _withTime(due, time));
  }

  Future<void> _pickReminder() async {
    final now = DateTime.now();
    final suggestion = _remindAt ?? _dueDate;
    final day = await _pickDay(suggestion, futureOnly: true);
    if (day == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: suggestion == null || isAllDay(suggestion)
          ? TimeOfDay(hour: (now.hour + 1) % 24, minute: 0)
          : TimeOfDay.fromDateTime(suggestion),
    );
    if (time == null || !mounted) return;
    final at = _withTime(day, time);
    if (!at.isAfter(now)) return showNotice(context, tr('That time has already passed'));
    setState(() => _remindAt = at);
  }

  Future<void> _delete() async {
    final todo = widget.todo!;
    final navigator = Navigator.of(context);
    await deleteWithUndo(
      navigator.context,
      ref,
      type: 'todo',
      id: todo.id,
      entityType: 'task',
      title: todo.title,
      message: tr('Task deleted'),
      delete: (db) => db.deleteTodo(todo.id),
    );
    navigator.pop();
  }

  void _focus() {
    final todo = widget.todo!;
    final navigator = Navigator.of(context)..pop();
    openFocusTimer(navigator.context, FocusTarget(title: todo.title, todoId: todo.id));
  }

  @override
  Widget build(BuildContext context) {
    final me = context.me;
    final due = _dueDate;
    final today = startOfDay(DateTime.now());
    final suggestions =
        (ref.watch(usedTagsProvider).valueOrNull ?? const []).where((t) => !_tags.contains(t)).take(4).toList();
    Widget chip(String label, bool on, VoidCallback onTap) =>
        ChoiceChip(label: Text(label), selected: on, onSelected: (_) => setState(onTap));

    return FormSheet(
      title: widget.todo == null ? tr('New Task') : tr('Edit Task'),
      actions: [
        if (widget.todo != null) ...[
          if (!widget.todo!.isCompleted)
            IconButton(
              icon: const Icon(Icons.timer_outlined),
              tooltip: tr('Start Focus Session'),
              onPressed: _focus,
            ),
          IconButton(
            icon: Icon(Icons.delete_outline_rounded, color: me.bad),
            tooltip: tr('Delete Task'),
            onPressed: _delete,
          ),
        ],
      ],
      children: [
        TextField(
          controller: _titleController,
          autofocus: widget.todo == null,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(hintText: tr('What needs to be done?')),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _descController,
          minLines: 1,
          maxLines: 4,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(hintText: tr('Add description or notes...')),
        ),
        SheetLabel(tr('When')),
        Wrap(
          spacing: 8,
          children: [
            chip(tr('Today'), due != null && isSameDay(due, today), () => _dueDate = _onDay(today)),
            chip(
              tr('Tomorrow'),
              due != null && isSameDay(due, addDays(today, 1)),
              () => _dueDate = _onDay(addDays(today, 1)),
            ),
            if (due != null && !isSameDay(due, today) && !isSameDay(due, addDays(today, 1)))
              ChoiceChip(
                label: Text(dueLabel(startOfDay(due), DateTime.now())),
                selected: true,
                onSelected: (_) => _pickDueDate(),
              )
            else
              ActionChip(
                avatar: const Icon(Icons.calendar_today_outlined, size: 16),
                label: Text(tr('Pick a date')),
                onPressed: _pickDueDate,
              ),
            chip(tr('No date'), due == null, () => _dueDate = null),
          ],
        ),
        const SizedBox(height: 4),
        Wrap(
          spacing: 8,
          children: [
            if (due != null)
              InputChip(
                avatar: const Icon(Icons.schedule_rounded, size: 16),
                label: Text(isAllDay(due) ? tr('Add a time') : DateFormat.jm().format(due)),
                onPressed: _pickDueTime,
                onDeleted: isAllDay(due) ? null : () => setState(() => _dueDate = startOfDay(due)),
                deleteButtonTooltipMessage: tr('Remove the time'),
              ),
            InputChip(
              avatar: const Icon(Icons.notifications_none_rounded, size: 16),
              label: Text(_remindAt == null ? tr('Set Reminder') : dueLabel(_remindAt!, DateTime.now())),
              onPressed: _pickReminder,
              onDeleted: _remindAt == null ? null : () => setState(() => _remindAt = null),
              deleteButtonTooltipMessage: tr('Remove the reminder'),
            ),
            if (_remindAt == null && due != null && !isAllDay(due) && due.isAfter(DateTime.now()))
              ActionChip(label: Text(tr('Remind when due')), onPressed: () => setState(() => _remindAt = due)),
          ],
        ),
        SheetLabel(tr('Priority Level')),
        Wrap(
          spacing: 8,
          children: [
            for (final (value, label) in [(0, tr('None')), (1, tr('Low')), (2, tr('Medium')), (3, tr('High'))])
              chip(label, _priority == value, () => _priority = value),
          ],
        ),
        SheetLabel(tr('Repeat Task')),
        Wrap(
          spacing: 8,
          children: [
            chip(tr('Never'), !_isRecurring, () => _isRecurring = false),
            for (final (value, label) in [
              ('daily', tr('Daily')),
              ('weekdays', tr('Weekdays')),
              ('weekly', tr('Weekly')),
              ('monthly', tr('Monthly')),
            ])
              chip(label, _isRecurring && _recurringPattern == value, () {
                _isRecurring = true;
                _recurringPattern = value;
              }),
          ],
        ),
        SheetLabel(
          tr('Subtasks'),
          trailing: TextButton.icon(
            onPressed: _addSubTask,
            icon: const Icon(Icons.add_rounded, size: 18),
            label: Text(tr('Add Item')),
          ),
        ),
        for (final draft in _subTasks)
          Padding(
            key: ObjectKey(draft),
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: draft.title,
                    autofocus: draft.id == null,
                    textInputAction: TextInputAction.next,
                    textCapitalization: TextCapitalization.sentences,
                    onSubmitted: (_) => _addSubTask(),
                    decoration: InputDecoration(
                      hintText: tr('Subtask item...'),
                      isDense: true,
                      prefixIcon: draft.done ? Icon(Icons.check_rounded, size: 20, color: me.accent) : null,
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded, size: 20),
                  tooltip: tr('Remove subtask'),
                  onPressed: () => _removeSubTask(draft),
                ),
              ],
            ),
          ),
        SheetLabel(tr('Tags')),
        if (_tags.isNotEmpty || suggestions.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Wrap(
              spacing: 8,
              children: [
                for (final (i, tag) in _tags.indexed)
                  InputChip(label: Text(tag), selected: true, onPressed: () {}, onDeleted: () => _removeTag(i)),
                for (final tag in suggestions)
                  ActionChip(
                    avatar: const Icon(Icons.add_rounded, size: 16),
                    label: Text(tag),
                    onPressed: () => _addTag(tag),
                  ),
              ],
            ),
          ),
        TextField(
          controller: _tagController,
          onSubmitted: _addTag,
          decoration: InputDecoration(
            hintText: tr('Add a tag...'),
            suffixIcon: IconButton(
              icon: const Icon(Icons.add_rounded),
              tooltip: tr('Add tag'),
              onPressed: () => _addTag(_tagController.text),
            ),
          ),
        ),
        const SizedBox(height: 20),
        SizedBox(width: double.infinity, child: FilledButton(onPressed: _save, child: Text(tr('Save')))),
      ],
    );
  }
}
