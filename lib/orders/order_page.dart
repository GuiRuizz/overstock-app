import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../api/generated/overstock_api.dart' as api;
import '../api/problem.dart';
import '../format.dart';
import '../loading.dart';
import '../session/session.dart';
import '../theme.dart';
import '../widgets.dart';
import 'order_floor.dart';
import 'order_line.dart';
import 'order_sheet.dart';
import 'order_status.dart';
import 'orders.dart';

class OrderPage extends ConsumerStatefulWidget {
  const OrderPage({super.key, required this.orderId});

  final String orderId;

  @override
  ConsumerState<OrderPage> createState() => _OrderPageState();
}

class _OrderPageState extends ConsumerState<OrderPage> {
  late final _lifecycle = AppLifecycleListener(onResume: _refresh);
  bool _sending = false;
  Object? _error;

  OrderController get _controller => ref.read(orderProvider(widget.orderId).notifier);

  @override
  void initState() {
    super.initState();
    _lifecycle;
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    // An administrator may have moved a rack since then.
    ref
      ..invalidate(layoutProvider)
      ..invalidate(orderProvider(widget.orderId));
    try {
      await ref.read(orderProvider(widget.orderId).future);
    } catch (_) {
      // The page shows the error.
    }
  }

  void _say(String message) {
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
        ),
      );
  }

  Future<void> _run(Future<void> Function() command, String done) async {
    if (_sending) return;
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      await command();
      if (mounted) _say(done);
    } catch (error) {
      if (mounted) setState(() => _error = error);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _complete(List<api.OrderLine> lines) async {
    final missing = [
      for (final line in lines)
        if (line.pickedUnits < line.orderedUnits) line,
    ];
    final done = await showOrderSheet(
      context,
      title: missing.isEmpty ? 'Concluir a separação?' : 'Concluir com itens faltando?',
      description: 'Depois de concluir, não é possível desfazer as retiradas.',
      notes: [
        for (final line in missing)
          '${line.skuCode}: falta separar ${formatUnits(line.orderedUnits - line.pickedUnits)}',
      ],
      submitLabel: missing.isEmpty ? 'Concluir separação' : 'Concluir mesmo assim',
      send: (_, _) => _controller.complete(acceptMissing: missing.isNotEmpty),
    );
    if (done && mounted) _say('Pedido separado.');
  }

  @override
  Widget build(BuildContext context) {
    final order = ref.watch(orderProvider(widget.orderId));
    final detail = order.value;
    return Scaffold(
      // The sheets move up with the keyboard. The drawing behind them stays.
      resizeToAvoidBottomInset: false,
      appBar: AppBar(
        title: Text(
          detail == null ? 'Pedido' : 'Pedido ${detail.order.number}',
          style: Theme.of(context).textTheme.titleLarge,
        ),
      ),
      body: SafeArea(
        child: detail == null
            ? order.hasError
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: LoadError(message: errorMessage(order.error!), onRetry: _refresh),
                      ),
                    )
                  : const SkeletonPage()
            : _picking(detail, loadError: order.hasError ? order.error : null),
      ),
      // Here, messages show above it and never cover the button.
      bottomNavigationBar: detail == null ? null : _mainAction(detail),
    );
  }

  bool _isMine(api.OrderDetail detail) =>
      detail.session != null && detail.session!.pickerId == ref.watch(userProvider).id;

  Widget? _mainAction(api.OrderDetail detail) {
    final api.OrderDetail(:order, :lines) = detail;
    final mine = _isMine(detail);
    if (order.status != api.OrderStatus.open && !mine) return null;
    final all = lines.every((line) => line.pickedUnits >= line.orderedUnits);
    final reserved = lines.any((line) => isFixed(line) && line.tasks.isNotEmpty);
    const complete = Text('Concluir separação');
    return DecoratedBox(
      decoration: BoxDecoration(
        color: context.colors.background,
        border: Border(top: BorderSide(color: context.colors.border)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: !mine
              ? FilledButton(
                  onPressed: () => _run(_controller.start, 'Separação iniciada.'),
                  child: Text(_sending ? 'Iniciando…' : 'Começar a separar'),
                )
              : reserved
              ? Text(
                  'Para concluir, confirme antes “Peguei” ou “Não encontrei” em cada lugar.',
                  style: TextStyle(color: context.colors.mutedForeground),
                )
              : all && !order.returnsPending
              ? FilledButton(onPressed: () => _complete(lines), child: complete)
              : OutlinedButton(onPressed: () => _complete(lines), child: complete),
        ),
      ),
    );
  }

  Widget _picking(api.OrderDetail detail, {Object? loadError}) {
    final (:order, :session, :lines) = (
      order: detail.order,
      session: detail.session,
      lines: detail.lines,
    );
    final user = ref.watch(userProvider);
    final mine = _isMine(detail);
    final active = order.status == api.OrderStatus.open || order.status == api.OrderStatus.picking;
    final picked = lines.where((line) => line.pickedUnits >= line.orderedUnits).length;
    final error = _error ?? loadError;
    final busyWith = _error == null || Problem.of(_error)?.code != 'picker_busy'
        ? null
        : Problem.of(_error)?.orderId;
    // On a small phone the list keeps more than half of the screen.
    final height = (MediaQuery.sizeOf(context).height * 0.32).clamp(140.0, 340.0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Outside the list, because the drawing takes every drag.
        if (active) OrderFloor(lines: lines, height: height),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(16),
              children: [
                OrderStatusBadges(order),
                if (session != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    '${mine ? 'Você está separando este pedido' : '${session.pickerName} está separando este pedido'}. '
                    'Sem nenhuma ação, ele é liberado em ${formatDateTime(session.expiresAt)}.',
                    style: TextStyle(color: context.colors.mutedForeground),
                  ),
                ],
                if (order.status == api.OrderStatus.cancelled) ...[
                  const SizedBox(height: 12),
                  Notice(
                    child: Text(
                      'O pedido foi cancelado no ERP.'
                      '${order.returnsPending ? ' Devolva ao estoque o que já tinha sido separado.' : ''}',
                    ),
                  ),
                ],
                if (error != null) ...[
                  const SizedBox(height: 12),
                  ErrorText(errorMessage(error)),
                  if (busyWith != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: OutlinedButton(
                        onPressed: () => context.pushReplacement('/pedidos/$busyWith'),
                        child: const Text('Abrir o pedido que você está separando'),
                      ),
                    ),
                ],
                const SizedBox(height: 16),
                Semantics(
                  header: true,
                  child: Text(
                    order.status == api.OrderStatus.cancelled
                        ? 'Itens'
                        : 'Itens: $picked de ${lines.length} separados',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                const SizedBox(height: 12),
                if (lines.isEmpty) const Text('Este pedido não tem itens.'),
                for (final line in lines)
                  Padding(
                    // Keeps the message of a line when what is above it changes.
                    key: ValueKey(line.id),
                    padding: const EdgeInsets.only(bottom: 12),
                    child: OrderLineCard(
                      orderId: order.id,
                      line: line,
                      mine: mine,
                      active: active,
                      onDone: _say,
                    ),
                  ),
                if (session != null && (mine || user.role == api.AccountRole.accountAdmin))
                  OutlinedButton(
                    onPressed: () => _run(
                      _controller.release,
                      'Pedido liberado. O que já foi separado continua registrado.',
                    ),
                    child: Text(mine ? 'Parar e liberar o pedido' : 'Liberar para outra pessoa'),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
