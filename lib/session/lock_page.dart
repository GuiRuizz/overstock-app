import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import '../widgets.dart';
import 'phone_lock.dart';
import 'session.dart';

/// Covers the app after some time away. What was open stays as it was below.
class LockPage extends ConsumerStatefulWidget {
  const LockPage({super.key, required this.onUnlocked});

  final VoidCallback onUnlocked;

  @override
  ConsumerState<LockPage> createState() => _LockPageState();
}

class _LockPageState extends ConsumerState<LockPage> {
  bool _asking = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _unlock());
  }

  Future<void> _unlock() async {
    if (_asking || !mounted) return;
    setState(() {
      _asking = true;
      _error = null;
    });
    try {
      final open = await ref.read(sessionProvider.notifier).confirmPerson();
      if (open && mounted) widget.onUnlocked();
    } on PlatformException catch (error) {
      if (mounted) setState(() => _error = phoneLockMessage(error));
    } finally {
      if (mounted) setState(() => _asking = false);
    }
  }

  @override
  Widget build(BuildContext context) => EntrancePage(
    children: [
      UnlockPanel(
        name: ref.watch(userProvider).displayName,
        error: _error,
        busy: _asking,
        onUnlock: _unlock,
      ),
      const SizedBox(height: 8),
      TextButton(
        onPressed: () => ref.read(sessionProvider.notifier).signOut(),
        child: const Text('Sair'),
      ),
    ],
  );
}

/// The logo and what is below it, in the middle of the screen.
class EntrancePage extends StatelessWidget {
  const EntrancePage({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.colors.background,
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Align(alignment: Alignment.centerLeft, child: Logo(height: 48)),
                const SizedBox(height: 40),
                ...children,
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class UnlockPanel extends StatelessWidget {
  const UnlockPanel({
    super.key,
    required this.name,
    required this.error,
    required this.busy,
    required this.onUnlock,
  });

  final String name;
  final String? error;
  final bool busy;
  final VoidCallback onUnlock;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Olá, $name', style: text.headlineMedium),
        const SizedBox(height: 4),
        Text(
          'Use a digital ou o PIN do celular para continuar.',
          style: text.bodyMedium?.copyWith(color: context.colors.mutedForeground),
        ),
        const SizedBox(height: 24),
        if (error != null) ...[ErrorText(error!), const SizedBox(height: 20)],
        FilledButton.icon(
          onPressed: onUnlock,
          icon: const Icon(Icons.fingerprint),
          label: Text(busy ? 'Entrando…' : 'Desbloquear'),
        ),
      ],
    );
  }
}
