import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../core/services/connectivity_service.dart';
import '../../../../shared/widgets/section_header.dart';
import '../../../../shared/widgets/settings_tile.dart';
import '../../../collection/presentation/collection_providers.dart';
import '../../../downloads/domain/download_models.dart';
import '../../../downloads/presentation/download_providers.dart';
import '../../../streaming/presentation/streaming_providers.dart';
import '../settings_providers.dart';

/// Subpage for offline downloads settings, storage control, and cache management.
class LibraryStorageSettingsScreen extends ConsumerStatefulWidget {
  const LibraryStorageSettingsScreen({super.key});

  @override
  ConsumerState<LibraryStorageSettingsScreen> createState() =>
      _LibraryStorageSettingsScreenState();
}

class _LibraryStorageSettingsScreenState
    extends ConsumerState<LibraryStorageSettingsScreen> {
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

  Future<void> _showQualityPicker(DownloadQuality current) async {
    final selected = await showModalBottomSheet<DownloadQuality>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(AppSpacing.md),
              child: Text(
                'Download Quality',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              ),
            ),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: AppSpacing.md),
              child: Text(
                'Applies when a provider offers multiple audio formats. Single-stream providers save their original format.',
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            for (final q in DownloadQuality.values)
              ListTile(
                title: Text(q.label),
                subtitle: Text(
                  q == DownloadQuality.best
                      ? 'Prefer highest-fidelity file offered (e.g. FLAC when available)'
                      : 'Prefer smaller compressed files (e.g. MP3/M4A when available)',
                ),
                trailing: q == current
                    ? Icon(
                        Icons.check_rounded,
                        color: Theme.of(ctx).colorScheme.primary,
                      )
                    : null,
                onTap: () => Navigator.pop(ctx, q),
              ),
            const SizedBox(height: AppSpacing.sm),
          ],
        ),
      ),
    );
    if (selected != null && mounted) {
      ref.read(settingsProvider.notifier).setDownloadQuality(selected);
    }
  }

  Future<void> _confirmClearDownloads() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Clear completed downloads?'),
        content: const Text(
          'All downloaded offline songs will be deleted from app-private storage. Active downloads, playlists, and liked songs stay intact.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete All'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final count = await ref
        .read(downloadsProvider.notifier)
        .clearCompletedDownloads();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Removed $count downloaded ${count == 1 ? 'track' : 'tracks'}',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final collection = ref.watch(onlineCollectionProvider);
    final downloadStats = ref.watch(downloadsStatsProvider);
    final settings = ref.watch(settingsProvider);
    final connectivity = ref.watch(connectivityProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Storage & Cache')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
          children: [
            const SectionHeader(
              title: 'Offline Downloads',
              subtitle:
                  'App-private storage with synced lyrics and cached artwork',
            ),
            if (connectivity.isLowStorage)
              Container(
                margin: const EdgeInsets.fromLTRB(
                  AppSpacing.md,
                  0,
                  AppSpacing.md,
                  AppSpacing.sm,
                ),
                padding: AppSpacing.insetsMd,
                decoration: BoxDecoration(
                  color: theme.colorScheme.error.withValues(alpha: 0.14),
                  borderRadius: AppSpacing.roundedMd,
                  border: Border.all(
                    color: theme.colorScheme.error.withValues(alpha: 0.45),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.warning_amber_rounded,
                      color: theme.colorScheme.error,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Low device storage (${formatStorageBytes(connectivity.availableStorageBytes!)} free). Remove unused downloads to avoid interrupted saves.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurface,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            SettingsTile(
              title: 'Manage Downloads',
              subtitle:
                  '${downloadStats.completedCount} ${downloadStats.completedCount == 1 ? 'song' : 'songs'} • ${downloadStats.formattedStorageSize} used',
              icon: Icons.download_for_offline_outlined,
              onTap: () => context.push('/downloads'),
            ),
            SettingsTile(
              title: 'Download Quality',
              subtitle: settings.downloadQuality.label,
              icon: Icons.high_quality_outlined,
              onTap: () => _showQualityPicker(settings.downloadQuality),
            ),
            SwitchListTile(
              secondary: const Icon(Icons.wifi_rounded),
              title: const Text('Wi-Fi Only Downloads'),
              subtitle: const Text(
                'Pause or defer new downloads on cellular data',
              ),
              value: settings.wifiOnlyDownloads,
              onChanged: (value) => ref
                  .read(settingsProvider.notifier)
                  .setWifiOnlyDownloads(value),
            ),
            SettingsTile(
              title: 'Download Location',
              subtitle: connectivity.availableStorageBytes != null
                  ? 'App-private storage • ${formatStorageBytes(connectivity.availableStorageBytes!)} free'
                  : 'App-private storage • Managed by SONORA',
              icon: Icons.folder_outlined,
            ),
            SettingsTile(
              title: 'Clear Temporary Download Files',
              subtitle:
                  '${downloadStats.formattedTempSize} in unused partial downloads',
              icon: Icons.cleaning_services_outlined,
              onTap: () async {
                final removed = await ref
                    .read(downloadsProvider.notifier)
                    .clearTempFiles();
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      removed == 0
                          ? 'No unused temporary download files found'
                          : 'Removed $removed temporary download ${removed == 1 ? 'file' : 'files'}',
                    ),
                  ),
                );
              },
            ),
            SettingsTile(
              title: 'Clear Completed Downloads',
              subtitle: 'Delete all offline songs saved on this device',
              icon: Icons.delete_sweep_outlined,
              onTap: downloadStats.completedCount > 0
                  ? _confirmClearDownloads
                  : null,
            ),
            const SizedBox(height: AppSpacing.md),
            const SectionHeader(
              title: 'Cache & Data Management',
              subtitle: 'Manage temporary API responses and local history',
            ),
            SettingsTile(
              title: 'Clear Search & Catalog Cache',
              subtitle: 'Remove cached online search results from memory',
              icon: Icons.cached_rounded,
              onTap: () {
                ref.read(unifiedCatalogRepositoryProvider).clearCache();
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Search catalog cache cleared')),
                );
              },
            ),
            SettingsTile(
              title: 'Clear Image Cache',
              subtitle: 'Free decoded album artwork from memory cache',
              icon: Icons.image_not_supported_outlined,
              onTap: () {
                PaintingBinding.instance.imageCache.clear();
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Artwork cache cleared')),
                );
              },
            ),
            SettingsTile(
              title: 'Clear Listening History',
              subtitle:
                  '${collection.listeningHistory.length} recent entries stored locally',
              icon: Icons.history_toggle_off_rounded,
              onTap: () {
                ref.read(onlineCollectionProvider.notifier).clearHistory();
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Listening history cleared')),
                );
              },
            ),
            SettingsTile(
              title: 'Clear Recent Searches',
              subtitle: '${collection.recentSearches.length} saved queries',
              icon: Icons.search_off_rounded,
              onTap: () {
                ref
                    .read(onlineCollectionProvider.notifier)
                    .clearRecentSearches();
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Recent searches cleared')),
                );
              },
            ),
            const SizedBox(height: AppSpacing.xl),
          ],
        ),
      ),
    );
  }
}
