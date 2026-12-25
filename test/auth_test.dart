import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tod/features/auth/presentation/screens/lock_screen.dart';
import 'package:tod/providers/auth_provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<AuthNotifier> start() async {
    final auth = AuthNotifier();
    await Future<void>.delayed(const Duration(milliseconds: 10));
    return auth;
  }

  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test('five wrong tries lock the app, and restarting does not reset that', () async {
    var auth = await start();
    await auth.setPin('1234');
    auth.lock();
    for (var i = 0; i < 5; i++) {
      expect(await auth.verifyPin('0000'), isFalse);
    }
    expect(auth.state.isLocked, isTrue);
    auth = await start();
    expect(auth.state.isLocked, isTrue);
    expect(auth.state.attemptCount, 5);
    expect(await auth.verifyPin('1234'), isFalse, reason: 'even the right PIN has to wait');
  });

  test('the right PIN clears the failed tries', () async {
    final auth = await start();
    await auth.setPin('1234');
    await auth.verifyPin('0000');
    expect(auth.state.remainingAttempts, 4);
    expect(await auth.verifyPin('1234'), isTrue);
    expect(auth.state.remainingAttempts, 5);
  });

  test('the recovery code removes the PIN once', () async {
    final auth = await start();
    await auth.setPin('1234');
    final code = await auth.createRecoveryCode();
    expect(await auth.recoverWithCode('AAAA-BBBB-CCCC'), isFalse);
    expect(await auth.recoverWithCode(code.toLowerCase().replaceAll('-', ' ')), isTrue);
    expect(auth.state.isPinSet, isFalse);
    expect(await auth.recoverWithCode(code), isFalse);
  });

  test('locks after the chosen time in the background', () async {
    final auth = await start();
    await auth.setPin('1234');
    auth
      ..onBackgrounded()
      ..onResumed();
    expect(auth.state.needsUnlock, isFalse);
    await auth.setAutoLockAfter(Duration.zero);
    auth
      ..onBackgrounded()
      ..onResumed();
    expect(auth.state.needsUnlock, isTrue);
  });

  testWidgets('the lockout countdown runs and the keypad comes back', (tester) async {
    FlutterSecureStorage.setMockInitialValues({
      'user_pin_hash': 'x',
      'user_pin_salt': 'y',
      'user_pin_attempts': '5',
      'user_pin_lock_until': '${DateTime.now().add(const Duration(milliseconds: 1500)).millisecondsSinceEpoch}',
    });
    final container = ProviderContainer();
    addTearDown(container.dispose);
    container.read(authProvider);
    await tester.pump(const Duration(milliseconds: 10));
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(home: LockScreen()),
    ));
    expect(find.textContaining('Try again in'), findsOneWidget);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 1600)));
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('Enter your PIN to continue'), findsOneWidget);
  });
}
