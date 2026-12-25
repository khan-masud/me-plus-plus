import 'package:drift/drift.dart' hide Column;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/database/app_database.dart';
import '../../../../core/database/database_provider.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_dimensions.dart';
import '../../../../core/theme/app_typography.dart';
import '../../data/link_metadata_service.dart';
import '../../data/links_provider.dart';
import '../../../../core/l10n/tr.dart';

/// Saves a link that another app shared with Me++.
class QuickSaveSheet extends ConsumerStatefulWidget {
  const QuickSaveSheet({super.key, required this.url, required this.text});

  final String url;
  final String text;

  @override
  ConsumerState<QuickSaveSheet> createState() => _QuickSaveSheetState();
}

class _QuickSaveSheetState extends ConsumerState<QuickSaveSheet> {
  late final _title = TextEditingController(text: _sharedTitle);
  int? _folderId;
  bool _isFetching = false;
  bool _isSaving = false;
  LinkMetadata? _metadata;

  /// Browsers share "Page title https://..."; the title is what is left.
  String get _sharedTitle => widget.text.replaceAll(widget.url, '').replaceAll(RegExp(r'\s+'), ' ').trim();

  @override
  void initState() {
    super.initState();
    _fetchMetadata();
  }

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  Future<void> _fetchMetadata() async {
    setState(() => _isFetching = true);
    final metadata = await LinkMetadataService.fetchMetadata(widget.url);
    if (!mounted) return;
    setState(() {
      _metadata = metadata;
      _isFetching = false;
      if (_title.text.isEmpty) _title.text = metadata.title;
    });
  }

  Future<void> _save(List<LinkFolder> folders) async {
    if (_isSaving) return;
    setState(() => _isSaving = true);
    final db = ref.read(databaseProvider);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final existing = await db.getDuplicateLink(widget.url);
    if (existing == null) {
      final title = _title.text.trim();
      final fallback = Uri.tryParse(widget.url)?.host ?? tr('Shared link');
      final chosen = title.isNotEmpty ? title : fallback;
      await db.addLink(LinksCompanion(
        title: Value(chosen.length > 500 ? chosen.substring(0, 500) : chosen),
        url: Value(widget.url),
        folderId: Value(_folderId),
        category: Value(folders.where((f) => f.id == _folderId).firstOrNull?.name),
        description: Value(_metadata?.description),
        previewImageUrl: Value(_metadata?.imageUrl),
        createdAt: Value(DateTime.now()),
      ));
    }
    navigator.pop();
    messenger.showSnackBar(
      SnackBar(content: Text(existing == null ? tr('Link saved') : tr('Already saved as "{0}"', [existing.title]))),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final folders = ref.watch(linkFoldersProvider).valueOrNull ?? const <LinkFolder>[];

    return Container(
      padding: EdgeInsets.fromLTRB(24, 24, 24, MediaQuery.viewInsetsOf(context).bottom + 24),
      decoration: BoxDecoration(
        color: theme.scaffoldBackgroundColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(AppDimensions.radiusXl)),
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(tr('Save link'), style: AppTypography.headingMedium),
              const SizedBox(height: 12),
              Text(
                widget.url,
                style: AppTypography.bodyMedium.copyWith(color: context.me.accent),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 20),
              TextField(
                controller: _title,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  labelText: tr('Title'),
                  suffixIcon: _isFetching
                      ? const Padding(
                          padding: EdgeInsets.all(14),
                          child: SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2)),
                        )
                      : null,
                ),
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<int?>(
                initialValue: _folderId,
                isExpanded: true,
                decoration: InputDecoration(labelText: tr('Folder')),
                items: [
                  DropdownMenuItem(value: null, child: Text(tr('No folder'))),
                  for (final f in folders)
                    DropdownMenuItem(value: f.id, child: Text('${f.emoji} ${tr(f.name)}', overflow: TextOverflow.ellipsis)),
                ],
                onChanged: (id) => setState(() => _folderId = id),
              ),
              const SizedBox(height: 24),
              FilledButton(onPressed: _isSaving ? null : () => _save(folders), child: Text(tr('Save link'))),
            ],
          ),
        ),
      ),
    );
  }
}
