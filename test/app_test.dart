import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:overstock_app/main.dart';
import 'package:overstock_app/session/phone_lock.dart';
import 'package:overstock_app/session/session.dart';

import 'fake_phone.dart';
import 'fake_server.dart';

void main() {
  late FakeServer server;

  setUp(() => server = FakeServer());

  /// The 3D view cannot open in a test, so these also check that the app works without it (FR-14).
  Future<void> open(WidgetTester tester, {bool signedIn = true}) async {
    // The width of a common phone, and tall, because a list only builds what is in sight.
    tester.view.physicalSize = const Size(412, 2400);
    tester.view.devicePixelRatio = 1;
    // The bars of the system, as on a phone with three buttons.
    tester.view.padding = tester.view.viewPadding = const FakeViewPadding(top: 40, bottom: 52);
    addTearDown(tester.view.reset);
    final phone = FakePhone();
    FlutterSecureStorage.setMockInitialValues({});
    if (signedIn) phone.remember();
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

  Future<void> tap(WidgetTester tester, String text) async {
    await tester.ensureVisible(find.text(text).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text(text).last);
    await tester.pumpAndSettle();
  }

  Future<void> openOrder(WidgetTester tester, {bool start = true}) async {
    await open(tester);
    await tap(tester, 'Pedido 1001');
    if (start) await tap(tester, 'Começar a separar');
  }

  testWidgets('signs in, and keeps the token out of the login request', (tester) async {
    await open(tester, signedIn: false);
    await tap(tester, 'Entrar');
    expect(find.text('Informe o usuário.'), findsOneWidget);

    await tester.enterText(find.widgetWithText(TextFormField, 'Usuário'), 'teste');
    await tester.enterText(find.widgetWithText(TextFormField, 'Senha'), 'senha-de-teste');
    server.next['/auth/login'] = [(401, FakeServer.refusal(401, 'unauthenticated'))];
    await tap(tester, 'Entrar');
    expect(find.text('Usuário ou senha incorretos.'), findsOneWidget);

    await tap(tester, 'Entrar');
    expect(find.text('Pedido 1001'), findsOneWidget);
    expect(server.to('/auth/login').last.headers, isNot(contains('Authorization')));
    expect(server.to('/orders').first.headers, containsPair('Authorization', 'Bearer secret'));
    expect(await const FlutterSecureStorage().read(key: 'token'), isNull);
  });

  testWidgets('picks an order from two rooms and completes it', (tester) async {
    await openOrder(tester);
    expect(find.text('Sala principal: 2 un.'), findsOneWidget);
    expect(find.text('Pegar 2 un. em A01-3'), findsOneWidget);
    expect(find.textContaining('Câmara fria. Visto lá em'), findsOneWidget);
    expect(find.textContaining('A lista diz onde está cada item.'), findsOneWidget);

    await tap(tester, 'Peguei 2 un.');
    // Nothing is left in the first room.
    expect(find.text('Sala principal: 2 un.'), findsNothing);
    expect(find.text('Itens: 1 de 2 separados'), findsOneWidget);

    await tap(tester, 'Peguei 3 un.');
    await tap(tester, 'Concluir separação');
    expect(find.text('Concluir a separação?'), findsOneWidget);
    await tap(tester, 'Concluir separação');
    expect(server.to('/orders/o1/picking/complete').single.data, '{"acceptMissing":false}');
    expect(find.text('Separado'), findsWidgets);
    expect(find.text('Começar a separar'), findsNothing);
  });

  testWidgets('sends a pick without an answer again with the same key', (tester) async {
    await openOrder(tester);
    server.next['/orders/o1/picks'] = [null];
    await tap(tester, 'Peguei 2 un.');
    expect(find.textContaining('Verifique a conexão'), findsOneWidget);
    await tap(tester, 'Peguei 2 un.');
    await tap(tester, 'Peguei 3 un.');
    final keys = [
      for (final request in server.to('/orders/o1/picks')) request.headers['Idempotency-Key'],
    ];
    expect(keys, hasLength(3));
    expect(
      keys,
      everyElement(
        matches(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$'),
      ),
    );
    expect(keys[1], keys[0]);
    expect(keys[2], isNot(keys[0]));
  });

  testWidgets('fixed mode: takes from each reserved place and looks for the rest', (tester) async {
    /// The first line only, with units at two levels of the first rack.
    Json fixed(Map<int, int> unitsByLevel, int missing) {
      final order = (server..picking = true).order();
      final line = (order['lines']! as List).first as Json;
      final place = ((line['tasks']! as List).first as Json)['location']! as Json;
      return {
        ...order,
        'lines': [
          {
            ...line,
            'orderedUnits': 9,
            'missingUnits': missing,
            'tasks': [
              for (final MapEntry(key: level, value: units) in unitsByLevel.entries)
                {
                  'location': {
                    ...place,
                    'id': 'a$level',
                    'level': level,
                    'code': 'A01-$level',
                    'stockMode': 'fixed',
                  },
                  'units': units,
                  'lastSeenAt': '2026-12-29T15:00:00Z',
                  'possiblyOutdated': false,
                },
            ],
          },
        ],
      };
    }

    const path = '/orders/o1';
    server.next.addAll({
      path: [
        (200, fixed({1: 5, 3: 2}, 2)),
      ],
      '$path/picks': [
        (200, fixed({1: 5}, 2)),
        (200, fixed({1: 1}, 2)),
      ],
      '$path/picking/reallocate': [
        (200, fixed({1: 1, 2: 2}, 0)),
      ],
      '$path/not-found-reports': [(200, fixed({}, 3))],
    });
    await openOrder(tester, start: false);
    expect(find.textContaining('Faltam 2 un.'), findsOneWidget);
    expect(find.text('Outra quantidade ou lugar'), findsNothing);
    expect(find.text('Concluir separação'), findsNothing);
    expect(find.textContaining('Para concluir, confirme antes'), findsOneWidget);

    await tap(tester, 'Peguei 2 un.');
    expect(server.to('$path/picks').last.data, contains('"locationId":"a3","units":2'));
    await tap(tester, 'Peguei menos');
    await tester.enterText(find.widgetWithText(TextFormField, 'Unidades que você pegou'), '4');
    await tap(tester, 'Confirmar');
    expect(server.to('$path/picks').last.data, contains('"locationId":"a1","units":4'));
    expect(find.text('Peguei menos'), findsNothing, reason: 'one unit is all or nothing');

    await tap(tester, 'Procurar de novo');
    expect(find.text('SKU002: unidades reservadas.'), findsOneWidget);
    await tap(tester, 'Não encontrei');
    expect(find.text('SKU002 não está em A01-2?'), findsOneWidget);
    await tap(tester, 'Confirmar que não está');
    expect(find.textContaining('A01-2 ficou marcado'), findsOneWidget);
    expect(find.textContaining('Peguei'), findsNothing);
    expect(find.text('Informar o que peguei'), findsNothing);
    expect(find.text('Concluir separação'), findsOneWidget);
  });

  testWidgets('checks units and place before it sends them', (tester) async {
    await openOrder(tester);
    await tester.tap(find.text('Outra quantidade ou lugar').first);
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextFormField, 'Unidades que você pegou'), '9');
    await tester.enterText(
      find.widgetWithText(TextFormField, 'De qual localização (opcional)'),
      'Z99-1',
    );
    await tap(tester, 'Confirmar');
    expect(find.text('Informe no máximo 2.'), findsOneWidget);
    expect(find.text('Não existe localização com este código.'), findsOneWidget);
    expect(server.to('/orders/o1/picks'), isEmpty);

    await tester.enterText(find.widgetWithText(TextFormField, 'Unidades que você pegou'), '1');
    await tester.enterText(
      find.widgetWithText(TextFormField, 'De qual localização (opcional)'),
      'b01-1',
    );
    await tap(tester, 'Confirmar');
    expect(
      server.to('/orders/o1/picks').single.data,
      '{"lineId":"l1","locationId":"b1","units":1}',
    );
    expect(find.text('Itens: 0 de 2 separados'), findsOneWidget);
  });

  testWidgets('explains a refusal and loads the order again', (tester) async {
    await openOrder(tester);
    final before = server.to('/orders/o1').length;
    server.next['/orders/o1/picks'] = [(409, FakeServer.refusal(409, 'session_expired'))];
    server.picking = false;
    await tap(tester, 'Peguei 2 un.');
    expect(find.textContaining('A separação foi encerrada'), findsOneWidget);
    expect(server.to('/orders/o1').length, before + 1);
    expect(find.text('Começar a separar'), findsOneWidget);
  });

  testWidgets('returns to sign-in when the session ends', (tester) async {
    await open(tester);
    server.next['/orders/o1'] = [(401, FakeServer.refusal(401, 'unauthenticated'))];
    await tap(tester, 'Pedido 1001');
    expect(find.text('Sua sessão terminou. Entre novamente para continuar.'), findsOneWidget);
    expect(await const FlutterSecureStorage().read(key: 'token'), isNull);
  });

  testWidgets('keeps the saved access when there is no connection at the start', (tester) async {
    server.next['/meta'] = [null];
    await open(tester);
    expect(find.textContaining('Verifique a conexão'), findsOneWidget);
    await tap(tester, 'Desbloquear');
    expect(find.text('Pedido 1001'), findsOneWidget);
  });

  testWidgets('asks for a new version when the server needs one', (tester) async {
    server.minimumAppVersion = '1.0.1';
    await open(tester);
    expect(find.textContaining('Peça a versão nova'), findsOneWidget);
    expect(server.to('/auth/login'), isEmpty);
  });

  testWidgets('keeps every button clear of the bars of the system', (tester) async {
    void clear(String text) {
      final box = tester.getRect(find.text(text).last);
      expect(
        box.bottom,
        lessThanOrEqualTo(tester.view.physicalSize.height - 52 - 12),
        reason: text,
      );
      expect(box.top, greaterThanOrEqualTo(40), reason: text);
    }

    await openOrder(tester);
    clear('Pedido 1001');
    clear('Concluir separação');
    await tester.tap(find.text('Outra quantidade ou lugar').first);
    await tester.pumpAndSettle();
    clear('Voltar');
    await tap(tester, 'Voltar');

    // Once it is complete, no button is left at the bottom, and the list goes to the end.
    await tap(tester, 'Concluir separação');
    await tap(tester, 'Concluir mesmo assim');
    tester.view.physicalSize = const Size(412, 500);
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView), const Offset(0, -3000));
    await tester.pumpAndSettle();
    expect(tester.getRect(find.byType(ListView)).bottom, 500 - 52);
  });

  testWidgets('changes the appearance, keeps it, and signs out from the menu', (tester) async {
    Brightness shown() => Theme.of(tester.element(find.text('Pedidos').first)).brightness;

    await open(tester);
    expect(shown(), Brightness.light);
    await tester.tap(find.byTooltip('Sua conta'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Escuro'));
    await tester.pumpAndSettle();
    expect(shown(), Brightness.dark);
    expect(await const FlutterSecureStorage().read(key: 'theme'), 'dark');

    // The back button closes the menu and stays in the app.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Sair'), findsNothing);
    expect(find.text('Pedidos').first, findsOneWidget);

    await tester.tap(find.byTooltip('Sua conta'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sair'));
    await tester.pumpAndSettle();
    expect(find.text('Desbloquear'), findsOneWidget);
    expect(await const FlutterSecureStorage().read(key: 'theme'), 'dark');
  });

  testWidgets('follows the phone in dark mode', (tester) async {
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await open(tester);
    expect(Theme.of(tester.element(find.text('Pedidos').first)).brightness, Brightness.dark);
  });
}
