export type ProviderId = 'audius' | 'internet_archive' | 'youtube_official';

export type TrackVersionType =
	| 'original'
	| 'remix'
	| 'cover'
	| 'live'
	| 'instrumental'
	| 'alternate';

export type RepeatMode = 'off' | 'all' | 'one';

export type ThemeMode = 'dark' | 'light' | 'system';

export type AccentId = 'rose' | 'amber' | 'copper' | 'gold' | 'emerald' | 'sapphire';

export interface Track {
	/** Canonical identifier: `remote:{providerId}:{externalId}` */
	id: string;
	providerId: ProviderId;
	externalId: string;
	title: string;
	artist: string;
	album: string;
	/** Duration in milliseconds (0 if unknown before playback) */
	durationMs: number;
	artworkUrl?: string;
	audioFormat: string;
	sampleRate: string;
	bitDepth: string;
	licenseInfo?: string;
	attributionUrl?: string;
	isLiveStream?: boolean;
	versionType?: TrackVersionType;
	fallbackCandidates?: Track[];
}

export interface SearchResult {
	tracks: Track[];
	hasMore: boolean;
	providerErrors: Partial<Record<ProviderId, string>>;
}

export interface LyricLine {
	timestampMs: number;
	text: string;
}

export interface TrackLyrics {
	trackId: string;
	plainLyrics?: string;
	syncedLyrics?: string;
	lines: LyricLine[];
	source: string;
}

export interface ResolvedStream {
	url: string;
	contentType?: string;
	expiresAt: number;
	providerId: ProviderId;
}

export interface ListeningHistoryEntry {
	track: Track;
	playedAt: string;
}
