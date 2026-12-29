import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../api/generated/overstock_api.dart' as api;
import '../format.dart';
import '../theme.dart';
import '../viewer/floor_viewer.dart';
import 'orders.dart';

/// The room with only the levels to go to in color, and how much to take (FR-13).
class OrderFloor extends ConsumerStatefulWidget {
  const OrderFloor({super.key, required this.lines, required this.height});

  final List<api.OrderLine> lines;
  final double height;

  @override
  ConsumerState<OrderFloor> createState() => _OrderFloorState();
}

class _OrderFloorState extends ConsumerState<OrderFloor> {
  String? _chosen;
  String? _shownRoom;

  void _draw(api.Layout layout, api.Room room, {required bool dark}) {
    final viewer = ref.read(floorViewerProvider.notifier);
    unawaited(viewer.show({...sceneOf(room, layout.columns, widget.lines), 'dark': dark}));
    // Each room starts with the whole floor in sight.
    if (_shownRoom != room.id) unawaited(viewer.look(fromAbove: false));
    _shownRoom = room.id;
  }

  @override
  Widget build(BuildContext context) {
    final layout = ref.watch(layoutProvider).value;
    final viewer = ref.watch(floorViewerProvider);
    if (layout == null) return const SizedBox.shrink();
    final rooms = layout.rooms;
    final (:units, :first) = unitsByRoom(widget.lines, layout.columns);
    // Once nothing is left to take in a room, the drawing goes to the next one.
    final keep = units.isEmpty || units.containsKey(_chosen);
    final id = keep && _chosen != null ? _chosen : first;
    final room = rooms.firstWhere((room) => room.id == id, orElse: () => rooms.first);
    if (viewer == ViewerState.ready && room.floor != null) {
      final dark = context.isDark;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _draw(layout, room, dark: dark);
      });
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (rooms.length > 1)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
            child: Row(
              spacing: 8,
              children: [
                for (final other in rooms)
                  if (units.containsKey(other.id) || other.id == room.id)
                    ChoiceChip(
                      label: Text(
                        units.containsKey(other.id)
                            ? '${other.name}: ${formatUnits(units[other.id]!)}'
                            : other.name,
                      ),
                      selected: other.id == room.id,
                      onSelected: (_) => setState(() => _chosen = other.id),
                    ),
              ],
            ),
          ),
        if (room.floor == null)
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text(
              'O desenho em 3D aparece depois que um administrador informar o tamanho da sala na Planta, pela web.',
            ),
          )
        else if (viewer == ViewerState.failed)
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text(
              'O desenho em 3D não abriu neste aparelho. A lista diz onde está cada item.',
            ),
          )
        else
          SizedBox(height: widget.height, child: _drawing(viewer)),
      ],
    );
  }

  Widget _drawing(ViewerState state) {
    final viewer = ref.read(floorViewerProvider.notifier);
    final controller = viewer.controller;
    return ColoredBox(
      color: context.colors.primarySoft,
      child: state != ViewerState.ready || controller == null
          ? const Center(child: Text('Abrindo o desenho em 3D…'))
          : Stack(
              fit: StackFit.expand,
              children: [
                Semantics(
                  image: true,
                  label:
                      'Sala em 3D, com os lugares deste pedido em destaque. '
                      'A lista diz os mesmos lugares.',
                  child: ExcludeSemantics(
                    child: WebViewWidget(
                      controller: controller,
                      gestureRecognizers: {
                        Factory<OneSequenceGestureRecognizer>(EagerGestureRecognizer.new),
                      },
                    ),
                  ),
                ),
                Positioned(
                  right: 8,
                  bottom: 8,
                  child: Row(
                    spacing: 8,
                    children: [
                      _LookButton('De cima', () => viewer.look(fromAbove: true)),
                      _LookButton('Em 3D', () => viewer.look(fromAbove: false)),
                    ],
                  ),
                ),
              ],
            ),
    );
  }
}

class _LookButton extends StatelessWidget {
  const _LookButton(this.label, this.onPressed);

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => OutlinedButton(
    style: OutlinedButton.styleFrom(
      minimumSize: const Size(48, 48),
      padding: const EdgeInsets.symmetric(horizontal: 14),
    ),
    onPressed: onPressed,
    child: Text(label),
  );
}

/// Units to take in each room, and the room where the walk starts.
({Map<String, int> units, String? first}) unitsByRoom(
  List<api.OrderLine> lines,
  List<api.Column> columns,
) {
  final rooms = {for (final column in columns) column.id: column.roomId};
  final units = <String, int>{};
  for (final task in lines.expand((line) => line.tasks)) {
    final room = rooms[task.location.columnId];
    if (room != null) units[room] = (units[room] ?? 0) + task.units;
  }
  // The tasks come in walking order, and a map keeps the order in which keys were added.
  return (units: units, first: units.keys.firstOrNull);
}

/// What the page of the 3D view receives. Two items at the same level share its mark.
Map<String, Object?> sceneOf(api.Room room, List<api.Column> columns, List<api.OrderLine> lines) {
  final units = <String, int>{};
  final places = <String, api.LocationRef>{};
  for (final task in lines.expand((line) => line.tasks)) {
    places[task.location.id] = task.location;
    units[task.location.id] = (units[task.location.id] ?? 0) + task.units;
  }
  return {
    'floor': {'widthMm': room.floor!.widthMm, 'depthMm': room.floor!.depthMm},
    'racks': [
      for (final column in columns)
        if (column.roomId == room.id)
          {
            'id': column.id,
            'roomId': column.roomId,
            'code': column.code,
            'xMm': column.xMm,
            'yMm': column.yMm,
            'widthMm': column.widthMm,
            'depthMm': column.depthMm,
            'heightMm': column.heightMm,
            'rotationDeg': column.rotationDeg,
            'levelCount': column.levels.length,
          },
    ],
    'marks': [
      for (final place in places.values)
        {
          'columnId': place.columnId,
          'level': place.level,
          'text': '${place.code}: ${formatUnits(units[place.id]!)}',
        },
    ],
  };
}
