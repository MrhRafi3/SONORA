import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';

/// Custom GPU-friendly canvas recreating the SONORA splash animation without
/// per-frame `MaskFilter.blur` offscreen passes or widget rebuilds:
/// - Deep obsidian studio vignette with drifting bokeh motes
/// - Dual translucent sinusoidal soundwave ribbons across center
/// - Multi-strand neon light ribbons (orange -> crimson -> magenta -> purple -> blue)
///   sweeping upward from bottom-left with glowing sparks & 3D white spheres converging
///   into the SONORA icon
/// - Warm golden horizontal lens flare between SONORA and MRH STUDIO
class SonoraSplashCanvas extends StatelessWidget {
  const SonoraSplashCanvas({
    super.key,
    required this.progress,
    required this.iconSize,
    required this.iconCenterYOffset,
  });

  final Animation<double> progress;
  final double iconSize;
  final double iconCenterYOffset;

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: CustomPaint(
        key: const Key('splash_animation_canvas'),
        painter: _SonoraSplashPainter(
          progress: progress,
          iconSize: iconSize,
          iconCenterYOffset: iconCenterYOffset,
        ),
        size: Size.infinite,
      ),
    );
  }
}

class _BokehMote {
  const _BokehMote({
    required this.normX,
    required this.normY,
    required this.seed,
    required this.driftYScale,
    required this.radius,
    required this.alpha,
    required this.isWarm,
  });

  final double normX;
  final double normY;
  final double seed;
  final double driftYScale;
  final double radius;
  final double alpha;
  final bool isWarm;
}

class _SonoraSplashPainter extends CustomPainter {
  _SonoraSplashPainter({
    required this.progress,
    required this.iconSize,
    required this.iconCenterYOffset,
  }) : super(repaint: progress);

  final Animation<double> progress;
  final double iconSize;
  final double iconCenterYOffset;

  static const List<Color> _neonStops = [
    Color(0xFFFFB830),
    Color(0xFFFF5A36),
    Color(0xFFFF2E7A),
    Color(0xFFC42BFF),
    Color(0xFF4F5BFF),
  ];

  static final List<_BokehMote> _bokehMotes = List.generate(24, (i) {
    final seed = i * 1.6180339;
    final isLarge = i % 5 == 0;
    return _BokehMote(
      normX: math.sin(seed * 13.7) * 0.5 + 0.5,
      normY: math.cos(seed * 9.3) * 0.5 + 0.5,
      seed: seed,
      driftYScale: 18.0 + (i % 4) * 9.0,
      radius: isLarge ? 5.5 : (1.2 + (i % 3) * 0.9),
      alpha: isLarge ? 0.05 : 0.14,
      isWarm: i % 6 == 0,
    );
  }, growable: false);

  final Paint _bgPaint = Paint();
  final Paint _glowPaint = Paint();
  final Paint _motePaint = Paint();
  final Paint _waveOuterPaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;
  final Paint _waveCorePaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;
  final Paint _ribbonHaloPaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;
  final Paint _ribbonMidPaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;
  final Paint _ribbonCorePaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2.6
    ..strokeCap = StrokeCap.round;
  final Paint _sparkPaint = Paint();
  final Paint _orbShadowPaint = Paint();
  final Paint _orbSpherePaint = Paint();
  final Paint _flareStreakPaint = Paint();
  final Paint _flareCorePaint = Paint();

  @override
  void paint(Canvas canvas, Size size) {
    final t = progress.value;
    final center = Offset(size.width / 2, size.height / 2 + iconCenterYOffset);

    _drawBackdrop(canvas, size, center, t);
    _drawBokehMotes(canvas, size, t);
    _drawSoundWaves(canvas, size, center, t);
    _drawNeonRibbonsAndOrbs(canvas, size, center, t);
    _drawLensFlare(canvas, center, t);
  }

