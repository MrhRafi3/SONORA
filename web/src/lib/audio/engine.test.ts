import { describe, expect, it, vi } from 'vitest';
import type { Track } from '../api/types';
import { WebAudioEngine } from './engine';
import type {
	AudioElementLike,
	MediaErrorLike,
	MediaSessionLike,
	MediaSessionMetadataInitLike
} from './types';

function makeTrack(id: string, title = `Track ${id}`): Track {
	return {
		id: `remote:audius:${id}`,
		providerId: 'audius',
		externalId: id,
		title,
		artist: 'Test Artist',
		album: 'Test Album',
		durationMs: 180_000,
		artworkUrl: `https://cdn.example/${id}.jpg`,
		audioFormat: 'MP3',
		sampleRate: '44.1 kHz',
		bitDepth: '320 kbps'
	};
}

class MockAudioElement implements AudioElementLike {
	src = '';
	currentTime = 0;
	duration = 180;
	volume = 1;
	muted = false;
	paused = true;
	readyState = 4;
	preload = 'none';
	error: MediaErrorLike | null = null;
	buffered = {
		length: 1,
		end: () => 45
	};

	playError: unknown = null;
	readonly listeners = new Map<string, Set<EventListenerOrEventListenerObject>>();
	playCalls = 0;
	pauseCalls = 0;
	loadCalls = 0;

	async play(): Promise<void> {
		this.playCalls += 1;
		if (this.playError) {
			throw this.playError;
		}
		this.paused = false;
		this.emit('playing');
	}

	pause(): void {
		this.pauseCalls += 1;
		this.paused = true;
		this.emit('pause');
	}

	load(): void {
		this.loadCalls += 1;
	}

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

	removeAttribute(qualifiedName: string): void {
		if (qualifiedName === 'src') {
			this.src = '';
		}
	}

	emit(type: string): void {
		const set = this.listeners.get(type);
		if (!set) return;
		const event = new Event(type);
		for (const listener of set) {
			if (typeof listener === 'function') {
				listener(event);
			} else {
				listener.handleEvent(event);
			}
		}
	}

	get totalListenerCount(): number {
		let count = 0;
		for (const set of this.listeners.values()) {
			count += set.size;
		}
		return count;
	}
}

class MockMediaSession implements MediaSessionLike {
	metadata: MediaMetadata | MediaSessionMetadataInitLike | null = null;
	playbackState: MediaSessionPlaybackState = 'none';
	readonly handlers = new Map<MediaSessionAction, MediaSessionActionHandler | null>();
	lastPositionState: MediaPositionState | undefined;

	setActionHandler(
		action: MediaSessionAction,
		handler: MediaSessionActionHandler | null
	): void {
		this.handlers.set(action, handler);
	}

	setPositionState(state?: MediaPositionState): void {
		this.lastPositionState = state;
	}

	trigger(action: MediaSessionAction, details: MediaSessionActionDetails = { action }): void {
		this.handlers.get(action)?.(details);
	}
}

