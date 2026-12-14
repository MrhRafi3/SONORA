# Third-Party Licenses & Attributions

SONORA is licensed under the **GNU General Public License v3.0 (GPL-3.0)** (see `LICENSE`).
The following open-source projects and packages are reused, adapted, or depended upon in SONORA:

---

## 1. Adapted Source Code (GPL-3.0)

### Clash-Projects/LastWave-native
- **Repository:** https://github.com/Clash-Projects/LastWave-native
- **License:** GNU General Public License v3.0 (GPL-3.0)
- **Adapted Modules:**
  - `app/src/main/java/com/lastwave/app/data/music/InnerTubeMusicApi.kt`
  - `app/src/main/java/com/lastwave/app/data/music/InnerTubeMusicModels.kt`
- **SONORA Integration:**
  - Adapted into `lib/features/streaming/data/providers/youtube_music_provider_adapter.dart`
  - Reuses LastWave's `WEB_REMIX` song-filtered InnerTube search (`EgWKAQIIAWoKEAkQBRAKEAMQBA==`), `visitor_id` bootstrap, `VISIONOS` (`0.1` / `1.02`) and `ANDROID_KIDS` (`7.36.1`) client profiles, Opus/AAC format selection, and `expire=` URL lifetime tracking.

### Upstream Ecosystem References (GPL-3.0)
- **MetrolistGroup/Metrolist** — https://github.com/MetrolistGroup/Metrolist (GPL-3.0)
- **z-huang/InnerTune** — https://github.com/z-huang/InnerTune (GPL-3.0)
- **TeamNewPipe/NewPipe** — https://github.com/TeamNewPipe/NewPipe (GPL-3.0)

### Online Lyrics & Metadata Services
- **LRCLIB** — https://lrclib.net (Synchronized & plain lyrics API)
- **Audius** — https://audius.co (Decentralized music catalog & streaming API)
- **Internet Archive** — https://archive.org (Public domain & open audio catalog)

---

## 2. Flutter / Dart Dependencies (GPL-3.0 Compatible)

| Package | License | Compatibility |
|---|---|---|
| `flutter` / `flutter_test` | BSD-3-Clause | GPL-3.0 compatible |
| `flutter_riverpod` | MIT | GPL-3.0 compatible |
| `go_router` | BSD-3-Clause | GPL-3.0 compatible |
| `drift` / `drift_flutter` | MIT | GPL-3.0 compatible |
| `just_audio` | MIT | GPL-3.0 compatible |
| `audio_service` | MIT | GPL-3.0 compatible |
| `audio_session` | MIT | GPL-3.0 compatible |
| `http` | BSD-3-Clause | GPL-3.0 compatible |
| `path_provider` / `path` | BSD-3-Clause | GPL-3.0 compatible |
| `audio_metadata_reader` | MIT | GPL-3.0 compatible |
| `file_picker` | MIT | GPL-3.0 compatible |
| `permission_handler` | MIT | GPL-3.0 compatible |
| `crypto` | BSD-3-Clause | GPL-3.0 compatible |
| `ffi` | BSD-3-Clause | GPL-3.0 compatible |
