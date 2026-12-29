import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// A white box with a border, as in the web.
class Panel extends StatelessWidget {
  const Panel({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: AppColors.background,
      border: Border.all(color: AppColors.border),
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
    decoration: BoxDecoration(color: AppColors.notice, borderRadius: BorderRadius.circular(10)),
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
        const Icon(Icons.error_outline, color: AppColors.destructive, size: 22),
        Expanded(
          child: Text(message, style: const TextStyle(color: AppColors.destructive)),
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

/// An icon and a text, so the meaning never depends on the color.
class StatusBadge extends StatelessWidget {
  const StatusBadge({
    super.key,
    required this.icon,
    required this.label,
    this.background = AppColors.muted,
    this.color = AppColors.mutedForeground,
  });

  const StatusBadge.success({super.key, required this.icon, required this.label})
    : background = AppColors.successSoft,
      color = AppColors.success;

  const StatusBadge.info({super.key, required this.icon, required this.label})
    : background = AppColors.primarySoft,
      color = AppColors.cobalt;

  const StatusBadge.notice({super.key, required this.icon, required this.label})
    : background = AppColors.notice,
      color = AppColors.foreground;

  final IconData icon;
  final String label;
  final Color background;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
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
