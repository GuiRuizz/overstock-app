import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/attempt.dart';
import '../api/generated/overstock_api.dart' as api;
import '../api/problem.dart';
import '../session/session.dart';

enum OrderList {
  open('Para separar', 'Nenhum pedido para separar.', status: api.OrderStatus.open),
  picking('Em separação', 'Ninguém está separando pedidos agora.', status: api.OrderStatus.picking),
  returns('Com devolução', 'Nenhum pedido tem unidades a devolver.', returnsPending: true),
  picked('Separados', 'Nenhum pedido separado.', status: api.OrderStatus.picked),
  all('Todos', 'Nenhum pedido ainda. Os pedidos vêm do ERP na sincronização.');

  const OrderList(this.label, this.empty, {this.status, this.returnsPending});

  final String label;
  final String empty;
  final api.OrderStatus? status;
  final bool? returnsPending;
}

typedef OrderSearch = ({OrderList list, String number});

final ordersProvider = AsyncNotifierProvider.autoDispose
    .family<OrdersController, api.OrderPage, OrderSearch>(OrdersController.new);

/// The orders loaded so far, as one page.
class OrdersController extends AsyncNotifier<api.OrderPage> {
  OrdersController(this.search);

  final OrderSearch search;

  @override
  Future<api.OrderPage> build() => _load(ref.watch(apiProvider));

  Future<api.OrderPage> _load(api.OverstockApi client, {String? cursor}) =>
      client.orders.listOrders(
        status: search.list.status,
        returnsPending: search.list.returnsPending,
        number: search.number.isEmpty ? null : search.number,
        cursor: cursor,
      );

  Future<void> loadMore() async {
    final before = state.value;
    if (before?.nextCursor == null) return;
    final next = await _load(ref.read(apiProvider), cursor: before!.nextCursor);
    // The list may have been loaded again in the meantime.
    if (!ref.mounted || !identical(state.value, before)) return;
    state = AsyncData(
      api.OrderPage(items: [...before.items, ...next.items], nextCursor: next.nextCursor),
    );
  }
}

final layoutProvider = FutureProvider((ref) => ref.watch(apiProvider).layout.getLayout());

/// The name of the room, only when there is more than one.
String? roomOf(api.Layout? layout, api.LocationRef place) {
  if (layout == null || layout.rooms.length < 2) return null;
  final roomId = layout.columns.where((column) => column.id == place.columnId).firstOrNull?.roomId;
  return layout.rooms.where((room) => room.id == roomId).firstOrNull?.name;
}

final orderProvider = AsyncNotifierProvider.autoDispose
    .family<OrderController, api.OrderDetail, String>(OrderController.new);

/// One order. Every command answers with the order as it is afterwards.
class OrderController extends AsyncNotifier<api.OrderDetail> {
  OrderController(this.orderId);

  final String orderId;

  final _attempt = Attempt();

  @override
  Future<api.OrderDetail> build() async {
    final order = await ref.watch(apiProvider).orders.getOrder(orderId: orderId);
    _attempt.forget();
    return order;
  }

  Future<void> start() =>
      _send('start', (orders, key) => orders.startPicking(orderId: orderId, idempotencyKey: key));

  Future<void> release() => _send(
    'release',
    (orders, key) => orders.releasePicking(orderId: orderId, idempotencyKey: key),
  );

  Future<void> complete({required bool acceptMissing}) => _send(
    'complete $acceptMissing',
    (orders, key) => orders.completePicking(
      orderId: orderId,
      idempotencyKey: key,
      body: api.CompleteRequest(acceptMissing: acceptMissing),
    ),
  );

  Future<void> pick(api.PickRequest body) => _send(
    'pick ${jsonEncode(body)}',
    (orders, key) => orders.confirmPick(orderId: orderId, idempotencyKey: key, body: body),
  );

  /// Looks again for units that are missing, and gives the order as it is afterwards.
  Future<api.OrderDetail> lookAgain() async {
    await _send(
      'again',
      (orders, key) => orders.reallocatePicking(orderId: orderId, idempotencyKey: key),
    );
    return state.requireValue;
  }

  Future<void> undo(String pickId) => _send(
    'undo $pickId',
    (orders, key) => orders.undoPick(orderId: orderId, pickId: pickId, idempotencyKey: key),
  );

  Future<void> reportNotFound(api.NotFoundReport body) => _send(
    'missing ${jsonEncode(body)}',
    (orders, key) => orders.reportItemNotFound(orderId: orderId, idempotencyKey: key, body: body),
  );

  Future<void> putBack(api.ReturnRequest body) => _send(
    'return ${jsonEncode(body)}',
    (orders, key) => orders.returnPickedUnits(orderId: orderId, idempotencyKey: key, body: body),
  );

  Future<void> _send(
    String what,
    Future<api.OrderDetail> Function(api.OrdersClient orders, String key) call,
  ) async {
    try {
      final order = await _attempt.send(what, (key) => call(ref.read(apiProvider).orders, key));
      if (!ref.mounted) return;
      state = AsyncData(order);
      ref.invalidate(ordersProvider);
    } on DioException catch (error) {
      // The server refused it because the order is not as it was on the screen.
      if (Problem.of(error) != null && ref.mounted) ref.invalidateSelf();
      rethrow;
    }
  }
}

/// In fixed mode the order takes only what it has reserved, and units can be missing.
bool isFixed(api.OrderLine line) =>
    line.tasks.any((task) => task.location.stockMode == api.StockMode.fixed) ||
    (line.missingUnits > 0 && !line.unresolved);
