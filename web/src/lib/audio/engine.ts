import type { ProviderId, RepeatMode, Track } from '../api/types';
import type { PlaybackBackend } from './backend';
import { MediaSessionController } from './media-session';
import type {
	AudioElementLike,
	AudioEngineError,
	AudioEngineHooks,
	AudioEngineState,
	PlaybackStatus,
	StreamResolver,
	WebAudioEngineOptions
} from './types';

function createDefaultAudioElement(): AudioElementLike {
	if (typeof Audio === 'undefined') {
		throw new Error('HTMLAudioElement is not available in this environment.');
	}
	return new Audio() as unknown as AudioElementLike;
}

function clamp(value: number, min: number, max: number): number {
	return Math.min(max, Math.max(min, value));
}

function isAutoplayBlockedError(error: unknown): boolean {
	if (error instanceof DOMException && error.name === 'NotAllowedError') {
		return true;
	}
	if (error instanceof Error && error.name === 'NotAllowedError') {
		return true;
	}
	return false;
}

function isAbortError(error: unknown): boolean {
	if (error instanceof DOMException && error.name === 'AbortError') {
		return true;
	}
	if (error instanceof Error && error.name === 'AbortError') {
		return true;
	}
	return false;
}

export class WebAudioEngine {
	private readonly audio: AudioElementLike;
	private readonly resolveStream: StreamResolver;
	private readonly mediaSession: MediaSessionController;
	private readonly hooks: AudioEngineHooks;
	private readonly listeners = new Set<(state: AudioEngineState) => void>();
	private readonly boundAudioListeners: Array<[string, EventListener]> = [];
	private readonly backends = new Map<ProviderId, PlaybackBackend>();
	private readonly loadTimeoutMs: number;
	private readonly now: () => number;

	private activeBackend: PlaybackBackend | null = null;
	private currentStreamExpiresAt = 0;
	private retryCountForCurrentLoad = 0;
	private loadWatchdogTimer: ReturnType<typeof setTimeout> | null = null;
	private state: AudioEngineState;
	private shuffleOrder: number[] = [];
	private loadSeq = 0;
	private disposed = false;

	constructor(options: WebAudioEngineOptions) {
		this.resolveStream = options.resolveStream;
		this.audio = options.audioElement ?? createDefaultAudioElement();
		this.mediaSession = new MediaSessionController(options.mediaSession);
		this.hooks = options.hooks ?? {};
		this.loadTimeoutMs = options.loadTimeoutMs ?? 15_000;
		this.now = options.now ?? Date.now;

		const initialVolume = clamp(options.initialVolume ?? 1, 0, 1);
		this.audio.preload = 'metadata';
		this.audio.volume = initialVolume;
		this.audio.muted = false;

		this.state = {
			status: 'idle',
			currentTrack: null,
			queue: [],
			queueIndex: -1,
			repeatMode: 'off',
			shuffle: false,
			currentTimeSec: 0,
			durationSec: 0,
			bufferedSec: 0,
			volume: initialVolume,
			muted: false,
			autoplayBlocked: false,
			error: null
		};

		this.attachAudioListeners();
		this.mediaSession.bindActions({
			play: () => void this.play(),
			pause: () => this.pause(),
			previoustrack: () => void this.previous(),
			nexttrack: () => void this.next(),
			seekto: (seekTimeSec) => this.seek(seekTimeSec),
			seekbackward: (offsetSec) => this.seek(this.state.currentTimeSec - offsetSec),
			seekforward: (offsetSec) => this.seek(this.state.currentTimeSec + offsetSec)
		});
	}

	getState(): AudioEngineState {
		return this.state;
	}

	getExactTimeSec(): number {
		if (this.activeBackend) {
			return this.activeBackend.getExactTimeSec();
		}
		const raw = this.audio.currentTime;
		if (Number.isFinite(raw) && raw >= 0) return raw;
		return this.state.currentTimeSec;
	}

	registerBackend(providerId: ProviderId, backend: PlaybackBackend): void {
		this.backends.set(providerId, backend);
	}

	restoreSession(tracks: readonly Track[], index: number, positionSec = 0): void {
		if (this.disposed || tracks.length === 0) return;
		const safeIndex = clamp(index, 0, tracks.length - 1);
		const track = tracks[safeIndex];
		const safePos = Number.isFinite(positionSec) && positionSec > 0 ? positionSec : 0;
		this.rebuildShuffleOrder(tracks.length, safeIndex);
		this.mediaSession.updateMetadata(track);
		this.mediaSession.updatePlaybackState('paused');
		this.updateState({
			status: 'paused',
			queue: [...tracks],
			queueIndex: safeIndex,
			currentTrack: track,
			currentTimeSec: safePos,
			durationSec: track.durationMs > 0 ? track.durationMs / 1000 : 0,
			bufferedSec: 0,
			autoplayBlocked: false,
			error: null
		});
	}

