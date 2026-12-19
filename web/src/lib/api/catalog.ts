import { InternetArchiveClient } from './archive';
import { AudiusClient } from './audius';
import { deduplicateTracks, rankOriginalTracks } from './ranking';
import type { ProviderId, ResolvedStream, SearchResult, Track } from './types';
import { YouTubeOfficialClient } from './youtube';

export interface CatalogProvider {
	readonly providerId: ProviderId;
	readonly displayName: string;
	searchTracks(
		query: string,
		options?: { limit?: number; page?: number }
	): Promise<{ tracks: Track[]; page: number; hasMore: boolean }>;
	getTrendingTracks(limit?: number): Promise<Track[]>;
	getTrackById(externalId: string): Promise<Track | null>;
	resolveStreamUrl(externalId: string): Promise<ResolvedStream> | ResolvedStream;
}

interface CachedSearchEntry {
	result: SearchResult;
	expiresAt: number;
}

export interface UnifiedCatalogOptions {
	audius?: AudiusClient;
	archive?: InternetArchiveClient;
	youtube?: YouTubeOfficialClient;
	cacheTtlMs?: number;
	maxCacheEntries?: number;
	providerTimeoutMs?: number;
	now?: () => number;
}

export class UnifiedCatalog {
	private readonly providers: readonly CatalogProvider[];
	private readonly audius: AudiusClient;
	private readonly archive: InternetArchiveClient;
	private readonly youtube?: YouTubeOfficialClient;
	private readonly cacheTtlMs: number;
	private readonly maxCacheEntries: number;
	private readonly providerTimeoutMs: number;
	private readonly now: () => number;

	private readonly cache = new Map<string, CachedSearchEntry>();
	private readonly inFlight = new Map<string, Promise<SearchResult>>();

	constructor(options: UnifiedCatalogOptions = {}) {
		this.audius = options.audius ?? new AudiusClient();
		this.archive = options.archive ?? new InternetArchiveClient();
		this.youtube = options.youtube;
		this.providers = this.youtube
			? [this.youtube, this.audius, this.archive]
			: [this.audius, this.archive];
		this.cacheTtlMs = options.cacheTtlMs ?? 5 * 60_000;
		this.maxCacheEntries = options.maxCacheEntries ?? 50;
		this.providerTimeoutMs = options.providerTimeoutMs ?? 6_000;
		this.now = options.now ?? Date.now;
	}

	async searchTracks(
		query: string,
		options: {
			limit?: number;
			page?: number;
			providerId?: ProviderId;
			onPartialResult?: (partial: SearchResult) => void;
		} = {}
	): Promise<SearchResult> {
		const trimmed = query.trim();
		if (!trimmed) {
			return { tracks: [], hasMore: false, providerErrors: {} };
		}

		const limit = options.limit ?? 20;
		const page = Math.max(1, options.page ?? 1);
		const cacheKey = `${trimmed.toLowerCase()}::p${page}::l${limit}::${options.providerId ?? 'all'}`;

		const cached = this.cache.get(cacheKey);
		if (cached && this.now() < cached.expiresAt) {
			return cached.result;
		}
		if (cached) {
			this.cache.delete(cacheKey);
		}

		const pending = this.inFlight.get(cacheKey);
		if (pending) {
			return pending;
		}

		const promise = this.executeSearch({
			query: trimmed,
			limit,
			page,
			providerId: options.providerId,
			cacheKey,
			onPartialResult: options.onPartialResult
		});
		this.inFlight.set(cacheKey, promise);
		return promise;
	}

	async getTrendingTracks(limit = 20): Promise<Track[]> {
		const results = await Promise.allSettled([
			withTimeout(this.audius.getTrendingTracks(limit), this.providerTimeoutMs, 'audius'),
			withTimeout(
				this.archive.getTrendingTracks(Math.min(limit, 10)),
				this.providerTimeoutMs,
				'internet_archive'
			)
		]);

		const combined: Track[] = [];
		const seenIds = new Set<string>();
		const seenTitleArtist = new Set<string>();

		for (const res of results) {
			if (res.status !== 'fulfilled') continue;
			for (const track of res.value) {
				if (seenIds.has(track.id)) continue;
				const key = `${track.title.toLowerCase().trim()}::${track.artist.toLowerCase().trim()}`;
				if (seenTitleArtist.has(key)) continue;
				seenIds.add(track.id);
				seenTitleArtist.add(key);
				combined.push(track);
			}
		}

		return combined;
	}

