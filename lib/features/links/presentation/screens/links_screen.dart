import 'dart:async';

import 'package:drift/drift.dart' hide Column;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/database/app_database.dart';
import '../../../../core/database/database_provider.dart';
import '../../../../core/l10n/tr.dart';
import '../../../../core/providers/activity_log_provider.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/delete_with_undo.dart';
import '../../../../core/widgets/form_sheet.dart';
import '../../../../core/widgets/me_widgets.dart';
import '../../../../core/widgets/notice.dart';
import '../../data/link_metadata_service.dart';
import '../../data/links_provider.dart';

String _domain(Link link) {
  final host = Uri.tryParse(link.url)?.host.replaceFirst(RegExp(r'^www\.'), '') ?? '';
  return host.isEmpty ? link.url : host;
}

const _schemes = {'https', 'http', 'mailto', 'tel', 'sms'};

Future<void> _openLink(String url) async {
  final uri = Uri.tryParse(LinkMetadataService.normalizeUrl(url));
  if (uri == null || !_schemes.contains(uri.scheme)) return;
  try {
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {
    try {
      await launchUrl(uri, mode: LaunchMode.inAppBrowserView);
    } catch (_) {}
  }
}

void _copy(BuildContext context, String text, String message) {
  Clipboard.setData(ClipboardData(text: text));
  ScaffoldMessenger.of(context)
    ..clearSnackBars()
    ..showSnackBar(SnackBar(content: Text(message)));
}

class LinksScreen extends ConsumerStatefulWidget {
  const LinksScreen({super.key});

  @override
  ConsumerState<LinksScreen> createState() => _LinksScreenState();
}

class _LinksScreenState extends ConsumerState<LinksScreen> {
  bool _isSearching = false;
  final _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _toggleSearch() {
    setState(() => _isSearching = !_isSearching);
    if (!_isSearching) {
      _searchCtrl.clear();
      ref.read(linkSearchProvider.notifier).state = '';
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = context.me;
    final links = ref.watch(filteredLinksProvider);
    final folders = ref.watch(linkFoldersProvider).valueOrNull ?? const <LinkFolder>[];
    final folder = ref.watch(linkFolderFilterProvider);
    final tab = ref.watch(linkFilterTabProvider);
    final view = ref.watch(linkViewModeProvider);
    final sort = ref.watch(linkSortProvider);
    void add() => showFormSheet<void>(context, const _AddEditLinkSheet());

    PopupMenuItem<VoidCallback> choice(String label, bool chosen, VoidCallback pick) => PopupMenuItem(
          value: pick,
          child: Row(
            children: [
              Expanded(child: Text(label)),
              if (chosen) Icon(Icons.check_rounded, size: 20, color: me.accent),
            ],
          ),
        );
    PopupMenuItem<VoidCallback> heading(String label) => PopupMenuItem(
          enabled: false,
          height: 36,
          child: Text(label, style: AppTypography.bodySmall.copyWith(color: me.mute)),
        );

    return Scaffold(
      appBar: AppBar(
        title: _isSearching
            ? TextField(
                controller: _searchCtrl,
                autofocus: true,
                decoration: InputDecoration(hintText: tr('Search links')),
                onChanged: (v) => ref.read(linkSearchProvider.notifier).state = v,
              )
            : Text(tr('Links')),
        actions: [
          IconButton(
            icon: Icon(_isSearching ? Icons.close_rounded : Icons.search_rounded),
            tooltip: _isSearching ? tr('Close Search') : tr('Search Links'),
            onPressed: _toggleSearch,
          ),
          PopupMenuButton<VoidCallback>(
            icon: const Icon(Icons.more_vert_rounded),
            tooltip: tr('View and sorting'),
            onSelected: (pick) => pick(),
            itemBuilder: (_) => [
              heading(tr('View')),
              for (final (value, label) in [
                (LinkViewMode.compact, tr('List')),
                (LinkViewMode.rich, tr('List with pictures')),
                (LinkViewMode.grid, tr('Grid')),
              ])
                choice(label, view == value, () => ref.read(linkViewModeProvider.notifier).state = value),
              const PopupMenuDivider(),
              heading(tr('Sort by')),
              for (final (value, label) in [
                (LinkSortOption.newest, tr('Newest First')),
                (LinkSortOption.oldest, tr('Oldest First')),
                (LinkSortOption.titleAZ, tr('Title (A-Z)')),
                (LinkSortOption.domain, tr('Website')),
              ])
                choice(label, sort == value, () => ref.read(linkSortProvider.notifier).state = value),
              const PopupMenuDivider(),
              choice(tr('New Folder'), false, () => showFormSheet<void>(context, const _FolderSheet())),
            ],
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ChipStrip(
            chips: [
              for (final (value, label) in [
                (LinkFilterTab.all, tr('All')),
                (LinkFilterTab.unread, tr('Unread')),
                (LinkFilterTab.favorites, tr('Favorites')),
                (LinkFilterTab.read, tr('Read')),
              ])
                (
                  label: label,
                  selected: tab == value,
                  onTap: () => ref.read(linkFilterTabProvider.notifier).state = value,
                ),
            ],
          ),
          if (folders.isNotEmpty)
            ChipStrip(
              chips: [
                for (final f in folders)
                  (
                    label: '${f.emoji} ${tr(f.name)}',
                    selected: folder?.id == f.id,
                    onTap: () => ref.read(linkFolderFilterProvider.notifier).state = folder?.id == f.id ? null : f,
                  ),
              ],
            ),
          if (folder != null && !_isSearching)
            Padding(
              padding: const EdgeInsets.fromLTRB(pagePadding, 8, 8, 0),
              child: SectionHead(
                tr(folder.name),
                trailing: PopupMenuButton<VoidCallback>(
                  icon: Icon(Icons.more_horiz_rounded, color: me.mute),
                  tooltip: tr('Folder Options'),
                  onSelected: (pick) => pick(),
                  itemBuilder: (_) => [
                    choice(tr('Copy all links'), false, () => _copyAll(links.valueOrNull ?? const [])),
                    choice(tr('Edit Folder'), false, () => showFormSheet<void>(context, _FolderSheet(folder: folder))),
                    choice(tr('Delete Folder'), false, () => _deleteFolder(folder)),
                  ],
                ),
              ),
            ),
          Expanded(
            child: links.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (_, __) => EmptyNote(title: tr('Could not load links')),
              data: (links) {
                if (links.isEmpty) {
                  return _isSearching || folder != null || tab != LinkFilterTab.all
                      ? EmptyNote(title: tr('No link matches'))
                      : EmptyNote(
                          title: tr('No links yet'),
                          text: tr('Save pages to read later. You can also share them to Me++ from your browser.'),
                          action: tr('Add Link'),
                          onAction: add,
                        );
                }
                if (view == LinkViewMode.grid) {
                  return LayoutBuilder(
                    builder: (context, box) => SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(pagePadding, 12, pagePadding, 100),
                      child: Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: [
                          for (final link in links)
                            SizedBox(width: ((box.maxWidth - 2 * pagePadding - 10) / 2).floorToDouble(), child: _LinkTile(link)),
                        ],
                      ),
                    ),
                  );
                }
                return ListView.builder(
                  padding: const EdgeInsets.fromLTRB(pagePadding, 4, pagePadding, 100),
                  itemCount: links.length,
                  itemBuilder: (context, i) => _LinkRow(
                    links[i],
                    key: ValueKey(links[i].id),
                    more: view == LinkViewMode.rich,
                  ),
                );
              },
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        heroTag: 'links_fab',
        tooltip: tr('Add Link'),
        onPressed: add,
        child: const Icon(Icons.add_rounded),
      ),
    );
  }

  void _copyAll(List<Link> links) {
    if (links.isEmpty) return;
    _copy(
      context,
      [for (final (i, link) in links.indexed) '${i + 1}. ${link.title} - ${link.url}'].join('\n'),
      tr('{0} links copied', [links.length]),
    );
  }

  void _deleteFolder(LinkFolder folder) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('Delete Folder?')),
        content: Text(tr('Delete "{0}" and all links inside this folder?', [tr(folder.name)])),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('Cancel'))),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: context.me.bad),
            onPressed: () {
              ref.read(linkFolderFilterProvider.notifier).state = null;
              ref.read(databaseProvider).deleteLinkFolder(folder.id);
              Navigator.pop(ctx);
            },
            child: Text(tr('Delete')),
          ),
        ],
      ),
    );
  }
}

