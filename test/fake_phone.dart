import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:overstock_app/session/phone_lock.dart';

/// A phone whose owner always passes the check, unless told otherwise.
class FakePhone implements PhoneLock {
  bool available = true;
  String? secret;
  int asked = 0;

  /// The next check fails with this code of BiometricPrompt.
  int? failWith;

  /// As the app leaves it after someone saved their access.
  void remember() {
    secret = jsonEncode({'username': 'teste', 'password': 'senha-de-teste'});
    FlutterSecureStorage.setMockInitialValues({
      'account': jsonEncode({'username': 'teste', 'name': 'Pessoa Teste'}),
    });
  }

  void _ask() {
    asked++;
    final code = failWith;
    failWith = null;
    if (code != null) {
      throw PlatformException(
        code: 'Exception encountered',
        message: 'Biometric authentication error [$code]: refused',
      );
    }
  }

  @override
  Future<bool> isAvailable() async => available;

  @override
  Future<String?> read() async {
    if (secret == null) return null;
    _ask();
    return secret;
  }

  @override
  Future<void> write(String value) async {
    _ask();
    secret = value;
  }

  @override
  Future<void> delete() async => secret = null;
}
