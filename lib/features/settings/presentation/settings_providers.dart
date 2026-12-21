import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/services/app_preferences_service.dart';
import '../../../core/utils/platform_env.dart';

/// Streaming quality preference for online playback.
enum StreamingAudioQuality {
  auto('Auto (Adaptive)'),
  high('High (256–320 kbps)'),
  standard('Standard (128–160 kbps)'),
  dataSaver('Data Saver (64–96 kbps)');

  const StreamingAudioQuality(this.label);
  final String label;

  static StreamingAudioQuality fromName(String? raw) {
    for (final q in values) {
      if (q.name == raw) return q;
    }
    return StreamingAudioQuality.auto;
  }
}

/// Download quality preference applied when a provider offers multiple formats.
enum DownloadQuality {
  best('Best available'),
  standard('Standard (Smaller files)');

  const DownloadQuality(this.label);
  final String label;

  static DownloadQuality fromName(String? raw) {
    for (final q in values) {
      if (q.name == raw) return q;
    }
    return DownloadQuality.best;
  }
}

/// Immutable container holding user playback, streaming, lyrics, and system preferences.
@immutable
class SettingsState {
  const SettingsState({
    this.audioQuality = StreamingAudioQuality.auto,
    this.wifiOnlyStreaming = false,
    this.downloadQuality = DownloadQuality.best,
    this.wifiOnlyDownloads = false,
    this.radioAutoplay = true,
    this.gaplessPlayback = true,
    this.crossfadeSeconds = 0.0,
    this.replayGain = true,
    this.pauseOnDisconnect = true,
    this.systemMediaControls = true,
    this.lockScreenArtwork = true,
    this.autoFetchLyrics = true,
    this.autoScrollLyrics = true,
    this.reducedMotion = false,
    // Legacy aliases preserved for internal engine compatibility
    this.bitPerfectOutput = false,
    this.highResDirectDac = false,
  });

  final StreamingAudioQuality audioQuality;
  final bool wifiOnlyStreaming;
  final DownloadQuality downloadQuality;
  final bool wifiOnlyDownloads;
  final bool radioAutoplay;
  final bool gaplessPlayback;
  final double crossfadeSeconds;
  final bool replayGain;
  final bool pauseOnDisconnect;
  final bool systemMediaControls;
  final bool lockScreenArtwork;
  final bool autoFetchLyrics;
  final bool autoScrollLyrics;
  final bool reducedMotion;
  final bool bitPerfectOutput;
  final bool highResDirectDac;

  SettingsState copyWith({
    StreamingAudioQuality? audioQuality,
    bool? wifiOnlyStreaming,
    DownloadQuality? downloadQuality,
    bool? wifiOnlyDownloads,
    bool? radioAutoplay,
    bool? gaplessPlayback,
    double? crossfadeSeconds,
    bool? replayGain,
    bool? pauseOnDisconnect,
    bool? systemMediaControls,
    bool? lockScreenArtwork,
    bool? autoFetchLyrics,
    bool? autoScrollLyrics,
    bool? reducedMotion,
    bool? bitPerfectOutput,
    bool? highResDirectDac,
  }) {
    return SettingsState(
      audioQuality: audioQuality ?? this.audioQuality,
      wifiOnlyStreaming: wifiOnlyStreaming ?? this.wifiOnlyStreaming,
      downloadQuality: downloadQuality ?? this.downloadQuality,
      wifiOnlyDownloads: wifiOnlyDownloads ?? this.wifiOnlyDownloads,
      radioAutoplay: radioAutoplay ?? this.radioAutoplay,
      gaplessPlayback: gaplessPlayback ?? this.gaplessPlayback,
      crossfadeSeconds: crossfadeSeconds ?? this.crossfadeSeconds,
      replayGain: replayGain ?? this.replayGain,
      pauseOnDisconnect: pauseOnDisconnect ?? this.pauseOnDisconnect,
      systemMediaControls: systemMediaControls ?? this.systemMediaControls,
      lockScreenArtwork: lockScreenArtwork ?? this.lockScreenArtwork,
      autoFetchLyrics: autoFetchLyrics ?? this.autoFetchLyrics,
      autoScrollLyrics: autoScrollLyrics ?? this.autoScrollLyrics,
      reducedMotion: reducedMotion ?? this.reducedMotion,
      bitPerfectOutput: bitPerfectOutput ?? this.bitPerfectOutput,
      highResDirectDac: highResDirectDac ?? this.highResDirectDac,
    );
  }
}

/// Notifier managing app-wide settings persistence and reactive updates.
class SettingsNotifier extends Notifier<SettingsState> {
  static const _pauseOnDisconnectKey = 'pause_on_disconnect';
  static const _audioQualityKey = 'streaming_audio_quality';
  static const _wifiOnlyKey = 'wifi_only_streaming';
  static const _downloadQualityKey = 'download_quality';
  static const _wifiOnlyDownloadsKey = 'wifi_only_downloads';
  static const _radioAutoplayKey = 'radio_autoplay';
  static const _gaplessKey = 'gapless_playback';
  static const _crossfadeKey = 'crossfade_seconds';
  static const _replayGainKey = 'replay_gain';
  static const _systemMediaKey = 'system_media_controls';
  static const _lockArtworkKey = 'lock_screen_artwork';
  static const _autoFetchLyricsKey = 'auto_fetch_lyrics';
  static const _autoScrollLyricsKey = 'auto_scroll_lyrics';
  static const _reducedMotionKey = 'reduced_motion';

