import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import '../../collection/presentation/collection_providers.dart';
import '../../player/domain/ui_track.dart';

/// Type of behavioral signal recorded locally on device.
enum TasteSignalType { completion, quickSkip, browse }

/// Configurable initial heuristic weights and guardrails for local
/// recommendation scoring.
@immutable
class RecommendationConfig {
  const RecommendationConfig({
    this.likeWeight = 4.0,
    this.followArtistWeight = 3.5,
    this.completionWeight = 2.5,
    this.playlistWeight = 2.2,
    this.browseWeight = 1.0,
    this.searchWeight = 0.8,
    this.quickSkipWeight = -1.0,
    this.repeatedSkipPenalty = -3.0,
    this.halfLifeDays = 21.0,
    this.maxCountedCompletionsPerTrackPerDay = 2,
    this.maxCountedCompletionsPerTrack = 10,
    this.maxArtistScoreCeiling = 24.0,
    this.maxTracksPerArtistPerShelf = 2,
    this.recentPlayCooldownHours = 24,
    this.maturityThreshold = 25.0,
    this.minManualSkipMs = 5000,
    this.maxQuickSkipMs = 25000,
    this.quickSkipMaxRatio = 0.20,
    this.completionMinRatio = 0.75,
    this.completionMinAbsoluteMs = 120000,
    this.repeatedSkipThreshold = 3,
  });

  final double likeWeight;
  final double followArtistWeight;
  final double completionWeight;
  final double playlistWeight;
  final double browseWeight;
  final double searchWeight;
  final double quickSkipWeight;
  final double repeatedSkipPenalty;
  final double halfLifeDays;
  final int maxCountedCompletionsPerTrackPerDay;
  final int maxCountedCompletionsPerTrack;
  final double maxArtistScoreCeiling;
  final int maxTracksPerArtistPerShelf;
  final int recentPlayCooldownHours;
  final double maturityThreshold;
  final int minManualSkipMs;
  final int maxQuickSkipMs;
  final double quickSkipMaxRatio;
  final double completionMinRatio;
  final int completionMinAbsoluteMs;
  final int repeatedSkipThreshold;
}

/// Single local behavioral event (never uploaded).
@immutable
class TasteSignalEntry {
  const TasteSignalEntry({
    required this.trackId,
    required this.artist,
    required this.title,
    required this.type,
    required this.timestamp,
    this.album = '',
    this.playedMs = 0,
    this.durationMs = 0,
  });

  final String trackId;
  final String artist;
  final String title;
  final String album;
  final TasteSignalType type;
  final DateTime timestamp;
  final int playedMs;
  final int durationMs;

  double get listenRatio =>
      durationMs > 0 ? (playedMs / durationMs).clamp(0.0, 1.0) : 0.0;

  Map<String, dynamic> toJson() => {
    'trackId': trackId,
    'artist': artist,
    'title': title,
    'album': album,
    'type': type.name,
    'timestamp': timestamp.toIso8601String(),
    'playedMs': playedMs,
    'durationMs': durationMs,
  };

