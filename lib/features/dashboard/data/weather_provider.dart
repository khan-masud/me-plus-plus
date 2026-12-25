import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/l10n/tr.dart';

enum WeatherProblem implements Exception { permission, locationOff, offline }

class HourlyWeather {
  const HourlyWeather({required this.time, required this.temperature, required this.code, required this.isDay});

  final DateTime time;
  final double temperature;

  /// WMO weather code.
  final int code;
  final bool isDay;
}

class WeatherInfo {
  const WeatherInfo({
    required this.locationName,
    required this.current,
    required this.maxTemp,
    required this.minTemp,
    required this.hourly,
    this.uvIndex,
    this.airQuality,
  });

  final String locationName;
  final HourlyWeather current;
  final double maxTemp;
  final double minTemp;
  final List<HourlyWeather> hourly;

  /// Today's highest UV index.
  final double? uvIndex;

  /// US AQI.
  final int? airQuality;
}

({String label, IconData icon, Color color}) describeWeather(int code, {required bool isDay}) => switch (code) {
  0 => (
    label: isDay ? tr('Sunny') : tr('Clear sky'),
    icon: isDay ? Icons.wb_sunny_outlined : Icons.nights_stay_outlined,
    color: isDay ? const Color(0xFFB45309) : const Color(0xFF6366F1),
  ),
  1 || 2 => (label: tr('Partly cloudy'), icon: Icons.wb_cloudy_outlined, color: const Color(0xFF0284C7)),
  3 => (label: tr('Cloudy'), icon: Icons.cloud_outlined, color: const Color(0xFF0284C7)),
  45 || 48 => (label: tr('Fog'), icon: Icons.foggy, color: const Color(0xFF64748B)),
  >= 51 && <= 57 => (label: tr('Drizzle'), icon: Icons.water_drop_outlined, color: const Color(0xFF0284C7)),
  >= 61 && <= 67 || >= 80 && <= 82 => (label: tr('Rain'), icon: Icons.water_drop_outlined, color: const Color(0xFF0369A1)),
  >= 71 && <= 77 || 85 || 86 => (label: tr('Snow'), icon: Icons.ac_unit_rounded, color: const Color(0xFF0EA5E9)),
  >= 95 => (label: tr('Thunderstorm'), icon: Icons.thunderstorm_outlined, color: const Color(0xFF7C3AED)),
  _ => (label: tr('Cloudy'), icon: Icons.cloud_outlined, color: const Color(0xFF0284C7)),
};

String airQualityLabel(int aqi) => switch (aqi) {
  <= 50 => tr('Good'),
  <= 100 => tr('Moderate'),
  <= 150 => tr('Unhealthy for sensitive groups'),
  <= 200 => tr('Unhealthy'),
  <= 300 => tr('Very unhealthy'),
  _ => tr('Hazardous'),
};

/// Reads the answers of api.open-meteo.com. [air] may be missing.
WeatherInfo parseWeather(
  Map<String, dynamic> forecast, {
  Map<String, dynamic>? air,
  required String locationName,
  required DateTime now,
}) {
  final hourly = forecast['hourly'] as Map<String, dynamic>;
  final times = (hourly['time'] as List).cast<String>();
  final hours = [
    for (final (i, time) in times.indexed)
      if (hourly['temperature_2m'][i] != null)
        HourlyWeather(
          time: DateTime.parse(time),
          temperature: (hourly['temperature_2m'][i] as num).toDouble(),
          code: (hourly['weather_code'][i] as num?)?.toInt() ?? 3,
          isDay: hourly['is_day'][i] == 1,
        ),
  ];
  final from = DateTime(now.year, now.month, now.day, now.hour);
  final current = forecast['current'] as Map<String, dynamic>;
  final daily = forecast['daily'] as Map<String, dynamic>;
  return WeatherInfo(
    locationName: locationName,
    current: HourlyWeather(
      time: now,
      temperature: (current['temperature_2m'] as num).toDouble(),
      code: (current['weather_code'] as num).toInt(),
      isDay: current['is_day'] == 1,
    ),
    maxTemp: (daily['temperature_2m_max'][0] as num).toDouble(),
    minTemp: (daily['temperature_2m_min'][0] as num).toDouble(),
    uvIndex: (daily['uv_index_max']?[0] as num?)?.toDouble(),
    airQuality: (air?['current']?['us_aqi'] as num?)?.round(),
    hourly: hours.where((h) => !h.time.isBefore(from)).take(24).toList(),
  );
}

