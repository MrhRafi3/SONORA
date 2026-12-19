import type { AccentId, RepeatMode, ThemeMode } from '../api/types';
import {
	getDefaultStorage,
	PREFERENCES_STORAGE_KEY,
	readJson,
	type StorageLike,
	writeJson
} from './storage';

const VALID_THEME_MODES = new Set<ThemeMode>(['dark', 'light', 'system']);
const VALID_ACCENTS = new Set<AccentId>([
	'rose',
	'amber',
	'copper',
	'gold',
	'emerald',
	'sapphire'
]);
const VALID_REPEAT_MODES = new Set<RepeatMode>(['off', 'all', 'one']);

export interface PreferencesSnapshot {
	theme_mode: ThemeMode;
	theme_accent: AccentId;
	volume: number;
	muted: boolean;
	repeat_mode: RepeatMode;
	shuffle: boolean;
	lyrics_offset_ms: number;
}

export interface PreferencesStoreOptions {
	storage?: StorageLike | null;
	applyToDom?: boolean;
}

function clampLyricsOffset(value: unknown): number {
	if (typeof value !== 'number' || !Number.isFinite(value)) return 0;
	return Math.min(2000, Math.max(-2000, Math.round(value / 250) * 250));
}

function clampVolume(value: unknown): number {
	if (typeof value !== 'number' || !Number.isFinite(value)) return 1;
	return Math.min(1, Math.max(0, value));
}

function resolveEffectiveTheme(mode: ThemeMode): 'dark' | 'light' {
	if (mode === 'light' || mode === 'dark') return mode;
	if (
		typeof window !== 'undefined' &&
		typeof window.matchMedia === 'function' &&
		window.matchMedia('(prefers-color-scheme: light)').matches
	) {
		return 'light';
	}
	return 'dark';
}

function applyThemeToDom(mode: ThemeMode, accent: AccentId): void {
	if (typeof document === 'undefined') return;
	const root = document.documentElement;
	root.dataset.theme = resolveEffectiveTheme(mode);
	root.dataset.accent = accent;
}

export function createPreferencesStore(options: PreferencesStoreOptions = {}) {
	const storage = options.storage === undefined ? getDefaultStorage() : options.storage;
	const applyToDom = options.applyToDom ?? typeof document !== 'undefined';

	const initial = hydrate(storage);

	let themeMode = $state<ThemeMode>(initial.theme_mode);
	let accent = $state<AccentId>(initial.theme_accent);
	let volume = $state<number>(initial.volume);
	let muted = $state<boolean>(initial.muted);
	let repeatMode = $state<RepeatMode>(initial.repeat_mode);
	let shuffle = $state<boolean>(initial.shuffle);
	let lyricsOffsetMs = $state<number>(initial.lyrics_offset_ms);

	if (applyToDom) {
		applyThemeToDom(initial.theme_mode, initial.theme_accent);
	}

	function persist(): void {
		const snapshot: PreferencesSnapshot = {
			theme_mode: themeMode,
			theme_accent: accent,
			volume,
			muted,
			repeat_mode: repeatMode,
			shuffle,
			lyrics_offset_ms: lyricsOffsetMs
		};
		writeJson(PREFERENCES_STORAGE_KEY, snapshot, storage);
	}

	return {
		get themeMode() {
			return themeMode;
		},
		get accent() {
			return accent;
		},
		get volume() {
			return volume;
		},
		get muted() {
			return muted;
		},
		get repeatMode() {
			return repeatMode;
		},
		get shuffle() {
			return shuffle;
		},
		get lyricsOffsetMs() {
			return lyricsOffsetMs;
		},
		setThemeMode(next: ThemeMode) {
			if (!VALID_THEME_MODES.has(next)) return;
			themeMode = next;
			if (applyToDom) applyThemeToDom(themeMode, accent);
			persist();
		},
		setAccent(next: AccentId) {
			if (!VALID_ACCENTS.has(next)) return;
			accent = next;
			if (applyToDom) applyThemeToDom(themeMode, accent);
			persist();
		},
		setVolume(next: number) {
			volume = clampVolume(next);
			persist();
		},
		setMuted(next: boolean) {
			muted = Boolean(next);
			persist();
		},
		setRepeatMode(next: RepeatMode) {
			if (!VALID_REPEAT_MODES.has(next)) return;
			repeatMode = next;
			persist();
		},
		setShuffle(next: boolean) {
			shuffle = Boolean(next);
			persist();
		},
		setLyricsOffsetMs(next: number) {
			lyricsOffsetMs = clampLyricsOffset(next);
			persist();
		},
		reset() {
			themeMode = 'dark';
			accent = 'rose';
			volume = 1;
			muted = false;
			repeatMode = 'off';
			shuffle = false;
			lyricsOffsetMs = 0;
			if (applyToDom) applyThemeToDom(themeMode, accent);
			persist();
		}
	};
}

function hydrate(storage: StorageLike | null): PreferencesSnapshot {
	const raw = readJson<Record<string, unknown>>(PREFERENCES_STORAGE_KEY, storage);
	if (!raw) {
		return {
			theme_mode: 'dark',
			theme_accent: 'rose',
			volume: 1,
			muted: false,
			repeat_mode: 'off',
			shuffle: false,
			lyrics_offset_ms: 0
		};
	}

	const themeMode = VALID_THEME_MODES.has(raw.theme_mode as ThemeMode)
		? (raw.theme_mode as ThemeMode)
		: 'dark';
	const accent = VALID_ACCENTS.has(raw.theme_accent as AccentId)
		? (raw.theme_accent as AccentId)
		: 'rose';
	const volume = clampVolume(raw.volume);
	const muted = typeof raw.muted === 'boolean' ? raw.muted : false;
	const repeatMode = VALID_REPEAT_MODES.has(raw.repeat_mode as RepeatMode)
		? (raw.repeat_mode as RepeatMode)
		: 'off';
	const shuffle = typeof raw.shuffle === 'boolean' ? raw.shuffle : false;
	const lyricsOffsetMs = clampLyricsOffset(raw.lyrics_offset_ms);

	return {
		theme_mode: themeMode,
		theme_accent: accent,
		volume,
		muted,
		repeat_mode: repeatMode,
		shuffle,
		lyrics_offset_ms: lyricsOffsetMs
	};
}

export type PreferencesStore = ReturnType<typeof createPreferencesStore>;
export const preferencesStore = createPreferencesStore();
