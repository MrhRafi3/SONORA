import 'dart:ui';
import 'package:material_ui/material_ui.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../shared/widgets/local_image_helper.dart';
import '../../../../shared/widgets/sonora_artwork.dart';
import '../../domain/ui_track.dart';

/// Full-bleed blurred artwork backdrop for [PlayerScreen].
///
/// Reuses the exact [track.artworkPath] / [track.artworkUrl] already displayed
/// by the foreground [SonoraArtwork] so Flutter's [ImageCache] shares the image
/// without duplicate downloads, and falls back gracefully to a theme-aware
/// gradient when artwork is unavailable.
class NowPlayingBackdrop extends StatelessWidget {
  const NowPlayingBackdrop({super.key, required this.track});

  final UiTrack track;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final disableAnimations =
        MediaQuery.maybeOf(context)?.disableAnimations ?? false;

    final artKey = ValueKey(
      '${track.canonicalId}:${track.artworkPath ?? track.artworkUrl ?? ''}',
    );

    return Stack(
      fit: StackFit.expand,
      children: [
        AnimatedSwitcher(
          duration: disableAnimations
              ? Duration.zero
              : const Duration(milliseconds: 420),
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeInCubic,
          child: SizedBox.expand(
            key: artKey,
            child: _BlurredArtworkLayer(track: track),
          ),
        ),
        // Readability overlay tailored for dark and light themes
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              stops: const [0.0, 0.45, 1.0],
              colors: isDark
                  ? [
                      theme.scaffoldBackgroundColor.withValues(alpha: 0.62),
                      theme.scaffoldBackgroundColor.withValues(alpha: 0.54),
                      theme.scaffoldBackgroundColor.withValues(alpha: 0.90),
                    ]
                  : const [
                      Color(0xCCECEFF1),
                      Color(0xB8ECEFF1),
                      Color(0xEAECEFF1),
                    ],
            ),
          ),
        ),
      ],
    );
  }
}

class _BlurredArtworkLayer extends StatelessWidget {
  const _BlurredArtworkLayer({required this.track});

  final UiTrack track;

  Widget _buildGradientFallback(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final baseColor = track.artworkColor;

    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: isDark
              ? [
                  Color.lerp(baseColor, theme.colorScheme.primary, 0.22) ??
                      baseColor,
                  AppColors.darkBackground,
                ]
              : [
                  theme.colorScheme.primary.withValues(alpha: 0.16),
                  theme.scaffoldBackgroundColor,
                ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final path = track.artworkPath?.trim();
    final hasFile = path != null && path.isNotEmpty;
    final remoteUri = SonoraArtwork.parseValidHttpsUrl(track.artworkUrl);

    if (!hasFile && remoteUri == null) {
      return _buildGradientFallback(context);
    }

    Widget buildImage() {
      if (hasFile) {
        final localImage = buildLocalFileImage(
          path,
          fit: BoxFit.cover,
          cacheWidth: 512,
          errorBuilder: (_, _, _) => remoteUri != null
              ? Image.network(
                  remoteUri.toString(),
                  fit: BoxFit.cover,
                  gaplessPlayback: true,
                  cacheWidth: 512,
                  errorBuilder: (_, _, _) => _buildGradientFallback(context),
                )
              : _buildGradientFallback(context),
        );
        if (localImage != null) return localImage;
      }
      if (remoteUri == null) {
        return _buildGradientFallback(context);
      }

      return Image.network(
        remoteUri.toString(),
        fit: BoxFit.cover,
        gaplessPlayback: true,
        cacheWidth: 512,
        errorBuilder: (_, _, _) => _buildGradientFallback(context),
      );
    }

    return ClipRect(
      child: Transform.scale(
        scale: 1.18,
        child: ImageFiltered(
          imageFilter: ImageFilter.blur(
            sigmaX: 38,
            sigmaY: 38,
            tileMode: TileMode.decal,
          ),
          child: buildImage(),
        ),
      ),
    );
  }
}
