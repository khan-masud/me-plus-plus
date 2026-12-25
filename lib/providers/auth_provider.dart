import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';

final authProvider = StateNotifierProvider<AuthNotifier, AuthState>((ref) => AuthNotifier());

const _unset = Object();

class AuthState {
  final bool isAuthenticated;
  final bool isPinSet;
  final bool isLoading;
  final int attemptCount;
  final DateTime? lockUntil;
  final bool biometricAvailable;
  final bool biometricEnabled;
  final bool hasRecoveryCode;

  /// How long the app may stay in the background before it locks.
  final Duration autoLockAfter;

  const AuthState({
    this.isAuthenticated = false,
    this.isPinSet = false,
    this.isLoading = true,
    this.attemptCount = 0,
    this.lockUntil,
    this.biometricAvailable = false,
    this.biometricEnabled = false,
    this.hasRecoveryCode = false,
    this.autoLockAfter = const Duration(minutes: 1),
  });

  /// The app content must stay hidden.
  bool get needsUnlock => isLoading || (isPinSet && !isAuthenticated);

  Duration get lockRemaining {
    final until = lockUntil;
    if (until == null) return Duration.zero;
    final left = until.difference(DateTime.now());
    return left.isNegative ? Duration.zero : left;
  }

  bool get isLocked => lockRemaining > Duration.zero;

  /// Tries left before the next lockout.
  int get remainingAttempts =>
      AuthNotifier.attemptsPerRound - attemptCount % AuthNotifier.attemptsPerRound;

  AuthState copyWith({
    bool? isAuthenticated,
    bool? isPinSet,
    bool? isLoading,
    int? attemptCount,
    Object? lockUntil = _unset,
    bool? biometricAvailable,
    bool? biometricEnabled,
    bool? hasRecoveryCode,
    Duration? autoLockAfter,
  }) {
    return AuthState(
      isAuthenticated: isAuthenticated ?? this.isAuthenticated,
      isPinSet: isPinSet ?? this.isPinSet,
      isLoading: isLoading ?? this.isLoading,
      attemptCount: attemptCount ?? this.attemptCount,
      lockUntil: identical(lockUntil, _unset) ? this.lockUntil : lockUntil as DateTime?,
      biometricAvailable: biometricAvailable ?? this.biometricAvailable,
      biometricEnabled: biometricEnabled ?? this.biometricEnabled,
      hasRecoveryCode: hasRecoveryCode ?? this.hasRecoveryCode,
      autoLockAfter: autoLockAfter ?? this.autoLockAfter,
    );
  }
}

class AuthNotifier extends StateNotifier<AuthState> {
  AuthNotifier() : super(const AuthState()) {
    _init();
  }

  static const attemptsPerRound = 5;
  static const _lockoutSeconds = [30, 60, 300, 600];

  static const _pinHashKey = 'user_pin_hash';
  static const _saltKey = 'user_pin_salt';
  static const _attemptsKey = 'user_pin_attempts';
  static const _lockUntilKey = 'user_pin_lock_until';
  static const _recoveryKey = 'user_pin_recovery_hash';
  static const _biometricKey = 'user_pin_biometric';
  static const _autoLockKey = 'user_pin_auto_lock_seconds';

  /// Device-only values; never written to or taken from a backup.
  static const deviceOnlyKeys = {
    _pinHashKey,
    _saltKey,
    _attemptsKey,
    _lockUntilKey,
    _recoveryKey,
    _biometricKey,
    _autoLockKey,
  };

  static const _windowChannel = MethodChannel('com.tod.app/window');

  final _storage = const FlutterSecureStorage();
  final _localAuth = LocalAuthentication();
  DateTime? _backgroundedAt;

  /// Set while the app itself opened another app (camera, file picker, ...).
  bool _expectingReturn = false;

  String _hash(String secret, String salt) => sha256.convert(utf8.encode(secret + salt)).toString();

  Future<void> _init() async {
    Map<String, String> stored;
    try {
      stored = await _storage.readAll();
    } catch (e) {
      // One unreadable entry fails readAll; the PIN itself decides the state.
      debugPrint('Secure storage read failed: $e');
      final hash = await _storage.read(key: _pinHashKey);
      stored = {if (hash != null) _pinHashKey: hash};
    }
    final lockUntil = int.tryParse(stored[_lockUntilKey] ?? '');
    if (!mounted) return;
    state = state.copyWith(
      isPinSet: stored[_pinHashKey] != null,
      isLoading: false,
      attemptCount: int.tryParse(stored[_attemptsKey] ?? '') ?? 0,
      lockUntil: lockUntil == null ? null : DateTime.fromMillisecondsSinceEpoch(lockUntil),
      biometricEnabled: stored[_biometricKey] == '1',
      hasRecoveryCode: stored[_recoveryKey] != null,
      autoLockAfter: Duration(seconds: int.tryParse(stored[_autoLockKey] ?? '') ?? 60),
    );
    await _applySecureWindow();
    final available = await _canUseBiometrics();
    if (mounted) state = state.copyWith(biometricAvailable: available);
  }

  Future<bool> _canUseBiometrics() async {
    if (kIsWeb) return false;
    try {
      return await _localAuth.canCheckBiometrics && (await _localAuth.getAvailableBiometrics()).isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  /// Hides the app from screenshots and the recents preview while a PIN is set.
  Future<void> _applySecureWindow() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      await _windowChannel.invokeMethod<void>('setSecure', state.isPinSet);
    } on MissingPluginException {
      // Not available in tests.
    } on PlatformException catch (e) {
      debugPrint('Secure window failed: $e');
    }
  }

