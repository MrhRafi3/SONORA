import 'dart:ui';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../app/app_shell.dart';
import '../../app/shell_overlay_controller.dart';
import '../../features/settings/presentation/settings_providers.dart';

/// Width reserved on the right side of the screen for the floating vertical
/// capsule when an overlay is active inside a compact [AppShell].
const double kSmartCapsuleReservedWidth = 78.0;

/// Returns `true` when [context] is hosted inside a compact (<720px) [AppShell]
/// where the mini-player and bottom navbar morph into the right-side capsule.
bool isInsideCompactAppShell(BuildContext context) {
  return context.findAncestorWidgetOfExactType<AppShell>() != null &&
      MediaQuery.sizeOf(context).width < 720;
}

/// Full-screen blurred scrim placed *behind* floating information cards so the
/// entire underlying application content blurs while the foreground card stays crisp.
class _BlurredOverlayBackdrop extends StatelessWidget {
  const _BlurredOverlayBackdrop({
    super.key,
    required this.onDismiss,
    required this.blurFactor,
  });

  final VoidCallback? onDismiss;
  final double blurFactor;

  @override
  Widget build(BuildContext context) {
    final clamped = blurFactor.clamp(0.0, 1.0);
    final sigma = 16.0 * clamped;
    return GestureDetector(
      onTap: onDismiss,
      behavior: HitTestBehavior.opaque,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
        child: ColoredBox(
          color: Colors.black.withValues(alpha: 0.52 * clamped),
        ),
      ),
    );
  }
}

/// Translucent dark-glass container for the foreground floating card.
///
/// Intentionally does NOT apply [BackdropFilter] to itself so the card content
/// stays razor-sharp against the full-screen [_BlurredOverlayBackdrop] behind it.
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
            color: Colors.black.withValues(alpha: 0.32),
            blurRadius: 24,
            spreadRadius: -4,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: borderRadius,
        child: Container(
          decoration: BoxDecoration(
            color: surface.withValues(alpha: 0.90),
            borderRadius: borderRadius,
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Colors.white.withValues(alpha: 0.08),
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
    );
  }
}

/// Presents a dialog with full underlying background blur and, inside compact
/// [AppShell], activates the right-side vertical capsule while keeping the
/// foreground card sharp on the left.
Future<T?> showSonoraOverlayDialog<T>({
  required BuildContext context,
  required WidgetRef ref,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
}) async {
  final useCapsule = isInsideCompactAppShell(context);
  final overlayNotifier = ref.read(shellOverlayProvider.notifier);
  final token = useCapsule ? overlayNotifier.acquire() : null;
  final disableAnimations =
      (MediaQuery.maybeOf(context)?.disableAnimations ?? false) ||
      ref.read(settingsProvider).reducedMotion;

  try {
    return await showGeneralDialog<T>(
      context: context,
      useRootNavigator: !useCapsule,
      barrierDismissible: false,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      barrierColor: Colors.transparent,
      transitionDuration: disableAnimations
          ? Duration.zero
          : const Duration(milliseconds: 240),
      pageBuilder: (dialogContext, _, _) => const SizedBox.shrink(),
      transitionBuilder: (dialogContext, anim, _, _) {
        final curved = CurvedAnimation(
          parent: anim,
          curve: Curves.easeOutCubic,
          reverseCurve: Curves.easeInCubic,
        );
        final card = Theme(
          data: Theme.of(dialogContext).copyWith(
            dialogTheme: const DialogThemeData(
              backgroundColor: Colors.transparent,
              surfaceTintColor: Colors.transparent,
              elevation: 0,
            ),
          ),
          child: _FloatingGlassInfoCard(
            key: const Key('floating_glass_info_card'),
            child: builder(dialogContext),
          ),
        );

        return Stack(
          fit: StackFit.expand,
          children: [
            Positioned.fill(
              child: _BlurredOverlayBackdrop(
                key: const Key('overlay_background_blur'),
                blurFactor: curved.value,
                onDismiss: barrierDismissible
                    ? () => Navigator.of(dialogContext).pop()
                    : null,
              ),
            ),
            SafeArea(
              child: Padding(
                padding: EdgeInsets.only(
                  left: 12,
                  right: useCapsule ? kSmartCapsuleReservedWidth : 12,
                  top: 12,
                  bottom: 12,
                ),
                child: Center(
                  child: FadeTransition(
                    opacity: curved,
                    child: ScaleTransition(
                      scale: Tween<double>(
                        begin: 0.94,
                        end: 1.0,
                      ).animate(curved),
                      child: card,
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  } finally {
    if (token != null) {
      overlayNotifier.release(token);
    }
  }
}

/// Presents a modal bottom sheet with full underlying background blur and,
/// inside compact [AppShell], activates the right-side vertical capsule while
/// keeping the foreground card sharp on the left.
Future<T?> showSonoraOverlaySheet<T>({
  required BuildContext context,
  required WidgetRef ref,
  required WidgetBuilder builder,
  Color? backgroundColor,
  ShapeBorder? shape,
  bool isScrollControlled = false,
  bool barrierDismissible = true,
}) async {
  final useCapsule = isInsideCompactAppShell(context);
  final overlayNotifier = ref.read(shellOverlayProvider.notifier);
  final token = useCapsule ? overlayNotifier.acquire() : null;
  final disableAnimations =
      (MediaQuery.maybeOf(context)?.disableAnimations ?? false) ||
      ref.read(settingsProvider).reducedMotion;

  try {
    return await showGeneralDialog<T>(
      context: context,
      useRootNavigator: !useCapsule,
      barrierDismissible: false,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      barrierColor: Colors.transparent,
      transitionDuration: disableAnimations
          ? Duration.zero
          : const Duration(milliseconds: 260),
      pageBuilder: (sheetContext, _, _) => const SizedBox.shrink(),
      transitionBuilder: (sheetContext, anim, _, _) {
        final curved = CurvedAnimation(
          parent: anim,
          curve: Curves.easeOutCubic,
          reverseCurve: Curves.easeInCubic,
        );
        final maxSheetHeight =
            MediaQuery.sizeOf(sheetContext).height *
            (isScrollControlled ? 0.86 : 0.62);

        return Stack(
          fit: StackFit.expand,
          children: [
            Positioned.fill(
              child: _BlurredOverlayBackdrop(
                key: const Key('overlay_background_blur'),
                blurFactor: curved.value,
                onDismiss: barrierDismissible
                    ? () => Navigator.of(sheetContext).pop()
                    : null,
              ),
            ),
            Align(
              alignment: Alignment.bottomCenter,
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    10,
                    12,
                    useCapsule ? kSmartCapsuleReservedWidth : 10,
                    12,
                  ),
                  child: FadeTransition(
                    opacity: curved,
                    child: SlideTransition(
                      position: Tween<Offset>(
                        begin: const Offset(0, 0.14),
                        end: Offset.zero,
                      ).animate(curved),
                      child: ConstrainedBox(
                        constraints: BoxConstraints(maxHeight: maxSheetHeight),
                        child: _FloatingGlassInfoCard(
                          key: const Key('floating_glass_info_card'),
                          child: builder(sheetContext),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  } finally {
    if (token != null) {
      overlayNotifier.release(token);
    }
  }
}
