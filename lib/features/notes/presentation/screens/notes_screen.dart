import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_staggered_grid_view/flutter_staggered_grid_view.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_dimensions.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/database/app_database.dart';
import '../../../../core/database/database_provider.dart';
import '../../../../core/widgets/delete_with_undo.dart';
import '../../../../core/providers/activity_log_provider.dart';
import '../../data/notes_provider.dart';
import 'note_editor_screen.dart';
import 'note_preview_screen.dart';
import '../../../../core/l10n/tr.dart';

// View mode toggle
final noteViewModeProvider = StateProvider<bool>((ref) => false); // false=list, true=grid

// Note colors
const _noteColors = [
  Colors.transparent,
  Color(0xFFF28B82), Color(0xFFFBBC04), Color(0xFFFFF475), Color(0xFFCCFF90),
  Color(0xFFA7FFEB), Color(0xFFCBF0F8), Color(0xFFAECBFA), Color(0xFFD7AEFB),
  Color(0xFFFDCFE8), Color(0xFFE6C9A8), Color(0xFFE8EAED),
];

const _noteColorsDark = [
  Colors.transparent,
  Color(0xFF5C2B29), Color(0xFF614A19), Color(0xFF635D19), Color(0xFF345920),
  Color(0xFF16504B), Color(0xFF2D555E), Color(0xFF1E3A5F), Color(0xFF42275E),
  Color(0xFF5B2245), Color(0xFF442F19), Color(0xFF3C3F43),
];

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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final notesAsync = ref.watch(filteredNotesProvider);
    final foldersAsync = ref.watch(noteFoldersProvider);
    final activeFolder = ref.watch(noteFolderFilterProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(tr('Notes')),
        centerTitle: false,
        actions: [
          Consumer(
            builder: (context, ref, _) {
              final isGrid = ref.watch(noteViewModeProvider);
              return IconButton(
                icon: Icon(isGrid ? Icons.view_list_rounded : Icons.grid_view_rounded),
                tooltip: isGrid ? tr('List view') : tr('Grid view'),
                onPressed: () => ref.read(noteViewModeProvider.notifier).state = !isGrid,
              );
            },
          ),
        ],
      ),
      body: Column(
        children: [
            // Floating search bar (Keep-style)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: Container(
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
                  borderRadius: BorderRadius.circular(AppDimensions.radiusFull),
                ),
                child: TextField(
                  controller: _search,
                  onChanged: (v) => ref.read(noteSearchProvider.notifier).state = v,
                  decoration: InputDecoration(
                    hintText: tr('Search your notes'),
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: ref.watch(noteSearchProvider).isNotEmpty 
                      ? IconButton(
                          icon: const Icon(Icons.close_rounded),
                          tooltip: tr('Clear search'),
                          onPressed: () {
                            _search.clear();
                            ref.read(noteSearchProvider.notifier).state = '';
                            FocusScope.of(context).unfocus();
                          },
                        ) 
                      : null,
                    border: InputBorder.none,
                    filled: false,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  ),
                ),
              ),
            ),
            // Folder chips
            SizedBox(
              height: 48,
              child: foldersAsync.when(
                data: (folders) {
                  if (folders.isEmpty) return const SizedBox.shrink();
                  return ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                    physics: const BouncingScrollPhysics(),
                    children: [
                      _FolderChip(
                        label: tr('All'),
                        isActive: !folders.contains(activeFolder),
                        onTap: () => ref.read(noteFolderFilterProvider.notifier).state = null,
                      ),
                      ...folders.map((f) => Padding(
                        padding: const EdgeInsets.only(left: 8),
                        child: _FolderChip(
                          label: f,
                          isActive: activeFolder == f,
                          onTap: () => ref.read(noteFolderFilterProvider.notifier).state = f,
                        ),
                      )),
                    ],
                  );
                },
                loading: () => const SizedBox.shrink(),
                error: (_, __) => const SizedBox.shrink(),
              ),
            ),
            // Notes list
            Expanded(
              child: notesAsync.when(
                data: (allNotes) {
                  final notes = allNotes;
                  if (notes.isEmpty) return _emptyState(context, searching: _search.text.trim().isNotEmpty);

                  final isGrid = ref.watch(noteViewModeProvider);

                  if (isGrid) {
                    return MasonryGridView.count(
                      crossAxisCount: 2,
                      mainAxisSpacing: 10,
                      crossAxisSpacing: 10,
                      padding: const EdgeInsets.fromLTRB(12, 6, 12, 20),
                      itemCount: notes.length,
                      itemBuilder: (context, i) {
                        final note = notes[i];
                        final colors = isDark ? _noteColorsDark : _noteColors;
                        final bgColor = note.colorIndex < colors.length ? colors[note.colorIndex] : Colors.transparent;

                        return _NoteGridCard(
                          note: note,
                          backgroundColor: bgColor,
                          onTap: () => _openWithFadeSlide(
                            context,
                            NotePreviewScreen(note: note),
                          ),
                          onTogglePin: () {
                            ref.read(databaseProvider).toggleNotePin(note.id, !note.isPinned);
                            ref.read(activityLogProvider.notifier).log(
                              type: 'update',
                              entityType: 'note',
                              entityTitle: note.title,
                            );
                          },
                          onDelete: () => _deleteNote(context, ref, note),
                        ).animate().fadeIn(delay: (35 * i).ms, duration: 240.ms);
                      },
                    );
                  }

                  return ListView.separated(
                    padding: const EdgeInsets.fromLTRB(12, 6, 12, 20),
                    itemCount: notes.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (context, i) {
                      final note = notes[i];
                      final colors = isDark ? _noteColorsDark : _noteColors;
                      final bgColor = note.colorIndex < colors.length ? colors[note.colorIndex] : Colors.transparent;

                      return _NoteCard(
                        note: note,
                        backgroundColor: bgColor,
                        onTap: () => _openWithFadeSlide(
                          context,
                          NotePreviewScreen(note: note),
                        ),
                        onTogglePin: () {
                          ref.read(databaseProvider).toggleNotePin(note.id, !note.isPinned);
                          ref.read(activityLogProvider.notifier).log(
                            type: 'update',
                            entityType: 'note',
                            entityTitle: note.title,
                          );
                        },
                        onDelete: () => _deleteNote(context, ref, note),
                      ).animate().fadeIn(delay: (35 * i).ms, duration: 240.ms);
                    },
                  );
                },
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) => Center(
                    child: Padding(
                  padding: const EdgeInsets.all(32),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.error_outline_rounded, size: 48,
                          color: Theme.of(context).colorScheme.error),
                      const SizedBox(height: 12),
                      Text(tr('Could not load notes')),
                    ],
                  ),
                )),
              ),
            ),
          ],
      ),
      floatingActionButton: FloatingActionButton(
        heroTag: 'notes_fab',
        tooltip: tr('New note'),
        onPressed: () => _openWithFadeSlide(context, NoteEditorScreen(folder: activeFolder)),
        backgroundColor: theme.colorScheme.primaryContainer,
        elevation: 4,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: Icon(Icons.add_rounded, color: theme.colorScheme.onPrimaryContainer, size: 32),
      ),
    );
  }

  Future<void> _openWithFadeSlide(BuildContext context, Widget page) {
    return Navigator.of(context).push(
      PageRouteBuilder<void>(
        pageBuilder: (_, animation, __) => FadeTransition(
          opacity: animation,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0.0, 0.04),
              end: Offset.zero,
            ).animate(CurvedAnimation(parent: animation, curve: Curves.easeOutCubic)),
            child: page,
          ),
        ),
        transitionDuration: const Duration(milliseconds: 260),
      ),
    );
  }

  void _deleteNote(BuildContext context, WidgetRef ref, Note note) => deleteWithUndo(
        context,
        ref,
        type: 'note',
        id: note.id,
        title: note.title,
        message: tr('Note deleted'),
        delete: (db) => db.deleteNote(note.id),
      );

  Widget _emptyState(BuildContext context, {required bool searching}) {
    final theme = Theme.of(context);
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.lightbulb_outline_rounded, size: 80, color: theme.colorScheme.surfaceContainerHighest),
          const SizedBox(height: 20),
          Text(searching ? tr('No notes match') : tr('Notes you add appear here'), style: AppTypography.headingSmall.copyWith(color: theme.colorScheme.onSurfaceVariant)),
        ],
      ),
    );
  }
}

