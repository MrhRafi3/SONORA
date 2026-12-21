import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sonora/features/downloads/data/adapters/audius_download_adapter.dart';
import 'package:sonora/features/downloads/data/adapters/internet_archive_download_adapter.dart';
import 'package:sonora/features/downloads/data/adapters/youtube_music_download_adapter.dart';
import 'package:sonora/features/downloads/domain/download_models.dart';
import 'package:sonora/features/downloads/domain/provider_download_adapter.dart';
import 'package:sonora/features/player/domain/media_source_ref.dart';
import 'package:sonora/features/player/domain/ui_track.dart';
import 'package:sonora/features/streaming/data/providers/audius_provider_adapter.dart';
import 'package:sonora/features/streaming/data/providers/internet_archive_provider_adapter.dart';
import 'package:sonora/features/streaming/data/providers/youtube_music_provider_adapter.dart';

UiTrack _remoteTrack(
  String providerId,
  String externalId, {
  bool isLive = false,
}) => UiTrack(
  id: 'remote:$providerId:$externalId',
  title: 'Test Song',
  artist: 'Test Artist',
  album: 'Test Album',
  duration: const Duration(minutes: 3, seconds: 30),
  audioFormat: 'STREAM',
  providerId: providerId,
  externalId: externalId,
  isLiveStream: isLive,
  sourceRef: RemoteMediaSource(
    providerId: providerId,
    externalId: externalId,
    isLiveStream: isLive,
  ),
);

