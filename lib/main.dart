import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'api/problem.dart';
import 'counts/count_location_page.dart';
import 'counts/count_page.dart';
import 'counts/counts_page.dart';
import 'home_bar.dart';
import 'orders/order_page.dart';
import 'orders/orders_page.dart';
import 'session/account_menu.dart';
import 'session/lock_page.dart';
import 'session/login_page.dart';
import 'session/session.dart';
import 'theme.dart';
import 'widgets.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Before anything reads apiUrl.
  await dotenv.load();
  runApp(const OverstockRoot());
}

class OverstockRoot extends StatelessWidget {
  const OverstockRoot({super.key, this.overrides = const []});

  final List<Override> overrides;

  @override
  Widget build(BuildContext context) => ProviderScope(
    // The person decides when to try again. A silent retry would hide a server that is down.
    retry: (_, _) => null,
    overrides: overrides,
    child: const _App(),
  );
}

/// How long the app can be away before it asks for the lock of the phone again.
final lockAfterProvider = Provider((_) => const Duration(minutes: 5));

class _App extends ConsumerStatefulWidget {
  const _App();

  @override
  ConsumerState<_App> createState() => _AppState();
}

class _AppState extends ConsumerState<_App> with WidgetsBindingObserver {
  final _sessionChanged = ValueNotifier(0);
  late final _lifecycle = AppLifecycleListener(
    onHide: () => _hiddenAt = DateTime.now(),
    onResume: () {
      _lockAfterAway();
      ref.read(sessionProvider.notifier).refreshUser();
    },
  );
  DateTime? _hiddenAt;
  bool _locked = false;
  late final _router = GoRouter(
    refreshListenable: _sessionChanged,
    redirect: (_, state) {
      final session = ref.read(sessionProvider).value;
      final path = state.matchedLocation;
      if (session is! SignedIn) return path == '/entrar' ? null : '/entrar';
      final tabs = HomeTab.of(session.user);
      if (tabs.any((tab) => path.startsWith(tab.path))) return null;
      return tabs.firstOrNull?.path ?? '/sem-recursos';
    },
    initialLocation: '/pedidos',
    routes: [
      GoRoute(path: '/entrar', builder: (_, _) => const _Entrance()),
      GoRoute(path: '/sem-recursos', builder: (_, _) => const NothingOnPage()),
      GoRoute(
        path: '/contagens',
        pageBuilder: (_, _) => const NoTransitionPage(child: CountsPage()),
        routes: [
          GoRoute(
            path: ':countId',
            builder: (_, state) => CountPage(countId: state.pathParameters['countId']!),
            routes: [
              GoRoute(
                path: ':locationId',
                builder: (_, state) {
                  final locationId = state.pathParameters['locationId']!;
                  return CountLocationPage(
                    key: ValueKey(locationId),
                    countId: state.pathParameters['countId']!,
                    locationId: locationId,
                  );
                },
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/pedidos',
        pageBuilder: (_, _) => const NoTransitionPage(child: OrdersPage()),
        routes: [
          GoRoute(
            path: ':orderId',
            builder: (_, state) {
              final orderId = state.pathParameters['orderId']!;
              return OrderPage(key: ValueKey(orderId), orderId: orderId);
            },
          ),
        ],
      ),
    ],
  );

  @override
  void initState() {
    super.initState();
    _lifecycle;
    // Before the router, so the back button cannot reach the pages under the lock.
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  Future<bool> didPopRoute() async {
    if (_locked) unawaited(SystemNavigator.pop());
    return _locked;
  }

  void _lockAfterAway() {
    final hiddenAt = _hiddenAt;
    _hiddenAt = null;
    if (hiddenAt == null) return;
    final away = DateTime.now().difference(hiddenAt);
    final session = ref.read(sessionProvider).value;
    if (session is SignedIn && session.saved && away >= ref.read(lockAfterProvider)) {
      setState(() => _locked = true);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _lifecycle.dispose();
    _router.dispose();
    _sessionChanged.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(sessionProvider, (_, session) {
      _sessionChanged.value++;
      if (_locked && session.value is! SignedIn) setState(() => _locked = false);
    });
    return MaterialApp.router(
      title: 'Overstock',
      debugShowCheckedModeBanner: false,
      theme: lightTheme,
      darkTheme: darkTheme,
      themeMode: ref.watch(themeModeProvider),
      // The colors of the app change at once, so the ones of Material do too.
      themeAnimationStyle: AnimationStyle.noAnimation,
      locale: const Locale('pt', 'BR'),
      supportedLocales: const [Locale('pt', 'BR')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      routerConfig: _router,
      builder: (context, child) => AnnotatedRegion(
        value: systemBars(Theme.of(context).brightness),
        child: Stack(
          children: [
            ExcludeSemantics(
              excluding: _locked,
              child: ExcludeFocus(excluding: _locked, child: child!),
            ),
            if (_locked) LockPage(onUnlocked: () => setState(() => _locked = false)),
          ],
        ),
      ),
    );
  }
}

/// Everything before the orders: opening, sign-in, no connection, and an app that is too old.
class _Entrance extends ConsumerWidget {
  const _Entrance();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider);
    return switch (session) {
      AsyncValue(value: final SignedOut session?) => LoginPage(session: session),
      AsyncValue(value: UpdateRequired()) => const _Message(
        child: Notice(
          child: Text(
            'Esta versão do aplicativo não funciona mais com o servidor. '
            'Peça a versão nova ao administrador.',
          ),
        ),
      ),
      AsyncValue(isLoading: false, :final error?) => _Message(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            LoadError(message: errorMessage(error), onRetry: () => ref.invalidate(sessionProvider)),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: () => ref.read(sessionProvider.notifier).signOut(),
              child: const Text('Sair desta conta'),
            ),
          ],
        ),
      ),
      _ => const _Message(child: Center(child: CircularProgressIndicator())),
    };
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(padding: const EdgeInsets.all(24), child: child),
      ),
    ),
  );
}
