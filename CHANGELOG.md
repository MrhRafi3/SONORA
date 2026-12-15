# Changelog

## [1.0.3] - 2026-12-15

### Fixed
- Fixed critical Android playback crash (`java.lang.IllegalArgumentException: Invalid notification (no valid small icon)`) caused by `drawable/ic_stat_sonora` being removed during release resource shrinking (`isShrinkResources = true`).
- Preserved `@drawable/ic_stat_sonora` and `@drawable/audio_service_*` resources via `android/app/src/main/res/raw/keep.xml`.
- Added regression tests (`test/android_notification_icon_regression_test.dart`) to prevent recurrence.
- Maintained existing playback, background audio, media notification, and lock-screen controls.

## [1.0.1] - 2026-12-14

### Highlights
- **Online-Only Music Platform**: Transitioned SONORA to an online-first streaming experience powered by YouTube Music (InnerTube), Audius, and Internet Archive with background playback and lock-screen controls.
- **LastWave-Inspired Design & Floating Glass Navigation**: Redesigned the app with an obsidian & warm rose dark theme, frosted cool-mist light theme, liquid-glass floating bottom navigation capsule, and floating pill mini-player.
- **User Profile Customization**: Added local profile editing with gallery avatar selection, zoom/crop preview, username, bio, avatar/banner colors, restore defaults, and reactive Home header avatar synchronization.
- **Playlists & Liked Songs**: Added persistent playlists with custom cover artwork, descriptions, public/private status, drag-to-reorder tracks, duplicate detection, and Liked Songs filtering/sorting.
- **Discover, Categories & Online Search**: Added `/discover`, genre category browsing (`/category/:name`), debounced online search with version badges (`Original`, `Remix`, `Cover`, `Live`), and Infinite Radio continuation.
- **Synchronized Live Lyrics**: Redesigned LRCLIB-powered synchronized lyrics with active-line highlighting, auto-scroll, manual-scroll recovery, tap-to-seek, timing offset adjustment, static fallback, and full-screen mode.
- **Stability & Lifecycle Fixes**: Eliminated `_dependents.isEmpty` widget disposal assertions in profile, playlist, and settings editors; simplified the About screen (`MRH RAFI`, `GPL-3.0`, GitHub).
