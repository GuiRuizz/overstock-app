import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../api/attempt.dart';
import '../api/generated/overstock_api.dart' as api;
import '../api/problem.dart';
import '../loading.dart';
import '../orders/order_sheet.dart';
import '../orders/orders.dart';
import '../scanner/scanner_page.dart';
import '../session/session.dart';
import '../theme.dart';
import '../widgets.dart';
import 'counts.dart';
import 'quantity_sheet.dart';

/// Records what is at one place (FR-38). Opens the next one after it.
class CountLocationPage extends ConsumerStatefulWidget {
  const CountLocationPage({super.key, required this.countId, required this.locationId});

  final String countId;
  final String locationId;

  @override
  ConsumerState<CountLocationPage> createState() => _CountLocationPageState();
}

class _CountLocationPageState extends ConsumerState<CountLocationPage> {
  final _attempt = Attempt();
  final _search = TextEditingController();

  /// What the person is looking at. A newer load must not change it without them noticing.
  api.LocationContents? _base;
  final _added = <CountedProduct>[];
  final _here = <String>{};
  final _quantities = <String, api.QuantityInput>{};

  List<CountedProduct>? _results;
  bool _moreResults = false;
  String _searched = '';
  bool _searching = false;
  bool _sending = false;
  bool _showMissing = false;
  Object? _searchError;
  Object? _error;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  List<CountedProduct> get _products {
    final recorded = [
      for (final placement in _base!.placements)
        (
          id: placement.sku.id,
          code: placement.sku.code,
          name: placement.sku.name,
          // Known after a search or a scan.
          barcode: _added.where((sku) => sku.id == placement.sku.id).firstOrNull?.barcode,
        ),
    ];
    final ids = {for (final sku in recorded) sku.id};
    return [...recorded, ..._added.where((sku) => !ids.contains(sku.id))];
  }

  void _mark(CountedProduct sku) => setState(() {
    if (!_added.any((other) => other.id == sku.id)) _added.add(sku);
    _here.add(sku.id);
    _results = null;
    _search.clear();
  });

  Future<List<CountedProduct>> _find(String text) async {
    final page = await ref.read(apiProvider).stock.listSkus(q: withoutZeros(text));
    if (!mounted) return const [];
    final found = [...page.items.map(productOf)];
    final same = exactly(found, text);
    if (same.length == 1) {
      _mark(same.single);
      return same;
    }
    setState(() {
      _results = same.isEmpty ? found : same;
      _moreResults = same.isEmpty && page.nextCursor != null;
      _searched = text;
    });
    return same;
  }

  Future<void> _submitSearch() async {
    final text = _search.text.trim();
    if (text.isEmpty || _searching) return;
    setState(() {
      _searching = true;
      _searchError = null;
    });
    try {
      await _find(text);
    } catch (error) {
      if (mounted) setState(() => _searchError = error);
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  Future<ScanAnswer> _scanned(String code) async {
    final known = exactly(_products, code);
    if (known.length == 1) _mark(known.single);
    final found = known.length == 1 ? known : await _find(code);
    if (found.length == 1) {
      final CountedProduct(:name, code: sku) = found.single;
      return (message: '$sku marcado: $name', ok: true);
    }
    if (found.isEmpty && mounted) setState(() => _results = null);
    return (
      message: found.isEmpty
          ? 'Nenhum produto tem o código $code.'
          : 'Mais de um produto tem este código. Toque em Pronto e escolha na lista.',
      ok: false,
    );
  }

  Future<void> _scan() => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => ScannerPage(title: 'Ler em ${_base!.location.code}', onCode: _scanned),
    ),
  );

  Future<void> _askQuantity(CountedProduct sku) async {
    final quantity = await showQuantitySheet(context, code: sku.code, initial: _quantities[sku.id]);
    if (quantity != null && mounted) setState(() => _quantities[sku.id] = quantity);
  }

