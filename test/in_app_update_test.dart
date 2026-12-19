import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:sonora/app/theme/app_theme.dart';
import 'package:sonora/core/services/app_preferences_service.dart';
import 'package:sonora/features/settings/presentation/settings_screen.dart';
import 'package:sonora/features/update/data/github_update_service.dart';
import 'package:sonora/features/update/data/update_platform_bridge.dart';
import 'package:sonora/features/update/domain/update_models.dart';
import 'package:sonora/features/update/presentation/update_dialog.dart';
import 'package:sonora/features/update/presentation/update_notifier.dart';

class _FakePlatformBridge implements UpdatePlatformBridge {
  _FakePlatformBridge({
    this.canInstall = true,
    this.cacheDir,
    this.supportsApkInstall = true,
    this.supportsCheck = true,
    this.abis = const <String>['arm64-v8a', 'armeabi-v7a'],
  });

  final List<String> abis;
  final InstalledAppVersion installed = const InstalledAppVersion(
    versionName: '1.0.2',
    versionCode: 3,
  );
  bool canInstall;
  final bool supportsApkInstall;
  final bool supportsCheck;
  bool openedSettings = false;
  String? installedApkPath;
  final Directory? cacheDir;

  @override
  bool get supportsInAppApkInstall => supportsApkInstall;

  @override
  bool get supportsUpdateCheck => supportsCheck;

  @override
  Future<List<String>> getSupportedAbis() async => abis;

  @override
  Future<InstalledAppVersion> getInstalledVersion() async => installed;

  @override
  Future<bool> canRequestPackageInstalls() async => canInstall;

  @override
  Future<bool> openUnknownAppSourcesSettings() async {
    openedSettings = true;
    return true;
  }

  @override
  Future<bool> installApk(String filePath) async {
    installedApkPath = filePath;
    return true;
  }

  @override
  Future<Directory> getUpdatesCacheDirectory() async {
    if (cacheDir != null) return cacheDir!;
    return Directory.systemTemp.createTemp('sonora_update_test_');
  }
}

List<Map<String, dynamic>> _sampleReleasesPayload({
  String tagName = 'v1.0.3',
  bool draft = false,
  bool prerelease = false,
  List<Map<String, dynamic>>? assets,
}) {
  return <Map<String, dynamic>>[
    <String, dynamic>{
      'tag_name': tagName,
      'name': 'SONORA $tagName',
      'body': '- In-app updater improvements\n- Stability fixes',
      'html_url': 'https://github.com/MrhRafi3/SONORA/releases/tag/$tagName',
      'draft': draft,
      'prerelease': prerelease,
      'published_at': '2026-12-15T10:00:00Z',
      'assets': assets ?? _defaultReleaseAssets(tagName),
    },
  ];
}

List<Map<String, dynamic>> _defaultReleaseAssets(String tagName) {
  return <Map<String, dynamic>>[
    <String, dynamic>{
      'name': 'app-arm64-v8a-release.apk',
      'browser_download_url':
          'https://github.com/MrhRafi3/SONORA/releases/download/$tagName/app-arm64-v8a-release.apk',
      'size': 12237807,
    },
    <String, dynamic>{
      'name': 'app-armeabi-v7a-release.apk',
      'browser_download_url':
          'https://github.com/MrhRafi3/SONORA/releases/download/$tagName/app-armeabi-v7a-release.apk',
      'size': 11891801,
    },
    <String, dynamic>{
      'name': 'app-x86_64-release.apk',
      'browser_download_url':
          'https://github.com/MrhRafi3/SONORA/releases/download/$tagName/app-x86_64-release.apk',
      'size': 12519172,
    },
    <String, dynamic>{
      'name': 'app-release.apk',
      'browser_download_url':
          'https://github.com/MrhRafi3/SONORA/releases/download/$tagName/app-release.apk',
      'size': 31891860,
    },
    <String, dynamic>{
      'name': 'SHA256SUMS',
      'browser_download_url':
          'https://github.com/MrhRafi3/SONORA/releases/download/$tagName/SHA256SUMS',
      'size': 320,
    },
  ];
}

