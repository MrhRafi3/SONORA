import 'package:material_ui/material_ui.dart';
import 'local_image_helper.dart';

/// Consistent, aspect-ratio-preserving circular profile avatar shared across
/// Home, Settings, Profile, and Edit Profile.
///
/// Uses [BoxFit.cover] with [cacheWidth] only (never forcing both [cacheWidth]
/// and [cacheHeight]) so non-square photos never stretch or compress, and applies
/// the user's persisted [zoom], [offsetX], and [offsetY] crop parameters.
class SonoraProfileAvatar extends StatelessWidget {
  const SonoraProfileAvatar({
    super.key,
    required this.size,
    required this.displayName,
    required this.avatarColorValue,
    this.avatarPath,
    this.zoom = 1.0,
    this.offsetX = 0.0,
    this.offsetY = 0.0,
  });

  final double size;
  final String displayName;
  final int avatarColorValue;
  final String? avatarPath;
  final double zoom;
  final double offsetX;
  final double offsetY;

  @override
  Widget build(BuildContext context) {
    final hasFile = avatarPath != null && avatarPath!.trim().isNotEmpty;
    final initial = displayName.trim().isNotEmpty
        ? displayName.trim()[0].toUpperCase()
        : 'L';
    final safeZoom = zoom.clamp(1.0, 3.0);
    final safeOffsetX = offsetX.clamp(-1.0, 1.0);
    final safeOffsetY = offsetY.clamp(-1.0, 1.0);

    Widget buildFallback() {
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Color(avatarColorValue),
        ),
        child: Center(
          child: Text(
            initial,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontSize: (size * 0.42).clamp(13.0, 38.0),
              color: Colors.black,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      );
    }

    if (!hasFile) {
      return SizedBox.square(dimension: size, child: buildFallback());
    }

    final decodedWidth = (size * 3.0).round().clamp(128, 512);
    final localImage = buildLocalFileImage(
      avatarPath!,
      width: size,
      height: size,
      cacheWidth: decodedWidth,
      fit: BoxFit.cover,
      errorBuilder: (_, _, _) => buildFallback(),
    );
    if (localImage == null) {
      return SizedBox.square(dimension: size, child: buildFallback());
    }

    return SizedBox.square(
      dimension: size,
      child: ClipOval(
        child: ColoredBox(
          color: Color(avatarColorValue),
          child: Transform.translate(
            offset: Offset(
              safeOffsetX * size * 0.45,
              safeOffsetY * size * 0.45,
            ),
            child: Transform.scale(scale: safeZoom, child: localImage),
          ),
        ),
      ),
    );
  }
}
