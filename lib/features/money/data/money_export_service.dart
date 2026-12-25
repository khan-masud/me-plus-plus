import 'dart:io';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../../../core/database/app_database.dart';
import '../../../core/l10n/tr.dart';

class MoneyExportService {
  static Future<String> generateCsv({
    required List<Transaction> transactions,
    required DateTime month,
    List<Wallet> wallets = const [],
  }) async {
    final Map<int, String> walletMap = {for (final w in wallets) w.id: w.name};
    final monthName = DateFormat('MMMM_yyyy').format(month);
    final buffer = StringBuffer();

    // CSV Header
    buffer.writeln('Date,Type,Title,Category,Amount,Wallet,Note,Recurring');

    for (final tx in transactions) {
      final dateStr = DateFormat('yyyy-MM-dd HH:mm').format(tx.date);
      final typeStr = tx.type.toUpperCase();
      final title = _escapeCsv(tx.title);
      final category = _escapeCsv(tx.category);
      final amount = tx.amount.toStringAsFixed(2);
      final wallet = _escapeCsv(walletMap[tx.walletId] ?? '');
      final note = _escapeCsv(tx.note ?? '');
      final recurring = tx.isRecurring ? (tx.recurringPattern ?? 'Yes') : 'No';

      buffer.writeln('$dateStr,$typeStr,$title,$category,$amount,$wallet,$note,$recurring');
    }

    final directory = await getTemporaryDirectory();
    final filePath = '${directory.path}/Transactions_$monthName.csv';
    final file = File(filePath);
    // Excel only reads Bangla and ৳ correctly with a byte order mark.
    await file.writeAsString('\uFEFF$buffer');

    return filePath;
  }

  static Future<void> exportAndShareCsv({
    required List<Transaction> transactions,
    required DateTime month,
    List<Wallet> wallets = const [],
  }) async {
    final filePath = await generateCsv(
      transactions: transactions,
      month: month,
      wallets: wallets,
    );
    final monthName = DateFormat('MMMM yyyy').format(month);
    await Share.shareXFiles(
      [XFile(filePath)],
      subject: tr('Transaction Statement — {0}', [monthName]),
      text: tr('Here is the transaction statement for {0} exported from Me++.', [monthName]),
    );
  }

  static String _escapeCsv(String value) {
    // A spreadsheet would run these as formulas.
    if (value.isNotEmpty && '=+-@'.contains(value[0])) value = "'$value";
    if (value.contains(',') || value.contains('"') || value.contains('\n') || value.contains('\r')) {
      return '"${value.replaceAll('"', '""')}"';
    }
    return value;
  }
}
