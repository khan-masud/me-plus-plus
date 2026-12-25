import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/app_database.dart';
import '../../auth/presentation/screens/lock_screen.dart';
import '../../../core/l10n/tr.dart';

/// Whether locked entries were opened with the PIN during this visit to the
/// diary. Goes back to false when the diary closes.
final diaryUnlockedProvider = StateProvider.autoDispose<bool>((ref) => false);

extension DiaryEntryPrivacy on DiaryEntry {
  /// Safe to show in lists, the calendar and search results.
  String get publicTitle {
    if (isLocked) return tr('Locked entry');
    final text = (title ?? '').trim();
    return text.isEmpty ? tr('Diary entry') : text;
  }
}

/// Asks for the PIN when [entry] is locked and was not opened yet.
Future<bool> confirmDiaryAccess(BuildContext context, WidgetRef ref, DiaryEntry entry) async {
  if (!entry.isLocked || ref.read(diaryUnlockedProvider)) return true;
  final ok = await confirmIdentity(context, ref, reason: tr('Enter your PIN to open this entry'));
  if (ok && context.mounted) ref.read(diaryUnlockedProvider.notifier).state = true;
  return ok;
}
