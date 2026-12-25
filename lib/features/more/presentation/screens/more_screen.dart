import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/l10n/tr.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/me_widgets.dart';
import '../../../../core/widgets/notice.dart';
import '../../../../providers/theme_provider.dart';
import '../../data/tools_provider.dart';

const _appRows = {'settings', 'report_issue'};

class MoreScreen extends ConsumerStatefulWidget {
  const MoreScreen({super.key});

  @override
  ConsumerState<MoreScreen> createState() => _MoreScreenState();
}

class _MoreScreenState extends ConsumerState<MoreScreen> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _open(ToolItem tool) async {
    if (!tool.route.startsWith('https://')) {
      await Navigator.of(context).pushNamed(tool.route);
      return;
    }
    var opened = false;
    try {
      opened = await launchUrl(Uri.parse(tool.route), mode: LaunchMode.externalApplication);
    } catch (_) {}
    if (!opened && mounted) showNotice(context, tr('Could not open GitHub Issues page.'));
  }

  @override
  Widget build(BuildContext context) {
    final me = context.me;
    final pinned = ref.watch(pinnedToolsProvider);
    final query = _search.text.trim().toLowerCase();
    final found = [for (final t in allAppTools) if (query.isEmpty || t.matches(query)) t];
    final top = [for (final t in found) if (pinned.contains(t.id)) t];
    final tools = [for (final t in found) if (!pinned.contains(t.id) && !_appRows.contains(t.id)) t];
    final app = [for (final t in found) if (!pinned.contains(t.id) && _appRows.contains(t.id)) t];
    final dark = Theme.of(context).brightness == Brightness.dark;

    Widget row(ToolItem tool) => _ToolRow(
          tool: tool,
          pinned: pinned.contains(tool.id),
          onTap: () => _open(tool),
          onPin: () => ref.read(pinnedToolsProvider.notifier).toggle(tool.id),
        );

    return Scaffold(
      body: SafeArea(
        child: ListView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.fromLTRB(pagePadding, 20, pagePadding, 28),
          children: [
            PageTitle(tr('More')),
            const SizedBox(height: 14),
            TextField(
              controller: _search,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: tr('Find a tool'),
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: query.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.close_rounded),
                        tooltip: tr('Clear search'),
                        onPressed: () => setState(_search.clear),
                      ),
              ),
            ),
            const SizedBox(height: 12),
            if (found.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Text(
                  tr('No tool has that name.'),
                  textAlign: TextAlign.center,
                  style: AppTypography.bodyMedium.copyWith(color: me.mute),
                ),
              ),
            if (top.isNotEmpty) ...[SectionHead(tr('Pinned')), for (final t in top) row(t), const SizedBox(height: 20)],
            for (final t in tools) row(t),
            if (app.isNotEmpty) const SizedBox(height: 20),
            for (final t in app) row(t),
            if (query.isEmpty)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                secondary: const Icon(Icons.dark_mode_outlined),
                title: Text(tr('Dark mode'), style: AppTypography.bodyLarge.copyWith(fontWeight: FontWeight.w500)),
                value: dark,
                onChanged: (v) =>
                    ref.read(themeModeProvider.notifier).setTheme(v ? ThemeMode.dark : ThemeMode.light),
              ),
          ],
        ),
      ),
    );
  }
}

class _ToolRow extends StatelessWidget {
  const _ToolRow({required this.tool, required this.pinned, required this.onTap, required this.onPin});

  final ToolItem tool;
  final bool pinned;
  final VoidCallback onTap;
  final VoidCallback onPin;

  @override
  Widget build(BuildContext context) {
    final me = context.me;
    return LineRow(
      onTap: onTap,
      child: Row(
        children: [
          Icon(tool.icon, size: 24, color: me.ink),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  tool.label,
                  style: AppTypography.bodyLarge.copyWith(color: me.ink, fontWeight: FontWeight.w500),
                ),
                Text(tool.description, style: AppTypography.bodyMedium.copyWith(fontSize: 14, color: me.mute)),
              ],
            ),
          ),
          IconButton(
            icon: Icon(
              pinned ? Icons.push_pin_rounded : Icons.push_pin_outlined,
              size: 20,
              color: pinned ? me.accent : me.mute,
            ),
            tooltip: pinned ? tr('Unpin {0}', [tool.label]) : tr('Pin {0} to the top', [tool.label]),
            onPressed: onPin,
          ),
        ],
      ),
    );
  }
}
