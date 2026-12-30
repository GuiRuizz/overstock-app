import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../api/generated/overstock_api.dart' as api;
import '../api/problem.dart';
import '../format.dart';
import '../theme.dart';
import '../widgets.dart';
import 'order_sheet.dart';
import 'orders.dart';

class OrderLineCard extends ConsumerStatefulWidget {
  const OrderLineCard({
    super.key,
    required this.orderId,
    required this.line,
    required this.mine,
    required this.active,
    required this.onDone,
  });

  final String orderId;
  final api.OrderLine line;

  /// The signed-in user is the one picking the order.
  final bool mine;

  /// The order is not picked or cancelled yet.
  final bool active;
  final void Function(String message) onDone;

  @override
  ConsumerState<OrderLineCard> createState() => _OrderLineCardState();
}

class _OrderLineCardState extends ConsumerState<OrderLineCard> {
  bool _sending = false;
  String? _error;

  OrderController get _controller => ref.read(orderProvider(widget.orderId).notifier);

  api.OrderLine get _line => widget.line;
  int get _left => _line.orderedUnits - _line.pickedUnits;

  Future<void> _run(Future<void> Function() command, String done) async {
    if (_sending) return;
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      await command();
      if (mounted) widget.onDone(done);
    } catch (error) {
      if (mounted) setState(() => _error = errorMessage(error));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _pickLess(api.PickTask task) async {
    var taken = 0;
    final done = await showOrderSheet(
      context,
      title: 'Separar ${_line.skuCode}',
      description:
          'Há ${formatUnits(task.units)} reservadas para este pedido em ${task.location.code}.',
      units: (label: 'Unidades que você pegou', initial: task.units, most: task.units),
      submitLabel: 'Confirmar',
      send: (units, _) {
        taken = units;
        return _controller.pick(
          api.PickRequest(lineId: _line.id, locationId: task.location.id, units: units),
        );
      },
    );
    if (done && mounted) widget.onDone('${_line.skuCode}: ${formatUnits(taken)} separadas.');
  }

  Future<void> _lookAgain() async {
    if (_sending) return;
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      final after = await _controller.lookAgain();
      final line = after.lines.where((line) => line.id == _line.id).firstOrNull;
      if (!mounted) return;
      widget.onDone(
        line?.missingUnits == 0
            ? '${_line.skuCode}: unidades reservadas.'
            : '${_line.skuCode}: ainda não há unidades livres para tudo.',
      );
    } catch (error) {
      if (mounted) setState(() => _error = errorMessage(error));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _pickOther() async {
    var taken = 0;
    final done = await showOrderSheet(
      context,
      title: 'Separar ${_line.skuCode}',
      description: 'Falta separar ${formatUnits(_left)}',
      units: (label: 'Unidades que você pegou', initial: _left, most: _left),
      place: (
        label: 'De qual localização (opcional)',
        hint: 'Se for outro lugar, o sistema passa a saber que o produto também está lá.',
        initial: _line.tasks.firstOrNull?.location.code ?? '',
        required: false,
      ),
      submitLabel: 'Confirmar',
      send: (units, place) {
        taken = units;
        return _controller.pick(
          api.PickRequest(lineId: _line.id, locationId: place?.id, units: units),
        );
      },
    );
    if (done && mounted) widget.onDone('${_line.skuCode}: ${formatUnits(taken)} separadas.');
  }

  Future<void> _notFound(api.LocationRef from) async {
    final fixed = from.stockMode == api.StockMode.fixed;
    final done = await showOrderSheet(
      context,
      title: '${_line.skuCode} não está em ${from.code}?',
      description:
          '${fixed ? 'O sistema procura as unidades em outro lugar e não manda mais ninguém para lá, '
                    'até um administrador conferir.' : 'O produto deixa de estar registrado nesse '
                    'lugar, e o sistema mostra o próximo onde procurar.'} '
          'Se você pegou parte das unidades, confirme essa parte antes.',
      place: (
        label: 'Encontrei em outro lugar (opcional)',
        hint: 'Coluna e nível, como A03-2.',
        initial: '',
        required: false,
      ),
      refusePlace: (place) =>
          place.id == from.id ? 'Este é o lugar onde o produto não está.' : null,
      submitLabel: 'Confirmar que não está',
      send: (_, place) => _controller.reportNotFound(
        api.NotFoundReport(lineId: _line.id, locationId: from.id, foundAtLocationId: place?.id),
      ),
    );
    if (done && mounted) {
      widget.onDone(
        fixed
            ? '${_line.skuCode}: ${from.code} ficou marcado para um administrador conferir.'
            : '${_line.skuCode} não está mais registrado em ${from.code}.',
      );
    }
  }

  Future<void> _putBack() async {
    var returned = 0;
    final done = await showOrderSheet(
      context,
      title: 'Devolver ${_line.skuCode}',
      description: 'Guarde as unidades em uma prateleira e informe onde ficaram.',
      units: (label: 'Unidades devolvidas', initial: _line.returnUnits, most: _line.returnUnits),
      place: (
        label: 'Localização',
        hint: 'Coluna e nível, como A03-2.',
        initial: '',
        required: true,
      ),
      submitLabel: 'Confirmar devolução',
      send: (units, place) {
        returned = units;
        return _controller.putBack(
          api.ReturnRequest(lineId: _line.id, locationId: place!.id, units: units),
        );
      },
    );
    if (done && mounted) widget.onDone('${_line.skuCode}: ${formatUnits(returned)} devolvidas.');
  }

  String? _roomOf(api.LocationRef place) => roomOf(ref.watch(layoutProvider).value, place);

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final line = _line;
    final task = line.tasks.firstOrNull;
    final fixed = isFixed(line);
    final barcode = line.barcode;
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 12,
            children: [
              if (line.photoUrl case final url?)
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.network(
                    url,
                    width: 56,
                    height: 56,
                    cacheWidth: 168,
                    fit: BoxFit.cover,
                    excludeFromSemantics: true,
                    frameBuilder: (context, photo, frame, atOnce) => ColoredBox(
                      color: context.colors.muted,
                      child: atOnce
                          ? photo
                          : AnimatedOpacity(
                              opacity: frame == null ? 0 : 1,
                              duration: const Duration(milliseconds: 250),
                              child: photo,
                            ),
                    ),
                    errorBuilder: (_, _, _) => const SizedBox.shrink(),
                  ),
                ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(line.name ?? line.skuCode, style: text.titleMedium),
                    Text(
                      '${line.skuCode}${barcode == null ? '' : ', código de barras $barcode'}',
                      style: text.bodySmall?.copyWith(color: context.colors.mutedForeground),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (line.orderedUnits > 0)
            Wrap(
              spacing: 12,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  '${formatNumber(line.pickedUnits)} de ${formatUnits(line.orderedUnits)} no pedido',
                ),
                if (_left <= 0)
                  const StatusBadge(
                    tone: Tone.success,
                    icon: Icons.check_circle_outline,
                    label: 'Separado',
                  ),
              ],
            ),
          if (widget.active)
            for (final task in line.tasks) ...[
              _taskBox(task),
              if (fixed && widget.mine) _taskActions(task),
            ],
          if (widget.active && line.missingUnits > 0 && !line.unresolved)
            Notice(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 10,
                children: [
                  Text(
                    '${line.missingUnits == 1 ? 'Falta' : 'Faltam'} ${formatUnits(line.missingUnits)}: não há mais unidades livres '
                    'registradas no armazém.',
                  ),
                  if (widget.mine)
                    OutlinedButton(onPressed: _lookAgain, child: const Text('Procurar de novo')),
                ],
              ),
            ),
          if (widget.active && line.locationUnknown)
            const Notice(
              child: Text(
                'Não há lugar registrado para este produto. Procure e informe onde estava.',
              ),
            ),
          if (widget.active && line.unresolved)
            Notice(
              child: Text(
                'O SKU ${line.skuCode} não existe no cadastro de produtos, então não dá para '
                'separá-lo aqui. Avise um administrador.',
              ),
            ),
          if (widget.active && _left > 0 && line.otherLocations.isNotEmpty)
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  task != null
                      ? 'Se não estiver lá, procure em:'
                      : fixed
                      ? 'Outros lugares do produto:'
                      : 'Procure primeiro em:',
                  style: text.bodySmall?.copyWith(fontWeight: FontWeight.w600),
                ),
                for (final other in line.otherLocations)
                  Text(
                    '${[other.location.code, ?_roomOf(other.location)].join(', ')}, '
                    '${other.recordedNow ? 'visto em' : 'já esteve lá, em'} '
                    '${formatDateTime(other.lastSeenAt)}',
                    style: text.bodySmall,
                  ),
              ],
            ),
          // Beside the button that was used, so it is in sight.
          if (_error != null) ErrorText(_error!),
          if (widget.mine && _left > 0 && !line.unresolved && !fixed)
            task != null
                ? _taskActions(task)
                : FilledButton(onPressed: _pickOther, child: const Text('Informar o que peguei')),
          if (line.returnUnits > 0)
            Notice(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 10,
                children: [
                  Text(
                    'Há ${formatUnits(line.returnUnits)} separadas a mais do que o pedido pede agora.',
                  ),
                  FilledButton(onPressed: _putBack, child: const Text('Devolver ao estoque')),
                ],
              ),
            ),
          if (widget.mine)
            for (final pick in line.picks)
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${formatUnits(pick.units)} '
                      '${pick.location == null ? 'de lugar não informado' : 'de ${pick.location!.code}'}',
                      style: text.bodySmall,
                    ),
                  ),
                  OutlinedButton(
                    onPressed: () => _run(
                      () => _controller.undo(pick.id),
                      '${line.skuCode}: retirada desfeita.',
                    ),
                    child: Text(
                      'Desfazer',
                      semanticsLabel:
                          'Desfazer retirada de ${formatUnits(pick.units)} de ${line.skuCode}',
                    ),
                  ),
                ],
              ),
        ],
      ),
    );
  }

  Widget _taskActions(api.PickTask task) {
    final code = task.location.code;
    final fixed = task.location.stockMode == api.StockMode.fixed;
    // An item can have several places in fixed mode, so a screen reader also says which one.
    String? label(String text) => fixed ? text : null;
    // So that both fit beside each other on a common phone.
    final narrow = OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 10));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        FilledButton(
          onPressed: () => _run(
            () => _controller.pick(
              api.PickRequest(lineId: _line.id, locationId: task.location.id, units: task.units),
            ),
            '${_line.skuCode}: ${formatUnits(task.units)} separadas.',
          ),
          child: Text(
            _sending ? 'Salvando…' : 'Peguei ${formatUnits(task.units)}',
            semanticsLabel: label('Peguei ${formatUnits(task.units)} de $code'),
          ),
        ),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            if (!fixed)
              OutlinedButton(
                style: narrow,
                onPressed: _pickOther,
                child: const Text('Outra quantidade ou lugar'),
              )
            else if (task.units > 1)
              OutlinedButton(
                style: narrow,
                onPressed: () => _pickLess(task),
                child: Text('Peguei menos', semanticsLabel: label('Peguei menos de $code')),
              ),
            OutlinedButton(
              style: narrow,
              onPressed: () => _notFound(task.location),
              child: Text('Não encontrei', semanticsLabel: label('Não encontrei em $code')),
            ),
          ],
        ),
      ],
    );
  }

  Widget _taskBox(api.PickTask task) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    decoration: BoxDecoration(
      color: context.colors.primarySoft,
      borderRadius: BorderRadius.circular(10),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 4,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 6,
          children: [
            Icon(Icons.location_on, color: context.colors.primary),
            Expanded(
              child: Text(
                'Pegar ${formatUnits(task.units)} em ${task.location.code}',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
          ],
        ),
        Text(
          [?_roomOf(task.location), 'Visto lá em ${formatDateTime(task.lastSeenAt)}'].join('. '),
          style: Theme.of(context).textTheme.bodySmall,
        ),
        if (task.possiblyOutdated)
          const StatusBadge(
            tone: Tone.notice,
            icon: Icons.history,
            label: 'Pode ter mudado de lugar',
          ),
      ],
    ),
  );
}
