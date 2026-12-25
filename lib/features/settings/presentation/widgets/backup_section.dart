import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../core/database/database_provider.dart';
import '../../../../core/services/backup_app_files.dart';
import '../../../../core/services/backup_codec.dart';
import '../../../../core/services/backup_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/settings_tile.dart';
import '../../../../main.dart';
import '../../../../providers/auth_provider.dart';
import '../../../../core/l10n/tr.dart';

class BackupSection extends ConsumerStatefulWidget {
  const BackupSection({super.key});

  @override
  ConsumerState<BackupSection> createState() => _BackupSectionState();
}

class _BackupSectionState extends ConsumerState<BackupSection> {
  bool _busy = false;
  DateTime? _lastExport;

  @override
  void initState() {
    super.initState();
    _loadLastExport();
  }

  Future<void> _loadLastExport() async {
    final millis = (await SharedPreferences.getInstance()).getInt(AppBackupService.lastExportKey);
    if (mounted && millis != null) setState(() => _lastExport = DateTime.fromMillisecondsSinceEpoch(millis));
  }

  void _say(String text) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _run(Future<void> Function(AppBackupService service) action) async {
    setState(() => _busy = true);
    try {
      await ref.read(authProvider.notifier).withoutAutoLock(() => action(AppBackupService(ref.read(databaseProvider))));
    } on BackupException catch (e) {
      _say(e.message);
    } catch (e) {
      debugPrint('Backup operation failed: $e');
      _say(tr('Something went wrong. Your data was not changed.'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _export({required bool share}) async {
    final options = await showDialog<_ExportOptions>(context: context, builder: (_) => const _ExportDialog());
    if (options == null) return;
    await _run((service) async {
      final done = share
          ? await service.exportToShareSheet(password: options.password)
          : await service.exportToFile(password: options.password) != null;
      if (!done) return;
      _say(tr('Backup saved'));
      await _loadLastExport();
    });
  }

  Future<void> _restoreFromFile() => _run((service) async {
        final bytes = await service.pickBackupFile();
        if (bytes != null) await _openAndRestore(service, bytes);
      });

  Future<void> _openAndRestore(AppBackupService service, Uint8List bytes) async {
    String? password;
    BackupPreview? preview;
    String? error;
    while (preview == null) {
      if (BackupCodec.isEncrypted(bytes)) {
        if (!mounted) return;
        password = await showDialog<String>(context: context, builder: (_) => _PasswordDialog(error: error));
        if (password == null) return;
      }
      try {
        preview = await service.open(bytes, password: password);
      } on BackupPasswordException catch (e) {
        error = e.message;
      }
    }
    if (!mounted || !await _confirm(preview)) return;
    await service.restore(preview);
    if (mounted) AppRestart.restart(context);
  }

  Future<bool> _confirm(BackupPreview preview) async {
    final labels = {
      'todos': 'tasks',
      'notes': 'notes',
      'transactions': 'transactions',
      'diary_entries': tr('diary entries'),
      'habits': 'habits',
      'links': 'links',
    };
    final summary = [
      for (final e in labels.entries)
        if ((preview.counts[e.key] ?? 0) > 0) '${preview.counts[e.key]} ${tr(e.value)}',
    ].join(', ');
    final date = preview.createdAt == null ? tr('an unknown date') : DateFormat.yMMMMd().add_jm().format(preview.createdAt!);
    return await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(tr('Replace all data?')),
            content: Text(tr('This backup is from {0}{1}.\n\n', [date, summary.isEmpty ? tr(' and is empty') : tr(' and has {0}', [summary])]) +
                tr('Everything now in the app is replaced. You can undo this from Settings.')),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Cancel'))),
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: AppColors.error),
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(tr('Replace')),
              ),
            ],
          ),
        ) ??
        false;
  }

  Future<void> _restoreLocal() async {
    final backups = await listLocalBackups();
    if (!mounted) return;
    final picked = await showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text(tr('Copies on this phone')),
        children: [
          if (backups.isEmpty)
            Padding(
              padding: EdgeInsets.symmetric(horizontal: 24, vertical: 8),
              child: Text(tr('No copies yet. One is made on each day you open the app.')),
            ),
          for (final b in backups)
            ListTile(
              title: Text(b.name == AppBackupService.beforeRestoreName ? tr('Before the last restore') : tr('Automatic copy')),
              subtitle: Text(DateFormat.yMMMMd().add_jm().format(b.modified)),
              onTap: () => Navigator.pop(ctx, b.name),
            ),
        ],
      ),
    );
    if (picked != null) await _run((service) async => _openAndRestore(service, await readLocalBackup(picked)));
  }

  @override
  Widget build(BuildContext context) {
    final last = _lastExport;
    return SettingsSection(
      title: tr('Data & backups'),
      icon: Icons.storage_outlined,
      children: [
        SettingsTile(
          icon: Icons.download_outlined,
          iconColor: AppColors.success,
          title: _busy ? tr('Working...') : tr('Save a backup file'),
          subtitle: last == null ? tr('You have not saved one yet') : tr('Last saved {0}', [DateFormat.yMMMd().format(last)]),
          onTap: _busy ? null : () => _export(share: false),
        ),
        if (!kIsWeb)
          SettingsTile(
            icon: Icons.ios_share_rounded,
            iconColor: AppColors.info,
            title: tr('Send a backup to another app'),
            subtitle: tr('Google Drive, email and others'),
            onTap: _busy ? null : () => _export(share: true),
          ),
        SettingsTile(
          icon: Icons.restore_rounded,
          iconColor: AppColors.warning,
          title: tr('Restore from a file'),
          onTap: _busy ? null : _restoreFromFile,
        ),
        if (!kIsWeb)
          SettingsTile(
            icon: Icons.history_rounded,
            iconColor: AppColors.purple,
            title: tr('Automatic copies'),
            subtitle: tr('Kept on this phone for the last 5 days of use, without photos'),
            onTap: _busy ? null : _restoreLocal,
          ),
      ],
    );
  }
}

