import { fetchJson } from './http';

export type ArtworkSourceProvider = 'itunes' | 'musicbrainz';

export interface ArtworkMatch {
	album: string;
	artist: string;
	imageUrl: string;
	provider: ArtworkSourceProvider;
	confidence: number;
	releaseYear?: string;
}

export const STRICT_ARTWORK_CONFIDENCE_THRESHOLD = 0.82;

export function normalizeArtworkText(value: string): string {
	return value
		.toLowerCase()
		.replace(/\([^)]*\)/g, '')
		.replace(/\[[^\]]*\]/g, '')
		.replace(/\b(remastered|deluxe|version|edition|single|ep)\b/g, '')
		.replace(/[^a-z0-9\s]/g, '')
		.replace(/\s+/g, ' ')
		.trim();
}

function levenshtein(s: string, t: string): number {
	if (s === t) return 0;
	if (!s.length) return t.length;
	if (!t.length) return s.length;

	let prev = Array.from({ length: t.length + 1 }, (_, i) => i);
	let curr = new Array<number>(t.length + 1).fill(0);

	for (let i = 0; i < s.length; i++) {
		curr[0] = i + 1;
		for (let j = 0; j < t.length; j++) {
			const cost = s.charCodeAt(i) === t.charCodeAt(j) ? 0 : 1;
			curr[j + 1] = Math.min(curr[j] + 1, prev[j + 1] + 1, prev[j] + cost);
		}
		[prev, curr] = [curr, prev];
	}
	return prev[t.length];
}

export function stringSimilarity(a: string, b: string): number {
	const cleanA = normalizeArtworkText(a);
	const cleanB = normalizeArtworkText(b);

	if (!cleanA && !cleanB) return 1;
	if (!cleanA || !cleanB) return 0;
	if (cleanA === cleanB) return 1;

	if (cleanA.includes(cleanB) || cleanB.includes(cleanA)) {
		const shorter = Math.min(cleanA.length, cleanB.length);
		const longer = Math.max(cleanA.length, cleanB.length);
		return Math.min(0.96, Math.max(0.75, shorter / longer));
	}

	const dist = levenshtein(cleanA, cleanB);
	const maxLen = Math.max(cleanA.length, cleanB.length);
	return Math.min(1, Math.max(0, 1 - dist / maxLen));
}

/**
 * Port of Flutter's `ArtworkMatch.calculateConfidence`.
 * Strictly requires both artist and album/title similarity.
 */
export function calculateArtworkConfidence(params: {
	targetArtist: string;
	targetAlbum: string;
	candidateArtist: string;
	candidateAlbum: string;
}): number {
	const artistSim = stringSimilarity(params.targetArtist, params.candidateArtist);
	const albumSim = stringSimilarity(params.targetAlbum, params.candidateAlbum);

	if (artistSim < 0.5 || albumSim < 0.4) {
		return (artistSim * 0.5 + albumSim * 0.5) * 0.5;
	}
	return Math.min(1, Math.max(0, artistSim * 0.55 + albumSim * 0.45));
}

export interface ArtworkClientOptions {
	timeoutMs?: number;
	fetchImpl?: typeof fetch;
	maxCacheEntries?: number;
}

export class OnlineArtworkClient {
	private readonly timeoutMs: number;
	private readonly fetchImpl: typeof fetch;
	private readonly maxCacheEntries: number;
	private readonly cache = new Map<string, string | null>();
	private readonly inFlight = new Map<string, Promise<string | null>>();

	constructor(options: ArtworkClientOptions = {}) {
		this.timeoutMs = options.timeoutMs ?? 6_000;
		this.fetchImpl = options.fetchImpl ?? fetch;
		this.maxCacheEntries = options.maxCacheEntries ?? 100;
	}

	/**
	 * Resolves a verified HTTPS artwork URL only when confidence >= [STRICT_ARTWORK_CONFIDENCE_THRESHOLD].
	 * Never returns uncertain matches.
	 */
	async resolveVerifiedArtwork(params: {
		artist: string;
		album?: string;
		title?: string;
	}): Promise<string | null> {
		const artist = params.artist.trim();
		const targetAlbum =
			params.album &&
			params.album.trim() &&
			!['single', 'audius', 'internet archive', 'unknown album'].includes(
				params.album.trim().toLowerCase()
			)
				? params.album.trim()
				: (params.title ?? '').trim();

		if (!normalizeArtworkText(artist) || !normalizeArtworkText(targetAlbum)) {
			return null;
		}

		const cacheKey = `${normalizeArtworkText(artist)}::${normalizeArtworkText(targetAlbum)}`;
		if (this.cache.has(cacheKey)) {
			return this.cache.get(cacheKey) ?? null;
		}
		const pending = this.inFlight.get(cacheKey);
		if (pending) return pending;

		const promise = this.lookup(artist, targetAlbum, cacheKey);
		this.inFlight.set(cacheKey, promise);
		try {
			return await promise;
		} finally {
			this.inFlight.delete(cacheKey);
		}
	}