  factory TasteSignalEntry.fromJson(Map<String, dynamic> json) {
    final rawType = (json['type'] as String?) ?? 'completion';
    final parsedType = TasteSignalType.values.firstWhere(
      (t) => t.name == rawType,
      orElse: () => TasteSignalType.completion,
    );
    return TasteSignalEntry(
      trackId: (json['trackId'] as String?) ?? '',
      artist: (json['artist'] as String?) ?? '',
      title: (json['title'] as String?) ?? '',
      album: (json['album'] as String?) ?? '',
      type: parsedType,
      timestamp:
          DateTime.tryParse((json['timestamp'] as String?) ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0),
      playedMs: (json['playedMs'] as num?)?.toInt() ?? 0,
      durationMs: (json['durationMs'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Immutable snapshot of locally recorded taste signals and offline evaluation
/// counters.
@immutable
class TasteProfileSnapshot {
  const TasteProfileSnapshot({
    this.signals = const [],
    this.recClicks = 0,
    this.recCompletions = 0,
    this.recQuickSkips = 0,
    this.isHydrated = false,
  });

  final List<TasteSignalEntry> signals;
  final int recClicks;
  final int recCompletions;
  final int recQuickSkips;
  final bool isHydrated;

  TasteProfileSnapshot copyWith({
    List<TasteSignalEntry>? signals,
    int? recClicks,
    int? recCompletions,
    int? recQuickSkips,
    bool? isHydrated,
  }) {
    return TasteProfileSnapshot(
      signals: signals ?? this.signals,
      recClicks: recClicks ?? this.recClicks,
      recCompletions: recCompletions ?? this.recCompletions,
      recQuickSkips: recQuickSkips ?? this.recQuickSkips,
      isHydrated: isHydrated ?? this.isHydrated,
    );
  }

  Map<String, dynamic> toJson() => {
    'signals': signals.map((s) => s.toJson()).toList(),
    'recClicks': recClicks,
    'recCompletions': recCompletions,
    'recQuickSkips': recQuickSkips,
  };

  factory TasteProfileSnapshot.fromJson(Map<String, dynamic> json) {
    final rawSignals = json['signals'] as List<dynamic>? ?? const [];
    return TasteProfileSnapshot(
      signals: rawSignals
          .whereType<Map<String, dynamic>>()
          .map(TasteSignalEntry.fromJson)
          .toList(growable: false),
      recClicks: (json['recClicks'] as num?)?.toInt() ?? 0,
      recCompletions: (json['recCompletions'] as num?)?.toInt() ?? 0,
      recQuickSkips: (json['recQuickSkips'] as num?)?.toInt() ?? 0,
      isHydrated: true,
    );
  }
}

/// Result of ranking and blending personalized vs. exploration candidates.
@immutable
class RecommendationResult {
  const RecommendationResult({
    required this.tracks,
    required this.maturity,
    required this.seedArtists,
    required this.diversityRatio,
  });

  final List<UiTrack> tracks;
  final double maturity;
  final List<String> seedArtists;
  final double diversityRatio;
}

/// Pure local-first recommendation engine.
///
/// Computes decayed artist affinities, skip penalties, repeat-play caps,
/// gradual cold-start→personalized maturity, and artist-diverse candidate
/// blending without uploading any personal data.
class RecommendationEngine {
  const RecommendationEngine({this.config = const RecommendationConfig()});

  final RecommendationConfig config;

  static String primaryArtistOf(String rawArtist) {
    final first = rawArtist.split(RegExp(r'[,&•]')).first.trim();
    return first.toLowerCase();
  }

  static String displayArtistOf(String rawArtist) {
    return rawArtist.split(RegExp(r'[,&•]')).first.trim();
  }

  double _decay(DateTime timestamp, DateTime now) {
    final ageHours = now.difference(timestamp).inMinutes / 60.0;
    if (ageHours <= 0) return 1.0;
    final ageDays = ageHours / 24.0;
    return math.pow(0.5, ageDays / config.halfLifeDays).toDouble();
  }

  /// Classifies whether an active listening segment counts as a completion.
  bool isCompletedListen({required int playedMs, required int durationMs}) {
    if (playedMs <= 0) return false;
    if (playedMs >= config.completionMinAbsoluteMs) return true;
    if (durationMs <= 0) return false;
    return (playedMs / durationMs) >= config.completionMinRatio;
  }

  /// Classifies whether a manual skip counts as a negative quick-skip signal.
  ///
  /// Accidental rapid skips (`< minManualSkipMs`), paused time, and buffering
  /// states must not trigger this.
  bool isManualQuickSkip({
    required int playedMs,
    required int durationMs,
    required bool isManualNext,
    required bool isBufferingOrError,
  }) {
    if (!isManualNext || isBufferingOrError) return false;
    if (playedMs < config.minManualSkipMs) return false;
    if (playedMs >= config.maxQuickSkipMs) return false;
    if (durationMs > 0 && (playedMs / durationMs) >= config.quickSkipMaxRatio) {
      return false;
    }
    return true;
  }

  /// Computes normalized artist -> display-name + affinity score (capped per artist).
  Map<String, ({String displayName, double score})> computeArtistAffinities({
    required OnlineCollectionState collection,
    required TasteProfileSnapshot tasteProfile,
    required DateTime now,
  }) {
    final scores = <String, double>{};
    final displayNames = <String, String>{};

    void addScore(String rawArtist, double delta) {
      final norm = primaryArtistOf(rawArtist);
      if (norm.isEmpty || norm == 'unknown artist') return;
      displayNames.putIfAbsent(norm, () => displayArtistOf(rawArtist));
      scores[norm] = (scores[norm] ?? 0.0) + delta;
    }

    // 1. Liked songs (strong positive).
    for (final track in collection.likedSongs) {
      addScore(track.artist, config.likeWeight);
    }

    // 2. Followed artists (strong positive).
    for (final artist in collection.followedArtists) {
      addScore(artist.name, config.followArtistWeight);
    }

    // 3. Playlist additions (positive curation).
    final seenPlaylistPairs = <String>{};
    for (final playlist in collection.playlists) {
      for (final track in playlist.tracks) {
        final pairKey = '${playlist.id}::${track.canonicalId}';
        if (seenPlaylistPairs.add(pairKey)) {
          addScore(track.artist, config.playlistWeight);
        }
      }
    }

    // 4. Behavioral signals with exponential time decay & repeat-play cap.
    final completionsByTrack = <String, int>{};
    final completionsByTrackDay = <String, int>{};
    final skipsByTrack = <String, int>{};

    // Process newest first so per-day / per-track caps prioritize recent activity.
    final orderedSignals = List<TasteSignalEntry>.from(tasteProfile.signals)
      ..sort((a, b) => b.timestamp.compareTo(a.timestamp));

    for (final entry in orderedSignals) {
      final decay = _decay(entry.timestamp, now);
      switch (entry.type) {
        case TasteSignalType.completion:
          final dayKey =
              '${entry.trackId}::${entry.timestamp.year}-${entry.timestamp.month}-${entry.timestamp.day}';
          final dayCount = completionsByTrackDay[dayKey] ?? 0;
          if (dayCount >= config.maxCountedCompletionsPerTrackPerDay) {
            continue;
          }
          final totalCount = completionsByTrack[entry.trackId] ?? 0;
          if (totalCount >= config.maxCountedCompletionsPerTrack) {
            continue;
          }
          completionsByTrackDay[dayKey] = dayCount + 1;
          completionsByTrack[entry.trackId] = totalCount + 1;

          // Logarithmic damping for repeated plays of the same track.
          final marginal =
              math.log(totalCount + 2) / math.ln2 -
              math.log(totalCount + 1) / math.ln2;
          addScore(entry.artist, config.completionWeight * marginal * decay);
        case TasteSignalType.quickSkip:
          skipsByTrack[entry.trackId] = (skipsByTrack[entry.trackId] ?? 0) + 1;
          addScore(entry.artist, config.quickSkipWeight * decay * 0.5);
        case TasteSignalType.browse:
          addScore(entry.artist, config.browseWeight * decay);
      }
    }

    // 5. Recent searches (mild exploratory signal, never equivalent to a like).
    for (var i = 0; i < collection.recentSearches.length; i++) {
      final q = collection.recentSearches[i].trim();
      if (q.length < 2) continue;
      final recencyFactor = math.max(0.35, 1.0 - (i * 0.08));
      addScore(q, config.searchWeight * recencyFactor);
    }

    // Apply per-artist ceiling so one artist cannot dominate everything.
    final result = <String, ({String displayName, double score})>{};
    for (final entry in scores.entries) {
      final clamped = entry.value.clamp(-10.0, config.maxArtistScoreCeiling);
      result[entry.key] = (
        displayName: displayNames[entry.key] ?? entry.key,
        score: clamped,
      );
    }
    return result;
  }

  /// Computes track-level skip penalties and 24h repeat suppression cooldowns.
  Map<String, double> computeTrackPenalties({
    required OnlineCollectionState collection,
    required TasteProfileSnapshot tasteProfile,
    required DateTime now,
  }) {
    final penalties = <String, double>{};
    final skipCounts = <String, int>{};
    final completedIds = <String>{};

    for (final entry in tasteProfile.signals) {
      final decay = _decay(entry.timestamp, now);
      if (entry.type == TasteSignalType.completion) {
        completedIds.add(entry.trackId);
      } else if (entry.type == TasteSignalType.quickSkip) {
        skipCounts[entry.trackId] = (skipCounts[entry.trackId] ?? 0) + 1;
        penalties[entry.trackId] =
            (penalties[entry.trackId] ?? 0.0) +
            (config.quickSkipWeight * decay);
      }
    }

    for (final entry in skipCounts.entries) {
      if (entry.value >= config.repeatedSkipThreshold &&
          !completedIds.contains(entry.key)) {
        penalties[entry.key] =
            (penalties[entry.key] ?? 0.0) + config.repeatedSkipPenalty;
      }
    }

    // Soft cooldown for recently played tracks within last 24h.
    final cooldownCutoff = now.subtract(
      Duration(hours: config.recentPlayCooldownHours),
    );
    for (final hist in collection.listeningHistory) {
      if (hist.playedAt.isAfter(cooldownCutoff)) {
        final id = hist.track.canonicalId;
        penalties[id] = (penalties[id] ?? 0.0) - 2.0;
      }
    }

    return penalties;
  }

  /// Computes gradual personalization maturity (`0.0` = cold start, `1.0` = established).
  double computeMaturity({
    required OnlineCollectionState collection,
    required TasteProfileSnapshot tasteProfile,
    required DateTime now,
  }) {
    final affinities = computeArtistAffinities(
      collection: collection,
      tasteProfile: tasteProfile,
      now: now,
    );
    var totalPositive = 0.0;
    for (final entry in affinities.values) {
      if (entry.score > 0) {
        totalPositive += entry.score;
      }
    }
    return (totalPositive / config.maturityThreshold).clamp(0.0, 1.0);
  }

  /// Returns top positive-affinity artist names suitable for bounded candidate lookup.
  List<String> selectSeedArtists({
    required OnlineCollectionState collection,
    required TasteProfileSnapshot tasteProfile,
    required DateTime now,
    int limit = 4,
  }) {
    final affinities = computeArtistAffinities(
      collection: collection,
      tasteProfile: tasteProfile,
      now: now,
    );
    final positive = affinities.values.where((v) => v.score >= 1.5).toList()
      ..sort((a, b) => b.score.compareTo(a.score));
    return positive.take(limit).map((v) => v.displayName).toList();
  }

  /// Ranks and blends personalized candidates with general catalog candidates,
  /// enforcing artist diversity caps and repeat suppression.
  RecommendationResult rankAndBlendCandidates({
    required List<UiTrack> personalizedCandidates,
    required List<UiTrack> catalogCandidates,
    required OnlineCollectionState collection,
    required TasteProfileSnapshot tasteProfile,
    required DateTime now,
    int limit = 16,
  }) {
    final affinities = computeArtistAffinities(
      collection: collection,
      tasteProfile: tasteProfile,
      now: now,
    );
    final penalties = computeTrackPenalties(
      collection: collection,
      tasteProfile: tasteProfile,
      now: now,
    );
    final maturity = computeMaturity(
      collection: collection,
      tasteProfile: tasteProfile,
      now: now,
    );
    final seedArtists = selectSeedArtists(
      collection: collection,
      tasteProfile: tasteProfile,
      now: now,
    );

    final likedIds = collection.likedSongs.map((t) => t.canonicalId).toSet();

    double scoreTrack(UiTrack track, {required bool fromPersonalizedPool}) {
      final artistNorm = primaryArtistOf(track.artist);
      final artistScore = affinities[artistNorm]?.score ?? 0.0;
      final trackPenalty = penalties[track.canonicalId] ?? 0.0;
      final likedBonus = likedIds.contains(track.canonicalId) ? 1.2 : 0.0;
      final poolBonus = fromPersonalizedPool ? (1.5 * maturity) : 0.5;
      return artistScore + trackPenalty + likedBonus + poolBonus;
    }

    final seenIds = <String>{};
    final seenTitleArtist = <String>{};
    final scoredPersonal = <({UiTrack track, double score})>[];
    final scoredExplore = <({UiTrack track, double score})>[];

    bool acceptUnique(UiTrack track) {
      if (!seenIds.add(track.canonicalId)) return false;
      final key =
          '${track.title.trim().toLowerCase()}::${primaryArtistOf(track.artist)}';
      return seenTitleArtist.add(key);
    }

    for (final t in personalizedCandidates) {
      if (!acceptUnique(t)) continue;
      scoredPersonal.add((
        track: t,
        score: scoreTrack(t, fromPersonalizedPool: true),
      ));
    }
    for (final t in catalogCandidates) {
      if (!acceptUnique(t)) continue;
      scoredExplore.add((
        track: t,
        score: scoreTrack(t, fromPersonalizedPool: false),
      ));
    }

    scoredPersonal.sort((a, b) => b.score.compareTo(a.score));
    scoredExplore.sort((a, b) => b.score.compareTo(a.score));

    // Target personalized share ramps smoothly from 0% -> 75% (always keeping >= 25% exploration).
    final personalizedShare = maturity < 0.15
        ? 0.0
        : (0.45 + 0.30 * ((maturity - 0.15) / 0.85)).clamp(0.0, 0.75);
    final targetPersonal = (limit * personalizedShare).round();

    final selected = <UiTrack>[];
    final artistCounts = <String, int>{};

    bool tryAdd(UiTrack track) {
      final norm = primaryArtistOf(track.artist);
      final count = artistCounts[norm] ?? 0;
      if (count >= config.maxTracksPerArtistPerShelf) return false;
      artistCounts[norm] = count + 1;
      selected.add(track);
      return true;
    }

    var pIdx = 0;
    var eIdx = 0;
    var personalAdded = 0;

    // Interleave personalized and exploration picks for balanced shelves.
    while (selected.length < limit &&
        (pIdx < scoredPersonal.length || eIdx < scoredExplore.length)) {
      final wantPersonal =
          personalAdded < targetPersonal && pIdx < scoredPersonal.length;
      if (wantPersonal) {
        if (tryAdd(scoredPersonal[pIdx++].track)) {
          personalAdded++;
        }
      } else if (eIdx < scoredExplore.length) {
        tryAdd(scoredExplore[eIdx++].track);
      } else if (pIdx < scoredPersonal.length) {
        tryAdd(scoredPersonal[pIdx++].track);
      }
    }

    final diversityRatio = selected.isEmpty
        ? 0.0
        : artistCounts.length / selected.length;

    return RecommendationResult(
      tracks: List.unmodifiable(selected),
      maturity: maturity,
      seedArtists: List.unmodifiable(seedArtists),
      diversityRatio: diversityRatio,
    );
  }
}
