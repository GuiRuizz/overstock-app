import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:overstock_app/api/generated/overstock_api.dart';
import 'package:overstock_app/orders/order_floor.dart';
import 'package:overstock_app/session/session.dart';

import 'fake_server.dart';

void main() {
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
