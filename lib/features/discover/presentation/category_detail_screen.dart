import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../shared/widgets/empty_state_view.dart';
import '../../../shared/widgets/sonora_buttons.dart';
import '../../../shared/widgets/sonora_skeleton.dart';
import '../../../shared/widgets/track_options_sheet.dart';
import '../../../shared/widgets/track_tile.dart';
import '../../player/domain/ui_track.dart';
import '../../player/presentation/player_state.dart';
import '../../streaming/presentation/streaming_providers.dart';

/// Displays real online tracks and radio playback for a music genre/category.
class CategoryDetailScreen extends ConsumerStatefulWidget {
  const CategoryDetailScreen({super.key, required this.categoryName});

  final String categoryName;

  @override
  ConsumerState<CategoryDetailScreen> createState() =>
      _CategoryDetailScreenState();
}

class _CategoryDetailScreenState extends ConsumerState<CategoryDetailScreen> {
  List<UiTrack> _tracks = const [];
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (!Platform.environment.containsKey('FLUTTER_TEST')) {
      Future.microtask(_load);
    } else {
      _isLoading = false;
    }
  }

  Future<void> _load() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final repo = ref.read(unifiedCatalogRepositoryProvider);
      final res = await repo.searchTracks(
        '${widget.categoryName} official music',
        limit: 20,
      );
      if (!mounted) return;
      setState(() {
        _tracks = res.tracks.map((t) => t.toUiTrack()).toList();
        _isLoading = false;
        if (_tracks.isEmpty && res.hasErrors) {
          _error = res.providerErrors.values.first;
        }
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _error = 'Unable to load ${widget.categoryName} tracks.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final currentTrackId = ref.watch(
      playerProvider.select((s) => s.track?.canonicalId),
    );
    final isPlaying = ref.watch(playerProvider.select((s) => s.isPlaying));

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.categoryName),
        actions: [
          if (_tracks.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: SonoraPillButton(
                label: 'Play all',
                icon: Icons.play_arrow_rounded,
                isSecondary: true,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 7,
                ),
                onPressed: () => ref
                    .read(playerProvider.notifier)
                    .playTrack(_tracks.first, queue: _tracks),
              ),
            ),
        ],
      ),
      body: _isLoading
          ? const TrackListSkeleton(itemCount: 6)
          : _error != null && _tracks.isEmpty
          ? EmptyStateView(
              icon: Icons.wifi_off_rounded,
              title: '${widget.categoryName} unavailable',
              message: _error!,
              actionLabel: 'Retry',
              onAction: _load,
            )
          : _tracks.isEmpty
          ? EmptyStateView(
              icon: Icons.music_note_rounded,
              title: 'No ${widget.categoryName} tracks found',
              message: 'Pull or tap retry to search again.',
              actionLabel: 'Retry',
              onAction: _load,
            )
          : ListView.builder(
              padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
              itemCount: _tracks.length,
              itemBuilder: (context, index) {
                final track = _tracks[index];
                return TrackTile(
                  track: track,
                  isPlaying: currentTrackId == track.canonicalId && isPlaying,
                  onTap: () => ref
                      .read(playerProvider.notifier)
                      .playTrack(track, queue: _tracks),
                  onMoreOptions: () => showTrackOptionsSheet(
                    context,
                    ref,
                    track,
                    queue: _tracks,
                  ),
                );
              },
            ),
      floatingActionButton: _tracks.isEmpty
          ? null
          : FloatingActionButton.extended(
              onPressed: () {
                final shuffled = List<UiTrack>.from(_tracks)..shuffle();
                ref
                    .read(playerProvider.notifier)
                    .playTrack(shuffled.first, queue: shuffled);
              },
              backgroundColor: theme.colorScheme.primary,
              foregroundColor: theme.colorScheme.onPrimary,
              icon: const Icon(Icons.shuffle_rounded),
              label: const Text('Shuffle'),
            ),
    );
  }
}
