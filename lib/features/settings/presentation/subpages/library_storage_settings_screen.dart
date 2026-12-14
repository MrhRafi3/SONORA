import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../shared/widgets/section_header.dart';
import '../../../../shared/widgets/settings_tile.dart';
import '../../../collection/presentation/collection_providers.dart';
import '../../../streaming/presentation/streaming_providers.dart';

/// Subpage for online cache management, listening history, and download policy.
class LibraryStorageSettingsScreen extends ConsumerWidget {
  const LibraryStorageSettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final collection = ref.watch(onlineCollectionProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Storage & Cache')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
          children: [
            const SectionHeader(
              title: 'Offline Downloads',
              subtitle: 'Provider authorization & streaming policy',
            ),
            const SettingsTile(
              title: 'Offline Downloads Unavailable',
              subtitle:
                  'SONORA is an online-only streaming app. Active catalog providers do not permit saving tracks for offline playback.',
              icon: Icons.cloud_off_rounded,
            ),
            const SizedBox(height: AppSpacing.md),
            const SectionHeader(
              title: 'Cache & Data Management',
              subtitle: 'Manage temporary API responses and local history',
            ),
            SettingsTile(
              title: 'Clear Search & Catalog Cache',
              subtitle: 'Remove cached online search results from memory',
              icon: Icons.cleaning_services_outlined,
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