// ==================== NOTE CARD ====================
class _NoteCard extends StatelessWidget {
  final Note note;
  final Color backgroundColor;
  final VoidCallback onTap;
  final VoidCallback onTogglePin;
  final VoidCallback onDelete;

  const _NoteCard({
    required this.note,
    required this.backgroundColor,
    required this.onTap,
    required this.onTogglePin,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isDefaultColor = backgroundColor == Colors.transparent;
    final tileBg = isDefaultColor
        ? Colors.transparent
        : backgroundColor.withValues(alpha: isDark ? 0.35 : 0.25);
    final titleText = note.title.trim().isEmpty ? tr('Untitled note') : note.title.trim();
    final titleColor = isDefaultColor
        ? theme.colorScheme.onSurface
        : (isDark ? Colors.white : Colors.black87);

    return InkWell(
      onTap: onTap,
      onLongPress: () => _showOptions(context),
      borderRadius: BorderRadius.circular(10),
      child: Container(
        decoration: BoxDecoration(
          color: tileBg,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: theme.colorScheme.outline.withValues(alpha: 0.2),
            width: 0.8,
          ),
        ),
        padding: const EdgeInsets.fromLTRB(14, 8, 6, 8),
        child: Row(
          children: [
            Expanded(
              child: Text(
                titleText,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.noteTitle.copyWith(
                  color: titleColor,
                  fontSize: 16,
                  height: 1.2,
                ),
              ),
            ),
            IconButton(
              visualDensity: VisualDensity.compact,
              icon: Icon(
                note.isPinned ? Icons.push_pin_rounded : Icons.push_pin_outlined,
                size: 18,
                color: note.isPinned ? theme.colorScheme.primary : (isDefaultColor ? theme.colorScheme.onSurfaceVariant : (isDark ? Colors.white70 : Colors.black54)),
              ),
              tooltip: note.isPinned ? tr('Unpin') : tr('Pin'),
              onPressed: onTogglePin,
            ),
          ],
        ),
      ),
    );
  }

