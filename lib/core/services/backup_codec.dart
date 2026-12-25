import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';
import '../l10n/tr.dart';

class BackupException implements Exception {
  const BackupException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// The file is encrypted and no password was given, or it was wrong.
class BackupPasswordException extends BackupException {
  const BackupPasswordException(super.message);
}

/// Turns a backup into bytes and back.
///
/// Layout: 8-byte signature, then gzipped JSON. An encrypted file has instead
/// the encrypted signature, 16-byte salt, 12-byte nonce, and the AES-256-GCM
/// ciphertext with its 16-byte tag. The key comes from the password through
/// PBKDF2-HMAC-SHA256. Files from version 2.0 and older are plain JSON and are
/// still accepted.
class BackupCodec {
  BackupCodec._();

  static const _plain = 'MEPPBK2P';
  static const _encrypted = 'MEPPBK2E';
  static const _legacyMagic = 'tod-backup-v1';
  static const _iterations = 210000;

  static bool isEncrypted(Uint8List bytes) => _signature(bytes) == _encrypted;

  static String _signature(Uint8List bytes) =>
      bytes.length < 8 ? '' : String.fromCharCodes(Uint8List.sublistView(bytes, 0, 8));

  static Future<Uint8List> encode(Map<String, dynamic> payload, {String? password}) =>
      compute(_encode, (payload, password));

  static Future<Map<String, dynamic>> decode(Uint8List bytes, {String? password}) =>
      compute(_decode, (bytes, password));

  static Future<Uint8List> _encode((Map<String, dynamic>, String?) args) async {
    final (payload, password) = args;
    final body = GZipEncoder().encodeBytes(utf8.encode(jsonEncode(payload)));
    final out = BytesBuilder(copy: false);
    if (password == null || password.isEmpty) {
      out
        ..add(ascii.encode(_plain))
        ..add(body);
      return out.toBytes();
    }
    final random = Random.secure();
    final salt = List<int>.generate(16, (_) => random.nextInt(256));
    final box = await AesGcm.with256bits().encrypt(body, secretKey: await _key(password, salt));
    out
      ..add(ascii.encode(_encrypted))
      ..add(salt)
      ..add(box.nonce)
      ..add(box.cipherText)
      ..add(box.mac.bytes);
    return out.toBytes();
  }

  static Future<Map<String, dynamic>> _decode((Uint8List, String?) args) async {
    final (bytes, password) = args;
    switch (_signature(bytes)) {
      case _plain:
        return _json(_gunzip(Uint8List.sublistView(bytes, 8)));
      case _encrypted:
        if (password == null || password.isEmpty) {
          throw BackupPasswordException(tr('This backup is protected with a password.'));
        }
        if (bytes.length < 8 + 16 + 12 + 16) throw BackupException(tr('This backup file is damaged.'));
        final salt = bytes.sublist(8, 24);
        final box = SecretBox(
          Uint8List.sublistView(bytes, 36, bytes.length - 16),
          nonce: bytes.sublist(24, 36),
          mac: Mac(bytes.sublist(bytes.length - 16)),
        );
        final List<int> clear;
        try {
          clear = await AesGcm.with256bits().decrypt(box, secretKey: await _key(password, salt));
        } on SecretBoxAuthenticationError {
          throw BackupPasswordException(tr('Wrong password, or the file is damaged.'));
        }
        return _json(_gunzip(Uint8List.fromList(clear)));
      default:
        final legacy = _json(bytes);
        if (legacy['magic'] != _legacyMagic) throw BackupException(tr('This is not a Me++ backup file.'));
        return legacy;
    }
  }

  static Future<SecretKey> _key(String password, List<int> salt) =>
      Pbkdf2(macAlgorithm: Hmac.sha256(), iterations: _iterations, bits: 256)
          .deriveKeyFromPassword(password: password, nonce: salt);

  static Uint8List _gunzip(Uint8List bytes) {
    try {
      return GZipDecoder().decodeBytes(bytes, verify: true);
    } catch (_) {
      throw BackupException(tr('This backup file is damaged.'));
    }
  }

  static Map<String, dynamic> _json(Uint8List bytes) {
    try {
      final decoded = jsonDecode(utf8.decode(bytes));
      if (decoded is Map<String, dynamic>) return decoded;
    } on FormatException {
      // Reported below.
    }
    throw BackupException(tr('This is not a Me++ backup file.'));
  }
}
