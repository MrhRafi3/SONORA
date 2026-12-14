import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../app/theme/app_theme.dart';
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
    return Container(
      height: MediaQuery.sizeOf(context).height * 0.78,
      decoration: BoxDecoration(
        color: context.sonoraTheme.surfaceElevated,
        borderRadius: const BorderRadius.vertical(top: AppSpacing.cornerXl),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 38,
              height: 4,
              decoration: BoxDecoration(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.2),
                borderRadius: AppSpacing.roundedFull,
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 12, 4),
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
