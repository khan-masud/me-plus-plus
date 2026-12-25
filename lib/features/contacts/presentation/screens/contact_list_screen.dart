import 'package:drift/drift.dart' hide Column;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/database/app_database.dart';
import '../../../../core/database/database_provider.dart';
import '../../../../core/l10n/tr.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/form_sheet.dart';
import '../../../../core/widgets/me_widgets.dart';
import '../../../../core/widgets/notice.dart';
import '../../data/contact_sync_service.dart';
import '../../data/contacts_provider.dart';

class ContactListScreen extends ConsumerStatefulWidget {
  const ContactListScreen({super.key});

  @override
  ConsumerState<ContactListScreen> createState() => _ContactListScreenState();
}

class _ContactListScreenState extends ConsumerState<ContactListScreen> {
  final _search = TextEditingController();
  bool _isSyncing = false;
  DateTime? _lastSync;

  @override
  void initState() {
    super.initState();
    _loadLastSync();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _loadLastSync() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() => _lastSync = DateTime.tryParse(prefs.getString(ContactSyncService.lastSyncKey) ?? ''));
  }

  Future<void> _syncNow() async {
    if (_isSyncing) return;
    setState(() => _isSyncing = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final report = await ContactSyncService(ref.read(databaseProvider)).syncNowWithReport();
      await _loadLastSync();
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            report.newImported > 0
                ? tr('{0} new contacts added from your phone', [report.newImported])
                : report.status == ContactSyncService.permissionDenied
                    ? tr('Allow Me++ to read your contacts in the phone settings')
                    : report.status == ContactSyncService.noDeviceContacts
                        ? tr('There are no contacts on this phone')
                        : tr('All contacts are already here'),
          ),
        ),
      );
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: Text(tr('Could not read the contacts of this phone'))));
    } finally {
      if (mounted) setState(() => _isSyncing = false);
    }
  }

  void _add() => showFormSheet<void>(context, const _EditSheet());

  @override
  Widget build(BuildContext context) {
    final me = context.me;
    final contacts = ref.watch(contactEntriesProvider);
    final search = ref.watch(contactSearchProvider);
    final all = contacts.valueOrNull ?? const <ContactEntry>[];

    return Scaffold(
      appBar: AppBar(
        title: Text(tr('Contacts')),
        actions: [
          IconButton(
            icon: _isSyncing
                ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.sync_rounded),
            tooltip: tr('Get contacts from the phone'),
            onPressed: _isSyncing ? null : _syncNow,
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: contacts.when(
        skipLoadingOnReload: true,
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) => EmptyNote(title: tr('Could not load contacts')),
        data: (_) => all.isEmpty && search.isEmpty
            ? EmptyNote(
                title: tr('No contacts yet'),
                text: tr('Bring them over from your phone, or add them one by one with the plus button.'),
                action: tr('Get contacts from the phone'),
                onAction: _isSyncing ? null : _syncNow,
              )
            : Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(pagePadding, 4, pagePadding, 8),
                    child: TextField(
                      controller: _search,
                      onChanged: (v) => ref.read(contactSearchProvider.notifier).state = v,
                      decoration: InputDecoration(
                        hintText: tr('Name or number'),
                        prefixIcon: Icon(Icons.search_rounded, color: me.mute),
                      ),
                    ),
                  ),
                  Expanded(
                    child: all.isEmpty
                        ? EmptyNote(title: tr('No contact matches'))
                        : ListView.builder(
                            padding: const EdgeInsets.fromLTRB(pagePadding, 0, pagePadding, 100),
                            itemCount: all.length + 1,
                            itemBuilder: (context, i) {
                              if (i == all.length) {
                                return Padding(
                                  padding: const EdgeInsets.only(top: 16),
                                  child: Text(
                                    [
                                      tr('{0} contacts', [all.length]),
                                      if (_lastSync != null)
                                        tr('last taken from the phone on {0}', [DateFormat.MMMd().format(_lastSync!)]),
                                    ].join(', '),
                                    textAlign: TextAlign.center,
                                    style: AppTypography.bodyMedium.copyWith(fontSize: 14, color: me.mute),
                                  ),
                                );
                              }
                              final letter = _letter(all[i]);
                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  if (i == 0 || _letter(all[i - 1]) != letter)
                                    Padding(padding: EdgeInsets.only(top: i == 0 ? 0 : 12), child: SectionHead(letter)),
                                  _ContactRow(all[i]),
                                ],
                              );
                            },
                          ),
                  ),
                ],
              ),
      ),
      floatingActionButton: FloatingActionButton(
        heroTag: 'contact_fab',
        tooltip: tr('Add Contact'),
        onPressed: _add,
        child: const Icon(Icons.add_rounded),
      ),
    );
  }

  static String _letter(ContactEntry c) {
    final name = c.displayName.trim();
    return name.isEmpty ? '#' : name.characters.first.toUpperCase();
  }
}

void _copy(BuildContext context, String phone) {
  Clipboard.setData(ClipboardData(text: phone));
  showNotice(context, tr('Number copied'), error: false);
}