  Future<void> _finish(api.Count count, {bool unchanged = false}) async {
    if (_sending) return;
    final recorded = {for (final placement in _base!.placements) placement.sku.id};
    final products = _products;
    final here = [...products.where((sku) => (unchanged ? recorded : _here).contains(sku.id))];
    if (count.withQuantities && here.any((sku) => !_quantities.containsKey(sku.id))) {
      setState(() => _showMissing = true);
      return;
    }
    final leaving = [
      for (final sku in products)
        if (recorded.contains(sku.id) && !here.contains(sku)) sku,
    ];
    final code = _base!.location.code;
    final body = api.FinishLocationRequest(
      version: _base!.version,
      skus: [for (final sku in here) api.CountedSku(skuId: sku.id, quantity: _quantities[sku.id])],
    );
    if (leaving.isEmpty) {
      setState(() {
        _sending = true;
        _error = null;
      });
      try {
        await _send(body);
        _leave();
      } catch (error) {
        await _refused(error);
      } finally {
        if (mounted) setState(() => _sending = false);
      }
      return;
    }
    // Products leave the record, so a tap by mistake must not be enough.
    Object? refusal;
    final done = await showOrderSheet(
      context,
      title: here.isEmpty ? '$code está vazio?' : 'Finalizar $code?',
      description:
          '${leaving.length == 1 ? 'Este produto não foi marcado e sai' : 'Estes produtos não foram marcados e saem'} '
          'de $code:',
      notes: [for (final sku in leaving) '${sku.code}: ${sku.name}'],
      submitLabel: here.isEmpty ? 'Está vazio' : 'Finalizar',
      send: (_, _) async {
        try {
          await _send(body);
        } catch (error) {
          refusal = error;
          rethrow;
        }
      },
    );
    if (done) {
      _leave();
    } else if (refusal != null) {
      await _refused(refusal!);
    }
  }

  Future<void> _refused(Object error) async {
    if (!mounted) return;
    setState(() => _error = error);
    switch (Problem.of(error)?.code) {
      case 'version_conflict':
        ref.invalidate(contentsProvider(widget.locationId));
        try {
          final current = await ref.read(contentsProvider(widget.locationId).future);
          if (mounted) setState(() => _base = current);
        } catch (_) {
          // The message stays, and the next try is refused again.
        }
      case 'count_closed':
        ref.invalidate(countProvider(widget.countId));
    }
  }

  Future<void> _send(api.FinishLocationRequest body) => _attempt.send(
    jsonEncode(body),
    (key) => ref
        .read(apiProvider)
        .counts
        .finishCountLocation(
          countId: widget.countId,
          locationId: widget.locationId,
          idempotencyKey: key,
          body: body,
        ),
  );

  /// To the next place, or back to the count when there is none.
  void _leave() {
    if (!mounted) return;
    final places = ref.read(countProvider(widget.countId)).value?.locations ?? const [];
    final next = nextPlace(places, after: widget.locationId);
    ref
      ..invalidate(countProvider(widget.countId))
      ..invalidate(notFoundProvider(widget.countId))
      ..invalidate(contentsProvider(widget.locationId))
      ..invalidate(countsProvider);
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text('${_base!.location.code} contado.'),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
        ),
      );
    if (next == null) {
      context.pop();
    } else {
      context.pushReplacement('/contagens/${widget.countId}/${next.id}');
    }
  }

  @override
  Widget build(BuildContext context) {
    final count = ref.watch(countProvider(widget.countId));
    final contents = ref.watch(contentsProvider(widget.locationId));
    final layout = ref.watch(layoutProvider).value;
    if (_base == null && contents.hasValue && !contents.isLoading) _base = contents.value;
    final base = _base;
    final open = count.value == null ? null : isOpen(count.value!.count);
    final error = count.value == null ? count.error : (base == null ? contents.error : null);
    return Scaffold(
      appBar: AppBar(
        title: Text(
          base == null ? 'Contar' : 'Contar ${base.location.code}',
          style: Theme.of(context).textTheme.titleLarge,
        ),
      ),
      bottomNavigationBar: base == null || open != true ? null : _actions(count.value!.count),
      body: SafeArea(
        child: open == false
            ? const Padding(
                padding: EdgeInsets.all(16),
                child: Notice(
                  child: Text(
                    'Esta contagem já foi concluída ou cancelada, então não recebe mais registros.',
                  ),
                ),
              )
            : base == null || open == null
            ? error == null
                  ? const SkeletonPage()
                  : Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: LoadError(
                          message: errorMessage(error),
                          onRetry: () => ref
                            ..invalidate(countProvider(widget.countId))
                            ..invalidate(contentsProvider(widget.locationId)),
                        ),
                      ),
                    )
            : _form(count.value!.count, base, roomOf(layout, base.location)),
      ),
    );
  }

  Widget _actions(api.Count count) {
    final code = _base!.location.code;
    final marked = _products.where((sku) => _here.contains(sku.id)).length;
    // One tap when nothing changed (NFR-11). A full count needs every quantity.
    final untouched = marked == 0 && _base!.placements.isNotEmpty && !count.withQuantities;
    if (_sending) {
      return const BottomActions(
        children: [FilledButton(onPressed: null, child: Text('Salvando…'))],
      );
    }
    return BottomActions(
      children: untouched
          ? [
              FilledButton(
                onPressed: () => _finish(count, unchanged: true),
                child: const Text('Está tudo aqui, nada mudou'),
              ),
              OutlinedButton(onPressed: () => _finish(count), child: const Text('Está vazio')),
            ]
          : [
              FilledButton(
                onPressed: () => _finish(count),
                child: Text(
                  marked == 0
                      ? 'Finalizar: $code está vazio'
                      : 'Finalizar com ${marked == 1 ? '1 produto' : '$marked produtos'}',
                ),
              ),
            ],
    );
  }

  Widget _form(api.Count count, api.LocationContents base, String? room) {
    final products = _products;
    final recorded = {for (final placement in base.placements) placement.sku.id: placement};
    final canScan = ref.watch(userProvider).features.contains(api.Feature.featureBarcode);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (room != null) ...[
          Text(room, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 4),
        ],
        Text(
          base.placements.isEmpty
              ? 'Nenhum produto registrado aqui. Adicione os que encontrar.'
              : 'Marque o que está aqui agora, e adicione o que não aparece na lista.',
        ),
        const SizedBox(height: 16),
        if (canScan) ...[
          FilledButton.icon(
            onPressed: _scan,
            icon: const Icon(Icons.qr_code_scanner),
            label: const Text('Ler código de barras'),
          ),
          const SizedBox(height: 12),
        ],
        TextField(
          controller: _search,
          decoration: InputDecoration(
            labelText: 'Nome, SKU ou código de barras',
            suffixIcon: IconButton(
              tooltip: 'Buscar',
              onPressed: _submitSearch,
              icon: const Icon(Icons.search),
            ),
          ),
          textInputAction: TextInputAction.search,
          autocorrect: false,
          maxLength: 100,
          buildCounter: (_, {required currentLength, required isFocused, maxLength}) => null,
          onSubmitted: (_) => _submitSearch(),
        ),
        if (_searching) const LinearProgressIndicator(),
        if (_searchError != null) ...[
          const SizedBox(height: 12),
          ErrorText(errorMessage(_searchError!)),
        ],
        if (_results case final results?) ...[
          const SizedBox(height: 12),
          if (results.isEmpty) Text('Nenhum produto encontrado para “$_searched”.'),
          for (final sku in results)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(sku.name),
              subtitle: Text(sku.code),
              trailing: OutlinedButton(
                onPressed: () => _mark(sku),
                child: Text('Adicionar', semanticsLabel: 'Adicionar ${sku.code}'),
              ),
            ),
          if (_moreResults) const Text('Há mais resultados. Escreva mais do nome.'),
        ],
        if (_error != null) ...[const SizedBox(height: 16), ErrorText(errorMessage(_error!))],
        const SizedBox(height: 16),
        for (final sku in products)
          Padding(
            key: ValueKey(sku.id),
            padding: const EdgeInsets.only(bottom: 12),
            child: _ProductCard(
              sku: sku,
              recorded: recorded[sku.id],
              here: _here.contains(sku.id),
              quantity: _quantities[sku.id],
              needsQuantity: count.withQuantities,
              showMissing: _showMissing,
              onChanged: (here) => setState(() => here ? _here.add(sku.id) : _here.remove(sku.id)),
              onQuantity: () => _askQuantity(sku),
            ),
          ),
      ],
    );
  }
}

