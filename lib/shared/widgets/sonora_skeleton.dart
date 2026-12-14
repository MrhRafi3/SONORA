import 'package:material_ui/material_ui.dart';
import '../../app/theme/app_spacing.dart';

/// Lightweight GPU-friendly opacity-pulsing skeleton box for loading states.
class SonoraSkeletonBox extends StatefulWidget {
  const SonoraSkeletonBox({
    super.key,
    this.width,
    required this.height,
    this.borderRadius = AppSpacing.roundedMd,
  });

  final double? width;
  final double height;
  final BorderRadius borderRadius;

  @override
  State<SonoraSkeletonBox> createState() => _SonoraSkeletonBoxState();
}

class _SonoraSkeletonBoxState extends State<SonoraSkeletonBox>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final disableAnimations =
        MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    final baseColor = Theme.of(
      context,
    ).colorScheme.onSurface.withValues(alpha: 0.08);

    if (disableAnimations) {
      return Container(
        width: widget.width,
        height: widget.height,
        decoration: BoxDecoration(
          color: baseColor,
          borderRadius: widget.borderRadius,
        ),
      );
    }

    return FadeTransition(
      opacity: Tween<double>(
        begin: 0.45,
        end: 0.95,
      ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeInOut)),
      child: Container(
        width: widget.width,
        height: widget.height,
        decoration: BoxDecoration(
          color: baseColor,
          borderRadius: widget.borderRadius,
        ),
      ),
    );
  }
}

/// Skeleton placeholder for horizontal card carousels.
class CarouselSkeleton extends StatelessWidget {
  const CarouselSkeleton({super.key, this.itemCount = 4});

  final int itemCount;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 176,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
        itemCount: itemCount,
        separatorBuilder: (_, _) => const SizedBox(width: 12),
        itemBuilder: (_, _) => const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SonoraSkeletonBox(
              width: 132,
              height: 132,
              borderRadius: AppSpacing.roundedLg,
            ),
            SizedBox(height: 8),
            SonoraSkeletonBox(
              width: 108,
              height: 12,
              borderRadius: AppSpacing.roundedXs,
            ),
            SizedBox(height: 5),
            SonoraSkeletonBox(
              width: 72,
              height: 10,
              borderRadius: AppSpacing.roundedXs,
            ),
          ],
        ),
      ),
    );
  }
}

/// Skeleton placeholder for vertical track lists.
class TrackListSkeleton extends StatelessWidget {
  const TrackListSkeleton({super.key, this.itemCount = 5});

  final int itemCount;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: List.generate(
        itemCount,
        (index) => const Padding(
          padding: EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: 8),
          child: Row(
            children: [
              SonoraSkeletonBox(
                width: 48,
                height: 48,
                borderRadius: AppSpacing.roundedSm,
              ),
              SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SonoraSkeletonBox(
                      width: 180,
                      height: 13,
                      borderRadius: AppSpacing.roundedXs,
                    ),
                    SizedBox(height: 6),
                    SonoraSkeletonBox(
                      width: 110,
                      height: 11,
                      borderRadius: AppSpacing.roundedXs,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