	reorderQueue(fromIndex: number, toIndex: number): void {
		if (this.disposed) return;
		const len = this.state.queue.length;
		if (fromIndex < 0 || fromIndex >= len || toIndex < 0 || toIndex >= len || fromIndex === toIndex) {
			return;
		}
		const nextQueue = [...this.state.queue];
		const [moved] = nextQueue.splice(fromIndex, 1);
		nextQueue.splice(toIndex, 0, moved);

		let nextIndex = this.state.queueIndex;
		if (this.state.queueIndex === fromIndex) {
			nextIndex = toIndex;
		} else if (fromIndex < this.state.queueIndex && toIndex >= this.state.queueIndex) {
			nextIndex -= 1;
		} else if (fromIndex > this.state.queueIndex && toIndex <= this.state.queueIndex) {
			nextIndex += 1;
		}

		this.rebuildShuffleOrder(nextQueue.length, nextIndex);
		this.updateState({
			queue: nextQueue,
			queueIndex: nextIndex
		});
	}

	subscribe(listener: (state: AudioEngineState) => void): () => void {
		this.listeners.add(listener);
		listener(this.state);
		return () => {
			this.listeners.delete(listener);
		};
	}

	async setQueue(
		tracks: readonly Track[],
		startIndex = 0,
		options: { autoplay?: boolean } = {}
	): Promise<void> {
		if (this.disposed) return;

		if (tracks.length === 0) {
			this.clearQueue();
			return;
		}

		const safeIndex = clamp(startIndex, 0, tracks.length - 1);
		const nextQueue = [...tracks];
		this.rebuildShuffleOrder(nextQueue.length, safeIndex);

		this.updateState({
			queue: nextQueue,
			queueIndex: safeIndex,
			currentTrack: nextQueue[safeIndex],
			error: null,
			autoplayBlocked: false
		});

		await this.loadTrackAt(safeIndex, options.autoplay ?? true);
	}

	async playTrack(
		track: Track,
		options: { queue?: readonly Track[] } = {}
	): Promise<void> {
		if (this.disposed) return;

		if (options.queue && options.queue.length > 0) {
			const idx = options.queue.findIndex((t) => t.id === track.id);
			if (idx >= 0) {
				await this.setQueue(options.queue, idx, { autoplay: true });
				return;
			}
			await this.setQueue([track, ...options.queue], 0, { autoplay: true });
			return;
		}

		const existingIdx = this.state.queue.findIndex((t) => t.id === track.id);
		if (existingIdx >= 0) {
			await this.jumpTo(existingIdx);
			return;
		}

		await this.setQueue([track], 0, { autoplay: true });
	}

	enqueue(track: Track): void {
		if (this.disposed) return;
		const nextQueue = [...this.state.queue, track];
		if (this.state.shuffle) {
			this.shuffleOrder.push(nextQueue.length - 1);
		}
		this.updateState({ queue: nextQueue });
	}

	playNext(track: Track): void {
		if (this.disposed) return;
		if (this.state.queue.length === 0 || this.state.queueIndex < 0) {
			void this.setQueue([track], 0, { autoplay: false });
			return;
		}
		const insertAt = this.state.queueIndex + 1;
		const nextQueue = [...this.state.queue];
		nextQueue.splice(insertAt, 0, track);
		this.rebuildShuffleOrder(nextQueue.length, this.state.queueIndex);
		this.updateState({ queue: nextQueue });
	}

	removeFromQueue(index: number): void {
		if (this.disposed) return;
		if (index < 0 || index >= this.state.queue.length) return;

		const nextQueue = [...this.state.queue];
		nextQueue.splice(index, 1);

		if (nextQueue.length === 0) {
			this.clearQueue();
			return;
		}

		let nextIndex = this.state.queueIndex;
		const removedCurrent = index === this.state.queueIndex;
		if (index < this.state.queueIndex) {
			nextIndex -= 1;
		} else if (removedCurrent && nextIndex >= nextQueue.length) {
			nextIndex = nextQueue.length - 1;
		}

		this.rebuildShuffleOrder(nextQueue.length, nextIndex);
		this.updateState({
			queue: nextQueue,
			queueIndex: nextIndex,
			currentTrack: nextQueue[nextIndex]
		});

		if (removedCurrent) {
			const shouldPlay = this.state.status === 'playing' || this.state.status === 'loading';
			void this.loadTrackAt(nextIndex, shouldPlay);
		}
	}