/// The icon of the website, or its first letter.
class _SiteIcon extends StatelessWidget {
  const _SiteIcon(this.link);

  final Link link;

  @override
  Widget build(BuildContext context) {
    final me = context.me;
    final letter = Text(
      _domain(link).characters.first.toUpperCase(),
      style: AppTypography.labelLarge.copyWith(color: me.mute),
    );
    return ExcludeSemantics(
      child: MediaQuery.withNoTextScaling(
        child: Container(
          width: 40,
          height: 40,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: me.fill, borderRadius: BorderRadius.circular(10)),
          child: Image.network(
            LinkMetadataService.getFaviconUrl(link.url),
            width: 22,
            height: 22,
            errorBuilder: (_, __, ___) => letter,
          ),
        ),
      ),
    );
  }
}

class _LinkMenu extends ConsumerWidget {
  const _LinkMenu(this.link);

  final Link link;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = context.me;
    return PopupMenuButton<VoidCallback>(
      icon: Icon(Icons.more_horiz_rounded, color: me.mute),
      tooltip: tr('More for {0}', [link.title]),
      onSelected: (pick) => pick(),
      itemBuilder: (_) => [
        PopupMenuItem(
          value: () => ref.read(databaseProvider).toggleLinkReadStatus(link.id, !link.isRead),
          child: Text(link.isRead ? tr('Mark as Unread') : tr('Mark as Read')),
        ),
        PopupMenuItem(
          value: () => ref.read(databaseProvider).toggleLinkFavorite(link.id, !link.isFavorite),
          child: Text(link.isFavorite ? tr('Remove from favorites') : tr('Add to favorites')),
        ),
        PopupMenuItem(value: () => _copy(context, link.url, tr('Link copied')), child: Text(tr('Copy Link'))),
        PopupMenuItem(
          value: () => showFormSheet<void>(context, _AddEditLinkSheet(link: link)),
          child: Text(tr('Edit')),
        ),
        PopupMenuItem(
          value: () => _deleteLink(context, ref, link),
          child: Text(tr('Delete'), style: TextStyle(color: me.bad)),
        ),
      ],
    );
  }
}

