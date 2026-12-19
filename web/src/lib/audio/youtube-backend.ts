import type { Track } from '../api/types';
import type { BackendCallbacks, PlaybackBackend } from './backend';
import type { AudioEngineError } from './types';

export interface YTPlayerLike {
	loadVideoById(videoId: string): void;
	cueVideoById(videoId: string): void;
	playVideo(): void;
	pauseVideo(): void;
	stopVideo(): void;
	seekTo(seconds: number, allowSeekAhead?: boolean): void;
	setVolume(volume0To100: number): void;
	mute(): void;
	unMute(): void;
	getCurrentTime(): number;
	getDuration(): number;
	destroy(): void;
}

export interface YTNamespaceLike {
	Player: new (
		element: HTMLElement | string,
		options: {
			videoId?: string;
			width?: string | number;
			height?: string | number;
			playerVars?: Record<string, string | number>;
			events?: {
				onReady?: () => void;
				onStateChange?: (event: { data: number }) => void;
				onError?: (event: { data: number }) => void;
			};
		}
	) => YTPlayerLike;
}

export function mapYouTubeErrorCode(code: number): AudioEngineError {
	if (code === 101 || code === 150) {
		return {
			code: 'media_error',
			message:
				'The video owner disabled playback on embedded players. Watch on YouTube or choose another track.',
			recoverable: false,
			providerId: 'youtube_official'
		};
	}
	if (code === 100) {
		return {
			code: 'media_error',
			message: 'This YouTube video is unavailable, private, or region-restricted.',
			recoverable: false,
			providerId: 'youtube_official'
		};
	}
	if (code === 2) {
		return {
			code: 'media_error',
			message: 'Invalid YouTube video identifier.',
			recoverable: false,
			providerId: 'youtube_official'
		};
	}
	return {
		code: 'media_error',
		message: `YouTube player encountered an error (code ${code}).`,
		recoverable: true,
		providerId: 'youtube_official'
	};
}

let apiLoadPromise: Promise<YTNamespaceLike> | null = null;

function loadOfficialYouTubeIframeApi(): Promise<YTNamespaceLike> {
	if (typeof window === 'undefined' || typeof document === 'undefined') {
		return Promise.reject(new Error('YouTube IFrame API requires a browser environment.'));
	}

	const win = window as unknown as {
		YT?: YTNamespaceLike;
		onYouTubeIframeAPIReady?: () => void;
	};

	if (win.YT?.Player) {
		return Promise.resolve(win.YT);
	}

	if (apiLoadPromise) return apiLoadPromise;

	apiLoadPromise = new Promise<YTNamespaceLike>((resolve, reject) => {
		const prev = win.onYouTubeIframeAPIReady;
		win.onYouTubeIframeAPIReady = () => {
			prev?.();
			if (win.YT?.Player) resolve(win.YT);
			else reject(new Error('YouTube IFrame API failed to initialize.'));
		};

		const existing = document.querySelector<HTMLScriptElement>(
			'script[src="https://www.youtube.com/iframe_api"]'
		);
		if (!existing) {
			const script = document.createElement('script');
			script.src = 'https://www.youtube.com/iframe_api';
			script.async = true;
			script.onerror = () => {
				apiLoadPromise = null;
				reject(new Error('Failed to load official YouTube IFrame Player API.'));
			};
			document.head.appendChild(script);
		}
	});

	return apiLoadPromise;
}

export interface YouTubeIframeBackendOptions {
	getContainer: () => HTMLElement | null;
	loadApi?: () => Promise<YTNamespaceLike>;
}

/**
 * Official YouTube IFrame Player API backend.
 * Always mounts inside a visible container element and never extracts raw audio.
 */
export class YouTubeIframeBackend implements PlaybackBackend {
	private readonly getContainer: () => HTMLElement | null;
	private readonly loadApi: () => Promise<YTNamespaceLike>;

	private player: YTPlayerLike | null = null;
	private ready = false;
	private callbacks: BackendCallbacks | null = null;
	private pollTimer: ReturnType<typeof setInterval> | null = null;
	private volume = 1;
	private muted = false;
	private disposed = false;

