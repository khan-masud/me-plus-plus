import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart' hide Column;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/database/app_database.dart';
import '../../../../core/database/database_provider.dart';
import '../../../../core/providers/activity_log_provider.dart';
import '../../data/notes_provider.dart';
import 'note_version_history_screen.dart';
import '../../../../core/l10n/tr.dart';

class NoteEditorScreen extends ConsumerStatefulWidget {
  final Note? note;
  final String? initialContent;
  final String? folder;
  const NoteEditorScreen({super.key, this.note, this.initialContent, this.folder});

  @override
  ConsumerState<NoteEditorScreen> createState() => _NoteEditorScreenState();
}

class _NoteEditorScreenState extends ConsumerState<NoteEditorScreen> with WidgetsBindingObserver {
  late TextEditingController _titleCtrl;
  late TextEditingController _contentCtrl;
  late FocusNode _contentFocus;
  late FocusNode _titleFocus;
  String? _folder;
  int _colorIndex = 0;
  bool _isPinned = false;
  bool _hasChanges = false;

  late final AppDatabase _db;
  late final ActivityLogNotifier _log;
  late int? _noteId = widget.note?.id;
  String _lastText = '';
  Timer? _autosave;
  Future<void> _pendingSave = Future.value();
  bool _keptOldVersion = false;
  bool _didSave = false;

  @override
  void initState() {
    super.initState();
    _titleCtrl = TextEditingController(text: widget.note?.title ?? '');
    _contentCtrl = TextEditingController(text: widget.note?.content ?? widget.initialContent ?? '');
    _db = ref.read(databaseProvider);
    _log = ref.read(activityLogProvider.notifier);
    WidgetsBinding.instance.addObserver(this);
    _lastText = '${_titleCtrl.text}\n${_contentCtrl.text}';
    _contentFocus = FocusNode();
    _titleFocus = FocusNode();
    _folder = widget.note?.folder ?? widget.folder;
    _colorIndex = widget.note?.colorIndex ?? 0;
    _isPinned = widget.note?.isPinned ?? false;

    _titleCtrl.addListener(_onTextChanged);
    _contentCtrl.addListener(_onTextChanged);
    _titleFocus.addListener(_onFocusChanged);
    _contentFocus.addListener(_onFocusChanged);
    if (widget.initialContent != null) _changed();
  }

  void _onTextChanged() {
    // Moving the cursor notifies as well.
    final text = '${_titleCtrl.text}\n${_contentCtrl.text}';
    if (text == _lastText) return;
    _lastText = text;
    _changed();
  }

