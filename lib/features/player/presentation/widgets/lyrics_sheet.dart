import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import '../../../../shared/widgets/sonora_glass.dart';
import '../../../metadata/domain/models/lyrics_model.dart';
import '../../domain/ui_track.dart';
import 'live_lyrics_view.dart';

/// Legacy compatibility alias for [LrcLyricLine].
typedef LyricLine = LrcLyricLine;

/// Modal bottom sheet presenting Spotify-style synchronized LRCLIB lyrics.
class LyricsSheet extends StatelessWidget {
  const LyricsSheet({super.key, required this.track});

  final UiTrack track;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.78,
      child: SafeArea(
        top: false,
        child: Column(
          children: [
            const SonoraGlassSheetHandle(),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 12, 4),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          track.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          track.artist,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurface.withValues(
                              alpha: 0.65,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),
            Expanded(
              child: LiveLyricsView(
                track: track,
                onExpandFullScreen: () {
                  Navigator.pop(context);
                  context.push('/lyrics');
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
