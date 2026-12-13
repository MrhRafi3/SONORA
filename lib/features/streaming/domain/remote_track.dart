import 'package:flutter/foundation.dart';
import '../../player/domain/media_source_ref.dart';
import '../../player/domain/ui_track.dart';

/// Domain entity representing an online/remote track from a streaming provider.
///
/// Uses [providerId] + [externalId] as stable identity and never persists
/// temporary signed stream URLs.
@immutable
class RemoteTrack {
  const RemoteTrack({
    required this.providerId,
    required this.externalId,
    required this.title,
    required this.artist,
    this.album = '',
    required this.duration,
    this.artworkUrl,
    this.audioFormat = 'STREAM',
    this.sampleRate = '44.1 kHz',
    this.bitDepth = 'Stream',
    this.licenseInfo,
    this.attributionUrl,
    this.isLiveStream = false,
  });

  final String providerId;
  final String externalId;
  final String title;
  final String artist;
  final String album;
  final Duration duration;
  final String? artworkUrl;
  final String audioFormat;
  final String sampleRate;
  final String bitDepth;
  final String? licenseInfo;
  final String? attributionUrl;
  final bool isLiveStream;

  /// Stable canonical identifier for queue and playback matching.
  String get canonicalId => 'remote:$providerId:$externalId';

  /// Source reference for just-in-time stream URL resolution.
  RemoteMediaSource get sourceRef => RemoteMediaSource(
    providerId: providerId,
    externalId: externalId,
    isLiveStream: isLiveStream,
  );

  /// Projects this remote track into a [UiTrack] for the unified playback queue.
  UiTrack toUiTrack() {
    return UiTrack(
      id: canonicalId,
      title: title,
      artist: artist,
      album: album.isNotEmpty ? album : 'Single',
      duration: duration,
      audioFormat: audioFormat,
      sampleRate: sampleRate,
      bitDepth: bitDepth,
      sourceUri: null,
      filePath: null,
      sourceRef: sourceRef,
      artworkUrl: artworkUrl,
      providerId: providerId,
      externalId: externalId,
      licenseInfo: licenseInfo,
      attributionUrl: attributionUrl,
      isLiveStream: isLiveStream,
    );
  }

  RemoteTrack copyWith({
    String? providerId,
    String? externalId,
    String? title,
    String? artist,
    String? album,
    Duration? duration,
    String? artworkUrl,
    String? audioFormat,
    String? sampleRate,
    String? bitDepth,
    String? licenseInfo,
    String? attributionUrl,
    bool? isLiveStream,
  }) {
    return RemoteTrack(
      providerId: providerId ?? this.providerId,
      externalId: externalId ?? this.externalId,
      title: title ?? this.title,
      artist: artist ?? this.artist,
      album: album ?? this.album,
      duration: duration ?? this.duration,
      artworkUrl: artworkUrl ?? this.artworkUrl,
      audioFormat: audioFormat ?? this.audioFormat,
      sampleRate: sampleRate ?? this.sampleRate,
      bitDepth: bitDepth ?? this.bitDepth,
      licenseInfo: licenseInfo ?? this.licenseInfo,
      attributionUrl: attributionUrl ?? this.attributionUrl,
      isLiveStream: isLiveStream ?? this.isLiveStream,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is RemoteTrack &&
          runtimeType == other.runtimeType &&
          providerId == other.providerId &&
          externalId == other.externalId;

  @override
  int get hashCode => Object.hash(providerId, externalId);
}
