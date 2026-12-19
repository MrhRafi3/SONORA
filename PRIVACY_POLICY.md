# Privacy Policy — SONORA

**Effective Date:** December 20, 2026  
**Publisher:** MRH STUDIO  
**Application:** SONORA (`com.mrhrafi3.sonora`)  
**Source Code:** https://github.com/MrhRafi3/SONORA  
**License:** GNU General Public License v3.0 (GPL-3.0)

## 1. Overview

SONORA is an open-source Android music streaming and playback application published by MRH STUDIO. SONORA does not require user accounts, does not display advertisements, and does not bundle third-party analytics, crash-reporting, or telemetry SDKs. MRH STUDIO does not operate any backend server that collects, stores, or processes your personal data.

## 2. Information Stored Locally on Your Device

All personal app state is stored locally on your device using an on-device SQLite database (`sonora.db`) and local application storage:

- Playlists, liked tracks, listening history, and playback queue state
- App settings, equalizer presets, and UI preferences
- Optional local profile details (display name, bio, and user-selected avatar or playlist cover images)
- Cached lyrics, album artwork, and temporary files (including APK files downloaded during optional manual update checks)

You can clear cached data or delete all local app data at any time through Android system app settings or by uninstalling SONORA.

## 3. Android Permissions Used

SONORA declares the following Android permissions in `AndroidManifest.xml` strictly for application functionality:

- `INTERNET` and `ACCESS_NETWORK_STATE`: Required to search and stream online audio, fetch lyrics and album artwork, and check for app updates on GitHub.
- `READ_MEDIA_AUDIO` (Android 13+) and `READ_EXTERNAL_STORAGE` (Android 12 and lower, `maxSdkVersion="32"`): Used for local audio/media access and selecting custom images on your device.
- `WAKE_LOCK`, `FOREGROUND_SERVICE`, and `FOREGROUND_SERVICE_MEDIA_PLAYBACK`: Required to keep audio playing reliably when the screen is off or the app runs in the background.
- `POST_NOTIFICATIONS` (Android 13+): Optional runtime permission used to display media playback controls in the Android notification shade and lock screen.
- `REQUEST_INSTALL_PACKAGES`: Used only if you explicitly choose to install a downloaded APK update from the official GitHub Releases page.

## 4. Third-Party Services & Network Requests

Because SONORA streams online audio and retrieves metadata directly from third-party services, your device connects directly to those services over HTTPS. Those services receive standard network request data (such as your IP address, HTTP User-Agent, and the search queries or track identifiers you request) and handle it under their own privacy policies:

- **Audio Streaming & Catalogs:** YouTube Music (`music.youtube.com/youtubei/v1`), Audius (`api.audius.co`, `audius.co`), Internet Archive (`archive.org`)
- **Synchronized & Plain Lyrics:** LRCLIB (`lrclib.net`)
- **Album Artwork & Metadata Lookup:** iTunes Search API (`itunes.apple.com`), Deezer API (`api.deezer.com`), MusicBrainz (`musicbrainz.org`), Cover Art Archive (`coverartarchive.org`)
- **Optional App Updates:** GitHub Releases (`api.github.com/repos/MrhRafi3/SONORA/releases`, `github.com`)

SONORA disables cleartext network traffic globally (`cleartextTrafficPermitted="false"` in `network_security_config.xml`), permitting cleartext only for local `127.0.0.1` and `localhost` playback loopback.

## 5. Optional GitHub APK Updates

When you check for updates inside SONORA, the app queries `https://api.github.com/repos/MrhRafi3/SONORA/releases` to check whether a newer release is available. If you choose to download an update, SONORA downloads the compatible ABI APK and verifies its SHA-256 checksum against the release's `SHA256SUMS` asset before handing installation off to Android's system package installer. Updates are never installed silently without your explicit confirmation.

## 6. Children's Privacy

SONORA does not knowingly collect personal information from children or any other users. Because online search queries return content from third-party music catalogs, parental discretion is advised for younger users.

## 7. Changes & Contact

This Privacy Policy may be updated as SONORA evolves, with revisions published in the project repository. For privacy questions or security reports, please open an issue at https://github.com/MrhRafi3/SONORA/issues.
