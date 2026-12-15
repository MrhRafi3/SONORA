import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../player/domain/ui_track.dart';
import '../data/online_collection_service.dart';
import '../domain/collection_models.dart';

@immutable
class OnlineCollectionState {
  const OnlineCollectionState({
    this.likedSongs = const [],
    this.savedAlbums = const [],
    this.followedArtists = const [],
    this.playlists = const [],
    this.recentlyPlayed = const [],
    this.listeningHistory = const [],
    this.savedRadioStations = const [],
    this.recentSearches = const [],
    this.profile = const UserProfile(),
    this.totalPlays = 0,
    this.totalListeningSeconds = 0,
    this.artistPlayCounts = const {},
    this.isHydrated = false,
  });

  final List<UiTrack> likedSongs;
  final List<SavedAlbum> savedAlbums;
  final List<FollowedArtist> followedArtists;
  final List<OnlinePlaylist> playlists;
  final List<UiTrack> recentlyPlayed;
  final List<ListeningHistoryEntry> listeningHistory;
  final List<SavedRadioStation> savedRadioStations;
  final List<String> recentSearches;
  final UserProfile profile;
  final int totalPlays;
  final int totalListeningSeconds;
  final Map<String, int> artistPlayCounts;
  final bool isHydrated;

  bool isLiked(String canonicalId) =>
      likedSongs.any((t) => t.canonicalId == canonicalId);

  bool isAlbumSaved(String id) => savedAlbums.any((a) => a.id == id);

  bool isArtistFollowed(String name) {
    final norm = name.trim().toLowerCase();
    return followedArtists.any((a) => a.name.trim().toLowerCase() == norm);
  }

  OnlinePlaylist? playlistById(String id) {
    for (final p in playlists) {
      if (p.id == id) return p;
    }
    return null;
  }

  List<MapEntry<String, int>> get topArtists {
    final entries = artistPlayCounts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return entries.take(5).toList();
  }

  OnlineCollectionState copyWith({
    List<UiTrack>? likedSongs,
    List<SavedAlbum>? savedAlbums,
    List<FollowedArtist>? followedArtists,
    List<OnlinePlaylist>? playlists,
    List<UiTrack>? recentlyPlayed,
    List<ListeningHistoryEntry>? listeningHistory,
    List<SavedRadioStation>? savedRadioStations,
    List<String>? recentSearches,
    UserProfile? profile,
    int? totalPlays,
    int? totalListeningSeconds,
    Map<String, int>? artistPlayCounts,
    bool? isHydrated,
  }) {
    return OnlineCollectionState(
      likedSongs: likedSongs ?? this.likedSongs,
      savedAlbums: savedAlbums ?? this.savedAlbums,
      followedArtists: followedArtists ?? this.followedArtists,
      playlists: playlists ?? this.playlists,
      recentlyPlayed: recentlyPlayed ?? this.recentlyPlayed,
      listeningHistory: listeningHistory ?? this.listeningHistory,
      savedRadioStations: savedRadioStations ?? this.savedRadioStations,
      recentSearches: recentSearches ?? this.recentSearches,
      profile: profile ?? this.profile,
      totalPlays: totalPlays ?? this.totalPlays,
      totalListeningSeconds:
          totalListeningSeconds ?? this.totalListeningSeconds,
      artistPlayCounts: artistPlayCounts ?? this.artistPlayCounts,
      isHydrated: isHydrated ?? this.isHydrated,
    );
  }

  Map<String, dynamic> toJson() => {
    'likedSongs': likedSongs.map(uiTrackToJson).toList(),
    'savedAlbums': savedAlbums.map((a) => a.toJson()).toList(),
    'followedArtists': followedArtists.map((a) => a.toJson()).toList(),
    'playlists': playlists.map((p) => p.toJson()).toList(),
    'recentlyPlayed': recentlyPlayed.map(uiTrackToJson).toList(),
    'listeningHistory': listeningHistory.map((h) => h.toJson()).toList(),
    'savedRadioStations': savedRadioStations.map((r) => r.toJson()).toList(),
    'recentSearches': recentSearches,
    'profile': profile.toJson(),
    'totalPlays': totalPlays,
    'totalListeningSeconds': totalListeningSeconds,
    'artistPlayCounts': artistPlayCounts,
  };

