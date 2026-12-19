# SONORA — Uptodown Submission Metadata (`v1.0.3`)

Consolidated reference for submitting **SONORA v1.0.3** on the Uptodown Developers Console.

---

## 1. Publisher & App Identity

| Field | Value |
| :--- | :--- |
| **App Title** | `SONORA` |
| **Publisher / Brand** | `MRH STUDIO` |
| **Package Name** | `com.mrhrafi3.sonora` |
| **Version Name** | `1.0.3` |
| **Version Code** | `4` *(Universal APK)* |
| **Category** | `Multimedia` → `Audio` *(or `Music & Audio`)* |
| **License** | Free / Open Source (`GNU GPL-3.0`) |
| **Min / Target SDK** | `minSdk 24` (Android 7.0) / `targetSdk 36` (Android 16) |
| **Official Website / Source** | `https://github.com/MrhRafi3/SONORA` |
| **Privacy Policy URL** | `https://github.com/MrhRafi3/SONORA/blob/main/PRIVACY_POLICY.md` *(live after committing & pushing `PRIVACY_POLICY.md`)* |

---

## 2. Store Copy

### Short Description
```text
Ad-free, open-source music player with streaming, synced lyrics, and EQ.
```

### Full Description
```markdown
SONORA is a free, open-source music streaming and playback app for Android by MRH STUDIO. Built for focused listening without ads, accounts, or tracking, SONORA combines multi-source online audio streaming with synchronized lyrics, queue management, equalizer controls, and local library organization.

Key Features
- Multi-Source Music Streaming: Search, discover, and stream audio from YouTube Music, Audius, and the Internet Archive, with version grouping (Original, Remix, Cover, Live) and Infinite Radio continuation.
- Background & Lock-Screen Playback: Full Android MediaSession integration with notification shade controls, seek scrubbing, headset/Bluetooth disconnect auto-pause, and foreground media playback.
- Synchronized Live Lyrics: Real-time synced lyrics powered by LRCLIB with active-line highlighting, tap-to-seek, timing offset adjustment, static fallback, and full-screen lyrics view.
- Equalizer & Playback Controls: Built-in equalizer presets and band controls, smart previous track behavior, non-destructive shuffle, repeat modes (off, all, one), and full queue editing.
- Playlists, Liked Songs & Local Profile: Create and reorder custom playlists with custom artwork, manage liked songs and listening history, and customize a local-only user profile.
- Optional In-App Release Checks: Check for newer releases directly from the official GitHub repository with SHA-256 verification before installing.
- Private & Open Source: No account required, no ads, no analytics, and no telemetry. Licensed under GNU GPL-3.0.

Technical Requirements
- Android 7.0 (API 24) or higher (arm64-v8a, armeabi-v7a, x86_64)
- Internet connection required for online streaming, lyrics, artwork lookup, and update checks.
```

### Keywords / Tags
`music player`, `audio player`, `music streaming`, `synced lyrics`, `equalizer`, `open source`, `ad-free music`, `background playback`, `playlists`, `SONORA`

### Release Notes (`v1.0.3`)
```markdown
What's New in SONORA v1.0.3
- Fixed a critical Android playback crash (`IllegalArgumentException: Invalid notification (no valid small icon)`) caused by the media notification icon being stripped during release resource shrinking.
- Preserved media notification and `audio_service` drawable resources in release builds.
- Maintained background audio playback, lock-screen controls, artwork display, and media notification behavior.
```

---

## 3. Production APK & Signing Verification

Upload the **Universal APK** so all supported ABIs (`arm64-v8a`, `armeabi-v7a`, `x86_64`) are covered in a single package:

- **File:** `build/app/outputs/flutter-apk/app-release.apk` (`32,018,788` bytes / `32.0 MB`)
- **APK SHA-256:** `82144a3abae22e2120c2f30fdab4940f7e7e49c0a41dbe83689e26257a35e611` *(matches GitHub Release `v1.0.3` asset byte-for-byte)*
- **Signing Scheme:** APK Signature Scheme v2 verified (`apksigner verify`)
- **Signer Certificate:** RSA 2048-bit (`CN=mrh rafi, OU=devstrike, O=devstrike, L=mirpur, ST=sirajganj, C=bd`)
- **Certificate SHA-256:** `4905adac7f5a882d04f1f2bb2f852846bba0e0573c0b0fa4f0ca150a9700234e`
- **Certificate SHA-1:** `d4bf846c45735dd1839f65ee16c8a9c73fb0cf1d`
- **Zipalign:** Verified (`zipalign -c -v 4`)

---

## 4. Visual Assets & Screenshots

- **App Icon (Ready):** `assets/branding/launcher_icon.png` (`1024×1024` PNG, `222 KB`, 1:1 square).
- **Existing Screenshots:**
  - `docs/screenshots/sonora-home.jpg` (`959×2000` JPEG) — Usable; optional retake with default profile avatar and neutral/English track title.
  - `docs/screenshots/sonora-now-playing.jpg` (`964×2000` JPEG) — **Retake recommended before upload** because the header visibly displays `YouTube Music`. Retake while playing an **Audius** or **Internet Archive** track.
- **Recommended Additional Captures (3–4 portrait Android screenshots from `v1.0.3`):**
  1. Now Playing + Synced Lyrics (Audius or Internet Archive track)
  2. Search / Discover screen
  3. Library / Playlists screen
  4. Equalizer screen

---

## 5. Reviewer Notes & Editorial Risks

1. **YouTube Music InnerTube Adapter (High Risk):** `v1.0.3` includes `youtube_music_provider_adapter.dart` (`music.youtube.com/youtubei/v1`). Uptodown editorial review may reject apps perceived as unauthorized third-party streaming clients or trademark infringements. Do not reference YouTube trademarks in store titles/icons/screenshots, and use Audius/Internet Archive tracks for store media.
2. **`REQUEST_INSTALL_PACKAGES` Permission (Medium Risk):** Used exclusively for optional, user-initiated, SHA-256-verified APK updates from `MrhRafi3/SONORA` GitHub Releases. Disclosed in `PRIVACY_POLICY.md` and reviewer notes.
3. **Publisher Name vs. Certificate DN (Low Risk):** Store publisher is `MRH STUDIO`, in-app About lists `MRH RAFI`, and the signing certificate DN uses `O=devstrike`. If Uptodown requests authorship proof, provide the GitHub repository URL and `v1.0.3` release `SHA256SUMS` digest.

---

## 6. Final Upload Checklist

- [ ] Commit and push `PRIVACY_POLICY.md` so `https://github.com/MrhRafi3/SONORA/blob/main/PRIVACY_POLICY.md` resolves publicly.
- [ ] Capture/retake clean Android screenshots (avoiding `YouTube Music` branding in the Now Playing header).
- [ ] Upload `build/app/outputs/flutter-apk/app-release.apk` (`v1.0.3`, `versionCode: 4`).
- [ ] Upload `assets/branding/launcher_icon.png` as the store icon.
- [ ] Paste Title, Short Description, Full Description, Keywords, Category, and `v1.0.3` Release Notes.
- [ ] Enter `MRH STUDIO` as publisher, `https://github.com/MrhRafi3/SONORA` as website, and the `PRIVACY_POLICY.md` URL.
- [ ] Submit for Uptodown review.
