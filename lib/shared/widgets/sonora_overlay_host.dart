import 'dart:ui';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../app/app_shell.dart';
import '../../app/shell_overlay_controller.dart';
import '../../app/theme/app_theme.dart';

/// Width reserved on the right side of the screen for the floating vertical
/// capsule when an overlay is active inside a compact [AppShell].
const double kSmartCapsuleReservedWidth = 78.0;

/// Returns `true` when [context] is hosted inside a compact (<720px) [AppShell]
/// where the mini-player and bottom navbar morph into the right-side capsule.
bool isInsideCompactAppShell(BuildContext context) {
  return context.findAncestorWidgetOfExactType<AppShell>() != null &&
      MediaQuery.sizeOf(context).width < 720;
}

/// Transparent blurred frosted-glass surface for the left-side floating
/// information card when the right-side capsule is active.
class _FloatingGlassInfoCard extends StatelessWidget {
  const _FloatingGlassInfoCard({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final borderRadius = BorderRadius.circular(24);
    final surface = theme.colorScheme.surface;

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.24),
            blurRadius: 20,
            spreadRadius: -4,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: borderRadius,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
          child: Container(
            decoration: BoxDecoration(
              color: surface.withValues(alpha: 0.62),
              borderRadius: borderRadius,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Colors.white.withValues(alpha: 0.09),
                  Colors.white.withValues(alpha: 0.02),
                ],
              ),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.14),
                width: 1,
              ),
            ),
            child: Material(type: MaterialType.transparency, child: child),
          ),
        ),
      ),
    );
  }
}

/// Presents a dialog that activates the right-side vertical capsule when shown
/// inside a compact [AppShell], keeping the left side clear with a transparent
/// blurred glass card and avoiding overlap.
Future<T?> showSonoraOverlayDialog<T>({
  required BuildContext context,
  required WidgetRef ref,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
}) async {
  final useCapsule = isInsideCompactAppShell(context);
  final overlayNotifier = ref.read(shellOverlayProvider.notifier);
  final token = useCapsule ? overlayNotifier.acquire() : null;

  try {
    return await showDialog<T>(
      context: context,
      useRootNavigator: !useCapsule,
      barrierDismissible: barrierDismissible,
      barrierColor: useCapsule
          ? Colors.black.withValues(alpha: 0.34)
          : Colors.black54,
      builder: (dialogContext) {
        final child = builder(dialogContext);
        if (!useCapsule) return child;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.only(
              left: 10,
              right: kSmartCapsuleReservedWidth,
              top: 12,
              bottom: 12,
            ),
            child: Theme(
              data: Theme.of(dialogContext).copyWith(
                dialogTheme: const DialogThemeData(
                  backgroundColor: Colors.transparent,
                  surfaceTintColor: Colors.transparent,
                  elevation: 0,
                ),
              ),
              child: Center(
                child: _FloatingGlassInfoCard(
                  key: const Key('floating_glass_info_card'),
                  child: child,
                ),
              ),
            ),
          ),
        );
      },
    );
  } finally {
    if (token != null) {
      overlayNotifier.release(token);
    }
  }
}

/// Presents a modal bottom sheet that activates the right-side vertical capsule
/// when shown inside a compact [AppShell], framing the sheet as a transparent
/// blurred glass card on the left side.
Future<T?> showSonoraOverlaySheet<T>({
  required BuildContext context,
  required WidgetRef ref,
  required WidgetBuilder builder,
  Color? backgroundColor,
  ShapeBorder? shape,
  bool isScrollControlled = false,
}) async {
  final useCapsule = isInsideCompactAppShell(context);
  final overlayNotifier = ref.read(shellOverlayProvider.notifier);
  final token = useCapsule ? overlayNotifier.acquire() : null;

  try {
    return await showModalBottomSheet<T>(
      context: context,
      useRootNavigator: !useCapsule,
      isScrollControlled: isScrollControlled,
      barrierColor: useCapsule ? Colors.black.withValues(alpha: 0.34) : null,
      backgroundColor: useCapsule
          ? Colors.transparent
          : (backgroundColor ?? context.sonoraTheme.surfaceElevated),
      shape: useCapsule ? null : shape,
      builder: (sheetContext) {
        if (!useCapsule) return builder(sheetContext);
        return SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              10,
              0,
              kSmartCapsuleReservedWidth,
              12,
            ),
            child: _FloatingGlassInfoCard(
              key: const Key('floating_glass_info_card'),
              child: builder(sheetContext),
            ),
          ),
        );
      },
    );
  } finally {
    if (token != null) {
      overlayNotifier.release(token);
    }
  }
}
