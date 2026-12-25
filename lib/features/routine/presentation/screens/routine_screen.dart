import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/database/app_database.dart';
import '../../../../core/database/database_provider.dart';
import '../../../../core/widgets/delete_with_undo.dart';
import '../../../../core/providers/activity_log_provider.dart';
import '../../data/routine_provider.dart';
import '../../../../core/widgets/form_sheet.dart';
import '../../../../core/widgets/task_checkbox.dart';
import '../../../pomodoro/data/focus_timer.dart';
import '../../../pomodoro/presentation/screens/pomodoro_screen.dart';
import '../widgets/routine_sheets.dart';
import 'routine_focus_player_dialog.dart';
import '../widgets/routine_heatmap_sheet.dart';
import '../../../../core/l10n/tr.dart';

class RoutineScreen extends ConsumerWidget {
  const RoutineScreen({super.key});

  List<Routine> _sortAndFilterRoutinesByPriority(
    List<Routine> routines,
    RoutinePriorityFilter filter,
  ) {
    final sorted = [...routines]
      ..sort((a, b) {
        final pr = b.priority.compareTo(a.priority);
        if (pr != 0) return pr;
        return a.title.toLowerCase().compareTo(b.title.toLowerCase());
      });

    return switch (filter) {
      RoutinePriorityFilter.all => sorted,
      RoutinePriorityFilter.high => sorted.where((r) => r.priority == 3).toList(),
      RoutinePriorityFilter.medium => sorted.where((r) => r.priority == 2).toList(),
      RoutinePriorityFilter.low => sorted.where((r) => r.priority == 1).toList(),
    };
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final todayRoutinesAsync = ref.watch(todayRoutinesProvider);
    final priorityFilter = ref.watch(routinePriorityFilterProvider);
    final progress = ref.watch(todayRoutineProgressProvider).valueOrNull;

    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Header Bar ──
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tr('Daily Routines'),
                        style: AppTypography.headingLarge.copyWith(
                          color: theme.colorScheme.onSurface,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 2),
                      todayRoutinesAsync.when(
                        data: (routines) {
                          final total = progress?.total ?? 0;
                          return Text(
                            total > 0
                                ? tr('{0} of {1} steps done today', [progress!.done, total])
                                : tr('Build healthy daily habits & routines'),
                            style: AppTypography.bodySmall.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                              fontSize: 12,
                            ),
                          );
                        },
                        loading: () => Text(
                          tr('Loading routines...'),
                          style: AppTypography.bodySmall.copyWith(color: theme.colorScheme.onSurfaceVariant),
                        ),
                        error: (_, __) => const SizedBox.shrink(),
                      ),
                    ],
                  ),

                  // Header Actions
                  Row(
                    children: [
                      IconButton.filledTonal(
                        onPressed: () => _showManageRoutines(context, ref),
                        icon: const Icon(Icons.settings_outlined, size: 18),
                        tooltip: tr('Manage Routines'),
                        style: IconButton.styleFrom(
                          foregroundColor: theme.colorScheme.onSurfaceVariant,
                          backgroundColor: theme.colorScheme.surfaceContainerHighest.withValues(alpha: isDark ? 0.3 : 0.4),
                          visualDensity: VisualDensity.compact,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            const SizedBox(height: 6),

            // ── Priority Filter Segment Bar ──
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  _PriorityFilterTab(
                    label: tr('All'),
                    isActive: priorityFilter == RoutinePriorityFilter.all,
                    onTap: () => ref.read(routinePriorityFilterProvider.notifier).state = RoutinePriorityFilter.all,
                  ),
                  const SizedBox(width: 8),
                  _PriorityFilterTab(
                    label: tr('High'),
                    isActive: priorityFilter == RoutinePriorityFilter.high,
                    onTap: () => ref.read(routinePriorityFilterProvider.notifier).state = RoutinePriorityFilter.high,
                    activeColor: AppColors.error,
                  ),
                  const SizedBox(width: 8),
                  _PriorityFilterTab(
                    label: tr('Medium'),
                    isActive: priorityFilter == RoutinePriorityFilter.medium,
                    onTap: () => ref.read(routinePriorityFilterProvider.notifier).state = RoutinePriorityFilter.medium,
                    activeColor: AppColors.warning,
                  ),
                  const SizedBox(width: 8),
                  _PriorityFilterTab(
                    label: tr('Low'),
                    isActive: priorityFilter == RoutinePriorityFilter.low,
                    onTap: () => ref.read(routinePriorityFilterProvider.notifier).state = RoutinePriorityFilter.low,
                    activeColor: AppColors.info,
                  ),
                ],
              ),
            ),

            const SizedBox(height: 12),

            // ── Routines List ──
            Expanded(
              child: todayRoutinesAsync.when(
                data: (routines) {
                  final displayRoutines = _sortAndFilterRoutinesByPriority(routines, priorityFilter);
                  if (displayRoutines.isEmpty) {
                    final label = switch (priorityFilter) {
                      RoutinePriorityFilter.all => 'today',
                      RoutinePriorityFilter.high => tr('high priority'),
                      RoutinePriorityFilter.medium => tr('medium priority'),
                      RoutinePriorityFilter.low => tr('low priority'),
                    };
                    return _emptyState(context, ref, message: tr('No {0} routines scheduled', [label]));
                  }
                  return ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 90),
                    physics: const BouncingScrollPhysics(),
                    itemCount: displayRoutines.length,
                    itemBuilder: (ctx, i) => _RoutineSection(routine: displayRoutines[i]),
                  );
                },
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) => Center(
                  child: Padding(
                    padding: const EdgeInsets.all(32),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.error_outline_rounded, size: 40, color: theme.colorScheme.error),
                        const SizedBox(height: 12),
                        Text(tr('Could not load routines')),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'routine_fab',
        onPressed: () => _showAddRoutine(context, ref),
        backgroundColor: AppColors.primary,
        icon: const Icon(Icons.add_rounded, color: Colors.white, size: 20),
        label: Text(
          tr('New Routine'),
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13.5),
        ),
      ),
    );
  }

  Widget _emptyState(BuildContext context, WidgetRef ref, {String? message}) {
    final theme = Theme.of(context);
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: AppColors.purple.withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.bolt_rounded, size: 44, color: AppColors.purple),
          ),
          const SizedBox(height: 16),
          Text(message ?? tr('No routines for today'), style: AppTypography.headingMedium.copyWith(color: theme.colorScheme.onSurface)),
          const SizedBox(height: 6),
          Text(
            tr('Tap New Routine below to schedule daily habits'),
            style: AppTypography.bodySmall.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }

  void _showAddRoutine(BuildContext context, WidgetRef ref) {
    showFormSheet<void>(context, const RoutineSheet());
  }

  void _showManageRoutines(BuildContext context, WidgetRef ref) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const _ManageRoutinesScreen()));
  }
}

