import 'package:material_ui/material_ui.dart';
import '../../../shared/widgets/sonora_artwork_collage.dart';
import '../../player/domain/media_source_ref.dart';
import '../../player/domain/ui_track.dart';

/// Serializes a [UiTrack] for persistent online collection storage.
/// Never stores temporary signed stream URLs.
Map<String, dynamic> uiTrackToJson(UiTrack track) {
  return {
    'id': track.canonicalId,
    'title': track.title,
    'artist': track.artist,
    'album': track.album,
    'durationMs': track.duration.inMilliseconds,
    'audioFormat': track.audioFormat,
    'sampleRate': track.sampleRate,
    'bitDepth': track.bitDepth,
    'artworkUrl': track.artworkUrl,
    'providerId': track.providerId,
    'externalId': track.externalId,
    'licenseInfo': track.licenseInfo,
    'attributionUrl': track.attributionUrl,
    'isLiveStream': track.isLiveStream,
  };
}

/// Deserializes a [UiTrack] from persistent online collection storage.
UiTrack uiTrackFromJson(Map<String, dynamic> json) {
  final providerId = json['providerId'] as String?;
  final externalId = json['externalId'] as String?;
  final isLive = json['isLiveStream'] as bool? ?? false;
  final hasRemote =
      providerId != null &&
      providerId.isNotEmpty &&
      externalId != null &&
      externalId.isNotEmpty;

  return UiTrack(
    id: (json['id'] as String?) ?? 'unknown',
    title: (json['title'] as String?) ?? 'Unknown Title',
    artist: (json['artist'] as String?) ?? 'Unknown Artist',
    album: (json['album'] as String?) ?? 'Single',
    duration: Duration(
      milliseconds: (json['durationMs'] as num?)?.toInt() ?? 0,
    ),
    audioFormat: (json['audioFormat'] as String?) ?? 'STREAM',
    sampleRate: (json['sampleRate'] as String?) ?? '44.1 kHz',
    bitDepth: (json['bitDepth'] as String?) ?? 'Stream',
    artworkUrl: json['artworkUrl'] as String?,
    providerId: providerId,
    externalId: externalId,
    licenseInfo: json['licenseInfo'] as String?,
    attributionUrl: json['attributionUrl'] as String?,
    isLiveStream: isLive,
    sourceRef: hasRemote
        ? RemoteMediaSource(
            providerId: providerId,
            externalId: externalId,
            isLiveStream: isLive,
          )
        : null,
  );
}

