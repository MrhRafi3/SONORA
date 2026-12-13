import 'dart:convert';
import 'dart:io';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sonora/core/services/app_preferences_service.dart';
import 'package:sonora/features/player/data/fake_audio_player_facade.dart';
import 'package:sonora/features/player/domain/media_source_ref.dart';
import 'package:sonora/features/player/domain/stream_url_resolver.dart';
import 'package:sonora/features/player/presentation/player_state.dart';
import 'package:sonora/features/streaming/data/providers/audius_provider_adapter.dart';
import 'package:sonora/features/streaming/data/providers/internet_archive_provider_adapter.dart';
import 'package:sonora/features/streaming/data/repositories/unified_catalog_repository.dart';
import 'package:sonora/features/streaming/domain/music_catalog_provider.dart';
import 'package:sonora/features/streaming/presentation/streaming_providers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Stage G — AudiusProviderAdapter', () {
    test(
      'parses streamable tracks, filters opt-outs, and resolves stream URL',
      () async {
        final client = MockClient((request) async {
          expect(request.url.path, equals('/v1/tracks/search'));
          expect(request.url.queryParameters['query'], equals('lofi'));
          expect(request.url.queryParameters['offset'], equals('20'));
          return http.Response(
            jsonEncode({
              'data': [
                {
                  'id': 'trk_1',
                  'title': 'Midnight Tape',
                  'duration': 185,
                  'genre': 'Lo-Fi',
                  'is_streamable': true,
                  'permalink': '/kaito/midnight-tape',
                  'license': 'CC BY 4.0',
                  'user': {'name': 'Kaito'},
                  'artwork': {'480x480': 'https://cdn.audius.co/art_480.jpg'},
                },
                {
                  'id': 'trk_blocked',
                  'title': 'Opted Out Track',
                  'duration': 200,
                  'is_streamable': false,
                  'user': {'name': 'Creator'},
                },
                {
                  'id': 'trk_unlisted',
                  'title': 'Unlisted Track',
                  'duration': 210,
                  'is_unlisted': true,
                  'user': {'name': 'Creator'},
                },
              ],
            }),
            200,
          );
        });

        final adapter = AudiusProviderAdapter(httpClient: client);
        final page = await adapter.searchTracks('lofi', limit: 20, page: 2);

        expect(page.page, equals(2));
        expect(page.tracks, hasLength(1));
        final track = page.tracks.first;
        expect(track.canonicalId, equals('remote:audius:trk_1'));
        expect(track.artist, equals('Kaito'));
        expect(track.artworkUrl, equals('https://cdn.audius.co/art_480.jpg'));
        expect(track.licenseInfo, equals('CC BY 4.0'));
        expect(
          track.attributionUrl,
          equals('https://audius.co/kaito/midnight-tape'),
        );

        final resolved = await adapter.resolveStreamUrl(track.sourceRef);
        expect(
          resolved.uri.toString(),
          equals(
            'https://api.audius.co/v1/tracks/trk_1/stream?app_name=SONORA',
          ),
        );
        expect(resolved.headers?['User-Agent'], contains('SONORA'));
        adapter.close();
      },
    );

    test('handles HTTP 429 rate-limit and SocketException cleanly', () async {
      final rateClient = MockClient(
        (_) async => http.Response('Too many', 429),
      );
      final rateAdapter = AudiusProviderAdapter(httpClient: rateClient);
      await expectLater(
        rateAdapter.searchTracks('jazz'),
        throwsA(
          isA<CatalogProviderException>().having(
            (e) => e.statusCode,
            'statusCode',
            429,
          ),
        ),
      );
      rateAdapter.close();

      final offlineClient = MockClient(
        (_) async => throw const SocketException('Offline'),
      );
      final offlineAdapter = AudiusProviderAdapter(httpClient: offlineClient);
      await expectLater(
        offlineAdapter.getTrendingTracks(),
        throwsA(
          isA<CatalogProviderException>().having(
            (e) => e.isNetworkError,
            'isNetworkError',
            isTrue,
          ),
        ),
      );
      offlineAdapter.close();
    });
  });

  group('Stage G — InternetArchiveProviderAdapter', () {
    test(
      'enforces rights filter and resolves best playable audio file',
      () async {
        final client = MockClient((request) async {
          if (request.url.path.endsWith('/advancedsearch.php')) {
            expect(
              request.url.queryParameters['q'],
              contains('mediatype:(audio)'),
            );
            expect(
              request.url.queryParameters['q'],
              contains('collection:(etree)'),
            );
            return http.Response(
              jsonEncode({
                'response': {
                  'docs': [
                    {
                      'identifier': 'gd1977-05-08',
                      'title': 'Cornell 77 Live',
                      'creator': 'Grateful Dead',
                      'collection': ['etree'],
                      'licenseurl':
                          'https://creativecommons.org/licenses/by-nc-sa/4.0/',
                    },
                    {
                      'identifier': 'restricted_item',
                      'title': 'Restricted Audio',
                      'creator': 'Unknown',
                      'collection': ['other_restricted'],
                    },
                  ],
                },
              }),
              200,
            );
          }

          if (request.url.path == '/metadata/gd1977-05-08') {
            return http.Response(
              jsonEncode({
                'metadata': {
                  'identifier': 'gd1977-05-08',
                  'collection': ['etree'],
                },
                'files': [
                  {'name': 'gd1977-05-08_meta.xml'},
                  {'name': '01 Scarlet Begonias.mp3'},
                  {'name': '01 Scarlet Begonias.flac'},
                ],
              }),
              200,
            );
          }

          return http.Response('Not found', 404);
        });

        final adapter = InternetArchiveProviderAdapter(httpClient: client);
        final page = await adapter.searchTracks('cornell', limit: 10, page: 1);

        expect(page.tracks, hasLength(1));
        final track = page.tracks.first;
        expect(
          track.canonicalId,
          equals('remote:internet_archive:gd1977-05-08'),
        );
        expect(track.licenseInfo, equals('Creative Commons'));
        expect(
          track.artworkUrl,
          equals('https://archive.org/services/img/gd1977-05-08'),
        );

        final resolved = await adapter.resolveStreamUrl(track.sourceRef);
        expect(
          resolved.uri.toString(),
          equals(
            'https://archive.org/download/gd1977-05-08/01%20Scarlet%20Begonias.mp3',
          ),
        );
        adapter.close();
      },
    );

    test('rejects metadata items lacking playable audio files', () async {
      final client = MockClient((_) async {
        return http.Response(
          jsonEncode({
            'metadata': {'collection': 'opensource_audio'},
            'files': [
              {'name': 'item_meta.xml'},
              {'name': 'cover.jpg'},
            ],
          }),
          200,
        );
      });

      final adapter = InternetArchiveProviderAdapter(httpClient: client);
      await expectLater(
        adapter.resolveStreamUrl(
          const RemoteMediaSource(
            providerId: 'internet_archive',
            externalId: 'no_audio_item',
          ),
        ),
        throwsA(isA<StreamResolutionException>()),
      );
      adapter.close();
    });
  });

  group('Stage G — UnifiedCatalogRepository & PlayerNotifier Integration', () {
    test(
      'aggregates providers in parallel, caches responses, and isolates partial errors',
      () async {
        var audiusCalls = 0;
        final audiusClient = MockClient((_) async {
          audiusCalls++;
          return http.Response(
            jsonEncode({
              'data': [
                {
                  'id': 'a1',
                  'title': 'Ambient Drift',
                  'duration': 150,
                  'is_streamable': true,
                  'user': {'name': 'Sora'},
                },
              ],
            }),
            200,
          );
        });

        final failingArchiveClient = MockClient(
          (_) async => http.Response('Service unavailable', 503),
        );

        final repo = UnifiedCatalogRepository(
          providers: [
            AudiusProviderAdapter(httpClient: audiusClient),
            InternetArchiveProviderAdapter(httpClient: failingArchiveClient),
          ],
        );

        final first = await repo.searchTracks('ambient');
        expect(first.tracks, hasLength(1));
        expect(first.tracks.first.canonicalId, equals('remote:audius:a1'));
        expect(first.hasErrors, isTrue);
        expect(first.providerErrors.keys, contains('internet_archive'));
        expect(audiusCalls, equals(1));

        // Second identical query hits in-memory cache without another HTTP call
        final second = await repo.searchTracks('ambient');
        expect(second.tracks, hasLength(1));
        expect(audiusCalls, equals(1));
      },
    );

    test(
      'PlayerNotifier resolves and plays Audius track via default streamResolverRegistryProvider',
      () async {
        AppPreferencesService.setTestPreferences({});
        final fakeFacade = FakeAudioPlayerFacade();
        final mockClient = MockClient((_) async {
          return http.Response(
            jsonEncode({
              'data': [
                {
                  'id': 'trk_live_99',
                  'title': 'Solar Echo',
                  'duration': 210,
                  'is_streamable': true,
                  'user': {'name': 'Kaito'},
                },
              ],
            }),
            200,
          );
        });

        final audius = AudiusProviderAdapter(httpClient: mockClient);
        final container = ProviderContainer(
          overrides: [
            audioPlayerFacadeProvider.overrideWithValue(fakeFacade),
            audiusProviderAdapterProvider.overrideWithValue(audius),
          ],
        );
        addTearDown(() {
          container.dispose();
          fakeFacade.dispose();
          AppPreferencesService.resetForTesting();
        });

        final page = await audius.searchTracks('solar');
        final track = page.tracks.first.toUiTrack();

        await container
            .read(playerProvider.notifier)
            .playTrack(track, queue: [track]);

        final state = container.read(playerProvider);
        expect(state.isPlaying, isTrue);
        expect(
          fakeFacade.lastLoadedSource,
          equals(
            'https://api.audius.co/v1/tracks/trk_live_99/stream?app_name=SONORA',
          ),
        );
        expect(fakeFacade.lastLoadedIsUri, isTrue);
      },
    );
  });
}