  bool _hasUserOverride = false;

  @override
  SettingsState build() {
    if (!isFlutterTest) {
      unawaited(_hydrate());
    }
    return const SettingsState();
  }

  Future<void> _hydrate() async {
    final prefs = await const AppPreferencesService().loadAll();
    if (!ref.mounted || _hasUserOverride) return;

    state = state.copyWith(
      audioQuality: StreamingAudioQuality.fromName(
        prefs[_audioQualityKey] as String?,
      ),
      wifiOnlyStreaming: prefs[_wifiOnlyKey] as bool?,
      downloadQuality: DownloadQuality.fromName(
        prefs[_downloadQualityKey] as String?,
      ),
      wifiOnlyDownloads: prefs[_wifiOnlyDownloadsKey] as bool?,
      radioAutoplay: prefs[_radioAutoplayKey] as bool?,
      gaplessPlayback: prefs[_gaplessKey] as bool?,
      crossfadeSeconds: (prefs[_crossfadeKey] as num?)?.toDouble(),
      replayGain: prefs[_replayGainKey] as bool?,
      pauseOnDisconnect: prefs[_pauseOnDisconnectKey] as bool?,
      systemMediaControls: prefs[_systemMediaKey] as bool?,
      lockScreenArtwork: prefs[_lockArtworkKey] as bool?,
      autoFetchLyrics: prefs[_autoFetchLyricsKey] as bool?,
      autoScrollLyrics: prefs[_autoScrollLyricsKey] as bool?,
      reducedMotion: prefs[_reducedMotionKey] as bool?,
    );
  }

  void _save(String key, dynamic value) {
    _hasUserOverride = true;
    if (!isFlutterTest) {
      unawaited(const AppPreferencesService().updateKey(key, value));
    }
  }

  void setAudioQuality(StreamingAudioQuality quality) {
    state = state.copyWith(audioQuality: quality);
    _save(_audioQualityKey, quality.name);
  }

  void setWifiOnlyStreaming(bool enabled) {
    state = state.copyWith(wifiOnlyStreaming: enabled);
    _save(_wifiOnlyKey, enabled);
  }

  void setDownloadQuality(DownloadQuality quality) {
    state = state.copyWith(downloadQuality: quality);
    _save(_downloadQualityKey, quality.name);
  }

  void setWifiOnlyDownloads(bool enabled) {
    state = state.copyWith(wifiOnlyDownloads: enabled);
    _save(_wifiOnlyDownloadsKey, enabled);
  }

  void setRadioAutoplay(bool enabled) {
    state = state.copyWith(radioAutoplay: enabled);
    _save(_radioAutoplayKey, enabled);
  }

  void setBitPerfect(bool enabled) {
    state = state.copyWith(bitPerfectOutput: enabled);
  }

  void setReplayGain(bool enabled) {
    state = state.copyWith(replayGain: enabled);
    _save(_replayGainKey, enabled);
  }

  void setGapless(bool enabled) {
    state = state.copyWith(gaplessPlayback: enabled);
    _save(_gaplessKey, enabled);
  }

  void setCrossfade(double seconds) {
    final clamped = seconds.clamp(0.0, 8.0);
    state = state.copyWith(crossfadeSeconds: clamped);
    _save(_crossfadeKey, clamped);
  }

  void setPauseOnDisconnect(bool enabled) {
    state = state.copyWith(pauseOnDisconnect: enabled);
    _save(_pauseOnDisconnectKey, enabled);
  }

  void setHighResDirectDac(bool enabled) {
    state = state.copyWith(highResDirectDac: enabled);
  }

  void setSystemMediaControls(bool enabled) {
    state = state.copyWith(systemMediaControls: enabled);
    _save(_systemMediaKey, enabled);
  }

  void setLockScreenArtwork(bool enabled) {
    state = state.copyWith(lockScreenArtwork: enabled);
    _save(_lockArtworkKey, enabled);
  }

  void setAutoFetchLyrics(bool enabled) {
    state = state.copyWith(autoFetchLyrics: enabled);
    _save(_autoFetchLyricsKey, enabled);
  }

  void setAutoScrollLyrics(bool enabled) {
    state = state.copyWith(autoScrollLyrics: enabled);
    _save(_autoScrollLyricsKey, enabled);
  }

  void setReducedMotion(bool enabled) {
    state = state.copyWith(reducedMotion: enabled);
    _save(_reducedMotionKey, enabled);
  }
}

/// Provider exposing reactive settings state.
final settingsProvider = NotifierProvider<SettingsNotifier, SettingsState>(
  SettingsNotifier.new,
);
