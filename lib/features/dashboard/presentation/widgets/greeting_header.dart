import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../../core/services/reminder_planner.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../providers/profile_provider.dart';
import '../../../todo/data/todo_provider.dart';
import '../../../routine/data/routine_provider.dart';
import '../../../../core/l10n/tr.dart';

class GreetingHeader extends ConsumerWidget {
  const GreetingHeader({super.key});

  static IconData _icon(int hour) => switch (hour) {
    < 5 => Icons.nights_stay_outlined,
    < 12 => Icons.wb_sunny_outlined,
    < 17 => Icons.light_mode_outlined,
    < 21 => Icons.wb_twilight_rounded,
    _ => Icons.nights_stay_outlined,
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final now = DateTime.now();
    final profile = ref.watch(userProfileProvider);
    final profileImage = profile.imageProvider;

    final displayName = profile.name.trim().isEmpty ? 'User' : profile.name.trim();
    final initials = displayName.isEmpty ? 'U' : displayName.substring(0, 1).toUpperCase();

    final tasks = ref.watch(todoStatsProvider).valueOrNull?.today;
    final routines = ref.watch(todayRoutineProgressProvider).valueOrNull;
    final totalItems = (tasks?.total ?? 0) + (routines?.total ?? 0);
    final completedItems = (tasks?.done ?? 0) + (routines?.done ?? 0);
    final progressFraction = totalItems > 0 ? (completedItems / totalItems).clamp(0.0, 1.0) : 0.0;
    final progressPercent = (progressFraction * 100).toInt();

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors:
              isDark
                  ? const [
                    Color(0xFF1E1B4B), // Deep Slate Indigo
                    Color(0xFF311042), // Deep Violet
                  ]
                  : const [
                    Color(0xFF4338CA), // Royal Indigo
                    Color(0xFF6D28D9), // Vibrant Purple
                  ],
        ),
        boxShadow: [
          BoxShadow(
            color: (isDark ? Colors.black : const Color(0xFF4338CA)).withValues(alpha: isDark ? 0.35 : 0.22),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Top Row: Time Greeting + Avatar ──
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Greeting Pill with Outline Icon
                      Row(
                        children: [
                          Icon(_icon(now.hour), color: Colors.white70, size: 16),
                          const SizedBox(width: 6),
                          Text(
                            greetingFor(now.hour),
                            style: AppTypography.labelMedium.copyWith(
                              color: Colors.white70,
                              fontWeight: FontWeight.w600,
                              letterSpacing: 0.3,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),

                      // User Name
                      Text(
                        displayName,
                        style: AppTypography.headingLarge.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                          fontSize: 22,
                          letterSpacing: -0.3,
                        ),
                      ),
                      const SizedBox(height: 2),

                      // Formatted Date
                      Text(
                        DateFormat.yMMMMEEEEd().format(now),
                        style: AppTypography.bodySmall.copyWith(
                          color: Colors.white.withValues(alpha: 0.75),
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),

                IconButton(
                  tooltip: tr('Search everything'),
                  icon: const Icon(Icons.search_rounded, color: Colors.white),
                  onPressed: () => Navigator.of(context).pushNamed('/search'),
                ),
                // User Avatar
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.18),
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white.withValues(alpha: 0.4), width: 1.5),
                    boxShadow: [
                      BoxShadow(color: Colors.black.withValues(alpha: 0.15), blurRadius: 8, offset: const Offset(0, 3)),
                    ],
                  ),
                  padding: const EdgeInsets.all(2),
                  child: ClipOval(
                    child:
                        profileImage != null
                            ? Image(
                              image: profileImage,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => _initialAvatar(initials),
                            )
                            : _initialAvatar(initials),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 20),

            // ── Live Productivity Completion Progress Bar ──
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.bolt_rounded, size: 16, color: Color(0xFFFBBF24)), // Amber bolt
                      const SizedBox(width: 6),
                      Text(
                        tr('Today\'s Progress'),
                        style: AppTypography.labelMedium.copyWith(color: Colors.white, fontWeight: FontWeight.bold),
                      ),
                      const Spacer(),
                      Text(
                        totalItems > 0 ? tr('{0} of {1}', [completedItems, totalItems]) : tr('Nothing planned'),
                        style: AppTypography.labelSmall.copyWith(
                          color: Colors.white.withValues(alpha: 0.85),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '$progressPercent%',
                        style: AppTypography.labelMedium.copyWith(
                          color: const Color(0xFF34D399), // Emerald
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),

                  // Progress Bar Track
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(
                      value: totalItems > 0 ? progressFraction : 0.0,
                      minHeight: 6,
                      backgroundColor: Colors.white.withValues(alpha: 0.2),
                      valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFF34D399)),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _initialAvatar(String initials) {
    return Container(
      color: Colors.white.withValues(alpha: 0.2),
      alignment: Alignment.center,
      child: Text(initials, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 20, color: Colors.white)),
    );
  }
}
