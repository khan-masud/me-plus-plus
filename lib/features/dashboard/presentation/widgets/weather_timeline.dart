import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:intl/intl.dart';
import '../../../../core/theme/app_typography.dart';
import '../../data/weather_provider.dart';
import '../../../../core/l10n/tr.dart';

class WeatherTimeline extends ConsumerStatefulWidget {
  const WeatherTimeline({super.key});

  @override
  ConsumerState<WeatherTimeline> createState() => _WeatherTimelineState();
}

class _WeatherTimelineState extends ConsumerState<WeatherTimeline> {
  int _selectedHourIndex = 0;
  bool _isRefreshing = false;

  Widget _message(
    ThemeData theme, {
    required IconData icon,
    required String text,
    required String action,
    required VoidCallback onTap,
  }) => Container(
    padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
    decoration: BoxDecoration(
      color: theme.colorScheme.surface,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: theme.colorScheme.outline.withValues(alpha: 0.3)),
    ),
    child: Row(
      children: [
        Icon(icon, color: theme.colorScheme.onSurfaceVariant, size: 20),
        const SizedBox(width: 12),
        Expanded(child: Text(text, style: AppTypography.bodySmall.copyWith(color: theme.colorScheme.onSurface))),
        TextButton(onPressed: onTap, child: Text(action)),
      ],
    ),
  );

  Widget _problem(ThemeData theme, Object error) => switch (error) {
    WeatherProblem.permission => _message(
      theme,
      icon: Icons.location_on_outlined,
      text: tr('See the weather where you are.'),
      action: tr('Allow location'),
      onTap: () async {
        final result = await Geolocator.requestPermission();
        if (result == LocationPermission.deniedForever) await Geolocator.openAppSettings();
        ref.invalidate(weatherProvider);
      },
    ),
    WeatherProblem.locationOff => _message(
      theme,
      icon: Icons.location_off_outlined,
      text: tr('Location is off, so there is no weather to show.'),
      action: tr('Turn on'),
      onTap: () async {
        await Geolocator.openLocationSettings();
        ref.invalidate(weatherProvider);
      },
    ),
    _ => _message(
      theme,
      icon: Icons.cloud_off_outlined,
      text: tr('Could not load the weather.'),
      action: tr('Try again'),
      onTap: () => ref.invalidate(weatherProvider),
    ),
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final weatherAsync = ref.watch(weatherProvider);

    return weatherAsync.when(
      data: (weather) {
        final selectedIndex = _selectedHourIndex.clamp(0, weather.hourly.length - 1);
        final activeHour = weather.hourly[selectedIndex];
        final isNowSelected = selectedIndex == 0;
        final shown = isNowSelected ? weather.current : activeHour;
        final displayTemp = shown.temperature;
        final look = describeWeather(shown.code, isDay: shown.isDay);
        final displayCondition = look.label;
        final weatherIcon = look.icon;
        final weatherAccentColor = isDark ? Color.lerp(look.color, Colors.white, .35)! : look.color;

        return Container(
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: weatherAccentColor.withValues(alpha: isDark ? 0.25 : 0.16), width: 1.2),
            boxShadow: [
              BoxShadow(
                color: isDark ? Colors.black.withValues(alpha: 0.25) : weatherAccentColor.withValues(alpha: 0.05),
                blurRadius: 14,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── Header: Location Pin + Refresh Action ──
              Row(
                children: [
                  Icon(Icons.location_on_outlined, size: 15, color: theme.colorScheme.primary),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      weather.locationName,
                      style: AppTypography.labelMedium.copyWith(
                        color: theme.colorScheme.onSurface,
                        fontWeight: FontWeight.w600,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  // Refresh Action Button
                  GestureDetector(
                    onTap: () async {
                      if (_isRefreshing) return;
                      HapticFeedback.lightImpact();
                      setState(() => _isRefreshing = true);
                      await refreshWeather(ref);
                      await Future.delayed(const Duration(milliseconds: 800));
                      if (mounted) setState(() => _isRefreshing = false);
                    },
                    child: AnimatedRotation(
                      turns: _isRefreshing ? 1.0 : 0.0,
                      duration: const Duration(milliseconds: 600),
                      curve: Curves.easeInOut,
                      child: Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.4),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.refresh_rounded,
                          semanticLabel: tr('Refresh weather'),
                          size: 14,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 14),

              // ── Temperature & Condition Row ──
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  // Current / Selected Temperature
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${displayTemp.round()}°C',
                          style: AppTypography.headingLarge.copyWith(
                            color: theme.colorScheme.onSurface,
                            fontWeight: FontWeight.w800,
                            fontSize: 32,
                            height: 1.0,
                            letterSpacing: -0.5,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: weatherAccentColor.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                displayCondition,
                                style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: weatherAccentColor),
                              ),
                            ),
                            if (!isNowSelected) ...[
                              const SizedBox(width: 6),
                              Text(
                                DateFormat('ha').format(activeHour.time).toLowerCase(),
                                style: AppTypography.bodySmall.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),

                  // Weather Icon Badge
                  Container(
                    width: 54,
                    height: 54,
                    decoration: BoxDecoration(
                      color: weatherAccentColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: weatherAccentColor.withValues(alpha: 0.25)),
                    ),
                    child: Icon(weatherIcon, size: 28, color: weatherAccentColor),
                  ),
                ],
              ),

              const SizedBox(height: 14),

              // ── High / Low Temp Indicator Strip ──
              Row(
                children: [
                  Icon(Icons.thermostat_outlined, size: 14, color: theme.colorScheme.onSurfaceVariant),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      tr('High: {0}°  •  Low: {1}°', [weather.maxTemp.round(), weather.minTemp.round()]),
                      style: AppTypography.bodySmall.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
              if (weather.airQuality != null || weather.uvIndex != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    [
                      if (weather.airQuality case final aqi?) tr('Air: {0} ({1})', [airQualityLabel(aqi), aqi]),
                      if (weather.uvIndex case final uv?) tr('UV index {0}', [uv.round()]),
                    ].join('  •  '),
                    style: AppTypography.bodySmall.copyWith(color: theme.colorScheme.onSurfaceVariant),
                  ),
                ),

              const SizedBox(height: 12),
              Divider(height: 1, color: theme.colorScheme.outline.withValues(alpha: isDark ? 0.12 : 0.08)),
              const SizedBox(height: 10),

              // ── Interactive Hourly Timeline Strip ──
              SizedBox(
                height: 52 + MediaQuery.textScalerOf(context).scale(32),
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  physics: const BouncingScrollPhysics(),
                  itemCount: weather.hourly.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 6),
                  itemBuilder: (context, index) {
                    final item = weather.hourly[index];
                    final isSelected = index == _selectedHourIndex;
                    final isNow = index == 0;
                    final itemLook = describeWeather(item.code, isDay: item.isDay);
                    final hourIcon = itemLook.icon;
                    final hourColor = isDark ? Color.lerp(itemLook.color, Colors.white, .35)! : itemLook.color;

                    return GestureDetector(
                      onTap: () {
                        HapticFeedback.selectionClick();
                        setState(() => _selectedHourIndex = index);
                      },
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        width: 62,
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        decoration: BoxDecoration(
                          color:
                              isSelected
                                  ? hourColor.withValues(alpha: isDark ? 0.25 : 0.12)
                                  : theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.3),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: isSelected ? hourColor : theme.colorScheme.outline.withValues(alpha: 0.1),
                            width: isSelected ? 1.5 : 1.0,
                          ),
                          boxShadow:
                              isSelected
                                  ? [
                                    BoxShadow(
                                      color: hourColor.withValues(alpha: 0.15),
                                      blurRadius: 6,
                                      offset: const Offset(0, 2),
                                    ),
                                  ]
                                  : null,
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              isNow ? tr('Now') : DateFormat('ha').format(item.time).toLowerCase(),
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: isSelected || isNow ? FontWeight.bold : FontWeight.w500,
                                color: isSelected ? theme.colorScheme.onSurface : theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                            Icon(
                              hourIcon,
                              size: 18,
                              color: isSelected ? hourColor : theme.colorScheme.onSurfaceVariant,
                            ),
                            Text(
                              '${item.temperature.round()}°',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: isSelected ? hourColor : theme.colorScheme.onSurface,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
      loading:
          () => Container(
            height: 170,
            decoration: BoxDecoration(
              color: theme.colorScheme.surface,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: theme.colorScheme.outline.withValues(alpha: isDark ? 0.15 : 0.08)),
            ),
            child: const Center(
              child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.2)),
            ),
          ),
      error: (error, _) => _problem(theme, error),
    );
  }
}
