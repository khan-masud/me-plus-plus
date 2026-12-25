import 'package:drift/drift.dart' hide Column;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/database/app_database.dart';
import '../../../../core/database/database_provider.dart';
import '../../../../core/providers/activity_log_provider.dart';
import '../../../../core/widgets/form_sheet.dart';
import '../../../../core/widgets/me_widgets.dart';
import '../../../../core/widgets/notice.dart';
import '../../data/money_provider.dart';
import '../../../../core/l10n/tr.dart';

class ManageWalletsSheet extends ConsumerWidget {
  const ManageWalletsSheet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = context.me;
    final wallets = ref.watch(walletsProvider);
    final balances = ref.watch(walletBalancesProvider).valueOrNull ?? const {};
    return FormSheet(
      title: tr('Wallets & accounts'),
      children: [
        if (wallets.hasError)
          EmptyNote(title: tr('Could not load the wallets'))
        else if (wallets.valueOrNull?.isEmpty ?? false)
          EmptyNote(title: tr('No wallets yet'), text: tr('Cash, bank, bKash: add what you pay with.'))
        else
          for (final wallet in wallets.valueOrNull ?? const <Wallet>[])
            LineRow(
              onTap: () => showFormSheet<void>(context, AddEditWalletSheet(wallet: wallet)),
              child: Row(
                children: [
                  Icon(getWalletIcon(wallet.icon), color: getWalletColor(wallet.color)),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(tr(wallet.name), style: AppTypography.bodyLarge.copyWith(color: me.ink)),
                        if (wallet.initialBalance != 0)
                          Text(
                            tr('Started with {0}', [formatMoney(wallet.initialBalance)]),
                            style: AppTypography.bodyMedium.copyWith(fontSize: 14, color: me.mute),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    formatMoney(balances[wallet.id] ?? wallet.initialBalance),
                    style: AppTypography.headingSmall.copyWith(
                      color: (balances[wallet.id] ?? wallet.initialBalance) < 0 ? me.bad : me.ink,
                    ),
                  ),
                  Icon(Icons.chevron_right_rounded, color: me.mute),
                ],
              ),
            ),
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          child: FilledButton(
            onPressed: () => showFormSheet<void>(context, const AddEditWalletSheet()),
            child: Text(tr('Add wallet')),
          ),
        ),
      ],
    );
  }
}

class AddEditWalletSheet extends ConsumerStatefulWidget {
  final Wallet? wallet;
  const AddEditWalletSheet({super.key, this.wallet});

  @override
  ConsumerState<AddEditWalletSheet> createState() => _AddEditWalletSheetState();
}

class _AddEditWalletSheetState extends ConsumerState<AddEditWalletSheet> {
  final _nameCtrl = TextEditingController();
  final _balanceCtrl = TextEditingController();
  String _selectedIcon = 'account_balance_wallet_rounded';
  String _selectedColor = 'primary';
  bool _isSaving = false;

  bool get isEditing => widget.wallet != null;

  static List<({String key, String label, IconData icon})> get _iconOptions => [
    (key: 'account_balance_wallet_rounded', label: tr('Wallet'), icon: Icons.account_balance_wallet_outlined),
    (key: 'payments_rounded', label: tr('Cash'), icon: Icons.payments_outlined),
    (key: 'account_balance_rounded', label: tr('Bank'), icon: Icons.account_balance_outlined),
    (key: 'phone_android_rounded', label: tr('Mobile'), icon: Icons.phone_android_outlined),
    (key: 'credit_card_rounded', label: tr('Card'), icon: Icons.credit_card_outlined),
    (key: 'savings_rounded', label: tr('Savings'), icon: Icons.savings_outlined),
    (key: 'currency_exchange_rounded', label: tr('Exchange'), icon: Icons.currency_exchange_rounded),
    (key: 'paid_outlined', label: tr('Money'), icon: Icons.paid_outlined),
  ];

  static List<({String key, String label, Color color})> get _colorOptions => [
    (key: 'primary', label: tr('Indigo'), color: const Color(0xFF6366F1)),
    (key: 'green', label: tr('Emerald'), color: const Color(0xFF10B981)),
    (key: 'blue', label: tr('Sky'), color: const Color(0xFF0EA5E9)),
    (key: 'pink', label: tr('bKash Pink'), color: const Color(0xFFEC4899)),
    (key: 'orange', label: tr('Nagad Orange'), color: const Color(0xFFF97316)),
    (key: 'purple', label: tr('Purple'), color: const Color(0xFF8B5CF6)),
    (key: 'teal', label: tr('Teal'), color: const Color(0xFF14B8A6)),
    (key: 'amber', label: tr('Amber'), color: const Color(0xFFF59E0B)),
  ];

  static List<({String name, String icon, String color})> get _presets => [
    (name: tr('Cash'), icon: 'payments_rounded', color: 'green'),
    (name: tr('Bank Account'), icon: 'account_balance_rounded', color: 'blue'),
    (name: 'bKash', icon: 'phone_android_rounded', color: 'pink'),
    (name: 'Nagad', icon: 'phone_android_rounded', color: 'orange'),
    (name: 'Rocket', icon: 'phone_android_rounded', color: 'purple'),
    (name: tr('Credit Card'), icon: 'credit_card_rounded', color: 'teal'),
    (name: tr('Savings'), icon: 'savings_rounded', color: 'amber'),
  ];