class _ExportOptions {
  const _ExportOptions(this.password);
  final String? password;
}

class _ExportDialog extends StatefulWidget {
  const _ExportDialog();

  @override
  State<_ExportDialog> createState() => _ExportDialogState();
}

class _ExportDialogState extends State<_ExportDialog> {
  final _form = GlobalKey<FormState>();
  final _password = TextEditingController();
  final _repeat = TextEditingController();
  bool _protect = true;

  @override
  void dispose() {
    _password.dispose();
    _repeat.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_form.currentState!.validate()) return;
    Navigator.pop(context, _ExportOptions(_protect ? _password.text : null));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(tr('Create a backup')),
        content: Form(
          key: _form,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(tr('Protect with a password')),
                  value: _protect,
                  onChanged: (v) => setState(() => _protect = v),
                ),
                if (_protect) ...[
                  TextFormField(
                    controller: _password,
                    obscureText: true,
                    decoration: InputDecoration(labelText: tr('Password')),
                    validator: (v) => (v ?? '').length < 8 ? tr('Use at least 8 characters') : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _repeat,
                    obscureText: true,
                    decoration: InputDecoration(labelText: tr('Repeat password')),
                    validator: (v) => v != _password.text ? tr('The passwords do not match') : null,
                    onFieldSubmitted: (_) => _submit(),
                  ),
                  const SizedBox(height: 12),
                  Text(tr('Nobody can open the backup without this password, so keep it somewhere safe.')),
                ] else
                  Text(tr('Anyone who gets this file can read your diary, notes and money records.')),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('Cancel'))),
          FilledButton(onPressed: _submit, child: Text(tr('Create'))),
        ],
      );
}

class _PasswordDialog extends StatefulWidget {
  const _PasswordDialog({this.error});
  final String? error;

  @override
  State<_PasswordDialog> createState() => _PasswordDialogState();
}

class _PasswordDialogState extends State<_PasswordDialog> {
  final _password = TextEditingController();

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(tr('Backup password')),
        content: TextField(
          controller: _password,
          autofocus: true,
          obscureText: true,
          decoration: InputDecoration(labelText: tr('Password'), errorText: widget.error),
          onSubmitted: (v) => Navigator.pop(context, v),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('Cancel'))),
          FilledButton(onPressed: () => Navigator.pop(context, _password.text), child: Text(tr('Open'))),
        ],
      );
}
