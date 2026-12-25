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
      _say('Something went wrong. Your data was not changed.');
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
      _say('Backup saved');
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
    const labels = {
      'todos': 'tasks',
      'notes': 'notes',
      'transactions': 'transactions',
      'diary_entries': 'diary entries',
      'habits': 'habits',
      'links': 'links',
    };
    final summary = [
      for (final e in labels.entries)
        if ((preview.counts[e.key] ?? 0) > 0) '${preview.counts[e.key]} ${e.value}',
    ].join(', ');
    final date = preview.createdAt == null ? 'an unknown date' : DateFormat.yMMMMd().add_jm().format(preview.createdAt!);
    return await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Replace all data?'),
            content: Text('This backup is from $date${summary.isEmpty ? ' and is empty' : ' and has $summary'}.\n\n'
                'Everything now in the app is replaced. You can undo this from Settings.'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: AppColors.error),
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Replace'),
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
        title: const Text('Copies on this phone'),
        children: [
          if (backups.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 24, vertical: 8),
              child: Text('No copies yet. One is made on each day you open the app.'),
            ),
          for (final b in backups)
            ListTile(
              title: Text(b.name == AppBackupService.beforeRestoreName ? 'Before the last restore' : 'Automatic copy'),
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
      title: 'Data & backups',
      icon: Icons.storage_outlined,
      children: [
        SettingsTile(
          icon: Icons.download_outlined,
          iconColor: AppColors.success,
          title: _busy ? 'Working...' : 'Save a backup file',
          subtitle: last == null ? 'You have not saved one yet' : 'Last saved ${DateFormat.yMMMd().format(last)}',
          onTap: _busy ? null : () => _export(share: false),
        ),
        if (!kIsWeb)
          SettingsTile(
            icon: Icons.ios_share_rounded,
            iconColor: AppColors.info,
            title: 'Send a backup to another app',
            subtitle: 'Google Drive, email and others',
            onTap: _busy ? null : () => _export(share: true),
          ),
        SettingsTile(
          icon: Icons.restore_rounded,
          iconColor: AppColors.warning,
          title: 'Restore from a file',
          onTap: _busy ? null : _restoreFromFile,
        ),
        if (!kIsWeb)
          SettingsTile(
            icon: Icons.history_rounded,
            iconColor: AppColors.purple,
            title: 'Automatic copies',
            subtitle: 'Kept on this phone for the last 5 days of use, without photos',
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
        title: const Text('Create a backup'),
        content: Form(
          key: _form,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Protect with a password'),
                  value: _protect,
                  onChanged: (v) => setState(() => _protect = v),
                ),
                if (_protect) ...[
                  TextFormField(
                    controller: _password,
                    obscureText: true,
                    decoration: const InputDecoration(labelText: 'Password'),
                    validator: (v) => (v ?? '').length < 8 ? 'Use at least 8 characters' : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _repeat,
                    obscureText: true,
                    decoration: const InputDecoration(labelText: 'Repeat password'),
                    validator: (v) => v != _password.text ? 'The passwords do not match' : null,
                    onFieldSubmitted: (_) => _submit(),
                  ),
                  const SizedBox(height: 12),
                  const Text('Nobody can open the backup without this password, so keep it somewhere safe.'),
                ] else
                  const Text('Anyone who gets this file can read your diary, notes and money records.'),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(onPressed: _submit, child: const Text('Create')),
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
        title: const Text('Backup password'),
        content: TextField(
          controller: _password,
          autofocus: true,
          obscureText: true,
          decoration: InputDecoration(labelText: 'Password', errorText: widget.error),
          onSubmitted: (v) => Navigator.pop(context, v),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, _password.text), child: const Text('Open')),
        ],
      );
}
