import 'package:material_ui/material_ui.dart';

import '../api/generated/overstock_api.dart' as api;
import '../widgets.dart';

class OrderStatusBadges extends StatelessWidget {
  const OrderStatusBadges(this.order, {super.key});

  final api.OrderSummary order;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 6,
    children: [
      switch (order.status) {
        api.OrderStatus.picking => const StatusBadge(
          tone: Tone.info,
          icon: Icons.shopping_basket_outlined,
          label: 'Em separação',
        ),
        api.OrderStatus.picked => const StatusBadge(
          tone: Tone.success,
          icon: Icons.check_circle_outline,
          label: 'Separado',
        ),
        api.OrderStatus.cancelled => const StatusBadge(icon: Icons.block, label: 'Cancelado'),
        api.OrderStatus.open => const StatusBadge(
          icon: Icons.inventory_2_outlined,
          label: 'Para separar',
        ),
        // A status that is newer than this app.
        _ => const StatusBadge(icon: Icons.help_outline, label: 'Outra situação'),
      },
      if (order.returnsPending)
        const StatusBadge(tone: Tone.notice, icon: Icons.undo, label: 'Unidades a devolver'),
    ],
  );
}
