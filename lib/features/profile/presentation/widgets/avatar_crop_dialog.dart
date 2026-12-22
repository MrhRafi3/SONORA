import 'package:material_ui/material_ui.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../app/theme/app_theme.dart';
import '../../../../shared/widgets/local_image_helper.dart';

/// Result returned by [AvatarCropDialog] containing the user-chosen zoom and
/// normalized pan offsets (`-1.0..1.0`).
@immutable
class AvatarCropResult {
  const AvatarCropResult({
    required this.zoom,
    required this.offsetX,
    required this.offsetY,
  });

  final double zoom;
  final double offsetX;
  final double offsetY;
}

/// Interactive circular avatar crop dialog supporting pinch-to-zoom, drag/pan,
/// and fine-tune zoom slider so the user controls the exact visible region.
class AvatarCropDialog extends StatefulWidget {
  const AvatarCropDialog({
    super.key,
    required this.imagePath,
    this.initialZoom = 1.0,
    this.initialOffsetX = 0.0,
    this.initialOffsetY = 0.0,
  });

  final String imagePath;
  final double initialZoom;
  final double initialOffsetX;
  final double initialOffsetY;

  @override
  State<AvatarCropDialog> createState() => _AvatarCropDialogState();
}

class _AvatarCropDialogState extends State<AvatarCropDialog> {
  static const double _cropSize = 240.0;

  late double _zoom;
  late double _offsetX;
  late double _offsetY;

  double _startZoom = 1.0;
  Offset _startFocal = Offset.zero;
  double _startOffsetX = 0.0;
  double _startOffsetY = 0.0;

  @override
  void initState() {
    super.initState();
    _zoom = widget.initialZoom.clamp(1.0, 3.0);
    _offsetX = widget.initialOffsetX.clamp(-1.0, 1.0);
    _offsetY = widget.initialOffsetY.clamp(-1.0, 1.0);
  }

  void _reset() {
    setState(() {
      _zoom = 1.0;
      _offsetX = 0.0;
      _offsetY = 0.0;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final sonora = context.sonoraTheme;

    return AlertDialog(
      backgroundColor: sonora.surfaceElevated,
      shape: const RoundedRectangleBorder(borderRadius: AppSpacing.roundedXl),
      title: const Text('Crop Profile Picture'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Pinch to zoom and drag to position',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurface.withValues(alpha: 0.7),
            ),
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: _cropSize,
            height: _cropSize,
            child: ClipRRect(
              borderRadius: AppSpacing.roundedLg,
              child: GestureDetector(
                key: const Key('avatar_crop_gesture_area'),
                onScaleStart: (details) {
                  _startZoom = _zoom;
                  _startFocal = details.focalPoint;
                  _startOffsetX = _offsetX;
                  _startOffsetY = _offsetY;
                },
                onScaleUpdate: (details) {
                  final nextZoom = (_startZoom * details.scale).clamp(1.0, 3.0);
                  final delta = details.focalPoint - _startFocal;
                  final panScale = _cropSize * 0.45;
                  setState(() {
                    _zoom = nextZoom;
                    _offsetX = (_startOffsetX + delta.dx / panScale).clamp(
                      -1.0,
                      1.0,
                    );
                    _offsetY = (_startOffsetY + delta.dy / panScale).clamp(
                      -1.0,
                      1.0,
                    );
                  });
                },
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ColoredBox(color: theme.colorScheme.surface),
                    Transform.translate(
                      offset: Offset(
                        _offsetX * _cropSize * 0.45,
                        _offsetY * _cropSize * 0.45,
                      ),
                      child: Transform.scale(
                        scale: _zoom,
                        child:
                            buildLocalFileImage(
                              widget.imagePath,
                              fit: BoxFit.cover,
                              cacheWidth: 640,
                              errorBuilder: (_, _, _) => const Center(
                                child: Icon(
                                  Icons.broken_image_outlined,
                                  size: 40,
                                ),
                              ),
                            ) ??
                            const Center(
                              child: Icon(
                                Icons.broken_image_outlined,
                                size: 40,
                              ),
                            ),
                      ),
                    ),
                    IgnorePointer(
                      child: CustomPaint(
                        painter: _CircularCropMaskPainter(
                          ringColor: theme.colorScheme.primary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              const Icon(Icons.zoom_in_rounded, size: 18),
              Expanded(
                child: Slider(
                  value: _zoom,
                  min: 1.0,
                  max: 3.0,
                  onChanged: (v) => setState(() => _zoom = v),
                ),
              ),
              SizedBox(
                width: 40,
                child: Text(
                  '${_zoom.toStringAsFixed(1)}x',
                  textAlign: TextAlign.end,
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: theme.colorScheme.primary,
                  ),
                ),
              ),
              TextButton(onPressed: _reset, child: const Text('Reset')),
            ],
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(
            AvatarCropResult(zoom: _zoom, offsetX: _offsetX, offsetY: _offsetY),
          ),
          child: const Text('Apply Crop'),
        ),
      ],
    );
  }
}

class _CircularCropMaskPainter extends CustomPainter {
  const _CircularCropMaskPainter({required this.ringColor});

  final Color ringColor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (size.shortestSide / 2) - 8;

    final overlayPath = Path()
      ..addRect(Rect.fromLTWH(0, 0, size.width, size.height))
      ..addOval(Rect.fromCircle(center: center, radius: radius))
      ..fillType = PathFillType.evenOdd;

    canvas.drawPath(
      overlayPath,
      Paint()..color = Colors.black.withValues(alpha: 0.56),
    );

    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..color = ringColor.withValues(alpha: 0.92),
    );

    // Subtle alignment guides inside the circular crop area.
    final guidePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.75
      ..color = Colors.white.withValues(alpha: 0.16);
    canvas.drawCircle(center, radius * 0.62, guidePaint);
  }

  @override
  bool shouldRepaint(covariant _CircularCropMaskPainter oldDelegate) =>
      oldDelegate.ringColor != ringColor;
}
