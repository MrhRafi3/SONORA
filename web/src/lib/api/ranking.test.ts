import { describe, expect, it } from 'vitest';
import {
	classifyTrackVersion,
	deduplicateTracks,
	groupSearchResults,
	normalizeTrackText,
	rankOriginalTracks,
	scoreOriginalTrack
} from './ranking';
import type { Track } from './types';

function makeTrack(overrides: Partial<Track> & { id: string; title: string; artist: string }): Track {
	return {
		providerId: 'audius',
		externalId: overrides.id,
		album: 'Studio Album',
		durationMs: 210_000,
		artworkUrl: 'https://cdn.example/art.jpg',
		audioFormat: 'MP3',
		sampleRate: '44.1 kHz',
		bitDepth: '320 kbps',
		...overrides
	};
}

describe('ranking & version classification', () => {
	it('classifies original, remix, cover, live, instrumental, and alternate versions', () => {
		expect(classifyTrackVersion('Blinding Lights', 'The Weeknd')).toBe('original');
		expect(classifyTrackVersion('Blinding Lights (Club Remix)', 'DJ X')).toBe('remix');
		expect(classifyTrackVersion('Blinding Lights (Acoustic Cover)', 'Jane')).toBe('cover');
		expect(classifyTrackVersion('Blinding Lights (Live at Wembley)', 'The Weeknd')).toBe('live');
		expect(classifyTrackVersion('Blinding Lights (Instrumental)', 'The Weeknd')).toBe('instrumental');
		expect(classifyTrackVersion('Blinding Lights (Slowed + Reverb)', 'Editz')).toBe('alternate');
		expect(classifyTrackVersion('Blinding Lights (Nightcore)', 'NC')).toBe('alternate');
		expect(classifyTrackVersion('Blinding Lights', 'Nightcore Nation')).toBe('alternate');
	});

	it('normalizes release suffixes and punctuation consistently', () => {
		expect(normalizeTrackText('Midnight City (Official Audio) [Remastered]')).toBe('midnight city');
		expect(normalizeTrackText('Starboy (feat. Daft Punk)')).toBe('starboy');
	});

	it('ranks original studio version above nightcore, covers, remixes, slowed edits, and unrelated results', () => {
		const tracks: Track[] = [
			makeTrack({ id: 'nc', title: 'Midnight City (Nightcore)', artist: 'Nightcore Hub' }),
			makeTrack({ id: 'cov', title: 'Midnight City (Acoustic Cover)', artist: 'Cover Band' }),
			makeTrack({ id: 'slow', title: 'Midnight City (Slowed + Reverb)', artist: 'LoFi Edits' }),
			makeTrack({ id: 'rem', title: 'Midnight City (Club Remix)', artist: 'DJ Flip' }),
			makeTrack({ id: 'unrel', title: 'Completely Unrelated Podcast', artist: 'Random Host' }),
			makeTrack({ id: 'orig', title: 'Midnight City', artist: 'M83', album: 'Hurry Up, Were Dreaming' })
		];

		const ranked = rankOriginalTracks(tracks, 'M83 Midnight City');
		expect(ranked[0].id).toBe('orig');
		expect(ranked[ranked.length - 1].id).toBe('unrel');
		expect(scoreOriginalTrack(ranked[0], 'M83 Midnight City')).toBeGreaterThan(
			scoreOriginalTrack(ranked[1], 'M83 Midnight City')
		);
	});

	it('deduplicates cross-provider matches while preserving fallbackCandidates and never merging distinct versions', () => {
		const originalAudius = makeTrack({
			id: 'remote:audius:1',
			providerId: 'audius',
			externalId: '1',
			title: 'Echoes (Official Audio)',
			artist: 'Sol'
		});
		const originalArchive = makeTrack({
			id: 'remote:internet_archive:1',
			providerId: 'internet_archive',
			externalId: '1',
			title: 'Echoes',
			artist: 'Sol'
		});
		const remixAudius = makeTrack({
			id: 'remote:audius:2',
			providerId: 'audius',
			externalId: '2',
			title: 'Echoes (Remix)',
			artist: 'Sol'
		});
		const liveArchive = makeTrack({
			id: 'remote:internet_archive:2',
			providerId: 'internet_archive',
			externalId: '2',
			title: 'Echoes (Live at Red Rocks)',
			artist: 'Sol'
		});

		const deduped = deduplicateTracks([originalAudius, originalArchive, remixAudius, liveArchive]);
		expect(deduped).toHaveLength(3);
		expect(deduped[0].id).toBe('remote:audius:1');
		expect(deduped[0].fallbackCandidates?.map((t) => t.id)).toEqual(['remote:internet_archive:1']);
		expect(deduped.map((t) => t.versionType)).toEqual(['original', 'remix', 'live']);
	});

	it('groups search results into original, remixesAndCovers, and liveAndAlternate buckets', () => {
		const ranked = rankOriginalTracks(
			[
				makeTrack({ id: '1', title: 'Dawn', artist: 'Luna' }),
				makeTrack({ id: '2', title: 'Dawn (Remix)', artist: 'DJ' }),
				makeTrack({ id: '3', title: 'Dawn (Cover)', artist: 'Singer' }),
				makeTrack({ id: '4', title: 'Dawn (Live at Tokyo)', artist: 'Luna' }),
				makeTrack({ id: '5', title: 'Dawn (Slowed)', artist: 'Edits' })
			],
			'Luna Dawn'
		);

		const grouped = groupSearchResults(ranked);
		expect(grouped.original.map((t) => t.id)).toEqual(['1']);
		expect(grouped.remixesAndCovers.map((t) => t.id)).toEqual(['2', '3']);
		expect(grouped.liveAndAlternate.map((t) => t.id)).toEqual(['4', '5']);
	});
});
