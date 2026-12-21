import 'package:material_ui/material_ui.dart';
import '../../../../core/utils/platform_env.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../shared/widgets/sonora_buttons.dart';
import '../../../metadata/domain/models/lyrics_model.dart';
import '../../../metadata/presentation/metadata_providers.dart';
import '../../../settings/presentation/settings_providers.dart';
import '../../domain/ui_track.dart';
import '../player_state.dart';

/// Spotify-style synchronized live lyrics view powered by LRCLIB.
///
/// Never invents timestamps: uses real LRC timestamps when available, falls back
/// to static plain lyrics when unsynced, and shows a clear unavailable state.
class LiveLyricsView extends ConsumerStatefulWidget {
  const LiveLyricsView({
    super.key,
    required this.track,
    this.isFullScreen = false,
    this.isInline = false,
    this.onExpandFullScreen,
  });

  final UiTrack track;
  final bool isFullScreen;
  final bool isInline;
  final VoidCallback? onExpandFullScreen;

  @override
  ConsumerState<LiveLyricsView> createState() => _LiveLyricsViewState();
}

class _LiveLyricsViewState extends ConsumerState<LiveLyricsView> {
  final ScrollController _scrollController = ScrollController();
  bool _isManualScrolling = false;
  String? _autoFetchedTrackId;
  bool _isFetchingLyrics = false;
  int _fetchSeq = 0;
  int _lastActiveIndex = -1;
  bool _didInitialScroll = false;
  final List<GlobalKey> _lineKeys = [];

  @override
  void initState() {
    super.initState();
    _maybeAutoFetch();
  }