  @override
  void initState() {
    super.initState();
    if (widget.wallet != null) {
      _nameCtrl.text = widget.wallet!.name;
      _balanceCtrl.text = editableAmount(widget.wallet!.initialBalance);
      _selectedIcon = widget.wallet!.icon;
      _selectedColor = widget.wallet!.color;
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _balanceCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) {
      return showNotice(context, tr('Enter a wallet name'));
    }

    final initialBalance = _balanceCtrl.text.trim().isEmpty ? 0.0 : parseAmount(_balanceCtrl.text);
    if (initialBalance == null) return showNotice(context, tr('The starting balance is not a number'));

    setState(() => _isSaving = true);
    final db = ref.read(databaseProvider);

    try {
      if (isEditing) {
        await db.updateWallet(WalletsCompanion(
          id: Value(widget.wallet!.id),
          name: Value(name),
          icon: Value(_selectedIcon),
          color: Value(_selectedColor),
          initialBalance: Value(initialBalance),
          createdAt: Value(widget.wallet!.createdAt),
        ));
        ref.read(activityLogProvider.notifier).log(
          type: 'update',
          entityType: 'wallet',
          entityTitle: name,
        );
      } else {
        await db.addWallet(WalletsCompanion(
          name: Value(name),
          icon: Value(_selectedIcon),
          color: Value(_selectedColor),
          initialBalance: Value(initialBalance),
          createdAt: Value(DateTime.now()),
        ));
        ref.read(activityLogProvider.notifier).log(
          type: 'add',
          entityType: 'wallet',
          entityTitle: name,
        );
      }

      if (mounted) Navigator.pop(context);
    } catch (e) {
      setState(() => _isSaving = false);
      if (mounted) {
        showNotice(context, tr('Could not save: {0}', [e]));
      }
    }
  }

  Future<void> _delete() async {
    if (!isEditing) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('Delete Wallet?')),
        content: Text(
          tr('Are you sure you want to delete "{0}"? Its entries stay, without a wallet.', [widget.wallet!.name]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Cancel'))),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: context.me.bad),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(tr('Delete')),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    final db = ref.read(databaseProvider);
    await db.deleteWallet(widget.wallet!.id);
    ref.read(activityLogProvider.notifier).log(
      type: 'delete',
      entityType: 'wallet',
      entityTitle: widget.wallet!.name,
    );
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final me = context.me;
    return FormSheet(
      title: isEditing ? tr('Edit wallet') : tr('Add wallet'),
      actions: [
        if (isEditing)
          IconButton(
            icon: const Icon(Icons.delete_outline_rounded),
            tooltip: tr('Delete wallet'),
            onPressed: _delete,
          ),
      ],
      children: [
        if (!isEditing) ...[
          Wrap(
            spacing: 8,
            children: [
              for (final p in _presets)
                ActionChip(
                  label: Text(p.name),
                  onPressed: () => setState(() {
                    _nameCtrl.text = p.name;
                    _selectedIcon = p.icon;
                    _selectedColor = p.color;
                  }),
                ),
            ],
          ),
          const SizedBox(height: 12),
        ],
        TextField(
          controller: _nameCtrl,
          textCapitalization: TextCapitalization.words,
          decoration: InputDecoration(hintText: tr('Name')),
        ),
        SheetLabel(tr('Starting balance')),
        TextField(
          controller: _balanceCtrl,
          keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
          inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[-\d.,০-৯]'))],
          decoration: InputDecoration(
            helperText: tr('Use a minus for money you owe, such as a credit card'),
            helperMaxLines: 2,
            hintText: '0',
            prefixText: '$currencySymbol ',
          ),
        ),
        SheetLabel(tr('Icon')),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final option in _iconOptions)
              IconButton(
                icon: Icon(option.icon, size: 22),
                tooltip: option.label,
                isSelected: _selectedIcon == option.key,
                onPressed: () => setState(() => _selectedIcon = option.key),
                style: IconButton.styleFrom(
                  fixedSize: const Size.square(48),
                  backgroundColor: _selectedIcon == option.key ? me.accent : me.fill,
                  foregroundColor: _selectedIcon == option.key ? me.onAccent : me.ink,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
          ],
        ),
        SheetLabel(tr('Colour')),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final option in _colorOptions)
              Semantics(
                button: true,
                selected: _selectedColor == option.key,
                label: option.label,
                child: GestureDetector(
                  onTap: () => setState(() => _selectedColor = option.key),
                  child: Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(color: option.color, borderRadius: BorderRadius.circular(12)),
                    child: _selectedColor == option.key ? const Icon(Icons.check_rounded, color: Colors.white) : null,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 24),
        SizedBox(
          width: double.infinity,
          child: FilledButton(onPressed: _isSaving ? null : _save, child: Text(tr('Save'))),
        ),
      ],
    );
  }
}