  void _drawBackdrop(Canvas canvas, Size size, Offset center, double t) {
    final bgRect = Offset.zero & size;
    _bgPaint.shader = RadialGradient(
      center: Alignment(0, (center.dy / size.height) * 2 - 1),
      radius: 0.95,
      colors: const [Color(0xFF1A1B1F), Color(0xFF101114), Color(0xFF08090B)],
      stops: const [0.0, 0.55, 1.0],
    ).createShader(bgRect);
    canvas.drawRect(bgRect, _bgPaint);

    // Subtle warm/magenta ambient glow behind the icon once materialized.
    final glowStrength =
        _interval(t, 0.38, 0.72) * (1.0 - _interval(t, 0.92, 1.0) * 0.25);
    if (glowStrength > 0.001) {
      final radius = iconSize * 1.45;
      _glowPaint.shader = RadialGradient(
        colors: [
          const Color(0xFFFF3E8A).withValues(alpha: 0.12 * glowStrength),
          const Color(0xFF6B4BFF).withValues(alpha: 0.06 * glowStrength),
          Colors.transparent,
        ],
        stops: const [0.0, 0.45, 1.0],
      ).createShader(Rect.fromCircle(center: center, radius: radius));
      canvas.drawCircle(center, radius, _glowPaint);
    }
  }

  void _drawBokehMotes(Canvas canvas, Size size, double t) {
    final twoPiT = t * math.pi * 2;
    for (final mote in _bokehMotes) {
      final pos = Offset(
        mote.normX * size.width + math.sin(twoPiT + mote.seed) * 8.0,
        mote.normY * size.height - t * mote.driftYScale,
      );
      final baseColor = mote.isWarm ? const Color(0xFFFF9852) : Colors.white;

      if (mote.radius > 3.5) {
        final softRadius = mote.radius * 2.1;
        _motePaint.shader = RadialGradient(
          colors: [
            baseColor.withValues(alpha: mote.alpha),
            baseColor.withValues(alpha: mote.alpha * 0.35),
            baseColor.withValues(alpha: 0.0),
          ],
          stops: const [0.0, 0.45, 1.0],
        ).createShader(Rect.fromCircle(center: pos, radius: softRadius));
        canvas.drawCircle(pos, softRadius, _motePaint);
      } else {
        _motePaint
          ..shader = null
          ..color = baseColor.withValues(alpha: mote.alpha);
        canvas.drawCircle(pos, mote.radius, _motePaint);
      }
    }
  }

  void _drawSoundWaves(Canvas canvas, Size size, Offset center, double t) {
    final waveY = center.dy + iconSize * 0.02;
    final waveAlpha = 0.08 + 0.04 * math.sin(t * math.pi);
    final shaderRect = Rect.fromLTWH(0, waveY - 40, size.width, 80);

    for (var layer = 0; layer < 2; layer++) {
      final path = Path();
      final amp =
          (layer == 0 ? 22.0 : 14.0) * (1.0 - _interval(t, 0.55, 0.9) * 0.45);
      final freq = layer == 0 ? 2.6 : 3.4;
      final phase = t * math.pi * (layer == 0 ? 2.4 : -1.8) + layer * 1.1;

      for (var i = 0; i <= 56; i++) {
        final nx = i / 56.0;
        final x = nx * size.width;
        final envelope = math.sin(nx * math.pi);
        final y =
            waveY +
            math.sin(nx * math.pi * 2 * freq + phase) *
                amp *
                (0.4 + 0.6 * envelope);
        if (i == 0) {
          path.moveTo(x, y);
        } else {
          path.lineTo(x, y);
        }
      }

      // Layered translucent strokes reproduce the soft glow without blur passes.
      _waveOuterPaint
        ..strokeWidth = layer == 0 ? 18.0 : 11.0
        ..shader = LinearGradient(
          colors: [
            Colors.transparent,
            Colors.white.withValues(alpha: waveAlpha * 0.35),
            Colors.white.withValues(alpha: waveAlpha * 0.4),
            Colors.transparent,
          ],
          stops: const [0.0, 0.25, 0.75, 1.0],
        ).createShader(shaderRect);
      canvas.drawPath(path, _waveOuterPaint);

      _waveCorePaint
        ..strokeWidth = layer == 0 ? 6.5 : 3.2
        ..shader = LinearGradient(
          colors: [
            Colors.transparent,
            Colors.white.withValues(alpha: waveAlpha * 0.85),
            Colors.white.withValues(alpha: waveAlpha),
            Colors.transparent,
          ],
          stops: const [0.0, 0.25, 0.75, 1.0],
        ).createShader(shaderRect);
      canvas.drawPath(path, _waveCorePaint);
    }
  }