class _ProductCard extends StatelessWidget {
  const _ProductCard({
    required this.sku,
    required this.recorded,
    required this.here,
    required this.quantity,
    required this.needsQuantity,
    required this.showMissing,
    required this.onChanged,
    required this.onQuantity,
  });

  final CountedProduct sku;
  final api.Placement? recorded;
  final bool here;
  final api.QuantityInput? quantity;
  final bool needsQuantity;
  final bool showMissing;
  final ValueChanged<bool> onChanged;
  final VoidCallback onQuantity;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final text = Theme.of(context).textTheme;
    final before = recorded?.quantity;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
      side: BorderSide(color: here ? colors.primary : colors.border, width: here ? 2 : 1),
    );
    return Material(
      color: colors.background,
      shape: shape,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CheckboxListTile(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            controlAffinity: ListTileControlAffinity.leading,
            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            value: here,
            onChanged: (value) => onChanged(value!),
            title: Text(sku.name, style: text.titleMedium),
            subtitle: Text(
              '${sku.code}\n${recorded == null
                  ? 'Não estava registrado aqui.'
                  : before == null
                  ? 'Registrado sem quantidade.'
                  : 'Registrado: ${formatQuantity(before.boxes, before.looseUnits)}'}',
              style: text.bodySmall?.copyWith(color: colors.mutedForeground),
            ),
          ),
          if (here)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 10,
                children: [
                  if (quantity case final quantity?)
                    Text(
                      'Contado: ${formatQuantity(quantity.boxes, quantity.looseUnits)}',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    )
                  else if (needsQuantity && showMissing)
                    const ErrorText('Informe a quantidade.'),
                  OutlinedButton(
                    onPressed: onQuantity,
                    child: Text(
                      quantity != null
                          ? 'Mudar quantidade'
                          : 'Informar quantidade${needsQuantity ? '' : ' (opcional)'}',
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
