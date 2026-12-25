import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/database/database_provider.dart';
import 'money_provider.dart';

const _lastWalletKey = 'last_wallet_id';

/// Without a wallet no balance changes, so a new entry starts with one: the
/// one that is open, else the one that was used last.
Future<int?> likelyWallet(WidgetRef ref) async {
  final open = ref.read(selectedWalletIdProvider);
  final db = ref.read(databaseProvider);
  final last = (await SharedPreferences.getInstance()).getInt(_lastWalletKey);
  final ids = [for (final w in await db.getAllWallets()) w.id];
  return [open, last].whereType<int>().where(ids.contains).firstOrNull ?? ids.firstOrNull;
}

Future<void> rememberWallet(int? id) async {
  if (id != null) await (await SharedPreferences.getInstance()).setInt(_lastWalletKey, id);
}
