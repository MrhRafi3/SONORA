import { describe, expect, it, vi } from 'vitest';
import {
	InternetArchiveClient,
	isPermittedDoc,
	sanitizeLucene,
	selectBestAudioFile
} from './archive';

function jsonResponse(body: unknown, status = 200): Response {
	return new Response(JSON.stringify(body), {
		status,
		headers: { 'Content-Type': 'application/json' }
	});
}

describe('InternetArchiveClient', () => {
	it('sanitizes Lucene special characters', () => {
		expect(sanitizeLucene('jazz + (live) - [bootleg] "1974":test')).toBe(
			'jazz    live     bootleg   1974  test'
		);
	});

	it('enforces open-license and collection permission filters', () => {
		expect(
			isPermittedDoc({ licenseurl: 'https://creativecommons.org/licenses/by/4.0/' })
		).toBe(true);
		expect(
			isPermittedDoc({ licenseurl: 'https://archive.org/about/publicdomain' })
		).toBe(true);
		expect(isPermittedDoc({ collection: ['etree', 'audio'] })).toBe(true);
		expect(isPermittedDoc({ collection: 'opensource_audio' })).toBe(true);
		expect(isPermittedDoc({ collection: ['commercial_restricted'] })).toBe(false);
	});

	it('selects best non-private positive-size audio file in mp3 -> m4a -> ogg -> flac order', () => {
		const selected = selectBestAudioFile([
			{ name: 'private.mp3', private: true, size: '1000' },
			{ name: 'empty.mp3', size: '0' },
			{ name: 'track.flac', size: '50000000' },
			{ name: 'track.ogg', size: '5000000' },
			{ name: 'folder/track 01.mp3', size: '4000000' }
		]);

		expect(selected).toEqual({
			name: 'folder/track 01.mp3',
			contentType: 'audio/mpeg'
		});
	});

	it('searches permitted docs and resolves encoded download URLs', async () => {
		const fetchMock = vi
			.fn<typeof fetch>()
			.mockResolvedValueOnce(
				jsonResponse({
					response: {
						docs: [
							{
								identifier: 'gd1977-05-08',
								title: 'Live at Barton Hall',
								creator: 'Grateful Dead',
								collection: ['etree'],
								licenseurl: ''
							},
							{
								identifier: 'blocked-item',
								title: 'Restricted',
								collection: ['restricted']
							}
						]
					}
				})
			)
			.mockResolvedValueOnce(
				jsonResponse({
					metadata: { collection: ['etree'] },
					files: [{ name: 'disc 1/01 Minglewood.mp3', size: '8000000' }]
				})
			);

		const client = new InternetArchiveClient({ fetchImpl: fetchMock, now: () => 10_000 });
		const page = await client.searchTracks('barton hall', { limit: 10, page: 1 });

		expect(page.tracks).toHaveLength(1);
		expect(page.tracks[0]).toMatchObject({
			id: 'remote:internet_archive:gd1977-05-08',
			providerId: 'internet_archive',
			externalId: 'gd1977-05-08',
			title: 'Live at Barton Hall',
			artist: 'Grateful Dead',
			artworkUrl: 'https://archive.org/services/img/gd1977-05-08',
			attributionUrl: 'https://archive.org/details/gd1977-05-08'
		});

		const stream = await client.resolveStreamUrl('gd1977-05-08');
		expect(stream).toEqual({
			url: 'https://archive.org/download/gd1977-05-08/disc%201/01%20Minglewood.mp3',
			contentType: 'audio/mpeg',
			expiresAt: 3_610_000,
			providerId: 'internet_archive'
		});
	});

	it('rejects stream resolution when metadata fails license filter', async () => {
		const fetchMock = vi.fn<typeof fetch>().mockResolvedValue(
			jsonResponse({
				metadata: { collection: ['proprietary'] },
				files: [{ name: 'song.mp3', size: '1234' }]
			})
		);
		const client = new InternetArchiveClient({ fetchImpl: fetchMock });

		await expect(client.resolveStreamUrl('bad-id')).rejects.toThrow(
			/open-license or Public Domain/
		);
	});
});
