# SONORA

**SONORA** is a premium, high-resolution music streaming and audio player by **MRH STUDIO**, built with Flutter for native platforms (Android & macOS) and a dedicated SvelteKit Web application (`web/`).

## Platform Availability & Status

| Platform | Stack | Status |
| :--- | :--- | :--- |
| **Android** | Flutter / Dart, `just_audio`, `audio_service`, Drift SQLite | **Released** (`v1.0.3` existing app) |
| **macOS** | Flutter Desktop / Dart | **Build Completed** |
| **Web** | SvelteKit 2, Svelte 5, TypeScript, Vite (`web/`) | **In Development** |

---

## App Screenshots

<p align="center">
  <img src="docs/screenshots/sonora-home.jpg" alt="SONORA Home screen showing Infinite Radio, Quick Access playlists, genre filters, and mini player" width="280" />
  &nbsp;&nbsp;&nbsp;&nbsp;
  <img src="docs/screenshots/sonora-now-playing.jpg" alt="SONORA Now Playing screen with album artwork, synced lyrics, playback controls, and Lyrics, Queue, and EQ actions" width="280" />
</p>

---

## Architecture & Technology Stack

- **Framework**: Flutter 3.44.5 / Dart 3.12.2
- **State Management**: Riverpod (Notifiers, StreamProviders, AsyncValue)
- **Navigation**: GoRouter
- **Background Playback Engine & Audio Handler**:
  - Exactly **ONE** production `just_audio.AudioPlayer` instance managed by [`SonoraAudioHandler`](file:///Users/rafi/Programing/sonora/lib/features/player/data/sonora_audio_handler.dart), integrated via `audio_service`.
  - Clean Architecture facade [`AudioPlayerFacade`](file:///Users/rafi/Programing/sonora/lib/features/player/domain/audio_player_facade.dart) delegating to the single audio handler.
  - Full in-memory test fake [`FakeAudioPlayerFacade`](file:///Users/rafi/Programing/sonora/lib/features/player/data/fake_audio_player_facade.dart) enabling fast, deterministic testing without platform channels.
  - **Android MediaSession**: Lock screen controls, compact notification shade with seek scrubber, foreground service type `mediaPlayback`.
  - **iOS Now Playing**: `MPNowPlayingInfoCenter` and `MPRemoteCommandCenter` integration with `UIBackgroundModes: [audio]`.
  - **Audio Session & Interruptions**: Configured for music playback via `audio_session`. Automatically pauses on headphone disconnect / Bluetooth loss (`becomingNoisyEventStream`) and handles phone call interruptions safely.
- **Queue & Playback Management**:
  - Full queue indexing, dynamic track insertion, removal, and direct-index playback.
  - Smart Previous: restarts track at `0:00` if position > 3 seconds; navigates to previous queue item otherwise.
  - Non-destructive Shuffle: keeps active track at head, shuffles remaining items, and preserves the pristine `originalQueue` order for seamless un-shuffling.
  - Repeat Modes: `off` (stops and halts at queue end), `all` (loops queue continuously), and `one` (restarts current track from `0:00` on completion).
  - Auto-advance: reactive completion stream advances queue according to repeat settings.
- **Local Database**: Drift (SQLite) with indexed tables (`Tracks`, `Playlists`, `PlaylistTracks`), reactive queries, and foreign key cascade deletion.
- **Audio Discovery**:
  - **Android**: `MediaStore` query cursor via Kotlin platform channel (`READ_MEDIA_AUDIO` on Android 13+, scoped storage compatible).
  - **iOS**: `UIDocumentPickerViewController` via `file_picker`, copying selected audio files into the sandboxed application documents directory (`sonora_imported_music/`) for persistent cross-launch access.
- **Artwork Caching**: Embedded picture extraction with persistent SHA-1 disk caching.
- **Native Audio Engine (`packages/sonora_audio_engine`)**: Reserved architecture for C++ DSP routines, parametric equalization, and real-time audio analysis via Dart FFI.

---

## Technical Specifications & Known Limitations

The following technical characteristics and known limitations have been verified:

1. **Phase 05 Background Playback Scope**:
   - The application maintains background audio playback, system media notifications, lock-screen controls, and audio session lifecycle.
   - Custom C++ DSP filter graphs and Dart FFI processing are reserved for Phase 06.
2. **Notification Permission on Android 13+**:
   - To display playback controls in the Android notification shade on Android 13+ (API 33+), the runtime permission `POST_NOTIFICATIONS` is declared in `AndroidManifest.xml`. If the user chooses to dismiss or deny the permission, background audio playback continues uninterrupted via the foreground service, though the shade notification card will remain hidden by the OS.
3. **Bit-Depth Information**:
   - The pure-Dart `audio_metadata_reader` package does not expose universal bit-depth (`bitsPerSample`) information on its generic `AudioMetadata` container across all formats. As a result, `AudioTrack.bitDepth` is stored as `null` in the local SQLite database. The UI format badge displays the sample rate or bitrate instead (e.g. `FLAC • 96 kHz` or `MP3 • 320 kbps`).
4. **Raw ADTS AAC Metadata**:
   - Containerized AAC audio (`.m4a` / `.mp4`) parses tags cleanly. Raw uncontainerized ADTS streams (`.aac`) lack standard tag atoms and may fall back to filename-based title metadata, though MediaStore duration is now preserved when available and playback uses Android's ExoPlayer decoder.
5. **Physical Device Verification Status**:
   - All automated checks (`dart format`, `flutter analyze`, `flutter test`, `flutter build apk --debug`) run in host/test environments with the target Xiaomi Redmi Note 11 disconnected. Physical-device playback, background persistence, Xiaomi battery behavior, and live format matrix validation remain pending manual on-device testing.

---

## Android Daily-Use Guide (Redmi Note 11)

### Building & Installing the Debug APK

```bash
# Build Android debug APK (Application ID: com.mrhrafi3.sonora)
flutter build apk --debug

# Verify connected device and install without clearing existing app data
adb devices -l
adb install -r build/app/outputs/flutter-apk/app-debug.apk
```

### Permissions & Music Library Scan

- **Android 13+ (API 33+)**: SONORA requests `READ_MEDIA_AUDIO` for library scanning and non-blocking `POST_NOTIFICATIONS` for lock-screen/shade media controls.
- **Android 12 and older (API <= 32)**: SONORA requests `READ_EXTERNAL_STORAGE`.
- Open **Home** or **Library**, tap the **Scan** icon (`sync`), and grant audio access. If permission was permanently denied, tap the **Settings** action in the snackbar to enable audio permission manually.
- Rescanning preserves existing favorites, custom playlists, `dateAdded` timestamps, and cached artwork while marking deleted files unavailable.

### Audio Format Support Matrix

Planned offline formats (`lib/core/constants/app_constants.dart`):

| Format | Scanner Discovery | Metadata Tags | Playback Engine | Physical Verification Status |
|---|---|---|---|---|
| `MP3` | Indexed (`MediaStore`) | `audio_metadata_reader` | `just_audio` (ExoPlayer) | Pending on-device test |
| `FLAC` | Indexed (`MediaStore`) | `audio_metadata_reader` (`bitDepth` null) | `just_audio` (ExoPlayer) | Pending on-device test |
| `WAV` | Indexed (`MediaStore`) | Filename/duration fallback where untagged | `just_audio` (ExoPlayer) | Pending on-device test |
| `M4A` | Indexed (`MediaStore`) | `audio_metadata_reader` | `just_audio` (ExoPlayer) | Pending on-device test |
| `AAC` | Indexed (duration exemption for `.aac`) | Filename fallback for raw ADTS | `just_audio` (ExoPlayer) | Pending on-device test |
| `OGG` | Indexed (`MediaStore`) | `audio_metadata_reader` | `just_audio` (ExoPlayer) | Pending on-device test |
| `OPUS` | Indexed (`MediaStore`) | `audio_metadata_reader` | `just_audio` (ExoPlayer) | Pending on-device test |

### Xiaomi MIUI / HyperOS Background Playback Notes

If MIUI/HyperOS stops background audio when the screen locks or switches apps aggressively:

1. Open **Settings → Apps → Manage apps → SONORA → Battery saver** and select **No restrictions**.
2. Keep the media notification enabled so Android runs `AudioService` as a visible foreground service (`foregroundServiceType="mediaPlayback"`).
3. Lock **SONORA** in Recents if MIUI clears background tasks aggressively.

---

## Getting Started

### Prerequisites

- Flutter SDK 3.44.5 or higher
- Android SDK (API 34–36, Gradle 9.1+)
- Xcode 15+ (iOS 14.0 deployment target)

### Verification Commands

```bash
# Code formatting check
dart format --output=none --set-exit-if-changed .

# Static analysis
flutter analyze

# Automated test suite
flutter test

# Android debug build
flutter build apk --debug

# macOS debug build
flutter build macos --debug

# iOS simulator build
flutter build ios --simulator --no-codesign
```

---

## SONORA Web (`web/`) — In Development

SONORA Web is an independent, lightweight SvelteKit 2 + Svelte 5 + TypeScript application under `web/`:

- **Open Streaming**: Audius and Internet Archive streaming via native `HTMLAudioElement` with Media Session controls, autoplay recovery, queue reordering, and paused playback session restoration.
- **Original-Song Discovery & Ranking**: Provider-independent scoring and version grouping (`Top Matches`, `Remixes & Covers`, `Live & Alternate Versions`) with cross-provider deduplication.
- **Live Synchronized Lyrics**: LRCLIB synced `.lrc` playback with `requestAnimationFrame` tracking, auto-scroll, manual-scroll pause, timing offset (`-2.0s` to `+2.0s`), LRU caching, and a dedicated Fullscreen Lyrics view.
- **Discovery, Artwork & Library**: `/discover`, `/category/[name]`, strict confidence-scored artwork enrichment (iTunes + MusicBrainz/Cover Art Archive fallback), Liked Songs, Playlists, Saved Albums, Followed Artists, and Listening History.
- **Official YouTube Integration (Optional)**: Server-side YouTube Data API v3 search (`web/src/routes/api/youtube/search/+server.ts`) paired with the official visible YouTube IFrame Player API (`YouTubePlayerDock`). When `YOUTUBE_API_KEY` is unset, Audius and Internet Archive operate with zero errors.

### Web Local Development

```bash
cd web
npm install

# Start local dev server
npm run dev

# Type check, unit tests, and production build
npm run check
npm test
npm run build
```

### Optional YouTube Data API v3 Configuration

Copy `web/.env.example` to `web/.env.local` and provide a server-side `YOUTUBE_API_KEY` (never commit `.env.local` or expose API keys in client code). See [docs/YOUTUBE_WEB_SETUP.md](docs/YOUTUBE_WEB_SETUP.md) for Google Cloud, API key restriction, Vercel environment variable, and quota setup instructions.
