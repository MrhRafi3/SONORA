import type { Track, TrackVersionType } from './types';

const REMIX_PATTERN =
	/\b(remix|remixed|flip|mashup|bootleg|rework|club\s*mix|dub\s*mix|extended\s*mix)\b/i;
const COVER_PATTERN = /\b(cover|tribute|karaoke|sing[\s-]*along)\b/i;
const LIVE_PATTERN =
	/\b(live\s+(at|from|in|on|version|session|recording)|unplugged|in\s+concert|in\s+session)\b|\(\s*live\s*\)|\[\s*live\s*\]/i;
const INSTRUMENTAL_PATTERN = /\b(instrumental|backing\s*track|no\s*vocals)\b/i;
const ALTERNATE_PATTERN =
	/\b(nightcore|sped\s*up|slowed|reverb|fan\s*edit|8d\s*audio|bass\s*boosted|edit)\b/i;

const ALTERNATE_ARTIST_PATTERN = /\b(remix|nightcore|karaoke|tribute)\b/i;

const GENERIC_ALBUMS = new Set(['', 'single', 'audius', 'internet archive']);

export interface GroupedSearchResults {
	original: Track[];
	remixesAndCovers: Track[];
	liveAndAlternate: Track[];
}

export function normalizeTrackText(value: string): string {
	return value
		.toLowerCase()
		.replace(/\([^)]*\)/g, ' ')
		.replace(/\[[^\]]*\]/g, ' ')
		.replace(/\b(official\s*(audio|video|lyric\s*video)?|remastered|deluxe|edition|single|ep|hd|hq)\b/g, ' ')
		.replace(/[^a-z0-9\s]/g, ' ')
		.replace(/\s+/g, ' ')
		.trim();
}

export function classifyTrackVersion(title: string, artist = ''): TrackVersionType {
	const text = title.trim();
	if (REMIX_PATTERN.test(text)) return 'remix';
	if (COVER_PATTERN.test(text)) return 'cover';
	if (LIVE_PATTERN.test(text)) return 'live';
	if (INSTRUMENTAL_PATTERN.test(text)) return 'instrumental';
	if (ALTERNATE_PATTERN.test(text)) return 'alternate';
	if (artist && ALTERNATE_ARTIST_PATTERN.test(artist)) return 'alternate';
	return 'original';
}

/**
 * Scores a [Track] for original studio recording priority against [query].
 * Mirrors Flutter's `YouTubeMusicProviderAdapter.scoreOriginalTrack` while
 * adding unrelated-result demotion and normalized title/artist matching.
 */
export function scoreOriginalTrack(track: Track, query: string): number {
	const q = query.trim().toLowerCase();
	const normQ = normalizeTrackText(query);
	const titleLower = track.title.toLowerCase().trim();
	const artistLower = track.artist.toLowerCase().trim();
	const normTitle = normalizeTrackText(track.title);
	const normArtist = normalizeTrackText(track.artist);
	const versionType = track.versionType ?? classifyTrackVersion(track.title, track.artist);

	let score = 0;

	if (track.providerId === 'internet_archive') {
		score += 10;
	}

	if (q) {
		if (artistLower === q) {
			score += 120;
		} else if (artistLower.includes(q)) {
			score += 80;
		}

		if (titleLower === q) {
			score += 90;
		} else if (titleLower.includes(q)) {
			score += 40;
		}

		if (normQ && (normTitle === normQ || normArtist === normQ)) {
			score += 30;
		}

		const tokens = q.split(/\s+/).filter((t) => t.length >= 2);
		if (tokens.length > 0) {
			let matchedTokens = 0;
			for (const token of tokens) {
				if (
					artistLower.includes(token) ||
					titleLower.includes(token) ||
					normArtist.includes(token) ||
					normTitle.includes(token)
				) {
					matchedTokens += 1;
				}
			}
			score += matchedTokens * 15;
			if (matchedTokens === 0) {
				score -= 250;
			}
		}
	}

	const durationSec = track.durationMs / 1000;
	if (durationSec >= 60 && durationSec <= 720) {
		score += 15;
	} else if (durationSec > 0 && durationSec < 45) {
		score -= 35;
	}

	if (!GENERIC_ALBUMS.has(track.album.toLowerCase().trim())) {
		score += 10;
	}

	if (track.artworkUrl) {
		score += 5;
	}

	if (versionType !== 'original') {
		score -= 100;
	}

	if (ALTERNATE_ARTIST_PATTERN.test(artistLower)) {
		score -= 60;
	}

	return score;
}

/**
 * Stable-sorts [tracks] so original studio recordings matching [query] appear first,
 * annotating each track with its classified [TrackVersionType].
 */
export function rankOriginalTracks(tracks: readonly Track[], query: string): Track[] {
	const annotated = tracks.map((track) => ({
		...track,
		versionType: track.versionType ?? classifyTrackVersion(track.title, track.artist)
	}));

	if (annotated.length <= 1 || !query.trim()) {
		return annotated;
	}

	const indexed = annotated.map((track, index) => ({
		track,
		index,
		score: scoreOriginalTrack(track, query)
	}));

	indexed.sort((a, b) => {
		if (b.score !== a.score) return b.score - a.score;
		return a.index - b.index;
	});

	return indexed.map((entry) => entry.track);
}

/**
 * Deduplicates tracks across providers using normalized title + artist + versionType.
 * Distinct versions (e.g. original vs remix/live/cover) and distinct artists are never merged.
 * Duplicate cross-provider tracks are preserved on the primary track's `fallbackCandidates`.
 */
export function deduplicateTracks(tracks: readonly Track[]): Track[] {
	const seenIds = new Set<string>();
	const byKey = new Map<string, Track>();
	const result: Track[] = [];

	for (const raw of tracks) {
		if (seenIds.has(raw.id)) continue;
		seenIds.add(raw.id);

		const versionType = raw.versionType ?? classifyTrackVersion(raw.title, raw.artist);
		const track: Track = raw.versionType ? raw : { ...raw, versionType };
		const normTitle = normalizeTrackText(track.title) || track.title.toLowerCase().trim();
		const normArtist = normalizeTrackText(track.artist) || track.artist.toLowerCase().trim();
		const key = `${normTitle}::${normArtist}::${versionType}`;

		const existing = byKey.get(key);
		if (!existing) {
			byKey.set(key, track);
			result.push(track);
			continue;
		}

		// Attach duplicate from another provider (or alternate ID) as fallback candidate
		const fallbacks = existing.fallbackCandidates ?? [];
		if (!fallbacks.some((c) => c.id === track.id)) {
			existing.fallbackCandidates = [...fallbacks, track];
		}
	}

	return result;
}

/**
 * Groups ranked tracks into clear presentation buckets without hiding alternate versions.
 */
export function groupSearchResults(tracks: readonly Track[]): GroupedSearchResults {
	const original: Track[] = [];
	const remixesAndCovers: Track[] = [];
	const liveAndAlternate: Track[] = [];

	for (const track of tracks) {
		const version = track.versionType ?? classifyTrackVersion(track.title, track.artist);
		if (version === 'original') {
			original.push(track);
		} else if (version === 'remix' || version === 'cover') {
			remixesAndCovers.push(track);
		} else {
			liveAndAlternate.push(track);
		}
	}

	return { original, remixesAndCovers, liveAndAlternate };
}