void _deleteLink(BuildContext context, WidgetRef ref, Link link) => deleteWithUndo(
      context,
      ref,
      type: 'link',
      id: link.id,
      title: link.title,
      message: tr('Link deleted'),
      delete: (db) => db.deleteLink(link.id),
    );

/// The title with a blue dot while the page was not read, as in a mailbox.
class _LinkTitle extends StatelessWidget {
  const _LinkTitle(this.link, {this.lines = 2});

  final Link link;
  final int lines;

  @override
  Widget build(BuildContext context) {
    final me = context.me;
    return Text.rich(
      TextSpan(
        children: [
          if (!link.isRead)
            WidgetSpan(
              alignment: PlaceholderAlignment.middle,
              child: Semantics(
                label: tr('Unread'),
                child: Container(
                  width: 8,
                  height: 8,
                  margin: const EdgeInsets.only(right: 7),
                  decoration: BoxDecoration(color: me.accent, shape: BoxShape.circle),
                ),
              ),
            ),
          TextSpan(text: link.title),
          if (link.isFavorite)
            WidgetSpan(
              alignment: PlaceholderAlignment.middle,
              child: Padding(
                padding: const EdgeInsets.only(left: 6),
                child: Icon(Icons.star_rounded, size: 17, color: me.accent, semanticLabel: tr('Favorite')),
              ),
            ),
        ],
      ),
      maxLines: lines,
      overflow: TextOverflow.ellipsis,
      style: AppTypography.bodyLarge.copyWith(
        fontWeight: link.isRead ? FontWeight.w400 : FontWeight.w600,
        color: me.ink,
      ),
    );
  }
}

