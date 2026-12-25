import 'dart:ui';

import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Crash reports and the names of opened screens. Both stay off, in the
/// manifest too, until the person turns them on.
class UsageReports {
  UsageReports._();

  static const _key = 'share_usage_reports';
  static bool _on = false;

  static bool get isOn => _on;

  static Future<void> init() async {
    if (kIsWeb) return;
    try {
      await Firebase.initializeApp();
      final shown = FlutterError.onError;
      FlutterError.onError = (details) {
        shown?.call(details);
        if (_on) FirebaseCrashlytics.instance.recordFlutterFatalError(details);
      };
      PlatformDispatcher.instance.onError = (error, stack) {
        debugPrint('Uncaught: $error\n$stack');
        if (_on) FirebaseCrashlytics.instance.recordError(error, stack, fatal: true);
        return true;
      };
      await _apply((await SharedPreferences.getInstance()).getBool(_key) ?? false);
    } catch (e) {
      debugPrint('Reports are unavailable: $e');
    }
  }

  static Future<void> setOn(bool on) async {
    await (await SharedPreferences.getInstance()).setBool(_key, on);
    try {
      await _apply(on);
      if (!on) await FirebaseCrashlytics.instance.deleteUnsentReports();
    } catch (e) {
      debugPrint('Reports are unavailable: $e');
    }
  }

  static Future<void> _apply(bool on) async {
    _on = on;
    await FirebaseAnalytics.instance.setAnalyticsCollectionEnabled(on);
    await FirebaseCrashlytics.instance.setCrashlyticsCollectionEnabled(on);
  }

  static void screen(String name) {
    if (!_on) return;
    FirebaseAnalytics.instance.logScreenView(screenName: name).ignore();
  }
}
