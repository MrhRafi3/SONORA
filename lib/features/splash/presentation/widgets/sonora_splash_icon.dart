import 'package:material_ui/material_ui.dart';

/// Displays the SONORA 3D icon with smooth materialization and a diagonal
/// glossy glass sheen sweep matching the reference splash video.
class SonoraSplashIcon extends StatelessWidget {
  const SonoraSplashIcon({
    super.key,
    required this.size,
    required this.revealAnimation,
    required this.sheenAnimation,
  });

  final double size;
  final Animation<double> revealAnimation;
  final Animation<double> sheenAnimation;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(size * 0.24);
    final cachePx = (size * MediaQuery.devicePixelRatioOf(context))
        .round()
        .clamp(128, 512);

    return AnimatedBuilder(
      animation: Listenable.merge([revealAnimation, sheenAnimation]),
      builder: (context, child) {
        final reveal = revealAnimation.value.clamp(0.0, 1.0);
        final scale = 0.82 + 0.18 * reveal;
        final sheen = sheenAnimation.value;

        return Opacity(
          key: const Key('splash_icon_opacity'),
          opacity: reveal,
          child: Transform.scale(
            scale: scale,
            child: SizedBox(
              width: size,
              height: size,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  child!,
                  if (sheen > 0.0 && sheen < 1.0)
                    IgnorePointer(
                      child: Padding(
                        padding: EdgeInsets.all(size * 0.065),
                        child: ClipRRect(
                          borderRadius: radius,
                          child: CustomPaint(
                            painter: _DiagonalSheenPainter(progress: sheen),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
      child: RepaintBoundary(
        child: Image.asset(
          'assets/branding/sonora_logo.png',
          key: const Key('splash_logo_image'),
          width: size,
          height: size,
          cacheWidth: cachePx,
          cacheHeight: cachePx,
          fit: BoxFit.contain,
          filterQuality: FilterQuality.medium,
        ),
      ),
    );
  }
}

class _DiagonalSheenPainter extends CustomPainter {
  const _DiagonalSheenPainter({required this.progress});

  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    // Sweeps a crisp diagonal specular highlight band from top-left to bottom-right.
    final travel = -size.width * 0.75 + progress * (size.width * 2.5);
    final bandWidth = size.width * 0.34;
    final fade = (progress < 0.15)
        ? (progress / 0.15)
        : (progress > 0.85 ? ((1.0 - progress) / 0.15) : 1.0);

    final path = Path()
      ..moveTo(travel, 0)
      ..lineTo(travel + bandWidth, 0)
      ..lineTo(travel + bandWidth - size.height * 0.45, size.height)
      ..lineTo(travel - size.height * 0.45, size.height)
      ..close();

    final paint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Colors.white.withValues(alpha: 0.0),
          Colors.white.withValues(alpha: 0.24 * fade),
          Colors.white.withValues(alpha: 0.06 * fade),
          Colors.white.withValues(alpha: 0.0),
        ],
        stops: const [0.0, 0.45, 0.72, 1.0],
      ).createShader(Offset.zero & size);

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _DiagonalSheenPainter oldDelegate) =>
      oldDelegate.progress != progress;
}