class _LinkRow extends ConsumerWidget {
  const _LinkRow(this.link, {super.key, required this.more});

  final Link link;

  /// Shows the picture, the description and the note as well.
  final bool more;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = context.me;
    final small = AppTypography.bodyMedium.copyWith(fontSize: 14, color: me.mute);
    final tags = [for (final t in (link.tags ?? '').split(',')) if (t.trim().isNotEmpty) '#${t.trim()}'];
    final image = link.previewImageUrl ?? '';
    return SwipeToDelete(
      id: link.id,
      onDelete: () => _deleteLink(context, ref, link),
      child: LineRow(
        onTap: () => _openLink(link.url),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  _SiteIcon(link),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _LinkTitle(link),
                        Text(
                          [_domain(link), ...tags].join('  '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: small,
                        ),
                      ],
                    ),
                  ),
                  _LinkMenu(link),
                ],
              ),
              if (more && image.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: Image.network(
                      image,
                      height: 170,
                      width: double.infinity,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                    ),
                  ),
                ),
              if (more && (link.description ?? '').isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(link.description!, maxLines: 2, overflow: TextOverflow.ellipsis, style: small),
                ),
              if (more && (link.note ?? '').isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8, bottom: 4),
                  child: Text(
                    link.note!,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.bodyMedium.copyWith(color: me.ink),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LinkTile extends StatelessWidget {
  const _LinkTile(this.link);

  final Link link;

  @override
  Widget build(BuildContext context) {
    final image = link.previewImageUrl ?? '';
    return Tile(
      padding: EdgeInsets.zero,
      onTap: () => _openLink(link.url),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (image.isNotEmpty)
            ClipRRect(
              borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
              child: Image.network(
                image,
                height: 90,
                width: double.infinity,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => const SizedBox.shrink(),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
            child: _LinkTitle(link, lines: 3),
          ),
          Padding(
            padding: const EdgeInsets.only(left: 14),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    _domain(link),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.bodyMedium.copyWith(fontSize: 14, color: context.me.mute),
                  ),
                ),
                _LinkMenu(link),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FolderSheet extends ConsumerStatefulWidget {
  const _FolderSheet({this.folder});

  final LinkFolder? folder;

  @override
  ConsumerState<_FolderSheet> createState() => _FolderSheetState();
}

class _FolderSheetState extends ConsumerState<_FolderSheet> {
  late final _name = TextEditingController(text: widget.folder?.name);
  late final _emoji = TextEditingController(text: widget.folder?.emoji ?? '📁');

  @override
  void dispose() {
    _name.dispose();
    _emoji.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty) return showNotice(context, tr('Enter a name'));
    final db = ref.read(databaseProvider);
    final entry = LinkFoldersCompanion(
      name: Value(name),
      emoji: Value(_emoji.text.trim().isEmpty ? '📁' : _emoji.text.trim()),
    );
    if (widget.folder == null) {
      await db.addLinkFolder(entry.copyWith(createdAt: Value(DateTime.now())));
    } else {
      await db.updateLinkFolder(entry.copyWith(id: Value(widget.folder!.id)));
      if (ref.read(linkFolderFilterProvider)?.id == widget.folder!.id) {
        ref.read(linkFolderFilterProvider.notifier).state = null;
      }
    }
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => FormSheet(
        title: widget.folder == null ? tr('New Folder') : tr('Edit Folder'),
        children: [
          Row(
            children: [
              SizedBox(
                width: 64,
                child: TextField(
                  controller: _emoji,
                  textAlign: TextAlign.center,
                  decoration: InputDecoration(hintText: tr('Emoji'), contentPadding: const EdgeInsets.all(12)),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: _name,
                  autofocus: widget.folder == null,
                  decoration: InputDecoration(hintText: tr('Folder Name')),
                  onSubmitted: (_) => _save(),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          SizedBox(width: double.infinity, child: FilledButton(onPressed: _save, child: Text(tr('Save')))),
        ],
      );
}

class _AddEditLinkSheet extends ConsumerStatefulWidget {
  final Link? link;
  const _AddEditLinkSheet({this.link});

  @override
  ConsumerState<_AddEditLinkSheet> createState() => _AddEditLinkSheetState();
}

class _AddEditLinkSheetState extends ConsumerState<_AddEditLinkSheet> {
  late TextEditingController _titleCtrl;
  late TextEditingController _urlCtrl;
  late TextEditingController _noteCtrl;
  late TextEditingController _descCtrl;
  late TextEditingController _tagsCtrl;
  late TextEditingController _imageCtrl;
  String? _selectedFolder;
  int? _selectedFolderId;
  bool _isFetching = false;
  Link? _duplicateLink;

  @override
  void initState() {
    super.initState();
    _titleCtrl = TextEditingController(text: widget.link?.title ?? '');
    _urlCtrl = TextEditingController(text: widget.link?.url ?? '');
    _noteCtrl = TextEditingController(text: widget.link?.note ?? '');
    _descCtrl = TextEditingController(text: widget.link?.description ?? '');
    _tagsCtrl = TextEditingController(text: widget.link?.tags ?? '');
    _imageCtrl = TextEditingController(text: widget.link?.previewImageUrl ?? '');
    _selectedFolder = widget.link?.category;
    _selectedFolderId = widget.link?.folderId;

    _checkClipboard();
  }

  Future<void> _checkClipboard() async {
    if (widget.link != null) return;
    final data = await Clipboard.getData('text/plain');
    final text = data?.text?.trim();
    if (text != null && (text.startsWith('http://') || text.startsWith('https://'))) {
      if (_urlCtrl.text.isEmpty) {
        setState(() => _urlCtrl.text = text);
        _fetchMetadata();
      }
    }
  }

  Future<void> _fetchMetadata() async {
    final url = _urlCtrl.text.trim();
    if (url.isEmpty) return;

    // Check duplicate
    final db = ref.read(databaseProvider);
    final dup = await db.getDuplicateLink(url);
    if (dup != null && dup.id != widget.link?.id) {
      setState(() => _duplicateLink = dup);
    } else {
      setState(() => _duplicateLink = null);
    }

    setState(() => _isFetching = true);
    final meta = await LinkMetadataService.fetchMetadata(url);

    if (mounted) {
      setState(() {
        if (_titleCtrl.text.isEmpty || _titleCtrl.text == url) {
          _titleCtrl.text = meta.title;
        }
        if (_descCtrl.text.isEmpty && meta.description != null) {
          _descCtrl.text = meta.description!;
        }
        if (_imageCtrl.text.isEmpty && meta.imageUrl != null) {
          _imageCtrl.text = meta.imageUrl!;
        }
        _isFetching = false;
      });
    }
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _urlCtrl.dispose();
    _noteCtrl.dispose();
    _descCtrl.dispose();
    _tagsCtrl.dispose();
    _imageCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final title = _titleCtrl.text.trim();
    final url = _urlCtrl.text.trim();
    final note = _noteCtrl.text.trim();
    final desc = _descCtrl.text.trim();
    final tags = _tagsCtrl.text.trim();
    final image = _imageCtrl.text.trim();

    if (url.isEmpty) {
      return showNotice(context, tr('Enter a link'));
    }

    final normalizedUrl = LinkMetadataService.normalizeUrl(url);
    final finalTitle = title.isNotEmpty ? title : _titleFromUrl(normalizedUrl);

    final db = ref.read(databaseProvider);
    if (widget.link != null) {
      await db.updateLink(LinksCompanion(
        id: Value(widget.link!.id),
        title: Value(finalTitle),
        url: Value(normalizedUrl),
        category: Value(_selectedFolder),
        folderId: Value(_selectedFolderId),
        description: Value(desc.isEmpty ? null : desc),
        previewImageUrl: Value(image.isEmpty ? null : image),
        tags: Value(tags.isEmpty ? null : tags),
        note: Value(note.isEmpty ? null : note),
      ));
      ref.read(activityLogProvider.notifier).log(
            entityType: 'link',
            entityTitle: finalTitle,
            action: 'updated',
          );
    } else {
      await db.addLink(LinksCompanion(
        title: Value(finalTitle),
        url: Value(normalizedUrl),
        category: Value(_selectedFolder),
        folderId: Value(_selectedFolderId),
        description: Value(desc.isEmpty ? null : desc),
        previewImageUrl: Value(image.isEmpty ? null : image),
        tags: Value(tags.isEmpty ? null : tags),
        note: Value(note.isEmpty ? null : note),
        createdAt: Value(DateTime.now()),
      ));
      ref.read(activityLogProvider.notifier).log(
            entityType: 'link',
            entityTitle: finalTitle,
            action: 'added',
          );
    }

    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final folders = ref.watch(linkFoldersProvider).valueOrNull ?? const <LinkFolder>[];
    final me = context.me;
    return FormSheet(
      title: widget.link == null ? tr('Add Link') : tr('Edit Link'),
      children: [
        TextField(
          controller: _urlCtrl,
          keyboardType: TextInputType.url,
          autocorrect: false,
          decoration: InputDecoration(
            hintText: tr('Link, like example.com/page'),
            suffixIcon: _isFetching
                ? const Padding(
                    padding: EdgeInsets.all(14),
                    child: SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                  )
                : IconButton(
                    icon: const Icon(Icons.refresh_rounded),
                    tooltip: tr('Fetch Page Info'),
                    onPressed: _fetchMetadata,
                  ),
          ),
          onSubmitted: (_) => _fetchMetadata(),
        ),
        if (_duplicateLink != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              tr('This URL is already saved as "{0}".', [_duplicateLink!.title]),
              style: AppTypography.bodyMedium.copyWith(fontSize: 14, color: me.bad),
            ),
          ),
        const SizedBox(height: 8),
        TextField(controller: _titleCtrl, decoration: InputDecoration(hintText: tr('Title'))),
        const SizedBox(height: 8),
        TextField(
          controller: _descCtrl,
          minLines: 1,
          maxLines: 3,
          decoration: InputDecoration(hintText: tr('What it is about')),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _noteCtrl,
          minLines: 1,
          maxLines: 4,
          decoration: InputDecoration(hintText: tr('Your note')),
        ),
        const SizedBox(height: 8),
        TextField(controller: _tagsCtrl, decoration: InputDecoration(hintText: tr('Tags, with commas between'))),
        SheetLabel(tr('Folder')),
        Wrap(
          spacing: 8,
          children: [
            for (final f in <LinkFolder?>[null, ...folders])
              ChoiceChip(
                label: Text(f == null ? tr('None') : '${f.emoji} ${tr(f.name)}'),
                selected: _selectedFolder == f?.name,
                onSelected: (_) => setState(() {
                  _selectedFolder = f?.name;
                  _selectedFolderId = f?.id;
                }),
              ),
          ],
        ),
        const SizedBox(height: 20),
        SizedBox(width: double.infinity, child: FilledButton(onPressed: _save, child: Text(tr('Save')))),
      ],
    );
  }
}

String _titleFromUrl(String url) {
  final host = Uri.tryParse(url)?.host ?? '';
  return host.isNotEmpty ? host : url.split(':').last;
}
