import { describe, expect, it, vi } from 'vitest';
import { AudiusClient } from './audius';
import { ApiError } from './http';

function jsonResponse(body: unknown, status = 200): Response {
	return new Response(JSON.stringify(body), {
		status,
		headers: { 'Content-Type': 'application/json' }
	});
}

describe('AudiusClient', () => {
	it('parses tracks, enforces HTTPS artwork, and filters opt-out/unlisted/gated items', async () => {
		const fetchMock = vi.fn<typeof fetch>().mockResolvedValue(
			jsonResponse({
				data: [
					{
						id: '101',
						title: 'Velvet Horizon',
						duration: 215,
						genre: 'Electronic',
						permalink: '/artist/velvet-horizon',
						license: 'CC BY 4.0',
						is_streamable: true,
						is_unlisted: false,
						user: { name: 'Kora' },
						artwork: {
							'150x150': 'http://insecure.example/150.jpg',
							'480x480': 'https://cdn.audius.co/480.jpg'
						}
					},
					{ id: '102', title: 'Opted Out', is_streamable: false },
					{ id: '103', title: 'Unlisted', is_unlisted: true },
					{ id: '104', title: 'Access Denied', access: { stream: false } },
					{
						id: '105',
						title: 'Gated',
						stream_conditions: { usdc_purchase: {} },
						access: { stream: false }
					}
				]
			})
		);

		const client = new AudiusClient({ fetchImpl: fetchMock });
		const page = await client.searchTracks('velvet', { limit: 5, page: 1 });

		expect(page.tracks).toHaveLength(1);
		expect(page.tracks[0]).toMatchObject({
			id: 'remote:audius:101',
			providerId: 'audius',
			externalId: '101',
			title: 'Velvet Horizon',
			artist: 'Kora',
			album: 'Electronic',
			durationMs: 215_000,
			artworkUrl: 'https://cdn.audius.co/480.jpg',
			licenseInfo: 'CC BY 4.0',
			attributionUrl: 'https://audius.co/artist/velvet-horizon'
		});
		expect(page.hasMore).toBe(true);

		// Verify CORS-safe headers (no User-Agent)
		const [, init] = fetchMock.mock.calls[0];
		const headers = init?.headers as Record<string, string>;
		expect(headers['User-Agent']).toBeUndefined();
		expect(headers.Accept).toBe('application/json');
	});

	it('returns empty page on blank query without fetching', async () => {
		const fetchMock = vi.fn<typeof fetch>();
		const client = new AudiusClient({ fetchImpl: fetchMock });

		const page = await client.searchTracks('   ');
		expect(page).toEqual({ tracks: [], page: 1, hasMore: false });
		expect(fetchMock).not.toHaveBeenCalled();
	});

	it('resolves stream URL with 4-minute TTL', () => {
		const client = new AudiusClient({ now: () => 1_000_000 });
		const stream = client.resolveStreamUrl('trk 99');

		expect(stream).toEqual({
			url: 'https://api.audius.co/v1/tracks/trk%2099/stream?app_name=SONORA',
			expiresAt: 1_240_000,
			providerId: 'audius'
		});
	});

	it('throws ApiError on rate limit (429)', async () => {
		const fetchMock = vi.fn<typeof fetch>().mockResolvedValue(jsonResponse({}, 429));
		const client = new AudiusClient({ fetchImpl: fetchMock });

		await expect(client.getTrendingTracks()).rejects.toMatchObject({
			name: 'ApiError',
			providerId: 'audius',
			statusCode: 429,
			isRateLimited: true
		} satisfies Partial<ApiError>);
	});
});
