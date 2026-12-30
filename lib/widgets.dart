import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// The logo. In the dark, the letters become white and the blues lighter, by how blue each pixel is.
class Logo extends StatelessWidget {
  const Logo({super.key, required this.height, this.semanticLabel});

  final double height;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final image = Image.asset(
      'assets/images/logo.png',
      height: height,
      semanticLabel: semanticLabel,
      excludeFromSemantics: semanticLabel == null,
    );
    if (!context.isDark) return image;
    return ColorFiltered(
      colorFilter: const ColorFilter.matrix([
        0, 0, -0.794, 0, 277, //
        0, 0, -0.508, 0, 269, //
        0, 0, 0.045, 0, 244, //
        0, 0, 0, 1, 0, //
      ]),
      child: image,
    );
  }
}

/// A box with a border, as in the web.
class Panel extends StatelessWidget {
  const Panel({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: context.colors.background,
      border: Border.all(color: context.colors.border),
      borderRadius: BorderRadius.circular(12),
    ),
    child: child,
  );
}

/// Something the user should know, without being an error.
class Notice extends StatelessWidget {
  const Notice({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    decoration: BoxDecoration(
      color: context.colors.notice,
      borderRadius: BorderRadius.circular(10),
    ),
    child: child,
  );
}

class ErrorText extends StatelessWidget {
  const ErrorText(this.message, {super.key});

  final String message;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: [
        Icon(Icons.error_outline, color: context.colors.destructive, size: 22),
        Expanded(
          child: Text(message, style: TextStyle(color: context.colors.destructive)),
        ),
      ],
    ),
  );
}

class LoadError extends StatelessWidget {
  const LoadError({super.key, required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: 12,
    children: [
      ErrorText(message),
      OutlinedButton(onPressed: onRetry, child: const Text('Tentar novamente')),
    ],
  );
}

enum Tone { neutral, success, info, notice }

/// An icon and a text, so the meaning never depends on the color.
class StatusBadge extends StatelessWidget {
  const StatusBadge({super.key, required this.icon, required this.label, this.tone = Tone.neutral});

  final IconData icon;
  final String label;
  final Tone tone;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final (background, color) = switch (tone) {
      Tone.neutral => (colors.muted, colors.mutedForeground),
      Tone.success => (colors.successSoft, colors.success),
      Tone.info => (colors.primarySoft, colors.cobalt),
      Tone.notice => (colors.notice, colors.foreground),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: ShapeDecoration(color: background, shape: const StadiumBorder()),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 6,
        children: [
          Icon(icon, size: 18, color: color),
          Flexible(
            child: Text(
              label,
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: color),
            ),
          ),
        ],
      ),
    );
  }
}

/// The main buttons of a page, always in sight at the bottom.
class BottomActions extends StatelessWidget {
  const BottomActions({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: context.colors.background,
      border: Border(top: BorderSide(color: context.colors.border)),
    ),
    child: SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 10,
          children: children,
        ),
      ),
    ),
  );
}
