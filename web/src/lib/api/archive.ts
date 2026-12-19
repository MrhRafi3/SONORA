import { ApiError, fetchJson } from './http';
import type { ResolvedStream, Track } from './types';

export interface ArchiveSearchPage {
	tracks: Track[];
	page: number;
	hasMore: boolean;
}

export interface InternetArchiveClientOptions {
	baseUrl?: string;
	timeoutMs?: number;
	fetchImpl?: typeof fetch;
	now?: () => number;
}

const ALLOWED_COLLECTIONS = new Set([
	'etree',
	'opensource_audio',
	'netlabels',
	'audio_music'
]);

const LUCENE_SPECIAL_CHARS = /[+\-&|!(){}[\]^"~*?:\\/]/g;

export function sanitizeLucene(input: string): string {
	return input.replace(LUCENE_SPECIAL_CHARS, ' ').trim();
}

export function isPermittedDoc(doc: Record<string, unknown>): boolean {
	const licenseRaw = firstString(doc.licenseurl) ?? '';
	if (licenseRaw) {
		try {
			const parsed = new URL(licenseRaw);
			const host = parsed.hostname.toLowerCase();
			const path = parsed.pathname.toLowerCase();
			if (
				(parsed.protocol === 'https:' || parsed.protocol === 'http:') &&
				(host === 'creativecommons.org' ||
					host.endsWith('.creativecommons.org') ||
					path.includes('publicdomain'))
			) {
				return true;
			}
		} catch {
			// Invalid license URL; fall through to collection check
		}
	}

	const rawCol = doc.collection;
	const collections: string[] = [];
	if (typeof rawCol === 'string') {
		collections.push(rawCol.toLowerCase());
	} else if (Array.isArray(rawCol)) {
		for (const c of rawCol) {
			collections.push(String(c).toLowerCase());
		}
	}
	return collections.some((c) => ALLOWED_COLLECTIONS.has(c));
}

export function selectBestAudioFile(
	files: unknown[]
): { name: string; contentType: string } | null {
	let mp3: string | undefined;
	let m4a: string | undefined;
	let ogg: string | undefined;
	let flac: string | undefined;

	for (const raw of files) {
		if (!raw || typeof raw !== 'object') continue;
		const file = raw as Record<string, unknown>;
		const isPrivate = file.private;
		if (isPrivate === true || String(isPrivate ?? '').toLowerCase() === 'true') {
			continue;
		}
		if (file.size != null) {
			const parsedSize = Number.parseInt(String(file.size), 10);
			if (Number.isFinite(parsedSize) && parsedSize <= 0) {
				continue;
			}
		}
		const name = file.name != null ? String(file.name) : '';
		if (!name) continue;
		const lower = name.toLowerCase();
		if (lower.endsWith('.mp3')) {
			mp3 ??= name;
		} else if (lower.endsWith('.m4a') || lower.endsWith('.aac')) {
			m4a ??= name;
		} else if (lower.endsWith('.ogg')) {
			ogg ??= name;
		} else if (lower.endsWith('.flac')) {
			flac ??= name;
		}
	}

	if (mp3) return { name: mp3, contentType: 'audio/mpeg' };
	if (m4a) return { name: m4a, contentType: 'audio/mp4' };
	if (ogg) return { name: ogg, contentType: 'audio/ogg' };
	if (flac) return { name: flac, contentType: 'audio/flac' };
	return null;
}

export class InternetArchiveClient {
	readonly providerId = 'internet_archive' as const;
	readonly displayName = 'Archive.org';

	private readonly baseUrl: string;
	private readonly timeoutMs: number;
	private readonly fetchImpl: typeof fetch;
	private readonly now: () => number;

	constructor(options: InternetArchiveClientOptions = {}) {
		this.baseUrl = options.baseUrl ?? 'https://archive.org';
		this.timeoutMs = options.timeoutMs ?? 12_000;
		this.fetchImpl = options.fetchImpl ?? fetch;
		this.now = options.now ?? Date.now;
	}

	async searchTracks(
		query: string,
		options: { limit?: number; page?: number } = {}
	): Promise<ArchiveSearchPage> {
		const trimmed = query.trim();
		const limit = options.limit ?? 20;
		const safePage = Math.max(1, options.page ?? 1);

		if (!trimmed) {
			return { tracks: [], page: safePage, hasMore: false };
		}

		const sanitized = sanitizeLucene(trimmed);
		if (!sanitized) {
			return { tracks: [], page: safePage, hasMore: false };
		}

		const luceneQuery =
			`(${sanitized}) AND mediatype:(audio) AND ` +
			`(collection:(etree) OR collection:(opensource_audio) OR ` +
			`licenseurl:(*creativecommons.org* OR *publicdomain*))`;

		const url = new URL(`${this.baseUrl}/advancedsearch.php`);
		url.searchParams.set('q', luceneQuery);
		for (const field of ['identifier', 'title', 'creator', 'collection', 'licenseurl']) {
			url.searchParams.append('fl[]', field);
		}
		url.searchParams.set('rows', String(limit));
		url.searchParams.set('page', String(safePage));
		url.searchParams.set('output', 'json');

		const docs = await this.fetchSearchDocs(url.toString());
		const tracks: Track[] = [];

		for (const rawDoc of docs) {
			if (!rawDoc || typeof rawDoc !== 'object') continue;
			const doc = rawDoc as Record<string, unknown>;
			if (!isPermittedDoc(doc)) continue;

			const id = doc.identifier != null ? String(doc.identifier).trim() : '';
			const title = firstString(doc.title) ?? id;
			if (!id || !title) continue;

			const creator = firstString(doc.creator) ?? 'Internet Archive';
			const licenseUrl = firstString(doc.licenseurl);

			tracks.push({
				id: `remote:internet_archive:${id}`,
				providerId: this.providerId,
				externalId: id,
				title,
				artist: creator,
				album: 'Internet Archive',
				durationMs: 0,
				artworkUrl: `${this.baseUrl}/services/img/${encodeURIComponent(id)}`,
				audioFormat: 'ARCHIVE',
				sampleRate: '44.1 kHz',
				bitDepth: 'Stream',
				licenseInfo: formatLicenseLabel(licenseUrl),
				attributionUrl: `${this.baseUrl}/details/${encodeURIComponent(id)}`
			});
		}

		return {
			tracks,
			page: safePage,
			hasMore: docs.length >= limit
		};
	}

	async getTrendingTracks(limit = 20): Promise<Track[]> {
		const page = await this.searchTracks('collection:etree', { limit, page: 1 });
		return page.tracks;
	}

	async getTrackById(externalId: string): Promise<Track | null> {
		const id = externalId.trim();
		if (!id) return null;

		const url = `${this.baseUrl}/metadata/${encodeURIComponent(id)}`;
		try {
			const decoded = await fetchJson<Record<string, unknown>>(url, {
				providerId: this.providerId,
				providerLabel: 'Internet Archive',
				timeoutMs: this.timeoutMs,
				fetchImpl: this.fetchImpl
			});
			if (!decoded || typeof decoded !== 'object' || Array.isArray(decoded)) {
				return null;
			}
			const metadata = decoded.metadata;
			if (!metadata || typeof metadata !== 'object' || Array.isArray(metadata)) {
				return null;
			}
			const metaDoc = metadata as Record<string, unknown>;
			if (!isPermittedDoc(metaDoc)) {
				return null;
			}

			const title = firstString(metaDoc.title) ?? id;
			const creator = firstString(metaDoc.creator) ?? 'Internet Archive';
			const licenseUrl = firstString(metaDoc.licenseurl);

			return {
				id: `remote:internet_archive:${id}`,
				providerId: this.providerId,
				externalId: id,
				title,
				artist: creator,
				album: 'Internet Archive',
				durationMs: 0,
				artworkUrl: `${this.baseUrl}/services/img/${encodeURIComponent(id)}`,
				audioFormat: 'ARCHIVE',
				sampleRate: '44.1 kHz',
				bitDepth: 'Stream',
				licenseInfo: formatLicenseLabel(licenseUrl),
				attributionUrl: `${this.baseUrl}/details/${encodeURIComponent(id)}`
			};
		} catch (error) {
			if (error instanceof ApiError && error.statusCode === 404) {
				return null;
			}
			throw error;
		}
	}

	async resolveStreamUrl(externalId: string): Promise<ResolvedStream> {
		const id = externalId.trim();
		if (!id) {
			throw new ApiError(this.providerId, 'Internet Archive identifier is empty.');
		}

		const url = `${this.baseUrl}/metadata/${encodeURIComponent(id)}`;
		const decoded = await fetchJson<Record<string, unknown>>(url, {
			providerId: this.providerId,
			providerLabel: 'Internet Archive',
			timeoutMs: this.timeoutMs,
			fetchImpl: this.fetchImpl
		});

		if (!decoded || typeof decoded !== 'object' || Array.isArray(decoded)) {
			throw new ApiError(this.providerId, 'Invalid Internet Archive metadata payload.');
		}

		const metadata = decoded.metadata;
		if (
			metadata &&
			typeof metadata === 'object' &&
			!Array.isArray(metadata) &&
			!isPermittedDoc(metadata as Record<string, unknown>)
		) {
			throw new ApiError(
				this.providerId,
				'Item does not meet open-license or Public Domain filter.'
			);
		}

		const files = decoded.files;
		if (!Array.isArray(files)) {
			throw new ApiError(this.providerId, 'No audio files found for this Internet Archive item.');
		}

		const bestFile = selectBestAudioFile(files);
		if (!bestFile) {
			throw new ApiError(
				this.providerId,
				'No playable MP3, M4A, OGG, or FLAC stream available.'
			);
		}

		const encodedFile = bestFile.name
			.split('/')
			.map((segment) => encodeURIComponent(segment))
			.join('/');

		return {
			url: `${this.baseUrl}/download/${encodeURIComponent(id)}/${encodedFile}`,
			contentType: bestFile.contentType,
			expiresAt: this.now() + 60 * 60_000,
			providerId: this.providerId
		};
	}

	private async fetchSearchDocs(url: string): Promise<unknown[]> {
		const decoded = await fetchJson<Record<string, unknown>>(url, {
			providerId: this.providerId,
			providerLabel: 'Internet Archive',
			timeoutMs: this.timeoutMs,
			fetchImpl: this.fetchImpl
		});

		if (!decoded || typeof decoded !== 'object' || Array.isArray(decoded)) {
			throw new ApiError(this.providerId, 'Unexpected response format from Internet Archive.');
		}

		const resp = decoded.response;
		if (resp && typeof resp === 'object' && Array.isArray((resp as Record<string, unknown>).docs)) {
			return (resp as Record<string, unknown>).docs as unknown[];
		}
		return [];
	}
}

function firstString(value: unknown): string | undefined {
	if (typeof value === 'string') {
		const trimmed = value.trim();
		return trimmed || undefined;
	}
	if (Array.isArray(value) && value.length > 0) {
		const trimmed = String(value[0]).trim();
		return trimmed || undefined;
	}
	return undefined;
}

function formatLicenseLabel(licenseUrl?: string): string {
	if (!licenseUrl) return 'Archive Open Audio';
	const lower = licenseUrl.toLowerCase();
	if (lower.includes('publicdomain')) return 'Public Domain';
	if (lower.includes('creativecommons.org')) return 'Creative Commons';
	return 'Archive Open Audio';
}
