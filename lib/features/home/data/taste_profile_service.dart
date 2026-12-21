import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/services/json_store.dart';
import '../../../core/utils/platform_env.dart';
import '../../player/domain/ui_track.dart';
import '../domain/recommendation_engine.dart';

/// Local-only persistence service for behavioral taste signals
/// (`sonora_taste_profile.json`). Never uploads personal data.
class TasteProfileService {
  const TasteProfileService();

  static const String _fileName = 'sonora_taste_profile.json';

  static Map<String, dynamic>? _testStore;

  @visibleForTesting
  static void setTestData(Map<String, dynamic>? data) {
    _testStore = data != null ? Map<String, dynamic>.from(data) : null;
  }

  @visibleForTesting
  static void resetForTesting() {
    _testStore = null;
  }

  Future<TasteProfileSnapshot> load() async {
    try {
      final decoded = isFlutterTest
          ? _testStore
          : await readJsonFile(_fileName);
      if (decoded == null || decoded.isEmpty) {
        return const TasteProfileSnapshot(isHydrated: true);
      }
      return TasteProfileSnapshot.fromJson(decoded);
    } catch (_) {
      return const TasteProfileSnapshot(isHydrated: true);
    }
  }

  Future<void> save(TasteProfileSnapshot snapshot) async {
    try {
      if (isFlutterTest) {
        _testStore = snapshot.toJson();
        return;
      }
      await writeJsonFile(_fileName, snapshot.toJson());
    } catch (_) {
      // Best-effort local persistence; must never block UI or playback.
    }
  }

  Future<void> clear() async {
    try {
      if (isFlutterTest) {
        _testStore = null;
        return;
      }
      await writeJsonFile(_fileName, const <String, dynamic>{});
    } catch (_) {}
  }
}

/// Riverpod notifier governing local taste signals with debounced disk writes
/// and a bounded history window ([maxSignals]).
class TasteProfileNotifier extends Notifier<TasteProfileSnapshot> {
  static const int maxSignals = 300;
  static const Duration _saveDebounce = Duration(seconds: 3);
  static const _service = TasteProfileService();

  Timer? _persistTimer;
  bool _hasLocalMutation = false;

  @override
  TasteProfileSnapshot build() {
    ref.onDispose(() {
      _persistTimer?.cancel();
      _persistTimer = null;
    });

    if (!isFlutterTest) {
      unawaited(_hydrate());
    }
    return const TasteProfileSnapshot();
  }

  Future<void> _hydrate() async {
    final loaded = await _service.load();
    if (!ref.mounted || _hasLocalMutation) return;
    state = loaded;
  }

  void _schedulePersist() {
    _hasLocalMutation = true;
    if (isFlutterTest) {
      unawaited(_service.save(state));
      return;
    }
    _persistTimer?.cancel();
    _persistTimer = Timer(_saveDebounce, () {
      if (!ref.mounted) return;
      unawaited(_service.save(state));
    });
  }

  void _appendSignal(TasteSignalEntry entry) {
    final updated = [entry, ...state.signals];
    final bounded = updated.length > maxSignals
        ? updated.sublist(0, maxSignals)
        : updated;
    state = state.copyWith(signals: List.unmodifiable(bounded));
    _schedulePersist();
  }

  void recordCompletion(
    UiTrack track, {
    required int playedMs,
    required int durationMs,
    bool fromRecommendation = false,
  }) {
    _appendSignal(
      TasteSignalEntry(
        trackId: track.canonicalId,
        artist: track.artist,
        title: track.title,
        album: track.album,
        type: TasteSignalType.completion,
        timestamp: DateTime.now(),
        playedMs: playedMs,
        durationMs: durationMs,
      ),
    );
    if (fromRecommendation) {
      state = state.copyWith(recCompletions: state.recCompletions + 1);
    }
  }

  void recordQuickSkip(
    UiTrack track, {
    required int playedMs,
    required int durationMs,
    bool fromRecommendation = false,
  }) {
    _appendSignal(
      TasteSignalEntry(
        trackId: track.canonicalId,
        artist: track.artist,
        title: track.title,
        album: track.album,
        type: TasteSignalType.quickSkip,
        timestamp: DateTime.now(),
        playedMs: playedMs,
        durationMs: durationMs,
      ),
    );
    if (fromRecommendation) {
      state = state.copyWith(recQuickSkips: state.recQuickSkips + 1);
    }
  }

  void recordBrowse({required String artist, String album = ''}) {
    final trimmed = artist.trim();
    if (trimmed.isEmpty) return;
    _appendSignal(
      TasteSignalEntry(
        trackId: 'browse:${trimmed.toLowerCase()}',
        artist: trimmed,
        title: album.isNotEmpty ? album : trimmed,
        album: album,
        type: TasteSignalType.browse,
        timestamp: DateTime.now(),
      ),
    );
  }

  void recordRecommendationClick() {
    state = state.copyWith(recClicks: state.recClicks + 1);
    _schedulePersist();
  }

  /// Atomically resets all locally stored behavioral taste signals.
  Future<void> clearAll() async {
    _persistTimer?.cancel();
    _persistTimer = null;
    _hasLocalMutation = true;
    state = const TasteProfileSnapshot(isHydrated: true);
    await _service.clear();
  }
}

final tasteProfileProvider =
    NotifierProvider<TasteProfileNotifier, TasteProfileSnapshot>(
      TasteProfileNotifier.new,
    );

final recommendationEngineProvider = Provider<RecommendationEngine>(
  (ref) => const RecommendationEngine(),
);