const _cacheKey = 'weather_cache';
const _cacheFor = Duration(minutes: 30);

/// Weather where the phone is. Never asks for permission by itself: that
/// happens when the person taps the button on the card.
final weatherProvider = FutureProvider<WeatherInfo>((ref) async {
  final prefs = await SharedPreferences.getInstance();
  Map<String, dynamic>? cached;
  try {
    cached = jsonDecode(prefs.getString(_cacheKey) ?? 'null') as Map<String, dynamic>?;
  } catch (_) {
    cached = null;
  }
  final now = DateTime.now();
  WeatherInfo? read(Map<String, dynamic>? data) {
    if (data == null) return null;
    try {
      final info = parseWeather(data['forecast'], air: data['air'], locationName: data['place'], now: now);
      return info.hourly.isEmpty ? null : info;
    } catch (_) {
      return null;
    }
  }

  final age = cached == null ? null : now.difference(DateTime.fromMillisecondsSinceEpoch(cached['at'] as int));
  if (age != null && !age.isNegative && age < _cacheFor) {
    final info = read(cached);
    if (info != null) return info;
  }

  final permission = await Geolocator.checkPermission();
  if (permission != LocationPermission.whileInUse && permission != LocationPermission.always) {
    throw WeatherProblem.permission;
  }
  if (!await Geolocator.isLocationServiceEnabled()) throw WeatherProblem.locationOff;

  try {
    final position =
        await Geolocator.getLastKnownPosition() ??
        await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(accuracy: LocationAccuracy.low, timeLimit: Duration(seconds: 10)),
        );
    // About a kilometre, which is all a forecast needs.
    final at = {'latitude': position.latitude.toStringAsFixed(2), 'longitude': position.longitude.toStringAsFixed(2)};
    final (forecast, air, place) =
        await (
          _get(
            Uri.https('api.open-meteo.com', '/v1/forecast', {
              ...at,
              'current': 'temperature_2m,weather_code,is_day',
              'hourly': 'temperature_2m,weather_code,is_day',
              'daily': 'temperature_2m_max,temperature_2m_min,uv_index_max',
              'timezone': 'auto',
              'forecast_days': '2',
            }),
          ),
          _get(
            Uri.https('air-quality-api.open-meteo.com', '/v1/air-quality', {...at, 'current': 'us_aqi'}),
          ).then<Map<String, dynamic>?>((v) => v).catchError((_) => null),
          _placeName(position),
        ).wait;
    final data = {'at': now.millisecondsSinceEpoch, 'forecast': forecast, 'air': air, 'place': place};
    final info = read(data);
    if (info == null) throw WeatherProblem.offline;
    await prefs.setString(_cacheKey, jsonEncode(data));
    return info;
  } catch (_) {
    // An older forecast is better than none, as long as it still covers now.
    final info = read(cached);
    if (info != null) return info;
    throw WeatherProblem.offline;
  }
});

Future<Map<String, dynamic>> _get(Uri url) async {
  final response = await http.get(url).timeout(const Duration(seconds: 10));
  if (response.statusCode != 200) throw WeatherProblem.offline;
  return jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
}

Future<String> _placeName(Position position) async {
  try {
    final places = await placemarkFromCoordinates(
      position.latitude,
      position.longitude,
    ).timeout(const Duration(seconds: 5));
    final place = places.first;
    final near = [place.subLocality, place.locality].whereType<String>().where((p) => p.isNotEmpty).toSet();
    if (near.isNotEmpty) return near.join(', ');
    return [
      place.subAdministrativeArea,
      place.administrativeArea,
      place.country,
    ].whereType<String>().firstWhere((p) => p.isNotEmpty);
  } catch (_) {
    return tr('Your location');
  }
}

/// Fetches again even when the last answer is recent.
Future<void> refreshWeather(WidgetRef ref) async {
  final prefs = await SharedPreferences.getInstance();
  try {
    final cached = jsonDecode(prefs.getString(_cacheKey) ?? 'null') as Map<String, dynamic>?;
    if (cached != null) await prefs.setString(_cacheKey, jsonEncode({...cached, 'at': 0}));
  } catch (_) {
    await prefs.remove(_cacheKey);
  }
  ref.invalidate(weatherProvider);
}