  void _drawNeonRibbonsAndOrbs(
    Canvas canvas,
    Size size,
    Offset center,
    double t,
  ) {
    // Ribbons sweep in during 0.00..0.46 and dissipate cleanly by 0.62.
    final ribbonFadeOut = 1.0 - _interval(t, 0.44, 0.62);
    if (ribbonFadeOut <= 0.001) return;

    final sweepT = Curves.easeInOutCubic.transform(_interval(t, 0.0, 0.48));
    final w = size.width;
    final h = size.height;

    final coreShader = LinearGradient(
      colors: [
        _neonStops[0].withValues(alpha: 0.9 * ribbonFadeOut),
        _neonStops[2].withValues(alpha: 0.95 * ribbonFadeOut),
        _neonStops[4].withValues(alpha: 0.9 * ribbonFadeOut),
      ],
    ).createShader(Rect.fromLTWH(0, 0, w, h));
    _ribbonCorePaint.shader = coreShader;
    _sparkPaint.color = const Color(
      0xFFFFB84D,
    ).withValues(alpha: 0.78 * ribbonFadeOut);

    // 5 intertwined sweeping Bezier strands forming the rising S-curve into center.
    for (var strand = 0; strand < 5; strand++) {
      final offset = (strand - 2) * 8.5;
      final p0 = Offset(-w * 0.15, h * 0.84 + offset * 2.1);
      final p1 = Offset(w * 0.48 + offset * 1.4, h * 0.64 + offset);
      final p2 = Offset(
        center.dx + iconSize * 0.58 + offset,
        center.dy - iconSize * 0.56,
      );
      final p3 = Offset(
        center.dx + (strand - 2) * iconSize * 0.14,
        center.dy + (strand.isEven ? -iconSize * 0.06 : iconSize * 0.16),
      );

      final head = sweepT;
      final tail = (sweepT - 0.52).clamp(0.0, 1.0);
      if (head <= tail + 0.005) continue;

      final path = Path();
      const samples = 40;
      for (var s = 0; s <= samples; s++) {
        final u = tail + (head - tail) * (s / samples);
        final pt = _cubicBezier(p0, p1, p2, p3, u);
        if (s == 0) {
          path.moveTo(pt.dx, pt.dy);
        } else {
          path.lineTo(pt.dx, pt.dy);
        }
      }

      final strokeColor = _neonStops[strand % _neonStops.length];
      _ribbonHaloPaint
        ..strokeWidth = 18.0
        ..color = strokeColor.withValues(alpha: 0.14 * ribbonFadeOut);
      canvas.drawPath(path, _ribbonHaloPaint);

      _ribbonMidPaint
        ..strokeWidth = 8.5
        ..color = strokeColor.withValues(alpha: 0.30 * ribbonFadeOut);
      canvas.drawPath(path, _ribbonMidPaint);

      canvas.drawPath(path, _ribbonCorePaint);

      // Shed warm glowing sparks along the moving ribbon arc.
      for (var sp = 0; sp < 4; sp++) {
        final su = (head - 0.05 - sp * 0.11).clamp(0.0, 1.0);
        if (su <= tail) continue;
        final basePt = _cubicBezier(p0, p1, p2, p3, su);
        final angle = strand * 1.9 + sp * 2.4 + t * 8.0;
        final spread = (10.0 + sp * 7.0) * (1.0 - ribbonFadeOut * 0.3);
        final sparkPt = Offset(
          basePt.dx + math.cos(angle) * spread,
          basePt.dy + math.sin(angle) * spread,
        );
        canvas.drawCircle(sparkPt, 1.7 + (sp % 2) * 0.8, _sparkPaint);
      }
    }

    // 3D glossy white spheres converging into the icon's note heads & waveform dots.
    final orbFadeOut = 1.0 - _interval(t, 0.42, 0.54);
    if (orbFadeOut > 0.001) {
      final orbT = Curves.easeOutCubic.transform(_interval(t, 0.02, 0.44));
      final targets = <(Offset start, Offset end, double radius)>[
        (
          Offset(w * 0.18, h * 0.56),
          Offset(center.dx - iconSize * 0.11, center.dy + iconSize * 0.12),
          iconSize * 0.095,
        ),
        (
          Offset(w * 0.72, h * 0.42),
          Offset(center.dx + iconSize * 0.07, center.dy + iconSize * 0.06),
          iconSize * 0.092,
        ),
        (
          Offset(w * 0.36, h * 0.36),
          Offset(center.dx - iconSize * 0.21, center.dy - iconSize * 0.06),
          iconSize * 0.04,
        ),
        (
          Offset(w * 0.62, h * 0.33),
          Offset(center.dx + iconSize * 0.21, center.dy - iconSize * 0.05),
          iconSize * 0.04,
        ),
        (
          Offset(w * 0.24, h * 0.66),
          Offset(center.dx - iconSize * 0.26, center.dy + iconSize * 0.06),
          iconSize * 0.036,
        ),
      ];

      for (final orb in targets) {
        final pos = Offset.lerp(orb.$1, orb.$2, orbT)!;
        _draw3DOrb(canvas, pos, orb.$3, orbFadeOut);
      }
    }
  }

