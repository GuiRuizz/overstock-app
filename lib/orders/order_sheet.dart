import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../api/generated/overstock_api.dart' as api;
import '../api/problem.dart';
import '../format.dart';
import '../widgets.dart';
import 'orders.dart';

typedef UnitsField = ({String label, int initial, int most});
typedef PlaceField = ({String label, String hint, String initial, bool required});

/// Asks for units, a location, both or only a confirmation. Stays open until the server accepts it.
/// Gives true when it did.
Future<bool> showOrderSheet(
  BuildContext context, {
  required String title,
  required String description,
  required String submitLabel,
  required Future<void> Function(int units, api.LocationRef? place) send,
  UnitsField? units,
  PlaceField? place,
  String? Function(api.LocationRef place)? refusePlace,
  List<String> notes = const [],
}) async =>
    await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      // A drag would close it even while it is sending.
      enableDrag: false,
      builder: (_) => _OrderSheet(
        title: title,
        description: description,
        submitLabel: submitLabel,
        send: send,
        units: units,
        place: place,
        refusePlace: refusePlace,
        notes: notes,
      ),
    ) ??
    false;

class _OrderSheet extends ConsumerStatefulWidget {
  const _OrderSheet({
    required this.title,
    required this.description,
    required this.submitLabel,
    required this.send,
    required this.units,
    required this.place,
    required this.refusePlace,
    required this.notes,
  });

  final String title;
  final String description;
  final String submitLabel;
  final Future<void> Function(int units, api.LocationRef? place) send;
  final UnitsField? units;
  final PlaceField? place;
  final String? Function(api.LocationRef place)? refusePlace;
  final List<String> notes;

  @override
  ConsumerState<_OrderSheet> createState() => _OrderSheetState();
}

class _OrderSheetState extends ConsumerState<_OrderSheet> {
  final _form = GlobalKey<FormState>();
  late final _units = TextEditingController(text: '${widget.units?.initial ?? ''}');
  late final _place = TextEditingController(text: widget.place?.initial);
  final _placeFocus = FocusNode();
  bool _sending = false;
  String? _error;

  @override
  void dispose() {
    _units.dispose();
    _place.dispose();
    _placeFocus.dispose();
    super.dispose();
  }

  List<api.LocationRef>? get _places =>
      ref.read(layoutProvider).value?.columns.expand((column) => column.levels).toList();

  api.LocationRef? _find(String text) {
    final code = text.trim().toUpperCase();
    return _places?.where((place) => place.code == code).firstOrNull;
  }

  String? _checkUnits(String? text) {
    final units = int.tryParse(text!.trim()) ?? 0;
    if (units < 1) return 'Informe um número inteiro a partir de 1.';
    final most = widget.units!.most;
    return units > most ? 'Informe no máximo ${formatNumber(most)}.' : null;
  }

  String? _checkPlace(String? text) {
    if (text!.trim().isEmpty) return widget.place!.required ? 'Informe a localização.' : null;
    if (_places == null) {
      ref.invalidate(layoutProvider);
      return 'A lista de localizações ainda não carregou. Tente novamente.';
    }
    final place = _find(text);
    if (place == null) return 'Não existe localização com este código.';
    return widget.refusePlace?.call(place);
  }

  Future<void> _submit() async {
    if (_sending || !_form.currentState!.validate()) return;
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      await widget.send(int.tryParse(_units.text.trim()) ?? 0, _find(_place.text));
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _sending = false;
        _error = errorMessage(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    // Loads the layout for the location field, if it is not loaded yet.
    ref.watch(layoutProvider);
    final (:units, :place) = (units: widget.units, place: widget.place);
    return PopScope(
      canPop: !_sending,
      // Above the bar of the system, or above the keyboard when it is open.
      child: SafeArea(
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
                  child: Text(widget.title, style: Theme.of(context).textTheme.titleLarge),
                ),
                const SizedBox(height: 6),
                Text(widget.description),
                for (final note in widget.notes)
                  Padding(padding: const EdgeInsets.only(top: 8), child: Text(note)),
                if (units != null) ...[
                  const SizedBox(height: 20),
                  TextFormField(
                    controller: _units,
                    decoration: InputDecoration(labelText: units.label),
                    keyboardType: TextInputType.number,
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(9),
                    ],
                    validator: _checkUnits,
                  ),
                ],
                if (place != null) ...[
                  const SizedBox(height: 20),
                  Autocomplete<api.LocationRef>(
                    textEditingController: _place,
                    focusNode: _placeFocus,
                    displayStringForOption: (place) => place.code,
                    optionsViewOpenDirection: OptionsViewOpenDirection.mostSpace,
                    optionsBuilder: (value) {
                      final typed = value.text.trim().toUpperCase();
                      if (typed.isEmpty) return const [];
                      return (_places ?? const <api.LocationRef>[])
                          .where((place) => place.code.startsWith(typed) && place.code != typed)
                          .take(20);
                    },
                    fieldViewBuilder: (_, controller, focus, _) => TextFormField(
                      controller: controller,
                      focusNode: focus,
                      decoration: InputDecoration(labelText: place.label, helperText: place.hint),
                      textCapitalization: TextCapitalization.characters,
                      autocorrect: false,
                      validator: _checkPlace,
                    ),
                  ),
                ],
                if (_error != null) ...[const SizedBox(height: 16), ErrorText(_error!)],
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: _submit,
                  child: Text(_sending ? 'Salvando…' : widget.submitLabel),
                ),
                const SizedBox(height: 10),
                OutlinedButton(
                  onPressed: () => Navigator.maybePop(context),
                  child: const Text('Voltar'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
