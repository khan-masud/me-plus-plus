import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import '../theme/app_colors.dart';
import '../theme/app_typography.dart';
import '../l10n/tr.dart';

class UpdateChecker {
  static const String githubRepo = 'khan-masud/me-plus-plus';

  static const _lastCheckKey = 'update_last_check';
  static const _skippedKey = 'update_skipped';

  /// The quiet check of the home screen: once a day, and not again for a
  /// version the person has put off.
  static Future<void> checkInBackground(BuildContext context) async {
    final prefs = await SharedPreferences.getInstance();
    final today = DateTime.now().toIso8601String().substring(0, 10);
    if (prefs.getString(_lastCheckKey) == today || !context.mounted) return;
    await check(context, skip: prefs.getString(_skippedKey));
    await prefs.setString(_lastCheckKey, today);
  }

  /// Shows the new version if there is one. Otherwise returns what to say.
  static Future<String?> check(BuildContext context, {String? skip}) async {
    try {
      final current = (await PackageInfo.fromPlatform()).version;
      final response = await http
          .get(Uri.https('api.github.com', '/repos/$githubRepo/releases/latest'))
          .timeout(const Duration(seconds: 8));
      if (response.statusCode != 200) return tr('Could not check for updates. Please try again later.');
      final data = jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
      final tag = data['tag_name'] as String? ?? '';
      if (!isNewer(tag, than: current)) return tr('You have the latest version.');
      if (tag == skip || !context.mounted) return null;
      _showUpdateDialog(
        context,
        tag,
        (data['body'] as String?)?.trim() ?? '',
        data['html_url'] as String? ?? 'https://github.com/$githubRepo/releases',
      );
      return null;
    } catch (_) {
      return tr('Could not check for updates. Are you online?');
    }
  }

  /// Compares 1.10.0 with 1.9; a leading v and anything after - or + is ignored.
  static bool isNewer(String version, {required String than}) {
    List<int> parts(String v) =>
        [for (final p in v.replaceFirst(RegExp('^v'), '').split(RegExp('[-+]')).first.split('.')) int.tryParse(p) ?? 0];
    final a = parts(version), b = parts(than);
    for (var i = 0; i < a.length || i < b.length; i++) {
      final x = i < a.length ? a[i] : 0, y = i < b.length ? b[i] : 0;
      if (x != y) return x > y;
    }
    return false;
  }

  static void _showUpdateDialog(
    BuildContext context,
    String version,
    String changelog,
    String downloadUrl,
  ) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        final theme = Theme.of(ctx);
        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Row(
            children: [
              Icon(Icons.system_update_rounded, color: AppColors.primary, size: 24),
              const SizedBox(width: 10),
              Text(tr('Update Available!')),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                tr('Me++ {0} is available. Make a backup before you install it.', [version]),
                style: AppTypography.bodyMedium,
              ),
              const SizedBox(height: 14),
              Text(
                tr('What is new'),
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
              ),
              const SizedBox(height: 6),
              Container(
                constraints: const BoxConstraints(maxHeight: 150),
                width: double.maxFinite,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.3),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: SingleChildScrollView(
                  child: Text(
                    changelog,
                    style: AppTypography.bodySmall,
                  ),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () async {
                Navigator.pop(ctx);
                await (await SharedPreferences.getInstance()).setString(_skippedKey, version);
              },
              child: Text(tr('Not now')),
            ),
            FilledButton(
              onPressed: () async {
                final uri = Uri.parse(downloadUrl);
                try {
                  await launchUrl(uri, mode: LaunchMode.externalApplication);
                } catch (_) {}
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: Text(tr('Download')),
            ),
          ],
        );
      },
    );
  }
}
