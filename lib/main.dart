import 'dart:async';
import 'dart:ui' as ui;

import 'package:drift/drift.dart' show TableUpdateQuery;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'core/services/analytics_service.dart';
import 'core/services/backup_service.dart';
import 'core/services/notification_service.dart';
import 'core/services/reminder_navigation.dart';
import 'core/services/reminder_sync.dart';
import 'core/services/unused_images.dart';
import 'core/utils/recurrence.dart';
import 'core/database/app_database.dart';
import 'core/database/database_provider.dart';
import 'providers/notification_preferences_provider.dart';
import 'providers/profile_provider.dart';
import 'app.dart';

// Global navigator key to show dialogs from anywhere (like system share intent)
final GlobalKey<NavigatorState> globalNavigatorKey = GlobalKey<NavigatorState>();

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Initialize Firebase (mobile platforms)
  if (!kIsWeb) {
    try {
      await Firebase.initializeApp();

      // Enable Crashlytics (auto-captures Flutter errors)
      FlutterError.onError = (details) {
        FirebaseCrashlytics.instance.recordFlutterFatalError(details);
      };
      ui.PlatformDispatcher.instance.onError = (error, stack) {
        FirebaseCrashlytics.instance.recordError(error, stack, fatal: true);
        return true;
      };

      // Initialize analytics
      AnalyticsService().init();
    } catch (e) {
      debugPrint('Firebase init error: $e');
    }
  }

  // Load environment variables
  try {
    await dotenv.load(fileName: ".env");
  } catch (e) {
    debugPrint('Dotenv load error: $e');
  }

  if (!kIsWeb) {
    await NotificationService().init(onOpen: openReminderTarget);
    await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(statusBarColor: Colors.transparent));
  }

  runApp(const AppRestart(child: _AppWithStartupTasks()));
}

/// Owns the provider scope, so that a restored backup can start the app over
/// with fresh state instead of patching every provider.
class AppRestart extends StatefulWidget {
  const AppRestart({super.key, required this.child});

  final Widget child;

  static void restart(BuildContext context) => context.findAncestorStateOfType<_AppRestartState>()?._restart();

  @override
  State<AppRestart> createState() => _AppRestartState();
}

class _AppRestartState extends State<AppRestart> {
  bool _visible = true;

  void _restart() {
    // One empty frame in between: the navigator has a global key, which would
    // otherwise carry its old routes into the new tree.
    setState(() => _visible = false);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => _visible = true);
    });
  }

  @override
  Widget build(BuildContext context) =>
      _visible ? ProviderScope(child: widget.child) : const ColoredBox(color: Colors.black);
}

/// Wrapper widget to run startup tasks that need provider access
class _AppWithStartupTasks extends ConsumerStatefulWidget {
  const _AppWithStartupTasks();

  @override
  ConsumerState<_AppWithStartupTasks> createState() => _AppWithStartupTasksState();
}

class _AppWithStartupTasksState extends ConsumerState<_AppWithStartupTasks> with WidgetsBindingObserver {
  StreamSubscription<void>? _dataChanges;
  Timer? _debounce;
  VoidCallback? _stopActions;
  DateTime _syncedOn = DateTime.now();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final db = ref.read(databaseProvider);
    if (!kIsWeb) {
      _stopActions = NotificationService().listenForActions(db);
      _dataChanges = db
          .tableUpdates(TableUpdateQuery.onAllTables([
            db.todos,
            db.routines,
            db.routineItems,
            db.routineCompletions,
            db.habits,
            db.habitCompletions,
            db.birthdays,
            db.debts,
          ]))
          .listen((_) => _queueSync());
    }
    ref.listenManual(notificationPreferencesProvider, (_, __) => _queueSync());
    ref.listenManual(userProfileProvider.select((p) => p.name), (_, __) => _queueSync());
    WidgetsBinding.instance.addPostFrameCallback((_) => _startup(db));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _stopActions?.call();
    _debounce?.cancel();
    _dataChanges?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _onResumed();
  }

  Future<void> _onResumed() async {
    await NotificationService().refreshTimeZone();
    if (!mounted) return;
    if (!isSameDay(_syncedOn, DateTime.now())) await _dailyJobs(ref.read(databaseProvider));
    _queueSync();
  }

  Future<void> _startup(AppDatabase db) async {
    if (kIsWeb) return;
    final target = await NotificationService().launchTarget();
    if (target != null) openReminderTarget(target);
    await NotificationService().requestPermission();
    await _dailyJobs(db);
    _queueSync();
  }

  /// Work that has to happen once on every day the app is used.
  Future<void> _dailyJobs(AppDatabase db) async {
    _syncedOn = DateTime.now();
    try {
      await db.generateDueRecurring();
      await db.purgeExpiredTrash();
      if (!kIsWeb) await deleteUnusedImages(db);
      await AppBackupService(db).runAutoBackupIfDue();
    } catch (e, stack) {
      debugPrint('Daily jobs failed: $e\n$stack');
    }
  }

  void _queueSync() {
    if (kIsWeb) return;
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 500), () async {
      if (!mounted) return;
      try {
        await syncReminders(ref.read(databaseProvider));
      } catch (e, stack) {
        debugPrint('Reminder sync failed: $e\n$stack');
      }
    });
  }

  @override
  Widget build(BuildContext context) => const TODApp();
}
