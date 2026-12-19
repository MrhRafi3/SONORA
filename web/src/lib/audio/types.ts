import type { ProviderId, RepeatMode, ResolvedStream, Track } from '../api/types';

export type PlaybackStatus =
	| 'idle'
	| 'loading'
	| 'buffering'
	| 'playing'
	| 'paused'
	| 'ended'
	| 'error';

export type AudioEngineErrorCode =
	| 'autoplay_blocked'
	| 'stream_resolve_failed'
	| 'media_error'
	| 'network_error'
	| 'aborted';

export interface AudioEngineError {
	code: AudioEngineErrorCode;
	message: string;
	recoverable: boolean;
	providerId?: ProviderId;
}

export interface AudioEngineState {
	status: PlaybackStatus;
	currentTrack: Track | null;
	queue: readonly Track[];
	queueIndex: number;
	repeatMode: RepeatMode;
	shuffle: boolean;
	currentTimeSec: number;
	durationSec: number;
	bufferedSec: number;
	volume: number;
	muted: boolean;
	autoplayBlocked: boolean;
	error: AudioEngineError | null;
}

export interface BufferedRangesLike {
	readonly length: number;
	end(index: number): number;
}

export interface MediaErrorLike {
	readonly code: number;
	readonly message?: string;
}

export interface AudioElementLike {
	src: string;
	currentTime: number;
	readonly duration: number;
	volume: number;
	muted: boolean;
	readonly paused: boolean;
	readonly readyState: number;
	readonly buffered: BufferedRangesLike;
	preload: string;
	readonly error: MediaErrorLike | null;
	play(): Promise<void>;
	pause(): void;
	load(): void;
	addEventListener(type: string, listener: EventListenerOrEventListenerObject): void;
	removeEventListener(type: string, listener: EventListenerOrEventListenerObject): void;
	removeAttribute(qualifiedName: string): void;
}

export interface MediaSessionMetadataInitLike {
	title?: string;
	artist?: string;
	album?: string;
	artwork?: Array<{ src: string; sizes?: string; type?: string }>;
}

export interface MediaSessionLike {
	metadata: MediaMetadata | MediaSessionMetadataInitLike | null;
	playbackState: MediaSessionPlaybackState;
	setActionHandler(
		action: MediaSessionAction,
		handler: MediaSessionActionHandler | null
	): void;
	setPositionState?(state?: MediaPositionState): void;
}

export interface MediaSessionActionHandlers {
	play: () => void;
	pause: () => void;
	previoustrack: () => void;
	nexttrack: () => void;
	seekto: (seekTimeSec: number) => void;
	seekbackward: (seekOffsetSec: number) => void;
	seekforward: (seekOffsetSec: number) => void;
}

export type StreamResolver = (
	track: Pick<Track, 'providerId' | 'externalId'>
) => Promise<ResolvedStream> | ResolvedStream;

export interface AudioEngineHooks {
	onTrackStarted?: (track: Track) => void;
	onTrackEnded?: (track: Track) => void;
	onStateChange?: (state: AudioEngineState) => void;
}

export interface WebAudioEngineOptions {
	resolveStream: StreamResolver;
	audioElement?: AudioElementLike;
	mediaSession?: MediaSessionLike | null;
	hooks?: AudioEngineHooks;
	initialVolume?: number;
	loadTimeoutMs?: number;
	now?: () => number;
}
