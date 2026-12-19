# SONORA Web — Official YouTube Integration Setup Guide

SONORA Web integrates mainstream music discovery and playback using **only official Google/YouTube APIs**:

- **Search & Metadata**: Server-side YouTube Data API v3 (`web/src/routes/api/youtube/search/+server.ts`)
- **Playback**: Official visible YouTube IFrame Player API (`web/src/lib/audio/youtube-backend.ts` + `YouTubePlayerDock.svelte`)

No raw audio extraction, no InnerTube spoofing, and no API keys in client-side bundles.

When `YOUTUBE_API_KEY` is not set, SONORA Web automatically runs with **Audius** and **Internet Archive** with zero errors.

---

## 1. Create a Google Cloud Project & Enable YouTube Data API v3

1. Open [Google Cloud Console](https://console.cloud.google.com/).
2. Create or select a project for SONORA Web.
3. Navigate to **APIs & Services → Library**, search for **YouTube Data API v3**, and click **Enable**.

## 2. Create & Restrict an API Key

1. Navigate to **APIs & Services → Credentials → Create Credentials → API Key**.
2. Click **Edit API Key**:
   - **API restrictions**: Restrict key to **YouTube Data API v3** only.
   - **Application restrictions**: Since the key is used server-side from Vercel Functions, do not expose it in browser code or commit it to Git.

## 3. Configure Environment Variables

### Local Development
Copy `web/.env.example` to `web/.env.local` (already gitignored by `.env*`) and set:
```bash
YOUTUBE_API_KEY=your_server_side_api_key_here
```

### Vercel Production Deployment
1. Open your Vercel Project → **Settings → Environment Variables**.
2. Add `YOUTUBE_API_KEY` for **Production** (and **Preview** if desired).
3. Redeploy.

## 4. Quota & Compliance Notes

- **Default Quota**: YouTube Data API v3 provides 10,000 units/day by default (`search.list` = 100 units, `videos.list` = 1 unit).
- **Built-in Protections**:
  - Server-side 10-minute bounded cache (max 100 entries) in `+server.ts`.
  - Client-side 5-minute catalog cache + in-flight deduplication.
  - Graceful HTTP 429 quota handling that keeps Audius and Internet Archive fully functional.
- **Compliance**:
  - Embedded YouTube playback always renders inside the visible `YouTubePlayerDock` with attribution links to `youtube.com/watch?v=...`.
  - Videos with `embeddable: false`, region restrictions, or private status are filtered or reported cleanly.
  - Background/lock-screen playback is subject to browser and YouTube IFrame policies (unlike native `HTMLAudioElement` streams from Audius and Internet Archive).
