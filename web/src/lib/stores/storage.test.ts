import { describe, expect, it } from 'vitest';
import { readJson, sanitizeTrack, type StorageLike, writeJson } from './storage';

class MemoryStorage implements StorageLike {
	private data = new Map<string, string>();
	throwOnGet = false;
	throwOnSet = false;

	getItem(key: string): string | null {
		if (this.throwOnGet) throw new Error('SecurityError');
		return this.data.get(key) ?? null;
	}

	setItem(key: string, value: string): void {
		if (this.throwOnSet) throw new Error('QuotaExceededError');
		this.data.set(key, value);
	}

	removeItem(key: string): void {
		this.data.delete(key);
	}
}

describe('storage utilities', () => {
	it('handles missing, throwing, and malformed JSON safely', () => {
		const storage = new MemoryStorage();
		expect(readJson('missing', storage)).toBeNull();

		storage.setItem('bad', '{not-valid-json');
		expect(readJson('bad', storage)).toBeNull();

		storage.setItem('arr', '[1,2,3]');
		expect(readJson('arr', storage)).toBeNull();

		storage.throwOnGet = true;
		expect(readJson('any', storage)).toBeNull();

		storage.throwOnSet = true;
		expect(writeJson('k', { ok: true }, storage)).toBe(false);
		expect(readJson('k', null)).toBeNull();
		expect(writeJson('k', { ok: true }, null)).toBe(false);
	});

	it('sanitizes persisted tracks and strips non-HTTPS artwork', () => {
		expect(sanitizeTrack(null)).toBeNull();
		expect(sanitizeTrack({ providerId: 'youtube_music', externalId: '1', title: 'X' })).toBeNull();
		expect(sanitizeTrack({ providerId: 'audius', externalId: '', title: 'X' })).toBeNull();

		const clean = sanitizeTrack({
			providerId: 'audius',
			externalId: '42',
			title: 'Night Drive',
			artist: 'Nova',
			durationMs: 123456.7,
			artworkUrl: 'http://insecure.example/art.jpg',
			extraStreamUrl: 'https://should-be-stripped.example/stream.mp3'
		});

		expect(clean).toEqual({
			id: 'remote:audius:42',
			providerId: 'audius',
			externalId: '42',
			title: 'Night Drive',
			artist: 'Nova',
			album: 'Single',
			durationMs: 123456,
			artworkUrl: undefined,
			audioFormat: 'STREAM',
			sampleRate: '44.1 kHz',
			bitDepth: 'Stream',
			licenseInfo: undefined,
			attributionUrl: undefined,
			isLiveStream: undefined
		});
	});
});
