import '../../data/mood.dart';
import '../mood_slider.dart';
import '../../../../core/widgets/form_sheet.dart';
import '../../../../core/widgets/me_widgets.dart';
import '../../../../core/widgets/reading_style.dart';
import 'dart:async';

import 'package:drift/drift.dart' hide Column;
import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/database/app_database.dart';
import '../../../../core/database/database_provider.dart';
import '../../../../core/providers/activity_log_provider.dart';
import '../../../../providers/auth_provider.dart';
import '../../../auth/presentation/screens/pin_setup_screen.dart';
import '../../../../core/l10n/tr.dart';

class DiaryEditorScreen extends ConsumerStatefulWidget {
  final DiaryEntry? entry;
  final DateTime? initialDate;

  const DiaryEditorScreen({
    super.key,
    this.entry,
    this.initialDate,
  });

  @override
  ConsumerState<DiaryEditorScreen> createState() => _DiaryEditorScreenState();
}

class _DiaryEditorScreenState extends ConsumerState<DiaryEditorScreen> with WidgetsBindingObserver {
  late TextEditingController _titleCtrl;
  late TextEditingController _contentCtrl;
  late TextEditingController _locationCtrl;
  late TextEditingController _tagsCtrl;
  late FocusNode _contentFocus;
  late FocusNode _titleFocus;

  late DateTime _selectedDate;
  bool _isFavorite = false;
  bool _isLocked = false;
  Mood? _mood;
  bool _hasChanges = false;
  bool _isPreviewMode = false;
  bool _didSave = false;
  int? _entryId;
  Timer? _autosave;
  Future<void> _pendingSave = Future.value();
  String _lastText = '';
  late final AppDatabase _db = ref.read(databaseProvider);

  bool get isEditing => widget.entry != null;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final entry = widget.entry;
    _entryId = entry?.id;
    _selectedDate = entry?.date ?? widget.initialDate ?? DateTime.now();
    _titleCtrl = TextEditingController(text: entry?.title ?? '');
    _contentCtrl = TextEditingController(text: entry?.content ?? '');
    _locationCtrl = TextEditingController(text: entry?.location ?? '');
    _tagsCtrl = TextEditingController(text: entry?.tags ?? '');
    _isFavorite = entry?.isFavorite ?? false;
    _isLocked = entry?.isLocked ?? false;
    _mood = Mood.of(entry?.mood);

    _contentFocus = FocusNode();
    _titleFocus = FocusNode();

