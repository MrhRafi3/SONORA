import { describe, expect, it, vi } from 'vitest';
import type { Track } from '../api/types';
import {
	mapYouTubeErrorCode,
	YouTubeIframeBackend,
	type YTNamespaceLike,
	type YTPlayerLike
} from './youtube-backend';

const sampleYtTrack: Track = {
	id: 'remote:youtube_official:abc123456',
	providerId: 'youtube_official',
	externalId: 'abc123456',
	title: 'Official Song',
	artist: 'Artist',
	album: 'YouTube Video',
	durationMs: 200_000,
	audioFormat: 'YT VIDEO',
	sampleRate: 'Official Player',
	bitDepth: 'IFrame'
};

describe('YouTubeIframeBackend', () => {
	it('maps embedding disabled (101/150) and unavailable (100) error codes clearly', () => {
		expect(mapYouTubeErrorCode(101).message).toMatch(/disabled playback on embedded players/i);
		expect(mapYouTubeErrorCode(150).recoverable).toBe(false);
		expect(mapYouTubeErrorCode(100).message).toMatch(/unavailable, private, or region-restricted/i);
		expect(mapYouTubeErrorCode(2).message).toMatch(/Invalid YouTube/i);
	});

	it('initializes visible official player, syncs state changes, and disposes cleanly', async () => {
		let capturedEvents: {
			onReady?: () => void;
			onStateChange?: (e: { data: number }) => void;
			onError?: (e: { data: number }) => void;
		} = {};

		const mockPlayer: YTPlayerLike = {
			loadVideoById: vi.fn(),
			cueVideoById: vi.fn(),
			playVideo: vi.fn(),
			pauseVideo: vi.fn(),
			stopVideo: vi.fn(),
			seekTo: vi.fn(),
			setVolume: vi.fn(),
			mute: vi.fn(),
			unMute: vi.fn(),
			getCurrentTime: vi.fn(() => 15.5),
			getDuration: vi.fn(() => 200),
			destroy: vi.fn()
		};

		const mockYt: YTNamespaceLike = {
			Player: class {
				constructor(_el: HTMLElement | string, opts: { events?: typeof capturedEvents }) {
					capturedEvents = opts.events ?? {};
					queueMicrotask(() => capturedEvents.onReady?.());
					return mockPlayer as unknown as this;
				}
			} as unknown as YTNamespaceLike['Player']
		};

		const onStatus = vi.fn();
		const onEnded = vi.fn();
		const onError = vi.fn();

		const backend = new YouTubeIframeBackend({
			getContainer: () => ({}) as HTMLElement,
			loadApi: async () => mockYt
		});

		await backend.load(sampleYtTrack, true, {
			onStatus,
			onTimeUpdate: vi.fn(),
			onEnded,
			onError
		});

		expect(mockPlayer.playVideo).toHaveBeenCalledTimes(1);
		capturedEvents.onStateChange?.({ data: 1 });
		expect(onStatus).toHaveBeenCalledWith('playing');
		expect(backend.getExactTimeSec()).toBe(15.5);

		capturedEvents.onError?.({ data: 150 });
		expect(onError).toHaveBeenCalledWith(
			expect.objectContaining({
				providerId: 'youtube_official',
				recoverable: false
			})
		);

		capturedEvents.onStateChange?.({ data: 0 });
		expect(onEnded).toHaveBeenCalledTimes(1);

		backend.dispose();
		expect(mockPlayer.destroy).toHaveBeenCalledTimes(1);
	});
});