@immutable
class OnlinePlaylist {
  const OnlinePlaylist({
    required this.id,
    required this.name,
    this.description = '',
    this.isPublic = false,
    this.artworkUrl,
    this.coverImagePath,
    this.tracks = const [],
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String name;
  final String description;
  final bool isPublic;
  final String? artworkUrl;
  final String? coverImagePath;
  final List<UiTrack> tracks;
  final DateTime createdAt;
  final DateTime updatedAt;

  bool get hasCustomCover =>
      (coverImagePath != null && coverImagePath!.trim().isNotEmpty) ||
      (artworkUrl != null && artworkUrl!.trim().isNotEmpty);

  List<ArtworkSource> get collageArtworkSources {
    final seen = <String>{};
    final result = <ArtworkSource>[];
    for (final track in tracks) {
      final src = ArtworkSource(path: track.artworkPath, url: track.artworkUrl);
      final key = src.dedupeKey;
      if (key == null) continue;
      if (seen.add(key)) {
        result.add(src);
        if (result.length == 4) break;
      }
    }
    return result;
  }

  String? get effectiveArtworkUrl {
    if (artworkUrl != null && artworkUrl!.isNotEmpty) return artworkUrl;
    for (final track in tracks) {
      if (track.artworkUrl != null && track.artworkUrl!.isNotEmpty) {
        return track.artworkUrl;
      }
    }
    return null;
  }

  OnlinePlaylist copyWith({
    String? id,
    String? name,
    String? description,
    bool? isPublic,
    String? artworkUrl,
    String? coverImagePath,
    bool clearCoverImage = false,
    List<UiTrack>? tracks,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return OnlinePlaylist(
      id: id ?? this.id,
      name: name ?? this.name,
      description: description ?? this.description,
      isPublic: isPublic ?? this.isPublic,
      artworkUrl: artworkUrl ?? this.artworkUrl,
      coverImagePath: clearCoverImage
          ? null
          : (coverImagePath ?? this.coverImagePath),
      tracks: tracks ?? this.tracks,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'description': description,
    'isPublic': isPublic,
    'artworkUrl': artworkUrl,
    'coverImagePath': coverImagePath,
    'tracks': tracks.map(uiTrackToJson).toList(),
    'createdAt': createdAt.toIso8601String(),
    'updatedAt': updatedAt.toIso8601String(),
  };

  factory OnlinePlaylist.fromJson(Map<String, dynamic> json) {
    final rawTracks = json['tracks'] as List<dynamic>? ?? const [];
    return OnlinePlaylist(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? 'Untitled Playlist',
      description: json['description'] as String? ?? '',
      isPublic: json['isPublic'] as bool? ?? false,
      artworkUrl: json['artworkUrl'] as String?,
      coverImagePath: json['coverImagePath'] as String?,
      tracks: rawTracks
          .whereType<Map<String, dynamic>>()
          .map(uiTrackFromJson)
          .toList(),
      createdAt:
          DateTime.tryParse(json['createdAt'] as String? ?? '') ??
          DateTime.now(),
      updatedAt:
          DateTime.tryParse(json['updatedAt'] as String? ?? '') ??
          DateTime.now(),
    );
  }
}

@immutable
class SavedAlbum {
  const SavedAlbum({
    required this.id,
    required this.title,
    required this.artist,
    this.artworkUrl,
    this.tracks = const [],
    required this.savedAt,
  });

  final String id;
  final String title;
  final String artist;
  final String? artworkUrl;
  final List<UiTrack> tracks;
  final DateTime savedAt;

  String? get effectiveArtworkUrl {
    if (artworkUrl != null && artworkUrl!.trim().isNotEmpty) return artworkUrl;
    for (final track in tracks) {
      if (track.artworkUrl != null && track.artworkUrl!.trim().isNotEmpty) {
        return track.artworkUrl;
      }
    }
    return null;
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'artist': artist,
    'artworkUrl': artworkUrl,
    'tracks': tracks.map(uiTrackToJson).toList(),
    'savedAt': savedAt.toIso8601String(),
  };

  factory SavedAlbum.fromJson(Map<String, dynamic> json) {
    final rawTracks = json['tracks'] as List<dynamic>? ?? const [];
    return SavedAlbum(
      id: json['id'] as String? ?? '',
      title: json['title'] as String? ?? 'Unknown Album',
      artist: json['artist'] as String? ?? 'Unknown Artist',
      artworkUrl: json['artworkUrl'] as String?,
      tracks: rawTracks
          .whereType<Map<String, dynamic>>()
          .map(uiTrackFromJson)
          .toList(),
      savedAt:
          DateTime.tryParse(json['savedAt'] as String? ?? '') ?? DateTime.now(),
    );
  }
}

@immutable
class FollowedArtist {
  const FollowedArtist({
    required this.id,
    required this.name,
    this.artworkUrl,
    required this.followedAt,
  });

  final String id;
  final String name;
  final String? artworkUrl;
  final DateTime followedAt;

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'artworkUrl': artworkUrl,
    'followedAt': followedAt.toIso8601String(),
  };

  factory FollowedArtist.fromJson(Map<String, dynamic> json) {
    return FollowedArtist(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? 'Unknown Artist',
      artworkUrl: json['artworkUrl'] as String?,
      followedAt:
          DateTime.tryParse(json['followedAt'] as String? ?? '') ??
          DateTime.now(),
    );
  }
}

@immutable
class SavedRadioStation {
  const SavedRadioStation({
    required this.id,
    required this.name,
    required this.seedQuery,
    this.artworkUrl,
    required this.createdAt,
  });

  final String id;
  final String name;
  final String seedQuery;
  final String? artworkUrl;
  final DateTime createdAt;

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'seedQuery': seedQuery,
    'artworkUrl': artworkUrl,
    'createdAt': createdAt.toIso8601String(),
  };

  factory SavedRadioStation.fromJson(Map<String, dynamic> json) {
    return SavedRadioStation(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? 'Radio Station',
      seedQuery: json['seedQuery'] as String? ?? '',
      artworkUrl: json['artworkUrl'] as String?,
      createdAt:
          DateTime.tryParse(json['createdAt'] as String? ?? '') ??
          DateTime.now(),
    );
  }
}

@immutable
class ListeningHistoryEntry {
  const ListeningHistoryEntry({required this.track, required this.playedAt});

  final UiTrack track;
  final DateTime playedAt;

  Map<String, dynamic> toJson() => {
    'track': uiTrackToJson(track),
    'playedAt': playedAt.toIso8601String(),
  };

  factory ListeningHistoryEntry.fromJson(Map<String, dynamic> json) {
    return ListeningHistoryEntry(
      track: uiTrackFromJson(
        (json['track'] as Map<String, dynamic>?) ?? const {},
      ),
      playedAt:
          DateTime.tryParse(json['playedAt'] as String? ?? '') ??
          DateTime.now(),
    );
  }
}

@immutable
class UserProfile {
  const UserProfile({
    this.displayName = 'Listener',
    this.username = 'sonora_listener',
    this.bio = '',
    this.avatarPath,
    this.avatarColorValue = 0xFFE8C5C9,
    this.avatarZoom = 1.0,
    this.avatarOffsetX = 0.0,
    this.avatarOffsetY = 0.0,
    this.bannerColorValue = 0xFF3E3034,
  });

  final String displayName;
  final String username;
  final String bio;
  final String? avatarPath;
  final int avatarColorValue;
  final double avatarZoom;
  final double avatarOffsetX;
  final double avatarOffsetY;
  final int bannerColorValue;

  UserProfile copyWith({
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
    return UserProfile(
      displayName: displayName ?? this.displayName,
      username: username ?? this.username,
      bio: bio ?? this.bio,
      avatarPath: clearAvatarPath ? null : (avatarPath ?? this.avatarPath),
      avatarColorValue: avatarColorValue ?? this.avatarColorValue,
      avatarZoom: avatarZoom ?? this.avatarZoom,
      avatarOffsetX: avatarOffsetX ?? this.avatarOffsetX,
      avatarOffsetY: avatarOffsetY ?? this.avatarOffsetY,
      bannerColorValue: bannerColorValue ?? this.bannerColorValue,
    );
  }

  Map<String, dynamic> toJson() => {
    'displayName': displayName,
    'username': username,
    'bio': bio,
    'avatarPath': avatarPath,
    'avatarColorValue': avatarColorValue,
    'avatarZoom': avatarZoom,
    'avatarOffsetX': avatarOffsetX,
    'avatarOffsetY': avatarOffsetY,
    'bannerColorValue': bannerColorValue,
  };

  factory UserProfile.fromJson(Map<String, dynamic> json) {
    return UserProfile(
      displayName: (json['displayName'] as String?)?.trim().isNotEmpty == true
          ? json['displayName'] as String
          : 'Listener',
      username: (json['username'] as String?)?.trim().isNotEmpty == true
          ? json['username'] as String
          : 'sonora_listener',
      bio: (json['bio'] as String?) ?? '',
      avatarPath: json['avatarPath'] as String?,
      avatarColorValue:
          (json['avatarColorValue'] as num?)?.toInt() ?? 0xFFE8C5C9,
      avatarZoom: ((json['avatarZoom'] as num?)?.toDouble() ?? 1.0).clamp(
        1.0,
        3.0,
      ),
      avatarOffsetX: ((json['avatarOffsetX'] as num?)?.toDouble() ?? 0.0).clamp(
        -1.0,
        1.0,
      ),
      avatarOffsetY: ((json['avatarOffsetY'] as num?)?.toDouble() ?? 0.0).clamp(
        -1.0,
        1.0,
      ),
      bannerColorValue:
          (json['bannerColorValue'] as num?)?.toInt() ?? 0xFF3E3034,
    );
  }
}
