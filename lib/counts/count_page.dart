import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../api/attempt.dart';
import '../api/generated/overstock_api.dart' as api;
import '../api/paged.dart';
import '../api/problem.dart';
import '../format.dart';
import '../loading.dart';
import '../orders/order_sheet.dart';
import '../orders/orders.dart';
import '../session/session.dart';
import '../theme.dart';
import '../widgets.dart';
import 'counts.dart';
import 'counts_page.dart';

enum _List { toDo, visited, notFound }

class CountPage extends ConsumerStatefulWidget {
  const CountPage({super.key, required this.countId});

  final String countId;

  @override
  ConsumerState<CountPage> createState() => _CountPageState();
}

class _CountPageState extends ConsumerState<CountPage> {
  late final _lifecycle = AppLifecycleListener(onResume: _refresh);
  final _attempt = Attempt();
  _List _list = _List.toDo;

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
    ref
      ..invalidate(countProvider(widget.countId))
      ..invalidate(notFoundProvider(widget.countId))
      ..invalidate(layoutProvider);
    try {
      await ref.read(countProvider(widget.countId).future);
    } catch (_) {
      // The page shows the error.
    }
  }

  void _open(api.LocationRef place) => context.push('/contagens/${widget.countId}/${place.id}');

  Future<void> _complete(CountDetail detail, Paged<api.Sku>? notFound) async {
    final toDo = [
      for (final place in detail.locations)
        if (!place.visited) place.location.code,
    ];
    final missing = [for (final sku in notFound?.items ?? const <api.Sku>[]) sku.code];
    final incomplete = toDo.isNotEmpty || missing.isNotEmpty;
    String some(List<String> codes) =>
        '${codes.take(12).join(', ')}${codes.length > 12 ? ' e outros' : ''}';
    final more = notFound?.next == null ? '' : 'mais de ';
    final done = await showOrderSheet(
      context,
      title: incomplete ? 'Concluir com itens faltando?' : 'Concluir a contagem?',
      description:
          'O prazo da próxima contagem começa agora. Depois de concluída, esta não pode ser '
          'reaberta.',
      notes: [
        if (notFound == null) 'A lista de produtos não encontrados ainda não carregou.',
        if (toDo.isNotEmpty) 'Lugares não visitados: ${formatNumber(toDo.length)} (${some(toDo)}).',
        if (missing.isNotEmpty)
          'Produtos com estoque no ERP não encontrados: '
              '$more${formatNumber(missing.length)} (${some(missing)}).',
      ],
      submitLabel: incomplete ? 'Concluir mesmo assim' : 'Concluir contagem',
      send: (_, _) => _attempt.send(
        'complete $incomplete',
        (key) => ref
            .read(apiProvider)
            .counts
            .completeCount(
              countId: widget.countId,
              idempotencyKey: key,
              // Only accepts what is on the screen. Otherwise the server refuses an incomplete count.
              body: api.CountComplete(acceptIncomplete: notFound != null && incomplete),
            ),
      ),
    );
    if (!mounted) return;
    await _refresh();
    if (!done || !mounted) return;
    ref
      ..invalidate(countsProvider)
      ..invalidate(stockSettingsProvider);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Contagem concluída. O resultado está na web.'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final count = ref.watch(countProvider(widget.countId));
    final notFound = ref.watch(notFoundProvider(widget.countId));
    final layout = ref.watch(layoutProvider).value;
    final detail = count.value;
    return Scaffold(
      appBar: AppBar(title: Text('Contagem', style: Theme.of(context).textTheme.titleLarge)),
      bottomNavigationBar: detail == null || !isOpen(detail.count)
          ? null
          : _actions(detail, notFound.value),
      body: SafeArea(
        child: detail == null
            ? count.hasError
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: LoadError(message: errorMessage(count.error!), onRetry: _refresh),
                      ),
                    )
                  : const SkeletonPage()
            : RefreshIndicator(
                onRefresh: _refresh,
                child: _lists(detail, notFound, layout, count.hasError ? count.error : null),
              ),
      ),
    );
  }

  Widget _actions(CountDetail detail, Paged<api.Sku>? notFound) {
    final next = nextPlace(detail.locations);
    const complete = Text('Concluir contagem');
    void onComplete() => _complete(detail, notFound);
    return BottomActions(
      children: [
        if (next != null) ...[
          FilledButton(onPressed: () => _open(next), child: Text('Contar o próximo: ${next.code}')),
          OutlinedButton(onPressed: onComplete, child: complete),
        ] else
          FilledButton(onPressed: onComplete, child: complete),
      ],
    );
  }

  Widget _lists(
    CountDetail detail,
    AsyncValue<Paged<api.Sku>> notFound,
    api.Layout? layout,
    Object? error,
  ) {
    final api.Count count = detail.count;
    final toDo = [...detail.locations.where((place) => !place.visited)];
    final visited = [...detail.locations.where((place) => place.visited)];
    final skus = notFound.value;
    final muted = Theme.of(context).textTheme.bodySmall
        ?.copyWith(color: context.colors.mutedForeground);
    final (int length, Widget Function(int) row, String empty) = switch (_list) {
      _List.toDo => (
        toDo.length,
        (i) => _Row(
          title: toDo[i].location.code,
          detail: roomOf(layout, toDo[i].location),
          onTap: isOpen(count) ? () => _open(toDo[i].location) : null,
        ),
        'Todos os lugares foram visitados.',
      ),
      _List.visited => (
        visited.length,
        (i) => _Row(
          title: visited[i].location.code,
          detail: [
            ?roomOf(layout, visited[i].location),
            if (visited[i].finishedAt case final at?)
              '${formatDateTime(at)}, por ${visited[i].finishedBy}',
          ].join('. '),
          onTap: isOpen(count) ? () => _open(visited[i].location) : null,
        ),
        'Nenhum lugar visitado ainda.',
      ),
      _List.notFound => (
        skus?.items.length ?? 0,
        (i) => _Row(
          title: skus!.items[i].name,
          detail: [
            skus.items[i].code,
            if (skus.items[i].erpUnits case final units?) '${formatUnits(units)} no ERP',
          ].join(', '),
        ),
        'Todos os produtos com estoque no ERP foram encontrados.',
      ),
    };
    final header = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '${countKind(count)}. Iniciada em ${formatDateTime(count.startedAt)} por ${count.startedBy}.',
        ),
        const SizedBox(height: 14),
        if (!isOpen(count)) ...[
          Notice(
            child: Text(
              count.status == api.CountStatus.completed
                  ? 'Esta contagem foi concluída.'
                  : 'Esta contagem foi cancelada.',
            ),
          ),
          const SizedBox(height: 14),
        ],
        CountProgress(count),
        if (error != null) ...[const SizedBox(height: 12), ErrorText(errorMessage(error))],
        const SizedBox(height: 16),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (list, label) in [
              (_List.toDo, 'Faltam ${formatNumber(toDo.length)}'),
              (_List.visited, 'Visitados ${formatNumber(visited.length)}'),
              (_List.notFound, 'Produtos não encontrados'),
            ])
              ChoiceChip(
                label: Text(label),
                selected: list == _list,
                onSelected: (_) => setState(() => _list = list),
              ),
          ],
        ),
        const SizedBox(height: 16),
        if (_list == _List.notFound && isOpen(count)) ...[
          Text('Inclui os que estão em lugares ainda não visitados.', style: muted),
          const SizedBox(height: 12),
        ],
        if (_list == _List.notFound && notFound.hasError)
          LoadError(message: errorMessage(notFound.error!), onRetry: _refresh)
        else if (length == 0)
          skus == null && _list == _List.notFound ? const SkeletonCards() : Text(empty),
      ],
    );
    final more = _list == _List.notFound && skus?.next != null;
    // Only what is in sight is built: a warehouse can have thousands of places.
    return ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(16),
      itemCount: length + (more ? 2 : 1),
      itemBuilder: (_, index) => index == 0
          ? header
          : index <= length
          ? row(index - 1)
          : LoadMore(
              key: ObjectKey(skus!.items),
              load: ref.read(notFoundProvider(widget.countId).notifier).loadMore,
            ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.title, this.detail, this.onTap});

  final String title;
  final String? detail;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
      side: BorderSide(color: context.colors.border),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: context.colors.background,
        shape: shape,
        child: InkWell(
          customBorder: shape,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: text.titleMedium),
                      if (detail != null && detail!.isNotEmpty)
                        Text(
                          detail!,
                          style: text.bodySmall?.copyWith(color: context.colors.mutedForeground),
                        ),
                    ],
                  ),
                ),
                if (onTap != null) Icon(Icons.chevron_right, color: context.colors.mutedForeground),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
