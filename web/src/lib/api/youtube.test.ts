import { describe, expect, it, vi } from 'vitest';
import { YouTubeOfficialClient } from './youtube';

function jsonResponse(body: unknown, status = 200): Response {
	return new Response(JSON.stringify(body), {
		status,
		headers: { 'Content-Type': 'application/json' }
	});
}

describe('YouTubeOfficialClient', () => {
	it('degrades gracefully when YOUTUBE_API_KEY is unconfigured', async () => {
		const fetchMock = vi.fn<typeof fetch>().mockResolvedValue(
			jsonResponse({ configured: false, tracks: [], hasMore: false })
		);
		const client = new YouTubeOfficialClient({ fetchImpl: fetchMock });

		const page = await client.searchTracks('Daft Punk');
		expect(page).toEqual({ tracks: [], page: 1, hasMore: false });
		expect(client.isConfigured).toBe(false);
	});

	it('surfaces quota errors without crashing callers', async () => {
		const fetchMock = vi.fn<typeof fetch>().mockResolvedValue(
			jsonResponse(
				{ configured: true, code: 'quota_exceeded', error: 'YouTube API quota or rate limit reached.', tracks: [] },
				429
			)
		);
		const client = new YouTubeOfficialClient({ fetchImpl: fetchMock });

		await expect(client.searchTracks('M83')).rejects.toThrow(/quota/i);
		expect(client.isConfigured).toBe(true);
	});

	it('returns parsed youtube_official tracks when server endpoint succeeds', async () => {
		const fetchMock = vi.fn<typeof fetch>().mockResolvedValue(
			jsonResponse({
				configured: true,
				tracks: [
					{
						id: 'remote:youtube_official:dQw4w9WgXcQ',
						providerId: 'youtube_official',
						externalId: 'dQw4w9WgXcQ',
						title: 'Never Gonna Give You Up',
						artist: 'Rick Astley',
						album: 'YouTube Video',
						durationMs: 213_000,
						artworkUrl: 'https://i.ytimg.com/vi/dQw4w9WgXcQ/hqdefault.jpg',
						audioFormat: 'YT VIDEO',
						sampleRate: 'Official Player',
						bitDepth: 'IFrame'
					}
				],
				hasMore: false
			})
		);

		const client = new YouTubeOfficialClient({ fetchImpl: fetchMock });
		const page = await client.searchTracks('Rick Astley');
		expect(page.tracks).toHaveLength(1);
		expect(page.tracks[0].providerId).toBe('youtube_official');
		expect(page.tracks[0].id).toBe('remote:youtube_official:dQw4w9WgXcQ');
	});
});