	clearQueue(): void {
		if (this.disposed) return;
		this.loadSeq += 1;
		this.resetAudioElement();
		this.shuffleOrder = [];
		this.mediaSession.updateMetadata(null);
		this.mediaSession.updatePlaybackState('idle');
		this.updateState({
			status: 'idle',
			currentTrack: null,
			queue: [],
			queueIndex: -1,
			currentTimeSec: 0,
			durationSec: 0,
			bufferedSec: 0,
			autoplayBlocked: false,
			error: null
		});
	}

	async jumpTo(index: number, autoplay = true): Promise<void> {
		if (this.disposed) return;
		if (index < 0 || index >= this.state.queue.length) return;
		await this.loadTrackAt(index, autoplay);
	}

	async play(): Promise<void> {
		if (this.disposed || !this.state.currentTrack) return;

		if (this.activeBackend) {
			await this.activeBackend.play();
			return;
		}

		const isExpired =
			this.currentStreamExpiresAt > 0 && this.now() >= this.currentStreamExpiresAt;

		if (!this.audio.src || isExpired) {
			const resumeAt = this.state.currentTimeSec;
			await this.loadTrackAt(this.state.queueIndex, true, resumeAt);
			return;
		}

		await this.attemptAudioPlay();
	}

	async resumeAfterUserGesture(): Promise<void> {
		await this.play();
	}

	pause(): void {
		if (this.disposed) return;
		this.clearLoadWatchdog();
		if (this.activeBackend) {
			this.activeBackend.pause();
		} else {
			this.audio.pause();
		}
		if (this.state.currentTrack && this.state.status !== 'error') {
			this.updateStatus('paused');
		}
	}

	async togglePlay(): Promise<void> {
		if (this.state.status === 'playing' || this.state.status === 'loading') {
			this.pause();
		} else {
			await this.play();
		}
	}

	seek(seconds: number): void {
		if (this.disposed || !this.state.currentTrack) return;
		if (!Number.isFinite(seconds)) return;

		const maxDuration =
			this.state.durationSec > 0
				? this.state.durationSec
				: Number.isFinite(this.audio.duration) && this.audio.duration > 0
					? this.audio.duration
					: 0;
		const clamped = maxDuration > 0 ? clamp(seconds, 0, maxDuration) : Math.max(0, seconds);

		if (this.activeBackend) {
			this.activeBackend.seek(clamped);
		} else {
			this.audio.currentTime = clamped;
		}
		this.updateState({ currentTimeSec: clamped });
		this.mediaSession.updatePositionState(maxDuration, clamped);
	}

	async next(): Promise<void> {
		if (this.disposed || this.state.queue.length === 0) return;

		const nextIdx = this.getAdjacentIndex(1, true);
		if (nextIdx === null) {
			this.audio.pause();
			this.updateStatus('ended');
			return;
		}
		await this.loadTrackAt(nextIdx, true);
	}

	async previous(): Promise<void> {
		if (this.disposed || this.state.queue.length === 0) return;

		if (this.state.currentTimeSec > 3) {
			this.seek(0);
			return;
		}

		const prevIdx = this.getAdjacentIndex(-1, this.state.repeatMode === 'all');
		if (prevIdx === null) {
			this.seek(0);
			return;
		}
		await this.loadTrackAt(prevIdx, true);
	}

	setVolume(volume: number): void {
		if (this.disposed || !Number.isFinite(volume)) return;
		const clamped = clamp(volume, 0, 1);
		this.audio.volume = clamped;
		if (clamped > 0 && this.audio.muted) {
			this.audio.muted = false;
		}
		this.activeBackend?.setVolume(clamped);
		if (clamped > 0 && this.state.muted) {
			this.activeBackend?.setMuted(false);
		}
		this.updateState({ volume: clamped, muted: this.audio.muted });
	}

	setMuted(muted: boolean): void {
		if (this.disposed) return;
		this.audio.muted = muted;
		this.activeBackend?.setMuted(muted);
		this.updateState({ muted });
	}

	toggleMute(): void {
		this.setMuted(!this.state.muted);
	}

	setRepeatMode(mode: RepeatMode): void {
		if (this.disposed) return;
		this.updateState({ repeatMode: mode });
	}

