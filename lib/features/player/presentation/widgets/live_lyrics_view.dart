import 'dart:io';
import 'package:material_ui/material_ui.dart';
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
    this.onExpandFullScreen,
  });

  final UiTrack track;
  final bool isFullScreen;
  final VoidCallback? onExpandFullScreen;

  @override
  ConsumerState<LiveLyricsView> createState() => _LiveLyricsViewState();
}

class _LiveLyricsViewState extends ConsumerState<LiveLyricsView> {
  final ScrollController _scrollController = ScrollController();
  bool _isManualScrolling = false;
  bool _autoFetchTriggered = false;
  int _lastActiveIndex = -1;
  int _offsetMs = 0;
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
      _autoFetchTriggered = false;
      _lastActiveIndex = -1;
      _isManualScrolling = false;
      _offsetMs = 0;
      _maybeAutoFetch();
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _maybeAutoFetch() {
    if (_autoFetchTriggered) return;
    if (Platform.environment.containsKey('FLUTTER_TEST')) return;
    final autoFetch = ref.read(settingsProvider).autoFetchLyrics;
    if (!autoFetch) return;
    _autoFetchTriggered = true;
    Future.microtask(() async {
      if (!mounted) return;
      final existing = await ref.read(
        trackLyricsProvider(widget.track.canonicalId).future,
      );
      if (!mounted || (existing != null && !existing.isEmpty)) return;
      await _fetchBestMatch();
    });
  }

  Future<void> _fetchBestMatch() async {
    await ref
        .read(lyricsSearchProvider.notifier)
        .search(
          trackId: widget.track.canonicalId,
          title: widget.track.title,
          artist: widget.track.artist,
          album: widget.track.album,
          duration: widget.track.duration,
        );
    if (!mounted) return;
    final results = ref.read(lyricsSearchProvider).results;
    if (results.isEmpty) return;
    final best = results.firstWhere(
      (r) => r.isSynced,
      orElse: () => results.first,
    );
    await ref
        .read(lyricsSearchProvider.notifier)
        .applyResult(widget.track.canonicalId, best);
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
    final ctx = _lineKeys[index].currentContext;
    if (ctx == null) return;
    final disableAnimations =
        (MediaQuery.maybeOf(context)?.disableAnimations ?? false) ||
        ref.read(settingsProvider).reducedMotion;
    Scrollable.ensureVisible(
      ctx,
      alignment: 0.38,
      duration: disableAnimations
          ? Duration.zero
          : const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final lyricsAsync = ref.watch(
      trackLyricsProvider(widget.track.canonicalId),
    );
    final searchState = ref.watch(lyricsSearchProvider);
    final autoScroll = ref.watch(
      settingsProvider.select((s) => s.autoScrollLyrics),
    );

    return lyricsAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (_, _) => _buildUnavailable(context, searchState.isLoading),
      data: (data) {
        if (data == null || data.isEmpty) {
          return _buildUnavailable(context, searchState.isLoading);
        }

        final lines = data.parseLines();
        if (lines.isEmpty) {
          return _buildUnavailable(context, searchState.isLoading);
        }

        while (_lineKeys.length < lines.length) {
          _lineKeys.add(GlobalKey());
        }

        final isSynced = data.hasSynced;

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
                      offsetMs: _offsetMs,
                      onChanged: (next) =>
                          setState(() => _offsetMs = next.clamp(-5000, 5000)),
                    ),
                    _LyricStepControls(
                      lines: lines,
                      offsetMs: _offsetMs,
                      onSeekToLine: (idx) {
                        setState(() => _isManualScrolling = false);
                        final targetMs =
                            (lines[idx].timestamp.inMilliseconds - _offsetMs)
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
            Expanded(
              child: Stack(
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
                      offsetMs: _offsetMs,
                      lastActiveIndex: _lastActiveIndex,
                      onActiveIndexChanged: (idx) {
                        _lastActiveIndex = idx;
                        if (autoScroll && !_isManualScrolling) {
                          WidgetsBinding.instance.addPostFrameCallback(
                            (_) => _scrollToLine(idx),
                          );
                        }
                      },
                      onTapLine: (line) {
                        if (!isSynced) return;
                        setState(() => _isManualScrolling = false);
                        final targetMs =
                            (line.timestamp.inMilliseconds - _offsetMs).clamp(
                              0,
                              1 << 30,
                            );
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
                        onPressed: () {
                          setState(() => _isManualScrolling = false);
                          final pos = ref.read(playerProvider).position;
                          final idx = _findActiveIndex(lines, pos);
                          _scrollToLine(idx);
                        },
                      ),
                    ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildUnavailable(BuildContext context, bool isLoading) {
    final theme = Theme.of(context);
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