	clearCache(): void {
		this.cache.clear();
	}

	private async lookup(artist: string, album: string, cacheKey: string): Promise<string | null> {
		const matches: ArtworkMatch[] = [];

		try {
			matches.push(...(await this.searchItunes(artist, album)));
		} catch {
			// Fall through to MusicBrainz
		}

		const bestItunes = pickBestHighConfidence(matches);
		if (bestItunes) {
			this.store(cacheKey, bestItunes.imageUrl);
			return bestItunes.imageUrl;
		}

		try {
			matches.push(...(await this.searchMusicBrainz(artist, album)));
		} catch {
			// Ignore fallback failure
		}

		const best = pickBestHighConfidence(matches);
		const resolved = best?.imageUrl ?? null;
		this.store(cacheKey, resolved);
		return resolved;
	}

	private async searchItunes(artist: string, album: string): Promise<ArtworkMatch[]> {
		const url = new URL('https://itunes.apple.com/search');
		url.searchParams.set('term', `${artist} ${album}`.trim());
		url.searchParams.set('entity', 'album');
		url.searchParams.set('limit', '5');

		const data = await fetchJson<{ results?: unknown }>(url.toString(), {
			providerId: 'audius',
			providerLabel: 'iTunes',
			timeoutMs: this.timeoutMs,
			fetchImpl: this.fetchImpl
		});

		const rawList = Array.isArray(data?.results) ? data.results : [];
		const out: ArtworkMatch[] = [];

		for (const item of rawList) {
			if (!item || typeof item !== 'object') continue;
			const rec = item as Record<string, unknown>;
			const candArtist = typeof rec.artistName === 'string' ? rec.artistName : '';
			const candAlbum = typeof rec.collectionName === 'string' ? rec.collectionName : '';
			const rawArt = typeof rec.artworkUrl100 === 'string' ? rec.artworkUrl100.trim() : '';
			if (!rawArt.startsWith('https://')) continue;

			const highRes = rawArt.replace('100x100bb', '600x600bb');
			const confidence = calculateArtworkConfidence({
				targetArtist: artist,
				targetAlbum: album,
				candidateArtist: candArtist,
				candidateAlbum: candAlbum
			});
			const releaseDate = typeof rec.releaseDate === 'string' ? rec.releaseDate : undefined;

			out.push({
				album: candAlbum,
				artist: candArtist,
				imageUrl: highRes,
				provider: 'itunes',
				confidence,
				releaseYear: releaseDate && releaseDate.length >= 4 ? releaseDate.slice(0, 4) : undefined
			});
		}

		return out;
	}

	private async searchMusicBrainz(artist: string, album: string): Promise<ArtworkMatch[]> {
		const url = new URL('https://musicbrainz.org/ws/2/release/');
		url.searchParams.set('query', `release:"${album}" AND artist:"${artist}"`);
		url.searchParams.set('fmt', 'json');
		url.searchParams.set('limit', '3');

		const data = await fetchJson<{ releases?: unknown }>(url.toString(), {
			providerId: 'audius',
			providerLabel: 'MusicBrainz',
			timeoutMs: this.timeoutMs,
			fetchImpl: this.fetchImpl
		});

		const releases = Array.isArray(data?.releases) ? data.releases : [];
		const out: ArtworkMatch[] = [];

		for (const item of releases) {
			if (!item || typeof item !== 'object') continue;
			const rec = item as Record<string, unknown>;
			const mbid = typeof rec.id === 'string' ? rec.id.trim() : '';
			const candAlbum = typeof rec.title === 'string' ? rec.title : '';
			const credits = Array.isArray(rec['artist-credit']) ? rec['artist-credit'] : [];
			const firstCredit = credits[0] as Record<string, unknown> | undefined;
			const candArtist = typeof firstCredit?.name === 'string' ? firstCredit.name : '';
			if (!mbid) continue;

			const confidence = calculateArtworkConfidence({
				targetArtist: artist,
				targetAlbum: album,
				candidateArtist: candArtist,
				candidateAlbum: candAlbum
			});

			out.push({
				album: candAlbum,
				artist: candArtist,
				imageUrl: `https://coverartarchive.org/release/${encodeURIComponent(mbid)}/front-500`,
				provider: 'musicbrainz',
				confidence
			});
		}

		return out;
	}

	private store(key: string, value: string | null): void {
		if (this.cache.size >= this.maxCacheEntries) {
			const oldest = this.cache.keys().next().value;
			if (oldest !== undefined) this.cache.delete(oldest);
		}
		this.cache.set(key, value);
	}
}

function pickBestHighConfidence(matches: ArtworkMatch[]): ArtworkMatch | null {
	const qualifying = matches.filter((m) => m.confidence >= STRICT_ARTWORK_CONFIDENCE_THRESHOLD);
	if (qualifying.length === 0) return null;
	qualifying.sort((a, b) => b.confidence - a.confidence);
	return qualifying[0];
}

export const onlineArtworkClient = new OnlineArtworkClient();
