import { ApiError, fetchJson } from './http';
import type { ResolvedStream, Track } from './types';

export interface AudiusSearchPage {
	tracks: Track[];
	page: number;
	hasMore: boolean;
}

export interface AudiusClientOptions {
	baseUrl?: string;
	appName?: string;
	timeoutMs?: number;
	fetchImpl?: typeof fetch;
	now?: () => number;
}

interface AudiusTrackPayload {
	id?: unknown;
	title?: unknown;
	duration?: unknown;
	genre?: unknown;
	permalink?: unknown;
	license?: unknown;
	is_streamable?: unknown;
	is_unlisted?: unknown;
	access?: unknown;
	stream_conditions?: unknown;
	artwork?: unknown;
	user?: unknown;
}

export class AudiusClient {
	readonly providerId = 'audius' as const;
	readonly displayName = 'Audius';

	private readonly baseUrl: string;
	private readonly appName: string;
	private readonly timeoutMs: number;
	private readonly fetchImpl: typeof fetch;
	private readonly now: () => number;

	constructor(options: AudiusClientOptions = {}) {
		this.baseUrl = options.baseUrl ?? 'https://api.audius.co/v1';
		this.appName = options.appName ?? 'SONORA';
		this.timeoutMs = options.timeoutMs ?? 10_000;
		this.fetchImpl = options.fetchImpl ?? fetch;
		this.now = options.now ?? Date.now;
	}

	async searchTracks(
		query: string,
		options: { limit?: number; page?: number } = {}
	): Promise<AudiusSearchPage> {
		const trimmed = query.trim();
		const limit = options.limit ?? 20;
		const safePage = Math.max(1, options.page ?? 1);

		if (!trimmed) {
			return { tracks: [], page: safePage, hasMore: false };
		}

		const offset = (safePage - 1) * limit;
		const url = new URL(`${this.baseUrl}/tracks/search`);
		url.searchParams.set('query', trimmed);
		url.searchParams.set('limit', String(limit));
		url.searchParams.set('offset', String(offset));
		url.searchParams.set('app_name', this.appName);

		const rawList = await this.getDataList(url.toString());
		return {
			tracks: this.parseTracks(rawList),
			page: safePage,
			hasMore: rawList.length >= limit
		};
	}

	async getTrendingTracks(limit = 20): Promise<Track[]> {
		const url = new URL(`${this.baseUrl}/tracks/trending`);
		url.searchParams.set('limit', String(limit));
		url.searchParams.set('app_name', this.appName);

		const rawList = await this.getDataList(url.toString());
		return this.parseTracks(rawList);
	}

	async getTrackById(externalId: string): Promise<Track | null> {
		const trackId = externalId.trim();
		if (!trackId) return null;

		const url = new URL(`${this.baseUrl}/tracks/${encodeURIComponent(trackId)}`);
		url.searchParams.set('app_name', this.appName);

		try {
			const decoded = await fetchJson<{ data?: unknown }>(url.toString(), {
				providerId: this.providerId,
				providerLabel: this.displayName,
				timeoutMs: this.timeoutMs,
				fetchImpl: this.fetchImpl
			});
			if (!decoded || typeof decoded !== 'object' || !decoded.data || typeof decoded.data !== 'object') {
				return null;
			}
			const parsed = this.parseTrack(decoded.data as AudiusTrackPayload);
			return parsed;
		} catch (error) {
			if (error instanceof ApiError && error.statusCode === 404) {
				return null;
			}
			throw error;
		}
	}

	resolveStreamUrl(externalId: string): ResolvedStream {
		const trackId = externalId.trim();
		if (!trackId) {
			throw new ApiError(this.providerId, 'Audius track ID is empty.');
		}

		const url = new URL(`${this.baseUrl}/tracks/${encodeURIComponent(trackId)}/stream`);
		url.searchParams.set('app_name', this.appName);

		return {
			url: url.toString(),
			expiresAt: this.now() + 4 * 60_000,
			providerId: this.providerId
		};
	}

	private async getDataList(url: string): Promise<unknown[]> {
		const decoded = await fetchJson<{ data?: unknown }>(url, {
			providerId: this.providerId,
			providerLabel: this.displayName,
			timeoutMs: this.timeoutMs,
			fetchImpl: this.fetchImpl
		});

		if (!decoded || typeof decoded !== 'object' || Array.isArray(decoded)) {
			throw new ApiError(this.providerId, 'Unexpected response format from Audius.');
		}

		return Array.isArray(decoded.data) ? decoded.data : [];
	}

	private parseTracks(rawList: unknown[]): Track[] {
		const results: Track[] = [];
		for (const item of rawList) {
			if (!item || typeof item !== 'object') continue;
			const parsed = this.parseTrack(item as AudiusTrackPayload);
			if (parsed) results.push(parsed);
		}
		return results;
	}

	private parseTrack(item: AudiusTrackPayload): Track | null {
		// Respect creator API-streaming opt-outs, unlisted flags, and gated conditions
		if (item.is_streamable === false) return null;
		if (item.is_unlisted === true) return null;

		const access =
			item.access && typeof item.access === 'object'
				? (item.access as Record<string, unknown>)
				: null;
		if (access && access.stream === false) return null;
		if (item.stream_conditions != null && (!access || access.stream !== true)) {
			return null;
		}

		const id = item.id != null ? String(item.id).trim() : '';
		const title = item.title != null ? String(item.title).trim() : '';
		if (!id || !title) return null;

		const user =
			item.user && typeof item.user === 'object'
				? (item.user as Record<string, unknown>)
				: null;
		const artist = user?.name != null ? String(user.name).trim() : '';
		const durationSec = typeof item.duration === 'number' && Number.isFinite(item.duration)
			? Math.max(0, Math.trunc(item.duration))
			: 0;
		const genre = item.genre != null ? String(item.genre).trim() : '';
		const permalink = item.permalink != null ? String(item.permalink).trim() : '';
		const licenseRaw = item.license != null ? String(item.license).trim() : '';

		let attributionUrl: string | undefined;
		if (permalink) {
			attributionUrl = permalink.startsWith('https://')
				? permalink
				: `https://audius.co${permalink}`;
		}

		return {
			id: `remote:audius:${id}`,
			providerId: this.providerId,
			externalId: id,
			title,
			artist: artist || 'Audius Artist',
			album: genre || 'Audius',
			durationMs: durationSec * 1000,
			artworkUrl: extractHttpsArtwork(item.artwork),
			audioFormat: 'MP3',
			sampleRate: '44.1 kHz',
			bitDepth: '320 kbps',
			licenseInfo: licenseRaw || 'Audius OML',
			attributionUrl
		};
	}
}

function extractHttpsArtwork(rawArtwork: unknown): string | undefined {
	if (!rawArtwork || typeof rawArtwork !== 'object') return undefined;
	const artwork = rawArtwork as Record<string, unknown>;
	for (const key of ['480x480', '150x150', '1000x1000']) {
		const candidate = artwork[key] != null ? String(artwork[key]).trim() : '';
		if (!candidate) continue;
		try {
			const uri = new URL(candidate);
			if (uri.protocol === 'https:' && uri.host) {
				return candidate;
			}
		} catch {
			// Skip invalid artwork URLs
		}
	}
	return undefined;
}