void main() {
  setUp(() {
    AppPreferencesService.setTestPreferences(<String, dynamic>{});
  });

  tearDown(() {
    AppPreferencesService.resetForTesting();
  });

  group('SemanticVersion comparison', () {
    test('compares versions numerically rather than alphabetically', () {
      final v102 = SemanticVersion.tryParse('v1.0.2')!;
      final v1010 = SemanticVersion.tryParse('v1.0.10')!;
      final v110 = SemanticVersion.tryParse('1.1.0+4')!;
      final v102Beta = SemanticVersion.tryParse('1.0.2-beta.1')!;

      expect(v1010 > v102, isTrue);
      expect(v110 > v1010, isTrue);
      expect(v102 > v102Beta, isTrue);
      expect(v102 == SemanticVersion.tryParse('1.0.2+3'), isTrue);
    });
  });

  group('ABI APK selection', () {
    final assets = _defaultReleaseAssets('v1.0.3')
        .map(
          (a) => ReleaseAsset(
            name: a['name'] as String,
            downloadUrl: a['browser_download_url'] as String,
            sizeBytes: a['size'] as int,
          ),
        )
        .toList();

    test('selects arm64-v8a, armeabi-v7a, and x86_64 cleanly', () {
      expect(
        GitHubUpdateService.selectCompatibleApk(
          assets: assets,
          supportedAbis: const ['arm64-v8a', 'armeabi-v7a'],
        )?.asset.name,
        'app-arm64-v8a-release.apk',
      );
      expect(
        GitHubUpdateService.selectCompatibleApk(
          assets: assets,
          supportedAbis: const ['armeabi-v7a'],
        )?.asset.name,
        'app-armeabi-v7a-release.apk',
      );
      expect(
        GitHubUpdateService.selectCompatibleApk(
          assets: assets,
          supportedAbis: const ['x86_64'],
        )?.asset.name,
        'app-x86_64-release.apk',
      );
    });

    test('falls back to Universal APK for unknown or unsupported ABIs', () {
      final selected = GitHubUpdateService.selectCompatibleApk(
        assets: assets,
        supportedAbis: const ['riscv64'],
      );
      expect(selected?.asset.name, 'app-release.apk');
      expect(selected?.abiLabel, 'Universal');
    });

    test('never selects an incompatible ABI APK when Universal is absent', () {
      final arm64Only = assets
          .where((a) => a.name == 'app-arm64-v8a-release.apk')
          .toList();
      final selected = GitHubUpdateService.selectCompatibleApk(
        assets: arm64Only,
        supportedAbis: const ['armeabi-v7a'],
      );
      expect(selected, isNull);
    });
  });

  group('GitHubUpdateService API & Integrity', () {
    test(
      'ignores drafts and prereleases and picks highest stable release',
      () async {
        final client = MockClient((request) async {
          final payload = <Map<String, dynamic>>[
            ..._sampleReleasesPayload(tagName: 'v1.0.5', draft: true),
            ..._sampleReleasesPayload(tagName: 'v1.0.4-rc.1', prerelease: true),
            ..._sampleReleasesPayload(tagName: 'v1.0.3'),
          ];
          return http.Response(jsonEncode(payload), 200);
        });

        final service = GitHubUpdateService(httpClient: client);
        final latest = await service.fetchLatestStableRelease(
          supportedAbis: const ['arm64-v8a'],
        );

        expect(latest, isNotNull);
        expect(latest!.tagName, 'v1.0.3');
        expect(latest.selectedApk?.name, 'app-arm64-v8a-release.apk');
        expect(latest.checksumAsset?.name, 'SHA256SUMS');
      },
    );

    test('throws offline and server errors cleanly', () async {
      final offlineService = GitHubUpdateService(
        httpClient: MockClient(
          (_) async => throw const SocketException('No network'),
        ),
      );
      await expectLater(
        offlineService.fetchLatestStableRelease(
          supportedAbis: const ['arm64-v8a'],
        ),
        throwsA(
          isA<UpdateException>().having(
            (e) => e.kind,
            'kind',
            UpdateErrorKind.offline,
          ),
        ),
      );

      final serverErrorService = GitHubUpdateService(
        httpClient: MockClient(
          (_) async => http.Response('Internal Error', 503),
        ),
      );
      await expectLater(
        serverErrorService.fetchLatestStableRelease(
          supportedAbis: const ['arm64-v8a'],
        ),
        throwsA(
          isA<UpdateException>().having(
            (e) => e.kind,
            'kind',
            UpdateErrorKind.serverError,
          ),
        ),
      );
    });

    test(
      'verifies valid SHA-256 and rejects invalid checksum with cleanup',
      () async {
        final tempDir = await Directory.systemTemp.createTemp(
          'sonora_dl_test_',
        );
        addTearDown(() => tempDir.delete(recursive: true));

        final apkBytes = utf8.encode('FAKE-SIGNED-APK-CONTENT-1234567890');
        final expectedHash = sha256.convert(apkBytes).toString();
        const apkName = 'app-arm64-v8a-release.apk';

        final validClient = MockClient.streaming((request, bodyStream) async {
          if (request.url.path.endsWith('SHA256SUMS')) {
            final sums = utf8.encode('$expectedHash  $apkName\n');
            return http.StreamedResponse(Stream.value(sums), 200);
          }
          return http.StreamedResponse(
            Stream.fromIterable(<List<int>>[
              apkBytes.sublist(0, 10),
              apkBytes.sublist(10),
            ]),
            200,
            contentLength: apkBytes.length,
          );
        });

        final service = GitHubUpdateService(httpClient: validClient);
        final progressUpdates = <int>[];
        final apkAsset = ReleaseAsset(
          name: apkName,
          downloadUrl:
              'https://github.com/MrhRafi3/SONORA/releases/download/v1.0.3/$apkName',
          sizeBytes: apkBytes.length,
        );
        const sumsAsset = ReleaseAsset(
          name: 'SHA256SUMS',
          downloadUrl:
              'https://github.com/MrhRafi3/SONORA/releases/download/v1.0.3/SHA256SUMS',
          sizeBytes: 100,
        );

        final downloaded = await service.downloadAndVerifyApk(
          apkAsset: apkAsset,
          checksumAsset: sumsAsset,
          targetDir: tempDir,
          cancelToken: UpdateCancelToken(),
          onProgress: (received, _) => progressUpdates.add(received),
        );
        expect(await downloaded.exists(), isTrue);
        expect(progressUpdates, isNotEmpty);

        // Now test invalid checksum rejection and cleanup.
        final badClient = MockClient.streaming((request, _) async {
          if (request.url.path.endsWith('SHA256SUMS')) {
            final wrongHash = '0' * 64;
            return http.StreamedResponse(
              Stream.value(utf8.encode('$wrongHash  $apkName\n')),
              200,
            );
          }
          return http.StreamedResponse(
            Stream.value(apkBytes),
            200,
            contentLength: apkBytes.length,
          );
        });

        final badService = GitHubUpdateService(httpClient: badClient);
        await expectLater(
          badService.downloadAndVerifyApk(
            apkAsset: apkAsset,
            checksumAsset: sumsAsset,
            targetDir: tempDir,
            cancelToken: UpdateCancelToken(),
            onProgress: (_, _) {},
          ),
          throwsA(
            isA<UpdateException>().having(
              (e) => e.kind,
              'kind',
              UpdateErrorKind.checksumMismatch,
            ),
          ),
        );
        expect(
          await File(p.join(tempDir.path, '$apkName.part')).exists(),
          isFalse,
        );
      },
    );

    test(
      'supports download cancellation and removes incomplete .part file',
      () async {
        final tempDir = await Directory.systemTemp.createTemp(
          'sonora_cancel_test_',
        );
        addTearDown(() => tempDir.delete(recursive: true));

        const apkName = 'app-arm64-v8a-release.apk';
        final cancelToken = UpdateCancelToken();

        final client = MockClient.streaming((request, _) async {
          if (request.url.path.endsWith('SHA256SUMS')) {
            final sums = utf8.encode('${'a' * 64}  $apkName\n');
            return http.StreamedResponse(Stream.value(sums), 200);
          }
          final controller = StreamController<List<int>>();
          controller.add(List<int>.filled(64, 1));
          Future<void>.delayed(const Duration(milliseconds: 10), () {
            cancelToken.cancel();
            controller.add(List<int>.filled(64, 2));
            controller.close();
          });
          return http.StreamedResponse(
            controller.stream,
            200,
            contentLength: 128,
          );
        });

        final service = GitHubUpdateService(httpClient: client);
        await expectLater(
          service.downloadAndVerifyApk(
            apkAsset: const ReleaseAsset(
              name: apkName,
              downloadUrl:
                  'https://github.com/MrhRafi3/SONORA/releases/download/v1.0.3/app-arm64-v8a-release.apk',
              sizeBytes: 128,
            ),
            checksumAsset: const ReleaseAsset(
              name: 'SHA256SUMS',
              downloadUrl:
                  'https://github.com/MrhRafi3/SONORA/releases/download/v1.0.3/SHA256SUMS',
              sizeBytes: 100,
            ),
            targetDir: tempDir,
            cancelToken: cancelToken,
            onProgress: (_, _) {},
          ),
          throwsA(
            isA<UpdateException>().having(
              (e) => e.kind,
              'kind',
              UpdateErrorKind.downloadCancelled,
            ),
          ),
        );
        expect(
          await File(p.join(tempDir.path, '$apkName.part')).exists(),
          isFalse,
        );
      },
    );
  });

  group('UpdateNotifier & UI', () {
    test(
      'handles up-to-date, available, and permission-required install flow',
      () async {
        final tempDir = await Directory.systemTemp.createTemp(
          'sonora_notifier_test_',
        );
        addTearDown(() => tempDir.delete(recursive: true));

        final apkBytes = utf8.encode('SIGNED-RELEASE-BINARY');
        final hash = sha256.convert(apkBytes).toString();
        final bridge = _FakePlatformBridge(
          canInstall: false,
          cacheDir: tempDir,
        );

        final client = MockClient.streaming((request, _) async {
          if (request.url.path.endsWith('/releases')) {
            return http.StreamedResponse(
              Stream.value(
                utf8.encode(
                  jsonEncode(_sampleReleasesPayload(tagName: 'v1.0.3')),
                ),
              ),
              200,
            );
          }
          if (request.url.path.endsWith('SHA256SUMS')) {
            return http.StreamedResponse(
              Stream.value(utf8.encode('$hash  app-arm64-v8a-release.apk\n')),
              200,
            );
          }
          return http.StreamedResponse(
            Stream.value(apkBytes),
            200,
            contentLength: apkBytes.length,
          );
        });

        final container = ProviderContainer(
          overrides: [
            updatePlatformBridgeProvider.overrideWithValue(bridge),
            githubUpdateServiceProvider.overrideWithValue(
              GitHubUpdateService(httpClient: client),
            ),
          ],
        );
        addTearDown(container.dispose);

        await container
            .read(updateProvider.notifier)
            .checkForUpdates(manual: true);
        var state = container.read(updateProvider);
        expect(state.stage, UpdateStage.available);
        expect(state.shouldPromptDialog, isTrue);

        await container.read(updateProvider.notifier).startDownloadAndInstall();
        state = container.read(updateProvider);
        expect(state.stage, UpdateStage.awaitingPermission);
        expect(bridge.installedApkPath, isNull);

        // Simulate user granting install permission in Android Settings.
        bridge.canInstall = true;
        await container
            .read(updateProvider.notifier)
            .retryInstallAfterPermission();
        state = container.read(updateProvider);
        expect(state.stage, UpdateStage.installing);
        expect(state.installerLaunched, isTrue);
        expect(bridge.installedApkPath, isNotNull);
      },
    );

    test(
      'reports upToDate when installed version matches latest release',
      () async {
        final bridge = _FakePlatformBridge();
        final client = MockClient((_) async {
          return http.Response(
            jsonEncode(_sampleReleasesPayload(tagName: 'v1.0.2')),
            200,
          );
        });

        final container = ProviderContainer(
          overrides: [
            updatePlatformBridgeProvider.overrideWithValue(bridge),
            githubUpdateServiceProvider.overrideWithValue(
              GitHubUpdateService(httpClient: client),
            ),
          ],
        );
        addTearDown(container.dispose);

        await container
            .read(updateProvider.notifier)
            .checkForUpdates(manual: true);
        final state = container.read(updateProvider);
        expect(state.stage, UpdateStage.upToDate);
        expect(state.shouldPromptDialog, isFalse);
      },
    );

    testWidgets(
      'SonoraUpdateDialog and Settings Check for Updates render cleanly',
      (tester) async {
        final bridge = _FakePlatformBridge();
        final client = MockClient((_) async {
          return http.Response(
            jsonEncode(_sampleReleasesPayload(tagName: 'v1.0.3')),
            200,
          );
        });

        final container = ProviderContainer(
          overrides: [
            updatePlatformBridgeProvider.overrideWithValue(bridge),
            githubUpdateServiceProvider.overrideWithValue(
              GitHubUpdateService(httpClient: client),
            ),
          ],
        );
        addTearDown(container.dispose);

        await container
            .read(updateProvider.notifier)
            .checkForUpdates(manual: true);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: AppTheme.darkTheme,
              home: const Scaffold(body: SonoraUpdateDialog()),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Update Available'), findsOneWidget);
        expect(find.text('v1.0.2 → v1.0.3'), findsOneWidget);
        expect(find.text('ARM64-V8A'), findsOneWidget);
        expect(find.text('Update Now'), findsOneWidget);
        expect(find.text('Later'), findsOneWidget);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: AppTheme.darkTheme,
              home: const SettingsScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.scrollUntilVisible(
          find.byKey(const Key('settings_check_updates_tile')),
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('settings_check_updates_tile')),
          findsOneWidget,
        );
        expect(find.text('Check for Updates'), findsOneWidget);
      },
    );

    test(
      'GitHubUpdateService does not select APK when allowApkSelection is false',
      () async {
        final client = MockClient((_) async {
          return http.Response(
            jsonEncode(_sampleReleasesPayload(tagName: 'v1.0.3')),
            200,
          );
        });

        final service = GitHubUpdateService(httpClient: client);
        final latest = await service.fetchLatestStableRelease(
          supportedAbis: const <String>[],
          allowApkSelection: false,
        );

        expect(latest, isNotNull);
        expect(latest!.selectedApk, isNull);
        expect(latest.selectedAbiLabel, equals('GitHub Release'));
      },
    );

    testWidgets(
      'non-Android desktop updater never falls back to APK install and shows GitHub link',
      (tester) async {
        final bridge = _FakePlatformBridge(
          supportsApkInstall: false,
          supportsCheck: true,
          abis: const <String>[],
        );
        final client = MockClient((_) async {
          return http.Response(
            jsonEncode(_sampleReleasesPayload(tagName: 'v1.0.3')),
            200,
          );
        });

        final container = ProviderContainer(
          overrides: [
            updatePlatformBridgeProvider.overrideWithValue(bridge),
            githubUpdateServiceProvider.overrideWithValue(
              GitHubUpdateService(httpClient: client),
            ),
          ],
        );
        addTearDown(container.dispose);

        await container
            .read(updateProvider.notifier)
            .checkForUpdates(manual: true);

        var state = container.read(updateProvider);
        expect(state.stage, UpdateStage.available);
        expect(state.availableRelease?.selectedApk, isNull);

        await container.read(updateProvider.notifier).startDownloadAndInstall();
        state = container.read(updateProvider);
        expect(state.stage, UpdateStage.error);
        expect(bridge.installedApkPath, isNull);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: AppTheme.darkTheme,
              home: const Scaffold(body: SonoraUpdateDialog()),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Download on GitHub'), findsOneWidget);
        expect(find.text('Update Now'), findsNothing);
      },
    );

    test(
      'WebStubUpdatePlatformBridge skips network check and APK installation',
      () async {
        var httpCalled = false;
        final client = MockClient((_) async {
          httpCalled = true;
          return http.Response(
            jsonEncode(_sampleReleasesPayload(tagName: 'v1.0.3')),
            200,
          );
        });

        final container = ProviderContainer(
          overrides: [
            updatePlatformBridgeProvider.overrideWithValue(
              const WebStubUpdatePlatformBridge(),
            ),
            githubUpdateServiceProvider.overrideWithValue(
              GitHubUpdateService(httpClient: client),
            ),
          ],
        );
        addTearDown(container.dispose);

        await container
            .read(updateProvider.notifier)
            .checkForUpdates(manual: true);
        expect(httpCalled, isFalse);
        expect(container.read(updateProvider).stage, UpdateStage.upToDate);
      },
    );
  });
}
