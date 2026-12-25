import '../../../../providers/language_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/services/update_checker.dart';
import '../../../../core/services/usage_reports.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/utils/money.dart';
import '../../../../core/widgets/me_widgets.dart';
import '../../../../core/widgets/form_sheet.dart';
import '../../../../core/widgets/settings_tile.dart';
import '../../../../providers/currency_provider.dart';
import '../../../../providers/dashboard_preferences_provider.dart';
import '../../../../providers/notification_preferences_provider.dart';
import '../../../../providers/profile_provider.dart';
import '../../../../providers/theme_provider.dart';
import '../widgets/backup_section.dart';
import '../widgets/choice_dialog.dart';
import '../widgets/profile_sheet.dart';
import '../widgets/security_section.dart';
import 'trash_screen.dart';
import '../../../../core/l10n/tr.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  static Map<ThemeMode, String> get _themeNames => {
    ThemeMode.system: tr('Same as the phone'),
    ThemeMode.light: tr('Light'),
    ThemeMode.dark: tr('Dark'),
  };

  String _version = '';
  bool _checkingForUpdate = false;

  @override
  void initState() {
    super.initState();
    PackageInfo.fromPlatform().then((info) {
      if (mounted) setState(() => _version = '${info.version} (${info.buildNumber})');
    }).catchError((_) {});
  }

  Future<void> _checkForUpdate() async {
    setState(() => _checkingForUpdate = true);
    final message = await UpdateChecker.check(context);
    if (!mounted) return;
    setState(() => _checkingForUpdate = false);
    if (message != null) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final themeMode = ref.watch(themeModeProvider);
    final currency = ref.watch(currencyProvider);
    ref.watch(languageProvider);
    final notifications = ref.watch(notificationPreferencesProvider);
    final dashboard = ref.watch(dashboardPreferencesProvider);
    String time(TimeOfDay t) => formatClock(context, t);

    return Scaffold(
      appBar: AppBar(title: Text(tr('Settings'))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          const _ProfileCard(),
          const SizedBox(height: 24),
          SettingsSection(
            title: tr('General'),
            children: [
              SettingsTile(
                icon: Icons.translate_rounded,
                title: tr('Language'),
                subtitle: currentLanguage.label,
                onTap: () async {
                  final choice = await showChoice(
                    context,
                    title: tr('Language'),
                    current: currentLanguage,
                    options: {for (final l in AppLanguage.values) l: l.label},
                  );
                  if (choice != null) await ref.read(languageProvider.notifier).choose(choice);
                },
              ),
              SettingsTile(
                icon: Icons.dark_mode_outlined,
                title: tr('Theme'),
                subtitle: _themeNames[themeMode],
                onTap: () async {
                  final mode = await showChoice(context, title: tr('Theme'), current: themeMode, options: _themeNames);
                  if (mode != null) await ref.read(themeModeProvider.notifier).setTheme(mode);
                },
              ),
              SettingsTile(
                icon: Icons.payments_outlined,
                title: tr('Currency'),
                subtitle: '${currency.name} (${currency.symbol.trim()})',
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
            ],
          ),
          SettingsSection(
            title: tr('Home screen'),
            children: [
              SettingsTile(
                icon: Icons.wb_sunny_outlined,
                title: tr('Weather'),
                subtitle: tr('Sends your approximate location to open-meteo.com'),
                value: dashboard.showWeather,
                onChanged: ref.read(dashboardPreferencesProvider.notifier).toggleWeather,
              ),
              SettingsTile(
                icon: Icons.format_quote_rounded,
                title: tr('Quote of the day'),
                value: dashboard.showDailyMotivation,
                onChanged: ref.read(dashboardPreferencesProvider.notifier).toggleMotivation,
              ),
              SettingsTile(
                icon: Icons.history_edu_rounded,
                title: tr('On this day'),
                subtitle: tr('An event from history, from Wikipedia'),
                value: dashboard.showDailyEvents,
                onChanged: ref.read(dashboardPreferencesProvider.notifier).toggleEvents,
              ),
            ],
          ),
          const SecuritySection(),
          SettingsSection(
            title: tr('Reminders'),
            children: [
              SettingsTile(
                icon: Icons.schedule_rounded,
                title: tr('Daily routine reminder'),
                subtitle: time(notifications.routineReminderTime),
                onTap: () => _pickDailyReminderTime(context),
              ),
              SettingsTile(
                icon: Icons.notifications_active_outlined,
                title: tr('Sound and vibration'),
                subtitle: _alertModeLabel(notifications.alertMode),
                onTap: () async {
                  final mode = await showChoice(
                    context,
                    title: tr('Sound and vibration'),
                    current: notifications.alertMode,
                    options: {for (final m in ReminderAlertMode.values) m: _alertModeLabel(m)},
                  );
                  if (mode != null) await ref.read(notificationPreferencesProvider.notifier).setAlertMode(mode);
                },
              ),
              SettingsTile(
                icon: Icons.repeat_rounded,
                title: tr('Remind again about unfinished work'),
                subtitle: _intervalLabel(notifications.incompleteReminderIntervalHours),
                onTap: () async {
                  final hours = await showChoice(
                    context,
                    title: tr('Remind again'),
                    current: notifications.incompleteReminderIntervalHours,
                    options: {for (final h in NotificationPreferencesState.intervalOptions) h: _intervalLabel(h)},
                  );
                  if (hours != null) {
                    await ref.read(notificationPreferencesProvider.notifier).setIncompleteReminderIntervalHours(hours);
                  }
                },
              ),
              SettingsTile(
                icon: Icons.cake_outlined,
                title: tr('Birthday reminders'),
                subtitle: time(notifications.birthdayReminderTime),
                onTap: () => _pickBirthdayReminderTime(context),
              ),
              SettingsTile(
                icon: Icons.handshake_outlined,
                title: tr('Debt reminders'),
                subtitle: tr('On the day a debt is due'),
                value: notifications.enableDebtReminders,
                onChanged: ref.read(notificationPreferencesProvider.notifier).setEnableDebtReminders,
              ),
              if (notifications.enableDebtReminders) ...[
                SettingsTile(
                  icon: Icons.access_time_rounded,
                  title: tr('Debt reminder time'),
                  subtitle: time(notifications.debtReminderTime),
                  onTap: () => _pickDebtReminderTime(context),
                ),
                SettingsTile(
                  icon: Icons.event_available_outlined,
                  title: tr('Also one day before'),
                  value: notifications.debtRemindDayBefore,
                  onChanged: ref.read(notificationPreferencesProvider.notifier).setDebtRemindDayBefore,
                ),
              ],
            ],
          ),
          const BackupSection(),
          SettingsSection(
            title: tr('Data and privacy'),
            children: [
              SettingsTile(
                icon: Icons.delete_outline_rounded,
                title: tr('Trash'),
                subtitle: tr('Restore what you deleted in the last 30 days'),
                onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const TrashScreen())),
              ),
              SettingsTile(
                icon: Icons.bug_report_outlined,
                title: tr('Share crash and usage reports'),
                subtitle: tr('Crashes and the names of screens you open go to Google Firebase. Never what you write.'),
                value: UsageReports.isOn,
                onChanged: (on) async {
                  await UsageReports.setOn(on);
                  if (mounted) setState(() {});
                },
              ),
            ],
          ),
          SettingsSection(
            title: tr('About'),
            children: [
              SettingsTile(
                icon: Icons.system_update_alt_rounded,
                title: tr('Check for updates'),
                subtitle: _version.isEmpty ? null : tr('Version {0}', [_version]),
                trailing: _checkingForUpdate
                    ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2))
                    : null,
                onTap: _checkingForUpdate ? null : _checkForUpdate,
              ),
              SettingsTile(
                icon: Icons.code_rounded,
                title: tr('Source code'),
                subtitle: tr('Developed by Abdullah Al Masud'),
                onTap: () => launchUrl(
                  Uri.parse('https://github.com/${UpdateChecker.githubRepo}'),
                  mode: LaunchMode.externalApplication,
                ),
              ),
              SettingsTile(
                icon: Icons.article_outlined,
                title: tr('Open source licences'),
                onTap: () => showLicensePage(context: context, applicationName: 'Me++', applicationVersion: _version),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _pickDailyReminderTime(BuildContext context) async {
    final prefs = ref.read(notificationPreferencesProvider);
    final time = await showTimePicker(context: context, initialTime: prefs.routineReminderTime);
    if (time != null) {
      await ref.read(notificationPreferencesProvider.notifier).setRoutineReminderTime(time);
    }
  }

  Future<void> _pickBirthdayReminderTime(BuildContext context) async {
    final prefs = ref.read(notificationPreferencesProvider);
    final time = await showTimePicker(context: context, initialTime: prefs.birthdayReminderTime);
    if (time != null) {
      await ref.read(notificationPreferencesProvider.notifier).setBirthdayReminderTime(time);
    }
  }

  Future<void> _pickDebtReminderTime(BuildContext context) async {
    final prefs = ref.read(notificationPreferencesProvider);
    final time = await showTimePicker(context: context, initialTime: prefs.debtReminderTime);
    if (time != null) {
      await ref.read(notificationPreferencesProvider.notifier).setDebtReminderTime(time);
    }
  }

  String _alertModeLabel(ReminderAlertMode mode) => switch (mode) {
        ReminderAlertMode.ringAndVibration => tr('Sound and vibration'),
        ReminderAlertMode.ring => tr('Sound only'),
        ReminderAlertMode.vibration => tr('Vibration only'),
        ReminderAlertMode.silent => tr('Silent'),
      };

  String _intervalLabel(int hours) => switch (hours) {
        0 => tr('Never'),
        1 => tr('Every hour'),
        _ => tr('Every {0} hours', [hours]),
      };
}

class _ProfileCard extends ConsumerWidget {
  const _ProfileCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(userProfileProvider);
    final me = context.me;
    return Tile(
      padding: const EdgeInsets.all(16),
      onTap: () => showFormSheet<void>(context, const ProfileSheet()),
      child: Row(
        children: [
          CircleAvatar(
            radius: 26,
            backgroundColor: me.soft,
            backgroundImage: profile.imageProvider,
            child: profile.hasPhoto
                ? null
                : Text(
                    profile.name.characters.first.toUpperCase(),
                    style: AppTypography.headingMedium.copyWith(color: me.onSoft),
                  ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(profile.name, style: AppTypography.headingSmall.copyWith(color: me.ink)),
                Text(tr('Edit name and photo'), style: AppTypography.bodySmall.copyWith(color: me.mute)),
              ],
            ),
          ),
          Icon(Icons.chevron_right_rounded, color: me.mute),
        ],
      ),
    );
  }
}
