import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/tr.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/me_widgets.dart';
import '../../../../providers/dashboard_preferences_provider.dart';
import '../../data/daily_info_provider.dart';

/// The quote of the day, and what happened on this day in history.
class DailyReading extends ConsumerWidget {
  const DailyReading({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final prefs = ref.watch(dashboardPreferencesProvider);
    final info = ref.watch(dailyInfoProvider).valueOrNull;
    if (info == null) return const SizedBox.shrink();
    final me = context.me;
    final event = prefs.showDailyEvents ? info.historicalEvent : null;
    final body = AppTypography.bodyMedium.copyWith(color: me.ink);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (prefs.showDailyMotivation) ...[
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(info.quote, style: body),
                    const SizedBox(height: 2),
                    Text(info.author, style: body.copyWith(fontSize: 14, color: me.mute)),
                  ],
                ),
              ),
              IconButton(
                icon: Icon(Icons.copy_rounded, size: 20, color: me.mute),
                tooltip: tr('Copy Quote'),
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: '"${info.quote}" - ${info.author}'));
                  ScaffoldMessenger.of(context)
                      .showSnackBar(SnackBar(content: Text(tr('Quote copied to clipboard!'))));
                },
              ),
            ],
          ),
        ],
        if (event != null) ...[
          if (prefs.showDailyMotivation) const SizedBox(height: 16),
          SectionHead(tr('On this day')),
          Text(event, style: body),
        ],
      ],
    );
  }
}