describe('WebAudioEngine', () => {
	it('plays, pauses, seeks, and adjusts volume/mute cleanly', async () => {
		const audio = new MockAudioElement();
		const mediaSession = new MockMediaSession();
		const track = makeTrack('1');

		const engine = new WebAudioEngine({
			audioElement: audio,
			mediaSession,
			resolveStream: async (t) => ({
				url: `https://stream.example/${t.externalId}.mp3`,
				expiresAt: Date.now() + 60_000,
				providerId: t.providerId
			})
		});

		await engine.playTrack(track);
		expect(audio.src).toBe('https://stream.example/1.mp3');
		expect(engine.getState().status).toBe('playing');
		expect(engine.getState().currentTrack?.id).toBe(track.id);

		engine.seek(65);
		expect(audio.currentTime).toBe(65);
		expect(engine.getState().currentTimeSec).toBe(65);

		engine.seek(999);
		expect(engine.getState().currentTimeSec).toBe(180);

		engine.setVolume(0.4);
		expect(audio.volume).toBe(0.4);
		expect(engine.getState().volume).toBe(0.4);

		engine.toggleMute();
		expect(audio.muted).toBe(true);
		expect(engine.getState().muted).toBe(true);

		engine.pause();
		expect(engine.getState().status).toBe('paused');
		expect(mediaSession.playbackState).toBe('paused');
	});

	it('handles queue navigation, >3s previous restart, and repeat modes', async () => {
		const audio = new MockAudioElement();
		const tracks = [makeTrack('1'), makeTrack('2'), makeTrack('3')];
		const engine = new WebAudioEngine({
			audioElement: audio,
			mediaSession: null,
			resolveStream: (t) => ({
				url: `https://stream.example/${t.externalId}.mp3`,
				expiresAt: Date.now() + 60_000,
				providerId: t.providerId
			})
		});

		await engine.setQueue(tracks, 0);
		expect(engine.getState().queueIndex).toBe(0);

		await engine.next();
		expect(engine.getState().queueIndex).toBe(1);

		// > 3 seconds restarts current track instead of going back
		engine.seek(12);
		await engine.previous();
		expect(engine.getState().queueIndex).toBe(1);
		expect(engine.getState().currentTimeSec).toBe(0);

		// <= 3 seconds goes to previous track
		await engine.previous();
		expect(engine.getState().queueIndex).toBe(0);

		// Repeat all wraps around on ended
		engine.setRepeatMode('all');
		await engine.jumpTo(2);
		audio.emit('ended');
		await vi.waitFor(() => {
			expect(engine.getState().queueIndex).toBe(0);
		});

		// Repeat one replays same track
		engine.setRepeatMode('one');
		const beforePlays = audio.playCalls;
		audio.emit('ended');
		await vi.waitFor(() => {
			expect(audio.playCalls).toBeGreaterThan(beforePlays);
		});
		expect(engine.getState().queueIndex).toBe(0);
	});

	it('detects browser autoplay NotAllowedError and recovers on user gesture', async () => {
		const audio = new MockAudioElement();
		audio.playError = new DOMException('Autoplay blocked', 'NotAllowedError');

		const engine = new WebAudioEngine({
			audioElement: audio,
			mediaSession: null,
			resolveStream: (t) => ({
				url: `https://stream.example/${t.externalId}.mp3`,
				expiresAt: Date.now() + 60_000,
				providerId: t.providerId
			})
		});

		await engine.playTrack(makeTrack('1'));
		expect(engine.getState().status).toBe('paused');
		expect(engine.getState().autoplayBlocked).toBe(true);
		expect(engine.getState().error?.code).toBe('autoplay_blocked');

		audio.playError = null;
		await engine.resumeAfterUserGesture();
		expect(engine.getState().status).toBe('playing');
		expect(engine.getState().autoplayBlocked).toBe(false);
		expect(engine.getState().error).toBeNull();
	});

	it('ignores stale async stream resolution when switching tracks rapidly', async () => {
		const audio = new MockAudioElement();
		let resolveFirst!: (val: { url: string; expiresAt: number; providerId: 'audius' }) => void;

		const engine = new WebAudioEngine({
			audioElement: audio,
			mediaSession: null,
			resolveStream: (t) => {
				if (t.externalId === 'slow') {
					return new Promise((res) => {
						resolveFirst = res;
					});
				}
				return {
					url: 'https://stream.example/fast.mp3',
					expiresAt: Date.now() + 60_000,
					providerId: 'audius'
				};
			}
		});

		const first = engine.playTrack(makeTrack('slow'));
		await engine.playTrack(makeTrack('fast'));
		resolveFirst({
			url: 'https://stream.example/slow.mp3',
			expiresAt: Date.now() + 60_000,
			providerId: 'audius'
		});
		await first;

		expect(engine.getState().currentTrack?.externalId).toBe('fast');
		expect(audio.src).toBe('https://stream.example/fast.mp3');
	});

	it('integrates with Media Session and cleans up all listeners on dispose', async () => {
		const audio = new MockAudioElement();
		const mediaSession = new MockMediaSession();
		const tracks = [makeTrack('1'), makeTrack('2')];

		const engine = new WebAudioEngine({
			audioElement: audio,
			mediaSession,
			resolveStream: (t) => ({
				url: `https://stream.example/${t.externalId}.mp3`,
				expiresAt: Date.now() + 60_000,
				providerId: t.providerId
			})
		});

		await engine.setQueue(tracks, 0);
		expect(mediaSession.metadata).toMatchObject({
			title: 'Track 1',
			artist: 'Test Artist',
			album: 'Test Album'
		});
		expect(mediaSession.playbackState).toBe('playing');

		mediaSession.trigger('nexttrack');
		await vi.waitFor(() => {
			expect(engine.getState().queueIndex).toBe(1);
		});

		mediaSession.trigger('seekto', { action: 'seekto', seekTime: 42 });
		expect(engine.getState().currentTimeSec).toBe(42);
		expect(mediaSession.lastPositionState?.position).toBe(42);

		expect(audio.totalListenerCount).toBeGreaterThan(0);
		engine.dispose();
		expect(audio.totalListenerCount).toBe(0);
		expect(audio.src).toBe('');
		expect(mediaSession.metadata).toBeNull();
		expect(mediaSession.playbackState).toBe('none');
		expect(mediaSession.handlers.get('play')).toBeNull();
	});

	it('maps stream resolution and media element errors', async () => {
		const audio = new MockAudioElement();
		const engine = new WebAudioEngine({
			audioElement: audio,
			mediaSession: null,
			resolveStream: async (t) => {
				if (t.externalId === 'fail-resolve') {
					throw new Error('Metadata failed');
				}
				return {
					url: 'https://stream.example/ok.mp3',
					expiresAt: Date.now() + 60_000,
					providerId: 'audius'
				};
			}
		});

		await engine.playTrack(makeTrack('fail-resolve'));
		expect(engine.getState().status).toBe('error');
		expect(engine.getState().error).toMatchObject({
			code: 'stream_resolve_failed',
			message: 'Metadata failed'
		});

		await engine.playTrack(makeTrack('ok'));
		audio.error = { code: 2 };
		audio.emit('error');
		// First error triggers one-time re-resolution; second error surfaces network_error
		await vi.waitFor(() => {
			expect(audio.loadCalls).toBeGreaterThanOrEqual(2);
		});
		audio.error = { code: 2 };
		audio.emit('error');
		expect(engine.getState().status).toBe('error');
		expect(engine.getState().error?.code).toBe('network_error');
	});

	it('reorders queue while keeping active track index accurate', async () => {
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

		await engine.setQueue([makeTrack('1'), makeTrack('2'), makeTrack('3')], 1);
		expect(engine.getState().currentTrack?.externalId).toBe('2');

		engine.reorderQueue(1, 0);
		expect(engine.getState().queue.map((t) => t.externalId)).toEqual(['2', '1', '3']);
		expect(engine.getState().queueIndex).toBe(0);
	});

	it('falls back to fallbackCandidates when primary stream resolution fails', async () => {
		const audio = new MockAudioElement();
		const primary: Track = {
			...makeTrack('primary'),
			fallbackCandidates: [
				{
					...makeTrack('fallback'),
					id: 'remote:internet_archive:fallback',
					providerId: 'internet_archive',
					externalId: 'fallback'
				}
			]
		};

		const engine = new WebAudioEngine({
			audioElement: audio,
			mediaSession: null,
			resolveStream: async (t) => {
				if (t.externalId === 'primary') throw new Error('Primary down');
				return {
					url: 'https://archive.org/download/fallback/song.mp3',
					expiresAt: Date.now() + 60_000,
					providerId: 'internet_archive'
				};
			}
		});

		await engine.playTrack(primary);
		expect(engine.getState().status).toBe('playing');
		expect(audio.src).toBe('https://archive.org/download/fallback/song.mp3');
	});

	it('restores a saved playback session paused without autoplaying', () => {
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

		engine.restoreSession([makeTrack('1'), makeTrack('2')], 1, 42);
		expect(engine.getState().status).toBe('paused');
		expect(engine.getState().queueIndex).toBe(1);
		expect(engine.getState().currentTimeSec).toBe(42);
		expect(audio.playCalls).toBe(0);
	});
});
