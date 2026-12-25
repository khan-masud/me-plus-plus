import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/database/connection/connection.dart';
import '../../core/services/notification_service.dart';
import '../../core/services/usage_reports.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/money.dart';
import '../../providers/currency_provider.dart';
import '../../providers/language_provider.dart';
import '../../providers/profile_provider.dart';
import '../settings/presentation/widgets/backup_section.dart';
import '../settings/presentation/widgets/choice_dialog.dart';
import '../../core/l10n/tr.dart';

const _doneKey = 'onboarding_done';

/// Set before the first frame. People who update keep their data and settings,
/// so they are not welcomed again.
bool needsOnboarding = false;

Future<void> loadOnboarding() async {
  final done = (await SharedPreferences.getInstance()).getBool(_doneKey) ?? false;
  needsOnboarding = !done && !await databaseExists();
}

class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key, required this.onDone});

  final VoidCallback onDone;

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final _name = TextEditingController();
  bool? _reminders;
  bool _reports = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _finish() async {
    if (_name.text.trim().isNotEmpty) await ref.read(userProfileProvider.notifier).saveName(_name.text);
    if (_reports) await UsageReports.setOn(true);
    await (await SharedPreferences.getInstance()).setBool(_doneKey, true);
    needsOnboarding = false;
    widget.onDone();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final currency = ref.watch(currencyProvider);
    final muted = AppTypography.bodyMedium.copyWith(color: scheme.onSurfaceVariant);

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 32, 20, 16),
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: Image.asset('assets/logo.png', width: 64, height: 64, excludeFromSemantics: true),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(tr('Welcome to Me++').replaceAll('++', '\u2060+\u2060+'), style: AppTypography.displayMedium.copyWith(color: scheme.onSurface)),
                  const SizedBox(height: 8),
                  Text(
                    tr('Tasks, routines, money, notes and diary in one place. Everything you write stays on this phone.'),
                    style: muted,
                  ),
                  const SizedBox(height: 28),
                  TextField(
                    controller: _name,
                    maxLength: 40,
                    textCapitalization: TextCapitalization.words,
                    decoration: InputDecoration(labelText: tr('What should we call you?'), counterText: ''),
                  ),
                  const SizedBox(height: 8),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.translate_rounded),
                    title: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: SegmentedButton<AppLanguage>(
                      showSelectedIcon: false,
                      segments: [for (final l in AppLanguage.values) ButtonSegment(value: l, label: Text(l.label))],
                      selected: {ref.watch(languageProvider)},
                      onSelectionChanged: (s) => ref.read(languageProvider.notifier).choose(s.single),
                      ),
                    ),
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.payments_outlined),
                    title: Text(tr('Currency')),
                    subtitle: Text('${currency.name} (${currency.symbol.trim()})'),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () async {
                      final choice = await showChoice(
                        context,
                        title: tr('Currency'),
                        current: currency,
                        options: {for (final c in currencies) c: '${c.name} (${c.symbol.trim()})'},
                      );
                      if (choice != null) await ref.read(currencyProvider.notifier).choose(choice);
                    },
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    secondary: const Icon(Icons.notifications_none_rounded),
                    title: Text(tr('Reminders')),
                    subtitle: Text(
                      _reminders == false
                          ? tr('Not allowed. You can change this in the phone settings.')
                          : tr('For tasks, routines, birthdays and debts'),
                    ),
                    value: _reminders ?? false,
                    onChanged: (on) async {
                      if (!on) return;
                      final allowed = await NotificationService().requestPermission();
                      if (mounted) setState(() => _reminders = allowed);
                    },
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    secondary: const Icon(Icons.bug_report_outlined),
                    title: Text(tr('Share crash and usage reports')),
                    subtitle: Text(
                      tr('Crashes and the names of screens you open go to Google Firebase. Never what you write.'),
                    ),
                    value: _reports,
                    onChanged: (on) => setState(() => _reports = on),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  FilledButton(
                    onPressed: _finish,
                    child: Padding(padding: EdgeInsets.symmetric(vertical: 6), child: Text(tr('Start'))),
                  ),
                  TextButton(
                    onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                      builder: (_) => Scaffold(
                        appBar: AppBar(title: Text(tr('Restore a backup'))),
                        body: ListView(padding: const EdgeInsets.all(16), children: const [BackupSection()]),
                      ),
                    )),
                    child: Text(tr('I have a backup')),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
