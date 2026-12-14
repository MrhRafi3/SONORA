import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sonora/core/services/app_preferences_service.dart';
import 'package:sonora/features/player/data/fake_audio_player_facade.dart';
import 'package:sonora/features/player/domain/media_source_ref.dart';
import 'package:sonora/features/player/presentation/player_state.dart';
import 'package:sonora/features/streaming/data/providers/youtube_music_provider_adapter.dart';
import 'package:sonora/features/streaming/domain/remote_track.dart';
import 'package:sonora/features/streaming/presentation/streaming_providers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('LastWave Integration — YouTubeMusicProviderAdapter Search & Ranking', () {
    test('parses WEB_REMIX search results and upgrades thumbnail to 544x544', () async {
      final client = MockClient((request) async {
        expect(request.url.path, endsWith('/search'));
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body['context']['client']['clientName'], equals('WEB_REMIX'));
        expect(body['query'], equals('Lana Del Rey'));

        return http.Response(
          jsonEncode({
            'contents': {
              'tabbedSearchResultsRenderer': {
                'tabs': [
                  {
                    'tabRenderer': {
                      'content': {
                        'sectionListRenderer': {
                          'contents': [
                            {
                              'musicShelfRenderer': {
                                'contents': [
                                  {
                                    'musicResponsiveListItemRenderer': {
                                      'playlistItemData': {'videoId': 'rem_1'},
                                      'thumbnail': {
                                        'musicThumbnailRenderer': {
                                          'thumbnail': {
                                            'thumbnails': [
                                              {
                                                'url':
                                                    'https://lh3.googleusercontent.com/abc=w120-h120-l90-rj',
                                              },
                                            ],
                                          },
                                        },
                                      },
                                      'flexColumns': [
                                        {
                                          'musicResponsiveListItemFlexColumnRenderer': {
                                            'text': {
                                              'runs': [
                                                {
                                                  'text':
                                                      'Summertime Sadness (Sped Up Remix)',
                                                },
                                              ],
                                            },
                                          },
                                        },
                                        {
                                          'musicResponsiveListItemFlexColumnRenderer':
                                              {
                                                'text': {
                                                  'runs': [
                                                    {'text': 'DJ Fan'},
                                                    {'text': ' • '},
                                                    {'text': 'Edits'},
                                                    {'text': ' • '},
                                                    {'text': '2:45'},
                                                  ],
                                                },
                                              },
                                        },
                                      ],
                                    },
                                  },
                                  {
                                    'musicResponsiveListItemRenderer': {
                                      'playlistItemData': {
                                        'videoId': 'i6UtQTcG03A',
                                      },
                                      'thumbnail': {
                                        'musicThumbnailRenderer': {
                                          'thumbnail': {
                                            'thumbnails': [
                                              {
                                                'url':
                                                    'https://lh3.googleusercontent.com/orig=w120-h120-l90-rj',
                                              },
                                            ],
                                          },
                                        },
                                      },
                                      'flexColumns': [
                                        {
                                          'musicResponsiveListItemFlexColumnRenderer':
                                              {
                                                'text': {
                                                  'runs': [
                                                    {'text': 'Radio'},
                                                  ],
                                                },
                                              },
                                        },
                                        {
                                          'musicResponsiveListItemFlexColumnRenderer':
                                              {
                                                'text': {
                                                  'runs': [
                                                    {'text': 'Lana Del Rey'},
                                                    {'text': ' • '},
                                                    {'text': 'Born To Die'},
                                                    {'text': ' • '},
                                                    {'text': '3:35'},
                                                  ],
                                                },
                                              },
                                        },
                                      ],
                                    },
                                  },
                                ],
                              },
                            },
                          ],
                        },
                      },
                    },
                  },
                ],
              },
            },
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });

      final adapter = YouTubeMusicProviderAdapter(
        httpClient: client,
        preferOpus: true,
      );
      final page = await adapter.searchTracks('Lana Del Rey');

      expect(page.tracks, hasLength(2));
      // Original studio track ranks above remix
      expect(page.tracks.first.externalId, equals('i6UtQTcG03A'));
      expect(page.tracks.first.title, equals('Radio'));
      expect(page.tracks.first.artist, equals('Lana Del Rey'));
      expect(page.tracks.first.album, equals('Born To Die'));
      expect(
        page.tracks.first.duration,
        equals(const Duration(minutes: 3, seconds: 35)),
      );
      expect(
        page.tracks.first.artworkUrl,
        equals('https://lh3.googleusercontent.com/orig=w544-h544-l90-rj'),
      );
      expect(page.tracks[1].externalId, equals('rem_1'));
      adapter.close();
    });

    test(
      'demotes nightcore, covers, and slowed edits below original studio songs',
      () {
        const original = RemoteTrack(
          providerId: 'youtube_music',
          externalId: 'orig_1',
          title: 'Video Games',
          artist: 'Lana Del Rey',
          album: 'Born To Die',
          duration: Duration(minutes: 4, seconds: 42),
        );
        const nightcore = RemoteTrack(
          providerId: 'youtube_music',
          externalId: 'nc_1',
          title: 'Video Games (Nightcore)',
          artist: 'Lana Del Rey',
          album: 'Edits',
          duration: Duration(minutes: 3, seconds: 10),
        );
        const cover = RemoteTrack(
          providerId: 'audius',
          externalId: 'cov_1',
          title: 'Video Games (Acoustic Cover)',
          artist: 'Random Cover Artist',
          album: 'Covers',
          duration: Duration(minutes: 4),
        );

        final ranked = YouTubeMusicProviderAdapter.rankOriginalTracks([
          cover,
          nightcore,
          original,
        ], 'Lana Del Rey');
        expect(
          ranked.map((t) => t.externalId),
          equals(['orig_1', 'nc_1', 'cov_1']),
        );
      },
    );
  });

  group('LastWave Integration — InnerTube Stream Resolution & Player', () {
    test(
      'bootstraps visitorData, falls back across VISIONOS clients, selects Opus, parses expire, and probes stream',
      () async {
        final now = DateTime(2026, 12, 14, 19, 45, 0);
        final expireEpoch =
            now.add(const Duration(hours: 6)).toUtc().millisecondsSinceEpoch ~/
            1000;
        var playerCalls = 0;

        final client = MockClient.streaming((request, bodyStream) async {
          if (request.url.path.endsWith('/visitor_id')) {
            return http.StreamedResponse(
              Stream.value(
                utf8.encode(
                  jsonEncode({
                    'responseContext': {'visitorData': 'VISITOR_TOKEN_XYZ'},
                  }),
                ),
              ),
              200,
            );
          }

          if (request.url.path.endsWith('/player')) {
            playerCalls++;
            final bodyBytes = await bodyStream.toBytes();
            final payload =
                jsonDecode(utf8.decode(bodyBytes)) as Map<String, dynamic>;
            final clientName = payload['context']['client']['clientName'];
            final clientVersion = payload['context']['client']['clientVersion'];
            expect(
              request.headers['X-Goog-Visitor-Id'],
              equals('VISITOR_TOKEN_XYZ'),
            );

            // First VISIONOS 0.1 fails with UNPLAYABLE, falls back to VISIONOS 1.02
            if (clientName == 'VISIONOS' && clientVersion == '0.1') {
              return http.StreamedResponse(
                Stream.value(
                  utf8.encode(
                    jsonEncode({
                      'playabilityStatus': {
                        'status': 'UNPLAYABLE',
                        'reason': 'Client retry',
                      },
                    }),
                  ),
                ),
                200,
              );
            }

            return http.StreamedResponse(
              Stream.value(
                utf8.encode(
                  jsonEncode({
                    'playabilityStatus': {'status': 'OK'},
                    'streamingData': {
                      'adaptiveFormats': [
                        {
                          'itag': 140,
                          'mimeType': 'audio/mp4; codecs="mp4a.40.2"',
                          'bitrate': 129000,
                          'url':
                              'https://rr1---sn.googlevideo.com/videoplayback?itag=140&expire=$expireEpoch',
                        },
                        {
                          'itag': 251,
                          'mimeType': 'audio/webm; codecs="opus"',
                          'bitrate': 158000,
                          'url':
                              'https://rr1---sn.googlevideo.com/videoplayback?itag=251&expire=$expireEpoch',
                        },
                      ],
                    },
                  }),
                ),
              ),
              200,
            );
          }

          if (request.url.host == 'rr1---sn.googlevideo.com') {
            expect(request.headers['Range'], equals('bytes=0-1'));
            return http.StreamedResponse(
              Stream.value([0x1A, 0x45]),
              206,
              headers: {'content-type': 'audio/webm'},
            );
          }

          return http.StreamedResponse(const Stream.empty(), 404);
        });

        final adapter = YouTubeMusicProviderAdapter(
          httpClient: client,
          clock: () => now,
          validateStream: true,
          preferOpus: true,
        );

        final resolved = await adapter.resolveStreamUrl(
          const RemoteMediaSource(
            providerId: 'youtube_music',
            externalId: 'i6UtQTcG03A',
          ),
        );

        expect(playerCalls, equals(2));
        expect(resolved.uri.queryParameters['itag'], equals('251'));
        expect(resolved.contentType, equals('audio/webm'));
        expect(resolved.providerId, equals('youtube_music'));
        expect(resolved.headers?['Accept'], contains('audio/*'));
        expect(
          resolved.expiresAt,
          equals(
            DateTime.fromMillisecondsSinceEpoch(
              expireEpoch * 1000,
              isUtc: true,
            ).toLocal().subtract(const Duration(minutes: 5)),
          ),
        );
        adapter.close();
      },
    );

    test(
      'PlayerNotifier plays youtube_music track via StreamResolverRegistry',
      () async {
        AppPreferencesService.setTestPreferences({});
        final fakeFacade = FakeAudioPlayerFacade();

        final client = MockClient((request) async {
          if (request.url.path.endsWith('/visitor_id')) {
            return http.Response(
              jsonEncode({
                'responseContext': {'visitorData': 'V123'},
              }),
              200,
            );
          }
          return http.Response(
            jsonEncode({
              'playabilityStatus': {'status': 'OK'},
              'streamingData': {
                'adaptiveFormats': [
                  {
                    'itag': 251,
                    'mimeType': 'audio/webm; codecs="opus"',
                    'bitrate': 160000,
                    'url':
                        'https://rr2---sn.googlevideo.com/videoplayback?itag=251&expire=1900000000',
                  },
                ],
              },
            }),
            200,
          );
        });

        final ytAdapter = YouTubeMusicProviderAdapter(
          httpClient: client,
          validateStream: false,
          preferOpus: true,
        );

        final container = ProviderContainer(
          overrides: [
            audioPlayerFacadeProvider.overrideWithValue(fakeFacade),
            youtubeMusicProviderAdapterProvider.overrideWithValue(ytAdapter),
          ],
        );
        addTearDown(() {
          container.dispose();
          fakeFacade.dispose();
          AppPreferencesService.resetForTesting();
        });

        final track = const RemoteTrack(
          providerId: 'youtube_music',
          externalId: 'i6UtQTcG03A',
          title: 'Radio',
          artist: 'Lana Del Rey',
          album: 'Born To Die',
          duration: Duration(minutes: 3, seconds: 35),
        ).toUiTrack();

        await container
            .read(playerProvider.notifier)
            .playTrack(track, queue: [track]);

        final state = container.read(playerProvider);
        expect(state.isPlaying, isTrue);
        expect(state.playbackError, isNull);
        expect(
          fakeFacade.lastLoadedSource,
          contains('rr2---sn.googlevideo.com/videoplayback?itag=251'),
        );
        expect(fakeFacade.lastLoadedIsUri, isTrue);
      },
    );
  });
}
