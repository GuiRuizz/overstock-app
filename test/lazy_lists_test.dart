import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:overstock_app/loading.dart';
import 'package:overstock_app/main.dart';
import 'package:overstock_app/session/phone_lock.dart';
import 'package:overstock_app/session/session.dart';

import 'fake_phone.dart';
import 'fake_server.dart';

void main() {
  late FakeServer server;

  setUp(() => server = FakeServer());

  Future<void> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(412, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final phone = FakePhone()..remember();
    await tester.pumpWidget(
      OverstockRoot(
        overrides: [
          httpAdapterProvider.overrideWithValue(server),
          phoneLockProvider.overrideWithValue(phone),
        ],
      ),
    );
    await tester.pumpAndSettle();
  }

  /// Orders with the numbers from [first] on.
  (int, Json) orders(int first, int count, String? next) => (
    200,
    {
      'items': [
        for (var i = first; i < first + count; i++)
          {...server.order()['order']! as Json, 'id': 'o$i', 'number': '$i'},
      ],
      'nextCursor': next,
    },
  );

  Finder list() => find.byType(Scrollable).first;

  testWidgets('loads the next orders only when the person gets close to the end', (tester) async {
    server.next['/orders'] = [orders(1, 20, 'c1'), orders(21, 20, 'c2'), orders(41, 1, null)];
    await open(tester);
    expect(server.to('/orders'), hasLength(1));

    await tester.scrollUntilVisible(find.text('Pedido 20'), 300, scrollable: list());
    await tester.pumpAndSettle();
    expect(server.to('/orders'), hasLength(2));
    expect(server.to('/orders').last.queryParameters['cursor'], 'c1');

    await tester.scrollUntilVisible(find.text('Pedido 41'), 300, scrollable: list());
    await tester.pumpAndSettle();
    expect(server.to('/orders'), hasLength(3));
    expect(find.byType(LoadMore), findsNothing);
  });

  testWidgets('says when the next orders did not load, and tries again', (tester) async {
    server.next['/orders'] = [orders(1, 20, 'c1'), null, orders(21, 1, null)];
    await open(tester);
    await tester.scrollUntilVisible(find.text('Tentar novamente'), 300, scrollable: list());
    await tester.pumpAndSettle();
    expect(find.text('Pedido 20'), findsOneWidget);

    await tester.tap(find.text('Tentar novamente'));
    await tester.pumpAndSettle();
    expect(find.text('Tentar novamente'), findsNothing);
    await tester.scrollUntilVisible(find.text('Pedido 21'), 300, scrollable: list());
  });

  testWidgets('loading again keeps the place in the list', (tester) async {
    server.next['/orders'] = [orders(1, 50, 'c1'), orders(51, 50, 'c2'), orders(1, 100, 'c2')];
    await open(tester);
    await tester.scrollUntilVisible(find.text('Pedido 60'), 500, scrollable: list());
    await tester.pumpAndSettle();

    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pumpAndSettle();
    expect(server.to('/orders').last.queryParameters['limit'], 100);
    expect(find.text('Pedido 60'), findsOneWidget);
  });

  testWidgets('shows the outline while it loads, still when the phone has less motion', (
    tester,
  ) async {
    Future<void> show({required bool still}) => tester.pumpWidget(
      MediaQuery(
        data: MediaQueryData(disableAnimations: still),
        child: const MaterialApp(home: SkeletonPage()),
      ),
    );
    final semantics = tester.ensureSemantics();
    await show(still: false);
    expect(find.bySemanticsLabel('Carregando'), findsOneWidget);
    expect(tester.hasRunningAnimations, isTrue);
    expect(tester.getSize(find.byType(Container).first).width, 800 - 32, reason: 'as a real card');
    await show(still: true);
    await tester.pump();
    expect(tester.hasRunningAnimations, isFalse);
    semantics.dispose();
  });
}
