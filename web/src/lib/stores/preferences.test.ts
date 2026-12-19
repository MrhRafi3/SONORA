import { describe, expect, it } from 'vitest';
import { createPreferencesStore } from './preferences.svelte';
import { PREFERENCES_STORAGE_KEY, type StorageLike } from './storage';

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

describe('preferencesStore', () => {
	it('persists and rehydrates theme, accent, volume, mute, repeat, and shuffle', () => {
		const storage = new MemoryStorage();
		const store1 = createPreferencesStore({ storage, applyToDom: false });

		store1.setThemeMode('light');
		store1.setAccent('emerald');
		store1.setVolume(0.65);
		store1.setMuted(true);
		store1.setRepeatMode('all');
		store1.setShuffle(true);

		const store2 = createPreferencesStore({ storage, applyToDom: false });
		expect(store2.themeMode).toBe('light');
		expect(store2.accent).toBe('emerald');
		expect(store2.volume).toBe(0.65);
		expect(store2.muted).toBe(true);
		expect(store2.repeatMode).toBe('all');
		expect(store2.shuffle).toBe(true);

		store2.reset();
		expect(store2.themeMode).toBe('dark');
		expect(store2.accent).toBe('rose');
		expect(store2.volume).toBe(1);
	});

	it('recovers gracefully from corrupted or out-of-range persisted values', () => {
		const storage = new MemoryStorage();
		storage.setItem(
			PREFERENCES_STORAGE_KEY,
			JSON.stringify({
				theme_mode: 'neon',
				theme_accent: 'invalid',
				volume: 99,
				muted: 'yes',
				repeat_mode: 'loop',
				shuffle: 123
			})
		);

		const store = createPreferencesStore({ storage, applyToDom: false });
		expect(store.themeMode).toBe('dark');
		expect(store.accent).toBe('rose');
		expect(store.volume).toBe(1);
		expect(store.muted).toBe(false);
		expect(store.repeatMode).toBe('off');
		expect(store.shuffle).toBe(false);
	});
});