void main() {
  group('Universal Provider Download Adapters', () {
    test(
      'Audius adapter reports eligibility and resolves downloadable format',
      () async {
        final audiusProvider = AudiusProviderAdapter(
          httpClient: MockClient((_) async => http.Response('', 200)),
          validateStream: false,
        );
        final adapter = AudiusDownloadAdapter(provider: audiusProvider);
        final track = _remoteTrack('audius', 'trk_123');

        final eligibility = adapter.checkEligibility(track);
        expect(eligibility.isEligible, isTrue);
        expect(eligibility.supportedFormats, contains('MP3'));

        final resolved = await adapter.resolveDownloadSource(track);
        expect(resolved.providerId, 'audius');
        expect(resolved.uri.toString(), contains('/tracks/trk_123/stream'));
        expect(resolved.fileExtension, 'mp3');
        expect(resolved.audioFormat, 'MP3');
        expect(resolved.supportsRange, isTrue);
      },
    );

    test(
      'YouTube Music adapter resolves m4a/webm stream and rejects live streams',
      () async {
        final mockClient = MockClient((req) async {
          if (req.url.path.contains('/player')) {
            return http.Response(
              jsonEncode({
                'playabilityStatus': {'status': 'OK'},
                'streamingData': {
                  'adaptiveFormats': [
                    {
                      'itag': 140,
                      'mimeType': 'audio/mp4; codecs="mp4a.40.2"',
                      'bitrate': 128000,
                      'url': 'https://audio.example.com/playback?id=yt1',
                    },
                  ],
                },
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          return http.Response('{}', 200);
        });

        final ytProvider = YouTubeMusicProviderAdapter(
          httpClient: mockClient,
          validateStream: false,
          preferOpus: false,
        );
        final adapter = YouTubeMusicDownloadAdapter(provider: ytProvider);

        final track = _remoteTrack('youtube_music', 'yt1');
        expect(adapter.checkEligibility(track).isEligible, isTrue);

        final resolved = await adapter.resolveDownloadSource(track);
        expect(resolved.providerId, 'youtube_music');
        expect(resolved.fileExtension, 'm4a');
        expect(resolved.audioFormat, 'M4A');

        final liveTrack = _remoteTrack('youtube_music', 'live1', isLive: true);
        expect(adapter.checkEligibility(liveTrack).isEligible, isFalse);
        expect(adapter.checkEligibility(liveTrack).reason, contains('Live'));
      },
    );

    test(
      'Internet Archive adapter prefers FLAC with expected size and license info',
      () async {
        final mockClient = MockClient((req) async {
          return http.Response(
            jsonEncode({
              'metadata': {
                'collection': 'etree',
                'licenseurl': 'https://creativecommons.org/licenses/by/4.0/',
              },
              'files': [
                {'name': 'track01.mp3', 'size': '4000000'},
                {'name': 'track01.flac', 'size': '24000000'},
                {'name': 'secret.flac', 'size': '999999', 'private': true},
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        });

        final iaProvider = InternetArchiveProviderAdapter(
          httpClient: mockClient,
        );
        final adapter = InternetArchiveDownloadAdapter(
          provider: iaProvider,
          httpClient: mockClient,
        );

        final track = _remoteTrack('internet_archive', 'gd1977-05-08');
        expect(adapter.checkEligibility(track).isEligible, isTrue);

        final resolved = await adapter.resolveDownloadSource(track);
        expect(resolved.fileExtension, 'flac');
        expect(resolved.audioFormat, 'FLAC');
        expect(resolved.expectedBytes, 24000000);
        expect(resolved.licenseInfo, 'Creative Commons');
        expect(
          resolved.uri.toString(),
          contains('/download/gd1977-05-08/track01.flac'),
        );
      },
    );

    test(
      'Internet Archive adapter rejects non-permitted license items',
      () async {
        final mockClient = MockClient((_) async {
          return http.Response(
            jsonEncode({
              'metadata': {'collection': 'restricted_private'},
              'files': [
                {'name': 'track01.mp3', 'size': '4000000'},
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        });

        final iaProvider = InternetArchiveProviderAdapter(
          httpClient: mockClient,
        );
        final adapter = InternetArchiveDownloadAdapter(
          provider: iaProvider,
          httpClient: mockClient,
        );

        await expectLater(
          () => adapter.resolveDownloadSource(
            _remoteTrack('internet_archive', 'restricted_item'),
          ),
          throwsA(
            isA<DownloadException>().having(
              (e) => e.isUnavailable,
              'isUnavailable',
              isTrue,
            ),
          ),
        );
      },
    );

    test(
      'registry isolates failing providers and rejects local/unknown tracks',
      () async {
        final audiusProvider = AudiusProviderAdapter(
          httpClient: MockClient((_) async => http.Response('', 200)),
          validateStream: false,
        );
        final failingAdapter = _AlwaysFailAdapter('youtube_music');
        final registry = DownloadAdapterRegistry(
          adapters: [
            failingAdapter,
            AudiusDownloadAdapter(provider: audiusProvider),
          ],
        );

        // Failing YouTube Music does not affect Audius.
        await expectLater(
          () => registry.resolve(_remoteTrack('youtube_music', 'x')),
          throwsA(isA<DownloadException>()),
        );
        final audiusResolved = await registry.resolve(
          _remoteTrack('audius', 'y'),
        );
        expect(audiusResolved.providerId, 'audius');

        // Unknown provider rejected cleanly.
        final unknownElig = registry.checkEligibility(
          _remoteTrack('other', 'z'),
        );
        expect(unknownElig.isEligible, isFalse);

        // Local track rejected cleanly.
        const localTrack = UiTrack(
          id: 'local-1',
          title: 'Local',
          artist: 'A',
          album: 'B',
          duration: Duration(minutes: 2),
          audioFormat: 'FLAC',
          filePath: '/music/a.flac',
        );
        expect(registry.checkEligibility(localTrack).isEligible, isFalse);
      },
    );
  });
}

class _AlwaysFailAdapter implements ProviderDownloadAdapter {
  _AlwaysFailAdapter(this.providerId);

  @override
  final String providerId;

  @override
  String get displayName => 'Failing Provider';

  @override
  List<String> get supportedFormats => const ['M4A'];

  @override
  DownloadEligibility checkEligibility(UiTrack track) =>
      DownloadEligibility.eligible(providerId: providerId);

  @override
  Future<ResolvedDownloadSource> resolveDownloadSource(
    UiTrack track, {
    bool forceRefresh = false,
  }) async {
    throw StateError('Simulated provider outage');
  }
}