  factory OnlineCollectionState.fromJson(Map<String, dynamic> json) {
    final rawLikes = json['likedSongs'] as List<dynamic>? ?? const [];
    final rawAlbums = json['savedAlbums'] as List<dynamic>? ?? const [];
    final rawArtists = json['followedArtists'] as List<dynamic>? ?? const [];
    final rawPlaylists = json['playlists'] as List<dynamic>? ?? const [];
    final rawRecent = json['recentlyPlayed'] as List<dynamic>? ?? const [];
    final rawHistory = json['listeningHistory'] as List<dynamic>? ?? const [];
    final rawRadios = json['savedRadioStations'] as List<dynamic>? ?? const [];
    final rawSearches = json['recentSearches'] as List<dynamic>? ?? const [];
    final rawCounts =
        json['artistPlayCounts'] as Map<String, dynamic>? ?? const {};

    return OnlineCollectionState(
      likedSongs: rawLikes
          .whereType<Map<String, dynamic>>()
          .map(uiTrackFromJson)
          .toList(),
      savedAlbums: rawAlbums
          .whereType<Map<String, dynamic>>()
          .map(SavedAlbum.fromJson)
          .toList(),
      followedArtists: rawArtists
          .whereType<Map<String, dynamic>>()
          .map(FollowedArtist.fromJson)
          .toList(),
      playlists: rawPlaylists
          .whereType<Map<String, dynamic>>()
          .map(OnlinePlaylist.fromJson)
          .toList(),
      recentlyPlayed: rawRecent
          .whereType<Map<String, dynamic>>()
          .map(uiTrackFromJson)
          .toList(),
      listeningHistory: rawHistory
          .whereType<Map<String, dynamic>>()
          .map(ListeningHistoryEntry.fromJson)
          .toList(),
      savedRadioStations: rawRadios
          .whereType<Map<String, dynamic>>()
          .map(SavedRadioStation.fromJson)
          .toList(),
      recentSearches: rawSearches.map((e) => e.toString()).toList(),
      profile: UserProfile.fromJson(
        (json['profile'] as Map<String, dynamic>?) ?? const {},
      ),
      totalPlays: (json['totalPlays'] as num?)?.toInt() ?? 0,
      totalListeningSeconds:
          (json['totalListeningSeconds'] as num?)?.toInt() ?? 0,
      artistPlayCounts: rawCounts.map(
        (k, v) => MapEntry(k, (v as num?)?.toInt() ?? 0),
      ),
      isHydrated: true,
    );
  }
}

class OnlineCollectionNotifier extends Notifier<OnlineCollectionState> {
  static const _service = OnlineCollectionService();
  bool _hasLocalMutation = false;

  @override
  OnlineCollectionState build() {
    if (!Platform.environment.containsKey('FLUTTER_TEST')) {
      unawaited(_hydrate());
    }
    return const OnlineCollectionState();
  }

  Future<void> _hydrate() async {
    final json = await _service.load();
    if (!ref.mounted || _hasLocalMutation) return;
    if (json.isEmpty) {
      state = state.copyWith(isHydrated: true);
      return;
    }
    state = OnlineCollectionState.fromJson(json);
  }

  void _persist() {
    _hasLocalMutation = true;
    if (!Platform.environment.containsKey('FLUTTER_TEST')) {
      unawaited(_service.save(state.toJson()));
    }
  }

  // --- Liked Songs ---

  bool toggleLike(UiTrack track) {
    final id = track.canonicalId;
    final exists = state.likedSongs.any((t) => t.canonicalId == id);
    final updated = exists
        ? state.likedSongs.where((t) => t.canonicalId != id).toList()
        : [track.copyWith(isFavorite: true), ...state.likedSongs];
    state = state.copyWith(likedSongs: List.unmodifiable(updated));
    _persist();
    return !exists;
  }

  // --- Saved Albums ---

