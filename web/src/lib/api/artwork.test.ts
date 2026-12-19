import { describe, expect, it, vi } from 'vitest';
import {
	calculateArtworkConfidence,
	OnlineArtworkClient,
	STRICT_ARTWORK_CONFIDENCE_THRESHOLD,
	stringSimilarity
} from './artwork';

function jsonResponse(body: unknown, status = 200): Response {
	return new Response(JSON.stringify(body), {
		status,
		headers: { 'Content-Type': 'application/json' }
	});
}

describe('OnlineArtworkClient & confidence matching', () => {
	it('scores exact artist+album matches high and rejects mismatched candidates', () => {
		const exact = calculateArtworkConfidence({
			targetArtist: 'Daft Punk',
			targetAlbum: 'Random Access Memories (Deluxe Edition)',
			candidateArtist: 'Daft Punk',
			candidateAlbum: 'Random Access Memories'
		});
		expect(exact).toBeGreaterThanOrEqual(STRICT_ARTWORK_CONFIDENCE_THRESHOLD);

		const mismatch = calculateArtworkConfidence({
			targetArtist: 'Daft Punk',
			targetAlbum: 'Discovery',
			candidateArtist: 'Completely Different Artist',
			candidateAlbum: 'Unrelated Album'
		});
		expect(mismatch).toBeLessThan(0.5);
		expect(stringSimilarity('Discovery (Remastered)', 'Discovery')).toBe(1);
	});

	it('upgrades verified iTunes 100x100bb artwork to 600x600bb and caches result', async () => {
		const fetchMock = vi.fn<typeof fetch>().mockResolvedValue(
			jsonResponse({
				results: [
					{
						artistName: 'M83',
						collectionName: 'Hurry Up, Were Dreaming',
						artworkUrl100: 'https://is1-ssl.mzstatic.com/image/thumb/100x100bb.jpg'
					}
				]
			})
		);

		const client = new OnlineArtworkClient({ fetchImpl: fetchMock });
		const url1 = await client.resolveVerifiedArtwork({
			artist: 'M83',
			album: 'Hurry Up, Were Dreaming'
		});
		expect(url1).toBe('https://is1-ssl.mzstatic.com/image/thumb/600x600bb.jpg');

		const url2 = await client.resolveVerifiedArtwork({
			artist: 'M83',
			album: 'Hurry Up, Were Dreaming'
		});
		expect(url2).toBe(url1);
		expect(fetchMock).toHaveBeenCalledTimes(1);
	});

	it('returns null instead of uncertain artwork when candidates fail strict threshold', async () => {
		const fetchMock = vi
			.fn<typeof fetch>()
			.mockResolvedValueOnce(
				jsonResponse({
					results: [
						{
							artistName: 'Wrong Artist',
							collectionName: 'Wrong Album',
							artworkUrl100: 'https://is1-ssl.mzstatic.com/image/100x100bb.jpg'
						}
					]
				})
			)
			.mockResolvedValueOnce(jsonResponse({ releases: [] }));

		const client = new OnlineArtworkClient({ fetchImpl: fetchMock });
		const url = await client.resolveVerifiedArtwork({
			artist: 'Kora',
			album: 'Velvet Horizon'
		});
		expect(url).toBeNull();
	});
});