/// True when it is gone.
Future<bool> _delete(BuildContext context, WidgetRef ref, ContactEntry contact) async {
  final db = ref.read(databaseProvider);
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(tr('Delete Contact?')),
      content: Text(tr('{0} stays in the contacts of your phone.', [contact.displayName])),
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
  await db.deleteContactEntry(contact.id);
  return true;
}

class _ContactRow extends ConsumerWidget {
  const _ContactRow(this.contact);

  final ContactEntry contact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = context.me;
    return SwipeToDelete(
      id: contact.id,
      confirm: () => _delete(context, ref, contact),
      onDelete: () {},
      child: LineRow(
        onTap: () => showFormSheet<void>(context, _DetailsSheet(contact)),
        child: Row(
          children: [
            PersonMark(contact.displayName),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    contact.displayName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.bodyLarge.copyWith(fontWeight: FontWeight.w600, color: me.ink),
                  ),
                  Text(contact.phone, style: AppTypography.bodyMedium.copyWith(fontSize: 14, color: me.mute)),
                ],
              ),
            ),
            IconButton(
              icon: Icon(Icons.copy_rounded, size: 20, color: me.mute),
              tooltip: tr('Copy number'),
              onPressed: () => _copy(context, contact.phone),
            ),
          ],
        ),
      ),
    );
  }
}

class _DetailsSheet extends ConsumerWidget {
  const _DetailsSheet(this.contact);

  final ContactEntry contact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final navigator = Navigator.of(context);
    return FormSheet(
      title: contact.displayName,
      subtitle: contact.source == 'phone' ? tr('From your phone') : tr('Added by you'),
      actions: [
        IconButton(
          icon: const Icon(Icons.edit_outlined),
          tooltip: tr('Edit'),
          onPressed: () {
            navigator.pop();
            showFormSheet<void>(navigator.context, _EditSheet(contact: contact));
          },
        ),
        IconButton(
          icon: const Icon(Icons.delete_outline_rounded),
          tooltip: tr('Delete'),
          onPressed: () async {
            if (await _delete(context, ref, contact)) navigator.pop();
          },
        ),
      ],
      children: [
        SelectableText(contact.phone, style: AppTypography.displayMedium.copyWith(color: context.me.ink)),
        const SizedBox(height: 20),
        Row(
          children: [
            Expanded(
              child: FilledButton(
                onPressed: () async {
                  try {
                    await launchUrl(Uri(scheme: 'tel', path: contact.phone));
                  } catch (_) {
                    if (context.mounted) showNotice(context, tr('This device cannot make calls'));
                  }
                },
                child: Text(tr('Call')),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton(onPressed: () => _copy(context, contact.phone), child: Text(tr('Copy'))),
            ),
          ],
        ),
      ],
    );
  }
}

class _EditSheet extends ConsumerStatefulWidget {
  const _EditSheet({this.contact});

  final ContactEntry? contact;

  @override
  ConsumerState<_EditSheet> createState() => _EditSheetState();
}

class _EditSheetState extends ConsumerState<_EditSheet> {
  late final _name = TextEditingController(text: widget.contact?.displayName);
  late final _phone = TextEditingController(text: widget.contact?.phone);

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    final phone = _phone.text.trim();
    if (name.isEmpty || phone.isEmpty) return showNotice(context, tr('Enter a name and a number'));
    final normalized = ContactSyncService.normalizePhone(phone);
    if (normalized.isEmpty) return showNotice(context, tr('Invalid phone number'));

    final db = ref.read(databaseProvider);
    final same = await db.getContactByNormalizedPhone(normalized);
    if (!mounted) return;
    if (same != null && same.id != widget.contact?.id) {
      return showNotice(context, tr('This is already the number of {0}', [same.displayName]));
    }
    final now = DateTime.now();
    final old = widget.contact;
    final entry = ContactEntriesCompanion(
      displayName: Value(name),
      phone: Value(phone),
      normalizedPhone: Value(normalized),
      source: Value(old?.source ?? 'manual'),
      externalContactId: Value(old?.externalContactId),
      createdAt: Value(old?.createdAt ?? now),
      updatedAt: Value(now),
    );
    if (old == null) {
      await db.addContactEntry(entry);
    } else {
      await db.updateContactEntry(entry.copyWith(id: Value(old.id)));
    }
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => FormSheet(
        title: widget.contact == null ? tr('Add Contact') : tr('Edit Contact'),
        children: [
          TextField(
            controller: _name,
            autofocus: widget.contact == null,
            textCapitalization: TextCapitalization.words,
            decoration: InputDecoration(hintText: tr('Name')),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _phone,
            keyboardType: TextInputType.phone,
            decoration: InputDecoration(hintText: tr('Phone number')),
          ),
          const SizedBox(height: 20),
          SizedBox(width: double.infinity, child: FilledButton(onPressed: _save, child: Text(tr('Save')))),
        ],
      );
}
