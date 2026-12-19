import 'package:material_ui/material_ui.dart';
import '../../app/theme/app_spacing.dart';
import '../../features/collection/domain/collection_models.dart';
import 'local_image_helper.dart';
import 'sonora_artwork.dart';

/// Immutable reference to an artwork image (local file path and/or HTTPS URL).
@immutable
class ArtworkSource {
  const ArtworkSource({this.path, this.url});

  final String? path;
  final String? url;

  bool get hasLocalPath => path != null && path!.trim().isNotEmpty;

  Uri? get validHttpsUri => SonoraArtwork.parseValidHttpsUrl(url);

  bool get hasImage => hasLocalPath || validHttpsUri != null;

  String? get dedupeKey {
    if (hasLocalPath) return 'file:${path!.trim()}';
    final uri = validHttpsUri;
    if (uri != null) return 'url:$uri';
    return null;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ArtworkSource &&
          runtimeType == other.runtimeType &&
          dedupeKey == other.dedupeKey;

  @override
  int get hashCode => dedupeKey.hashCode;
}

/// Renders a polished 1-, 2-, 3-, or 4-tile collage from [sources] while reusing
/// Flutter's [ImageCache] and falling back gracefully when artwork is missing.
class SonoraArtworkCollage extends StatelessWidget {
  const SonoraArtworkCollage({
    super.key,
    required this.sources,
    this.borderRadius,
    this.fallback,
    this.size,
    this.separatorColor,
    this.gap = 1.5,
  });

  final List<ArtworkSource> sources;
  final BorderRadius? borderRadius;
  final Widget? fallback;
  final double? size;
  final Color? separatorColor;
  final double gap;

  List<ArtworkSource> _dedupeValidSources() {
    final seen = <String>{};
    final valid = <ArtworkSource>[];
    for (final src in sources) {
      final key = src.dedupeKey;
      if (key == null) continue;
      if (seen.add(key)) {
        valid.add(src);
        if (valid.length == 4) break;
      }
    }
    return valid;
  }

  @override
  Widget build(BuildContext context) {
    final effectiveRadius = borderRadius ?? AppSpacing.roundedMd;
    final items = _dedupeValidSources();
    final dividerColor =
        separatorColor ??
        Theme.of(context).colorScheme.surface.withValues(alpha: 0.75);

    Widget inner;
    if (items.isEmpty) {
      inner =
          fallback ??
          SonoraArtwork(
            size: size ?? double.infinity,
            borderRadius: effectiveRadius,
          );
    } else if (items.length == 1) {
      inner = _CollageTile(
        key: ValueKey(items[0].dedupeKey),
        source: items[0],
        fallbackBuilder: () => _tileFallback(context),
      );
    } else if (items.length == 2) {
      inner = Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: _CollageTile(
              key: ValueKey(items[0].dedupeKey),
              source: items[0],
              fallbackBuilder: () => _tileFallback(context),
            ),
          ),
          SizedBox(
            width: gap,
            child: ColoredBox(color: dividerColor),
          ),
          Expanded(
            child: _CollageTile(
              key: ValueKey(items[1].dedupeKey),
              source: items[1],
              fallbackBuilder: () => _tileFallback(context),
            ),
          ),
        ],
      );
    } else if (items.length == 3) {
      inner = Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: _CollageTile(
              key: ValueKey(items[0].dedupeKey),
              source: items[0],
              fallbackBuilder: () => _tileFallback(context),
            ),
          ),
          SizedBox(
            width: gap,
            child: ColoredBox(color: dividerColor),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: _CollageTile(
                    key: ValueKey(items[1].dedupeKey),
                    source: items[1],
                    fallbackBuilder: () => _tileFallback(context),
                  ),
                ),
                SizedBox(
                  height: gap,
                  child: ColoredBox(color: dividerColor),
                ),
                Expanded(
                  child: _CollageTile(
                    key: ValueKey(items[2].dedupeKey),
                    source: items[2],
                    fallbackBuilder: () => _tileFallback(context),
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    } else {
      inner = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: _CollageTile(
                    key: ValueKey(items[0].dedupeKey),
                    source: items[0],
                    fallbackBuilder: () => _tileFallback(context),
                  ),
                ),
                SizedBox(
                  width: gap,
                  child: ColoredBox(color: dividerColor),
                ),
                Expanded(
                  child: _CollageTile(
                    key: ValueKey(items[1].dedupeKey),
                    source: items[1],
                    fallbackBuilder: () => _tileFallback(context),
                  ),
                ),
              ],
            ),
          ),
          SizedBox(
            height: gap,
            child: ColoredBox(color: dividerColor),
          ),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: _CollageTile(
                    key: ValueKey(items[2].dedupeKey),
                    source: items[2],
                    fallbackBuilder: () => _tileFallback(context),
                  ),
                ),
                SizedBox(
                  width: gap,
                  child: ColoredBox(color: dividerColor),
                ),
                Expanded(
                  child: _CollageTile(
                    key: ValueKey(items[3].dedupeKey),
                    source: items[3],
                    fallbackBuilder: () => _tileFallback(context),
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    }

    final clipped = ClipRRect(borderRadius: effectiveRadius, child: inner);
    if (size != null && size!.isFinite) {
      return SizedBox(width: size, height: size, child: clipped);
    }
    return clipped;
  }

  Widget _tileFallback(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      color: theme.colorScheme.surfaceContainerHighest,
      child: Icon(
        Icons.music_note_rounded,
        color: theme.colorScheme.primary.withValues(alpha: 0.6),
      ),
    );
  }
}

