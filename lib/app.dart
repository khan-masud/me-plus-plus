import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'core/theme/app_theme.dart';
import 'core/widgets/main_shell.dart';
import 'core/services/usage_reports.dart';
import 'features/onboarding/onboarding_screen.dart';
import 'features/search/search_screen.dart';
import 'features/auth/presentation/screens/lock_screen.dart';
import 'features/settings/presentation/screens/settings_screen.dart';
import 'features/notes/presentation/screens/notes_screen.dart';
import 'features/links/presentation/screens/links_screen.dart';
import 'features/stopwatch/presentation/screens/stopwatch_screen.dart';
import 'features/pomodoro/presentation/screens/pomodoro_screen.dart';
import 'features/routine/presentation/screens/routine_screen.dart';
import 'features/habits/presentation/screens/habits_screen.dart';
import 'features/calendar/presentation/screens/calendar_screen.dart';
import 'features/money/presentation/screens/debts_screen.dart';
import 'features/birthday/presentation/screens/birthday_calendar_screen.dart';
import 'features/contacts/presentation/screens/contact_list_screen.dart';
import 'features/diary/presentation/screens/diary_screen.dart';
import 'core/l10n/tr.dart';
import 'providers/language_provider.dart';
import 'providers/theme_provider.dart';
import 'providers/auth_provider.dart';

import 'core/services/share_intent_service.dart';
import 'features/links/presentation/widgets/quick_save_sheet.dart';
import 'features/notes/presentation/screens/note_editor_screen.dart';
import 'main.dart';

/// Reports the names of opened screens, if the person allowed it.
class _ScreenObserver extends NavigatorObserver {
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPush(route, previousRoute);
    _logRoute(route);
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    super.didReplace(newRoute: newRoute, oldRoute: oldRoute);
    if (newRoute != null) _logRoute(newRoute);
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPop(route, previousRoute);
    if (previousRoute != null) _logRoute(previousRoute);
  }

  void _logRoute(Route<dynamic> route) {
    final name = route.settings.name;
    if (name != null && name.isNotEmpty) {
      UsageReports.screen(name);
    }
  }
}

final _navigatorObserver = _ScreenObserver();

class TODApp extends ConsumerStatefulWidget {
  const TODApp({super.key});

  @override
  ConsumerState<TODApp> createState() => _TODAppState();
}

class _TODAppState extends ConsumerState<TODApp> with WidgetsBindingObserver {
  final _lockNavigatorKey = GlobalKey<NavigatorState>();

  @override
  void initState() {
    super.initState();
    // Registered before MaterialApp registers its own observer, so the back
    // button reaches [didPopRoute] here first.
    WidgetsBinding.instance.addObserver(this);
    // Initialize share intent listener
    final shareService = ShareIntentService();
    shareService.onShared = _handleUrlShared;
    shareService.init();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final auth = ref.read(authProvider.notifier);
    if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) auth.onBackgrounded();
    if (state == AppLifecycleState.resumed) auth.onResumed();
  }

  /// While locked, Back must not reach the screens underneath the lock.
  @override
  Future<bool> didPopRoute() async {
    if (!ref.read(authProvider).needsUnlock) return false;
    final handled = await _lockNavigatorKey.currentState?.maybePop() ?? false;
    if (!handled) await SystemNavigator.pop();
    return true;
  }

  /// Opens under the lock screen when the app is locked, so nothing can be
  /// seen or saved before unlocking.
  void _handleUrlShared(String? url, String text) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final context = globalNavigatorKey.currentContext;
      if (context == null) return;
      if (url == null) {
        Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => NoteEditorScreen(initialContent: text)));
        return;
      }
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (_) => QuickSaveSheet(url: url, text: text),
      );
    });
    // An idle app would otherwise wait for the next touch.
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  Widget _withLock(BuildContext context, Widget? child) => Consumer(
        child: child,
        builder: (context, ref, child) {
          final auth = ref.watch(authProvider);
          return Stack(
            children: [
              Offstage(
                offstage: auth.needsUnlock,
                child: ExcludeFocus(
                  excluding: auth.needsUnlock,
                  child: TickerMode(enabled: !auth.needsUnlock, child: child!),
                ),
              ),
              if (auth.isLoading)
                const Material(child: Center(child: CircularProgressIndicator()))
              else if (auth.needsUnlock)
                HeroControllerScope.none(
                  child: Navigator(
                    key: _lockNavigatorKey,
                    onGenerateRoute: (_) => MaterialPageRoute<void>(builder: (_) => const LockScreen()),
                  ),
                ),
            ],
          );
        },
      );

  @override
  Widget build(BuildContext context) {
    final themeMode = ref.watch(themeModeProvider);

    return MaterialApp(
      navigatorKey: globalNavigatorKey,
      title: 'Me++',
      debugShowCheckedModeBanner: false,
      locale: Locale(ref.watch(languageProvider).code),
      supportedLocales: [for (final l in AppLanguage.values) Locale(l.code)],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: themeMode,
      navigatorObservers: [_navigatorObserver],
      builder: _withLock,
      home: needsOnboarding ? OnboardingScreen(onDone: () => setState(() {})) : const MainShell(),
      routes: {
        '/settings': (context) => const SettingsScreen(),
        '/search': (context) => const SearchScreen(),
        '/notes': (context) => const NotesScreen(),
        '/links': (context) => const LinksScreen(),
        '/stopwatch': (context) => const StopwatchScreen(),
        '/pomodoro': (context) => const PomodoroScreen(),
        '/routines': (context) => const RoutineScreen(),
        '/habits': (context) => const HabitsScreen(),
        '/calendar': (context) => const CalendarScreen(),
        '/debts': (context) => const DebtsScreen(),
        '/birthdays': (context) => const BirthdayCalendarScreen(),
        '/contacts': (context) => const ContactListScreen(),
        '/diary': (context) => const DiaryScreen(),
      },
    );
  }
}
