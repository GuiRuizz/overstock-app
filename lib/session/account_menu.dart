import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import 'session.dart';

final themeModeProvider = NotifierProvider<ThemeChoice, ThemeMode>(ThemeChoice.new);

/// Light, dark, or the same as the phone. It belongs to the phone, so it stays after signing out.
class ThemeChoice extends Notifier<ThemeMode> {
  static const _key = 'theme';

  @override
  ThemeMode build() {
    unawaited(_load());
    return ThemeMode.system;
  }

  Future<void> _load() async {
    try {
      final saved = ThemeMode.values.asNameMap()[await ref.read(storageProvider).read(key: _key)];
      if (saved != null && ref.mounted) state = saved;
    } catch (error) {
      debugPrint('Theme not read: $error');
    }
  }

  Future<void> choose(ThemeMode mode) async {
    state = mode;
    try {
      await ref.read(storageProvider).write(key: _key, value: mode.name);
    } catch (error) {
      debugPrint('Theme not saved: $error');
    }
  }
}

/// Who is signed in, the appearance, and the way out.
class AccountMenu extends ConsumerStatefulWidget {
  const AccountMenu({super.key});

  @override
  ConsumerState<AccountMenu> createState() => _AccountMenuState();
}

class _AccountMenuState extends ConsumerState<AccountMenu> {
  static const _width = 316.0;

  final _menu = MenuController();
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(userProvider);
    final colors = context.colors;
    final text = Theme.of(context).textTheme;
    final muted = text.bodySmall?.copyWith(color: colors.mutedForeground);
    return PopScope(
      // The back button closes the menu before it leaves the app.
      canPop: !_open,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _menu.close();
      },
      child: MenuAnchor(
        controller: _menu,
        onOpen: () => setState(() => _open = true),
        onClose: () {
          if (mounted) setState(() => _open = false);
        },
        // The right side of the menu is under the right side of the button.
        alignmentOffset: const Offset(-_width, 4),
        style: MenuStyle(
          alignment: AlignmentDirectional.bottomEnd,
          backgroundColor: WidgetStatePropertyAll(colors.background),
          surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
          elevation: const WidgetStatePropertyAll(10),
          padding: const WidgetStatePropertyAll(EdgeInsets.zero),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
              side: BorderSide(color: colors.border),
            ),
          ),
        ),
        menuChildren: [
          SizedBox(
            width: _width,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    spacing: 12,
                    children: [
                      _Avatar(user.displayName, size: 48),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(user.displayName, style: text.titleMedium),
                            Text(user.warehouse.name, style: muted),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Divider(height: 1, color: colors.border),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 10,
                    children: [
                      Text('Aparência', style: muted),
                      const _Appearance(),
                    ],
                  ),
                ),
                Divider(height: 1, color: colors.border),
                MenuItemButton(
                  style: MenuItemButton.styleFrom(
                    minimumSize: const Size.fromHeight(56),
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    foregroundColor: colors.destructive,
                    iconColor: colors.destructive,
                    textStyle: text.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
                  ),
                  leadingIcon: const Icon(Icons.logout),
                  onPressed: () => ref.read(sessionProvider.notifier).signOut(),
                  child: const Text('Sair'),
                ),
              ],
            ),
          ),
        ],
        child: IconButton(
          tooltip: 'Sua conta',
          onPressed: () => _open ? _menu.close() : _menu.open(),
          icon: _Avatar(user.displayName, size: 36),
        ),
      ),
    );
  }
}

class _Appearance extends ConsumerWidget {
  const _Appearance();

  static const _choices = [
    (ThemeMode.system, Icons.brightness_auto_outlined, 'Automático'),
    (ThemeMode.light, Icons.light_mode_outlined, 'Claro'),
    (ThemeMode.dark, Icons.dark_mode_outlined, 'Escuro'),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;
    final chosen = ref.watch(themeModeProvider);
    return Material(
      color: colors.muted,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: Row(
          children: [
            for (final (mode, icon, label) in _choices)
              Expanded(
                child: Semantics(
                  button: true,
                  selected: mode == chosen,
                  inMutuallyExclusiveGroup: true,
                  child: Material(
                    color: mode == chosen ? colors.primarySoft : Colors.transparent,
                    borderRadius: BorderRadius.circular(11),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(11),
                      onTap: () => ref.read(themeModeProvider.notifier).choose(mode),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
                        child: Column(
                          spacing: 4,
                          children: [
                            Icon(
                              icon,
                              size: 22,
                              color: mode == chosen ? colors.cobalt : colors.mutedForeground,
                            ),
                            FittedBox(
                              child: Text(
                                label,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: mode == chosen ? colors.cobalt : colors.mutedForeground,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Avatar extends StatelessWidget {
  const _Avatar(this.name, {required this.size});

  final String name;
  final double size;

  @override
  Widget build(BuildContext context) {
    final words = name.trim().split(RegExp(r'\s+'));
    final initials = [
      words.first,
      if (words.length > 1) words.last,
    ].map((word) => word.characters.take(1).toString().toUpperCase());
    return ExcludeSemantics(
      child: CircleAvatar(
        radius: size / 2,
        backgroundColor: context.colors.primarySoft,
        child: Text(
          initials.join(),
          textScaler: TextScaler.noScaling,
          style: TextStyle(
            fontSize: size * 0.38,
            fontWeight: FontWeight.w700,
            color: context.colors.cobalt,
          ),
        ),
      ),
    );
  }
}