// ────────────────── ROUTINE SECTION CARD ──────────────────

class _RoutineSection extends ConsumerWidget {
  final Routine routine;
  const _RoutineSection({required this.routine});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final itemsAsync = ref.watch(routineItemsProvider(routine.id));
    final completionsAsync = ref.watch(todayCompletionsProvider);

    final priorityColor = switch (routine.priority) {
      3 => AppColors.error,
      2 => AppColors.warning,
      1 => AppColors.info,
      _ => theme.colorScheme.outline,
    };

    final priorityLabel = switch (routine.priority) {
      3 => tr('High'),
      2 => tr('Med'),
      1 => tr('Low'),
      _ => null,
    };

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: routine.priority > 0
              ? priorityColor.withValues(alpha: isDark ? 0.35 : 0.25)
              : theme.colorScheme.outline.withValues(alpha: isDark ? 0.14 : 0.08),
          width: routine.priority > 0 ? 1.3 : 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: isDark ? Colors.black.withValues(alpha: 0.2) : Colors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Header Row ──
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppColors.purple.withValues(alpha: isDark ? 0.25 : 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.bolt_rounded, size: 20, color: AppColors.purple),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            routine.title,
                            style: AppTypography.labelLarge.copyWith(
                              color: theme.colorScheme.onSurface,
                              fontWeight: FontWeight.bold,
                              fontSize: 15.5,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 6),
                        // Streak Pill (No emoji)
                        ref.watch(routineStreakProvider(routine)).when(
                          data: (streak) => streak > 0
                              ? Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: AppColors.orange.withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(Icons.local_fire_department_rounded, size: 11, color: AppColors.orange),
                                      const SizedBox(width: 2),
                                      Text(
                                        '$streak',
                                        style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.bold,
                                          color: AppColors.orange,
                                        ),
                                      ),
                                    ],
                                  ),
                                )
                              : const SizedBox.shrink(),
                          loading: () => const SizedBox.shrink(),
                          error: (_, __) => const SizedBox.shrink(),
                        ),
                      ],
                    ),
                    if (routine.description != null && routine.description!.isNotEmpty)
                      Text(
                        routine.description!,
                        style: AppTypography.bodySmall.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                          fontSize: 12,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                  ],
                ),
              ),

              // Priority Badge
              if (priorityLabel != null) ...[
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
                  decoration: BoxDecoration(
                    color: priorityColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    priorityLabel,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: priorityColor,
                    ),
                  ),
                ),
                const SizedBox(width: 4),
              ],

              // Consistency Heatmap Button
              IconButton(
                icon: const Icon(Icons.calendar_month_outlined, size: 18),
                tooltip: tr('Consistency Heatmap'),
                visualDensity: VisualDensity.compact,
                onPressed: () {
                  showFormSheet<void>(context, RoutineHeatmapSheet(routine: routine));
                },
              ),

              // Add Task to Routine Button
              IconButton(
                icon: const Icon(Icons.add_rounded, size: 20),
                tooltip: tr('Add Task to Routine'),
                visualDensity: VisualDensity.compact,
                onPressed: () => _addItem(context, ref),
              ),
            ],
          ),

          // ── Items & Live Progress ──
          itemsAsync.when(
            data: (items) {
              if (items.isEmpty) {
                return Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    tr('No tasks added yet. Tap + to add.'),
                    style: AppTypography.bodySmall.copyWith(color: theme.colorScheme.onSurfaceVariant),
                  ),
                );
              }

              return completionsAsync.when(
                data: (completions) {
                  final visibleItems = items;
                  final completedIds = completions.map((c) => c.routineItemId).toSet();
                  final completed = visibleItems.where((i) => completedIds.contains(i.id)).length;
                  final total = visibleItems.length;
                  final progress = total > 0 ? (completed / total).clamp(0.0, 1.0) : 0.0;
                  final isAllDone = total > 0 && completed == total;

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 12),
                      // Progress Bar Row
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            isAllDone ? tr('All {0} tasks done today', [total]) : tr('{0} of {1} completed', [completed, total]),
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: isAllDone ? AppColors.success : theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                          if (visibleItems.isNotEmpty && !isAllDone)
                            InkWell(
                              onTap: () {
                                Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) => RoutineFocusPlayerDialog(
                                      routine: routine,
                                      items: visibleItems.where((i) => !completedIds.contains(i.id)).toList(),
                                    ),
                                    fullscreenDialog: true,
                                  ),
                                );
                              },
                              borderRadius: BorderRadius.circular(6),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                child: Row(
                                  children: [
                                    const Icon(Icons.play_circle_fill_rounded, size: 15, color: AppColors.primary),
                                    const SizedBox(width: 4),
                                    Text(
                                      tr('Start Flow'),
                                      style: TextStyle(
                                        color: AppColors.primary,
                                        fontSize: 12,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: progress,
                          minHeight: 5,
                          backgroundColor: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.4),
                          valueColor: AlwaysStoppedAnimation<Color>(
                            isAllDone ? AppColors.success : AppColors.purple,
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),

                      // Item Rows
                      ...visibleItems.map((item) {
                        final isDone = completedIds.contains(item.id);
                        return _RoutineItemTile(
                          item: item,
                          routine: routine,
                          isDone: isDone,
                          onToggle: () async {
                            final db = ref.read(databaseProvider);
                            if (isDone) {
                              await db.unmarkRoutineItemCompleted(item.id);
                            } else {
                              HapticFeedback.mediumImpact();
                              await db.markRoutineItemCompleted(item.id);
                            }
                            ref.read(activityLogProvider.notifier).log(
                              type: 'update',
                              entityType: 'routine',
                              entityTitle: item.title,
                            );
                          },
                        );
                      }),
                    ],
                  );
                },
                loading: () => const Padding(padding: EdgeInsets.only(top: 12), child: LinearProgressIndicator()),
                error: (_, __) => const SizedBox.shrink(),
              );
            },
            loading: () => const Padding(padding: EdgeInsets.only(top: 12), child: LinearProgressIndicator()),
            error: (_, __) => const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }

  void _addItem(BuildContext context, WidgetRef ref) {
    showFormSheet<void>(context, RoutineItemSheet(routine: routine));
  }
}

