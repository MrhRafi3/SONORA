import type { Track } from '../api/types';
import type { AudioEngineError, PlaybackStatus } from './types';

export interface BackendCallbacks {
	onStatus: (status: PlaybackStatus) => void;
	onTimeUpdate: (currentTimeSec: number, durationSec?: number) => void;
	onEnded: () => void;
	onError: (error: AudioEngineError) => void;
}

/**
 * Minimal provider-specific playback backend interface so non-HTMLAudioElement
 * providers (such as the official YouTube IFrame Player API) can plug into
 * WebAudioEngine without rewriting queue, Media Session, or store state.
 */
export interface PlaybackBackend {
	load(track: Track, autoplay: boolean, callbacks: BackendCallbacks): Promise<void>;
	play(): Promise<void>;
	pause(): void;
	seek(seconds: number): void;
	setVolume(volume: number): void;
	setMuted(muted: boolean): void;
	getExactTimeSec(): number;
	reset(): void;
	dispose(): void;
}
