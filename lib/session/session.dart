import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../api/generated/overstock_api.dart';
import '../api/problem.dart';
import 'phone_lock.dart';

/// The version of this app. A test keeps it equal to the one in pubspec.yaml.
const appVersion = '1.0.0';

/// The server, from the `.env` that is built into the app, so nobody has to type it. Tests do not
/// load that file, so they get the fallback.
String get apiUrl => dotenv.isInitialized ? dotenv.get('API_URL') : 'http://localhost:8190';

sealed class Session {
  const Session();
}

class SignedOut extends Session {
  const SignedOut({
    this.saved,
    this.expired = false,
    this.savedRefused = false,
    this.justOpened = false,
  });

  /// Whose access is behind the lock of the phone.
  final SavedAccount? saved;
  final bool expired;

  /// The saved access stopped working, for example after a new password.
  final bool savedRefused;

  /// The app was just opened, so it asks for the fingerprint without waiting for a tap.
  final bool justOpened;
}

typedef SavedAccount = ({String username, String name});

class SignedIn extends Session {
  const SignedIn({required this.api, required this.user, required this.saved});

  final OverstockApi api;
  final CurrentUser user;

  /// The access is saved on the phone, so its lock can protect the open app too.
  final bool saved;
}

/// The server no longer accepts an app this old.
class UpdateRequired extends Session {
  const UpdateRequired();
}

final storageProvider = Provider((_) => const FlutterSecureStorage());

/// Tests answer the requests here.
final httpAdapterProvider = Provider<HttpClientAdapter?>((_) => null);

final sessionProvider = AsyncNotifierProvider<SessionController, Session>(SessionController.new);

/// Only for screens that need a signed-in user.
final apiProvider = Provider((ref) => ref.watch(_signedInProvider).api);
final userProvider = Provider((ref) => ref.watch(_signedInProvider).user);

final _signedInProvider = NotifierProvider<_LastSignedIn, SignedIn>(_LastSignedIn.new);

/// Keeps the last one, because the screens are still there for a moment after the session ends.
class _LastSignedIn extends Notifier<SignedIn> {
  SignedIn? _last;

  @override
  SignedIn build() {
    final session = ref.watch(sessionProvider).value;
    if (session is SignedIn) _last = session;
    return _last!;
  }
}

class SessionController extends AsyncNotifier<Session> {
  /// Who saved the access, to greet them before the phone is unlocked. The password is not here.
  static const _accountKey = 'account';

  FlutterSecureStorage get _storage => ref.read(storageProvider);
  PhoneLock get _phone => ref.read(phoneLockProvider);

  @override
  Future<Session> build() async {
    // Earlier versions kept the token here, without the lock of the phone.
    await _storage.delete(key: 'token');
    return SignedOut(saved: await _savedAccount(), justOpened: true);
  }

  /// Throws what the server answered, so the form can explain it. Answers whether the access was
  /// saved on the phone. The token itself only stays in memory.
  Future<bool> signIn(String username, String password, {required bool remember}) async {
    final entered = await _enter(username, password);
    if (entered == null) return false;
    final (api, user) = entered;
    await _deleteSaved();
    final saved = remember && await _save(username, password, user.displayName);
    state = AsyncData(SignedIn(api: api, user: user, saved: saved));
    return saved;
  }

  /// Signs in with the saved access, after the phone confirms the person.
  Future<void> unlock() async {
    final secret = await _phone.read();
    if (secret == null) return forget(refused: true);
    final access = jsonDecode(secret) as Map<String, Object?>;
    try {
      final entered = await _enter(access['username']! as String, access['password']! as String);
      if (entered == null) return;
      state = AsyncData(SignedIn(api: entered.$1, user: entered.$2, saved: true));
    } on DioException catch (error) {
      if (error.response?.statusCode != 401) rethrow;
      await forget(refused: true);
    }
  }

  /// For the open app. False when the saved access is gone, and then the person signs in again.
  Future<bool> confirmPerson() async {
    if (await _phone.read() != null) return true;
    await _deleteSaved();
    await signOut();
    return false;
  }