// ────────────────── ROUTINE ITEM TILE ──────────────────

class _RoutineItemTile extends ConsumerWidget {
  final RoutineItem item;
  final Routine routine;
  final bool isDone;
  final VoidCallback onToggle;

  const _RoutineItemTile({
    required this.item,
    required this.routine,
    required this.isDone,
    required this.onToggle,
  });

  void _showSubtasksSheet(BuildContext context, RoutineItem item) {
    showFormSheet<void>(context, _RoutineSubTasksQuickSheet(item: item));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final subTasksAsync = ref.watch(routineSubTasksProvider(item.id));
    final subTasks = subTasksAsync.valueOrNull ?? [];
    final doneSubTasks = subTasks.where((st) => st.isCompleted).length;
    final totalSubTasks = subTasks.length;

    final itemPriorityColor = switch (item.priority) {
      3 => AppColors.error,
      2 => AppColors.warning,
      1 => AppColors.info,
      _ => Colors.transparent,
    };

    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      decoration: BoxDecoration(
        color: isDone
            ? theme.colorScheme.surfaceContainerHighest.withValues(alpha: isDark ? 0.2 : 0.3)
            : theme.colorScheme.surfaceContainerHighest.withValues(alpha: isDark ? 0.25 : 0.35),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isDone
              ? AppColors.success.withValues(alpha: 0.2)
              : (item.priority > 0
                  ? itemPriorityColor.withValues(alpha: 0.3)
                  : theme.colorScheme.outline.withValues(alpha: 0.08)),
        ),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onToggle,
          onLongPress: () {
            showFormSheet<void>(context, RoutineItemSheet(routine: routine, item: item));
          },
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: Row(
              children: [
                // 1-Tap Round Squircle Checkbox
                TaskCheckbox(checked: isDone, label: item.title, onTap: onToggle),

                // Title & Subtasks Info
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.title,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: isDone
                              ? theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.6)
                              : theme.colorScheme.onSurface,
                          decoration: isDone ? TextDecoration.lineThrough : null,
                        ),
                      ),
                      if (item.startTime != null)
                        Text(
                          stepTimeLabel(context, item),
                          style: AppTypography.bodySmall.copyWith(color: theme.colorScheme.onSurfaceVariant),
                        ),
                      if (totalSubTasks > 0) ...[
                        const SizedBox(height: 4),
                        GestureDetector(
                          onTap: () => _showSubtasksSheet(context, item),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                            decoration: BoxDecoration(
                              color: AppColors.primary.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.checklist_rounded, size: 11, color: AppColors.primary),
                                const SizedBox(width: 3),
                                Flexible(
                                  child: Text(
                                    tr('{0}/{1} subtasks', [doneSubTasks, totalSubTasks]),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                      color: AppColors.primary,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 2),
                                const Icon(Icons.keyboard_arrow_down_rounded, size: 11, color: AppColors.primary),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),

                // Timer Action
                IconButton(
                  icon: const Icon(Icons.play_circle_outline_rounded, size: 20, color: AppColors.warning),
                  tooltip: tr('Start Focus'),
                  visualDensity: VisualDensity.compact,
                  onPressed: () => openFocusTimer(context, FocusTarget(title: item.title, routineItemId: item.id)),
                ),

                // Edit Action
                IconButton(
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  color: theme.colorScheme.primary,
                  tooltip: tr('Edit Task'),
                  visualDensity: VisualDensity.compact,
                  onPressed: () {
                    showFormSheet<void>(context, RoutineItemSheet(routine: routine, item: item));
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ────────────────── ROUTINE SUBTASKS QUICK SHEET ──────────────────

class _RoutineSubTasksQuickSheet extends ConsumerStatefulWidget {
  final RoutineItem item;

  const _RoutineSubTasksQuickSheet({required this.item});

  @override
  ConsumerState<_RoutineSubTasksQuickSheet> createState() => _RoutineSubTasksQuickSheetState();
}

class _RoutineSubTasksQuickSheetState extends ConsumerState<_RoutineSubTasksQuickSheet> {
  final _newSubTaskController = TextEditingController();

  @override
  void dispose() {
    _newSubTaskController.dispose();
    super.dispose();
  }

  void _addNewSubTask(List<RoutineSubTask> currentSubTasks) async {
    final text = _newSubTaskController.text.trim();
    if (text.isEmpty) return;

    final db = ref.read(databaseProvider);
    await db.addRoutineSubTask(
      RoutineSubTasksCompanion(
        routineItemId: Value(widget.item.id),
        title: Value(text),
        isCompleted: const Value(false),
        sortOrder: Value(currentSubTasks.length),
        createdAt: Value(DateTime.now()),
      ),
    );
    _newSubTaskController.clear();
    HapticFeedback.lightImpact();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final subTasksAsync = ref.watch(routineSubTasksProvider(widget.item.id));

    return Material(
      color: theme.colorScheme.surface,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom + 20,
          top: 16,
          left: 20,
          right: 20,
        ),
        child: subTasksAsync.when(
          data: (subTasks) {
            final completedCount = subTasks.where((s) => s.isCompleted).length;
            final totalCount = subTasks.length;
            final progress = totalCount > 0 ? (completedCount / totalCount).clamp(0.0, 1.0) : 0.0;
            final isAllDone = totalCount > 0 && completedCount == totalCount;

            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header Bar
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: isDark ? 0.25 : 0.12),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(Icons.checklist_rounded, size: 20, color: AppColors.primary),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            tr('Subtasks Checklist'),
                            style: AppTypography.headingMedium.copyWith(
                              color: theme.colorScheme.onSurface,
                              fontWeight: FontWeight.bold,
                              fontSize: 17,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            widget.item.title,
                            style: AppTypography.bodySmall.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                              fontSize: 12,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    IconButton(
tooltip: tr('Close'),
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () => Navigator.pop(context),
                      visualDensity: VisualDensity.compact,
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // Progress Bar Card
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  decoration: BoxDecoration(
                    color: isAllDone
                        ? AppColors.success.withValues(alpha: isDark ? 0.18 : 0.08)
                        : theme.colorScheme.surfaceContainerHighest.withValues(alpha: isDark ? 0.25 : 0.35),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: isAllDone
                          ? AppColors.success.withValues(alpha: 0.35)
                          : theme.colorScheme.outline.withValues(alpha: 0.1),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            isAllDone ? tr('All {0} subtasks completed!', [totalCount]) : tr('{0} of {1} completed', [completedCount, totalCount]),
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.bold,
                              color: isAllDone ? AppColors.success : theme.colorScheme.onSurface,
                            ),
                          ),
                          Text(
                            '${(progress * 100).toInt()}%',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.bold,
                              color: isAllDone ? AppColors.success : AppColors.primary,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: progress,
                          minHeight: 6,
                          backgroundColor: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
                          valueColor: AlwaysStoppedAnimation<Color>(
                            isAllDone ? AppColors.success : AppColors.primary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                // Subtasks List
                if (subTasks.isEmpty) ...[
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 20),
                    child: Center(
                      child: Text(
                        tr('No subtasks yet. Add one below!'),
                        style: AppTypography.bodySmall.copyWith(color: theme.colorScheme.onSurfaceVariant),
                      ),
                    ),
                  ),
                ] else ...[
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 260),
                    child: ListView.separated(
                      shrinkWrap: true,
                      physics: const BouncingScrollPhysics(),
                      itemCount: subTasks.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 6),
                      itemBuilder: (context, index) {
                        final st = subTasks[index];
                        return Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                          decoration: BoxDecoration(
                            color: st.isCompleted
                                ? theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.2)
                                : theme.colorScheme.surfaceContainerHighest.withValues(alpha: isDark ? 0.25 : 0.35),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: st.isCompleted
                                  ? AppColors.success.withValues(alpha: 0.2)
                                  : theme.colorScheme.outline.withValues(alpha: 0.08),
                            ),
                          ),
                          child: Row(
                            children: [
                              TaskCheckbox(
                                checked: st.isCompleted,
                                label: st.title,
                                onTap: () {
                                  HapticFeedback.lightImpact();
                                  ref.read(databaseProvider).toggleRoutineSubTask(st.id, !st.isCompleted);
                                },
                              ),
                              Expanded(
                                child: Text(
                                  st.title,
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    color: st.isCompleted
                                        ? theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.6)
                                        : theme.colorScheme.onSurface,
                                    decoration: st.isCompleted ? TextDecoration.lineThrough : null,
                                    fontWeight: st.isCompleted ? FontWeight.normal : FontWeight.w500,
                                  ),
                                ),
                              ),
                              IconButton(
tooltip: tr('Delete'),
                                icon: const Icon(Icons.close_rounded, size: 16),
                                color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.6),
                                visualDensity: VisualDensity.compact,
                                onPressed: () {
                                  HapticFeedback.lightImpact();
                                  ref.read(databaseProvider).deleteRoutineSubTask(st.id);
                                },
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                ],

                const SizedBox(height: 14),

                // Add Subtask Bar
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _newSubTaskController,
                        style: AppTypography.bodyMedium.copyWith(fontSize: 13.5),
                        decoration: InputDecoration(
                          hintText: tr('Add a new subtask...'),
                          hintStyle: TextStyle(
                            color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.65),
                            fontSize: 13,
                          ),
                          filled: true,
                          fillColor: theme.colorScheme.surfaceContainerHighest.withValues(alpha: isDark ? 0.25 : 0.35),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide(color: theme.colorScheme.outline.withValues(alpha: 0.1)),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide(color: theme.colorScheme.outline.withValues(alpha: 0.1)),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: const BorderSide(color: AppColors.primary, width: 1.2),
                          ),
                          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          isDense: true,
                        ),
                        onSubmitted: (_) => _addNewSubTask(subTasks),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton.filled(
tooltip: tr('Add'),
                      onPressed: () => _addNewSubTask(subTasks),
                      icon: const Icon(Icons.add_rounded, size: 20),
                      style: IconButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        visualDensity: VisualDensity.compact,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                  ],
                ),
              ],
            );
          },
          loading: () => const Center(child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator())),
          error: (_, __) => Center(child: Text(tr('Could not load subtasks'))),
        ),
      ),
    );
  }
}

