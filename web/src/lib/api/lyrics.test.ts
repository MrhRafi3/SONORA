import { describe, expect, it, vi } from 'vitest';
import {
	calculateLyricsMatchScore,
	findActiveLyricIndex,
	LrclibClient,
	parseLrcString
} from './lyrics';

function jsonResponse(body: unknown, status = 200): Response {
	return new Response(JSON.stringify(body), {
		status,
		headers: { 'Content-Type': 'application/json' }
	});
}

describe('LrclibClient & LRC parser', () => {
	it('parses [mm:ss.xx], [mm:ss.xxx], [mm:ss], multiple tags, and skips metadata headers', () => {
		const lrc = `
[ti:Midnight]
[ar:Sora]
[00:12.50]First line
[00:05.125][00:25]Repeated chorus
`;
		const lines = parseLrcString(lrc);
		expect(lines).toEqual([
			{ timestampMs: 5125, text: 'Repeated chorus' },
			{ timestampMs: 12500, text: 'First line' },
			{ timestampMs: 25000, text: 'Repeated chorus' }
		]);
	});

	it('scores exact title, artist, duration, and synced lyrics higher', () => {
		const syncedExact = calculateLyricsMatchScore(
			{
				id: 1,
				trackName: 'Horizon',
				artistName: 'Luna',
				durationSec: 200,
				syncedLyrics: '[00:01.00]Hi',
				instrumental: false
			},
			{ title: 'horizon', artist: 'luna', durationSec: 201 }
		);

		const plainPartial = calculateLyricsMatchScore(
			{
				id: 2,
				trackName: 'Horizon (Remix)',
				artistName: 'Luna Feat',
				durationSec: 240,
				plainLyrics: 'Hi',
				instrumental: false
			},
			{ title: 'horizon', artist: 'luna', durationSec: 201 }
		);

		expect(syncedExact).toBeGreaterThan(plainPartial);
	});

	it('falls back from /get 404 to /search and broad query', async () => {
		const fetchMock = vi
			.fn<typeof fetch>()
			.mockResolvedValueOnce(jsonResponse({}, 404))
			.mockResolvedValueOnce(jsonResponse([]))
			.mockResolvedValueOnce(
				jsonResponse([
					{
						id: 7,
						trackName: 'Drift',
						artistName: 'Kora',
						duration: 180,
						syncedLyrics: '[00:10.00]Floating away',
						instrumental: false
					}
				])
			);

		const client = new LrclibClient({ fetchImpl: fetchMock });
		const lyrics = await client.getBestLyrics('remote:audius:7', {
			title: 'Drift',
			artist: 'Kora',
			durationSec: 180
		});

		expect(fetchMock).toHaveBeenCalledTimes(3);
		expect(lyrics).toMatchObject({
			trackId: 'remote:audius:7',
			source: 'lrclib',
			lines: [{ timestampMs: 10_000, text: 'Floating away' }]
		});
	});

	it('binary-searches active lyric index across timestamps', () => {
		const lines = [
			{ timestampMs: 5000, text: 'A' },
			{ timestampMs: 12000, text: 'B' },
			{ timestampMs: 25000, text: 'C' }
		];
		expect(findActiveLyricIndex(lines, 1000)).toBe(-1);
		expect(findActiveLyricIndex(lines, 5000)).toBe(0);
		expect(findActiveLyricIndex(lines, 11999)).toBe(0);
		expect(findActiveLyricIndex(lines, 12000)).toBe(1);
		expect(findActiveLyricIndex(lines, 40000)).toBe(2);
		expect(findActiveLyricIndex([], 1000)).toBe(-1);
	});

	it('retries with cleaned title/artist and caches resolved lyrics', async () => {
		const fetchMock = vi
			.fn<typeof fetch>()
			.mockResolvedValueOnce(jsonResponse({}, 404))
			.mockResolvedValueOnce(jsonResponse([]))
			.mockResolvedValueOnce(jsonResponse([]))
			.mockResolvedValueOnce(
				jsonResponse({
					id: 9,
					trackName: 'Midnight City',
					artistName: 'M83',
					syncedLyrics: '[00:08.00]Waiting in a car',
					instrumental: false
				})
			);

		const client = new LrclibClient({ fetchImpl: fetchMock, useStorageCache: false });
		const first = await client.getBestLyrics('remote:audius:9', {
			title: 'Midnight City (Official Audio)',
			artist: 'M83 - Topic'
		});
		expect(first?.lines[0].text).toBe('Waiting in a car');

		// Second lookup hits in-memory cache without additional network requests
		const callsAfterFirst = fetchMock.mock.calls.length;
		const cached = await client.getBestLyrics('remote:audius:9', {
			title: 'Midnight City (Official Audio)',
			artist: 'M83 - Topic'
		});
		expect(cached?.lines[0].text).toBe('Waiting in a car');
		expect(fetchMock.mock.calls.length).toBe(callsAfterFirst);
	});
});
