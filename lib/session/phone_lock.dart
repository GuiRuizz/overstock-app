import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

final phoneLockProvider = Provider((_) => const PhoneLock());

/// Keeps one secret behind the lock of the phone: fingerprint, PIN, pattern or password. The key is
/// in the Android Keystore, which only uses it after the person passes the check.
class PhoneLock {
  const PhoneLock();

  static const _channel = MethodChannel('com.overstock.app/phone_lock');
  static const _key = 'access';
  static const _storage = FlutterSecureStorage(
    aOptions: AndroidOptions.biometric(
      enforceBiometrics: true,
      requireBiometricsPerOperation: true,
      // There is nothing to migrate. A key that Android discarded, for example because the lock of
      // the phone was removed, starts again empty.
      migrateOnAlgorithmChange: false,
      storageNamespace: 'phone_lock',
      biometricPromptTitle: 'Overstock',
      biometricPromptSubtitle: 'Confirme que é você',
      biometricPromptNegativeButton: 'Cancelar',
    ),
  );

  /// False without a lock on the phone, and before Android 11, where the storage does not take a PIN.
  Future<bool> isAvailable() async => await _channel.invokeMethod<bool>('isAvailable') ?? false;

  /// Asks the person to confirm. So does [read].
  Future<void> write(String secret) => _storage.write(key: _key, value: secret);

  /// Null when there is nothing to read any more.
  Future<String?> read() => _storage.read(key: _key);

  Future<void> delete() => _storage.delete(key: _key);
}

/// What to tell the person, or null when they closed the prompt themselves.
String? phoneLockMessage(PlatformException error) {
  // The codes of BiometricPrompt: 5 is closed by the system, and 10 by the person.
  if (RegExp(r'error \[(5|10)\]').hasMatch(error.message ?? '')) return null;
  return 'Não foi possível usar o desbloqueio do celular. Tente novamente ou entre com a senha.';
}