  void _draw3DOrb(Canvas canvas, Offset center, double radius, double alpha) {
    final shadowCenter = center + Offset(0, radius * 0.22);
    final shadowRadius = radius * 1.45;
    _orbShadowPaint.shader = RadialGradient(
      colors: [
        Colors.black.withValues(alpha: 0.42 * alpha),
        Colors.black.withValues(alpha: 0.16 * alpha),
        Colors.transparent,
      ],
      stops: const [0.0, 0.58, 1.0],
    ).createShader(Rect.fromCircle(center: shadowCenter, radius: shadowRadius));
    canvas.drawCircle(shadowCenter, shadowRadius, _orbShadowPaint);

    _orbSpherePaint.shader = RadialGradient(
      center: const Alignment(-0.35, -0.4),
      radius: 0.9,
      colors: [
        Colors.white.withValues(alpha: alpha),
        const Color(0xFFE4E7EE).withValues(alpha: alpha),
        const Color(0xFFAAB2C0).withValues(alpha: alpha),
      ],
      stops: const [0.0, 0.55, 1.0],
    ).createShader(Rect.fromCircle(center: center, radius: radius));
    canvas.drawCircle(center, radius, _orbSpherePaint);
  }

  void _drawLensFlare(Canvas canvas, Offset center, double t) {
    // Warm golden horizontal glint below SONORA wordmark (frames 2.00s..2.75s).
    final flareIn = _interval(t, 0.64, 0.78);
    final flareOut = 1.0 - _interval(t, 0.88, 1.0) * 0.35;
    final intensity = flareIn * flareOut;
    if (intensity <= 0.001) return;

    final flareY = center.dy + iconSize * 0.90;
    final flareX =
        center.dx -
        iconSize * 0.14 +
        (t - 0.64).clamp(0.0, 0.36) * iconSize * 0.45;
    final flareCenter = Offset(flareX, flareY);

    final streakRect = Rect.fromCenter(
      center: flareCenter,
      width: iconSize * 1.5,
      height: 16,
    );
    _flareStreakPaint.shader = LinearGradient(
      colors: [
        Colors.transparent,
        const Color(0xFFFFC978).withValues(alpha: 0.28 * intensity),
        const Color(0xFFFFF4DC).withValues(alpha: 0.68 * intensity),
        const Color(0xFFFFB25E).withValues(alpha: 0.26 * intensity),
        Colors.transparent,
      ],
      stops: const [0.0, 0.3, 0.5, 0.7, 1.0],
    ).createShader(streakRect);
    canvas.drawOval(streakRect, _flareStreakPaint);

    const coreRadius = 22.0;
    _flareCorePaint.shader = RadialGradient(
      colors: [
        const Color(0xFFFFF2D6).withValues(alpha: 0.62 * intensity),
        const Color(0xFFFFD699).withValues(alpha: 0.28 * intensity),
        Colors.transparent,
      ],
      stops: const [0.0, 0.4, 1.0],
    ).createShader(Rect.fromCircle(center: flareCenter, radius: coreRadius));
    canvas.drawCircle(flareCenter, coreRadius, _flareCorePaint);
  }

  static Offset _cubicBezier(
    Offset p0,
    Offset p1,
    Offset p2,
    Offset p3,
    double t,
  ) {
    final u = 1.0 - t;
    final tt = t * t;
    final uu = u * u;
    final uuu = uu * u;
    final ttt = tt * t;
    return Offset(
      uuu * p0.dx + 3 * uu * t * p1.dx + 3 * u * tt * p2.dx + ttt * p3.dx,
      uuu * p0.dy + 3 * uu * t * p1.dy + 3 * u * tt * p2.dy + ttt * p3.dy,
    );
  }

  static double _interval(double value, double begin, double end) {
    if (value <= begin) return 0.0;
    if (value >= end) return 1.0;
    return (value - begin) / (end - begin);
  }

  @override
  bool shouldRepaint(covariant _SonoraSplashPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.iconSize != iconSize ||
      oldDelegate.iconCenterYOffset != iconCenterYOffset;
}
