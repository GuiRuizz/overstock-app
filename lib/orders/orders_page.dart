import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../api/generated/overstock_api.dart' as api;
import '../api/problem.dart';
import '../format.dart';
import '../session/session.dart';
import '../theme.dart';
import '../viewer/floor_viewer.dart';
import '../widgets.dart';
import 'order_status.dart';
import 'orders.dart';

class OrdersPage extends ConsumerStatefulWidget {
  const OrdersPage({super.key});

  @override
  ConsumerState<OrdersPage> createState() => _OrdersPageState();
}

class _OrdersPageState extends ConsumerState<OrdersPage> {
  OrderSearch _search = (list: OrderList.open, number: '');
  // The API counts reading as use of the session, so there is no timer.
  late final _lifecycle = AppLifecycleListener(onResume: _refresh);
  bool _loadingMore = false;
  String? _moreError;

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
    ref.invalidate(ordersProvider(_search));
    try {
      await ref.read(ordersProvider(_search).future);
    } catch (_) {
      // The list shows the error.
    }
  }

  void _show(OrderSearch search) => setState(() {
    _search = search;
    _moreError = null;
  });

  Future<void> _loadMore() async {
    if (_loadingMore) return;
    setState(() {
      _loadingMore = true;
      _moreError = null;
    });
    try {
      await ref.read(ordersProvider(_search).notifier).loadMore();
    } catch (error) {
      if (mounted) setState(() => _moreError = errorMessage(error));
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Both load now, so that an order opens with its places in sight (NFR-1).
    ref.watch(floorViewerProvider);
    ref.watch(layoutProvider);
    final orders = ref.watch(ordersProvider(_search));
    final user = ref.watch(userProvider);
    final page = orders.value;
    return Scaffold(
      appBar: AppBar(
        title: Image.asset('assets/images/logo.png', height: 30, semanticLabel: 'Overstock'),
        actions: [
          PopupMenuButton<void>(
            tooltip: 'Sua conta',
            icon: const Icon(Icons.account_circle_outlined, size: 28),
            itemBuilder: (_) => [
              PopupMenuItem(
                enabled: false,
                child: Text('${user.displayName}\n${user.warehouse.name}'),
              ),
              PopupMenuItem(
                onTap: () => ref.read(sessionProvider.notifier).signOut(),
                child: const Text('Sair'),
              ),
            ],
          ),
        ],
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _refresh,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.symmetric(vertical: 20),
            children: [
              _padded(
                Semantics(
                  header: true,
                  child: Text('Pedidos', style: Theme.of(context).textTheme.headlineMedium),
                ),
              ),
              const SizedBox(height: 16),
              _padded(
                TextField(
                  decoration: const InputDecoration(
                    labelText: 'Buscar pelo número do pedido',
                    prefixIcon: Icon(Icons.search),
                  ),
                  textInputAction: TextInputAction.search,
                  autocorrect: false,
                  maxLength: 60,
                  buildCounter: (_, {required currentLength, required isFocused, maxLength}) =>
                      null,
                  onSubmitted: (text) => _show((list: _search.list, number: text.trim())),
                  onChanged: (text) {
                    if (text.isEmpty) _show((list: _search.list, number: ''));
                  },
                ),
              ),
              const SizedBox(height: 12),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  spacing: 8,
                  children: [
                    for (final list in OrderList.values)
                      ChoiceChip(
                        label: Text(list.label),
                        selected: list == _search.list,
                        onSelected: (_) => _show((list: list, number: _search.number)),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              if (orders.hasError)
                _padded(LoadError(message: errorMessage(orders.error!), onRetry: _refresh))
              else if (page == null)
                const Center(
                  child: Padding(padding: EdgeInsets.all(32), child: CircularProgressIndicator()),
                ),
              if (page != null) ...[
                if (page.items.isEmpty)
                  _padded(
                    Text(
                      _search.number.isEmpty
                          ? _search.list.empty
                          : 'Nenhum pedido com número “${_search.number}” nesta lista.',
                    ),
                  ),
                for (final order in page.items) _OrderCard(order),
                if (page.nextCursor != null)
                  _padded(
                    OutlinedButton(
                      onPressed: _loadMore,
                      child: Text(_loadingMore ? 'Carregando…' : 'Carregar mais pedidos'),
                    ),
                  ),
                if (_moreError != null) ...[
                  const SizedBox(height: 12),
                  _padded(ErrorText(_moreError!)),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _padded(Widget child) =>
      Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: child);
}

class _OrderCard extends StatelessWidget {
  const _OrderCard(this.order);

  final api.OrderSummary order;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
      side: const BorderSide(color: AppColors.border),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Material(
        color: AppColors.background,
        shape: shape,
        child: InkWell(
          customBorder: shape,
          onTap: () => context.push('/pedidos/${order.id}'),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Pedido ${order.number}', style: text.titleMedium),
                      const SizedBox(height: 2),
                      Text(
                        '${order.lineCount == 1 ? '1 item' : '${formatNumber(order.lineCount)} itens'}, '
                        'recebido em ${formatDateTime(order.importedAt)}',
                        style: text.bodySmall?.copyWith(color: AppColors.mutedForeground),
                      ),
                      const SizedBox(height: 10),
                      OrderStatusBadges(order),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right, color: AppColors.mutedForeground),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
