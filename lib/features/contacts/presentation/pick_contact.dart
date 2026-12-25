import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/app_database.dart';
import '../../../core/database/database_provider.dart';
import '../../../core/l10n/tr.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/widgets/form_sheet.dart';
import '../../../core/widgets/me_widgets.dart';
import '../../../core/widgets/notice.dart';

/// Lets the user choose one of the saved contacts.
Future<ContactEntry?> pickContact(BuildContext context, WidgetRef ref) async {
  final contacts = await ref.read(databaseProvider).watchAllContactEntries().first;
  if (!context.mounted) return null;
  if (contacts.isEmpty) {
    showNotice(context, tr('No saved contacts yet. Add them in Contacts.'));
    return null;
  }
  return showFormSheet<ContactEntry>(context, _PickSheet(contacts));
}

class _PickSheet extends StatefulWidget {
  const _PickSheet(this.contacts);

  final List<ContactEntry> contacts;

  @override
  State<_PickSheet> createState() => _PickSheetState();
}

class _PickSheetState extends State<_PickSheet> {
  String _search = '';

  @override
  Widget build(BuildContext context) {
    final me = context.me;
    final found = [
      for (final c in widget.contacts)
        if (c.displayName.toLowerCase().contains(_search) || c.phone.contains(_search)) c,
    ];
    return FormSheet(
      title: tr('Select contact'),
      children: [
        TextField(
          decoration: InputDecoration(
            hintText: tr('Name or number'),
            prefixIcon: Icon(Icons.search_rounded, color: me.mute),
          ),
          onChanged: (v) => setState(() => _search = v.trim().toLowerCase()),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: MediaQuery.sizeOf(context).height * .45,
          child: found.isEmpty
              ? EmptyNote(title: tr('No contact matches'))
              : ListView.builder(
                  itemCount: found.length,
                  itemBuilder: (context, i) => LineRow(
                    onTap: () => Navigator.pop(context, found[i]),
                    child: Row(
                      children: [
                        PersonMark(found[i].displayName),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                found[i].displayName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTypography.bodyLarge.copyWith(color: me.ink),
                              ),
                              Text(found[i].phone, style: AppTypography.bodyMedium.copyWith(fontSize: 14, color: me.mute)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
        ),
      ],
    );
  }
}
