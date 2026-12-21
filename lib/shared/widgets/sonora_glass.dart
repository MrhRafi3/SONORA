import 'dart:ui';
import 'package:material_ui/material_ui.dart';

/// Liquid-glass translucent surface for floating chrome (mini-player, floating navbar)
/// and lightweight zero-blur specular glass cards ([SonoraGlassContainer.card])
/// safe for use inside scrollable lists on mid-range Android GPUs.
class SonoraGlassContainer extends StatelessWidget {
  const SonoraGlassContainer({
    super.key,
    required this.child,
    this.borderRadius = const BorderRadius.all(Radius.circular(32)),
    this.padding,
    this.margin,
    this.enableBlur = true,
    this.blurSigma = 22.0,
    this.tintColor,
    this.borderColor,
    this.boxShadow,
  });

  /// Scroll-safe Liquid Glass card surface without `BackdropFilter`.
  ///
  /// Uses a translucent dark tint, subtle top-edge specular gradient, and crisp
  /// hairline border for consistent depth at 60/120 FPS inside lists and grids.
  const SonoraGlassContainer.card({
    super.key,
    required this.child,
    this.borderRadius = const BorderRadius.all(Radius.circular(20)),
    this.padding,
    this.margin,
    this.tintColor,
    this.borderColor,
    this.boxShadow,
  }) : enableBlur = false,
       blurSigma = 0.0;

  final Widget child;
  final BorderRadius borderRadius;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final bool enableBlur;
  final double blurSigma;
  final Color? tintColor;
  final Color? borderColor;
  final List<BoxShadow>? boxShadow;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final effectiveTint =
        tintColor ??
        (isDark
            ? theme.colorScheme.surface.withValues(
                alpha: enableBlur ? 0.72 : 0.78,
              )
            : const Color(0xE0F8FAFC));
    final effectiveBorder =
        borderColor ??
        (isDark
            ? Colors.white.withValues(alpha: enableBlur ? 0.10 : 0.11)
            : const Color(0xFFD5DCE2));

    final container = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: effectiveTint,
        borderRadius: borderRadius,
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: isDark
              ? [
                  Colors.white.withValues(alpha: enableBlur ? 0.09 : 0.075),
                  Colors.white.withValues(alpha: enableBlur ? 0.02 : 0.015),
                ]
              : [
                  Colors.white.withValues(alpha: 0.75),
                  Colors.white.withValues(alpha: 0.45),
                ],
        ),
        border: Border.all(color: effectiveBorder, width: 0.8),
      ),
      child: child,
    );

    final wrapped = ClipRRect(
      borderRadius: borderRadius,
      child: enableBlur
          ? BackdropFilter(
              filter: ImageFilter.blur(sigmaX: blurSigma, sigmaY: blurSigma),
              child: container,
            )
          : container,
    );

    final decorated = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        boxShadow:
            boxShadow ??
            [
              BoxShadow(
                color: Colors.black.withValues(
                  alpha: isDark ? (enableBlur ? 0.36 : 0.22) : 0.10,
                ),
                blurRadius: enableBlur ? 26 : 16,
                spreadRadius: -2,
                offset: Offset(0, enableBlur ? 10 : 5),
              ),
            ],
      ),
      child: wrapped,
    );

    if (margin != null) {
      return Padding(padding: margin!, child: decorated);
    }
    return decorated;
  }
}

/// Subtle translucent drag handle for SONORA Liquid Glass bottom sheets.
class SonoraGlassSheetHandle extends StatelessWidget {
  const SonoraGlassSheetHandle({super.key});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Center(
      child: Container(
        width: 36,
        height: 4,
        margin: const EdgeInsets.only(top: 10, bottom: 4),
        decoration: BoxDecoration(
          color: (isDark ? Colors.white : Colors.black).withValues(alpha: 0.22),
          borderRadius: BorderRadius.circular(999),
        ),
      ),
    );
  }
}

/// Circular translucent glass icon button matching LastWave's floating header actions.
class SonoraGlassIconButton extends StatelessWidget {
  const SonoraGlassIconButton({
    super.key,
    required this.icon,
    required this.onPressed,
    this.tooltip,
    this.size = 42,
    this.iconSize = 20,
    this.accentBorder = false,
    this.iconColor,
  });

  final IconData icon;
  final VoidCallback? onPressed;
  final String? tooltip;
  final double size;
  final double iconSize;
  final bool accentBorder;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;

    final button = Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onPressed,
        customBorder: const CircleBorder(),
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: isDark
                ? Colors.white.withValues(alpha: 0.09)
                : Colors.black.withValues(alpha: 0.055),
            border: Border.all(
              color: accentBorder
                  ? primary.withValues(alpha: 0.6)
                  : (isDark
                        ? Colors.white.withValues(alpha: 0.12)
                        : Colors.black.withValues(alpha: 0.08)),
              width: accentBorder ? 1.5 : 1,
            ),
          ),
          child: Icon(
            icon,
            size: iconSize,
            color: iconColor ?? theme.colorScheme.onSurface,
          ),
        ),
      ),
    );

    if (tooltip != null) {
      return Tooltip(message: tooltip!, child: button);
    }
    return button;
  }
}
