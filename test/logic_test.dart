import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:overstock_app/api/generated/overstock_api.dart';
import 'package:overstock_app/orders/order_floor.dart';
import 'package:overstock_app/session/server_address.dart';
import 'package:overstock_app/session/session.dart';

import 'fake_server.dart';

void main() {
  test('reads the address of the server', () {
    const good = {
      'estoque.exemplo.com.br': 'https://estoque.exemplo.com.br',
      ' https://estoque.exemplo.com.br/ ': 'https://estoque.exemplo.com.br',
      '192.168.0.10:8190': 'http://192.168.0.10:8190',
      'http://10.0.2.2:8190': 'http://10.0.2.2:8190',
      'localhost:8190': 'http://localhost:8190',
    };
    good.forEach((typed, address) => expect('${readServerAddress(typed)}', address, reason: typed));
    // The password would travel without encryption.
    const refused = [
      '',
      'http://estoque.exemplo.com.br',
      'http://8.8.8.8',
      'http://172.32.0.1',
      'http://10.exemplo.com.br',
      'ftp://10.0.0.1',
      'https://a@b.com',
      'a b',
    ];
    for (final typed in refused) {
      expect(readServerAddress(typed), isNull, reason: typed);
    }
  });

  test('compares versions by number', () {
    expect(isOlder('1.9.0', '1.10.0'), isTrue);
    expect(isOlder('1.0.0', '1.0.0'), isFalse);
    expect(isOlder('2.0.0', '1.10.0'), isFalse);
    expect(isOlder('1.0', '1.0.1'), isTrue);
  });

  test('the app knows its own version', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    expect(pubspec, contains('version: $appVersion+'));
  });

  test('sends the drawing only the racks of the room, and joins units at one level', () {
    final layout = Layout.fromJson(FakeServer.layout);
    final order = OrderDetail.fromJson(FakeServer().order());
    final lines = [...order.lines, order.lines.first];

    final (:units, :first) = unitsByRoom(lines, layout.columns);
    expect(units, {'r1': 4, 'r2': 3});
    expect(first, 'r1');

    final scene = sceneOf(layout.rooms.first, layout.columns, lines);
    expect(scene['racks'], [allOf(containsPair('code', 'A01'), containsPair('levelCount', 3))]);
    expect((scene['marks']! as List).first, {'columnId': 'a', 'level': 3, 'text': 'A01-3: 4 un.'});
  });
}
