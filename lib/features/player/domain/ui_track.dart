import 'package:material_ui/material_ui.dart';
import 'media_source_ref.dart';

/// Presentation-level track representation for the SONORA UI design system.
@immutable
class UiTrack {
  const UiTrack({
    required this.id,
    required this.title,
    required this.artist,
    required this.album,
    required this.duration,
    required this.audioFormat,
    this.sourceUri,
    this.filePath,
    this.sampleRate = '96 kHz',
    this.bitDepth = '24-bit',
    this.artworkColor = const Color(0xFF2C2523),
    this.accentColor = const Color(0xFFE59866),
    this.isFavorite = false,
    this.artworkPath,
    this.sourceRef,
    this.artworkUrl,
    this.providerId,
    this.externalId,
    this.licenseInfo,
    this.attributionUrl,
    this.isLiveStream = false,
  });

  final String id;
  final String title;
  final String artist;
  final String album;
  final Duration duration;
  final String audioFormat;
  final String? sourceUri;
  final String? filePath;
  final String sampleRate;
  final String bitDepth;
  final Color artworkColor;
  final Color accentColor;
  final bool isFavorite;
  final String? artworkPath;
  final MediaSourceRef? sourceRef;
  final String? artworkUrl;
  final String? providerId;
  final String? externalId;
  final String? licenseInfo;
  final String? attributionUrl;
  final bool isLiveStream;

  bool get isRemote =>
      sourceRef is RemoteMediaSource ||
      (providerId != null &&
          providerId!.isNotEmpty &&
          externalId != null &&
          externalId!.isNotEmpty);

  MediaSourceRef get effectiveSourceRef =>
      sourceRef ??
      (isRemote
          ? RemoteMediaSource(
              providerId: providerId!,
              externalId: externalId!,
              isLiveStream: isLiveStream,
            )
          : LocalMediaSource(filePath: filePath, contentUri: sourceUri));

  /// Canonical queue identity: `'remote:<providerId>:<externalId>'` for remote
  /// tracks, and [id] for local tracks.
  String get canonicalId {
    final ref = effectiveSourceRef;
    if (ref is RemoteMediaSource) return ref.canonicalId;
    return id;
  }

  String get formatBadge => '$audioFormat • $bitDepth/$sampleRate';

  String get formattedDuration {
    final minutes = duration.inMinutes;
    final seconds = duration.inSeconds % 60;
    return '$minutes:${seconds.toString().padLeft(2, '0')}';
  }

  UiTrack copyWith({
    String? id,
    String? title,
    String? artist,
    String? album,
    Duration? duration,
    String? audioFormat,
    String? sourceUri,
    String? filePath,
    String? sampleRate,
    String? bitDepth,
    Color? artworkColor,
    Color? accentColor,
    bool? isFavorite,
    String? artworkPath,
    MediaSourceRef? sourceRef,
    String? artworkUrl,
    String? providerId,
    String? externalId,
    String? licenseInfo,
    String? attributionUrl,
    bool? isLiveStream,
  }) {
    return UiTrack(
      id: id ?? this.id,
      title: title ?? this.title,
      artist: artist ?? this.artist,
      album: album ?? this.album,
      duration: duration ?? this.duration,
      audioFormat: audioFormat ?? this.audioFormat,
      sourceUri: sourceUri ?? this.sourceUri,
      filePath: filePath ?? this.filePath,
      sampleRate: sampleRate ?? this.sampleRate,
      bitDepth: bitDepth ?? this.bitDepth,
      artworkColor: artworkColor ?? this.artworkColor,
      accentColor: accentColor ?? this.accentColor,
      isFavorite: isFavorite ?? this.isFavorite,
      artworkPath: artworkPath ?? this.artworkPath,
      sourceRef: sourceRef ?? this.sourceRef,
      artworkUrl: artworkUrl ?? this.artworkUrl,
      providerId: providerId ?? this.providerId,
      externalId: externalId ?? this.externalId,
      licenseInfo: licenseInfo ?? this.licenseInfo,
      attributionUrl: attributionUrl ?? this.attributionUrl,
      isLiveStream: isLiveStream ?? this.isLiveStream,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is UiTrack &&
          runtimeType == other.runtimeType &&
          canonicalId == other.canonicalId;

  @override
  int get hashCode => canonicalId.hashCode;
}
