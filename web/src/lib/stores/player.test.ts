import { describe, expect, it, vi } from 'vitest';
import type { Track } from '../api/types';
import { WebAudioEngine } from '../audio/engine';
import type { AudioElementLike, MediaErrorLike } from '../audio/types';
import { createCollectionStore } from './collection.svelte';
import { createPlayerStore } from './player.svelte';
import { createPreferencesStore } from './preferences.svelte';
import type { StorageLike } from './storage';

class MemoryStorage implements StorageLike {
	private data = new Map<string, string>();
	getItem(key: string) {
		return this.data.get(key) ?? null;
	}
	setItem(key: string, value: string) {
		this.data.set(key, value);
	}
	removeItem(key: string) {
		this.data.delete(key);
	}
}

class MockAudioElement implements AudioElementLike {
	src = '';
	currentTime = 0;
	duration = 200;
	volume = 1;
	muted = false;
	paused = true;
	readyState = 4;
	preload = 'none';
	error: MediaErrorLike | null = null;
	buffered = { length: 0, end: () => 0 };
	private listeners = new Map<string, Set<EventListenerOrEventListenerObject>>();

	async play(): Promise<void> {
		this.paused = false;
		this.emit('playing');
	}
	pause(): void {
		this.paused = true;
		this.emit('pause');
	}
	load(): void {}
	addEventListener(type: string, listener: EventListenerOrEventListenerObject): void {
		let set = this.listeners.get(type);
		if (!set) {
			set = new Set();
			this.listeners.set(type, set);
		}
		set.add(listener);
	}
	removeEventListener(type: string, listener: EventListenerOrEventListenerObject): void {
		this.listeners.get(type)?.delete(listener);
	}
	removeAttribute(name: string): void {
		if (name === 'src') this.src = '';
	}
	emit(type: string): void {
		for (const listener of this.listeners.get(type) ?? []) {
			if (typeof listener === 'function') listener(new Event(type));
			else listener.handleEvent(new Event(type));
		}
	}
}

function makeTrack(id: string): Track {
	return {
		id: `remote:audius:${id}`,
		providerId: 'audius',
		externalId: id,
		title: `Song ${id}`,
		artist: 'Artist',
		album: 'Album',
		durationMs: 200_000,
		audioFormat: 'MP3',
		sampleRate: '44.1 kHz',
		bitDepth: '320 kbps'
	};
}

describe('playerStore', () => {
	it('syncs preferences, records plays in collection, and fetches lyrics', async () => {
		const storage = new MemoryStorage();
		const preferences = createPreferencesStore({ storage, applyToDom: false });
		preferences.setVolume(0.5);
		preferences.setRepeatMode('all');

		const collection = createCollectionStore({ storage });
		const audio = new MockAudioElement();
		const engine = new WebAudioEngine({
			audioElement: audio,
			mediaSession: null,
			resolveStream: (t) => ({
				url: `https://stream.example/${t.externalId}.mp3`,
				expiresAt: Date.now() + 60_000,
				providerId: t.providerId
			})
		});

		const fetchLyrics = vi.fn().mockResolvedValue({
			trackId: 'remote:audius:1',
			lines: [{ timestampMs: 1000, text: 'Hello' }],
			source: 'lrclib'
		});

		const player = createPlayerStore({
			engine,
			preferences,
			collection,
			fetchLyrics
		});

		expect(player.volume).toBe(0.5);
		expect(player.repeatMode).toBe('all');

		await player.playTrack(makeTrack('1'));
		await vi.waitFor(() => {
			expect(player.lyrics?.lines).toHaveLength(1);
		});

		expect(player.isPlaying).toBe(true);
		expect(collection.recentlyPlayed).toHaveLength(1);
		expect(collection.totalPlays).toBe(1);

		player.setVolume(0.8);
		expect(preferences.volume).toBe(0.8);

		player.cycleRepeatMode();
		expect(preferences.repeatMode).toBe('one');

		player.dispose();
	});
});