  /// Checks [pin], counting failures toward the lockout. Unlocks on success.
  Future<bool> verifyPin(String pin) async {
    if (state.isLocked) return false;
    final storedHash = await _storage.read(key: _pinHashKey);
    final salt = await _storage.read(key: _saltKey);
    if (storedHash == null || salt == null) return false;

    if (storedHash == _hash(pin, salt)) {
      await _clearAttempts();
      state = state.copyWith(isAuthenticated: true);
      return true;
    }
    await _registerFailure();
    return false;
  }

  Future<void> _registerFailure() async {
    final attempts = state.attemptCount + 1;
    DateTime? lockUntil;
    if (attempts % attemptsPerRound == 0) {
      final round = min(attempts ~/ attemptsPerRound, _lockoutSeconds.length) - 1;
      lockUntil = DateTime.now().add(Duration(seconds: _lockoutSeconds[round]));
    }
    // Stored first, so that closing the app cannot reset the count.
    await _storage.write(key: _attemptsKey, value: '$attempts');
    if (lockUntil != null) {
      await _storage.write(key: _lockUntilKey, value: '${lockUntil.millisecondsSinceEpoch}');
    }
    state = state.copyWith(attemptCount: attempts, lockUntil: lockUntil);
  }

  Future<void> _clearAttempts() async {
    await _storage.delete(key: _attemptsKey);
    await _storage.delete(key: _lockUntilKey);
    state = state.copyWith(attemptCount: 0, lockUntil: null);
  }

  Future<bool> unlockWithBiometrics(String reason) async {
    if (!state.biometricEnabled || !state.biometricAvailable) return false;
    if (!await _promptBiometrics(reason)) return false;
    await _clearAttempts();
    state = state.copyWith(isAuthenticated: true);
    return true;
  }

  Future<bool> _promptBiometrics(String reason) async {
    try {
      return await _localAuth.authenticate(
        localizedReason: reason,
        options: const AuthenticationOptions(biometricOnly: true, stickyAuth: true),
      );
    } on PlatformException catch (e) {
      debugPrint('Biometric prompt failed: ${e.code}');
      return false;
    }
  }

  Future<bool> setBiometricEnabled(bool enabled, String reason) async {
    if (enabled && !await _promptBiometrics(reason)) return false;
    await _storage.write(key: _biometricKey, value: enabled ? '1' : '0');
    state = state.copyWith(biometricEnabled: enabled);
    return true;
  }

  Future<void> setAutoLockAfter(Duration duration) async {
    await _storage.write(key: _autoLockKey, value: '${duration.inSeconds}');
    state = state.copyWith(autoLockAfter: duration);
  }

  Future<void> setPin(String pin) async {
    final salt = _randomSalt();
    await _storage.write(key: _saltKey, value: salt);
    await _storage.write(key: _pinHashKey, value: _hash(pin, salt));
    await _clearAttempts();
    state = state.copyWith(isPinSet: true, isAuthenticated: true);
    await _applySecureWindow();
  }

  String _randomSalt() {
    final random = Random.secure();
    return base64Url.encode(List<int>.generate(16, (_) => random.nextInt(256)));
  }

  /// Creates a code that can remove a forgotten PIN. Shown once; only its hash
  /// is kept.
  Future<String> createRecoveryCode() async {
    // No 0/O or 1/I, which are easy to misread on paper.
    const alphabet = '23456789ABCDEFGHJKLMNPQRSTUVWXYZ';
    final random = Random.secure();
    final code = List.generate(12, (_) => alphabet[random.nextInt(alphabet.length)]).join();
    final salt = _randomSalt();
    await _storage.write(key: _recoveryKey, value: '$salt:${_hash(code, salt)}');
    state = state.copyWith(hasRecoveryCode: true);
    return '${code.substring(0, 4)}-${code.substring(4, 8)}-${code.substring(8)}';
  }

  /// Removes the PIN when [input] is the recovery code.
  Future<bool> recoverWithCode(String input) async {
    if (state.isLocked) return false;
    final stored = (await _storage.read(key: _recoveryKey))?.split(':');
    if (stored == null || stored.length != 2) return false;
    final code = input.toUpperCase().replaceAll(RegExp('[^A-Z0-9]'), '');
    if (_hash(code, stored[0]) != stored[1]) {
      await _registerFailure();
      return false;
    }
    await removePin();
    return true;
  }

  Future<void> removePin() async {
    for (final key in [_pinHashKey, _saltKey, _attemptsKey, _lockUntilKey, _recoveryKey, _biometricKey]) {
      await _storage.delete(key: key);
    }
    state = state.copyWith(
      isPinSet: false,
      isAuthenticated: true,
      attemptCount: 0,
      lockUntil: null,
      biometricEnabled: false,
      hasRecoveryCode: false,
    );
    await _applySecureWindow();
  }

  void lock() => state = state.copyWith(isAuthenticated: false);

  /// Runs [action], which opens another app, without locking on return.
  Future<T> withoutAutoLock<T>(Future<T> Function() action) async {
    _expectingReturn = true;
    try {
      return await action();
    } finally {
      _expectingReturn = false;
      _backgroundedAt = null;
    }
  }

  void onBackgrounded() => _backgroundedAt ??= DateTime.now();

  void onResumed() {
    final since = _backgroundedAt;
    _backgroundedAt = null;
    if (since == null || _expectingReturn || !state.isPinSet) return;
    if (DateTime.now().difference(since) >= state.autoLockAfter) lock();
  }
}
