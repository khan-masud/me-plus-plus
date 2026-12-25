import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tod/core/database/app_database.dart';
import 'package:tod/core/database/database_provider.dart';
import 'package:tod/core/services/update_checker.dart';
import 'package:tod/core/utils/money.dart';
import 'package:tod/core/widgets/main_shell.dart';
import 'package:tod/features/dashboard/data/daily_info_provider.dart';
import 'package:tod/features/dashboard/data/weather_provider.dart';
import 'package:tod/features/settings/presentation/screens/trash_screen.dart';
import 'package:tod/providers/currency_provider.dart';

import 'support/test_database.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('versions are compared by number', () {
    expect(UpdateChecker.isNewer('v1.10.0', than: '1.9.3'), isTrue);
    expect(UpdateChecker.isNewer('v2.0.0', than: '2.0.0'), isFalse);
    expect(UpdateChecker.isNewer('v2.0', than: '2.0.0'), isFalse);
    expect(UpdateChecker.isNewer('v2.1.0+8', than: '2.0.9'), isTrue);
    expect(UpdateChecker.isNewer('', than: '2.0.0'), isFalse);
  });

  test('the forecast starts at the current hour and goes on tomorrow', () {
    final times = [
      for (var h = 0; h < 48; h++) '2026-12-${25 + h ~/ 24}T${(h % 24).toString().padLeft(2, '0')}:00',
    ];
    final info = parseWeather(
      {
        'current': {'temperature_2m': 21, 'weather_code': 61, 'is_day': 0},
        'hourly': {
          'time': times,
          'temperature_2m': [for (var h = 0; h < 48; h++) h == 24 ? null : h],
          'weather_code': List.filled(48, 0),
          'is_day': List.filled(48, 1),
        },
        'daily': {
          'temperature_2m_max': [27.4, 28],
          'temperature_2m_min': [15, 16],
          'uv_index_max': [6.2, 6],
        },
      },
      air: {
        'current': {'us_aqi': 162},
      },
      locationName: 'Dhaka',
      now: DateTime(2026, 12, 25, 20, 40),
    );
    expect(info.hourly.first.time, DateTime(2026, 12, 25, 20));
    expect(info.hourly.length, 24);
    expect(info.current.temperature, 21);
    expect(describeWeather(info.current.code, isDay: false).label, 'Rain');
    expect(info.airQuality, 162);
    expect(airQualityLabel(162), 'Unhealthy');
    expect(info.uvIndex, 6.2);
  });

  test('the quote stays the same for a day', () {
    expect(quoteFor(DateTime(2026, 3, 1, 1)), quoteFor(DateTime(2026, 3, 1, 23)));
    expect(quoteFor(DateTime(2026, 3, 1)), isNot(quoteFor(DateTime(2026, 3, 2))));
    expect(pickEvent({'selected': []}, 2026), isNull);
    expect(pickEvent({'selected': [{'text': 'something happened', 'year': 1971}]}, 2026), 'In 1971, something happened');
  });

  Future<AppDatabase> open(WidgetTester tester, Widget home, {ProviderContainer? container}) async {
    final db = memoryDatabase();
    await tester.pumpWidget(ProviderScope(
      overrides: [databaseProvider.overrideWithValue(db)],
      child: MaterialApp(home: home),
    ));
    await tester.pump(const Duration(milliseconds: 500));
    return db;
  }

  Future<void> close(WidgetTester tester, AppDatabase db) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 20));
    await db.close();
  }

  testWidgets('a new currency reaches widgets that are already built', (tester) async {
    addTearDown(() => currentCurrency = currencies.first);
    late WidgetRef ref;
    await tester.pumpWidget(ProviderScope(
      child: MaterialApp(
        home: Consumer(builder: (_, r, child) {
          ref = r;
          return child!;
        }, child: const _Price()),
      ),
    ));
    expect(find.text('৳12,34,567'), findsOneWidget);
    await ref.read(currencyProvider.notifier).choose(currencies.firstWhere((c) => c.code == 'USD'));
    await tester.pump();
    expect(find.text(r'$1,234,567'), findsOneWidget);
    currentCurrency = currencies.first;
    await loadCurrency();
    expect(currentCurrency.code, 'USD');
  });

  testWidgets('deleted things can be restored from the trash', (tester) async {
    final db = await open(tester, const TrashScreen());
    expect(find.text('Trash is empty'), findsOneWidget);
    final now = DateTime.now();
    final id = await db.addTodo(TodosCompanion.insert(title: 'Buy milk', createdAt: now, updatedAt: now));
    await db.deleteTodo(id);
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Buy milk'), findsOneWidget);
    await tester.tap(find.byTooltip('Restore'));
    await tester.pump(const Duration(milliseconds: 100));
    expect((await db.select(db.todos).get()).single.title, 'Buy milk');
    expect(await db.select(db.trashItems).get(), isEmpty);
    await close(tester, db);
  });

  testWidgets('Back returns to Home before it leaves the app', (tester) async {
    final db = await open(tester, const MainShell());
    await tester.tap(find.text('Money').last);
    await tester.pump(const Duration(milliseconds: 500));
    final pop = tester.widget<PopScope>(find.byWidgetPredicate((w) => w is PopScope).first);
    expect(pop.canPop, isFalse);
    await tester.binding.handlePopRoute();
    await tester.pump(const Duration(milliseconds: 500));
    expect(tester.widget<PopScope>(find.byWidgetPredicate((w) => w is PopScope).first).canPop, isTrue);
    await close(tester, db);
  });
}

class _Price extends StatelessWidget {
  const _Price();

  @override
  Widget build(BuildContext context) => Text(formatMoney(1234567));
}
