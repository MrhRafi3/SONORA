import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../data/providers/audius_provider_adapter.dart';
import '../data/providers/internet_archive_provider_adapter.dart';
import '../data/providers/youtube_music_provider_adapter.dart';
import '../data/repositories/unified_catalog_repository.dart';

/// Singleton YouTube Music / InnerTube provider adapter (adapted from LastWave Native).
final youtubeMusicProviderAdapterProvider =
    Provider<YouTubeMusicProviderAdapter>((ref) {
      final adapter = YouTubeMusicProviderAdapter();
      ref.onDispose(adapter.close);
      return adapter;
    });

/// Singleton Audius provider adapter (catalog + stream URL resolution).
final audiusProviderAdapterProvider = Provider<AudiusProviderAdapter>((ref) {
  final adapter = AudiusProviderAdapter();
  ref.onDispose(adapter.close);
  return adapter;
});

/// Singleton filtered Internet Archive provider adapter.
final internetArchiveProviderAdapterProvider =
    Provider<InternetArchiveProviderAdapter>((ref) {
      final adapter = InternetArchiveProviderAdapter();
      ref.onDispose(adapter.close);
      return adapter;
    });

/// Unified online catalog repository aggregating YouTube Music, Audius, and Archive.org.
final unifiedCatalogRepositoryProvider = Provider<UnifiedCatalogRepository>((
  ref,
) {
  final youtubeMusic = ref.watch(youtubeMusicProviderAdapterProvider);
  final audius = ref.watch(audiusProviderAdapterProvider);
  final archive = ref.watch(internetArchiveProviderAdapterProvider);
  return UnifiedCatalogRepository(providers: [youtubeMusic, audius, archive]);
});
