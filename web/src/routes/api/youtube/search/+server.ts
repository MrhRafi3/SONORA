import { env } from '$env/dynamic/private';
import { json } from '@sveltejs/kit';
import type { Track } from '$lib/api/types';
import type { RequestHandler } from './$types';

const CACHE_TTL_MS = 10 * 60_000;
const MAX_CACHE_ENTRIES = 100;

interface CacheEntry {
	expiresAt: number;
	payload: {
		configured: boolean;
		tracks: Track[];
		hasMore: boolean;
	};
}

const serverCache = new Map<string, CacheEntry>();

function parseIsoDurationMs(iso: unknown): number {
	if (typeof iso !== 'string') return 0;
	const match = /^PT(?:(\d+)H)?(?:(\d+)M)?(?:(\d+)S)?$/i.exec(iso.trim());
	if (!match) return 0;
	const hours = Number.parseInt(match[1] ?? '0', 10) || 0;
	const minutes = Number.parseInt(match[2] ?? '0', 10) || 0;
	const seconds = Number.parseInt(match[3] ?? '0', 10) || 0;
	return (hours * 3600 + minutes * 60 + seconds) * 1000;
}

function decodeHtmlEntities(input: string): string {
	return input
		.replace(/&amp;/g, '&')
		.replace(/&quot;/g, '"')
		.replace(/&#39;/g, "'")
		.replace(/&lt;/g, '<')
		.replace(/&gt;/g, '>');
}

function extractThumbnail(thumbnails: unknown): string | undefined {
	if (!thumbnails || typeof thumbnails !== 'object') return undefined;
	const map = thumbnails as Record<string, { url?: unknown }>;
	for (const key of ['high', 'medium', 'default']) {
		const url = map[key]?.url;
		if (typeof url === 'string' && url.startsWith('https://')) {
			return url;
		}
	}
	return undefined;
}

function storeCache(key: string, payload: CacheEntry['payload']): void {
	if (serverCache.size >= MAX_CACHE_ENTRIES) {
		const oldest = serverCache.keys().next().value;
		if (oldest !== undefined) serverCache.delete(oldest);
	}
	serverCache.set(key, { expiresAt: Date.now() + CACHE_TTL_MS, payload });
}

export const GET: RequestHandler = async ({ url, fetch }) => {
	const apiKey = env.YOUTUBE_API_KEY?.trim();
	if (!apiKey) {
		return json({
			configured: false,
			tracks: [],
			hasMore: false
		});
	}

	const videoIdParam = url.searchParams.get('videoId')?.trim() ?? '';
	const rawQuery = url.searchParams.get('q')?.trim() ?? '';
	const limit = Math.min(20, Math.max(1, Number.parseInt(url.searchParams.get('limit') ?? '12', 10) || 12));

	if (!videoIdParam && (!rawQuery || rawQuery.length > 120)) {
		return json({ configured: true, tracks: [], hasMore: false });
	}

	const cacheKey = videoIdParam
		? `vid:${videoIdParam}`
		: `q:${rawQuery.toLowerCase()}::l:${limit}`;
	const cached = serverCache.get(cacheKey);
	if (cached && Date.now() < cached.expiresAt) {
		return json(cached.payload);
	}

	try {
		let videoIds: string[] = [];

		if (videoIdParam) {
			if (!/^[a-zA-Z0-9_-]{6,20}$/.test(videoIdParam)) {
				return json({ configured: true, tracks: [], hasMore: false });
			}
			videoIds = [videoIdParam];
		} else {
			const searchUrl = new URL('https://www.googleapis.com/youtube/v3/search');
			searchUrl.searchParams.set('part', 'snippet');
			searchUrl.searchParams.set('type', 'video');
			searchUrl.searchParams.set('videoCategoryId', '10');
			searchUrl.searchParams.set('videoEmbeddable', 'true');
			searchUrl.searchParams.set('maxResults', String(limit));
			searchUrl.searchParams.set('q', rawQuery);
			searchUrl.searchParams.set('key', apiKey);

			const searchRes = await fetch(searchUrl.toString());
			if (searchRes.status === 403 || searchRes.status === 429) {
				return json(
					{
						configured: true,
						code: 'quota_exceeded',
						error: 'YouTube API quota or rate limit reached.',
						tracks: [],
						hasMore: false
					},
					{ status: 429 }
				);
			}
			if (!searchRes.ok) {
				return json(
					{
						configured: true,
						error: `YouTube API returned HTTP ${searchRes.status}.`,
						tracks: [],
						hasMore: false
					},
					{ status: 502 }
				);
			}

			const searchData = (await searchRes.json()) as { items?: Array<{ id?: { videoId?: string } }> };
			videoIds = (searchData.items ?? [])
				.map((item) => item.id?.videoId?.trim() ?? '')
				.filter(Boolean);
		}

		if (videoIds.length === 0) {
			const emptyPayload = { configured: true, tracks: [], hasMore: false };
			storeCache(cacheKey, emptyPayload);
			return json(emptyPayload);
		}

		// Hydrate embeddable status & exact ISO duration from Videos API
		const videosUrl = new URL('https://www.googleapis.com/youtube/v3/videos');
		videosUrl.searchParams.set('part', 'snippet,contentDetails,status');
		videosUrl.searchParams.set('id', videoIds.join(','));
		videosUrl.searchParams.set('key', apiKey);

		const videosRes = await fetch(videosUrl.toString());
		if (!videosRes.ok) {
			return json(
				{
					configured: true,
					error: `YouTube video metadata returned HTTP ${videosRes.status}.`,
					tracks: [],
					hasMore: false
				},
				{ status: 502 }
			);
		}

		const videosData = (await videosRes.json()) as {
			items?: Array<{
				id?: string;
				snippet?: {
					title?: string;
					channelTitle?: string;
					thumbnails?: unknown;
				};
				contentDetails?: { duration?: string };
				status?: { embeddable?: boolean; privacyStatus?: string };
			}>;
		};

		const tracks: Track[] = [];
		for (const item of videosData.items ?? []) {
			if (!item.id || !item.snippet?.title) continue;
			if (item.status?.embeddable === false) continue;
			if (item.status?.privacyStatus && item.status.privacyStatus !== 'public') continue;

			const title = decodeHtmlEntities(item.snippet.title.trim());
			const rawChannel = decodeHtmlEntities(item.snippet.channelTitle?.trim() || 'YouTube');
			const artist = rawChannel.replace(/\s*-\s*Topic$/i, '').trim() || rawChannel;

			tracks.push({
				id: `remote:youtube_official:${item.id}`,
				providerId: 'youtube_official',
				externalId: item.id,
				title,
				artist,
				album: 'YouTube Video',
				durationMs: parseIsoDurationMs(item.contentDetails?.duration),
				artworkUrl: extractThumbnail(item.snippet.thumbnails),
				audioFormat: 'YT VIDEO',
				sampleRate: 'Official Player',
				bitDepth: 'IFrame',
				licenseInfo: 'YouTube Standard',
				attributionUrl: `https://www.youtube.com/watch?v=${encodeURIComponent(item.id)}`
			});
		}

		const payload = { configured: true, tracks, hasMore: false };
		storeCache(cacheKey, payload);
		return json(payload);
	} catch {
		return json(
			{
				configured: true,
				error: 'Unable to reach YouTube Data API.',
				tracks: [],
				hasMore: false
			},
			{ status: 502 }
		);
	}
};
