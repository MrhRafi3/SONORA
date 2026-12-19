import { describe, expect, it, vi } from 'vitest';
import type { InternetArchiveClient } from './archive';
import type { AudiusClient } from './audius';
import { UnifiedCatalog } from './catalog';
import type { Track } from './types';

function makeTrack(providerId: 'audius' | 'internet_archive', id: string, title = 'Song', artist = 'Artist'): Track {
	return {
		id: `remote:${providerId}:${id}`,
		providerId,
		externalId: id,
		title,
		artist,
		album: 'Album',
		durationMs: 180_000,
		audioFormat: 'MP3',
		sampleRate: '44.1 kHz',
		bitDepth: '320 kbps'
	};
}

describe('UnifiedCatalog', () => {
	it('deduplicates tracks, handles partial provider failure, and emits partial results', async () => {
		const audius = {
			providerId: 'audius',
			displayName: 'Audius',
			searchTracks: vi.fn().mockResolvedValue({
				tracks: [makeTrack('audius', '1', 'Dawn', 'Luna')],
				page: 1,
				hasMore: true
			}),
			getTrendingTracks: vi.fn(),
			getTrackById: vi.fn(),
			resolveStreamUrl: vi.fn()
		} as unknown as AudiusClient;

		const archive = {
			providerId: 'internet_archive',
			displayName: 'Archive.org',
			searchTracks: vi.fn().mockRejectedValue(new Error('Archive down')),
			getTrendingTracks: vi.fn(),
			getTrackById: vi.fn(),
			resolveStreamUrl: vi.fn()
		} as unknown as InternetArchiveClient;

		const partials: number[] = [];
		const catalog = new UnifiedCatalog({ audius, archive });
		const res = await catalog.searchTracks('dawn', {
			onPartialResult: (p) => partials.push(p.tracks.length)
		});

		expect(partials).toEqual([1]);
		expect(res.tracks).toHaveLength(1);
		expect(res.hasMore).toBe(true);
		expect(res.providerErrors).toEqual({ internet_archive: 'Archive down' });
	});

	it('deduplicates identical title+artist across providers and preserves fallbackCandidates', async () => {
		const audius = {
			providerId: 'audius',
			displayName: 'Audius',
			searchTracks: vi.fn().mockResolvedValue({
				tracks: [makeTrack('audius', 'a1', 'Echoes', 'Sol')],
				page: 1,
				hasMore: false
			})
		} as unknown as AudiusClient;

		const archive = {
			providerId: 'internet_archive',
			displayName: 'Archive.org',
			searchTracks: vi.fn().mockResolvedValue({
				tracks: [makeTrack('internet_archive', 'ia1', 'echoes', 'sol')],
				page: 1,
				hasMore: false
			})
		} as unknown as InternetArchiveClient;

		const catalog = new UnifiedCatalog({ audius, archive });
		const res = await catalog.searchTracks('echoes');

		expect(res.tracks).toHaveLength(1);
		expect(res.tracks[0].fallbackCandidates).toHaveLength(1);
	});

	it('caches results for 5 minutes, dedupes in-flight calls, and caps cache at 50 entries', async () => {
		let nowMs = 1_000;
		const audiusSearch = vi.fn().mockImplementation(async (q: string) => ({
			tracks: [makeTrack('audius', q, q, 'Artist')],
			page: 1,
			hasMore: false
		}));

		const audius = {
			providerId: 'audius',
			displayName: 'Audius',
			searchTracks: audiusSearch
		} as unknown as AudiusClient;

		const archive = {
			providerId: 'internet_archive',
			displayName: 'Archive.org',
			searchTracks: vi.fn().mockResolvedValue({ tracks: [], page: 1, hasMore: false })
		} as unknown as InternetArchiveClient;

		const catalog = new UnifiedCatalog({
			audius,
			archive,
			now: () => nowMs
		});

		// In-flight deduplication
		const [r1, r2] = await Promise.all([
			catalog.searchTracks('Ambient'),
			catalog.searchTracks('ambient')
		]);
		expect(r1).toBe(r2);
		expect(audiusSearch).toHaveBeenCalledTimes(1);

		// Cache hit within 5 minutes
		nowMs += 4 * 60_000;
		await catalog.searchTracks('ambient');
		expect(audiusSearch).toHaveBeenCalledTimes(1);

		// Cache expiry after 5 minutes
		nowMs += 2 * 60_000;
		await catalog.searchTracks('ambient');
		expect(audiusSearch).toHaveBeenCalledTimes(2);

		// 50-entry cap
		for (let i = 0; i < 60; i++) {
			await catalog.searchTracks(`query-${i}`);
		}
		expect(catalog.cacheSize).toBe(50);
	});
});