class _CollageTile extends StatelessWidget {
  const _CollageTile({
    super.key,
    required this.source,
    required this.fallbackBuilder,
  });

  final ArtworkSource source;
  final Widget Function() fallbackBuilder;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final rawW = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : 128.0;
        final rawH = constraints.maxHeight.isFinite
            ? constraints.maxHeight
            : 128.0;
        final targetDim = ((rawW > rawH ? rawW : rawH) * 2.0).round().clamp(
          64,
          512,
        );
        final uri = source.validHttpsUri;

        Widget buildNetwork() {
          if (uri == null) return fallbackBuilder();
          return Image.network(
            uri.toString(),
            fit: BoxFit.cover,
            cacheWidth: targetDim,
            cacheHeight: targetDim,
            gaplessPlayback: true,
            errorBuilder: (_, _, _) => fallbackBuilder(),
          );
        }

        if (source.hasLocalPath) {
          final localImage = buildLocalFileImage(
            source.path!,
            fit: BoxFit.cover,
            cacheWidth: targetDim,
            cacheHeight: targetDim,
            errorBuilder: (_, _, _) => buildNetwork(),
          );
          if (localImage != null) return localImage;
        }

        return buildNetwork();
      },
    );
  }
}

/// Displays a playlist's custom cover if set; otherwise generates a balanced
/// collage from the tracks inside [playlist], or a procedural fallback.
class SonoraPlaylistArtwork extends StatelessWidget {
  const SonoraPlaylistArtwork({
    super.key,
    required this.playlist,
    required this.size,
    this.borderRadius,
  });

  final OnlinePlaylist playlist;
  final double size;
  final BorderRadius? borderRadius;

  @override
  Widget build(BuildContext context) {
    final effectiveRadius = borderRadius ?? AppSpacing.roundedMd;

    if (playlist.hasCustomCover) {
      return SonoraArtwork(
        size: size,
        borderRadius: effectiveRadius,
        artworkPath: playlist.coverImagePath,
        artworkUrl: playlist.artworkUrl,
      );
    }

    final sources = playlist.collageArtworkSources;
    if (sources.isEmpty) {
      return SonoraArtwork(size: size, borderRadius: effectiveRadius);
    }

    return SonoraArtworkCollage(
      size: size,
      borderRadius: effectiveRadius,
      sources: sources,
      fallback: SonoraArtwork(size: size, borderRadius: effectiveRadius),
    );
  }
}
