import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/services.dart';
import 'package:flutter_native_splash/flutter_native_splash.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sonora/app/theme/app_spacing.dart';
import 'package:sonora/core/services/connectivity_service.dart';
import 'widgets/sonora_splash_canvas.dart';
import 'widgets/sonora_splash_icon.dart';

/// Cinematic SONORA launch splash screen recreating the reference neon ribbon,
/// converging 3D orb, icon materialization, diagonal glass sheen, and metallic
/// SONORA / MRH STUDIO reveal, while running offline-first connectivity routing
/// in parallel.
class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key});

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen>
    with SingleTickerProviderStateMixin {
  static const Color _splashBackground = Color(0xFF0D0E10);
  static const Duration _timelineDuration = Duration(milliseconds: 3000);

  late final AnimationController _controller;
  late final Animation<double> _iconReveal;
  late final Animation<double> _iconSheen;
  late final Animation<double> _titleReveal;
  late final Animation<double> _studioReveal;

  Timer? _reducedMotionTimer;
  Future<ConnectivityCheckResult>? _connectivityCheck;
  bool _initialized = false;
  bool _isReducedMotion = false;
  bool _navigated = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: _timelineDuration);

    // 1.14s -> 1.65s: Icon materializes smoothly as neon ribbons converge.
    _iconReveal = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.38, 0.55, curve: Curves.easeOutCubic),
    );

    // 1.86s -> 2.76s: Crisp diagonal glass sheen sweeps across the icon.
    _iconSheen = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.62, 0.92, curve: Curves.easeInOutSine),
    );

    // 1.26s -> 1.86s: Metallic "SONORA" wordmark rises and reveals.
    _titleReveal = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.42, 0.62, curve: Curves.easeOutCubic),
    );

    // 1.44s -> 1.98s: "MRH STUDIO" subtitle fades in cleanly underneath.
    _studioReveal = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.48, 0.66, curve: Curves.easeOutCubic),
    );

    _controller.addStatusListener((status) {
      if (status == AnimationStatus.completed && !_isReducedMotion) {
        _navigateAfterSplash();
      }
    });

    _connectivityCheck = ref
        .read(connectivityProvider.notifier)
        .refresh(force: true);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _dismissNativeSplash();
      if (!mounted) return;

      if (_isReducedMotion) {
        _reducedMotionTimer = Timer(
          const Duration(milliseconds: 250),
          _navigateAfterSplash,
        );
      } else if (!_controller.isAnimating && !_controller.isCompleted) {
        _controller.forward();
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;

    _isReducedMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (_isReducedMotion) {
      _controller.value = 1.0;
    }
  }

  void _dismissNativeSplash() {
    try {
      FlutterNativeSplash.remove();
    } catch (_) {}
  }

  Future<void> _navigateAfterSplash() async {
    if (!mounted || _navigated) return;
    _navigated = true;
    var isOnline = true;
    try {
      final check = _connectivityCheck;
      if (check != null) {
        final result = await check.timeout(const Duration(milliseconds: 500));
        isOnline = result.isOnline;
      }
    } catch (_) {
      isOnline = ref.read(connectivityProvider).isOnline;
    }
    if (!mounted) return;
    context.go(isOnline ? '/' : '/downloads');
  }

  @override
  void dispose() {
    _reducedMotionTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: const SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: Brightness.light,
          statusBarBrightness: Brightness.dark,
          systemNavigationBarColor: Colors.transparent,
          systemNavigationBarIconBrightness: Brightness.light,
        ),
        child: Scaffold(
          backgroundColor: _splashBackground,
          body: LayoutBuilder(
            builder: (context, constraints) {
              final minDim = math.min(
                constraints.maxWidth,
                constraints.maxHeight,
              );
              final isCompactHeight = constraints.maxHeight < 500;
              final iconSize = (minDim * (isCompactHeight ? 0.34 : 0.44)).clamp(
                96.0,
                210.0,
              );
              final titleFontSize = (iconSize * 0.25).clamp(24.0, 44.0);
              final studioFontSize = (titleFontSize * 0.36).clamp(11.0, 16.0);
              final iconCenterYOffset = -(titleFontSize * 0.85);

              return Stack(
                fit: StackFit.expand,
                children: [
                  SonoraSplashCanvas(
                    progress: _controller,
                    iconSize: iconSize,
                    iconCenterYOffset: iconCenterYOffset,
                  ),
                  SafeArea(
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.lg,
                          vertical: AppSpacing.sm,
                        ),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              SonoraSplashIcon(
                                size: iconSize,
                                revealAnimation: _iconReveal,
                                sheenAnimation: _iconSheen,
                              ),
                              SizedBox(height: isCompactHeight ? 10 : 18),
                              AnimatedBuilder(
                                animation: _titleReveal,
                                builder: (context, child) {
                                  final v = _titleReveal.value;
                                  return Opacity(
                                    key: const Key('splash_title_opacity'),
                                    opacity: v,
                                    child: Transform.translate(
                                      offset: Offset(0, (1.0 - v) * 14.0),
                                      child: child,
                                    ),
                                  );
                                },
                                child: RepaintBoundary(
                                  child: ShaderMask(
                                    shaderCallback: (bounds) =>
                                        const LinearGradient(
                                          begin: Alignment.topCenter,
                                          end: Alignment.bottomCenter,
                                          colors: [
                                            Color(0xFFFFFFFF),
                                            Color(0xFFE3E6EC),
                                            Color(0xFF9EA5B0),
                                          ],
                                          stops: [0.0, 0.55, 1.0],
                                        ).createShader(bounds),
                                    child: Text(
                                      'SONORA',
                                      key: const Key('splash_wordmark'),
                                      maxLines: 1,
                                      style: TextStyle(
                                        fontSize: titleFontSize,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: 3.5,
                                        color: Colors.white,
                                        height: 1.05,
                                        shadows: const [
                                          Shadow(
                                            color: Color(0xAA000000),
                                            offset: Offset(0, 4),
                                            blurRadius: 12,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              SizedBox(height: isCompactHeight ? 4 : 8),
                              AnimatedBuilder(
                                animation: _studioReveal,
                                builder: (context, child) {
                                  final v = _studioReveal.value;
                                  return Opacity(
                                    key: const Key('splash_studio_opacity'),
                                    opacity: v,
                                    child: Transform.translate(
                                      offset: Offset(0, (1.0 - v) * 10.0),
                                      child: child,
                                    ),
                                  );
                                },
                                child: Text(
                                  'MRH STUDIO',
                                  key: const Key('splash_studio_label'),
                                  maxLines: 1,
                                  style: TextStyle(
                                    fontSize: studioFontSize,
                                    fontWeight: FontWeight.w500,
                                    letterSpacing: 5.5,
                                    color: const Color(0xFFB8BDC7),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
