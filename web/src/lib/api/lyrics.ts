import { ApiError, fetchJson } from './http';
import { normalizeTrackText } from './ranking';
import type { LyricLine, TrackLyrics } from './types';

export const LYRICS_CACHE_STORAGE_KEY = 'sonora_lyrics_cache.json';
const MAX_LYRICS_CACHE_ENTRIES = 30;

export interface LrclibSearchCandidate {
	id: number;
	trackName: string;
	artistName: string;
	albumName?: string;
	durationSec?: number;
	plainLyrics?: string;
	syncedLyrics?: string;
	instrumental: boolean;
}

export interface LrclibClientOptions {
	baseUrl?: string;
	timeoutMs?: number;
	fetchImpl?: typeof fetch;
	useStorageCache?: boolean;
}

interface CachedLyricsEntry {
	plainLyrics?: string;
	syncedLyrics?: string;
	source: string;
	cachedAt: number;
}

const LRC_TAG_REGEX = /\[(\d{1,2}):(\d{2})(?:\.(\d{1,3}))?\]/g;
const LRC_TIMESTAMP_START_REGEX = /^\[\d/;

/**
 * Parses an LRC string into chronologically sorted [LyricLine] items.
 * Handles `[mm:ss.xx]`, `[mm:ss.xxx]`, `[mm:ss]`, multiple timestamps per line,
 * and skips non-lyric metadata tags (`[ti:...]`, `[ar:...]`, `[al:...]`).
 */
export function parseLrcString(lrcText: string): LyricLine[] {
	const result: LyricLine[] = [];
	const lines = lrcText.split('\n');

	for (const rawLine of lines) {
		const line = rawLine.trim();
		if (!line) continue;

		if (line.startsWith('[') && !LRC_TIMESTAMP_START_REGEX.test(line)) {
			continue;
		}

		const matches = [...line.matchAll(LRC_TAG_REGEX)];
		if (matches.length === 0) continue;

		const textPart = line.replace(LRC_TAG_REGEX, '').trim();

		for (const match of matches) {
			const min = Number.parseInt(match[1] ?? '0', 10) || 0;
			const sec = Number.parseInt(match[2] ?? '0', 10) || 0;
			const fracStr = match[3] ?? '0';

			let ms = 0;
			if (fracStr.length === 1) {
				ms = (Number.parseInt(fracStr, 10) || 0) * 100;
			} else if (fracStr.length === 2) {
				ms = (Number.parseInt(fracStr, 10) || 0) * 10;
			} else {
				ms = Number.parseInt(fracStr.slice(0, 3), 10) || 0;
			}

			result.push({
				timestampMs: (min * 60 + sec) * 1000 + ms,
				text: textPart
			});
		}
	}

	result.sort((a, b) => a.timestampMs - b.timestampMs);
	return result;
}

/**
 * Binary-searches sorted LRC lines for the active line index at [positionMs].
 * Returns -1 if [lines] is empty or playback has not reached the first timestamp.
 */
export function findActiveLyricIndex(lines: readonly LyricLine[], positionMs: number): number {
	if (lines.length === 0 || !Number.isFinite(positionMs)) return -1;
	if (positionMs < lines[0].timestampMs) return -1;

	let low = 0;
	let high = lines.length - 1;
	let active = 0;
	while (low <= high) {
		const mid = (low + high) >> 1;
		if (lines[mid].timestampMs <= positionMs) {
			active = mid;
			low = mid + 1;
		} else {
			high = mid - 1;
		}
	}
	return active;
}

export function buildLyricLines(plainLyrics?: string, syncedLyrics?: string): LyricLine[] {
	if (syncedLyrics && syncedLyrics.trim()) {
		const parsed = parseLrcString(syncedLyrics);
		if (parsed.length > 0) return parsed;
	}
	if (plainLyrics && plainLyrics.trim()) {
		return plainLyrics
			.split('\n')
			.map((l) => l.trim())
			.filter(Boolean)
			.map((text) => ({ timestampMs: 0, text }));
	}
	return [];
}

export function calculateLyricsMatchScore(
	candidate: LrclibSearchCandidate,
	target: { title: string; artist: string; durationSec?: number }
): number {
	let score = 0;
	const candTitle = candidate.trackName.toLowerCase().trim();
	const candArtist = candidate.artistName.toLowerCase().trim();
	const tgtTitle = target.title.toLowerCase().trim();
	const tgtArtist = target.artist.toLowerCase().trim();

	if (candTitle === tgtTitle) score += 40;
	else if (candTitle.includes(tgtTitle) || tgtTitle.includes(candTitle)) score += 20;

	if (candArtist === tgtArtist) score += 40;
	else if (candArtist.includes(tgtArtist) || tgtArtist.includes(candArtist)) score += 20;

	if (
		target.durationSec &&
		target.durationSec > 0 &&
		candidate.durationSec &&
		candidate.durationSec > 0
	) {
		const diff = Math.abs(target.durationSec - candidate.durationSec);
		if (diff <= 2) score += 20;
		else if (diff <= 5) score += 10;
	}

	if (candidate.syncedLyrics && candidate.syncedLyrics.trim()) {
		score += 15;
	}

	return score;
}

export function buildLyricsCacheKey(title: string, artist: string): string {
	const normTitle = normalizeTrackText(title) || title.toLowerCase().trim();
	const normArtist = normalizeTrackText(artist) || artist.toLowerCase().trim();
	return `${normTitle}::${normArtist}`;
}

export class LrclibClient {
	private readonly baseUrl: string;
	private readonly timeoutMs: number;
	private readonly fetchImpl: typeof fetch;
	private readonly useStorageCache: boolean;
	private readonly memoryCache = new Map<string, CachedLyricsEntry>();
	private readonly inFlight = new Map<string, Promise<TrackLyrics | null>>();

	constructor(options: LrclibClientOptions = {}) {
		this.baseUrl = options.baseUrl ?? 'https://lrclib.net/api';
		this.timeoutMs = options.timeoutMs ?? 8_000;
		this.fetchImpl = options.fetchImpl ?? fetch;
		this.useStorageCache = options.useStorageCache ?? typeof globalThis.localStorage !== 'undefined';
		if (this.useStorageCache) {
			this.hydrateCache();
		}
	}

	async getExactLyrics(params: {
		title: string;
		artist: string;
		album?: string;
		durationSec?: number;
	}): Promise<LrclibSearchCandidate | null> {
		const url = new URL(`${this.baseUrl}/get`);
		url.searchParams.set('track_name', params.title.trim());
		url.searchParams.set('artist_name', params.artist.trim());
		if (params.album && params.album.trim() && params.album !== 'Unknown Album') {
			url.searchParams.set('album_name', params.album.trim());
		}
		if (params.durationSec && params.durationSec > 0) {
			url.searchParams.set('duration', String(Math.round(params.durationSec)));
		}

		try {
			const data = await fetchJson<Record<string, unknown>>(url.toString(), {
				providerId: 'lrclib',
				providerLabel: 'LRCLIB',
				timeoutMs: this.timeoutMs,
				fetchImpl: this.fetchImpl
			});
			const parsed = parseCandidate(data);
			return hasContent(parsed) ? parsed : null;
		} catch (error) {
			if (error instanceof ApiError && error.statusCode === 404) {
				return null;
			}
			return null;
		}
	}

	async searchLyrics(params: {
		title: string;
		artist: string;
		album?: string;
		durationSec?: number;
	}): Promise<LrclibSearchCandidate[]> {
		const results: LrclibSearchCandidate[] = [];

		const url = new URL(`${this.baseUrl}/search`);
		url.searchParams.set('track_name', params.title.trim());
		url.searchParams.set('artist_name', params.artist.trim());
		if (params.album && params.album.trim() && params.album !== 'Unknown Album') {
			url.searchParams.set('album_name', params.album.trim());
		}

		try {
			const decoded = await fetchJson<unknown>(url.toString(), {
				providerId: 'lrclib',
				providerLabel: 'LRCLIB',
				timeoutMs: this.timeoutMs,
				fetchImpl: this.fetchImpl
			});
			if (Array.isArray(decoded)) {
				for (const item of decoded) {
					if (!item || typeof item !== 'object') continue;
					const candidate = parseCandidate(item as Record<string, unknown>);
					if (hasContent(candidate)) results.push(candidate);
				}
			}

			if (results.length === 0) {
				const broadQuery = `${params.title.trim()} ${params.artist.trim()}`.trim();
				if (broadQuery) {
					const broadUrl = new URL(`${this.baseUrl}/search`);
					broadUrl.searchParams.set('q', broadQuery);
					const broadDecoded = await fetchJson<unknown>(broadUrl.toString(), {
						providerId: 'lrclib',
						providerLabel: 'LRCLIB',
						timeoutMs: this.timeoutMs,
						fetchImpl: this.fetchImpl
					});
					if (Array.isArray(broadDecoded)) {
						for (const item of broadDecoded) {
							if (!item || typeof item !== 'object') continue;
							const candidate = parseCandidate(item as Record<string, unknown>);
							if (hasContent(candidate)) results.push(candidate);
						}
					}
				}
			}

			results.sort(
				(a, b) =>
					calculateLyricsMatchScore(b, params) - calculateLyricsMatchScore(a, params)
			);
			return results;
		} catch {
			return [];
		}
	}

	async getBestLyrics(
		trackId: string,
		params: { title: string; artist: string; album?: string; durationSec?: number }
	): Promise<TrackLyrics | null> {
		const cacheKey = buildLyricsCacheKey(params.title, params.artist);
		const cached = this.memoryCache.get(cacheKey);
		if (cached) {
			return {
				trackId,
				plainLyrics: cached.plainLyrics,
				syncedLyrics: cached.syncedLyrics,
				lines: buildLyricLines(cached.plainLyrics, cached.syncedLyrics),
				source: cached.source
			};
		}

		const pending = this.inFlight.get(cacheKey);
		if (pending) {
			const shared = await pending;
			return shared ? { ...shared, trackId } : null;
		}

		const promise = this.resolveBestUncached(trackId, params, cacheKey);
		this.inFlight.set(cacheKey, promise);
		try {
			return await promise;
		} finally {
			this.inFlight.delete(cacheKey);
		}
	}

	clearCache(): void {
		this.memoryCache.clear();
		if (this.useStorageCache) {
			try {
				globalThis.localStorage?.removeItem(LYRICS_CACHE_STORAGE_KEY);
			} catch {
				// Ignore storage errors
			}
		}
	}

	private async resolveBestUncached(
		trackId: string,
		params: { title: string; artist: string; album?: string; durationSec?: number },
		cacheKey: string
	): Promise<TrackLyrics | null> {
		const exact = await this.getExactLyrics(params);
		if (exact) {
			return this.storeAndBuild(trackId, exact, cacheKey);
		}

		const candidates = await this.searchLyrics(params);
		if (candidates.length > 0) {
			return this.storeAndBuild(trackId, candidates[0], cacheKey);
		}

		// Clean title/artist fallback (e.g. strips "(Official Audio)", "[Remastered]", "- Topic")
		const cleanedTitle = normalizeTrackText(params.title);
		const cleanedArtist = normalizeTrackText(params.artist.replace(/\s*-\s*topic$/i, ''));
		if (
			cleanedTitle &&
			(cleanedTitle !== params.title.toLowerCase().trim() ||
				cleanedArtist !== params.artist.toLowerCase().trim())
		) {
			const cleanParams = {
				title: cleanedTitle,
				artist: cleanedArtist || params.artist,
				durationSec: params.durationSec
			};
			const cleanExact = await this.getExactLyrics(cleanParams);
			if (cleanExact) {
				return this.storeAndBuild(trackId, cleanExact, cacheKey);
			}
			const cleanCandidates = await this.searchLyrics(cleanParams);
			if (cleanCandidates.length > 0) {
				return this.storeAndBuild(trackId, cleanCandidates[0], cacheKey);
			}
		}

		return null;
	}

	private storeAndBuild(
		trackId: string,
		candidate: LrclibSearchCandidate,
		cacheKey: string
	): TrackLyrics {
		const entry: CachedLyricsEntry = {
			plainLyrics: candidate.plainLyrics,
			syncedLyrics: candidate.syncedLyrics,
			source: 'lrclib',
			cachedAt: Date.now()
		};
		if (this.memoryCache.size >= MAX_LYRICS_CACHE_ENTRIES) {
			const oldest = this.memoryCache.keys().next().value;
			if (oldest !== undefined) this.memoryCache.delete(oldest);
		}
		this.memoryCache.set(cacheKey, entry);
		this.persistCache();
		return toTrackLyrics(trackId, candidate);
	}

	private hydrateCache(): void {
		try {
			const raw = globalThis.localStorage?.getItem(LYRICS_CACHE_STORAGE_KEY);
			if (!raw) return;
			const parsed: unknown = JSON.parse(raw);
			if (!parsed || typeof parsed !== 'object' || Array.isArray(parsed)) return;
			for (const [key, value] of Object.entries(parsed as Record<string, unknown>)) {
				if (!value || typeof value !== 'object') continue;
				const v = value as Record<string, unknown>;
				const plainLyrics = typeof v.plainLyrics === 'string' ? v.plainLyrics : undefined;
				const syncedLyrics = typeof v.syncedLyrics === 'string' ? v.syncedLyrics : undefined;
				if (!plainLyrics && !syncedLyrics) continue;
				this.memoryCache.set(key, {
					plainLyrics,
					syncedLyrics,
					source: typeof v.source === 'string' ? v.source : 'lrclib',
					cachedAt: typeof v.cachedAt === 'number' ? v.cachedAt : 0
				});
				if (this.memoryCache.size >= MAX_LYRICS_CACHE_ENTRIES) break;
			}
		} catch {
			// Ignore malformed storage
		}
	}

	private persistCache(): void {
		if (!this.useStorageCache) return;
		try {
			const obj: Record<string, CachedLyricsEntry> = {};
			for (const [k, v] of this.memoryCache.entries()) {
				obj[k] = v;
			}
			globalThis.localStorage?.setItem(LYRICS_CACHE_STORAGE_KEY, JSON.stringify(obj));
		} catch {
			// Ignore quota / private mode errors
		}
	}
}

function parseCandidate(data: Record<string, unknown>): LrclibSearchCandidate {
	return {
		id: typeof data.id === 'number' ? data.id : 0,
		trackName: typeof data.trackName === 'string' ? data.trackName : '',
		artistName: typeof data.artistName === 'string' ? data.artistName : '',
		albumName: typeof data.albumName === 'string' ? data.albumName : undefined,
		durationSec: typeof data.duration === 'number' ? data.duration : undefined,
		plainLyrics: typeof data.plainLyrics === 'string' ? data.plainLyrics : undefined,
		syncedLyrics: typeof data.syncedLyrics === 'string' ? data.syncedLyrics : undefined,
		instrumental: data.instrumental === true
	};
}

function hasContent(c: LrclibSearchCandidate): boolean {
	return Boolean(
		(c.syncedLyrics && c.syncedLyrics.trim()) || (c.plainLyrics && c.plainLyrics.trim())
	);
}

function toTrackLyrics(trackId: string, candidate: LrclibSearchCandidate): TrackLyrics {
	return {
		trackId,
		plainLyrics: candidate.plainLyrics,
		syncedLyrics: candidate.syncedLyrics,
		lines: buildLyricLines(candidate.plainLyrics, candidate.syncedLyrics),
		source: 'lrclib'
	};
}

export const lrclibClient = new LrclibClient();
