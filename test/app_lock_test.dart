import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tod/features/diary/presentation/screens/diary_screen.dart';
import 'package:tod/app.dart';
import 'package:tod/core/database/database_provider.dart';
import 'package:tod/core/services/share_intent_service.dart';
import 'package:tod/providers/auth_provider.dart';

import 'support/test_database.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  testWidgets('nothing inside the app is reachable while it is locked', (tester) async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    final db = memoryDatabase();
    final container = ProviderContainer(overrides: [databaseProvider.overrideWithValue(db)]);
    final popped = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      popped.add(call.method);
      return null;
    });
    // Nothing answers plugin calls here, so an awaited one would never finish.
    tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('com.tod.app/window'), (_) async => null);
    await tester.pumpWidget(UncontrolledProviderScope(container: container, child: const TODApp()));
    await tester.pump(const Duration(seconds: 2));
    final auth = container.read(authProvider.notifier);
    await auth.setPin('1234');
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Enter your PIN to continue'), findsNothing);

    // A pushed screen is covered too, not only the home screen.
    tester.state<NavigatorState>(find.byType(Navigator).first).pushNamed('/diary');
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(DiaryScreen).hitTestable(), findsOneWidget);
    auth.lock();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Enter your PIN to continue'), findsOneWidget);
    expect(find.byType(DiaryScreen).hitTestable(), findsNothing);

    // Back leaves the app instead of closing the hidden screen.
    await tester.binding.handlePopRoute();
    await tester.pump(const Duration(seconds: 1));
    expect(popped, contains('SystemNavigator.pop'));

    ShareIntentService().onShared!('https://example.com/a', 'Example https://example.com/a');
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Save link'), findsNothing);

    await auth.verifyPin('1234');
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Save link'), findsWidgets);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 30));
    container.dispose();
    await tester.pump(const Duration(seconds: 1));
    await db.close();
  });
}
