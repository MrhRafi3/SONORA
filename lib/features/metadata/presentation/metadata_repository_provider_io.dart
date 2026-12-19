import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/services/artwork_cache_service.dart';
import '../../library/presentation/library_providers_io.dart';
import '../data/repositories/metadata_repository.dart';

/// Provider for the singleton [MetadataRepository] (IO with Drift SQLite).
final metadataRepositoryProvider = Provider<MetadataRepository>((ref) {
  final db = ref.watch(appDatabaseProvider);
  const cache = ArtworkCacheService();
  final repo = MetadataRepository(database: db, artworkCacheService: cache);
  ref.onDispose(repo.dispose);
  return repo;
});
