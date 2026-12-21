import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import '../utils/platform_env.dart';

/// Threshold below which a low-storage warning is shown in Storage Settings.
const int kLowStorageWarningBytes = 250 * 1024 * 1024;

/// Snapshot of platform-reported network transport and validation capabilities.
@immutable
class PlatformNetworkSnapshot {
  const PlatformNetworkSnapshot({
    required this.hasNetwork,
    required this.hasInternet,
    required this.isValidated,
    required this.isCaptivePortal,
    required this.isWifi,
  });

  factory PlatformNetworkSnapshot.fromMap(Map<dynamic, dynamic> map) {
    return PlatformNetworkSnapshot(
      hasNetwork: map['hasNetwork'] == true,
      hasInternet: map['hasInternet'] == true,
      isValidated: map['isValidated'] == true,
      isCaptivePortal: map['isCaptivePortal'] == true,
      isWifi: map['isWifi'] == true,
    );
  }

  final bool hasNetwork;
  final bool hasInternet;
  final bool isValidated;
  final bool isCaptivePortal;
  final bool isWifi;
}

/// Injectable bridge for OS network state and free storage inspection.
abstract class PlatformNetworkBridge {
  Future<PlatformNetworkSnapshot?> getNetworkStatus();
  Stream<PlatformNetworkSnapshot> watchNetworkChanges();
  Future<int?> getAvailableStorageBytes();
}

/// Android `MethodChannel`/`EventChannel` implementation backed by `MainActivity.kt`.
class MethodChannelNetworkBridge implements PlatformNetworkBridge {
  const MethodChannelNetworkBridge();

  static const MethodChannel _systemChannel = MethodChannel(
    'com.mrhrafi3.sonora/system',
  );
  static const EventChannel _eventsChannel = EventChannel(
    'com.mrhrafi3.sonora/network_events',
  );

  @override
  Future<PlatformNetworkSnapshot?> getNetworkStatus() async {
    if (!isAndroid || isFlutterTest) return null;
    try {
      final raw = await _systemChannel.invokeMethod<Map<dynamic, dynamic>>(
        'getNetworkStatus',
      );
      return raw == null ? null : PlatformNetworkSnapshot.fromMap(raw);
    } catch (_) {
      return null;
    }
  }

  @override
  Stream<PlatformNetworkSnapshot> watchNetworkChanges() {
    if (!isAndroid || isFlutterTest) return const Stream.empty();
    return _eventsChannel
        .receiveBroadcastStream()
        .where((event) => event is Map)
        .map(
          (event) =>
              PlatformNetworkSnapshot.fromMap(event as Map<dynamic, dynamic>),
        )
        .handleError((_) {});
  }

  @override
  Future<int?> getAvailableStorageBytes() async {
    if (!isAndroid || isFlutterTest) return null;
    try {
      return await _systemChannel.invokeMethod<int>('getAvailableStorageBytes');
    } catch (_) {
      return null;
    }
  }
}

/// Injectable HTTP reachability probe returning true when real Internet responds.
typedef InternetReachabilityProbe = Future<bool> Function();

/// Result of a connectivity verification check.
@immutable
class ConnectivityCheckResult {
  const ConnectivityCheckResult({required this.isOnline, required this.isWifi});

  final bool isOnline;
  final bool isWifi;
}

/// Reliable, deduplicated connectivity service verifying actual Internet
/// reachability (captive portals, Wi-Fi without Internet, timeouts, retries).
class ConnectivityService {
  ConnectivityService({
    PlatformNetworkBridge? bridge,
    InternetReachabilityProbe? reachabilityProbe,
    http.Client? httpClient,
    this.cacheTtl = const Duration(seconds: 10),
    this.probeTimeout = const Duration(milliseconds: 2500),
    DateTime Function()? clock,
    bool? bypassInTest,
  }) : _bridge = bridge ?? const MethodChannelNetworkBridge(),
       _customProbe = reachabilityProbe,
       _httpClient = httpClient,
       _ownsHttpClient = httpClient == null && reachabilityProbe == null,
       _clock = clock ?? DateTime.now,
       _bypassInTest =
           bypassInTest ??
           (isFlutterTest && bridge == null && reachabilityProbe == null);

  final PlatformNetworkBridge _bridge;
  final InternetReachabilityProbe? _customProbe;
  http.Client? _httpClient;
  final bool _ownsHttpClient;
  final Duration cacheTtl;
  final Duration probeTimeout;
  final DateTime Function() _clock;
  final bool _bypassInTest;

  static final Uri _probeUri = Uri.parse(
    'https://clients3.google.com/generate_204',
  );

  ConnectivityCheckResult? _cached;
  DateTime? _cachedAt;
  Future<ConnectivityCheckResult>? _inFlight;

  Stream<PlatformNetworkSnapshot> watchNetworkChanges() =>
      _bridge.watchNetworkChanges();

  Future<int?> getAvailableStorageBytes() => _bridge.getAvailableStorageBytes();

  /// Checks real Internet reachability with TTL caching & in-flight dedupe.
  Future<ConnectivityCheckResult> checkConnectivity({
    bool force = false,
  }) async {
    if (_bypassInTest) {
      return const ConnectivityCheckResult(isOnline: true, isWifi: true);
    }

    final now = _clock();
    if (!force &&
        _cached != null &&
        _cachedAt != null &&
        now.difference(_cachedAt!) < cacheTtl) {
      return _cached!;
    }

    final pending = _inFlight;
    if (pending != null) return pending;

    final future = _executeCheck();
    _inFlight = future;
    try {
      final result = await future;
      _cached = result;
      _cachedAt = _clock();
      return result;
    } finally {
      _inFlight = null;
    }
  }

