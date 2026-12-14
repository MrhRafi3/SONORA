import 'dart:async';
import 'dart:convert';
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
import 'package:sonora/features/streaming/domain/remote_track.dart';

class _DelayedResolver implements StreamUrlResolver {
  _DelayedResolver({required this.onResolve});

  final Future<ResolvedStream> Function(
    RemoteMediaSource source,
    bool forceRefresh,
  )
  onResolve;

  int callCount = 0;

  @override
  String get providerId => 'audius';

  @override
  Future<ResolvedStream> resolveStreamUrl(
    RemoteMediaSource source, {
    bool forceRefresh = false,
  }) {
    callCount++;
    return onResolve(source, forceRefresh);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Online Streaming Engine — Audius Validation & Redirects', () {
    test(
      'follows 302 -> 307 redirects, validates audio/mpeg, parses X-Amz-Expires, and uses audio Accept header',
      () async {
        final now = DateTime(2026, 12, 14, 19, 30, 0);
        final client = MockClient.streaming((request, _) async {
          expect(request.followRedirects, isFalse);
          expect(request.headers['Accept'], contains('audio/*'));
          expect(request.headers['Range'], equals('bytes=0-1'));

          if (request.url.host == 'api.audius.co') {
            return http.StreamedResponse(
              const Stream.empty(),
              302,
              headers: {
                'location':
                    'https://creatornode.audius.co/tracks/cidstream/abc?signature=secret',
              },
            );
          }

          if (request.url.host == 'creatornode.audius.co') {
            return http.StreamedResponse(
              const Stream.empty(),
              307,
              headers: {
                'location':
                    'https://validator.r2.cloudflarestorage.com/dzoyy/abc?X-Amz-Expires=300&X-Amz-Signature=sig123',
              },
            );
          }

          if (request.url.host == 'validator.r2.cloudflarestorage.com') {
            return http.StreamedResponse(
              Stream.value([0x49, 0x44, 0x33]),
              206,
              headers: {'content-type': 'audio/mpeg; charset=utf-8'},
            );
          }

          return http.StreamedResponse(const Stream.empty(), 404);
        });

        final adapter = AudiusProviderAdapter(
          httpClient: client,
          clock: () => now,
          validateStream: true,
        );

        final resolved = await adapter.resolveStreamUrl(
          const RemoteMediaSource(providerId: 'audius', externalId: 'oabK1A7'),
        );

        expect(resolved.uri.host, equals('validator.r2.cloudflarestorage.com'));
        expect(resolved.contentType, equals('audio/mpeg'));
        expect(resolved.providerId, equals('audius'));
        expect(resolved.headers?['Accept'], contains('audio/*'));
        expect(
          resolved.expiresAt,
          equals(now.add(const Duration(seconds: 240))),
        );
        adapter.close();
      },
    );

    test('rejects HTML or JSON responses disguised as stream URLs', () async {
      final htmlClient = MockClient.streaming((_, _) async {
        return http.StreamedResponse(
          Stream.value(utf8.encode('<html>blocked</html>')),
          200,
          headers: {'content-type': 'text/html'},
        );
      });

      final adapter = AudiusProviderAdapter(
        httpClient: htmlClient,
        validateStream: true,
      );

      await expectLater(
        adapter.resolveStreamUrl(
          const RemoteMediaSource(providerId: 'audius', externalId: 'trk_html'),
        ),
        throwsA(
          isA<StreamResolutionException>().having(
            (e) => e.stage,
            'stage',
            'stream_validate',
          ),
        ),
      );
      adapter.close();
    });

    test(
      'maps HTTP 401/403/410 to isExpired and 429 to isNetworkError',
      () async {
        for (final code in [401, 403, 404, 410]) {
          final client = MockClient.streaming((_, _) async {
            return http.StreamedResponse(const Stream.empty(), code);
          });
          final adapter = AudiusProviderAdapter(
            httpClient: client,
            validateStream: true,
          );
          await expectLater(
            adapter.resolveStreamUrl(
              const RemoteMediaSource(
                providerId: 'audius',
                externalId: 'trk_exp',
              ),
            ),
            throwsA(
              isA<StreamResolutionException>()
                  .having((e) => e.isExpired, 'isExpired', isTrue)
                  .having((e) => e.statusCode, 'statusCode', code),
            ),
          );
          adapter.close();
        }

        final rateClient = MockClient.streaming((_, _) async {
          return http.StreamedResponse(const Stream.empty(), 429);
        });
        final rateAdapter = AudiusProviderAdapter(
          httpClient: rateClient,
          validateStream: true,
        );
        await expectLater(
          rateAdapter.resolveStreamUrl(
            const RemoteMediaSource(
              providerId: 'audius',
              externalId: 'trk_429',
            ),
          ),
          throwsA(
            isA<StreamResolutionException>()
                .having((e) => e.isNetworkError, 'isNetworkError', isTrue)
                .having((e) => e.statusCode, 'statusCode', 429),
          ),
        );
        rateAdapter.close();
      },
    );

    test(
      'filters gated stream_conditions when access.stream is not true',
      () async {
        final client = MockClient((_) async {
          return http.Response(
            jsonEncode({
              'data': [
                {
                  'id': 'gated_1',
                  'title': 'Gated Track',
                  'duration': 180,
                  'is_streamable': true,
                  'stream_conditions': {'usdc_gate': {}},
                  'access': {'stream': false},
                  'user': {'name': 'Artist'},
                },
                {
                  'id': 'open_1',
                  'title': 'Open Track',
                  'duration': 180,
                  'is_streamable': true,
                  'stream_conditions': null,
                  'access': {'stream': true},
                  'user': {'name': 'Artist'},
                },
              ],
            }),
            200,
          );
        });

        final adapter = AudiusProviderAdapter(httpClient: client);
        final page = await adapter.searchTracks('test');
        expect(page.tracks, hasLength(1));
        expect(page.tracks.first.externalId, equals('open_1'));
        adapter.close();
      },
    );
  });

  group('Online Streaming Engine — Internet Archive Hardening', () {
    test(
      'skips private and zero-byte files and selects valid audio with audio headers',
      () async {
        final client = MockClient((request) async {
          if (request.url.path == '/metadata/ia_item_1') {
            return http.Response(
              jsonEncode({
                'metadata': {
                  'identifier': 'ia_item_1',
                  'licenseurl': 'https://creativecommons.org/licenses/by/4.0/',
                },
                'files': [
                  {
                    'name': 'private_track.mp3',
                    'private': 'true',
                    'size': '400000',
                  },
                  {'name': 'empty_track.mp3', 'size': '0'},
                  {'name': 'valid_track.m4a', 'size': '512000'},
                ],
              }),
              200,
            );
          }
          return http.Response('Not found', 404);
        });

        final adapter = InternetArchiveProviderAdapter(httpClient: client);
        final resolved = await adapter.resolveStreamUrl(
          const RemoteMediaSource(
            providerId: 'internet_archive',
            externalId: 'ia_item_1',
          ),
        );

        expect(
          resolved.uri.toString(),
          equals('https://archive.org/download/ia_item_1/valid_track.m4a'),
        );
        expect(resolved.contentType, equals('audio/mp4'));
        expect(resolved.headers?['Accept'], contains('audio/*'));
        adapter.close();
      },
    );

    test(
      'rejects spoofed non-CC/non-PD licenseurl without allowed collection',
      () async {
        final client = MockClient((_) async {
          return http.Response(
            jsonEncode({
              'metadata': {
                'identifier': 'ia_bad_lic',
                'licenseurl': 'https://evil.example.com/?q=creativecommons.org',
                'collection': ['restricted'],
              },
              'files': [
                {'name': 'track.mp3', 'size': '1024'},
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
              externalId: 'ia_bad_lic',
            ),
          ),
          throwsA(
            isA<StreamResolutionException>().having(
              (e) => e.stage,
              'stage',
              'license_filter',
            ),
          ),
        );
        adapter.close();
      },
    );
  });

  group('Online Streaming Engine — Redaction, Duplicate Taps & Retry', () {
    test('redactUriForLogging strips query parameters and fragments', () {
      final uri = Uri.parse(
        'https://validator.r2.cloudflarestorage.com/dzoyy/abc?X-Amz-Signature=secret&token=123#frag',
      );
      expect(
        redactUriForLogging(uri),
        equals('https://validator.r2.cloudflarestorage.com/dzoyy/abc'),
      );
    });

    test(
      'duplicate taps while loading are ignored and retryCurrentTrack preserves track',
      () async {
        AppPreferencesService.setTestPreferences({});
        final fakeFacade = FakeAudioPlayerFacade();
        final completer = Completer<ResolvedStream>();
        var shouldFail = true;

        final resolver = _DelayedResolver(
          onResolve: (source, forceRefresh) async {
            if (!forceRefresh) {
              return completer.future;
            }
            if (shouldFail) {
              throw const StreamResolutionException(
                'Temporary glitch',
                providerId: 'audius',
              );
            }
            return ResolvedStream(
              uri: Uri.parse('https://cdn.audius.co/stream/trk_dup'),
              providerId: 'audius',
            );
          },
        );

        final container = ProviderContainer(
          overrides: [
            audioPlayerFacadeProvider.overrideWithValue(fakeFacade),
            streamResolverRegistryProvider.overrideWithValue(
              StreamResolverRegistry(resolvers: [resolver]),
            ),
          ],
        );
        addTearDown(() {
          container.dispose();
          fakeFacade.dispose();
          AppPreferencesService.resetForTesting();
        });

        final uiTrack = const RemoteTrack(
          providerId: 'audius',
          externalId: 'trk_dup',
          title: 'Duplicate Guard Track',
          artist: 'Tester',
          duration: Duration(minutes: 3),
        ).toUiTrack();

        final notifier = container.read(playerProvider.notifier);
        final firstPlay = notifier.playTrack(uiTrack, queue: [uiTrack]);
        // Second tap while still loading should be a no-op
        await notifier.playTrack(uiTrack, queue: [uiTrack]);
        expect(resolver.callCount, equals(1));

        completer.completeError(
          const StreamResolutionException(
            'Initial failure',
            providerId: 'audius',
          ),
        );
        await firstPlay;

        var state = container.read(playerProvider);
        expect(state.playbackError, contains('Initial failure'));
        expect(state.track?.canonicalId, equals('remote:audius:trk_dup'));

        // Retry succeeds and preserves track & queue
        shouldFail = false;
        await notifier.retryCurrentTrack();
        state = container.read(playerProvider);
        expect(state.isPlaying, isTrue);
        expect(state.playbackError, isNull);
        expect(state.track?.canonicalId, equals('remote:audius:trk_dup'));
        expect(state.queue, hasLength(1));
      },
    );
  });
}