  @override
  void didUpdateWidget(covariant LiveLyricsView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.track.canonicalId != widget.track.canonicalId) {
      _autoFetchedTrackId = null;
      _isFetchingLyrics = false;
      _fetchSeq++;
      _lastActiveIndex = -1;
      _didInitialScroll = false;
      _isManualScrolling = false;
      _maybeAutoFetch();
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _maybeAutoFetch() {
    final targetTrackId = widget.track.canonicalId;
    if (_autoFetchedTrackId == targetTrackId) return;
    if (isFlutterTest) return;
    final autoFetch = ref.read(settingsProvider).autoFetchLyrics;
    if (!autoFetch) return;
    _autoFetchedTrackId = targetTrackId;
    final seq = ++_fetchSeq;
    Future.microtask(() async {
      if (!mounted || widget.track.canonicalId != targetTrackId) return;
      final repo = ref.read(metadataRepositoryProvider);
      final existing = await repo.getCachedLyrics(targetTrackId);
      if (!mounted ||
          seq != _fetchSeq ||
          widget.track.canonicalId != targetTrackId) {
        return;
      }
      if (existing != null && existing.isTerminalCached) return;
      await _fetchBestMatch(targetTrackId: targetTrackId, seq: seq);
    });
  }

  Future<void> _fetchBestMatch({String? targetTrackId, int? seq}) async {
    final track = widget.track;
    final trackId = targetTrackId ?? track.canonicalId;
    final activeSeq = seq ?? ++_fetchSeq;
    if (mounted) {
      setState(() => _isFetchingLyrics = true);
    }
    try {
      final repo = ref.read(metadataRepositoryProvider);
      final resolved = await repo.resolveLyricsForTrack(
        trackId: trackId,
        title: track.title,
        artist: track.artist,
        album: track.album,
        duration: track.duration,
        forceRefresh: targetTrackId == null,
      );
      if (!mounted ||
          activeSeq != _fetchSeq ||
          widget.track.canonicalId != trackId) {
        return;
      }
      if (resolved != null && !resolved.isEmpty) {
        ref.invalidate(trackLyricsProvider(trackId));
      }
    } catch (_) {
      // Errors fall back cleanly to unavailable state without blocking playback.
    } finally {
      if (mounted &&
          activeSeq == _fetchSeq &&
          widget.track.canonicalId == trackId) {
        setState(() => _isFetchingLyrics = false);
      }
    }
  }

  int _findActiveIndex(List<LrcLyricLine> lines, Duration position) {
    if (lines.isEmpty) return -1;
    int low = 0;
    int high = lines.length - 1;
    int active = 0;
    while (low <= high) {
      final mid = (low + high) >> 1;
      if (lines[mid].timestamp <= position) {
        active = mid;
        low = mid + 1;
      } else {
        high = mid - 1;
      }
    }
    return active;
  }

  void _scrollToLine(int index) {
    if (!mounted || index < 0 || index >= _lineKeys.length) return;
    final disableAnimations =
        (MediaQuery.maybeOf(context)?.disableAnimations ?? false) ||
        ref.read(settingsProvider).reducedMotion;
    final duration = disableAnimations
        ? Duration.zero
        : const Duration(milliseconds: 300);

    final ctx = _lineKeys[index].currentContext;
    if (ctx != null) {
      Scrollable.ensureVisible(
        ctx,
        alignment: 0.38,
        duration: duration,
        curve: Curves.easeOutCubic,
      );
      return;
    }

    // Off-screen item (e.g. after seeking far ahead or reopening mid-song):
    // jump/animate near the estimated position first, then refine once built.
    if (_scrollController.hasClients) {
      final pos = _scrollController.position;
      final estimatedOffset = (index * 56.0 - pos.viewportDimension * 0.35)
          .clamp(0.0, pos.maxScrollExtent);
      if (disableAnimations) {
        _scrollController.jumpTo(estimatedOffset);
      } else {
        _scrollController.animateTo(
          estimatedOffset,
          duration: duration,
          curve: Curves.easeOutCubic,
        );
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || index >= _lineKeys.length) return;
        final builtCtx = _lineKeys[index].currentContext;
        if (builtCtx != null) {
          Scrollable.ensureVisible(
            builtCtx,
            alignment: 0.38,
            duration: Duration.zero,
          );
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final trackId = widget.track.canonicalId;
    final lyricsAsync = ref.watch(trackLyricsProvider(trackId));
    final syncCached = ref
        .read(metadataRepositoryProvider)
        .getCachedLyricsSync(trackId);
    final offsetMs = ref.watch(
      lyricsOffsetProvider.select((m) => m[trackId] ?? 0),
    );
    final autoScroll = ref.watch(
      settingsProvider.select((s) => s.autoScrollLyrics),
    );

    Widget buildLyricsContent(TrackLyricsData? data) {
      if (data != null && data.isInstrumental) {
        return _buildInstrumental(context);
      }
      if (data == null || data.isEmpty) {
        return _buildUnavailable(context, _isFetchingLyrics);
      }

      final lines = data.parseLines();
      if (lines.isEmpty) {
        return _buildUnavailable(context, _isFetchingLyrics);
      }

      final isSynced = data.hasSynced;

      if (widget.isInline) {
        return _FloatingThreeLineLyrics(
          trackId: trackId,
          lines: lines,
          isSynced: isSynced,
          offsetMs: offsetMs,
          findActiveIndex: _findActiveIndex,
          onTapLine: (line) {
            if (!isSynced) return;
            final targetMs = (line.timestamp.inMilliseconds - offsetMs).clamp(
              0,
              1 << 30,
            );
            ref
                .read(playerProvider.notifier)
                .seekTo(Duration(milliseconds: targetMs));
          },
        );
      }

      while (_lineKeys.length < lines.length) {
        _lineKeys.add(GlobalKey());
      }

      final lyricsStack = Stack(
        children: [
          NotificationListener<ScrollNotification>(
            onNotification: (notification) {
              if (notification is ScrollStartNotification &&
                  notification.dragDetails != null) {
                if (!_isManualScrolling) {
                  setState(() => _isManualScrolling = true);
                }
              }
              return false;
            },
            child: _LyricsLineList(
              lines: lines,
              isSynced: isSynced,
              lineKeys: _lineKeys,
              scrollController: _scrollController,
              autoScroll: autoScroll && !_isManualScrolling,
              findActiveIndex: _findActiveIndex,
              offsetMs: offsetMs,
              lastActiveIndex: _lastActiveIndex,
              onActiveIndexChanged: (idx) {
                _lastActiveIndex = idx;
                if (autoScroll && !_isManualScrolling) {
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    _didInitialScroll = true;
                    _scrollToLine(idx);
                  });
                }
              },
              onTapLine: (line) {
                if (!isSynced) return;
                setState(() => _isManualScrolling = false);
                final targetMs = (line.timestamp.inMilliseconds - offsetMs)
                    .clamp(0, 1 << 30);
                ref
                    .read(playerProvider.notifier)
                    .seekTo(Duration(milliseconds: targetMs));
              },
            ),
          ),
          if (isSynced && _isManualScrolling)
            Positioned(
              right: 16,
              bottom: 16,
              child: SonoraPillButton(
                label: 'Sync',
                icon: Icons.my_location_rounded,
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 12,
                ),
                onPressed: () {
                  setState(() => _isManualScrolling = false);
                  final pos = ref.read(playerProvider).position;
                  final effective = Duration(
                    milliseconds: (pos.inMilliseconds + offsetMs).clamp(
                      0,
                      1 << 30,
                    ),
                  );
                  final idx = _findActiveIndex(lines, effective);
                  _scrollToLine(idx);
                },
              ),
            ),
        ],
      );

      if (!_didInitialScroll && isSynced && autoScroll) {
        _didInitialScroll = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          final pos = ref.read(playerProvider).position;
          final effective = Duration(
            milliseconds: (pos.inMilliseconds + offsetMs).clamp(0, 1 << 30),
          );
          final idx = _findActiveIndex(lines, effective);
          _lastActiveIndex = idx;
          _scrollToLine(idx);
        });
      }

