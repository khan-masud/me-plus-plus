import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../core/database/app_database.dart';
import '../../../../core/database/database_provider.dart';
import '../../../../core/utils/money.dart';
import '../../../../core/widgets/form_sheet.dart';
import '../../../../core/widgets/notice.dart';
import '../../data/money_provider.dart';
import 'amount_field.dart';
import 'wallet_picker.dart';
import '../../../../core/l10n/tr.dart';

/// Moves money between two wallets, and lists earlier transfers.
class TransferSheet extends ConsumerStatefulWidget {
  const TransferSheet({super.key});

  @override
  ConsumerState<TransferSheet> createState() => _TransferSheetState();
}

class _TransferSheetState extends ConsumerState<TransferSheet> {
  final _amount = TextEditingController();
  final _note = TextEditingController();
  int? _from;
  int? _to;

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final amount = parseAmount(_amount.text);
    if (amount == null || amount <= 0) return showNotice(context, tr('Enter an amount'));
    if (_from == null || _to == null) return showNotice(context, tr('Choose both wallets'));
    final now = DateTime.now();
    await ref.read(databaseProvider).addWalletTransfer(WalletTransfersCompanion.insert(
          fromWalletId: Value(_from),
          toWalletId: Value(_to),
          amount: amount,
          note: Value(_note.text.trim().isEmpty ? null : _note.text.trim()),
          date: now,
          createdAt: now,
        ));
    if (!mounted) return;
    showNotice(context, tr('Transferred {0}', [formatMoney(amount)]), error: false);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final wallets = {for (final w in ref.watch(walletsProvider).valueOrNull ?? const <Wallet>[]) w.id: tr(w.name)};
    final transfers = ref.watch(walletTransfersProvider).valueOrNull ?? const [];
    return FormSheet(
      title: tr('Transfer'),
      subtitle: tr('Not counted as income or expense'),
      children: [
        AmountField(controller: _amount, autofocus: true),
        SheetLabel(tr('From')),
        WalletPicker(
          selected: _from,
          onChanged: (id) => setState(() {
            _from = id;
            if (_to == id) _to = null;
          }),
        ),
        SheetLabel(tr('To')),
        WalletPicker(selected: _to, exclude: _from, onChanged: (id) => setState(() => _to = id)),
        const SizedBox(height: 16),
        TextField(controller: _note, decoration: InputDecoration(labelText: tr('Note (optional)'))),
        const SizedBox(height: 16),
        SizedBox(width: double.infinity, child: FilledButton(onPressed: _save, child: Text(tr('Transfer')))),
        if (transfers.isNotEmpty) SheetLabel(tr('Recent transfers')),
        for (final t in transfers.take(20))
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.swap_horiz_rounded),
            title: Text('${wallets[t.fromWalletId] ?? tr('Deleted wallet')} → ${wallets[t.toWalletId] ?? tr('Deleted wallet')}'),
            subtitle: Text([DateFormat('d MMM yyyy').format(t.date), if (t.note != null) t.note!].join(' · ')),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(formatMoney(t.amount)),
                IconButton(
                  icon: const Icon(Icons.delete_outline_rounded, size: 20),
                  tooltip: tr('Delete transfer'),
                  onPressed: () => _delete(t),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Future<void> _delete(WalletTransfer transfer) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('Delete transfer?')),
        content: Text(tr('{0} goes back to the first wallet.', [formatMoney(transfer.amount)])),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('Delete'))),
        ],
      ),
    );
    if (ok == true) await ref.read(databaseProvider).deleteWalletTransfer(transfer.id);
  }
}