  void _changed() {
    _hasChanges = true;
    _autosave?.cancel();
    _autosave = Timer(const Duration(seconds: 2), _persist);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) _persist();
  }

  void _onFocusChanged() {
    if (!mounted) return;
    setState(() {});
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _autosave?.cancel();
    _titleCtrl.dispose();
    _contentCtrl.dispose();
    _contentFocus.dispose();
    _titleFocus.dispose();
    super.dispose();
  }

  String _plainTextFromMarkdown(String markdown) {
    return markdown
        .replaceAll(RegExp(r'!\[[^\]]*\]\([^\)]+\)'), ' ')
        .replaceAllMapped(RegExp(r'\[([^\]]+)\]\([^\)]+\)'), (m) => m[1]!)
        .replaceAll(RegExp(r'^\s*#{1,6}\s*', multiLine: true), '')
        .replaceAll(RegExp(r'^\s*>\s?', multiLine: true), '')
        .replaceAll(RegExp(r'^\s*[-*+]\s+\[( |x)\]\s*', multiLine: true), '')
        .replaceAll(RegExp(r'^\s*[-*+]\s+', multiLine: true), '')
        .replaceAll(RegExp(r'^\s*\d+\.\s+', multiLine: true), '')
        .replaceAll(RegExp(r'(\*\*|__|\*|_|~~|`{1,3})'), '')
        .replaceAll('|', ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  /// Writes the current text. Calls are queued, so a new note is inserted once
  /// and every later call updates it.
  Future<void> _persist() => _pendingSave = _pendingSave.then((_) => _write());

  Future<void> _write() async {
    _autosave?.cancel();
    if (!_hasChanges) return;
    final content = _contentCtrl.text;
    final title = _titleFor(_titleCtrl.text.trim(), content);
    if (title == null && _noteId == null) return;
    _hasChanges = false;

    final now = DateTime.now();
    final entry = NotesCompanion(
      title: Value(title ?? 'Untitled'),
      content: Value(content),
      folder: Value(_folder),
      colorIndex: Value(_colorIndex),
      isPinned: Value(_isPinned),
      updatedAt: Value(now),
    );
    final id = _noteId;
    if (id == null) {
      _noteId = await _db.addNote(entry.copyWith(createdAt: Value(now)));
    } else {
      final original = widget.note;
      // One earlier version per visit, not one per autosave.
      if (original != null &&
          !_keptOldVersion &&
          (original.title != entry.title.value || original.content != content)) {
        _keptOldVersion = true;
        await _db.addNoteVersion(NoteVersionsCompanion.insert(
          noteId: original.id,
          title: original.title,
          content: Value(original.content),
          createdAt: original.updatedAt,
        ));
      }
      await _db.updateNote(entry.copyWith(id: Value(id)));
    }
    _didSave = true;
  }

  /// The title typed, or the beginning of the text. Null for an empty note.
  String? _titleFor(String typed, String content) {
    if (typed.isNotEmpty) return typed.length > 500 ? typed.substring(0, 500) : typed;
    if (content.trim().isEmpty) return null;
    final plain = _plainTextFromMarkdown(content);
    if (plain.isEmpty) return 'Untitled';
    return plain.length > 40 ? '${plain.characters.take(40).toString().trim()}...' : plain;
  }

  Future<void> _finish() async {
    await _persist();
    if (!_didSave) return;
    _log.log(
      type: widget.note == null ? 'add' : 'update',
      entityType: 'note',
      entityTitle: _titleFor(_titleCtrl.text.trim(), _contentCtrl.text) ?? 'Untitled',
    );
  }

  Future<void> _showVersions() async {
    await _persist();
    final before = await _db.getNote(_noteId!);
    if (!mounted || before == null) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => NoteVersionHistoryScreen(note: before)),
    );
    final after = await _db.getNote(before.id);
    if (!mounted || after == null || (after.title == before.title && after.content == before.content)) return;
    // A version was restored; without this the old text would be saved again.
    _lastText = '${after.title}\n${after.content}';
    _titleCtrl.text = after.title;
    _contentCtrl.text = after.content;
    _autosave?.cancel();
    _hasChanges = false;
  }

  // Formatting helpers
  void _insertAtCursor(String snippet, {int? cursorOffset}) {
    final text = _contentCtrl.text;
    final selection = _contentCtrl.selection;

    if (selection.start == -1 || selection.end == -1) {
      final newText = '$text$snippet';
      _contentCtrl.text = newText;
      _contentCtrl.selection = TextSelection.collapsed(
        offset: cursorOffset == null
            ? newText.length
            : (newText.length - snippet.length + cursorOffset).clamp(0, newText.length),
      );
      _contentFocus.requestFocus();
      return;
    }

    final start = selection.start;
    final end = selection.end;
    final newText = text.replaceRange(start, end, snippet);
    _contentCtrl.text = newText;

    final nextOffset = cursorOffset == null
        ? start + snippet.length
        : (start + cursorOffset).clamp(0, newText.length);
    _contentCtrl.selection = TextSelection.collapsed(offset: nextOffset);
    _contentFocus.requestFocus();
  }

  void _toggleWrap(String wrapWith) {
    _toggleWrapPair(wrapWith, wrapWith);
  }

  void _toggleWrapPair(String prefix, String suffix) {
    final text = _contentCtrl.text;
    final selection = _contentCtrl.selection;

    if (selection.start == -1) {
      _contentCtrl.text = '$text$prefix$suffix';
      _contentCtrl.selection =
          TextSelection.collapsed(offset: _contentCtrl.text.length - suffix.length);
    } else {
      final start = selection.start;
      final end = selection.end;
      final selectedText = text.substring(start, end);

      // If already wrapped, remove it. Otherwise add it.
      if (start >= prefix.length &&
          end <= text.length - suffix.length &&
          text.substring(start - prefix.length, start) == prefix &&
          text.substring(end, end + suffix.length) == suffix) {
        // Remove wrap
        final newText =
            text.replaceRange(start - prefix.length, end + suffix.length, selectedText);
        _contentCtrl.text = newText;
        _contentCtrl.selection = TextSelection(
          baseOffset: start - prefix.length,
          extentOffset: end - prefix.length,
        );
      } else {
        // Add wrap
        final newText = text.replaceRange(start, end, '$prefix$selectedText$suffix');
        _contentCtrl.text = newText;
        _contentCtrl.selection = TextSelection(
          baseOffset: start + prefix.length,
          extentOffset: end + prefix.length,
        );
      }
    }
    _contentFocus.requestFocus();
  }

  void _toggleLinePrefix(String prefix) {
    final text = _contentCtrl.text;
    final selection = _contentCtrl.selection;
    
    // Find boundaries of the current line
    int cursor = selection.baseOffset == -1 ? text.length : selection.baseOffset;
    
    int lineStart = cursor;
    while (lineStart > 0 && text[lineStart - 1] != '\n') {
      lineStart--;
    }
    
    int lineEnd = cursor;
    while (lineEnd < text.length && text[lineEnd] != '\n') {
      lineEnd++;
    }
    
    final currentLine = text.substring(lineStart, lineEnd);
    
    String newText;
    int cursorOffset = 0;
    
    if (currentLine.startsWith(prefix)) {
      // Remove prefix
      newText = text.replaceRange(lineStart, lineStart + prefix.length, '');
      cursorOffset = -prefix.length;
    } else {
      // Remove other prefixes if exist to switch lists cleanly
      final RegExp otherPrefixes = RegExp(
        r'^(?:\s*- \[ \]\s|\s*- \[x\]\s|\s*-\s|\s*\d+\.\s|\s*>\s|\s*#{1,6}\s)',
      );
      final match = otherPrefixes.firstMatch(currentLine);
      
      if (match != null) {
         // Replace existing prefix
         final existingPrefix = match.group(0)!;
         final lineWithoutPrefix = currentLine.substring(existingPrefix.length);
         newText = text.replaceRange(lineStart, lineEnd, '$prefix$lineWithoutPrefix');
         cursorOffset = prefix.length - existingPrefix.length;
      } else {
         // Add new prefix
         newText = text.replaceRange(lineStart, lineStart, prefix);
         cursorOffset = prefix.length;
      }
    }
    
    _contentCtrl.text = newText;
    int newCursorPos = (cursor + cursorOffset).clamp(0, newText.length);
    _contentCtrl.selection = TextSelection.collapsed(offset: newCursorPos);
    _contentFocus.requestFocus();
  }

  void _insertHeading(int level) {
    _toggleLinePrefix('${'#' * level} ');
  }

  void _insertQuote() {
    _toggleLinePrefix('> ');
  }

  void _insertNumberedList() {
    _toggleLinePrefix('1. ');
  }

  void _insertHorizontalRule() {
    _insertAtCursor('\n---\n');
  }

  void _insertToggleList() {
    const template = '\n:::toggle Toggle title\nAdd collapsible content here\n:::\n';
    _insertAtCursor(template);
  }

  void _insertInlineCode() {
    _toggleWrap('`');
  }

  void _wrapSelectionWithTags(String openTag, String closeTag, {String fallback = 'text'}) {
    final text = _contentCtrl.text;
    final selection = _contentCtrl.selection;

    if (selection.start < 0 || selection.end < 0 || selection.start > selection.end) {
      _insertAtCursor('$openTag$fallback$closeTag');
      return;
    }

    final start = selection.start;
    final end = selection.end;
    final selected = start == end ? fallback : text.substring(start, end);
    final replacement = '$openTag$selected$closeTag';
    final newText = text.replaceRange(start, end, replacement);
    _contentCtrl.text = newText;
    _contentCtrl.selection = TextSelection(
      baseOffset: start + openTag.length,
      extentOffset: start + openTag.length + selected.length,
    );
    _contentFocus.requestFocus();
  }

  Future<void> _showTextColorPicker() async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final palette = isDark
        ? <String>[
            '#FFFFFF', '#FF8A80', '#82B1FF', '#B9F6CA', '#FFE57F', '#EA80FC', '#84FFFF', '#D7CCC8'
          ]
        : <String>[
            '#111111', '#D32F2F', '#1976D2', '#2E7D32', '#F57C00', '#6A1B9A', '#00838F', '#5D4037'
          ];
    final picked = await _pickColorHex(palette, title: tr('Text Color'));
    if (picked == null) return;
    _wrapSelectionWithTags('[color=$picked]', '[/color]');
  }

  Future<void> _showBackgroundColorPicker() async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final palette = isDark
        ? <String>[
            '#5D4037', '#B71C1C', '#0D47A1', '#1B5E20', '#E65100', '#4A148C', '#006064', '#37474F'
          ]
        : <String>[
            '#FFF59D', '#FFCCBC', '#C8E6C9', '#B3E5FC', '#D1C4E9', '#F8BBD0', '#CFD8DC', '#FFE0B2'
          ];
    final picked = await _pickColorHex(palette, title: tr('Highlight Color'));
    if (picked == null) return;
    _wrapSelectionWithTags('[bg=$picked]', '[/bg]');
  }

  Future<String?> _pickColorHex(List<String> palette, {required String title}) {
    return showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: AppTypography.headingSmall),
              const SizedBox(height: 12),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: palette.map((hex) {
                  final color = Color(0xFF000000 | int.parse(hex.substring(1), radix: 16));
                  return GestureDetector(
                    onTap: () => Navigator.of(ctx).pop(hex),
                    child: Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: color,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Theme.of(ctx).colorScheme.outline.withValues(alpha: 0.4)),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _insertCodeBlock() {
    const snippet = '\n```dart\n// your code\n```\n';
    _insertAtCursor(snippet, cursorOffset: 9);
  }

  Future<void> _insertLink() async {
    final selection = _contentCtrl.selection;
    final text = _contentCtrl.text;

    String selectedText = tr('Link text');
    if (selection.start >= 0 &&
        selection.end >= 0 &&
        selection.start < selection.end &&
        selection.end <= text.length) {
      selectedText = text.substring(selection.start, selection.end).trim();
      if (selectedText.isEmpty) {
        selectedText = tr('Link text');
      }
    }

    final labelCtrl = TextEditingController(text: selectedText);
    final urlCtrl = TextEditingController(text: 'https://');

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('Insert Link')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: labelCtrl,
              decoration: InputDecoration(labelText: tr('Text')),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: urlCtrl,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(labelText: 'URL'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(tr('Cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(tr('Insert')),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    final label = labelCtrl.text.trim().isEmpty ? tr('Link text') : labelCtrl.text.trim();
    final url = urlCtrl.text.trim();
    if (url.isEmpty) return;

    _insertAtCursor('[$label]($url)');
  }

  void _toggleChecklistStateOnCurrentLine() {
    final text = _contentCtrl.text;
    final selection = _contentCtrl.selection;
    int cursor = selection.baseOffset == -1 ? text.length : selection.baseOffset;

    int lineStart = cursor;
    while (lineStart > 0 && text[lineStart - 1] != '\n') {
      lineStart--;
    }

    int lineEnd = cursor;
    while (lineEnd < text.length && text[lineEnd] != '\n') {
      lineEnd++;
    }

    final currentLine = text.substring(lineStart, lineEnd);
    final match = RegExp(r'^(\s*)- \[( |x)\]\s(.*)$').firstMatch(currentLine);

    String newLine;
    if (match == null) {
      final trimmed = currentLine.trim();
      newLine = '- [ ] ${trimmed.isEmpty ? tr('Task') : trimmed}';
    } else {
      final indent = match.group(1) ?? '';
      final state = match.group(2) ?? ' ';
      final body = match.group(3) ?? '';
      final nextState = state == 'x' ? ' ' : 'x';
      newLine = '$indent- [$nextState] $body';
    }

    final updated = text.replaceRange(lineStart, lineEnd, newLine);
    _contentCtrl.text = updated;
    _contentCtrl.selection = TextSelection.collapsed(
      offset: (lineStart + newLine.length).clamp(0, updated.length),
    );
    _contentFocus.requestFocus();
  }

  void _insertTable() {
    const tableTemplate =
        '\n| Column 1 | Column 2 | Column 3 |\n| --- | --- | --- |\n| Data | Data | Data |\n';
    _insertAtCursor(tableTemplate);
  }

  Future<void> _insertImage() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: Text(tr('Pick from gallery')),
              onTap: () => Navigator.of(ctx).pop(ImageSource.gallery),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: Text(tr('Take photo')),
              onTap: () => Navigator.of(ctx).pop(ImageSource.camera),
            ),
          ],
        ),
      ),
    );

    if (source == null) return;

    try {
      final picker = ImagePicker();
      final picked = await picker.pickImage(
        source: source,
        imageQuality: 85,
        maxWidth: 1800,
      );
      if (picked == null) return;

      final appDir = await getApplicationDocumentsDirectory();
      final imageDir = Directory(p.join(appDir.path, 'note_images'));
      if (!imageDir.existsSync()) {
        await imageDir.create(recursive: true);
      }

      final ext = p.extension(picked.path).trim().isEmpty
          ? '.jpg'
          : p.extension(picked.path).toLowerCase();
      final fileName = 'note_image_${DateTime.now().millisecondsSinceEpoch}$ext';
      final savedPath = p.join(imageDir.path, fileName);
        final bytes = await picked.readAsBytes();
        await File(savedPath).writeAsBytes(bytes, flush: true);

        final imageUri = Uri.file(savedPath).toString();
        _insertAtCursor('\n![Image]($imageUri)\n');
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(tr('Failed to add image'))),
      );
    }
  }

  void _showBlockPicker() {
    final actions = <({IconData icon, String title, VoidCallback onTap})>[
      (
        icon: Icons.title_rounded,
        title: tr('Heading 1'),
        onTap: () => _insertHeading(1),
      ),
      (
        icon: Icons.title_outlined,
        title: tr('Heading 2'),
        onTap: () => _insertHeading(2),
      ),
      (
        icon: Icons.text_fields_rounded,
        title: tr('Heading 3'),
        onTap: () => _insertHeading(3),
      ),
      (
        icon: Icons.check_box_outlined,
        title: tr('Todo list'),
        onTap: () => _toggleLinePrefix('- [ ] '),
      ),
      (
        icon: Icons.task_alt_rounded,
        title: tr('Toggle task checked/unchecked'),
        onTap: _toggleChecklistStateOnCurrentLine,
      ),
      (
        icon: Icons.format_list_bulleted_rounded,
        title: tr('Bullet list'),
        onTap: () => _toggleLinePrefix('- '),
      ),
      (
        icon: Icons.format_list_numbered_rounded,
        title: tr('Numbered list'),
        onTap: _insertNumberedList,
      ),
      (
        icon: Icons.format_quote_rounded,
        title: tr('Quote'),
        onTap: _insertQuote,
      ),
      (
        icon: Icons.horizontal_rule_rounded,
        title: tr('Divider'),
        onTap: _insertHorizontalRule,
      ),
      (
        icon: Icons.table_chart_outlined,
        title: tr('Table'),
        onTap: _insertTable,
      ),
      (
        icon: Icons.link_rounded,
        title: tr('URL Link'),
        onTap: _insertLink,
      ),
      (
        icon: Icons.format_color_text_rounded,
        title: tr('Text color'),
        onTap: _showTextColorPicker,
      ),
      (
        icon: Icons.format_color_fill_rounded,
        title: tr('Text background'),
        onTap: _showBackgroundColorPicker,
      ),
      (
        icon: Icons.code_rounded,
        title: tr('Code block'),
        onTap: _insertCodeBlock,
      ),
      (
        icon: Icons.expand_rounded,
        title: tr('Toggle list'),
        onTap: _insertToggleList,
      ),
      (
        icon: Icons.image_outlined,
        title: tr('Image'),
        onTap: () {
          _insertImage();
        },
      ),
    ];

    showModalBottomSheet(
      context: context,
      builder: (ctx) => SafeArea(
        child: ListView.separated(
          shrinkWrap: true,
          itemCount: actions.length,
          separatorBuilder: (_, __) => const Divider(height: 1),
          itemBuilder: (context, index) {
            final action = actions[index];
            return ListTile(
              leading: Icon(action.icon),
              title: Text(action.title),
              onTap: () {
                Navigator.of(ctx).pop();
                action.onTap();
              },
            );
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final colors = isDark ? _noteColorsDark : _noteColors;
    final bgColor = _colorIndex < colors.length ? colors[_colorIndex] : Colors.transparent;
    final isDefaultColor = bgColor == Colors.transparent;
    final effectiveBg = isDefaultColor ? theme.scaffoldBackgroundColor : bgColor;

    final textColor = isDefaultColor
        ? theme.colorScheme.onSurface
        : (isDark ? Colors.white : const Color(0xFF1E2430));

    final hintColor = isDefaultColor
        ? theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.6)
        : (isDark ? Colors.white.withValues(alpha: 0.45) : const Color(0xFF1E2430).withValues(alpha: 0.45));

    final subtextColor = isDefaultColor
        ? theme.colorScheme.onSurfaceVariant
        : (isDark ? Colors.white70 : const Color(0xFF1E2430).withValues(alpha: 0.7));

    return PopScope(
      canPop: true,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) _finish();
      },
      child: Scaffold(
        backgroundColor: effectiveBg,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          leading: IconButton(
tooltip: tr('Back'),
            icon: Icon(Icons.arrow_back_rounded, color: textColor),
            onPressed: () => Navigator.pop(context),
          ),
          actions: [
            if (widget.note != null)
              IconButton(
                icon: Icon(Icons.history_rounded, color: textColor),
                tooltip: tr('Version history'),
                onPressed: _showVersions,
              ),
            IconButton(
              icon: Icon(
                _isPinned ? Icons.push_pin_rounded : Icons.push_pin_outlined,
                color: _isPinned ? theme.colorScheme.primary : textColor,
              ),
              tooltip: _isPinned ? tr('Unpin') : tr('Pin'),
              onPressed: () => setState(() {
                _isPinned = !_isPinned;
                _changed();
              }),
            ),
          ],
        ),
        body: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 100),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      controller: _titleCtrl,
                      focusNode: _titleFocus,
                      cursorColor: theme.colorScheme.primary,
                      style: AppTypography.noteTitle.copyWith(
                        color: textColor,
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                        height: 1.3,
                      ),
                      decoration: InputDecoration(
                        hintText: tr('Title'),
                        hintStyle: AppTypography.noteTitle.copyWith(
                          color: hintColor,
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                          height: 1.3,
                        ),
                        filled: false,
                        fillColor: Colors.transparent,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        disabledBorder: InputBorder.none,
                        contentPadding: const EdgeInsets.symmetric(vertical: 6),
                        isDense: true,
                      ),
                      maxLines: null,
                      textCapitalization: TextCapitalization.sentences,
                    ),
                    if (_folder != null) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: isDefaultColor
                              ? theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.5)
                              : (isDark ? Colors.white.withValues(alpha: 0.15) : Colors.black.withValues(alpha: 0.08)),
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.folder_outlined, size: 13, color: subtextColor),
                            const SizedBox(width: 4),
                            Text(
                              _folder!,
                              style: AppTypography.labelSmall.copyWith(color: subtextColor),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    TextField(
                      controller: _contentCtrl,
                      focusNode: _contentFocus,
                      autofocus: widget.note == null,
                      cursorColor: theme.colorScheme.primary,
                      style: AppTypography.noteContent.copyWith(
                        color: textColor,
                        fontSize: 16,
                        height: 1.6,
                      ),
                      decoration: InputDecoration(
                        hintText: tr('Write your note...'),
                        hintStyle: AppTypography.noteContent.copyWith(
                          color: hintColor,
                          fontSize: 16,
                          height: 1.6,
                        ),
                        filled: false,
                        fillColor: Colors.transparent,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        disabledBorder: InputBorder.none,
                        contentPadding: EdgeInsets.zero,
                      ),
                      maxLines: null,
                      textCapitalization: TextCapitalization.sentences,
                    ),
                  ],
                ),
              ),
            ),
            // Bottom Toolbar (Google Keep style)
            Container(
              decoration: BoxDecoration(
                color: isDefaultColor
                    ? theme.scaffoldBackgroundColor
                    : effectiveBg,
                border: Border(
                  top: BorderSide(
                    color: isDefaultColor
                        ? theme.colorScheme.outline.withValues(alpha: 0.15)
                        : (isDark ? Colors.white.withValues(alpha: 0.12) : Colors.black.withValues(alpha: 0.08)),
                    width: 1,
                  ),
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.05),
                    blurRadius: 10,
                    offset: const Offset(0, -2),
                  )
                ],
              ),
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        // Add formatting
                        IconButton(
                          icon: Icon(Icons.add_circle_outline_rounded, color: textColor.withValues(alpha: 0.85)),
                          tooltip: tr('Add block'),
                          onPressed: _showBlockPicker,
                        ),
                        IconButton(
                          icon: Icon(Icons.check_box_outlined, color: textColor.withValues(alpha: 0.85)),
                          tooltip: tr('Checkbox'),
                          onPressed: () => _toggleLinePrefix('- [ ] '),
                        ),
                        IconButton(
                          icon: Icon(Icons.task_alt_rounded, color: textColor.withValues(alpha: 0.85)),
                          tooltip: tr('Toggle checked state'),
                          onPressed: _toggleChecklistStateOnCurrentLine,
                        ),
                        IconButton(
                          icon: Icon(Icons.format_list_bulleted_rounded, color: textColor.withValues(alpha: 0.85)),
                          tooltip: tr('Bullet List'),
                          onPressed: () => _toggleLinePrefix('- '),
                        ),
                        IconButton(
                          icon: Icon(Icons.format_list_numbered_rounded, color: textColor.withValues(alpha: 0.85)),
                          tooltip: tr('Numbered List'),
                          onPressed: _insertNumberedList,
                        ),
                        IconButton(
                          icon: Icon(Icons.format_bold_rounded, color: textColor.withValues(alpha: 0.85)),
                          tooltip: tr('Bold'),
                          onPressed: () => _toggleWrap('**'),
                        ),
                        IconButton(
                          icon: Icon(Icons.format_italic_rounded, color: textColor.withValues(alpha: 0.85)),
                          tooltip: tr('Italic'),
                          onPressed: () => _toggleWrap('*'),
                        ),
                        IconButton(
                          icon: Icon(Icons.format_strikethrough_rounded, color: textColor.withValues(alpha: 0.85)),
                          tooltip: tr('Strikethrough'),
                          onPressed: () => _toggleWrap('~~'),
                        ),
                        IconButton(
                          icon: Icon(Icons.title_rounded, color: textColor.withValues(alpha: 0.85)),
                          tooltip: tr('Heading 1'),
                          onPressed: () => _insertHeading(1),
                        ),
                        IconButton(
                          icon: Icon(Icons.format_quote_rounded, color: textColor.withValues(alpha: 0.85)),
                          tooltip: tr('Quote'),
                          onPressed: _insertQuote,
                        ),
                        IconButton(
                          icon: Icon(Icons.horizontal_rule_rounded, color: textColor.withValues(alpha: 0.85)),
                          tooltip: tr('Divider'),
                          onPressed: _insertHorizontalRule,
                        ),
                        IconButton(
                          icon: Icon(Icons.link_rounded, color: textColor.withValues(alpha: 0.85)),
                          tooltip: tr('Insert URL'),
                          onPressed: _insertLink,
                        ),
                        IconButton(
                          icon: Icon(Icons.format_color_text_rounded, color: textColor.withValues(alpha: 0.85)),
                          tooltip: tr('Text color'),
                          onPressed: _showTextColorPicker,
                        ),
                        IconButton(
                          icon: Icon(Icons.format_color_fill_rounded, color: textColor.withValues(alpha: 0.85)),
                          tooltip: tr('Text background'),
                          onPressed: _showBackgroundColorPicker,
                        ),
                        IconButton(
                          icon: Icon(Icons.code_rounded, color: textColor.withValues(alpha: 0.85)),
                          tooltip: tr('Code block'),
                          onPressed: _insertCodeBlock,
                        ),
                        IconButton(
                          icon: Icon(Icons.code_off_rounded, color: textColor.withValues(alpha: 0.85)),
                          tooltip: tr('Inline code'),
                          onPressed: _insertInlineCode,
                        ),
                        IconButton(
                          icon: Icon(Icons.expand_rounded, color: textColor.withValues(alpha: 0.85)),
                          tooltip: tr('Toggle list'),
                          onPressed: _insertToggleList,
                        ),
                        IconButton(
                          icon: Icon(Icons.table_chart_outlined, color: textColor.withValues(alpha: 0.85)),
                          tooltip: tr('Table'),
                          onPressed: _insertTable,
                        ),
                        IconButton(
                          icon: Icon(Icons.image_outlined, color: textColor.withValues(alpha: 0.85)),
                          tooltip: tr('Image'),
                          onPressed: _insertImage,
                        ),
                        IconButton(
                          icon: Icon(Icons.palette_outlined, color: textColor.withValues(alpha: 0.85)),
                          tooltip: tr('Color'),
                          onPressed: _showColorPicker,
                        ),
                        Container(
                          margin: const EdgeInsets.symmetric(horizontal: 8),
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color: isDefaultColor
                                ? theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.45)
                                : (isDark ? Colors.white.withValues(alpha: 0.15) : Colors.black.withValues(alpha: 0.08)),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            _folder ?? tr('No folder'),
                            style: AppTypography.labelSmall.copyWith(color: subtextColor),
                          ),
                        ),
                        IconButton(
                          icon: Icon(Icons.folder_outlined, color: textColor.withValues(alpha: 0.85)),
                          tooltip: tr('Folder'),
                          onPressed: _showFolderPicker,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showColorPicker() {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final colors = isDark ? _noteColorsDark : _noteColors;

    showModalBottomSheet(
      context: context,
      backgroundColor: theme.scaffoldBackgroundColor,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Text(tr('Color'), style: AppTypography.headingSmall),
              ),
              const SizedBox(height: 16),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: colors.asMap().entries.map((e) {
                    final isActive = _colorIndex == e.key;
                    final isDefault = e.key == 0;
                    
                    return Semantics(button: true, selected: isActive, label: isDefault ? tr('No colour') : tr('Colour {0}', [e.key]), child: GestureDetector(
                      onTap: () {
                        setState(() { _colorIndex = e.key; _changed(); });
                        Navigator.pop(ctx);
                      },
                      child: Container(
                        margin: const EdgeInsets.symmetric(horizontal: 8),
                        width: 48, height: 48,
                        decoration: BoxDecoration(
                          color: isDefault ? theme.scaffoldBackgroundColor : e.value,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: isActive ? AppColors.primary : theme.colorScheme.outline.withValues(alpha: 0.3),
                            width: isActive ? 3 : 1,
                          ),
                        ),
                        child: isActive 
                            ? Icon(Icons.check, size: 24, color: isDefault ? theme.colorScheme.onSurface : (isDark ? Colors.white : Colors.black87)) 
                            : (isDefault ? Icon(Icons.format_color_reset_outlined, color: theme.colorScheme.onSurfaceVariant) : null),
                      ),
                    ));
                  }).toList(),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showFolderPicker() {
    final TextEditingController newFolderCtrl = TextEditingController();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) {
        final bottomInset = MediaQuery.of(ctx).viewInsets.bottom;
        return Padding(
          padding: EdgeInsets.fromLTRB(20, 20, 20, bottomInset + 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(tr('Assign Folder'), style: AppTypography.headingSmall),
              const SizedBox(height: 16),
              TextField(
                controller: newFolderCtrl,
                decoration: InputDecoration(
                  hintText: tr('New folder name...'),
                  prefixIcon: Icon(Icons.create_new_folder_outlined),
                ),
                onSubmitted: (val) {
                  if (val.trim().isNotEmpty) {
                    setState(() { _folder = val.trim(); _changed(); });
                    Navigator.pop(ctx);
                  }
                },
              ),
              const SizedBox(height: 12),
              Consumer(
                builder: (_, ref, __) => Wrap(
                  spacing: 8,
                  children: [
                    for (final folder in ref.watch(noteFoldersProvider).valueOrNull ?? const <String>[])
                      ChoiceChip(
                        label: Text(folder),
                        selected: folder == _folder,
                        onSelected: (_) {
                          setState(() {
                            _folder = folder;
                            _changed();
                          });
                          Navigator.pop(ctx);
                        },
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: () {
                  setState(() { _folder = null; _changed(); });
                  Navigator.pop(ctx);
                },
                child: Text(tr('Clear Folder')),
              ),
            ],
          ),
        );
      },
    );
  }
}

// Keep-style colors
const _noteColors = [
  Colors.transparent, // 0 = default
  Color(0xFFF28B82), // 1 = red
  Color(0xFFFBBC04), // 2 = orange
  Color(0xFFFFF475), // 3 = yellow
  Color(0xFFCCFF90), // 4 = green
  Color(0xFFA7FFEB), // 5 = teal
  Color(0xFFCBF0F8), // 6 = blue
  Color(0xFFAECBFA), // 7 = dark blue
  Color(0xFFD7AEFB), // 8 = purple
  Color(0xFFFDCFE8), // 9 = pink
  Color(0xFFE6C9A8), // 10 = brown
  Color(0xFFE8EAED), // 11 = grey
];

const _noteColorsDark = [
  Colors.transparent,
  Color(0xFF5C2B29),
  Color(0xFF614A19),
  Color(0xFF635D19),
  Color(0xFF345920),
  Color(0xFF16504B),
  Color(0xFF2D555E),
  Color(0xFF1E3A5F),
  Color(0xFF42275E),
  Color(0xFF5B2245),
  Color(0xFF442F19),
  Color(0xFF3C3F43),
];