      return Column(
        children: [
          // Header controls bar
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: 6,
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.primary.withValues(alpha: 0.14),
                    borderRadius: AppSpacing.roundedFull,
                  ),
                  child: Text(
                    isSynced ? 'Synced Lyrics' : 'Static Lyrics',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.primary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const Spacer(),
                if (isSynced) ...[
                  _OffsetControls(
                    offsetMs: offsetMs,
                    onChanged: (next) => ref
                        .read(lyricsOffsetProvider.notifier)
                        .setOffset(trackId, next),
                  ),
                  _LyricStepControls(
                    lines: lines,
                    offsetMs: offsetMs,
                    onSeekToLine: (idx) {
                      setState(() => _isManualScrolling = false);
                      final targetMs =
                          (lines[idx].timestamp.inMilliseconds - offsetMs)
                              .clamp(0, 1 << 30);
                      ref
                          .read(playerProvider.notifier)
                          .seekTo(Duration(milliseconds: targetMs));
                      _scrollToLine(idx);
                    },
                  ),
                ],
                if (!widget.isFullScreen && widget.onExpandFullScreen != null)
                  IconButton(
                    tooltip: 'Full screen lyrics',
                    icon: const Icon(Icons.open_in_full_rounded, size: 18),
                    onPressed: widget.onExpandFullScreen,
                  ),
              ],
            ),
          ),
          Expanded(child: lyricsStack),
        ],
      );
    }

    return lyricsAsync.when(
      loading: () {
        if (syncCached != null) {
          return buildLyricsContent(syncCached);
        }
        return widget.isInline
            ? _buildInlineLoading(context)
            : const Center(child: CircularProgressIndicator());
      },
      error: (_, _) => _buildUnavailable(context, _isFetchingLyrics),
      data: buildLyricsContent,
    );
  }

  Widget _buildInlineLoading(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 14,
            height: 14,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: theme.colorScheme.primary,
            ),
          ),
          const SizedBox(width: 8),
          Text(
            'Loading lyrics...',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurface.withValues(alpha: 0.65),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInstrumental(BuildContext context) {
    final theme = Theme.of(context);
    if (widget.isInline) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.music_note_rounded,
                size: 18,
                color: theme.colorScheme.primary.withValues(alpha: 0.8),
              ),
              const SizedBox(width: 8),
              Text(
                'Instrumental track',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.72),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Center(
      child: Padding(
        padding: AppSpacing.insetsLg,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.music_note_rounded,
              size: 46,
              color: theme.colorScheme.primary.withValues(alpha: 0.75),
            ),
            const SizedBox(height: 12),
            Text(
              'Instrumental',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'This track is marked instrumental and has no vocal lyrics.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.65),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildUnavailable(BuildContext context, bool isLoading) {
    final theme = Theme.of(context);
    if (widget.isInline) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.lyrics_outlined,
                  size: 18,
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
                ),
                const SizedBox(width: 8),
                Text(
                  isLoading ? 'Searching LRCLIB...' : 'Lyrics unavailable',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.65),
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (!isLoading) ...[
                  const SizedBox(width: 10),
                  TextButton.icon(
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                    ),
                    icon: const Icon(Icons.search_rounded, size: 15),
                    label: const Text('Find'),
                    onPressed: _fetchBestMatch,
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    }

    return Center(
      child: Padding(
        padding: AppSpacing.insetsLg,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.lyrics_outlined,
              size: 44,
              color: theme.colorScheme.onSurface.withValues(alpha: 0.45),
            ),
            const SizedBox(height: 12),
            Text(
              isLoading ? 'Searching LRCLIB...' : 'Lyrics unavailable',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'No synchronized or static lyrics found for this track yet.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.65),
              ),
            ),
            const SizedBox(height: 16),
            if (isLoading)
              const CircularProgressIndicator(strokeWidth: 2)
            else
              SonoraPillButton(
                label: 'Search LRCLIB',
                icon: Icons.search_rounded,
                onPressed: _fetchBestMatch,
              ),
          ],
        ),
      ),
    );
  }
}