    _lastText = [_titleCtrl, _contentCtrl, _locationCtrl, _tagsCtrl].map((c) => c.text).join('\u0000');
    _titleCtrl.addListener(_onTextChanged);
    _contentCtrl.addListener(_onTextChanged);
    _locationCtrl.addListener(_onTextChanged);
    _tagsCtrl.addListener(_onTextChanged);
  }

  void _onTextChanged() {
    // Moving the cursor also notifies; only edits count as changes.
    final text = [_titleCtrl, _contentCtrl, _locationCtrl, _tagsCtrl].map((c) => c.text).join('\u0000');
    if (text == _lastText) return;
    _lastText = text;
    _change(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) _persist();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _autosave?.cancel();
    _titleCtrl.dispose();
    _contentCtrl.dispose();
    _locationCtrl.dispose();
    _tagsCtrl.dispose();
    _contentFocus.dispose();
    _titleFocus.dispose();
    super.dispose();
  }

  int get _wordCount {
    final text = _contentCtrl.text.trim();
    if (text.isEmpty) return 0;
    return text.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length;
  }

  // ── Save Entry ──
  void _scheduleAutosave() {
    _autosave?.cancel();
    _autosave = Timer(const Duration(seconds: 2), _persist);
  }

  /// Writes the current text. Calls are queued, so a new entry is inserted
  /// once and every later call updates that row.
  Future<void> _persist() => _pendingSave = _pendingSave.then((_) => _write());

  Future<void> _write() async {
    _autosave?.cancel();
    if (!_hasChanges) return;
    final title = _titleCtrl.text.trim();
    final content = _contentCtrl.text.trim();
    if (content.isEmpty && title.isEmpty && _mood == null) return;
    _hasChanges = false;

    final location = _locationCtrl.text.trim();
    final tags = _tagsCtrl.text.trim();
    final now = DateTime.now();
    final entry = DiaryEntriesCompanion(
      date: Value(DateTime(_selectedDate.year, _selectedDate.month, _selectedDate.day)),
      title: Value(title.isEmpty ? null : title),
      content: Value(content),
      location: Value(location.isEmpty ? null : location),
      tags: Value(tags.isEmpty ? null : tags),
      isFavorite: Value(_isFavorite),
      isLocked: Value(_isLocked),
      mood: Value(_mood?.value),
      wordCount: Value(_wordCount),
      updatedAt: Value(now),
    );
    final id = _entryId;
    if (id == null) {
      _entryId = await _db.addDiaryEntry(entry.copyWith(createdAt: Value(now)));
    } else {
      await _db.updateDiaryEntry(entry.copyWith(id: Value(id)));
    }
    _didSave = true;
  }

  Future<void> _finish() async {
    final log = ref.read(activityLogProvider.notifier);
    final title = _titleCtrl.text.trim();
    final fallback = tr('Diary entry for {0}', [DateFormat.MMMd().format(_selectedDate)]);
    await _persist();
    if (_didSave) {
      log.log(
        type: isEditing ? 'update' : 'add',
        entityType: 'journal',
        entityTitle: _isLocked || title.isEmpty ? fallback : title,
      );
    }
  }

  Future<void> _toggleLock() async {
    if (!_isLocked && !ref.read(authProvider).isPinSet) {
      final created = await Navigator.of(context).push<bool>(
        MaterialPageRoute(builder: (_) => const PinSetupScreen()),
      );
      if (created != true || !mounted) return;
    }
    _change(() => _isLocked = !_isLocked);
  }

  void _change(VoidCallback update) {
    setState(update);
    _hasChanges = true;
    _scheduleAutosave();
  }

  // ── Markdown Formatting Helpers (Reused from Notes Engine) ──
  void _insertAtCursor(String snippet, {int? cursorOffset}) {
    final text = _contentCtrl.text;
    final selection = _contentCtrl.selection;

    if (selection.start == -1 || selection.end == -1) {
      final newText = '$text$snippet';
      _contentCtrl.text = newText;
      _contentCtrl.selection = TextSelection.collapsed(
        offset: cursorOffset == null ? newText.length : (newText.length - snippet.length + cursorOffset).clamp(0, newText.length),
      );
      _contentFocus.requestFocus();
      return;
    }

    final start = selection.start;
    final end = selection.end;
    final newText = text.replaceRange(start, end, snippet);
    _contentCtrl.text = newText;

    final nextOffset = cursorOffset == null ? start + snippet.length : (start + cursorOffset).clamp(0, newText.length);
    _contentCtrl.selection = TextSelection.collapsed(offset: nextOffset);
    _contentFocus.requestFocus();
  }

  void _toggleWrapPair(String prefix, String suffix) {
    final text = _contentCtrl.text;
    final selection = _contentCtrl.selection;

    if (selection.start == -1) {
      _contentCtrl.text = '$text$prefix$suffix';
      _contentCtrl.selection = TextSelection.collapsed(offset: _contentCtrl.text.length - suffix.length);
    } else {
      final start = selection.start;
      final end = selection.end;
      final selectedText = text.substring(start, end);

      if (start >= prefix.length &&
          end <= text.length - suffix.length &&
          text.substring(start - prefix.length, start) == prefix &&
          text.substring(end, end + suffix.length) == suffix) {
        final newText = text.replaceRange(start - prefix.length, end + suffix.length, selectedText);
        _contentCtrl.text = newText;
        _contentCtrl.selection = TextSelection(
          baseOffset: start - prefix.length,
          extentOffset: end - prefix.length,
        );
      } else {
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

    if (currentLine.startsWith(prefix)) {
      newText = text.replaceRange(lineStart, lineStart + prefix.length, '');
    } else {
      final RegExp otherPrefixes = RegExp(r'^(?:\s*- \[ \]\s|\s*- \[x\]\s|\s*-\s|\s*\d+\.\s|\s*>\s|\s*#{1,6}\s)');
      final match = otherPrefixes.firstMatch(currentLine);
      if (match != null) {
        newText = text.replaceRange(lineStart, lineStart + match.group(0)!.length, prefix);
      } else {
        newText = text.replaceRange(lineStart, lineStart, prefix);
      }
    }

    _contentCtrl.text = newText;
    _contentCtrl.selection = TextSelection.collapsed(offset: (lineStart + prefix.length).clamp(0, newText.length));
    _contentFocus.requestFocus();
  }

  void _insertTemplate(String title, String text) {
    Navigator.pop(context);
    if (_titleCtrl.text.isEmpty) _titleCtrl.text = title;
    _contentCtrl.text = _contentCtrl.text.isEmpty ? text : '${_contentCtrl.text}\n\n$text';
  }

  void _showTemplates() {
    final templates = [
      (tr('Plan for today'), tr('### Most important\n- [ ] \n\n### Also today\n- [ ] \n')),
      (tr('Looking back on today'), tr('### What went well\n- \n\n### What I learned\n- \n\n### Tomorrow\n- \n')),
      (tr('Thinking it through'), tr('### What is going on\n\n### What I could do\n- \n\n### Next step\n- [ ] \n')),
    ];
    showFormSheet<void>(
      context,
      FormSheet(
        title: tr('Templates'),
        children: [
          for (final (title, text) in templates)
            LineRow(
              last: title == templates.last.$1,
              onTap: () => _insertTemplate(title, text),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(title, style: AppTypography.bodyLarge.copyWith(color: context.me.ink)),
              ),
            ),
        ],
      ),
    );
  }

  /// Place, tags and the date are asked for in a sheet, so the page stays
  /// for writing.
  void _showDetails() {
    showFormSheet<void>(
      context,
      FormSheet(
        title: tr('Place and tags'),
        children: [
          TextField(
            controller: _locationCtrl,
            textCapitalization: TextCapitalization.words,
            decoration: InputDecoration(hintText: tr('Place')),
          ),
          const SizedBox(height: 8),
          TextField(controller: _tagsCtrl, decoration: InputDecoration(hintText: tr('Tags, with commas between'))),
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            child: FilledButton(onPressed: () => Navigator.pop(context), child: Text(tr('Done'))),
          ),
        ],
      ),
    );
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked != null) _change(() => _selectedDate = picked);
  }

  @override
  Widget build(BuildContext context) {
    final me = context.me;
    final details = [
      if (_locationCtrl.text.trim().isNotEmpty) _locationCtrl.text.trim(),
      for (final t in _tagsCtrl.text.split(','))
        if (t.trim().isNotEmpty) '#${t.trim().replaceAll('#', '')}',
    ].join('  ');
    InputDecoration plain(String hint, TextStyle style) => InputDecoration(
          hintText: hint,
          hintStyle: style.copyWith(color: me.mute),
          filled: false,
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          contentPadding: EdgeInsets.zero,
        );
    final titleStyle = AppTypography.displayMedium.copyWith(fontSize: 26, color: me.ink);
    final textStyle = AppTypography.noteContent.copyWith(color: me.ink);

    return PopScope(
      canPop: true,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) _finish();
      },
      child: Scaffold(
        appBar: AppBar(
          actions: [
            IconButton(
              icon: Icon(_isLocked ? Icons.lock_rounded : Icons.lock_open_rounded, color: _isLocked ? me.accent : me.ink),
              tooltip: _isLocked ? tr('Protected Entry') : tr('Lock Entry'),
              onPressed: _toggleLock,
            ),
            IconButton(
              icon: Icon(
                _isFavorite ? Icons.bookmark_rounded : Icons.bookmark_border_rounded,
                color: _isFavorite ? me.accent : me.ink,
              ),
              tooltip: tr('Bookmark Entry'),
              onPressed: () => _change(() => _isFavorite = !_isFavorite),
            ),
            PopupMenuButton<VoidCallback>(
              tooltip: tr('More options'),
              onSelected: (pick) => pick(),
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: () => setState(() => _isPreviewMode = !_isPreviewMode),
                  child: Text(_isPreviewMode ? tr('Go on writing') : tr('Preview')),
                ),
                PopupMenuItem(value: _showTemplates, child: Text(tr('Templates'))),
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(tr('Done'))),
            ),
          ],
        ),
        body: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(pagePadding, 0, pagePadding, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      children: [
                        ActionChip(
                          label: Text(DateFormat.MMMEd().format(_selectedDate)),
                          tooltip: tr('Change the date'),
                          onPressed: _pickDate,
                        ),
                        ActionChip(
                          label: Text(
                            details.isEmpty ? tr('Place and tags') : details,
                            overflow: TextOverflow.ellipsis,
                          ),
                          onPressed: _showDetails,
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Transform.translate(
                      offset: const Offset(-6, 0),
                      child: MoodPicker(mood: _mood, onChanged: (m) => _change(() => _mood = m)),
                    ),
                    const SizedBox(height: 12),
                    if (_isPreviewMode) ...[
                      if (_titleCtrl.text.isNotEmpty) ...[
                        Text(_titleCtrl.text, style: titleStyle),
                        const SizedBox(height: 10),
                      ],
                      MarkdownBody(
                        data: _contentCtrl.text.isEmpty ? tr('*No content written yet...*') : _contentCtrl.text,
                        styleSheet: readingStyle(context),
                      ),
                    ] else ...[
                      TextField(
                        controller: _titleCtrl,
                        focusNode: _titleFocus,
                        style: titleStyle,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: plain(tr('Title'), titleStyle),
                        minLines: 1,
                        maxLines: 3,
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _contentCtrl,
                        focusNode: _contentFocus,
                        minLines: 8,
                        maxLines: null,
                        textCapitalization: TextCapitalization.sentences,
                        keyboardType: TextInputType.multiline,
                        style: textStyle,
                        decoration: plain(tr('What happened today?'), textStyle),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            if (!_isPreviewMode) _toolbar(me),
          ],
        ),
      ),
    );
  }

  Widget _toolbar(MeColors me) {
    final tools = [
      (Icons.format_bold_rounded, tr('Bold'), () => _toggleWrapPair('**', '**')),
      (Icons.format_italic_rounded, tr('Italic'), () => _toggleWrapPair('*', '*')),
      (Icons.title_rounded, tr('Heading 1'), () => _toggleLinePrefix('# ')),
      (Icons.format_size_rounded, tr('Heading 2'), () => _toggleLinePrefix('## ')),
      (Icons.check_box_outlined, tr('Checklist'), () => _toggleLinePrefix('- [ ] ')),
      (Icons.format_list_bulleted_rounded, tr('Bullet List'), () => _toggleLinePrefix('- ')),
      (Icons.format_list_numbered_rounded, tr('Numbered List'), () => _toggleLinePrefix('1. ')),
      (Icons.format_quote_rounded, tr('Quote'), () => _toggleLinePrefix('> ')),
      (Icons.code_rounded, tr('Code'), () => _toggleWrapPair('`', '`')),
      (Icons.horizontal_rule_rounded, tr('Divider'), () => _insertAtCursor('\n---\n')),
    ];
    return SafeArea(
      top: false,
      child: Container(
        height: 52,
        decoration: BoxDecoration(border: Border(top: BorderSide(color: me.line))),
        child: Row(
          children: [
            Expanded(
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                children: [
                  for (final (icon, label, onTap) in tools)
                    IconButton(icon: Icon(icon, size: 22, color: me.ink), tooltip: label, onPressed: onTap),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Text(
                tr('{0} words', [_wordCount]),
                style: AppTypography.bodySmall.copyWith(color: me.mute),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