// ────────────────── MANAGE ROUTINES SCREEN ──────────────────

class _ManageRoutinesScreen extends ConsumerWidget {
  const _ManageRoutinesScreen();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final routinesAsync = ref.watch(routinesProvider);

    return Scaffold(
      appBar: AppBar(title: Text(tr('Manage Routines'))),
      body: routinesAsync.when(
        data: (allRoutines) {
          final routines = allRoutines;

          if (routines.isEmpty) {
            return Center(
              child: Text(
                tr('No routines created yet'),
                style: AppTypography.bodyMedium.copyWith(color: theme.colorScheme.onSurfaceVariant),
              ),
            );
          }
          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: routines.length,
            itemBuilder: (ctx, i) {
              final r = routines[i];
              return Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: theme.colorScheme.outline.withValues(alpha: isDark ? 0.14 : 0.08)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            r.title,
                            style: AppTypography.labelLarge.copyWith(
                              color: theme.colorScheme.onSurface,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          if (r.description != null && r.description!.isNotEmpty)
                            Text(
                              r.description!,
                              style: AppTypography.bodySmall.copyWith(color: theme.colorScheme.onSurfaceVariant),
                            ),
                          const SizedBox(height: 4),
                          Text(
                            _formatDays(r.days),
                            style: AppTypography.labelSmall.copyWith(
                              color: AppColors.primary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
tooltip: tr('Edit'),
                      icon: const Icon(Icons.edit_outlined),
                      onPressed: () => _showEditRoutineSheet(context, ref, r),
                    ),
                    IconButton(
tooltip: tr('Delete'),
                      icon: const Icon(Icons.delete_outline_rounded, color: AppColors.error),
                      onPressed: () => deleteWithUndo(
                        context,
                        ref,
                        type: 'routine',
                        id: r.id,
                        title: r.title,
                        message: tr('Routine "{0}" deleted', [r.title]),
                        delete: (db) => db.deleteRoutine(r.id),
                      ),
                    ),
                  ],
                ),
              );
            },
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text(tr('Could not load data'))),
      ),
    );
  }

  void _showEditRoutineSheet(BuildContext context, WidgetRef ref, Routine routine) {
    showFormSheet<void>(context, RoutineSheet(routine: routine));
  }

  String _formatDays(String days) {
    final names = {1: tr('Mon'), 2: tr('Tue'), 3: tr('Wed'), 4: tr('Thu'), 5: tr('Fri'), 6: tr('Sat'), 7: tr('Sun')};
    return days.split(',').map((d) => names[int.tryParse(d)] ?? d).join(', ');
  }
}

// ────────────────── REUSABLE HELPER CHIPS ──────────────────

class _PriorityFilterTab extends StatelessWidget {
  final String label;
  final bool isActive;
  final VoidCallback onTap;
  final Color activeColor;

  const _PriorityFilterTab({
    required this.label,
    required this.isActive,
    required this.onTap,
    this.activeColor = AppColors.primary,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(vertical: 7),
          decoration: BoxDecoration(
            color: isActive
                ? (isDark ? activeColor.withValues(alpha: 0.2) : activeColor.withValues(alpha: 0.12))
                : theme.colorScheme.surfaceContainerHighest.withValues(alpha: isDark ? 0.25 : 0.35),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: isActive ? activeColor : theme.colorScheme.outline.withValues(alpha: 0.15),
              width: isActive ? 1.4 : 1.0,
            ),
          ),
          child: Center(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: isActive ? FontWeight.bold : FontWeight.w500,
                color: isActive ? activeColor : theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