class _OffsetControls extends StatelessWidget {
  const _OffsetControls({required this.offsetMs, required this.onChanged});

  final int offsetMs;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final label = offsetMs == 0
        ? '0.0s'
        : '${offsetMs > 0 ? '+' : ''}${(offsetMs / 1000).toStringAsFixed(2)}s';
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: 'Delay lyrics (-0.25s)',
          icon: const Icon(Icons.remove_circle_outline_rounded, size: 18),
          visualDensity: VisualDensity.compact,
          onPressed: () => onChanged(offsetMs - 250),
        ),
        GestureDetector(
          onTap: offsetMs != 0 ? () => onChanged(0) : null,
          child: Text(
            label,
            style: Theme.of(
              context,
            ).textTheme.labelSmall?.copyWith(fontWeight: FontWeight.w700),
          ),
        ),
        IconButton(
          tooltip: 'Advance lyrics (+0.25s)',
          icon: const Icon(Icons.add_circle_outline_rounded, size: 18),
          visualDensity: VisualDensity.compact,
          onPressed: () => onChanged(offsetMs + 250),
        ),
      ],
    );
  }
}

class _LyricStepControls extends ConsumerWidget {
  const _LyricStepControls({
    required this.lines,
    required this.offsetMs,
    required this.onSeekToLine,
  });

  final List<LrcLyricLine> lines;
  final int offsetMs;
  final ValueChanged<int> onSeekToLine;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final position = ref.watch(playerProvider.select((s) => s.position));
    final effectivePos = Duration(
      milliseconds: (position.inMilliseconds + offsetMs).clamp(0, 1 << 30),
    );
    int current = 0;
    for (int i = 0; i < lines.length; i++) {
      if (effectivePos >= lines[i].timestamp) {
        current = i;
      } else {
        break;
      }
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: 'Previous lyric',
          icon: const Icon(Icons.keyboard_arrow_up_rounded, size: 22),
          visualDensity: VisualDensity.compact,
          onPressed: current > 0 ? () => onSeekToLine(current - 1) : null,
        ),
        IconButton(
          tooltip: 'Next lyric',
          icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 22),
          visualDensity: VisualDensity.compact,
          onPressed: current < lines.length - 1
              ? () => onSeekToLine(current + 1)
              : null,
        ),
      ],
    );
  }
}

/// Continuous floating three-line synchronized lyrics viewport for Now Playing.
///
/// Renders previous, current, and upcoming lyric lines in a vertical stack
/// keyed by line index so advancing playback glides lines smoothly slot-to-slot,
/// while seeking or track changes snap immediately to the exact timestamp.
class _FloatingThreeLineLyrics extends ConsumerStatefulWidget {
  const _FloatingThreeLineLyrics({
    required this.trackId,
    required this.lines,
    required this.isSynced,
    required this.offsetMs,
    required this.findActiveIndex,
    required this.onTapLine,
  });