  void _showOptions(BuildContext context) {
    showModalBottomSheet(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: Icon(note.isPinned ? Icons.push_pin_outlined : Icons.push_pin_rounded),
              title: Text(note.isPinned ? tr('Unpin note') : tr('Pin note')),
              onTap: () { Navigator.pop(ctx); onTogglePin(); },
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline_rounded, color: AppColors.error),
              title: Text(tr('Delete note'), style: TextStyle(color: AppColors.error)),
              onTap: () { Navigator.pop(ctx); onDelete(); },
            ),
          ],
        ),
      ),
    );
  }
}

// ==================== NOTE GRID CARD ====================
class _NoteGridCard extends StatelessWidget {
  final Note note;
  final Color backgroundColor;
  final VoidCallback onTap;
  final VoidCallback onTogglePin;
  final VoidCallback onDelete;

  const _NoteGridCard({
    required this.note,
    required this.backgroundColor,
    required this.onTap,
    required this.onTogglePin,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isDefaultColor = backgroundColor == Colors.transparent;
    final tileBg = isDefaultColor
        ? theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.3)
        : backgroundColor.withValues(alpha: isDark ? 0.35 : 0.25);
    final titleText = note.title.trim().isEmpty ? tr('Untitled note') : note.title.trim();
    final contentPreview = note.content.trim();
    final titleColor = isDefaultColor
        ? theme.colorScheme.onSurface
        : (isDark ? Colors.white : Colors.black87);
    final contentColor = isDefaultColor
        ? theme.colorScheme.onSurfaceVariant
        : (isDark ? Colors.white70 : Colors.black54);

    return InkWell(
      onTap: onTap,
      onLongPress: () => _showOptions(context),
      borderRadius: BorderRadius.circular(12),
      child: Container(
        decoration: BoxDecoration(
          color: tileBg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isDefaultColor
                ? theme.colorScheme.outline.withValues(alpha: 0.15)
                : backgroundColor.withValues(alpha: 0.4),
            width: 0.8,
          ),
        ),
        padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            // Title row with pin
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    titleText,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.noteTitle.copyWith(
                      color: titleColor,
                      fontSize: 15,
                      height: 1.3,
                    ),
                  ),
                ),
                if (note.isPinned)
                  Padding(
                    padding: const EdgeInsets.only(left: 4),
                    child: Icon(
                      Icons.push_pin_rounded,
                      size: 16,
                      color: note.isPinned ? theme.colorScheme.primary : contentColor,
                    ),
                  ),
              ],
            ),
            // Content preview
            if (contentPreview.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                contentPreview,
                maxLines: 5,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.bodySmall.copyWith(
                  color: contentColor,
                  height: 1.5,
                  fontSize: 13,
                ),
              ),
            ],
            // Spacer to push actions to bottom
            const SizedBox(height: 4),
          ],
        ),
      ),
    );
  }

  void _showOptions(BuildContext context) {
    showModalBottomSheet(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: Icon(note.isPinned ? Icons.push_pin_outlined : Icons.push_pin_rounded),
              title: Text(note.isPinned ? tr('Unpin note') : tr('Pin note')),
              onTap: () { Navigator.pop(ctx); onTogglePin(); },
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline_rounded, color: AppColors.error),
              title: Text(tr('Delete note'), style: TextStyle(color: AppColors.error)),
              onTap: () { Navigator.pop(ctx); onDelete(); },
            ),
          ],
        ),
      ),
    );
  }
}

class _FolderChip extends StatelessWidget {
  final String label;
  final bool isActive;
  final VoidCallback onTap;
  const _FolderChip({required this.label, required this.isActive, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: isActive ? theme.colorScheme.secondaryContainer : Colors.transparent,
          borderRadius: BorderRadius.circular(AppDimensions.radiusFull),
          border: Border.all(
            color: isActive ? Colors.transparent : theme.colorScheme.outline.withValues(alpha: 0.5),
          ),
        ),
        child: Text(
          label,
          style: AppTypography.labelMedium.copyWith(
            color: isActive ? theme.colorScheme.onSecondaryContainer : theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

