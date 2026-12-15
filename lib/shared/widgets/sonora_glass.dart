import 'dart:ui';
import 'package:material_ui/material_ui.dart';

/// Liquid-glass translucent surface for floating chrome (mini-player, floating navbar).
///
/// Renders soft frosted glass with subtle specular inner highlight and diffused shadow,
/// adapting cleanly to both Light and Dark themes without harsh rectangular borders.
class SonoraGlassContainer extends StatelessWidget {
  const SonoraGlassContainer({
    super.key,
    required this.child,
    this.borderRadius = const BorderRadius.all(Radius.circular(32)),
    this.padding,
    this.enableBlur = true,
    this.blurSigma = 22.0,
    this.tintColor,
    this.borderColor,
    this.boxShadow,
  });

  final Widget child;
  final BorderRadius borderRadius;
  final EdgeInsetsGeometry? padding;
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
            ? theme.colorScheme.surface.withValues(alpha: 0.72)
            : const Color(0xE0F8FAFC));
    final effectiveBorder =
        borderColor ??
        (isDark
            ? Colors.white.withValues(alpha: 0.10)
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
                  Colors.white.withValues(alpha: 0.09),
                  Colors.white.withValues(alpha: 0.02),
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

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        boxShadow:
            boxShadow ??
            [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.36 : 0.12),
                blurRadius: 26,
                spreadRadius: -2,
                offset: const Offset(0, 10),
              ),
            ],
      ),
      child: wrapped,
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
