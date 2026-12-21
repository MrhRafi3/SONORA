import 'dart:async';
import 'dart:math' as math;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../app/theme/app_theme.dart';
import '../../../core/services/connectivity_service.dart';
import '../../../shared/widgets/empty_state_view.dart';
import '../../../shared/widgets/mini_player.dart';
import '../../../shared/widgets/search_bar_field.dart';
import '../../../shared/widgets/sonora_artwork.dart';
import '../../../shared/widgets/sonora_buttons.dart';
import '../../../shared/widgets/sonora_glass.dart';
import '../../../shared/widgets/track_options_sheet.dart';
import '../../../shared/widgets/track_tile.dart';
import '../../player/domain/ui_track.dart';
import '../../player/presentation/player_state.dart';
import '../domain/download_models.dart';
import 'download_providers.dart';

/// Primary segmented sections of the SONORA Downloads Hub.
enum DownloadsHubTab { downloading, queue, downloaded }

/// Dedicated Downloads Hub usable both as the `/downloads` route opened from
/// Home's cloud-download icon and embedded inside [LibraryScreen].
class DownloadsScreen extends ConsumerStatefulWidget {
  const DownloadsScreen({
    super.key,
    this.standalone = false,
    this.initialTab = DownloadsHubTab.downloaded,
  });

  final bool standalone;
  final DownloadsHubTab initialTab;

  @override
  ConsumerState<DownloadsScreen> createState() => _DownloadsScreenState();
}

class _DownloadsScreenState extends ConsumerState<DownloadsScreen> {
  final TextEditingController _searchCtrl = TextEditingController();
  late DownloadsHubTab _activeTab = widget.initialTab;
  String _query = '';
  DownloadsBrowseMode _browseMode = DownloadsBrowseMode.songs;
  DownloadsSortOrder _sortOrder = DownloadsSortOrder.recentlyDownloaded;
  bool _isMultiSelect = false;
  final Set<String> _selectedIds = {};
  String? _selectedArtist;
  String? _selectedAlbumKey;