  Future<ConnectivityCheckResult> _executeCheck() async {
    final snapshot = await _bridge.getNetworkStatus();
    if (snapshot != null) {
      if (!snapshot.hasNetwork ||
          !snapshot.hasInternet ||
          snapshot.isCaptivePortal) {
        return ConnectivityCheckResult(
          isOnline: false,
          isWifi: snapshot.isWifi,
        );
      }
      if (snapshot.isValidated) {
        return ConnectivityCheckResult(isOnline: true, isWifi: snapshot.isWifi);
      }
      final reachable = await _probeWithRetry();
      return ConnectivityCheckResult(
        isOnline: reachable,
        isWifi: snapshot.isWifi,
      );
    }

    final reachable = await _probeWithRetry();
    return ConnectivityCheckResult(isOnline: reachable, isWifi: true);
  }

  Future<bool> _probeWithRetry() async {
    final probe = _customProbe;
    for (var attempt = 0; attempt < 2; attempt++) {
      try {
        if (probe != null) {
          if (await probe()) return true;
        } else {
          final client = _httpClient ??= http.Client();
          final response = await client.head(_probeUri).timeout(probeTimeout);
          if (response.statusCode == 204 ||
              (response.statusCode >= 200 && response.statusCode < 300)) {
            return true;
          }
          // Non-2xx (e.g. 302 captive portal redirect) means no open Internet.
          return false;
        }
      } on TimeoutException {
        if (attempt == 0) continue;
      } catch (_) {
        return false;
      }
    }
    return false;
  }

  void dispose() {
    if (_ownsHttpClient) {
      _httpClient?.close();
      _httpClient = null;
    }
  }
}

/// Immutable reactive connectivity and storage availability snapshot.
@immutable
class ConnectivityState {
  const ConnectivityState({
    this.isOnline = true,
    this.isWifi = true,
    this.hasChecked = false,
    this.showBackOnlineBanner = false,
    this.availableStorageBytes,
  });

  final bool isOnline;
  final bool isWifi;
  final bool hasChecked;
  final bool showBackOnlineBanner;
  final int? availableStorageBytes;

  bool get isLowStorage =>
      availableStorageBytes != null &&
      availableStorageBytes! < kLowStorageWarningBytes;

  ConnectivityState copyWith({
    bool? isOnline,
    bool? isWifi,
    bool? hasChecked,
    bool? showBackOnlineBanner,
    int? availableStorageBytes,
  }) {
    return ConnectivityState(
      isOnline: isOnline ?? this.isOnline,
      isWifi: isWifi ?? this.isWifi,
      hasChecked: hasChecked ?? this.hasChecked,
      showBackOnlineBanner: showBackOnlineBanner ?? this.showBackOnlineBanner,
      availableStorageBytes:
          availableStorageBytes ?? this.availableStorageBytes,
    );
  }
}

final connectivityServiceProvider = Provider<ConnectivityService>((ref) {
  final service = ConnectivityService();
  ref.onDispose(service.dispose);
  return service;
});

/// Lifecycle-safe connectivity notifier with debounce and transition tracking.
///
/// Never triggers navigation automatically when Internet returns; instead sets
/// [ConnectivityState.showBackOnlineBanner] for manual user action.
class ConnectivityNotifier extends Notifier<ConnectivityState> {
  StreamSubscription<PlatformNetworkSnapshot>? _subscription;
  Timer? _debounceTimer;

  ConnectivityService get _service => ref.read(connectivityServiceProvider);

  @override
  ConnectivityState build() {
    final service = ref.watch(connectivityServiceProvider);
    _subscription?.cancel();
    _subscription = service.watchNetworkChanges().listen((_) {
      _debounceTimer?.cancel();
      _debounceTimer = Timer(const Duration(milliseconds: 500), () {
        if (!ref.mounted) return;
        unawaited(refresh(force: true));
      });
    });

    ref.onDispose(() {
      _debounceTimer?.cancel();
      _debounceTimer = null;
      _subscription?.cancel();
      _subscription = null;
    });

    return const ConnectivityState();
  }

  Future<ConnectivityCheckResult> refresh({bool force = false}) async {
    final wasOffline = state.hasChecked && !state.isOnline;
    final result = await _service.checkConnectivity(force: force);
    if (!ref.mounted) return result;

    final restored = wasOffline && result.isOnline;
    state = state.copyWith(
      isOnline: result.isOnline,
      isWifi: result.isWifi,
      hasChecked: true,
      showBackOnlineBanner: restored
          ? true
          : (result.isOnline ? state.showBackOnlineBanner : false),
    );
    return result;
  }

  Future<void> refreshAvailableStorage() async {
    final bytes = await _service.getAvailableStorageBytes();
    if (!ref.mounted) return;
    if (bytes != null) {
      state = state.copyWith(availableStorageBytes: bytes);
    }
  }

  void dismissBackOnlineBanner() {
    if (state.showBackOnlineBanner) {
      state = state.copyWith(showBackOnlineBanner: false);
    }
  }
}

final connectivityProvider =
    NotifierProvider<ConnectivityNotifier, ConnectivityState>(
      ConnectivityNotifier.new,
    );
