import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../api/generated/overstock_api.dart' as api;

/// Asks how many units of a product are at the place. Null when the person gives up.
Future<api.QuantityInput?> showQuantitySheet(
  BuildContext context, {
  required String code,
  api.QuantityInput? initial,
}) => showModalBottomSheet<api.QuantityInput>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  enableDrag: false,
  builder: (_) => _QuantitySheet(code: code, initial: initial),
);

class _QuantitySheet extends StatefulWidget {
  const _QuantitySheet({required this.code, required this.initial});

  final String code;
  final api.QuantityInput? initial;

  @override
  State<_QuantitySheet> createState() => _QuantitySheetState();
}

typedef _Box = ({TextEditingController count, TextEditingController units});

class _QuantitySheetState extends State<_QuantitySheet> {
  final _form = GlobalKey<FormState>();
  late final _loose = TextEditingController(
    text: widget.initial == null ? '' : '${widget.initial!.looseUnits}',
  );
  late final List<_Box> _boxes = [
    for (final box in widget.initial?.boxes ?? const <api.BoxCount>[])
      _box('${box.count}', '${box.unitsPerBox}'),
  ];

  static _Box _box([String count = '', String units = '']) =>
      (count: TextEditingController(text: count), units: TextEditingController(text: units));

  @override
  void dispose() {
    _loose.dispose();
    for (final box in _boxes) {
      box.count.dispose();
      box.units.dispose();
    }
    super.dispose();
  }

  static int? _read(TextEditingController field) => int.tryParse(field.text.trim());

  static String? _checkBox(String? text) {
    final value = int.tryParse(text!.trim()) ?? 0;
    return value < 1 || value > 100000 ? 'De 1 a 100.000.' : null;
  }

  String? _checkLoose(String? text) {
    final units = int.tryParse(text!.trim()) ?? 0;
    if (units > 1000000) return 'Informe no máximo 1.000.000.';
    return units == 0 && _boxes.isEmpty ? 'Informe pelo menos uma unidade.' : null;
  }

  void _submit() {
    if (!_form.currentState!.validate()) return;
    Navigator.pop(
      context,
      api.QuantityInput(
        boxes: [
          for (final box in _boxes)
            api.BoxCount(unitsPerBox: _read(box.units)!, count: _read(box.count)!),
        ],
        looseUnits: _read(_loose) ?? 0,
      ),
    );
  }

  Widget _number(
    TextEditingController controller,
    String label,
    String? Function(String?) check, {
    bool autofocus = false,
  }) => TextFormField(
    controller: controller,
    autofocus: autofocus,
    decoration: InputDecoration(labelText: label),
    keyboardType: TextInputType.number,
    inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(7)],
    validator: check,
  );

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, 24, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text(
                'Quantidade de ${widget.code}',
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            const SizedBox(height: 20),
            _number(_loose, 'Unidades avulsas', _checkLoose, autofocus: true),
            for (final box in _boxes) ...[
              const SizedBox(height: 14),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 10,
                children: [
                  Expanded(child: _number(box.count, 'Caixas', _checkBox)),
                  Expanded(child: _number(box.units, 'Un. por caixa', _checkBox)),
                  IconButton(
                    tooltip: 'Remover estas caixas',
                    onPressed: () => setState(() => _boxes.remove(box)),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 14),
            if (_boxes.length < 100)
              OutlinedButton.icon(
                onPressed: () => setState(() => _boxes.add(_box())),
                icon: const Icon(Icons.add),
                label: Text(
                  _boxes.isEmpty ? 'Adicionar caixas fechadas' : 'Adicionar outro tamanho',
                ),
              ),
            const SizedBox(height: 20),
            FilledButton(onPressed: _submit, child: const Text('Usar esta quantidade')),
            const SizedBox(height: 10),
            OutlinedButton(onPressed: () => Navigator.pop(context), child: const Text('Voltar')),
          ],
        ),
      ),
    ),
  );
}
