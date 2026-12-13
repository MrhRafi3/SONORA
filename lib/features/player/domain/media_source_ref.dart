import 'package:flutter/foundation.dart';

/// Source reference describing how a track's audio stream is backed.
@immutable
sealed class MediaSourceRef {
  const MediaSourceRef();
}

/// Locally stored audio file or platform content URI (e.g., Android MediaStore).
final class LocalMediaSource extends MediaSourceRef {
  const LocalMediaSource({this.filePath, this.contentUri});

  final String? filePath;
  final String? contentUri;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is LocalMediaSource &&
          runtimeType == other.runtimeType &&
          filePath == other.filePath &&
          contentUri == other.contentUri;

  @override
  int get hashCode => Object.hash(filePath, contentUri);
}

/// Remote streaming track identified by a stable provider + external ID pair.
final class RemoteMediaSource extends MediaSourceRef {
  const RemoteMediaSource({
    required this.providerId,
    required this.externalId,
    this.isLiveStream = false,
  });

  final String providerId;
  final String externalId;
  final bool isLiveStream;

  /// Canonical playback identity that never depends on ephemeral stream URLs.
  String get canonicalId => 'remote:$providerId:$externalId';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is RemoteMediaSource &&
          runtimeType == other.runtimeType &&
          providerId == other.providerId &&
          externalId == other.externalId &&
          isLiveStream == other.isLiveStream;

  @override
  int get hashCode => Object.hash(providerId, externalId, isLiveStream);
}
