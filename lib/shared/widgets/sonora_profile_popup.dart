import 'dart:ui';
import 'package:material_ui/material_ui.dart';
import '../../app/theme/app_spacing.dart';
import '../../features/collection/domain/collection_models.dart';
import 'sonora_profile_avatar.dart';

/// Displays an Instagram-style animated profile popup over a blurred, dimmed
/// backdrop showing only the large circular avatar and the user's display name.
///
/// Tapping anywhere outside the profile content or pressing the Android back
/// button/gesture dismisses the popup without navigating away.
Future<void> showSonoraProfilePopup(BuildContext context, UserProfile profile) {
  return showGeneralDialog<void>(
    context: context,
    useRootNavigator: true,
    barrierDismissible: true,
    barrierLabel: 'Dismiss profile preview',
    barrierColor: Colors.transparent,
    transitionDuration: const Duration(milliseconds: 240),
    pageBuilder: (dialogContext, _, _) {
      return _SonoraProfilePopupPage(profile: profile);
    },
    transitionBuilder: (dialogContext, animation, secondaryAnimation, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );
      return _SonoraProfilePopupTransition(animation: curved, profile: profile);
    },
  );
}

class _SonoraProfilePopupPage extends StatelessWidget {
  const _SonoraProfilePopupPage({required this.profile});

  final UserProfile profile;

  @override
  Widget build(BuildContext context) {
    return const SizedBox.shrink();
  }
}

class _SonoraProfilePopupTransition extends StatelessWidget {
  const _SonoraProfilePopupTransition({
    required this.animation,
    required this.profile,
  });

  final Animation<double> animation;
  final UserProfile profile;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;

    return AnimatedBuilder(
      animation: animation,
      builder: (context, child) {
        final t = animation.value;
        final scrim = ColoredBox(
          color: Colors.black.withValues(alpha: 0.54 * t),
        );
        return Stack(
          fit: StackFit.expand,
          children: [
            GestureDetector(
              key: const Key('sonora_profile_popup_backdrop'),
              behavior: HitTestBehavior.opaque,
              onTap: () => Navigator.of(context, rootNavigator: true).pop(),
              child: t > 0.02
                  ? BackdropFilter(
                      filter: ImageFilter.blur(sigmaX: 10.0, sigmaY: 10.0),
                      child: scrim,
                    )
                  : scrim,
            ),
            child!,
          ],
        );
      },
      child: RepaintBoundary(
        child: SafeArea(
          child: Align(
            alignment: const Alignment(0, -0.18),
            child: FadeTransition(
              opacity: animation,
              child: SlideTransition(
                position: Tween<Offset>(
                  begin: const Offset(0, -0.06),
                  end: Offset.zero,
                ).animate(animation),
                child: ScaleTransition(
                  scale: Tween<double>(
                    begin: 0.72,
                    end: 1.0,
                  ).animate(animation),
                  child: GestureDetector(
                    // Swallow taps on the foreground presentation itself so only
                    // tapping outside dismisses the overlay.
                    onTap: () {},
                    child: Material(
                      key: const Key('sonora_profile_popup'),
                      type: MaterialType.transparency,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.xl,
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(4),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: primary.withValues(alpha: 0.8),
                                  width: 2.2,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.45),
                                    blurRadius: 28,
                                    spreadRadius: 2,
                                    offset: const Offset(0, 12),
                                  ),
                                ],
                              ),
                              child: SonoraProfileAvatar(
                                size: 168,
                                displayName: profile.displayName,
                                avatarColorValue: profile.avatarColorValue,
                                avatarPath: profile.avatarPath,
                                zoom: profile.avatarZoom,
                                offsetX: profile.avatarOffsetX,
                                offsetY: profile.avatarOffsetY,
                              ),
                            ),
                            const SizedBox(height: AppSpacing.md),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 18,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                color: theme.colorScheme.surface.withValues(
                                  alpha: 0.72,
                                ),
                                borderRadius: AppSpacing.roundedFull,
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.14),
                                ),
                              ),
                              child: Text(
                                profile.displayName,
                                textAlign: TextAlign.center,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleLarge?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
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
            ),
          ),
        ),
      ),
    );
  }
}
