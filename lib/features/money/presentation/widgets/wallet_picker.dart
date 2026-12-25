import '../../../../core/l10n/tr.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/utils/money.dart';
import '../../data/money_provider.dart';

class WalletPicker extends ConsumerWidget {
  const WalletPicker({super.key, required this.selected, required this.onChanged, this.allowNone = true, this.exclude});

  final int? selected;
  final ValueChanged<int?> onChanged;

  /// Tapping the chosen wallet again clears the choice.
  final bool allowNone;
  final int? exclude;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final wallets = ref.watch(walletsProvider).valueOrNull ?? const [];
    final balances = ref.watch(walletBalancesProvider).valueOrNull ?? const {};
    return Wrap(
      spacing: 8,
      runSpacing: 4,
      children: [
        for (final w in wallets)
          if (w.id != exclude)
            ChoiceChip(
              avatar: Icon(getWalletIcon(w.icon), size: 16, color: getWalletColor(w.color)),
              label: Text('${tr(w.name)} · ${formatMoney(balances[w.id] ?? w.initialBalance)}'),
              selected: selected == w.id,
              showCheckmark: false,
              onSelected: (on) {
                if (on || allowNone) onChanged(on ? w.id : null);
              },
            ),
      ],
    );
  }
}
