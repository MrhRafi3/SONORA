import type { ProviderId, Track } from '../api/types';

export const PREFERENCES_STORAGE_KEY = 'sonora_sonora_preferences.json';
export const COLLECTION_STORAGE_KEY = 'sonora_sonora_online_collection.json';
export const PLAYBACK_SESSION_STORAGE_KEY = 'sonora_playback_session.json';
export const HOME_FEED_CACHE_STORAGE_KEY = 'sonora_home_feed_cache.json';

export interface StorageLike {
	getItem(key: string): string | null;
	setItem(key: string, value: string): void;
	removeItem(key: string): void;
}

export function getDefaultStorage(): StorageLike | null {
	try {
		if (typeof globalThis !== 'undefined' && 'localStorage' in globalThis && globalThis.localStorage) {
			return globalThis.localStorage;
		}
	} catch {
		// SecurityError in restricted browser contexts (e.g. sandboxed iframes)
	}
	return null;
}

export function readJson<T = Record<string, unknown>>(
	key: string,
	storage: StorageLike | null = getDefaultStorage()
): T | null {
	if (!storage) return null;
	try {
		const raw = storage.getItem(key);
		if (!raw || !raw.trim()) return null;
		const parsed: unknown = JSON.parse(raw);
		if (!parsed || typeof parsed !== 'object' || Array.isArray(parsed)) {
			return null;
		}
		return parsed as T;
	} catch {
		return null;
	}
}

export function writeJson(
	key: string,
	value: unknown,
	storage: StorageLike | null = getDefaultStorage()
): boolean {
	if (!storage) return false;
	try {
		storage.setItem(key, JSON.stringify(value));
		return true;
	} catch {
		return false;
	}
}

export function removeStorageKey(
	key: string,
	storage: StorageLike | null = getDefaultStorage()
): boolean {
	if (!storage) return false;
	try {
		storage.removeItem(key);
		return true;
	} catch {
		return false;
	}
}

function isValidProviderId(value: unknown): value is ProviderId {
	return value === 'audius' || value === 'internet_archive' || value === 'youtube_official';
}

export function sanitizeTrack(raw: unknown): Track | null {
	if (!raw || typeof raw !== 'object' || Array.isArray(raw)) return null;
	const obj = raw as Record<string, unknown>;

	if (!isValidProviderId(obj.providerId)) return null;
	const externalId = typeof obj.externalId === 'string' ? obj.externalId.trim() : '';
	const title = typeof obj.title === 'string' ? obj.title.trim() : '';
	if (!externalId || !title) return null;

	const id =
		typeof obj.id === 'string' && obj.id.trim()
			? obj.id.trim()
			: `remote:${obj.providerId}:${externalId}`;
	const artist =
		typeof obj.artist === 'string' && obj.artist.trim() ? obj.artist.trim() : 'Unknown Artist';
	const album = typeof obj.album === 'string' && obj.album.trim() ? obj.album.trim() : 'Single';

	const rawDuration =
		typeof obj.durationMs === 'number' && Number.isFinite(obj.durationMs)
			? obj.durationMs
			: 0;
	const durationMs = Math.max(0, Math.trunc(rawDuration));

	const artworkUrl =
		typeof obj.artworkUrl === 'string' && obj.artworkUrl.trim().startsWith('https://')
			? obj.artworkUrl.trim()
			: undefined;

	return {
		id,
		providerId: obj.providerId,
		externalId,
		title,
		artist,
		album,
		durationMs,
		artworkUrl,
		audioFormat: typeof obj.audioFormat === 'string' && obj.audioFormat ? obj.audioFormat : 'STREAM',
		sampleRate: typeof obj.sampleRate === 'string' && obj.sampleRate ? obj.sampleRate : '44.1 kHz',
		bitDepth: typeof obj.bitDepth === 'string' && obj.bitDepth ? obj.bitDepth : 'Stream',
		licenseInfo: typeof obj.licenseInfo === 'string' && obj.licenseInfo ? obj.licenseInfo : undefined,
		attributionUrl:
			typeof obj.attributionUrl === 'string' && obj.attributionUrl ? obj.attributionUrl : undefined,
		isLiveStream: obj.isLiveStream === true ? true : undefined
	};
}
