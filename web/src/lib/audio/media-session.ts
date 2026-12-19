import type { Track } from '../api/types';
import type {
	MediaSessionActionHandlers,
	MediaSessionLike,
	MediaSessionMetadataInitLike,
	PlaybackStatus
} from './types';

const BOUND_ACTIONS: MediaSessionAction[] = [
	'play',
	'pause',
	'previoustrack',
	'nexttrack',
	'seekto',
	'seekbackward',
	'seekforward'
];

function getDefaultMediaSession(): MediaSessionLike | null {
	if (typeof navigator !== 'undefined' && 'mediaSession' in navigator) {
		return navigator.mediaSession as unknown as MediaSessionLike;
	}
	return null;
}

function createMediaMetadata(
	track: Track
): MediaMetadata | MediaSessionMetadataInitLike {
	const artwork = track.artworkUrl
		? [{ src: track.artworkUrl, sizes: '480x480', type: 'image/jpeg' }]
		: [];
	const init: MediaSessionMetadataInitLike = {
		title: track.title,
		artist: track.artist,
		album: track.album,
		artwork
	};
	if (typeof MediaMetadata !== 'undefined') {
		return new MediaMetadata(init);
	}
	return init;
}

export class MediaSessionController {
	private readonly session: MediaSessionLike | null;

	constructor(session?: MediaSessionLike | null) {
		this.session = session === undefined ? getDefaultMediaSession() : session;
	}

	updateMetadata(track: Track | null): void {
		if (!this.session) return;
		this.session.metadata = track ? createMediaMetadata(track) : null;
	}

	updatePlaybackState(status: PlaybackStatus): void {
		if (!this.session) return;
		if (status === 'playing') {
			this.session.playbackState = 'playing';
		} else if (status === 'paused' || status === 'buffering' || status === 'loading') {
			this.session.playbackState = 'paused';
		} else {
			this.session.playbackState = 'none';
		}
	}

	updatePositionState(durationSec: number, currentTimeSec: number): void {
		if (!this.session || typeof this.session.setPositionState !== 'function') return;
		if (!Number.isFinite(durationSec) || durationSec <= 0) return;

		const safePosition = Number.isFinite(currentTimeSec)
			? Math.max(0, Math.min(currentTimeSec, durationSec))
			: 0;

		try {
			this.session.setPositionState({
				duration: durationSec,
				playbackRate: 1,
				position: safePosition
			});
		} catch {
			// Ignore browsers that reject position updates during transient states
		}
	}

	bindActions(handlers: MediaSessionActionHandlers): void {
		if (!this.session) return;

		this.safeSetHandler('play', () => handlers.play());
		this.safeSetHandler('pause', () => handlers.pause());
		this.safeSetHandler('previoustrack', () => handlers.previoustrack());
		this.safeSetHandler('nexttrack', () => handlers.nexttrack());
		this.safeSetHandler('seekto', (details) => {
			if (typeof details.seekTime === 'number' && Number.isFinite(details.seekTime)) {
				handlers.seekto(details.seekTime);
			}
		});
		this.safeSetHandler('seekbackward', (details) => {
			const offset =
				typeof details.seekOffset === 'number' && Number.isFinite(details.seekOffset)
					? details.seekOffset
					: 10;
			handlers.seekbackward(offset);
		});
		this.safeSetHandler('seekforward', (details) => {
			const offset =
				typeof details.seekOffset === 'number' && Number.isFinite(details.seekOffset)
					? details.seekOffset
					: 10;
			handlers.seekforward(offset);
		});
	}

	dispose(): void {
		if (!this.session) return;
		for (const action of BOUND_ACTIONS) {
			this.safeSetHandler(action, null);
		}
		this.session.metadata = null;
		this.session.playbackState = 'none';
	}

	private safeSetHandler(
		action: MediaSessionAction,
		handler: MediaSessionActionHandler | null
	): void {
		if (!this.session) return;
		try {
			this.session.setActionHandler(action, handler);
		} catch {
			// Ignore unsupported Media Session action on older browsers
		}
	}
}