	async getTrackById(providerId: ProviderId, externalId: string): Promise<Track | null> {
		const provider = this.providers.find((p) => p.providerId === providerId);
		if (!provider) return null;
		return provider.getTrackById(externalId);
	}

	async resolveStreamUrl(track: Pick<Track, 'providerId' | 'externalId'>): Promise<ResolvedStream> {
		if (track.providerId === 'audius') {
			return this.audius.resolveStreamUrl(track.externalId);
		}
		if (track.providerId === 'youtube_official' && this.youtube) {
			return this.youtube.resolveStreamUrl(track.externalId);
		}
		return this.archive.resolveStreamUrl(track.externalId);
	}

	clearCache(): void {
		this.cache.clear();
	}

	get cacheSize(): number {
		return this.cache.size;
	}

	private async executeSearch(params: {
		query: string;
		limit: number;
		page: number;
		providerId?: ProviderId;
		cacheKey: string;
		onPartialResult?: (partial: SearchResult) => void;
	}): Promise<SearchResult> {
		try {
			const targets = params.providerId
				? this.providers.filter((p) => p.providerId === params.providerId)
				: this.providers;

			if (targets.length === 0) {
				return { tracks: [], hasMore: false, providerErrors: {} };
			}

			const providerErrors: Partial<Record<ProviderId, string>> = {};
			const seenCanonical = new Set<string>();
			const combined: Track[] = [];
			let anyHasMore = false;

			const buildSnapshot = (): SearchResult => {
				const ranked = rankOriginalTracks(combined, params.query);
				const deduped = deduplicateTracks(ranked);
				return {
					tracks: deduped,
					hasMore: anyHasMore,
					providerErrors: { ...providerErrors }
				};
			};

			await Promise.all(
				targets.map(async (provider) => {
					try {
						const pageResult = await withTimeout(
							provider.searchTracks(params.query, {
								limit: params.limit,
								page: params.page
							}),
							this.providerTimeoutMs,
							provider.providerId
						);

						if (pageResult.hasMore) anyHasMore = true;

						let added = false;
						for (const track of pageResult.tracks) {
							if (seenCanonical.has(track.id)) continue;
							seenCanonical.add(track.id);
							combined.push(track);
							added = true;
						}

						if (added && params.onPartialResult) {
							params.onPartialResult(buildSnapshot());
						}
					} catch (error) {
						providerErrors[provider.providerId] =
							error instanceof Error ? error.message : String(error);
					}
				})
			);

			const result = buildSnapshot();
			if (Object.keys(providerErrors).length < targets.length) {
				this.storeCache(params.cacheKey, result);
			}

			return result;
		} finally {
			this.inFlight.delete(params.cacheKey);
		}
	}

	private storeCache(key: string, result: SearchResult): void {
		if (this.cache.size >= this.maxCacheEntries) {
			const oldestKey = this.cache.keys().next().value;
			if (oldestKey !== undefined) {
				this.cache.delete(oldestKey);
			}
		}
		this.cache.set(key, {
			result,
			expiresAt: this.now() + this.cacheTtlMs
		});
	}
}

function withTimeout<T>(promise: Promise<T>, timeoutMs: number, providerId: ProviderId): Promise<T> {
	return new Promise<T>((resolve, reject) => {
		const timer = setTimeout(() => {
			reject(new Error(`${providerId} search timed out.`));
		}, timeoutMs);
		promise.then(
			(val) => {
				clearTimeout(timer);
				resolve(val);
			},
			(err) => {
				clearTimeout(timer);
				reject(err);
			}
		);
	});
}

export const audiusClient = new AudiusClient();
export const archiveClient = new InternetArchiveClient();
export const youtubeOfficialClient = new YouTubeOfficialClient();
export const unifiedCatalog = new UnifiedCatalog({
	audius: audiusClient,
	archive: archiveClient,
	youtube: youtubeOfficialClient
});
