import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';

typedef Json = Map<String, Object?>;

/// Answers as the API does, with one order in two rooms.
class FakeServer implements HttpClientAdapter {
  final requests = <RequestOptions>[];

  /// The next answers to a path, before the usual ones. A null means no connection.
  final next = <String, List<(int, Json)?>>{};
  String minimumAppVersion = '1.0.0';
  bool picking = false;
  final picked = <String, int>{};

  Iterable<RequestOptions> to(String path) => requests.where((request) => request.path == path);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? body,
    Future<void>? cancel,
  ) async {
    requests.add(options);
    final planned = next[options.path];
    if (planned != null && planned.isNotEmpty) {
      final answer = planned.removeAt(0);
      if (answer == null) {
        throw DioException.connectionError(requestOptions: options, reason: 'offline');
      }
      return _json(answer.$1, answer.$2);
    }
    final sent = options.data is String ? jsonDecode(options.data as String) as Json : const {};
    switch (options.path) {
      case '/meta':
        return _json(200, {'contractVersion': '2.2.0', 'minimumAppVersion': minimumAppVersion});
      case '/auth/login':
        return _json(200, {'token': 'secret', 'expiresAt': _time, 'user': user});
      case '/auth/logout':
        return ResponseBody.fromString('', 204);
      case '/me':
        return _json(200, user);
      case '/layout':
        return _json(200, layout);
      case '/orders':
        return _json(200, {
          'items': [order()['order']],
          'nextCursor': null,
        });
      case '/orders/o1':
        break;
      case '/orders/o1/picking/start':
        picking = true;
      case '/orders/o1/picking/release':
        picking = false;
      case '/orders/o1/picks':
        final line = sent['lineId'] as String;
        picked[line] = (picked[line] ?? 0) + (sent['units'] as int);
      case '/orders/o1/not-found-reports':
        break;
      case '/orders/o1/picking/complete':
        return _json(200, {
          ...order(),
          'session': null,
          'order': {...order()['order']! as Json, 'status': 'picked'},
        });
      default:
        return problem(404, 'not_found');
    }
    return _json(200, order());
  }

  @override
  void close({bool force = false}) {}

  static ResponseBody problem(int status, String code) => _json(status, refusal(status, code));

  static Json refusal(int status, String code) => {
    'type': 'about:blank',
    'title': code,
    'status': status,
    'code': code,
    'requestId': 'R1',
  };

  Json order() => {
    'order': {
      'id': 'o1',
      'number': '1001',
      'status': picking ? 'picking' : 'open',
      'returnsPending': false,
      'lineCount': 2,
      'importedAt': _time,
    },
    'session': picking
        ? {'pickerId': 'u1', 'pickerName': 'Pessoa Teste', 'startedAt': _time, 'expiresAt': _time}
        : null,
    'lines': [
      _line('l1', 'SKU002', 'Camisa branca M', 2, _place('a', 'A01', 3)),
      _line('l2', 'SKU001', 'Calça jeans azul 42', 3, _place('b', 'B01', 2)),
    ],
  };

  Json _line(String id, String code, String name, int units, Json place) {
    final left = units - (picked[id] ?? 0);
    return {
      'id': id,
      'skuId': 's$id',
      'skuCode': code,
      'name': name,
      'photoUrl': null,
      'barcode': '7890000000017',
      'unresolved': false,
      'orderedUnits': units,
      'pickedUnits': units - left,
      'missingUnits': 0,
      'returnUnits': 0,
      'locationUnknown': false,
      'tasks': [
        if (left > 0)
          {'location': place, 'units': left, 'lastSeenAt': _time, 'possiblyOutdated': id == 'l2'},
      ],
      'otherLocations': [
        if (left > 0)
          {
            'location': _place('a', 'A01', 1),
            'recordedNow': true,
            'lastSeenAt': _time,
            'possiblyOutdated': false,
          },
      ],
      'picks': [
        if (left < units)
          {'id': 'p$id', 'location': place, 'units': units - left, 'confirmedAt': _time},
      ],
    };
  }

  static const _time = '2026-12-29T15:00:00Z';

  static const user = {
    'id': 'u1',
    'username': 'teste',
    'displayName': 'Pessoa Teste',
    'role': 'staff',
    'warehouse': {'id': 'w1', 'name': 'Armazém'},
  };

  static final layout = {
    'warehouseId': 'w1',
    'floor': _floor,
    'rooms': [
      {'id': 'r1', 'name': 'Sala principal', 'floor': _floor, 'version': 1},
      {'id': 'r2', 'name': 'Câmara fria', 'floor': _floor, 'version': 1},
    ],
    'columns': [_column('a', 'A01', 'r1'), _column('b', 'B01', 'r2')],
  };

  static const _floor = {'widthMm': 6000, 'depthMm': 4000};

  static Json _column(String id, String code, String roomId) => {
    'id': id,
    'roomId': roomId,
    'code': code,
    'xMm': 1000,
    'yMm': 500,
    'widthMm': 1500,
    'depthMm': 600,
    'heightMm': 2000,
    'rotationDeg': 0,
    'levels': [for (var level = 1; level <= 3; level++) _place(id, code, level)],
    'version': 1,
  };

  static Json _place(String columnId, String code, int level) => {
    'id': '$columnId$level',
    'columnId': columnId,
    'level': level,
    'code': '$code-$level',
    'stockMode': 'volatile',
  };
}

ResponseBody _json(int status, Json body) => ResponseBody.fromString(
  jsonEncode(body),
  status,
  headers: {
    Headers.contentTypeHeader: [status < 400 ? 'application/json' : 'application/problem+json'],
  },
);