  /// Removes the saved access from the phone.
  Future<void> forget({bool refused = false}) async {
    await _deleteSaved();
    state = AsyncData(SignedOut(savedRefused: refused));
  }

  Future<bool> _save(String username, String password, String name) async {
    try {
      await _phone.write(jsonEncode({'username': username, 'password': password}));
      await _storage.write(
        key: _accountKey,
        value: jsonEncode({'username': username, 'name': name}),
      );
      return true;
    } on PlatformException catch (error) {
      debugPrint('Access not saved: ${error.message}');
      return false;
    }
  }

  Future<void> _deleteSaved() async {
    await _storage.delete(key: _accountKey);
    try {
      await _phone.delete();
    } on PlatformException catch (error) {
      // Without a lock on the phone, Android already discarded the key.
      debugPrint('Saved access not deleted: ${error.message}');
    }
  }

  Future<SavedAccount?> _savedAccount() async =>
      switch (jsonDecode(await _storage.read(key: _accountKey) ?? 'null')) {
        {'username': final String username, 'name': final String name} => (
          username: username,
          name: name,
        ),
        _ => null,
      };

  /// Null when the server needs a newer app.
  Future<(OverstockApi, CurrentUser)?> _enter(String username, String password) async {
    final open = _connect(null);
    if (await _isTooOld(open)) {
      state = const AsyncData(UpdateRequired());
      return null;
    }
    final answer = await open.auth.login(
      body: LoginRequest(
        username: username,
        password: password,
        client: LoginRequestClient.fromJson('app'),
      ),
    );
    return (_connect(answer.token!), answer.user);
  }

  Future<void> signOut() async {
    final session = state.value;
    await _leave(expired: false);
    // Without a connection the person still leaves, and the app forgets the token.
    if (session is SignedIn) unawaited(session.api.auth.logout().catchError((_) {}));
  }

  /// The superadmin can turn features on and off at any time.
  Future<void> refreshUser() async {
    final session = state.value;
    if (session is! SignedIn) return;
    try {
      final user = await session.api.auth.getCurrentUser();
      if (identical(state.value, session)) {
        state = AsyncData(SignedIn(api: session.api, user: user, saved: session.saved));
      }
    } catch (_) {
      // It stays as it was. The next request shows what is wrong.
    }
  }

  Future<void> _leave({required bool expired}) async {
    state = AsyncData(SignedOut(saved: await _savedAccount(), expired: expired));
  }

  Future<bool> _isTooOld(OverstockApi api) async =>
      isOlder(appVersion, (await api.meta.getMeta()).minimumAppVersion);

  OverstockApi _connect(String? token) {
    final dio = Dio(
      BaseOptions(
        baseUrl: '$apiUrl/api/v1',
        headers: {if (token != null) 'Authorization': 'Bearer $token'},
        connectTimeout: const Duration(seconds: 10),
        sendTimeout: const Duration(seconds: 20),
        receiveTimeout: const Duration(seconds: 20),
        // The token must not follow a redirect to another address.
        followRedirects: false,
      ),
    );
    final adapter = ref.read(httpAdapterProvider);
    if (adapter != null) dio.httpClientAdapter = adapter;
    final api = OverstockApi(dio);
    dio.interceptors.add(
      InterceptorsWrapper(
        onError: (error, handler) {
          final session = state.value;
          final ended = error.response?.statusCode == 401 && session is SignedIn;
          // An answer to an earlier session must not end the current one.
          if (ended && identical(session.api, api)) unawaited(_leave(expired: true));
          if (Problem.of(error)?.code == 'feature_disabled') unawaited(refreshUser());
          handler.next(error);
        },
      ),
    );
    return api;
  }
}

/// Compares versions such as 1.4.0, number by number.
bool isOlder(String version, String minimum) {
  List<int> read(String text) => [
    for (final part in text.split(RegExp('[-+]')).first.split('.')) int.tryParse(part) ?? 0,
  ];
  final (mine, theirs) = (read(version), read(minimum));
  for (var i = 0; i < theirs.length; i++) {
    final own = i < mine.length ? mine[i] : 0;
    if (own != theirs[i]) return own < theirs[i];
  }
  return false;
}
