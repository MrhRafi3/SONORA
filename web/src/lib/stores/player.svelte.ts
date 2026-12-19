import { unifiedCatalog } from '../api/catalog';
import { lrclibClient } from '../api/lyrics';
import type { RepeatMode, Track, TrackLyrics } from '../api/types';
import { WebAudioEngine } from '../audio/engine';
import type { AudioEngineState } from '../audio/types';
import { collectionStore, type CollectionStore } from './collection.svelte';
import { preferencesStore, type PreferencesStore } from './preferences.svelte';
import {
	getDefaultStorage,
	PLAYBACK_SESSION_STORAGE_KEY,
	readJson,
	removeStorageKey,
	sanitizeTrack,
	type StorageLike,
	writeJson
} from './storage';

const MAX_PERSISTED_QUEUE = 50;
const SESSION_SAVE_THROTTLE_MS = 5_000;

export type LyricsFetcher = (
	trackId: string,
	params: { title: string; artist: string; album?: string; durationSec?: number }
) => Promise<TrackLyrics | null>;

export interface PlayerStoreOptions {
	engine?: WebAudioEngine;
	preferences?: PreferencesStore;
	collection?: CollectionStore;
	fetchLyrics?: LyricsFetcher;
	storage?: StorageLike | null;
}

export function createPlayerStore(options: PlayerStoreOptions = {}) {
	const preferences = options.preferences ?? preferencesStore;
	const collection = options.collection ?? collectionStore;
	const storage = options.storage === undefined ? getDefaultStorage() : options.storage;
	const fetchLyrics: LyricsFetcher =
		options.fetchLyrics ?? ((trackId, params) => lrclibClient.getBestLyrics(trackId, params));

	let lastRecordedTrackKey: string | null = null;
	let lastSessionSavedAt = 0;

	const engine =
		options.engine ??
		new WebAudioEngine({
			resolveStream: (track) => unifiedCatalog.resolveStreamUrl(track),
			initialVolume: preferences.volume
		});

	engine.setVolume(preferences.volume);
	engine.setMuted(preferences.muted);
	engine.setRepeatMode(preferences.repeatMode);
	engine.setShuffle(preferences.shuffle);

	// Restore previous playback session paused (never autoplay)
	const savedSession = readJson<Record<string, unknown>>(PLAYBACK_SESSION_STORAGE_KEY, storage);
	if (savedSession && Array.isArray(savedSession.queue)) {
		const restoredQueue: Track[] = [];
		for (const item of savedSession.queue) {
			const clean = sanitizeTrack(item);
			if (clean) restoredQueue.push(clean);
			if (restoredQueue.length >= MAX_PERSISTED_QUEUE) break;
		}
		if (restoredQueue.length > 0) {
			const idx =
				typeof savedSession.queueIndex === 'number' && Number.isFinite(savedSession.queueIndex)
					? Math.trunc(savedSession.queueIndex)
					: 0;
			const pos =
				typeof savedSession.positionSec === 'number' && Number.isFinite(savedSession.positionSec)
					? Math.max(0, savedSession.positionSec)
					: 0;
			engine.restoreSession(restoredQueue, idx, pos);
		}
	}

	function persistSession(next: AudioEngineState, force = false): void {
		if (!storage) return;
		if (next.queue.length === 0 || !next.currentTrack) {
			removeStorageKey(PLAYBACK_SESSION_STORAGE_KEY, storage);
			return;
		}
		const now = Date.now();
		if (!force && now - lastSessionSavedAt < SESSION_SAVE_THROTTLE_MS) return;
		lastSessionSavedAt = now;
		writeJson(
			PLAYBACK_SESSION_STORAGE_KEY,
			{
				queue: next.queue.slice(0, MAX_PERSISTED_QUEUE),
				queueIndex: Math.min(next.queueIndex, MAX_PERSISTED_QUEUE - 1),
				positionSec: Math.floor(next.currentTimeSec)
			},
			storage
		);
	}

	let engineState = $state<AudioEngineState>(engine.getState());
	let lyrics = $state<TrackLyrics | null>(null);
	let lyricsLoading = $state<boolean>(false);
	let lyricsSeq = 0;
	let currentLyricsTrackId: string | null = null;

	const unsubscribe = engine.subscribe((next) => {
		const trackChanged = next.currentTrack?.id !== engineState.currentTrack?.id;
		const statusChanged = next.status !== engineState.status;
		engineState = next;

		if (trackChanged || (statusChanged && next.status === 'paused')) {
			persistSession(next, true);
		} else if (next.status === 'playing') {
			persistSession(next, false);
		}

		if (next.status === 'playing' && next.currentTrack) {
			const playKey = `${next.currentTrack.id}::${next.queueIndex}`;
			if (playKey !== lastRecordedTrackKey) {
				lastRecordedTrackKey = playKey;
				collection.recordPlay(next.currentTrack);
			}
		} else if (!next.currentTrack) {
			lastRecordedTrackKey = null;
		}

		if (next.currentTrack?.id !== currentLyricsTrackId) {
			currentLyricsTrackId = next.currentTrack?.id ?? null;
			if (next.currentTrack) {
				void loadLyricsForTrack(next.currentTrack);
			} else {
				lyricsSeq += 1;
				lyrics = null;
				lyricsLoading = false;
			}
		}
	});

	async function loadLyricsForTrack(track: Track): Promise<void> {
		const seq = ++lyricsSeq;
		lyrics = null;
		lyricsLoading = true;
		try {
			const result = await fetchLyrics(track.id, {
				title: track.title,
				artist: track.artist,
				album: track.album,
				durationSec: track.durationMs > 0 ? Math.round(track.durationMs / 1000) : undefined
			});
			if (seq !== lyricsSeq) return;
			lyrics = result;
		} catch {
			if (seq !== lyricsSeq) return;
			lyrics = null;
		} finally {
			if (seq === lyricsSeq) {
				lyricsLoading = false;
			}
		}
	}

	return {
		get state() {
			return engineState;
		},
		get status() {
			return engineState.status;
		},
		get currentTrack() {
			return engineState.currentTrack;
		},
		get queue() {
			return engineState.queue;
		},
		get queueIndex() {
			return engineState.queueIndex;
		},
		get repeatMode() {
			return engineState.repeatMode;
		},
		get shuffle() {
			return engineState.shuffle;
		},
		get currentTimeSec() {
			return engineState.currentTimeSec;
		},
		get durationSec() {
			return engineState.durationSec;
		},
		get bufferedSec() {
			return engineState.bufferedSec;
		},
		get volume() {
			return engineState.volume;
		},
		get muted() {
			return engineState.muted;
		},
		get autoplayBlocked() {
			return engineState.autoplayBlocked;
		},
		get error() {
			return engineState.error;
		},
		get isPlaying() {
			return engineState.status === 'playing';
		},
		get isLoading() {
			return engineState.status === 'loading' || engineState.status === 'buffering';
		},
		get hasTrack() {
			return engineState.currentTrack !== null;
		},
		get progress() {
			return engineState.durationSec > 0
				? Math.min(1, Math.max(0, engineState.currentTimeSec / engineState.durationSec))
				: 0;
		},
		get lyrics() {
			return lyrics;
		},
		get lyricsLoading() {
			return lyricsLoading;
		},
		get lyricsOffsetMs() {
			return preferences.lyricsOffsetMs;
		},
		getExactTimeSec: () => engine.getExactTimeSec(),
		setLyricsOffsetMs: (ms: number) => preferences.setLyricsOffsetMs(ms),

		setQueue: (tracks: readonly Track[], startIndex = 0, autoplay = true) => {
			lastRecordedTrackKey = null;
			return engine.setQueue(tracks, startIndex, { autoplay });
		},
		playTrack: (track: Track, queue?: readonly Track[]) => {
			lastRecordedTrackKey = null;
			return engine.playTrack(track, { queue });
		},
		enqueue: (track: Track) => engine.enqueue(track),
		playNext: (track: Track) => engine.playNext(track),
		removeFromQueue: (index: number) => engine.removeFromQueue(index),
		reorderQueue: (fromIndex: number, toIndex: number) => engine.reorderQueue(fromIndex, toIndex),
		clearQueue: () => {
			engine.clearQueue();
			removeStorageKey(PLAYBACK_SESSION_STORAGE_KEY, storage);
		},
		registerBackend: engine.registerBackend.bind(engine),
		jumpTo: (index: number, autoplay = true) => {
			lastRecordedTrackKey = null;
			return engine.jumpTo(index, autoplay);
		},
		play: () => engine.play(),
		pause: () => engine.pause(),
		togglePlay: () => engine.togglePlay(),
		resumeAfterUserGesture: () => engine.resumeAfterUserGesture(),
		seek: (seconds: number) => engine.seek(seconds),
		next: () => {
			lastRecordedTrackKey = null;
			return engine.next();
		},
		previous: () => engine.previous(),

		setVolume(volume: number) {
			engine.setVolume(volume);
			preferences.setVolume(engine.getState().volume);
			preferences.setMuted(engine.getState().muted);
		},
		setMuted(muted: boolean) {
			engine.setMuted(muted);
			preferences.setMuted(engine.getState().muted);
		},
		toggleMute() {
			engine.toggleMute();
			preferences.setMuted(engine.getState().muted);
		},
		setRepeatMode(mode: RepeatMode) {
			engine.setRepeatMode(mode);
			preferences.setRepeatMode(mode);
		},
		cycleRepeatMode() {
			engine.cycleRepeatMode();
			preferences.setRepeatMode(engine.getState().repeatMode);
		},
		setShuffle(enabled: boolean) {
			engine.setShuffle(enabled);
			preferences.setShuffle(enabled);
		},
		toggleShuffle() {
			engine.toggleShuffle();
			preferences.setShuffle(engine.getState().shuffle);
		},
		refreshLyrics() {
			if (engineState.currentTrack) {
				return loadLyricsForTrack(engineState.currentTrack);
			}
			return Promise.resolve();
		},
		dispose() {
			lyricsSeq += 1;
			unsubscribe();
			engine.dispose();
		}
	};
}

export type PlayerStore = ReturnType<typeof createPlayerStore>;

let singletonPlayerStore: PlayerStore | null = null;

export function getPlayerStore(): PlayerStore {
	if (!singletonPlayerStore) {
		singletonPlayerStore = createPlayerStore();
	}
	return singletonPlayerStore;
}