  List<DownloadedTrackRecord>? _cachedCompletedSource;
  String _cachedQuery = '';
  DownloadsSortOrder? _cachedSortOrder;
  List<DownloadedTrackRecord> _cachedFiltered = const [];

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (mounted) {
        unawaited(
          ref.read(connectivityProvider.notifier).refreshAvailableStorage(),
        );
      }
    });
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  List<DownloadedTrackRecord> _filterAndSort(
    List<DownloadedTrackRecord> items,
  ) {
    if (identical(_cachedCompletedSource, items) &&
        _cachedQuery == _query &&
        _cachedSortOrder == _sortOrder) {
      return _cachedFiltered;
    }

    final q = _query.trim().toLowerCase();
    final filtered = q.isEmpty
        ? List<DownloadedTrackRecord>.from(items)
        : items
              .where(
                (r) =>
                    r.title.toLowerCase().contains(q) ||
                    r.artist.toLowerCase().contains(q) ||
                    r.album.toLowerCase().contains(q),
              )
              .toList();

    filtered.sort((a, b) {
      return switch (_sortOrder) {
        DownloadsSortOrder.recentlyDownloaded =>
          (b.downloadedAt ?? b.updatedAt).compareTo(
            a.downloadedAt ?? a.updatedAt,
          ),
        DownloadsSortOrder.title => a.title.toLowerCase().compareTo(
          b.title.toLowerCase(),
        ),
        DownloadsSortOrder.artist => a.artist.toLowerCase().compareTo(
          b.artist.toLowerCase(),
        ),
        DownloadsSortOrder.downloadDate =>
          (a.downloadedAt ?? a.createdAt).compareTo(
            b.downloadedAt ?? b.createdAt,
          ),
      };
    });

    _cachedCompletedSource = items;
    _cachedQuery = _query;
    _cachedSortOrder = _sortOrder;
    _cachedFiltered = List.unmodifiable(filtered);
    return _cachedFiltered;
  }

  Future<void> _confirmAndDeleteSelected() async {
    final count = _selectedIds.length;
    if (count == 0) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Remove $count ${count == 1 ? 'download' : 'downloads'}?'),
        content: const Text(
          'Downloaded audio files will be deleted from offline storage. Your playlists and liked songs remain intact.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final toDelete = _selectedIds.toList();
    await ref.read(downloadsProvider.notifier).deleteDownloads(toDelete);
    if (!mounted) return;
    setState(() {
      _selectedIds.clear();
      _isMultiSelect = false;
    });
  }

  Future<void> _confirmClearCompleted() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Clear all downloads?'),
        content: const Text(
          'All completed offline tracks will be deleted from this device. Active downloads and partial files are protected.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Clear All'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await ref.read(downloadsProvider.notifier).clearCompletedDownloads();
    if (!mounted) return;
    unawaited(
      ref.read(connectivityProvider.notifier).refreshAvailableStorage(),
    );
  }

  Future<void> _confirmClearTemp() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Clear temporary files?'),
        content: const Text(
          'Unused partial files will be removed. Active and paused downloads are protected.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Clear'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final removed = await ref.read(downloadsProvider.notifier).clearTempFiles();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          removed == 0
              ? 'No unused temporary files found'
              : 'Removed $removed temporary ${removed == 1 ? 'file' : 'files'}',
        ),
      ),
    );
  }

  Future<void> _confirmClearQueue(int count) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Clear pending queue?'),
        content: Text(
          'Remove $count pending ${count == 1 ? 'track' : 'tracks'} from the queue? Active downloads will continue.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Clear Queue'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await ref.read(downloadsProvider.notifier).clearPendingQueue();
  }

  void _playAll(List<DownloadedTrackRecord> records, {bool shuffle = false}) {
    if (records.isEmpty) return;
    final tracks = records.map((r) => r.toUiTrack()).toList();
    if (shuffle && tracks.length > 1) {
      tracks.shuffle(math.Random());
    }
    ref.read(playerProvider.notifier).playTrack(tracks.first, queue: tracks);
  }

  void _toggleSelection(String id) {
    setState(() {
      if (!_selectedIds.add(id)) {
        _selectedIds.remove(id);
      }
      if (_selectedIds.isEmpty) {
        _isMultiSelect = false;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final hasCompleted = ref.watch(
      downloadsProvider.select((s) => s.completedRecords.isNotEmpty),
    );
    final hasActiveTrack = ref.watch(
      playerProvider.select((s) => s.track != null),
    );
    final currentTrackId = ref.watch(
      playerProvider.select((s) => s.track?.canonicalId),
    );
    final isPlaying = ref.watch(playerProvider.select((s) => s.isPlaying));

    final body = (_selectedArtist != null || _selectedAlbumKey != null)
        ? Consumer(
            builder: (context, ref, _) {
              final allCompleted = ref.watch(completedDownloadsProvider);
              if (_selectedArtist != null) {
                return _buildCollectionDrilldown(
                  context: context,
                  title: _selectedArtist!,
                  subtitle: 'Downloaded Artist',
                  records: allCompleted
                      .where((r) => r.artist == _selectedArtist)
                      .toList(),
                  currentTrackId: currentTrackId,
                  isPlaying: isPlaying,
                  onBack: () => setState(() => _selectedArtist = null),
                );
              }
              return _buildAlbumDrilldown(
                context: context,
                albumKey: _selectedAlbumKey!,
                allCompleted: allCompleted,
                currentTrackId: currentTrackId,
                isPlaying: isPlaying,
              );
            },
          )
        : _buildHubContent(
            context: context,
            currentTrackId: currentTrackId,
            isPlaying: isPlaying,
          );

    if (!widget.standalone) {
      return body;
    }

    final router = GoRouter.maybeOf(context);
    final canPop = router != null ? router.canPop() : Navigator.canPop(context);
    return Scaffold(
      appBar: AppBar(
        leading: canPop
            ? null
            : IconButton(
                tooltip: 'Go to Home',
                icon: const Icon(Icons.home_outlined),
                onPressed: () {
                  ref
                      .read(connectivityProvider.notifier)
                      .dismissBackOnlineBanner();
                  GoRouter.maybeOf(context)?.go('/');
                },
              ),
        title: const Text('Downloads'),
        actions: [
          if (hasCompleted && !_isMultiSelect)
            IconButton(
              tooltip: 'Clear completed downloads',
              icon: const Icon(Icons.delete_sweep_outlined),
              onPressed: _confirmClearCompleted,
            ),
        ],
      ),
      body: SafeArea(
        child: Stack(
          children: [
            Padding(
              padding: EdgeInsets.only(bottom: hasActiveTrack ? 80 : 0),
              child: body,
            ),
            if (hasActiveTrack)
              const Positioned(
                left: 0,
                right: 0,
                bottom: 8,
                child: MiniPlayer(),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildHubContent({
    required BuildContext context,
    required String? currentTrackId,
    required bool isPlaying,
  }) {
    final bottomPadding = widget.standalone ? 32.0 : 172.0;

    return CustomScrollView(
      slivers: [
        const SliverToBoxAdapter(child: _ConnectivityBanner()),
        SliverToBoxAdapter(
          child: _StorageOverviewCard(
            onClearTemp: _confirmClearTemp,
            onClearAll: _confirmClearCompleted,
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              AppSpacing.xs,
              AppSpacing.md,
              AppSpacing.sm,
            ),
            child: Consumer(
              builder: (context, ref, _) {
                final downloadingCount = ref.watch(
                  downloadsProvider.select(
                    (s) => s.downloadingRecords.length + s.failedRecords.length,
                  ),
                );
                final queueCount = ref.watch(
                  downloadsProvider.select((s) => s.queuedRecords.length),
                );
                final downloadedCount = ref.watch(
                  downloadsProvider.select((s) => s.completedRecords.length),
                );
                return _HubSegmentedTabs(
                  activeTab: _activeTab,
                  downloadingCount: downloadingCount,
                  queueCount: queueCount,
                  downloadedCount: downloadedCount,
                  onSelect: (tab) => setState(() {
                    _activeTab = tab;
                    _isMultiSelect = false;
                    _selectedIds.clear();
                  }),
                );
              },
            ),
          ),
        ),
        switch (_activeTab) {
          DownloadsHubTab.downloading => _ScopedSliver(
            builder: (context, ref) {
              final downloading = ref.watch(
                downloadsProvider.select((s) => s.downloadingRecords),
              );
              final failed = ref.watch(
                downloadsProvider.select((s) => s.failedRecords),
              );
              return _buildDownloadingTabSlivers(
                context: context,
                downloading: downloading,
                failed: failed,
                bottomPadding: bottomPadding,
              );
            },
          ),
          DownloadsHubTab.queue => _ScopedSliver(
            builder: (context, ref) {
              final queued = ref.watch(
                downloadsProvider.select((s) => s.queuedRecords),
              );
              return _buildQueueTabSlivers(
                context: context,
                queued: queued,
                bottomPadding: bottomPadding,
              );
            },
          ),
          DownloadsHubTab.downloaded => _ScopedSliver(
            builder: (context, ref) {
              final allCompleted = ref.watch(completedDownloadsProvider);
              final isOnline = ref.watch(
                connectivityProvider.select((c) => c.isOnline),
              );
              final completed = _filterAndSort(allCompleted);
              return _buildDownloadedTabSlivers(
                context: context,
                hasAnyCompleted: allCompleted.isNotEmpty,
                isOnline: isOnline,
                completed: completed,
                currentTrackId: currentTrackId,
                isPlaying: isPlaying,
                bottomPadding: bottomPadding,
              );
            },
          ),
        },
      ],
    );
  }

  List<Widget> _buildDownloadingTabSlivers({
    required BuildContext context,
    required List<DownloadedTrackRecord> downloading,
    required List<DownloadedTrackRecord> failed,
    required double bottomPadding,
  }) {
    final theme = Theme.of(context);
    if (downloading.isEmpty && failed.isEmpty) {
      return [
        SliverFillRemaining(
          hasScrollBody: false,
          child: Padding(
            padding: EdgeInsets.only(bottom: bottomPadding * 0.5),
            child: const EmptyStateView(
              icon: Icons.downloading_rounded,
              title: 'No active downloads',
              message:
                  'Tracks currently downloading or paused will appear here with live progress.',
            ),
          ),
        ),
      ];
    }

    return [
      if (downloading.isNotEmpty) ...[
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              AppSpacing.xs,
              AppSpacing.xs,
              4,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Active Downloads (${downloading.length})',
                    style: theme.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: theme.colorScheme.primary,
                    ),
                  ),
                ),
                if (downloading.any((r) => r.status.isActive))
                  TextButton(
                    onPressed: () => ref
                        .read(downloadsProvider.notifier)
                        .pauseAllDownloads(),
                    child: const Text('Pause All'),
                  ),
                if (downloading.any((r) => r.status == DownloadStatus.paused))
                  TextButton(
                    onPressed: () => ref
                        .read(downloadsProvider.notifier)
                        .resumeAllDownloads(),
                    child: const Text('Resume All'),
                  ),
              ],
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
          sliver: SliverList.separated(
            itemCount: downloading.length,
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (context, index) =>
                _ActiveDownloadCard(record: downloading[index]),
          ),
        ),
      ],
      if (failed.isNotEmpty) ...[
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              AppSpacing.md,
              AppSpacing.xs,
              4,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Failed (${failed.length})',
                    style: theme.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: theme.colorScheme.error,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () => ref
                      .read(downloadsProvider.notifier)
                      .retryAllFailedDownloads(),
                  child: const Text('Retry All'),
                ),
              ],
            ),
          ),
        ),
        SliverPadding(
          padding: EdgeInsets.fromLTRB(
            AppSpacing.md,
            0,
            AppSpacing.md,
            bottomPadding,
          ),
          sliver: SliverList.separated(
            itemCount: failed.length,
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (context, index) =>
                _FailedDownloadCard(record: failed[index]),
          ),
        ),
      ] else
        SliverToBoxAdapter(child: SizedBox(height: bottomPadding)),
    ];
  }

  List<Widget> _buildQueueTabSlivers({
    required BuildContext context,
    required List<DownloadedTrackRecord> queued,
    required double bottomPadding,
  }) {
    final theme = Theme.of(context);
    if (queued.isEmpty) {
      return [
        SliverFillRemaining(
          hasScrollBody: false,
          child: Padding(
            padding: EdgeInsets.only(bottom: bottomPadding * 0.5),
            child: const EmptyStateView(
              icon: Icons.queue_music_rounded,
              title: 'Queue is empty',
              message:
                  'Pending downloads wait here in order until an active transfer finishes.',
            ),
          ),
        ),
      ];
    }

    return [
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.xs,
            AppSpacing.xs,
            4,
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Pending Queue (${queued.length})',
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.8),
                  ),
                ),
              ),
              TextButton(
                onPressed: () => _confirmClearQueue(queued.length),
                child: const Text('Clear Queue'),
              ),
            ],
          ),
        ),
      ),
      SliverPadding(
        padding: EdgeInsets.fromLTRB(
          AppSpacing.md,
          0,
          AppSpacing.md,
          bottomPadding,
        ),
        sliver: SliverList.separated(
          itemCount: queued.length,
          separatorBuilder: (_, _) => const SizedBox(height: 8),
          itemBuilder: (context, index) => _QueuedDownloadCard(
            position: index + 1,
            record: queued[index],
            canPromote: index > 0,
          ),
        ),
      ),
    ];
  }

  List<Widget> _buildDownloadedTabSlivers({
    required BuildContext context,
    required bool hasAnyCompleted,
    required bool isOnline,
    required List<DownloadedTrackRecord> completed,
    required String? currentTrackId,
    required bool isPlaying,
    required double bottomPadding,
  }) {
    final theme = Theme.of(context);
    if (!hasAnyCompleted) {
      return [
        SliverFillRemaining(
          hasScrollBody: false,
          child: Padding(
            padding: EdgeInsets.only(bottom: bottomPadding * 0.5),
            child: EmptyStateView(
              icon: Icons.download_for_offline_outlined,
              title: 'No downloads yet',
              message:
                  'Download songs from YouTube Music, Audius, or Archive.org to listen offline with synced lyrics.',
              actionLabel: isOnline ? 'Browse Home' : null,
              onAction: isOnline
                  ? () => GoRouter.maybeOf(context)?.go('/')
                  : null,
            ),
          ),
        ),
      ];
    }

    return [
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.xs,
            AppSpacing.md,
            AppSpacing.xs,
          ),
          child: Row(
            children: [
              Expanded(
                child: SonoraPillButton(
                  label: 'Play All',
                  icon: Icons.play_arrow_rounded,
                  onPressed: completed.isEmpty
                      ? null
                      : () => _playAll(completed),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: SonoraPillButton(
                  label: 'Shuffle',
                  icon: Icons.shuffle_rounded,
                  isSecondary: true,
                  onPressed: completed.isEmpty
                      ? null
                      : () => _playAll(completed, shuffle: true),
                ),
              ),
              const SizedBox(width: 4),
              IconButton(
                tooltip: _isMultiSelect ? 'Exit selection' : 'Select multiple',
                icon: Icon(
                  _isMultiSelect
                      ? Icons.close_rounded
                      : Icons.checklist_rounded,
                  size: 21,
                ),
                onPressed: () {
                  setState(() {
                    _isMultiSelect = !_isMultiSelect;
                    _selectedIds.clear();
                  });
                },
              ),
            ],
          ),
        ),
      ),
      if (_isMultiSelect)
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              0,
              AppSpacing.md,
              AppSpacing.xs,
            ),
            child: Row(
              children: [
                Text(
                  '${_selectedIds.length} selected',
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Spacer(),
                TextButton(
                  onPressed: () {
                    setState(() {
                      if (_selectedIds.length == completed.length) {
                        _selectedIds.clear();
                      } else {
                        _selectedIds
                          ..clear()
                          ..addAll(completed.map((r) => r.trackId));
                      }
                    });
                  },
                  child: Text(
                    _selectedIds.length == completed.length
                        ? 'Deselect All'
                        : 'Select All',
                  ),
                ),
                FilledButton.icon(
                  onPressed: _selectedIds.isEmpty
                      ? null
                      : _confirmAndDeleteSelected,
                  icon: const Icon(Icons.delete_outline_rounded, size: 18),
                  label: const Text('Delete'),
                ),
              ],
            ),
          ),
        ),
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.xs,
            AppSpacing.md,
            AppSpacing.xs,
          ),
          child: SearchBarField(
            controller: _searchCtrl,
            hintText: 'Search downloaded songs...',
            onChanged: (v) => setState(() => _query = v),
            onClear: () {
              _searchCtrl.clear();
              setState(() => _query = '');
            },
          ),
        ),
      ),
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: 6,
          ),
          child: Row(
            children: [
              for (final mode in DownloadsBrowseMode.values) ...[
                ChoiceChip(
                  label: Text(_browseLabel(mode)),
                  selected: _browseMode == mode,
                  showCheckmark: false,
                  onSelected: (_) => setState(() => _browseMode = mode),
                ),
                const SizedBox(width: 8),
              ],
              const Spacer(),
              if (_browseMode == DownloadsBrowseMode.songs)
                PopupMenuButton<DownloadsSortOrder>(
                  tooltip: 'Sort downloaded songs',
                  icon: const Icon(Icons.sort_rounded, size: 20),
                  initialValue: _sortOrder,
                  onSelected: (next) => setState(() => _sortOrder = next),
                  itemBuilder: (context) => const [
                    PopupMenuItem(
                      value: DownloadsSortOrder.recentlyDownloaded,
                      child: Text('Recently Downloaded'),
                    ),
                    PopupMenuItem(
                      value: DownloadsSortOrder.title,
                      child: Text('Title (A–Z)'),
                    ),
                    PopupMenuItem(
                      value: DownloadsSortOrder.artist,
                      child: Text('Artist'),
                    ),
                    PopupMenuItem(
                      value: DownloadsSortOrder.downloadDate,
                      child: Text('Download Date (Oldest)'),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
      if (completed.isEmpty)
        const SliverFillRemaining(
          hasScrollBody: false,
          child: Center(child: Text('No matching downloaded songs.')),
        )
      else
        switch (_browseMode) {
          DownloadsBrowseMode.songs => SliverPadding(
            padding: EdgeInsets.only(bottom: bottomPadding),
            sliver: SliverList.builder(
              itemCount: completed.length,
              itemBuilder: (context, index) {
                final record = completed[index];
                final track = record.toUiTrack();
                final selected = _selectedIds.contains(record.trackId);
                return _SerialDownloadedRow(
                  serialNumber: index + 1,
                  record: record,
                  track: track,
                  isPlaying: currentTrackId == track.canonicalId && isPlaying,
                  isMultiSelect: _isMultiSelect,
                  isSelected: selected,
                  onTap: () {
                    if (_isMultiSelect) {
                      _toggleSelection(record.trackId);
                    } else {
                      ref
                          .read(playerProvider.notifier)
                          .playTrack(
                            track,
                            queue: completed.map((r) => r.toUiTrack()).toList(),
                          );
                    }
                  },
                  onLongPress: () {
                    setState(() {
                      _isMultiSelect = true;
                      _selectedIds.add(record.trackId);
                    });
                  },
                  onMoreOptions: () => showTrackOptionsSheet(
                    context,
                    ref,
                    track,
                    queue: completed.map((r) => r.toUiTrack()).toList(),
                  ),
                );
              },
            ),
          ),
          DownloadsBrowseMode.artists => _buildArtistsSliver(
            context,
            completed,
            bottomPadding,
          ),
          DownloadsBrowseMode.albums => _buildAlbumsSliver(
            context,
            completed,
            bottomPadding,
          ),
        },
    ];
  }

  Widget _buildArtistsSliver(
    BuildContext context,
    List<DownloadedTrackRecord> completed,
    double bottomPadding,
  ) {
    final grouped = <String, List<DownloadedTrackRecord>>{};
    for (final r in completed) {
      grouped.putIfAbsent(r.artist, () => []).add(r);
    }
    final artists = grouped.keys.toList()..sort();

    return SliverPadding(
      padding: EdgeInsets.only(bottom: bottomPadding),
      sliver: SliverList.builder(
        itemCount: artists.length,
        itemBuilder: (context, index) {
          final artist = artists[index];
          final tracks = grouped[artist]!;
          final art = tracks.first;
          return ListTile(
            leading: SonoraArtwork(
              size: 48,
              borderRadius: BorderRadius.circular(24),
              artworkPath: art.artworkPath,
              artworkUrl: art.artworkUrl,
            ),
            title: Text(
              artist,
              style: Theme.of(
                context,
              ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
            ),
            subtitle: Text(
              '${tracks.length} downloaded ${tracks.length == 1 ? 'song' : 'songs'}',
            ),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => setState(() => _selectedArtist = artist),
          );
        },
      ),
    );
  }

  Widget _buildAlbumsSliver(
    BuildContext context,
    List<DownloadedTrackRecord> completed,
    double bottomPadding,
  ) {
    final grouped = <String, List<DownloadedTrackRecord>>{};
    for (final r in completed) {
      final key = '${r.album}__${r.artist}';
      grouped.putIfAbsent(key, () => []).add(r);
    }
    final keys = grouped.keys.toList()..sort();

    return SliverPadding(
      padding: EdgeInsets.only(bottom: bottomPadding),
      sliver: SliverList.builder(
        itemCount: keys.length,
        itemBuilder: (context, index) {
          final key = keys[index];
          final tracks = grouped[key]!;
          final first = tracks.first;
          return ListTile(
            leading: SonoraArtwork(
              size: 48,
              borderRadius: AppSpacing.roundedSm,
              artworkPath: first.artworkPath,
              artworkUrl: first.artworkUrl,
            ),
            title: Text(
              first.album,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(
                context,
              ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
            ),
            subtitle: Text(
              '${first.artist} • ${tracks.length} ${tracks.length == 1 ? 'track' : 'tracks'}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => setState(() => _selectedAlbumKey = key),
          );
        },
      ),
    );
  }

  Widget _buildAlbumDrilldown({
    required BuildContext context,
    required String albumKey,
    required List<DownloadedTrackRecord> allCompleted,
    required String? currentTrackId,
    required bool isPlaying,
  }) {
    final matching = allCompleted
        .where((r) => '${r.album}__${r.artist}' == albumKey)
        .toList();
    final first = matching.isNotEmpty ? matching.first : null;
    return _buildCollectionDrilldown(
      context: context,
      title: first?.album ?? 'Album',
      subtitle: first?.artist ?? 'Downloaded Album',
      records: matching,
      currentTrackId: currentTrackId,
      isPlaying: isPlaying,
      onBack: () => setState(() => _selectedAlbumKey = null),
    );
  }

  Widget _buildCollectionDrilldown({
    required BuildContext context,
    required String title,
    required String subtitle,
    required List<DownloadedTrackRecord> records,
    required String? currentTrackId,
    required bool isPlaying,
    required VoidCallback onBack,
  }) {
    final queue = records.map((r) => r.toUiTrack()).toList();
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.xs,
            vertical: AppSpacing.xs,
          ),
          child: Row(
            children: [
              IconButton(
                icon: const Icon(Icons.arrow_back_rounded),
                onPressed: onBack,
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      '$subtitle • ${records.length} ${records.length == 1 ? 'song' : 'songs'}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Shuffle',
                icon: const Icon(Icons.shuffle_rounded),
                onPressed: () => _playAll(records, shuffle: true),
              ),
              IconButton(
                tooltip: 'Play All',
                icon: const Icon(Icons.play_circle_fill_rounded),
                onPressed: () => _playAll(records),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: ListView.builder(
            padding: EdgeInsets.only(bottom: widget.standalone ? 24 : 172),
            itemCount: records.length,
            itemBuilder: (context, index) {
              final record = records[index];
              final track = record.toUiTrack();
              return TrackTile(
                track: track,
                isPlaying: currentTrackId == track.canonicalId && isPlaying,
                showQuickDownload: false,
                onTap: () => ref
                    .read(playerProvider.notifier)
                    .playTrack(track, queue: queue),
                onMoreOptions: () =>
                    showTrackOptionsSheet(context, ref, track, queue: queue),
              );
            },
          ),
        ),
      ],
    );
  }

  String _browseLabel(DownloadsBrowseMode mode) => switch (mode) {
    DownloadsBrowseMode.songs => 'Songs',
    DownloadsBrowseMode.artists => 'Artists',
    DownloadsBrowseMode.albums => 'Albums',
  };
}

class _ScopedSliver extends ConsumerWidget {
  const _ScopedSliver({required this.builder});

  final List<Widget> Function(BuildContext context, WidgetRef ref) builder;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return SliverMainAxisGroup(slivers: builder(context, ref));
  }
}

class _ConnectivityBanner extends ConsumerWidget {
  const _ConnectivityBanner();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final connectivity = ref.watch(connectivityProvider);
    final theme = Theme.of(context);
    if (connectivity.hasChecked && !connectivity.isOnline) {
      return SonoraGlassContainer.card(
        margin: const EdgeInsets.fromLTRB(
          AppSpacing.md,
          AppSpacing.xs,
          AppSpacing.md,
          AppSpacing.xs,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        borderRadius: AppSpacing.roundedMd,
        tintColor: theme.colorScheme.surfaceContainerHighest.withValues(
          alpha: 0.68,
        ),
        boxShadow: const [],
        child: Row(
          children: [
            Icon(
              Icons.wifi_off_rounded,
              size: 18,
              color: theme.colorScheme.onSurface.withValues(alpha: 0.78),
            ),
            const SizedBox(width: 8),
            const Expanded(
              child: Text(
                'Offline mode • Playing downloaded music',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
      );
    }

    if (connectivity.isOnline && connectivity.showBackOnlineBanner) {
      return SonoraGlassContainer.card(
        margin: const EdgeInsets.fromLTRB(
          AppSpacing.md,
          AppSpacing.xs,
          AppSpacing.md,
          AppSpacing.xs,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        borderRadius: AppSpacing.roundedMd,
        tintColor: theme.colorScheme.primary.withValues(alpha: 0.14),
        borderColor: theme.colorScheme.primary.withValues(alpha: 0.38),
        boxShadow: const [],
        child: Row(
          children: [
            Icon(
              Icons.wifi_rounded,
              size: 18,
              color: theme.colorScheme.primary,
            ),
            const SizedBox(width: 8),
            const Expanded(
              child: Text(
                'Back online',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              ),
            ),
            TextButton(
              onPressed: () {
                ref
                    .read(connectivityProvider.notifier)
                    .dismissBackOnlineBanner();
                GoRouter.maybeOf(context)?.go('/');
              },
              child: const Text('Go to Home'),
            ),
          ],
        ),
      );
    }

    return const SizedBox.shrink();
  }
}

class _StorageOverviewCard extends ConsumerWidget {
  const _StorageOverviewCard({
    required this.onClearTemp,
    required this.onClearAll,
  });

  final VoidCallback onClearTemp;
  final VoidCallback onClearAll;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stats = ref.watch(downloadsStatsProvider);
    final availableBytes = ref.watch(
      connectivityProvider.select((c) => c.availableStorageBytes),
    );
    final isLowStorage = ref.watch(
      connectivityProvider.select((c) => c.isLowStorage),
    );
    final theme = Theme.of(context);
    final sonora = context.sonoraTheme;
    final totalPool = (availableBytes != null && availableBytes > 0)
        ? stats.totalBytes + availableBytes
        : 0;
    final usedRatio = totalPool > 0
        ? (stats.totalBytes / totalPool).clamp(0.0, 1.0)
        : 0.0;
    final showClearTemp = stats.tempBytes > 0;
    final showClearAll = stats.completedCount > 0;

    return SonoraGlassContainer.card(
      margin: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.xs,
        AppSpacing.md,
        AppSpacing.sm,
      ),
      padding: AppSpacing.insetsMd,
      borderRadius: BorderRadius.circular(20),
      tintColor: sonora.surfaceElevated.withValues(alpha: 0.78),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: theme.colorScheme.primary.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  Icons.sd_storage_outlined,
                  size: 20,
                  color: theme.colorScheme.primary,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      stats.formattedStorageSize,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      '${stats.completedCount} ${stats.completedCount == 1 ? 'song' : 'songs'} downloaded'
                      '${availableBytes != null ? ' • ${formatStorageBytes(availableBytes)} free' : ''}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurface.withValues(
                          alpha: 0.65,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: usedRatio),
              duration: const Duration(milliseconds: 350),
              curve: Curves.easeOutCubic,
              builder: (context, value, _) => LinearProgressIndicator(
                key: const Key('downloads_storage_progress'),
                value: availableBytes != null ? value : 0,
                minHeight: 6,
                backgroundColor: theme.colorScheme.onSurface.withValues(
                  alpha: 0.1,
                ),
                valueColor: AlwaysStoppedAnimation<Color>(
                  isLowStorage
                      ? theme.colorScheme.error
                      : theme.colorScheme.primary,
                ),
              ),
            ),
          ),
          if (isLowStorage) ...[
            const SizedBox(height: 8),
            Text(
              'Low device storage — clear unused downloads to avoid interrupted saves.',
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.error,
              ),
            ),
          ],
          if (showClearTemp || showClearAll) ...[
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                if (showClearTemp)
                  TextButton.icon(
                    onPressed: onClearTemp,
                    icon: const Icon(
                      Icons.cleaning_services_outlined,
                      size: 16,
                    ),
                    label: Text('Clear Temp (${stats.formattedTempSize})'),
                  ),
                if (showClearAll)
                  TextButton.icon(
                    onPressed: onClearAll,
                    icon: const Icon(Icons.delete_sweep_outlined, size: 16),
                    label: const Text('Clear All'),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _HubSegmentedTabs extends StatelessWidget {
  const _HubSegmentedTabs({
    required this.activeTab,
    required this.downloadingCount,
    required this.queueCount,
    required this.downloadedCount,
    required this.onSelect,
  });

  final DownloadsHubTab activeTab;
  final int downloadingCount;
  final int queueCount;
  final int downloadedCount;
  final ValueChanged<DownloadsHubTab> onSelect;

  @override
  Widget build(BuildContext context) {
    final sonora = context.sonoraTheme;

    return SonoraGlassContainer.card(
      padding: const EdgeInsets.all(4),
      borderRadius: BorderRadius.circular(16),
      tintColor: sonora.surfaceElevated.withValues(alpha: 0.76),
      boxShadow: const [],
      child: Row(
        children: [
          _buildSegment(
            context,
            tab: DownloadsHubTab.downloading,
            label: 'Downloading',
            count: downloadingCount,
          ),
          _buildSegment(
            context,
            tab: DownloadsHubTab.queue,
            label: 'Queue',
            count: queueCount,
          ),
          _buildSegment(
            context,
            tab: DownloadsHubTab.downloaded,
            label: 'Downloaded',
            count: downloadedCount,
          ),
        ],
      ),
    );
  }

  Widget _buildSegment(
    BuildContext context, {
    required DownloadsHubTab tab,
    required String label,
    required int count,
  }) {
    final theme = Theme.of(context);
    final selected = activeTab == tab;

    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onSelect(tab),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 6),
          decoration: BoxDecoration(
            color: selected
                ? theme.colorScheme.primary.withValues(alpha: 0.18)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: selected
                        ? theme.colorScheme.primary
                        : theme.colorScheme.onSurface.withValues(alpha: 0.68),
                  ),
                ),
              ),
              if (count > 0) ...[
                const SizedBox(width: 4),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5,
                    vertical: 1,
                  ),
                  decoration: BoxDecoration(
                    color: selected
                        ? theme.colorScheme.primary.withValues(alpha: 0.25)
                        : theme.colorScheme.onSurface.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '$count',
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: selected
                          ? theme.colorScheme.primary
                          : theme.colorScheme.onSurface.withValues(alpha: 0.72),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _SerialDownloadedRow extends StatelessWidget {
  const _SerialDownloadedRow({
    required this.serialNumber,
    required this.record,
    required this.track,
    required this.isPlaying,
    required this.isMultiSelect,
    required this.isSelected,
    required this.onTap,
    required this.onLongPress,
    required this.onMoreOptions,
  });

  final int serialNumber;
  final DownloadedTrackRecord record;
  final UiTrack track;
  final bool isPlaying;
  final bool isMultiSelect;
  final bool isSelected;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  final VoidCallback onMoreOptions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;

    return InkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: 8,
        ),
        child: Row(
          children: [
            if (isMultiSelect)
              Checkbox(value: isSelected, onChanged: (_) => onTap())
            else
              SizedBox(
                width: 28,
                child: Text(
                  serialNumber.toString().padLeft(2, '0'),
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: isPlaying
                        ? primary
                        : theme.colorScheme.onSurface.withValues(alpha: 0.45),
                    fontWeight: isPlaying ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ),
            const SizedBox(width: 8),
            SonoraArtwork(
              size: 48,
              borderRadius: AppSpacing.roundedSm,
              artworkPath: record.artworkPath,
              artworkUrl: record.artworkUrl,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    record.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: isPlaying ? FontWeight.w700 : FontWeight.w600,
                      color: isPlaying ? primary : theme.colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      Icon(
                        Icons.download_done_rounded,
                        size: 13,
                        color: primary,
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          '${record.artist} • ${record.formattedFileSize}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurface.withValues(
                              alpha: 0.62,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            if (!isMultiSelect)
              IconButton(
                tooltip: 'More options',
                icon: const Icon(Icons.more_vert_rounded, size: 20),
                color: theme.colorScheme.onSurface.withValues(alpha: 0.55),
                onPressed: onMoreOptions,
              ),
          ],
        ),
      ),
    );
  }
}

class _ActiveDownloadCard extends ConsumerWidget {
  const _ActiveDownloadCard({required this.record});

  final DownloadedTrackRecord record;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final sonora = context.sonoraTheme;
    final isPaused = record.status == DownloadStatus.paused;
    final progress = record.progress;
    final pct = progress != null ? ' • ${(progress * 100).round()}%' : '';

    return SonoraGlassContainer.card(
      padding: const EdgeInsets.all(12),
      borderRadius: BorderRadius.circular(16),
      tintColor: sonora.surfaceElevated.withValues(alpha: 0.78),
      boxShadow: const [],
      child: Row(
        children: [
          SonoraArtwork(
            size: 46,
            borderRadius: AppSpacing.roundedSm,
            artworkPath: record.artworkPath,
            artworkUrl: record.artworkUrl,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  record.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${isPaused ? 'Paused' : 'Downloading'} • ${record.formattedProgressSize}$pct',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.65),
                  ),
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(value: progress, minHeight: 4),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: isPaused ? 'Resume' : 'Pause',
            icon: Icon(
              isPaused ? Icons.play_arrow_rounded : Icons.pause_rounded,
            ),
            onPressed: () {
              final notifier = ref.read(downloadsProvider.notifier);
              if (isPaused) {
                notifier.resumeDownload(record.trackId);
              } else {
                notifier.pauseDownload(record.trackId);
              }
            },
          ),
          IconButton(
            tooltip: 'Cancel download',
            icon: const Icon(Icons.close_rounded),
            onPressed: () => ref
                .read(downloadsProvider.notifier)
                .cancelDownload(record.trackId),
          ),
        ],
      ),
    );
  }
}

class _QueuedDownloadCard extends ConsumerWidget {
  const _QueuedDownloadCard({
    required this.position,
    required this.record,
    required this.canPromote,
  });

  final int position;
  final DownloadedTrackRecord record;
  final bool canPromote;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final sonora = context.sonoraTheme;

    return SonoraGlassContainer.card(
      padding: const EdgeInsets.all(12),
      borderRadius: BorderRadius.circular(16),
      tintColor: sonora.surfaceElevated.withValues(alpha: 0.76),
      boxShadow: const [],
      child: Row(
        children: [
          SizedBox(
            width: 28,
            child: Text(
              '#$position',
              style: theme.textTheme.labelMedium?.copyWith(
                color: theme.colorScheme.primary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          SonoraArtwork(
            size: 42,
            borderRadius: AppSpacing.roundedSm,
            artworkPath: record.artworkPath,
            artworkUrl: record.artworkUrl,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  record.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  record.artist,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.62),
                  ),
                ),
              ],
            ),
          ),
          if (canPromote)
            IconButton(
              tooltip: 'Move to top',
              icon: const Icon(Icons.vertical_align_top_rounded, size: 20),
              onPressed: () => ref
                  .read(downloadsProvider.notifier)
                  .promoteQueuedTrack(record.trackId),
            ),
          IconButton(
            tooltip: 'Remove from queue',
            icon: const Icon(Icons.close_rounded, size: 20),
            onPressed: () => ref
                .read(downloadsProvider.notifier)
                .cancelDownload(record.trackId),
          ),
        ],
      ),
    );
  }
}

class _FailedDownloadCard extends ConsumerWidget {
  const _FailedDownloadCard({required this.record});

  final DownloadedTrackRecord record;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final sonora = context.sonoraTheme;

    return SonoraGlassContainer.card(
      padding: const EdgeInsets.all(12),
      borderRadius: BorderRadius.circular(16),
      tintColor: sonora.surfaceElevated.withValues(alpha: 0.78),
      borderColor: theme.colorScheme.error.withValues(alpha: 0.35),
      boxShadow: const [],
      child: Row(
        children: [
          SonoraArtwork(
            size: 46,
            borderRadius: AppSpacing.roundedSm,
            artworkPath: record.artworkPath,
            artworkUrl: record.artworkUrl,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  record.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  record.errorMessage ?? 'Download failed.',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Retry download',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: () => ref
                .read(downloadsProvider.notifier)
                .retryDownload(record.trackId),
          ),
          IconButton(
            tooltip: 'Remove',
            icon: const Icon(Icons.delete_outline_rounded),
            onPressed: () => ref
                .read(downloadsProvider.notifier)
                .deleteDownload(record.trackId),
          ),
        ],
      ),
    );
  }
}
