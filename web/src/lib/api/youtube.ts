import type { ResolvedStream, Track } from './types';

export interface YouTubeOfficialClientOptions {
	endpoint?: string;
	timeoutMs?: number;
	fetchImpl?: typeof fetch;
}

interface YouTubeApiResponse {
	configured?: boolean;
	error?: string;
	code?: string;
	tracks?: Track[];
	hasMore?: boolean;
}

export class YouTubeOfficialClient {
	readonly providerId = 'youtube_official' as const;
	readonly displayName = 'YouTube';

	private readonly endpoint: string;
	private readonly timeoutMs: number;
	private readonly fetchImpl: typeof fetch;
	private _configured: boolean | null = null;

	constructor(options: YouTubeOfficialClientOptions = {}) {
		this.endpoint = options.endpoint ?? '/api/youtube/search';
		this.timeoutMs = options.timeoutMs ?? 8_000;
		this.fetchImpl = options.fetchImpl ?? fetch;
	}

	get isConfigured(): boolean | null {
		return this._configured;
	}

	async searchTracks(
		query: string,
		options: { limit?: number; page?: number } = {}
	): Promise<{ tracks: Track[]; page: number; hasMore: boolean }> {
		const trimmed = query.trim();
		const safePage = Math.max(1, options.page ?? 1);
		if (!trimmed || safePage > 1) {
			return { tracks: [], page: safePage, hasMore: false };
		}

		const limit = options.limit ?? 12;
		const url = `${this.endpoint}?q=${encodeURIComponent(trimmed)}&limit=${limit}`;
		const payload = await this.fetchEndpoint(url);

		if (payload.configured === false) {
			this._configured = false;
			return { tracks: [], page: safePage, hasMore: false };
		}
		this._configured = true;

		if (payload.error) {
			throw new Error(payload.error);
		}

		return {
			tracks: Array.isArray(payload.tracks) ? payload.tracks : [],
			page: safePage,
			hasMore: Boolean(payload.hasMore)
		};
	}

	async getTrendingTracks(limit = 10): Promise<Track[]> {
		const res = await this.searchTracks('official music video', { limit, page: 1 });
		return res.tracks;
	}

	async getTrackById(externalId: string): Promise<Track | null> {
		const id = externalId.trim();
		if (!id) return null;
		const payload = await this.fetchEndpoint(
			`${this.endpoint}?videoId=${encodeURIComponent(id)}`
		);
		if (payload.configured === false) {
			this._configured = false;
			return null;
		}
		this._configured = true;
		return Array.isArray(payload.tracks) && payload.tracks.length > 0 ? payload.tracks[0] : null;
	}

	resolveStreamUrl(externalId: string): ResolvedStream {
		// Official YouTube playback uses YouTubeIframeBackend, not raw audio stream URLs.
		return {
			url: `https://www.youtube.com/watch?v=${encodeURIComponent(externalId)}`,
			expiresAt: Date.now() + 60 * 60_000,
			providerId: this.providerId
		};
	}

	private async fetchEndpoint(url: string): Promise<YouTubeApiResponse> {
		const controller = new AbortController();
		const timer = setTimeout(() => controller.abort(), this.timeoutMs);
		try {
			const res = await this.fetchImpl(url, {
				method: 'GET',
				headers: { Accept: 'application/json' },
				signal: controller.signal
			});
			const data = (await res.json()) as YouTubeApiResponse;
			if (!res.ok && !data.error) {
				throw new Error(`YouTube search returned HTTP ${res.status}.`);
			}
			return data;
		} finally {
			clearTimeout(timer);
		}
	}
}
