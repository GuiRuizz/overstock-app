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
  late FakePhone phone;

  setUp(() {
    server = FakeServer();
    phone = FakePhone();
    FlutterSecureStorage.setMockInitialValues({});
  });

  Future<void> open(WidgetTester tester, {Duration lockAfter = Duration.zero}) async {
    tester.view.physicalSize = const Size(412, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      OverstockRoot(
        key: UniqueKey(),
        overrides: [
          httpAdapterProvider.overrideWithValue(server),
          phoneLockProvider.overrideWithValue(phone),
          lockAfterProvider.overrideWithValue(lockAfter),
        ],
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String text) async {
    await tester.tap(find.text(text).last);
    await tester.pumpAndSettle();
  }

  Future<void> signIn(WidgetTester tester) async {
    await tester.enterText(find.widgetWithText(TextFormField, 'Usuário'), 'teste');
    await tester.enterText(find.widgetWithText(TextFormField, 'Senha'), 'senha-de-teste');
    await tap(tester, 'Entrar');
  }

  Future<void> leaveAndReturn(WidgetTester tester) async {
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pumpAndSettle();
  }

  testWidgets('saves the access, and the next time only asks for the lock', (tester) async {
    await open(tester);
    await signIn(tester);
    expect(find.text('Pedido 1001'), findsOneWidget);
    expect(phone.asked, 1);
    final stored = await const FlutterSecureStorage().readAll();
    expect(stored.keys, ['account'], reason: 'the token only stays in memory');
    expect(stored.values.single, isNot(contains('senha-de-teste')));

    await open(tester);
    expect(phone.asked, 2);
    expect(find.text('Pedido 1001'), findsOneWidget);
    expect(server.to('/auth/login').last.data, contains('senha-de-teste'));
  });

  testWidgets('saves nothing when the person does not want it', (tester) async {
    await open(tester);
    await tap(tester, 'Salvar meu acesso');
    await signIn(tester);
    expect(find.text('Pedido 1001'), findsOneWidget);
    expect(phone.asked, 0);

    await leaveAndReturn(tester);
    expect(find.text('Desbloquear'), findsNothing);
    await open(tester);
    expect(find.text('Entrar no Overstock'), findsOneWidget);
  });

  testWidgets('signs in without saving when the person closes the prompt', (tester) async {
    await open(tester);
    phone.failWith = 10;
    await signIn(tester);
    expect(find.text('Pedido 1001'), findsOneWidget);
    expect(find.textContaining('Seu acesso não foi salvo'), findsOneWidget);
    expect(await const FlutterSecureStorage().readAll(), isEmpty);
  });

  testWidgets('does not offer it on a phone without a lock', (tester) async {
    phone.available = false;
    await open(tester);
    expect(find.text('Salvar meu acesso'), findsNothing);
    await signIn(tester);
    expect(find.text('Pedido 1001'), findsOneWidget);
    expect(phone.secret, isNull);
  });

  testWidgets('stays closed until the phone confirms the person', (tester) async {
    phone
      ..remember()
      ..failWith = 10;
    await open(tester);
    expect(find.text('Olá, Pessoa Teste'), findsOneWidget);
    expect(server.requests, isEmpty);

    phone.failWith = 7;
    await tap(tester, 'Desbloquear');
    expect(find.textContaining('Não foi possível usar o desbloqueio'), findsOneWidget);
    expect(server.requests, isEmpty);

    await tap(tester, 'Desbloquear');
    expect(find.text('Pedido 1001'), findsOneWidget);
  });

  testWidgets('forgets a saved password that no longer works', (tester) async {
    phone.remember();
    server.next['/auth/login'] = [(401, FakeServer.refusal(401, 'unauthenticated'))];
    await open(tester);
    expect(find.text('O acesso salvo não vale mais. Entre com a senha.'), findsOneWidget);
    expect(phone.secret, isNull);
    expect(await const FlutterSecureStorage().readAll(), isEmpty);
  });

  testWidgets('signing out keeps the access, and the person can remove it', (tester) async {
    phone.remember();
    await open(tester);
    await tester.tap(find.byTooltip('Sua conta'));
    await tester.pumpAndSettle();
    await tap(tester, 'Sair');
    expect(find.text('Desbloquear'), findsOneWidget);
    expect(phone.asked, 1, reason: 'it must not sign in again by itself');

    await tap(tester, 'Remover este acesso do celular');
    expect(find.text('Entrar no Overstock'), findsOneWidget);
    expect(phone.secret, isNull);
  });

  testWidgets('locks the open app after some time away, and keeps the page', (tester) async {
    phone.remember();
    await open(tester);
    await tap(tester, 'Pedido 1001');
    expect(find.text('Começar a separar'), findsOneWidget);

    phone.failWith = 10;
    await leaveAndReturn(tester);
    expect(find.text('Olá, Pessoa Teste'), findsOneWidget);
    expect(find.text('Começar a separar').hitTestable(), findsNothing);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Desbloquear'), findsOneWidget);

    final logins = server.to('/auth/login').length;
    await tap(tester, 'Desbloquear');
    expect(find.text('Começar a separar').hitTestable(), findsOneWidget);
    expect(server.to('/auth/login'), hasLength(logins));
  });

  testWidgets('a short time away does not lock', (tester) async {
    phone.remember();
    await open(tester, lockAfter: const Duration(minutes: 5));
    await leaveAndReturn(tester);
    expect(phone.asked, 1);
    expect(find.text('Desbloquear'), findsNothing);
  });

  testWidgets('leaves from the lock', (tester) async {
    phone.remember();
    await open(tester);
    phone.failWith = 10;
    await leaveAndReturn(tester);
    await tap(tester, 'Sair');
    expect(find.text('Entrar com a senha'), findsOneWidget);
    expect(server.to('/auth/logout'), hasLength(1));
  });
}
