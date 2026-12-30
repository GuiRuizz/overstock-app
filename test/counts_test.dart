import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:overstock_app/counts/counts.dart';
import 'package:overstock_app/main.dart';
import 'package:overstock_app/scanner/scanner_page.dart';
import 'package:overstock_app/session/phone_lock.dart';
import 'package:overstock_app/session/session.dart';

import 'fake_phone.dart';
import 'fake_server.dart';

void main() {
  late FakeServer server;

  /// What the camera reads next.
  late void Function(String code) read;

  setUp(() => server = FakeServer());

  Future<void> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(412, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final phone = FakePhone()..remember();
    await tester.pumpWidget(
      OverstockRoot(
        overrides: [
          httpAdapterProvider.overrideWithValue(server),
          phoneLockProvider.overrideWithValue(phone),
          cameraProvider.overrideWithValue((onCode) {
            read = onCode;
            return const Text('câmera');
          }),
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

  Future<void> openCount(WidgetTester tester, {bool withQuantities = false}) async {
    server
      ..countStatus = 'open'
      ..withQuantities = withQuantities;
    await open(tester);
    await tap(tester, 'Contagens');
    await tap(tester, 'Continuar a contagem');
  }

  Future<void> scan(WidgetTester tester, String code) async {
    read(code);
    await tester.pumpAndSettle();
  }

  Object? sent(String place) =>
      jsonDecode(server.to('/counts/c1/locations/$place/finish').last.data as String);

  testWidgets('starts a count, confirms a place with one tap and completes', (tester) async {
    await open(tester);
    await tap(tester, 'Contagens');
    expect(find.text('Contagem atrasada: venceu em 28/12/2026'), findsOneWidget);
    await tap(tester, 'Iniciar contagem');
    await tap(tester, 'Iniciar contagem');
    expect(server.to('/counts').last.data, isNot(contains('true')));
    expect(find.text('0 de 2 lugares visitados'), findsOneWidget);

    await tap(tester, 'Contar o próximo: A01-1');
    await tap(tester, 'Está tudo aqui, nada mudou');
    expect(sent('a1'), {
      'version': 7,
      'skus': [
        {'skuId': 's1'},
        {'skuId': 's2'},
      ],
    });
    // The next place opens by itself, and it had nothing.
    expect(find.text('Contar B01-2'), findsOneWidget);
    expect(find.text('Câmara fria'), findsOneWidget);
    await tap(tester, 'Finalizar: B01-2 está vazio');
    expect(sent('b2'), {'version': 3, 'skus': <Object>[]});

    expect(find.text('2 de 2 lugares visitados'), findsOneWidget);
    await tap(tester, 'Concluir contagem');
    expect(find.text('Concluir a contagem?'), findsOneWidget);
    await tap(tester, 'Concluir contagem');
    expect(server.to('/counts/c1/complete').single.data, '{"acceptIncomplete":false}');
    expect(find.text('Esta contagem foi concluída.'), findsOneWidget);
  });

  testWidgets('asks before products leave a place, and says what is missing at the end', (
    tester,
  ) async {
    await openCount(tester);
    await tap(tester, 'Contar o próximo: A01-1');
    await tap(tester, 'Calça jeans');
    await tap(tester, 'Finalizar com 1 produto');
    expect(find.text('SKU002: Camisa'), findsOneWidget);
    expect(server.to('/counts/c1/locations/a1/finish'), isEmpty);
    await tap(tester, 'Finalizar');
    expect(sent('a1'), {
      'version': 7,
      'skus': [
        {'skuId': 's1'},
      ],
    });
    expect(find.text('Contar B01-2'), findsOneWidget);

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('1 de 2 lugares visitados'), findsOneWidget);
    await tap(tester, 'Concluir contagem');
    expect(find.text('Lugares não visitados: 1 (B01-2).'), findsOneWidget);
    expect(find.textContaining('não encontrados: 1 (SKU009)'), findsOneWidget);
    await tap(tester, 'Concluir mesmo assim');
    expect(server.to('/counts/c1/complete').single.data, '{"acceptIncomplete":true}');
  });

  testWidgets('reads several barcodes without closing the camera', (tester) async {
    await openCount(tester);
    await tap(tester, 'Contar o próximo: A01-1');
    await tap(tester, 'Ler código de barras');

    // Registered with the zero in front that the camera leaves out.
    server.skus = [FakeServer.sku('s1', 'SKU001', 'Calça jeans', '0123456789012')];
    await scan(tester, '123456789012');
    expect(find.text('SKU001 marcado: Calça jeans'), findsOneWidget);
    await scan(tester, '123456789012');
    expect(server.to('/skus'), hasLength(1), reason: 'the camera sees a code many times');

    server.skus = [FakeServer.sku('s5', 'SKU005', 'Meia', '789')];
    await scan(tester, '789');
    expect(find.text('SKU005 marcado: Meia'), findsOneWidget);
    server.skus = [];
    await scan(tester, '555');
    expect(find.text('Nenhum produto tem o código 555.'), findsOneWidget);
    server.next['/skus'] = [null];
    await scan(tester, '556');
    expect(find.textContaining('Verifique a conexão'), findsOneWidget);
    server.skus = [
      FakeServer.sku('s6', 'SKU006', 'Luva P', '777'),
      FakeServer.sku('s7', 'SKU007', 'Luva M', '777'),
    ];
    await scan(tester, '777');
    expect(find.textContaining('Mais de um produto'), findsOneWidget);
    await tap(tester, 'Pronto');

    await tester.tap(find.widgetWithText(ListTile, 'Luva M').last);
    await tester.tap(find.bySemanticsLabel('Adicionar SKU007'));
    await tester.pumpAndSettle();
    expect(find.text('Não estava registrado aqui.'), findsNothing);
    await tap(tester, 'Finalizar com 3 produtos');
    await tap(tester, 'Finalizar');
    expect((sent('a1')! as Map)['skus'], [
      {'skuId': 's1'},
      {'skuId': 's5'},
      {'skuId': 's7'},
    ]);
  });

  testWidgets('a full count needs every quantity', (tester) async {
    await openCount(tester, withQuantities: true);
    await tap(tester, 'Contar o próximo: A01-1');
    expect(find.text('Está tudo aqui, nada mudou'), findsNothing);
    await tap(tester, 'Calça jeans');
    await tap(tester, 'Camisa');
    await tap(tester, 'Finalizar com 2 produtos');
    expect(find.text('Informe a quantidade.'), findsNWidgets(2));

    await tester.tap(find.text('Informar quantidade').first);
    await tester.pumpAndSettle();
    await tap(tester, 'Usar esta quantidade');
    expect(find.text('Informe pelo menos uma unidade.'), findsOneWidget);
    await tap(tester, 'Adicionar caixas fechadas');
    await tester.enterText(find.widgetWithText(TextFormField, 'Caixas'), '5');
    await tester.enterText(find.widgetWithText(TextFormField, 'Un. por caixa'), '12');
    await tester.enterText(find.widgetWithText(TextFormField, 'Unidades avulsas'), '3');
    await tap(tester, 'Usar esta quantidade');
    expect(find.text('Contado: 63 un. (5 × 12, 3 avulsas)'), findsOneWidget);
    await tap(tester, 'Informar quantidade');
    await tester.enterText(find.widgetWithText(TextFormField, 'Unidades avulsas'), '4');
    await tap(tester, 'Usar esta quantidade');
    await tap(tester, 'Finalizar com 2 produtos');
    expect((sent('a1')! as Map)['skus'], [
      {
        'skuId': 's1',
        'quantity': {
          'boxes': [
            {'unitsPerBox': 12, 'count': 5},
          ],
          'looseUnits': 3,
        },
      },
      {
        'skuId': 's2',
        'quantity': {'boxes': <Object>[], 'looseUnits': 4},
      },
    ]);
  });

  testWidgets('sends again with the same key, and loads a place that changed', (tester) async {
    await openCount(tester);
    await tap(tester, 'Contar o próximo: A01-1');
    const path = '/counts/c1/locations/a1/finish';
    server.next[path] = [null, (409, FakeServer.refusal(409, 'version_conflict'))];
    await tap(tester, 'Está tudo aqui, nada mudou');
    expect(find.textContaining('Verifique a conexão'), findsOneWidget);
    final loads = server.to('/locations/a1').length;
    await tap(tester, 'Está tudo aqui, nada mudou');
    expect(find.textContaining('mudou enquanto você contava'), findsOneWidget);
    expect(server.to('/locations/a1').length, loads + 1);
    await tap(tester, 'Está tudo aqui, nada mudou');
    final keys = [for (final request in server.to(path)) request.headers['Idempotency-Key']];
    expect(keys[1], keys[0]);
    expect(keys[2], isNot(keys[0]));
  });

  testWidgets('shows only the features that are on', (tester) async {
    server
      ..countStatus = 'open'
      ..currentUser = {
        ...FakeServer.user,
        'features': ['counts'],
      };
    await open(tester);
    expect(find.text('Contagem em andamento'), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
    await tap(tester, 'Continuar a contagem');
    await tap(tester, 'Contar o próximo: A01-1');
    expect(find.text('Ler código de barras'), findsNothing);

    // The superadmin turns counts off while the person works.
    server
      ..currentUser = {...FakeServer.user, 'features': <String>[]}
      ..next['/counts/c1/locations/a1/finish'] = [
        (403, FakeServer.refusal(403, 'feature_disabled')),
      ];
    await tap(tester, 'Está tudo aqui, nada mudou');
    expect(find.textContaining('Nenhum recurso está ligado'), findsOneWidget);
  });

  testWidgets('has no counts in fixed mode', (tester) async {
    server.stockMode = 'fixed';
    await open(tester);
    await tap(tester, 'Contagens');
    expect(find.textContaining('o armazém está no modo fixo'), findsOneWidget);
    expect(find.text('Iniciar contagem'), findsNothing);
  });

  test('a barcode matches with or without zeros in front', () {
    const sku = (id: '1', code: '0042', name: 'x', barcode: '0123');
    expect(exactly([sku], '123'), [sku]);
    expect(exactly([sku], '00123'), [sku]);
    expect(exactly([sku], '0042'), [sku]);
    expect(exactly([sku], '42'), isEmpty);
    expect(withoutZeros('000'), '0');
    expect(withoutZeros('00AB'), '00AB');
  });
}