  bool toggleSaveAlbum(SavedAlbum album) {
    final exists = state.savedAlbums.any((a) => a.id == album.id);
    final updated = exists
        ? state.savedAlbums.where((a) => a.id != album.id).toList()
        : [album, ...state.savedAlbums];
    state = state.copyWith(savedAlbums: List.unmodifiable(updated));
    _persist();
    return !exists;
  }

  // --- Followed Artists ---

  bool toggleFollowArtist(FollowedArtist artist) {
    final norm = artist.name.trim().toLowerCase();
    final exists = state.followedArtists.any(
      (a) => a.name.trim().toLowerCase() == norm,
    );
    final updated = exists
        ? state.followedArtists
              .where((a) => a.name.trim().toLowerCase() != norm)
              .toList()
        : [artist, ...state.followedArtists];
    state = state.copyWith(followedArtists: List.unmodifiable(updated));
    _persist();
    return !exists;
  }

  // --- Playlists ---

  OnlinePlaylist createPlaylist({
    required String name,
    String description = '',
    bool isPublic = false,
    String? coverImagePath,
    List<UiTrack> initialTracks = const [],
  }) {
    final now = DateTime.now();
    final playlist = OnlinePlaylist(
      id: 'pl_${now.microsecondsSinceEpoch}',
      name: name.trim().isEmpty ? 'New Playlist' : name.trim(),
      description: description.trim(),
      isPublic: isPublic,
      coverImagePath: coverImagePath,
      tracks: List.unmodifiable(initialTracks),
      createdAt: now,
      updatedAt: now,
    );
    state = state.copyWith(
      playlists: List.unmodifiable([playlist, ...state.playlists]),
    );
    _persist();
    return playlist;
  }

  void updatePlaylist({
    required String playlistId,
    String? name,
    String? description,
    bool? isPublic,
    String? coverImagePath,
    bool clearCoverImage = false,
  }) {
    final updated = state.playlists.map((p) {
      if (p.id != playlistId) return p;
      return p.copyWith(
        name: name?.trim().isNotEmpty == true ? name!.trim() : p.name,
        description: description?.trim() ?? p.description,
        isPublic: isPublic ?? p.isPublic,
        coverImagePath: coverImagePath,
        clearCoverImage: clearCoverImage,
        updatedAt: DateTime.now(),
      );
    }).toList();
    state = state.copyWith(playlists: List.unmodifiable(updated));
    _persist();
  }

  void deletePlaylist(String playlistId) {
    state = state.copyWith(
      playlists: List.unmodifiable(
        state.playlists.where((p) => p.id != playlistId).toList(),
      ),
    );
    _persist();
  }

  /// Adds [track] to [playlistId]. Returns `true` if added, `false` if duplicate
  /// (unless [allowDuplicate] is true).
  bool addTrackToPlaylist(
    String playlistId,
    UiTrack track, {
    bool allowDuplicate = false,
  }) {
    var added = false;
    final updated = state.playlists.map((p) {
      if (p.id != playlistId) return p;
      final exists = p.tracks.any((t) => t.canonicalId == track.canonicalId);
      if (exists && !allowDuplicate) {
        return p;
      }
      added = true;
      return p.copyWith(
        tracks: List.unmodifiable([...p.tracks, track]),
        updatedAt: DateTime.now(),
      );
    }).toList();
    if (added) {
      state = state.copyWith(playlists: List.unmodifiable(updated));
      _persist();
    }
    return added;
  }

  void removeTrackFromPlaylist(String playlistId, int index) {
    final updated = state.playlists.map((p) {
      if (p.id != playlistId) return p;
      if (index < 0 || index >= p.tracks.length) return p;
      final nextTracks = List<UiTrack>.from(p.tracks)..removeAt(index);
      return p.copyWith(
        tracks: List.unmodifiable(nextTracks),
        updatedAt: DateTime.now(),
      );
    }).toList();
    state = state.copyWith(playlists: List.unmodifiable(updated));
    _persist();
  }