	cycleRepeatMode(): void {
		const order: RepeatMode[] = ['off', 'all', 'one'];
		const next = order[(order.indexOf(this.state.repeatMode) + 1) % order.length];
		this.setRepeatMode(next);
	}

	setShuffle(enabled: boolean): void {
		if (this.disposed) return;
		if (enabled) {
			this.rebuildShuffleOrder(this.state.queue.length, this.state.queueIndex);
		} else {
			this.shuffleOrder = [];
		}
		this.updateState({ shuffle: enabled });
	}

	toggleShuffle(): void {
		this.setShuffle(!this.state.shuffle);
	}

	dispose(): void {
		if (this.disposed) return;
		this.disposed = true;
		this.loadSeq += 1;
		this.clearLoadWatchdog();

		for (const [event, handler] of this.boundAudioListeners) {
			this.audio.removeEventListener(event, handler);
		}
		this.boundAudioListeners.length = 0;

		for (const backend of this.backends.values()) {
			backend.dispose();
		}
		this.backends.clear();
		this.activeBackend = null;

		this.resetAudioElement();
		this.mediaSession.dispose();
		this.listeners.clear();
	}

	private async loadTrackAt(
		index: number,
		autoplay: boolean,
		resumePositionSec = 0
	): Promise<void> {
		const track = this.state.queue[index];
		if (!track) return;

		const seq = ++this.loadSeq;
		this.clearLoadWatchdog();
		this.retryCountForCurrentLoad = 0;
		this.currentStreamExpiresAt = 0;

		// Pause whichever backend was previously active
		if (this.activeBackend) {
			this.activeBackend.reset();
			this.activeBackend = null;
		}
		this.audio.pause();

		this.mediaSession.updateMetadata(track);
		this.mediaSession.updatePlaybackState('loading');

		this.updateState({
			status: 'loading',
			currentTrack: track,
			queueIndex: index,
			currentTimeSec: resumePositionSec,
			durationSec: track.durationMs > 0 ? track.durationMs / 1000 : 0,
			bufferedSec: 0,
			autoplayBlocked: false,
			error: null
		});

		const customBackend = this.backends.get(track.providerId);
		if (customBackend) {
			this.activeBackend = customBackend;
			customBackend.setVolume(this.state.volume);
			customBackend.setMuted(this.state.muted);
			try {
				await customBackend.load(track, autoplay, {
					onStatus: (status) => {
						if (this.disposed || seq !== this.loadSeq) return;
						this.updateStatus(status);
						if (status === 'playing') {
							this.hooks.onTrackStarted?.(track);
						}
					},
					onTimeUpdate: (currentTimeSec, durationSec) => {
						if (this.disposed || seq !== this.loadSeq) return;
						const nextDur =
							durationSec && Number.isFinite(durationSec) && durationSec > 0
								? durationSec
								: this.state.durationSec;
						this.updateState({ currentTimeSec, durationSec: nextDur });
						this.mediaSession.updatePositionState(nextDur, currentTimeSec);
					},
					onEnded: () => {
						if (this.disposed || seq !== this.loadSeq) return;
						this.hooks.onTrackEnded?.(track);
						void this.handleTrackEnded();
					},
					onError: (error) => {
						if (this.disposed || seq !== this.loadSeq) return;
						this.setError(error);
					}
				});
			} catch (error) {
				if (this.disposed || seq !== this.loadSeq) return;
				this.setError({
					code: 'media_error',
					message: error instanceof Error ? error.message : 'Playback backend failed.',
					recoverable: true,
					providerId: track.providerId
				});
			}
			return;
		}

		await this.resolveAndPlayWithFallbacks(track, seq, autoplay, resumePositionSec);
	}

	private async resolveAndPlayWithFallbacks(
		track: Track,
		seq: number,
		autoplay: boolean,
		resumePositionSec: number
	): Promise<void> {
		const candidates: Track[] = [track, ...(track.fallbackCandidates ?? [])];
		let lastErrorMessage = 'Unable to resolve audio stream.';

		for (const candidate of candidates) {
			if (this.disposed || seq !== this.loadSeq) return;
			try {
				const resolved = await this.resolveStream(candidate);
				if (this.disposed || seq !== this.loadSeq) return;

				this.currentStreamExpiresAt = resolved.expiresAt;
				this.audio.src = resolved.url;
				this.audio.load();
				if (resumePositionSec > 0) {
					this.audio.currentTime = resumePositionSec;
				}
				this.startLoadWatchdog(seq, track);

				if (autoplay) {
					await this.attemptAudioPlay(seq);
				} else {
					this.clearLoadWatchdog();
					this.updateStatus('paused');
				}
				return;
			} catch (error) {
				if (this.disposed || seq !== this.loadSeq) return;
				lastErrorMessage =
					error instanceof Error && error.message
						? error.message
						: 'Unable to resolve audio stream.';
			}
		}

		this.clearLoadWatchdog();
		this.setError({
			code: 'stream_resolve_failed',
			message: lastErrorMessage,
			recoverable: true,
			providerId: track.providerId
		});
	}

