import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../api/generated/overstock_api.dart';

/// The version of this app. A test keeps it equal to the one in pubspec.yaml.
const appVersion = '1.0.0';

sealed class Session {
  const Session();
}

class SignedOut extends Session {
  const SignedOut({this.server, this.expired = false});

  /// The last one used, so it is typed only once.
  final String? server;
  final bool expired;
}

class SignedIn extends Session {
  const SignedIn({required this.api, required this.user});

  final OverstockApi api;
  final CurrentUser user;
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
  static const _tokenKey = 'token';
  static const _serverKey = 'server';

  FlutterSecureStorage get _storage => ref.read(storageProvider);

  @override
  Future<Session> build() async {
    final server = await _storage.read(key: _serverKey);
    final token = await _storage.read(key: _tokenKey);
    if (server == null || token == null) return SignedOut(server: server);
    final api = _connect(server, token);
    if (await _isTooOld(api)) return const UpdateRequired();
    try {
      return SignedIn(api: api, user: await api.auth.getCurrentUser());
    } on DioException catch (error) {
      if (error.response?.statusCode != 401) rethrow;
      await _storage.delete(key: _tokenKey);
      return SignedOut(server: server, expired: true);
    }
  }

  /// Throws what the server answered, so the form can explain it.
  Future<void> signIn(Uri server, String username, String password) async {
    final open = _connect('$server', null);
    if (await _isTooOld(open)) {
      state = const AsyncData(UpdateRequired());
      return;
    }
    final answer = await open.auth.login(
      body: LoginRequest(
        username: username,
        password: password,
        client: LoginRequestClient.fromJson('app'),
      ),
    );
    final token = answer.token!;
    await _storage.write(key: _serverKey, value: '$server');
    await _storage.write(key: _tokenKey, value: token);
    state = AsyncData(SignedIn(api: _connect('$server', token), user: answer.user));
  }

  Future<void> signOut() async {
    final session = state.value;
    await _leave(expired: false);
    // Without a connection the person still leaves, and the token is gone from the phone.
    if (session is SignedIn) unawaited(session.api.auth.logout().catchError((_) {}));
  }

  Future<void> _leave({required bool expired}) async {
    await _storage.delete(key: _tokenKey);
    state = AsyncData(
      SignedOut(
        server: await _storage.read(key: _serverKey),
        expired: expired,
      ),
    );
  }

  Future<bool> _isTooOld(OverstockApi api) async =>
      isOlder(appVersion, (await api.meta.getMeta()).minimumAppVersion);

  OverstockApi _connect(String server, String? token) {
    final dio = Dio(
      BaseOptions(
        baseUrl: '$server/api/v1',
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