  final String trackId;
  final List<LrcLyricLine> lines;
  final bool isSynced;
  final int offsetMs;
  final int Function(List<LrcLyricLine>, Duration) findActiveIndex;
  final ValueChanged<LrcLyricLine> onTapLine;

  @override
  ConsumerState<_FloatingThreeLineLyrics> createState() =>
      _FloatingThreeLineLyricsState();
}

class _FloatingThreeLineLyricsState
    extends ConsumerState<_FloatingThreeLineLyrics> {
  String? _lastTrackId;
  int _prevActiveIndex = -1;
  int _exitingIndex = -1;
  int _exitingDirection = 0; // -1 = exited upward, +1 = exited downward

  String _displayText(LrcLyricLine line) {
    return line.text.isEmpty ? '♪' : line.text;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final disableAnimations =
        (MediaQuery.maybeOf(context)?.disableAnimations ?? false) ||
        ref.watch(settingsProvider.select((s) => s.reducedMotion));

    final rawActiveIndex = widget.isSynced
        ? ref.watch(
            playerProvider.select(
              (s) => widget.findActiveIndex(
                widget.lines,
                Duration(
                  milliseconds: (s.position.inMilliseconds + widget.offsetMs)
                      .clamp(0, 1 << 30),
                ),
              ),
            ),
          )
        : (widget.lines.length > 1 ? 1 : 0);
    final activeIndex = rawActiveIndex.clamp(0, widget.lines.length - 1);

    final trackChanged = _lastTrackId != widget.trackId;
    final delta = activeIndex - _prevActiveIndex;
    final isStepTransition =
        !trackChanged && _prevActiveIndex != -1 && delta.abs() == 1;

    if (isStepTransition) {
      if (delta > 0 && _prevActiveIndex - 1 >= 0) {
        _exitingIndex = _prevActiveIndex - 1;
        _exitingDirection = -1;
      } else if (delta < 0 && _prevActiveIndex + 1 < widget.lines.length) {
        _exitingIndex = _prevActiveIndex + 1;
        _exitingDirection = 1;
      } else {
        _exitingIndex = -1;
      }
    } else if (trackChanged || delta.abs() > 1) {
      _exitingIndex = -1;
    }

    _lastTrackId = widget.trackId;
    _prevActiveIndex = activeIndex;

    final animDuration = (disableAnimations || !isStepTransition)
        ? Duration.zero
        : const Duration(milliseconds: 260);

    final candidates = <int>{};
    if (activeIndex - 1 >= 0) candidates.add(activeIndex - 1);
    candidates.add(activeIndex);
    if (activeIndex + 1 < widget.lines.length) candidates.add(activeIndex + 1);
    if (_exitingIndex >= 0 && _exitingIndex < widget.lines.length) {
      candidates.add(_exitingIndex);
    }

    final sortedIndices = candidates.toList()..sort();

    return SizedBox(
      height: 102,
      child: ClipRect(
        child: Stack(
          alignment: Alignment.center,
          children: [
            if (activeIndex == 0)
              const Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: 24,
                child: SizedBox.shrink(key: Key('inline_lyric_prev')),
              ),
            if (activeIndex + 1 >= widget.lines.length)
              const Positioned(
                top: 74,
                left: 0,
                right: 0,
                height: 24,
                child: SizedBox.shrink(key: Key('inline_lyric_next')),
              ),
            for (final idx in sortedIndices)
              _buildSlot(
                context: context,
                theme: theme,
                idx: idx,
                activeIndex: activeIndex,
                duration: animDuration,
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildSlot({
    required BuildContext context,
    required ThemeData theme,
    required int idx,
    required int activeIndex,
    required Duration duration,
  }) {
    final rel = idx - activeIndex;
    final line = widget.lines[idx];
    final isCurrent = rel == 0;
    final isPrev = rel == -1;
    final isNext = rel == 1;

    final double top;
    final double height;
    final double opacity;
    final double fontSize;
    final FontWeight fontWeight;
    final Key? slotKey;

    if (isCurrent) {
      top = 26;
      height = 46;
      opacity = 1.0;
      fontSize = 17.5;
      fontWeight = FontWeight.w800;
      slotKey = const Key('inline_lyric_current');
    } else if (isPrev) {
      top = 0;
      height = 24;
      opacity = 0.38;
      fontSize = 13.5;
      fontWeight = FontWeight.w500;
      slotKey = const Key('inline_lyric_prev');
    } else if (isNext) {
      top = 74;
      height = 24;
      opacity = 0.45;
      fontSize = 13.5;
      fontWeight = FontWeight.w500;
      slotKey = const Key('inline_lyric_next');
    } else {
      top = _exitingDirection < 0 ? -24 : 102;
      height = 24;
      opacity = 0.0;
      fontSize = 13.0;
      fontWeight = FontWeight.w500;
      slotKey = null;
    }

    return AnimatedPositioned(
      key: ValueKey('${widget.trackId}_$idx'),
      duration: duration,
      curve: Curves.easeOutCubic,
      top: top,
      left: 0,
      right: 0,
      height: height,
      child: AnimatedOpacity(
        duration: duration,
        curve: Curves.easeOutCubic,
        opacity: opacity,
        child: GestureDetector(
          key: slotKey,
          onTap: widget.isSynced && (isCurrent || isPrev || isNext)
              ? () => widget.onTapLine(line)
              : null,
          behavior: HitTestBehavior.opaque,
          child: Center(
            child: AnimatedDefaultTextStyle(
              duration: duration,
              curve: Curves.easeOutCubic,
              style: (theme.textTheme.titleMedium ?? const TextStyle())
                  .copyWith(
                    fontSize: fontSize,
                    height: 1.25,
                    fontWeight: fontWeight,
                    color: theme.colorScheme.onSurface,
                  ),
              child: Text(
                _displayText(line),
                maxLines: isCurrent ? 2 : 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _LyricsLineList extends ConsumerWidget {
  const _LyricsLineList({
    required this.lines,
    required this.isSynced,
    required this.lineKeys,
    required this.scrollController,
    required this.autoScroll,
    required this.findActiveIndex,
    required this.offsetMs,
    required this.lastActiveIndex,
    required this.onActiveIndexChanged,
    required this.onTapLine,
  });

  final List<LrcLyricLine> lines;
  final bool isSynced;
  final List<GlobalKey> lineKeys;
  final ScrollController scrollController;
  final bool autoScroll;
  final int Function(List<LrcLyricLine>, Duration) findActiveIndex;
  final int offsetMs;
  final int lastActiveIndex;
  final ValueChanged<int> onActiveIndexChanged;
  final ValueChanged<LrcLyricLine> onTapLine;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final activeIndex = isSynced
        ? ref.watch(
            playerProvider.select(
              (s) => findActiveIndex(
                lines,
                Duration(
                  milliseconds: (s.position.inMilliseconds + offsetMs).clamp(
                    0,
                    1 << 30,
                  ),
                ),
              ),
            ),
          )
        : -1;

    if (isSynced && activeIndex != lastActiveIndex) {
      onActiveIndexChanged(activeIndex);
    }

    return ListView.builder(
      controller: scrollController,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      itemCount: lines.length,
      itemBuilder: (context, index) {
        final line = lines[index];
        final isActive = isSynced && index == activeIndex;
        final isPast = isSynced && index < activeIndex;
        final text = line.text.isEmpty ? '♪' : line.text;

        return GestureDetector(
          key: lineKeys[index],
          onTap: () => onTapLine(line),
          behavior: HitTestBehavior.opaque,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: AnimatedDefaultTextStyle(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              style: (theme.textTheme.headlineSmall ?? const TextStyle())
                  .copyWith(
                    fontSize: isActive ? 24 : 20,
                    height: 1.35,
                    fontWeight: isActive ? FontWeight.w800 : FontWeight.w600,
                    color: isActive
                        ? theme.colorScheme.primary
                        : theme.colorScheme.onSurface.withValues(
                            alpha: isSynced ? (isPast ? 0.42 : 0.62) : 0.85,
                          ),
                  ),
              child: Text(text),
            ),
          ),
        );
      },
    );
  }
}
