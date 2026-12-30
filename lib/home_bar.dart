import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'api/generated/overstock_api.dart' as api;
import 'session/account_menu.dart';
import 'session/session.dart';
import 'theme.dart';
import 'widgets.dart';

/// The parts of the app, in the order of the bar.
enum HomeTab {
  orders('/pedidos', 'Pedidos', Icons.inventory_2_outlined, api.Feature.featureOrders),
  counts('/contagens', 'Contagens', Icons.fact_check_outlined, api.Feature.featureCounts);

  const HomeTab(this.path, this.label, this.icon, this.feature);

  final String path;
  final String label;
  final IconData icon;
  final api.Feature feature;

  static List<HomeTab> of(api.CurrentUser user) => [
    for (final tab in values)
      if (user.features.contains(tab.feature)) tab,
  ];
}

/// The way between the parts. With only one there is nowhere to go, so it takes no space.
class HomeBar extends ConsumerWidget {
  const HomeBar(this.current, {super.key});

  final HomeTab current;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tabs = HomeTab.of(ref.watch(userProvider));
    if (tabs.length < 2 || !tabs.contains(current)) return const SizedBox.shrink();
    return DecoratedBox(
      // The bar paints its own background over what is behind it.
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: context.colors.border)),
      ),
      child: NavigationBar(
        height: 68,
        backgroundColor: context.colors.background,
        surfaceTintColor: Colors.transparent,
        indicatorColor: context.colors.primarySoft,
        selectedIndex: tabs.indexOf(current),
        onDestinationSelected: (index) => context.go(tabs[index].path),
        destinations: [
          for (final tab in tabs) NavigationDestination(icon: Icon(tab.icon), label: tab.label),
        ],
      ),
    );
  }
}

AppBar homeAppBar() => AppBar(
  title: const Logo(height: 30, semanticLabel: 'Overstock'),
  actions: const [AccountMenu(), SizedBox(width: 8)],
);

/// The superadmin turned everything off in the app for this company.
class NothingOnPage extends StatelessWidget {
  const NothingOnPage({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: homeAppBar(),
    body: const SafeArea(
      child: Padding(
        padding: EdgeInsets.all(16),
        child: Notice(
          child: Text(
            'Nenhum recurso está ligado no aplicativo para a sua empresa. '
            'Use a web, ou fale com o administrador.',
          ),
        ),
      ),
    ),
  );
}
