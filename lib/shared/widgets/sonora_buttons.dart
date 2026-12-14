import 'package:material_ui/material_ui.dart';
import '../../app/theme/app_spacing.dart';

/// Warm rose/accent pill button matching LastWave's primary CTAs.
class SonoraPillButton extends StatelessWidget {
  const SonoraPillButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.isSecondary = false,
    this.padding = const EdgeInsets.symmetric(horizontal: 20, vertical: 11),
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool isSecondary;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    final onPrimary = theme.colorScheme.onPrimary;

    final bgColor = isSecondary ? primary.withValues(alpha: 0.16) : primary;
    final fgColor = isSecondary ? primary : onPrimary;

    return Material(
      color: bgColor,
      borderRadius: AppSpacing.roundedFull,
      child: InkWell(
        onTap: onPressed,
        borderRadius: AppSpacing.roundedFull,
        child: Padding(
          padding: padding,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 18, color: fgColor),
                const SizedBox(width: 6),
              ],
              Text(
                label,
                style: theme.textTheme.labelLarge?.copyWith(
                  color: fgColor,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Scale-animated favorite/like toggle respecting reduced-motion settings.
class SonoraAnimatedLikeButton extends StatefulWidget {
  const SonoraAnimatedLikeButton({
    super.key,
    required this.isLiked,
    required this.onPressed,
    this.size = 24,
    this.tooltip,
  });

  final bool isLiked;
  final VoidCallback onPressed;
  final double size;
  final String? tooltip;

  @override
  State<SonoraAnimatedLikeButton> createState() =>
      _SonoraAnimatedLikeButtonState();
}

class _SonoraAnimatedLikeButtonState extends State<SonoraAnimatedLikeButton> {
  double _scale = 1.0;

  @override
  void didUpdateWidget(covariant SonoraAnimatedLikeButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isLiked != oldWidget.isLiked && widget.isLiked) {
      final disableAnimations =
          MediaQuery.maybeOf(context)?.disableAnimations ?? false;
      if (!disableAnimations) {
        setState(() => _scale = 1.24);
        Future<void>.delayed(const Duration(milliseconds: 140), () {
          if (mounted) setState(() => _scale = 1.0);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = widget.isLiked
        ? theme.colorScheme.primary
        : theme.colorScheme.onSurface.withValues(alpha: 0.72);

    return IconButton(
      tooltip:
          widget.tooltip ??
          (widget.isLiked ? 'Remove from Liked Songs' : 'Like song'),
      onPressed: widget.onPressed,
      icon: AnimatedScale(
        scale: _scale,
        duration: const Duration(milliseconds: 140),
        curve: Curves.easeOutBack,
        child: Icon(
          widget.isLiked
              ? Icons.favorite_rounded
              : Icons.favorite_border_rounded,
          size: widget.size,
          color: color,
        ),
      ),
    );
  }
}
