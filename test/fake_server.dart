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
  Json currentUser = user;
  String? countStatus;
  bool withQuantities = false;
  String stockMode = 'volatile';
  final visited = <String>{};
  List<Json> skus = [];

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
        return _json(200, {'token': 'secret', 'expiresAt': _time, 'user': currentUser});
      case '/auth/logout':
        return ResponseBody.fromString('', 204);
      case '/me':
        return _json(200, currentUser);
      case '/layout':
        return _json(200, layout);
      case '/orders':
        return _json(200, {
          'items': [order()['order']],
          'nextCursor': null,
        });
      case '/stock-settings':
        return _json(200, {
          'stockMode': stockMode,
          'countIntervalDays': 7,
          'chosen': true,
          'timeZone': 'America/Sao_Paulo',
          'schedule': stockMode == 'fixed'
              ? null
              : {'lastCompletedAt': null, 'dueDate': '2026-12-28', 'status': 'overdue'},
          'openCountId': null,
          'version': 1,
        });
      case '/counts' when options.method == 'POST':
        countStatus = 'open';
        withQuantities = sent['withQuantities'] as bool;
        return _json(201, _count);
      case '/counts':
        return _json(200, {
          'items': [if (countStatus != null) _count],
          'nextCursor': null,
        });
      case '/counts/c1':
        return _json(200, _count);
      case '/counts/c1/complete':
        countStatus = 'completed';
        return _json(200, _count);
      case '/counts/c1/locations':
        return _json(200, {
          'items': [
            for (final place in [_place('a', 'A01', 1), _place('b', 'B01', 2)])
              {
                'location': place,
                'visited': visited.contains(place['id']),
                'finishedAt': visited.contains(place['id']) ? _time : null,
                'finishedBy': visited.contains(place['id']) ? 'Pessoa Teste' : null,
              },
          ],
        });
      case '/counts/c1/not-found-skus':
        return _json(200, {
          'items': [if (visited.length < 2) sku('s9', 'SKU009', 'Boné', null)],
          'nextCursor': null,
        });
      case '/locations/a1':
        return _json(200, {
          'location': _place('a', 'A01', 1),
          'version': 7,
          'placements': _recorded,
        });
      case '/locations/b2':
        return _json(200, {
          'location': _place('b', 'B01', 2),
          'version': 3,
          'placements': <Json>[],
        });
      case '/counts/c1/locations/a1/finish' || '/counts/c1/locations/b2/finish':
        final id = options.path.split('/')[4];
        visited.add(id);
        return _json(200, {
          'contents': {
            'location': id == 'a1' ? _place('a', 'A01', 1) : _place('b', 'B01', 2),
            'version': 8,
            'placements': <Json>[],
          },
          'count': _count,
        });
      case '/skus':
        return _json(200, {'items': skus, 'nextCursor': null});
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

  Json get _count => {
    'id': 'c1',
    'status': countStatus,
    'withQuantities': withQuantities,
    'startedAt': _time,
    'startedBy': 'Ana Souza',
    'endedAt': countStatus == 'open' ? null : _time,
    'visitedLocations': visited.length,
    'totalLocations': 2,
  };

  /// At A01-1, before anyone counts it.
  static final _recorded = [
    for (final (id, code, name) in [('s1', 'SKU001', 'Calça jeans'), ('s2', 'SKU002', 'Camisa')])
      {
        'id': 'p$id',
        'sku': {'id': id, 'code': code, 'name': name, 'photoUrl': null},
        'location': _place('a', 'A01', 1),
        'quantity': null,
        'quantityRecordedAt': null,
        'reservedUnits': 0,
        'lastSeenAt': _time,
        'possiblyOutdated': false,
        'reportedMissingAt': null,
        'version': 1,
      },
  ];

  static Json sku(String id, String code, String name, String? barcode) => {
    'id': id,
    'code': code,
    'name': name,
    'photoUrl': null,
    'barcode': barcode,
    'active': true,
    'erpUnits': 10,
    'needsLocation': false,
    'placedUnits': null,
    'unplacedUnits': null,
    'overplacedUnits': null,
  };

  static const user = {
    'features': ['orders', 'counts', 'barcode'],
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