	private startLoadWatchdog(seq: number, track: Track): void {
		this.clearLoadWatchdog();
		if (this.loadTimeoutMs <= 0) return;
		this.loadWatchdogTimer = setTimeout(() => {
			if (this.disposed || seq !== this.loadSeq) return;
			if (this.state.status === 'loading' || this.state.status === 'buffering') {
				this.audio.pause();
				this.setError({
					code: 'network_error',
					message: 'Audio stream timed out while loading. Tap Retry or skip to the next track.',
					recoverable: true,
					providerId: track.providerId
				});
			}
		}, this.loadTimeoutMs);
	}

	private clearLoadWatchdog(): void {
		if (this.loadWatchdogTimer !== null) {
			clearTimeout(this.loadWatchdogTimer);
			this.loadWatchdogTimer = null;
		}
	}

	private async attemptAudioPlay(expectedSeq?: number): Promise<void> {
		try {
			await this.audio.play();
			if (this.disposed) return;
			if (expectedSeq !== undefined && expectedSeq !== this.loadSeq) return;

			this.updateState({
				status: 'playing',
				autoplayBlocked: false,
				error: null
			});
			this.mediaSession.updatePlaybackState('playing');
			if (this.state.currentTrack) {
				this.hooks.onTrackStarted?.(this.state.currentTrack);
			}
		} catch (error) {
			if (this.disposed) return;
			if (expectedSeq !== undefined && expectedSeq !== this.loadSeq) return;

			if (isAutoplayBlockedError(error)) {
				this.updateState({
					status: 'paused',
					autoplayBlocked: true,
					error: {
						code: 'autoplay_blocked',
						message: 'Browser blocked autoplay. Tap Play to start audio.',
						recoverable: true,
						providerId: this.state.currentTrack?.providerId
					}
				});
				this.mediaSession.updatePlaybackState('paused');
				return;
			}

			if (isAbortError(error)) {
				return;
			}

			const message =
				error instanceof Error && error.message ? error.message : 'Playback failed.';
			this.setError({
				code: 'media_error',
				message,
				recoverable: true,
				providerId: this.state.currentTrack?.providerId
			});
		}
	}

	private attachAudioListeners(): void {
		this.onAudio('loadstart', () => {
			if (this.state.currentTrack && this.state.status !== 'loading') {
				this.updateStatus('loading');
			}
		});

		this.onAudio('loadedmetadata', () => this.syncDuration());
		this.onAudio('durationchange', () => this.syncDuration());

		this.onAudio('timeupdate', () => {
			const time = Number.isFinite(this.audio.currentTime) ? this.audio.currentTime : 0;
			this.updateState({ currentTimeSec: time });
			this.mediaSession.updatePositionState(this.state.durationSec, time);
		});

		this.onAudio('progress', () => {
			const buffered = this.audio.buffered;
			if (buffered && buffered.length > 0) {
				try {
					const end = buffered.end(buffered.length - 1);
					if (Number.isFinite(end)) {
						this.updateState({ bufferedSec: end });
					}
				} catch {
					// Ignore invalid buffered index
				}
			}
		});

		this.onAudio('waiting', () => {
			if (this.state.currentTrack && this.state.status === 'playing') {
				this.updateStatus('buffering');
			}
		});

		this.onAudio('playing', () => {
			this.clearLoadWatchdog();
			if (!this.state.currentTrack) return;
			this.updateState({
				status: 'playing',
				autoplayBlocked: false,
				error: null
			});
			this.mediaSession.updatePlaybackState('playing');
		});

		this.onAudio('pause', () => {
			this.clearLoadWatchdog();
			if (!this.state.currentTrack) return;
			if (
				this.state.status === 'playing' ||
				this.state.status === 'buffering' ||
				this.state.status === 'loading'
			) {
				this.updateStatus('paused');
			}
		});

		this.onAudio('ended', () => {
			const endedTrack = this.state.currentTrack;
			if (endedTrack) {
				this.hooks.onTrackEnded?.(endedTrack);
			}
			void this.handleTrackEnded();
		});

		this.onAudio('volumechange', () => {
			this.updateState({
				volume: clamp(this.audio.volume, 0, 1),
				muted: this.audio.muted
			});
		});

		this.onAudio('error', () => {
			this.clearLoadWatchdog();
			const track = this.state.currentTrack;
			if (!track) return;
			if (this.retryCountForCurrentLoad < 1 && !this.activeBackend) {
				this.retryCountForCurrentLoad += 1;
				const seq = this.loadSeq;
				const resumeAt = this.state.currentTimeSec;
				void this.resolveAndPlayWithFallbacks(track, seq, true, resumeAt);
				return;
			}
			this.setError(this.mapMediaError());
		});
	}