  void reorderPlaylistTracks(String playlistId, int oldIndex, int newIndex) {
    final updated = state.playlists.map((p) {
      if (p.id != playlistId) return p;
      if (oldIndex < 0 || oldIndex >= p.tracks.length) return p;
      var target = newIndex;
      if (target > oldIndex) target -= 1;
      if (target < 0 || target >= p.tracks.length) return p;
      final nextTracks = List<UiTrack>.from(p.tracks);
      final item = nextTracks.removeAt(oldIndex);
      nextTracks.insert(target, item);
      return p.copyWith(
        tracks: List.unmodifiable(nextTracks),
        updatedAt: DateTime.now(),
      );
    }).toList();
    state = state.copyWith(playlists: List.unmodifiable(updated));
    _persist();
  }

  // --- Listening History & Stats ---

  void recordPlay(UiTrack track) {
    final recent = [
      track,
      ...state.recentlyPlayed.where((t) => t.canonicalId != track.canonicalId),
    ].take(25).toList();

    final history = [
      ListeningHistoryEntry(track: track, playedAt: DateTime.now()),
      ...state.listeningHistory,
    ].take(100).toList();

    final counts = Map<String, int>.from(state.artistPlayCounts);
    final artistKey = track.artist.trim();
    if (artistKey.isNotEmpty) {
      counts[artistKey] = (counts[artistKey] ?? 0) + 1;
    }

    state = state.copyWith(
      recentlyPlayed: List.unmodifiable(recent),
      listeningHistory: List.unmodifiable(history),
      totalPlays: state.totalPlays + 1,
      totalListeningSeconds:
          state.totalListeningSeconds + track.duration.inSeconds.clamp(15, 600),
      artistPlayCounts: Map.unmodifiable(counts),
    );
    _persist();
  }

  void clearHistory() {
    state = state.copyWith(
      recentlyPlayed: const [],
      listeningHistory: const [],
    );
    _persist();
  }

  // --- Radio Stations ---

  void saveRadioStation(SavedRadioStation station) {
    final exists = state.savedRadioStations.any((r) => r.id == station.id);
    if (exists) return;
    state = state.copyWith(
      savedRadioStations: List.unmodifiable([
        station,
        ...state.savedRadioStations,
      ]),
    );
    _persist();
  }

  void removeRadioStation(String id) {
    state = state.copyWith(
      savedRadioStations: List.unmodifiable(
        state.savedRadioStations.where((r) => r.id != id).toList(),
      ),
    );
    _persist();
  }

  // --- Recent Searches ---

  void addRecentSearch(String query) {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return;
    final next = [
      trimmed,
      ...state.recentSearches.where(
        (q) => q.toLowerCase() != trimmed.toLowerCase(),
      ),
    ].take(12).toList();
    state = state.copyWith(recentSearches: List.unmodifiable(next));
    _persist();
  }

  void removeRecentSearch(String query) {
    state = state.copyWith(
      recentSearches: List.unmodifiable(
        state.recentSearches.where((q) => q != query).toList(),
      ),
    );
    _persist();
  }

  void clearRecentSearches() {
    state = state.copyWith(recentSearches: const []);
    _persist();
  }

  // --- Profile ---

  void updateProfile({
    String? displayName,
    String? username,
    String? bio,
    String? avatarPath,
    bool clearAvatarPath = false,
    int? avatarColorValue,
    double? avatarZoom,
    double? avatarOffsetX,
    double? avatarOffsetY,
    int? bannerColorValue,
  }) {
    state = state.copyWith(
      profile: state.profile.copyWith(
        displayName: displayName,
        username: username,
        bio: bio,
        avatarPath: avatarPath,
        clearAvatarPath: clearAvatarPath,
        avatarColorValue: avatarColorValue,
        avatarZoom: avatarZoom,
        avatarOffsetX: avatarOffsetX,
        avatarOffsetY: avatarOffsetY,
        bannerColorValue: bannerColorValue,
      ),
    );
    _persist();
  }

  void resetProfileToDefault() {
    state = state.copyWith(profile: const UserProfile());
    _persist();
  }
}

final onlineCollectionProvider =
    NotifierProvider<OnlineCollectionNotifier, OnlineCollectionState>(
      OnlineCollectionNotifier.new,
    );