	constructor(options: YouTubeIframeBackendOptions) {
		this.getContainer = options.getContainer;
		this.loadApi = options.loadApi ?? loadOfficialYouTubeIframeApi;
	}

	async load(track: Track, autoplay: boolean, callbacks: BackendCallbacks): Promise<void> {
		if (this.disposed) return;
		this.callbacks = callbacks;
		this.stopPolling();

		const yt = await this.loadApi();
		if (this.disposed) return;

		if (this.player && this.ready) {
			this.applyVolume();
			if (autoplay) {
				this.player.loadVideoById(track.externalId);
			} else {
				this.player.cueVideoById(track.externalId);
				callbacks.onStatus('paused');
			}
			return;
		}

		const container = this.getContainer();
		if (!container) {
			throw new Error('Visible YouTube player container is not mounted.');
		}

		await new Promise<void>((resolve) => {
			this.player = new yt.Player(container, {
				videoId: track.externalId,
				width: '100%',
				height: '100%',
				playerVars: {
					autoplay: autoplay ? 1 : 0,
					controls: 1,
					modestbranding: 1,
					rel: 0,
					playsinline: 1
				},
				events: {
					onReady: () => {
						this.ready = true;
						this.applyVolume();
						if (autoplay) {
							this.player?.playVideo();
						} else {
							this.callbacks?.onStatus('paused');
						}
						resolve();
					},
					onStateChange: (event) => this.handleStateChange(event.data),
					onError: (event) => {
						this.stopPolling();
						this.callbacks?.onError(mapYouTubeErrorCode(event.data));
					}
				}
			});
		});
	}

	async play(): Promise<void> {
		if (!this.player || !this.ready) return;
		this.player.playVideo();
	}

	pause(): void {
		if (!this.player || !this.ready) return;
		this.player.pauseVideo();
		this.stopPolling();
	}

	seek(seconds: number): void {
		if (!this.player || !this.ready) return;
		this.player.seekTo(Math.max(0, seconds), true);
	}

	setVolume(volume: number): void {
		this.volume = Math.min(1, Math.max(0, volume));
		this.applyVolume();
	}

	setMuted(muted: boolean): void {
		this.muted = muted;
		this.applyVolume();
	}

	getExactTimeSec(): number {
		if (!this.player || !this.ready) return 0;
		const t = this.player.getCurrentTime();
		return Number.isFinite(t) && t >= 0 ? t : 0;
	}

	reset(): void {
		this.stopPolling();
		if (this.player && this.ready) {
			this.player.stopVideo();
		}
		this.callbacks = null;
	}

	dispose(): void {
		if (this.disposed) return;
		this.disposed = true;
		this.stopPolling();
		this.player?.destroy();
		this.player = null;
		this.ready = false;
		this.callbacks = null;
	}

	private applyVolume(): void {
		if (!this.player || !this.ready) return;
		this.player.setVolume(Math.round(this.volume * 100));
		if (this.muted) this.player.mute();
		else this.player.unMute();
	}

	private handleStateChange(state: number): void {
		// Official YouTube IFrame states: -1 unstarted, 0 ended, 1 playing, 2 paused, 3 buffering
		if (state === 1) {
			this.callbacks?.onStatus('playing');
			this.startPolling();
		} else if (state === 2) {
			this.stopPolling();
			this.callbacks?.onStatus('paused');
		} else if (state === 3) {
			this.callbacks?.onStatus('buffering');
		} else if (state === 0) {
			this.stopPolling();
			this.callbacks?.onEnded();
		}
	}

	private startPolling(): void {
		this.stopPolling();
		this.pollTimer = setInterval(() => {
			if (!this.player || !this.ready) return;
			const current = this.player.getCurrentTime();
			const duration = this.player.getDuration();
			if (Number.isFinite(current)) {
				this.callbacks?.onTimeUpdate(current, Number.isFinite(duration) ? duration : undefined);
			}
		}, 250);
	}

	private stopPolling(): void {
		if (this.pollTimer !== null) {
			clearInterval(this.pollTimer);
			this.pollTimer = null;
		}
	}
}
