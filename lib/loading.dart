import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'api/problem.dart';
import 'theme.dart';
import 'widgets.dart';

/// The outline of what is about to appear, with a light that passes over it.
class SkeletonCards extends StatefulWidget {
  const SkeletonCards({super.key, this.count = 5});

  final int count;

  @override
  State<SkeletonCards> createState() => _SkeletonCardsState();
}

class _SkeletonCardsState extends State<SkeletonCards> with SingleTickerProviderStateMixin {
  late final _light = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // The phone may be set to show less motion.
    if (MediaQuery.disableAnimationsOf(context)) {
      _light.stop();
    } else if (!_light.isAnimating) {
      unawaited(_light.repeat());
    }
  }

  @override
  void dispose() {
    _light.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Semantics(
      label: 'Carregando',
      liveRegion: true,
      child: AnimatedBuilder(
        animation: _light,
        builder: (_, child) => ShaderMask(
          blendMode: BlendMode.srcIn,
          shaderCallback: (bounds) => LinearGradient(
            begin: Alignment(_light.value * 4 - 3, -0.3),
            end: Alignment(_light.value * 4 - 1, 0.3),
            colors: [colors.border, colors.primarySoft, colors.border],
          ).createShader(bounds),
          child: child,
        ),
        child: Column(children: [for (var i = 0; i < widget.count; i++) const _SkeletonCard()]),
      ),
    );
  }
}

class _SkeletonCard extends StatelessWidget {
  const _SkeletonCard();

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    margin: const EdgeInsets.only(bottom: 12),
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(border: Border.all(), borderRadius: BorderRadius.circular(12)),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 10,
      children: [
        for (final (width, height) in const [(0.45, 18.0), (0.8, 14.0), (0.3, 26.0)])
          FractionallySizedBox(
            widthFactor: width,
            alignment: Alignment.centerLeft,
            child: Container(
              height: height,
              decoration: BoxDecoration(
                color: Colors.black,
                borderRadius: BorderRadius.circular(height / 2),
              ),
            ),
          ),
      ],
    ),
  );
}

/// A whole page that is still loading.
class SkeletonPage extends StatelessWidget {
  const SkeletonPage({super.key});

  @override
  Widget build(BuildContext context) => const SingleChildScrollView(
    physics: NeverScrollableScrollPhysics(),
    padding: EdgeInsets.all(16),
    child: SkeletonCards(),
  );
}

/// The end of what was loaded. A list only builds it when the person gets close, and then it loads
/// the next page. Give it the page as its key, so that each one loads once.
class LoadMore extends StatefulWidget {
  const LoadMore({required LocalKey super.key, required this.load});

  final Future<void> Function() load;

  @override
  State<LoadMore> createState() => _LoadMoreState();
}

class _LoadMoreState extends State<LoadMore> {
  Object? _error;

  @override
  void initState() {
    super.initState();
    // Not while the list is being built.
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    if (!mounted) return;
    if (_error != null) setState(() => _error = null);
    try {
      await widget.load();
    } catch (error) {
      if (mounted) setState(() => _error = error);
    }
  }

  @override
  Widget build(BuildContext context) => _error == null
      ? const SkeletonCards(count: 1)
      : LoadError(message: errorMessage(_error!), onRetry: _load);
}