	private onAudio(event: string, handler: EventListener): void {
		this.audio.addEventListener(event, handler);
		this.boundAudioListeners.push([event, handler]);
	}

	private syncDuration(): void {
		const raw = this.audio.duration;
		if (Number.isFinite(raw) && raw > 0) {
			this.updateState({ durationSec: raw });
			this.mediaSession.updatePositionState(raw, this.state.currentTimeSec);
		}
	}

	private async handleTrackEnded(): Promise<void> {
		if (this.disposed) return;

		if (this.state.repeatMode === 'one' && this.state.currentTrack) {
			this.audio.currentTime = 0;
			this.updateState({ currentTimeSec: 0 });
			await this.attemptAudioPlay();
			return;
		}

		const nextIdx = this.getAdjacentIndex(1, this.state.repeatMode === 'all');
		if (nextIdx !== null) {
			await this.loadTrackAt(nextIdx, true);
			return;
		}

		this.updateStatus('ended');
	}

	private mapMediaError(): AudioEngineError {
		const code = this.audio.error?.code;
		const providerId = this.state.currentTrack?.providerId;
		if (code === 2) {
			return {
				code: 'network_error',
				message: 'Network error while streaming audio.',
				recoverable: true,
				providerId
			};
		}
		if (code === 1) {
			return {
				code: 'aborted',
				message: 'Audio playback was aborted.',
				recoverable: true,
				providerId
			};
		}
		return {
			code: 'media_error',
			message: 'This audio stream could not be decoded or is unavailable.',
			recoverable: true,
			providerId
		};
	}

	private getAdjacentIndex(delta: 1 | -1, wrap: boolean): number | null {
		const len = this.state.queue.length;
		if (len === 0 || this.state.queueIndex < 0) return null;

		if (this.state.shuffle && this.shuffleOrder.length === len) {
			const pos = this.shuffleOrder.indexOf(this.state.queueIndex);
			if (pos >= 0) {
				const targetPos = pos + delta;
				if (targetPos >= 0 && targetPos < len) {
					return this.shuffleOrder[targetPos];
				}
				if (wrap) {
					return this.shuffleOrder[(targetPos + len) % len];
				}
				return null;
			}
		}

		const next = this.state.queueIndex + delta;
		if (next >= 0 && next < len) return next;
		if (wrap) return (next + len) % len;
		return null;
	}

	private rebuildShuffleOrder(length: number, currentIndex: number): void {
		if (length <= 0) {
			this.shuffleOrder = [];
			return;
		}
		const indices: number[] = [];
		for (let i = 0; i < length; i++) {
			if (i !== currentIndex) indices.push(i);
		}
		for (let i = indices.length - 1; i > 0; i--) {
			const j = Math.floor(Math.random() * (i + 1));
			[indices[i], indices[j]] = [indices[j], indices[i]];
		}
		this.shuffleOrder = currentIndex >= 0 ? [currentIndex, ...indices] : indices;
	}

	private resetAudioElement(): void {
		this.audio.pause();
		this.audio.removeAttribute('src');
		this.audio.load();
	}

	private setError(error: AudioEngineError): void {
		this.mediaSession.updatePlaybackState('error');
		this.updateState({
			status: 'error',
			error
		});
	}

	private updateStatus(status: PlaybackStatus): void {
		this.mediaSession.updatePlaybackState(status);
		this.updateState({ status });
	}

	private updateState(partial: Partial<AudioEngineState>): void {
		this.state = { ...this.state, ...partial };
		this.hooks.onStateChange?.(this.state);
		for (const listener of this.listeners) {
			listener(this.state);
		}
	}
}
