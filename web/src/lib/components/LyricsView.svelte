<script lang="ts">
	import { findActiveLyricIndex } from '../api/lyrics';
	import { getPlayerStore } from '../stores/player.svelte';
	import { formatTime } from './format';
	import Icon from './Icon.svelte';

	interface Props {
		fullscreen?: boolean;
		onExpandFullscreen?: () => void;
	}

	let { fullscreen = false, onExpandFullscreen }: Props = $props();

	const player = getPlayerStore();

	let liveTimeMs = $state(0);
	let manualScrollPaused = $state(false);
	let resumeTimer: ReturnType<typeof setTimeout> | null = null;
	let lastScrolledIndex = -1;
	let containerEl = $state<HTMLDivElement | null>(null);

	const hasSynced = $derived(Boolean(player.lyrics?.syncedLyrics));
	const lines = $derived(player.lyrics?.lines ?? []);
	const effectiveMs = $derived(liveTimeMs + player.lyricsOffsetMs);
	const activeIndex = $derived(hasSynced ? findActiveLyricIndex(lines, effectiveMs) : -1);

	// Sync immediately on track change, seek, or pause/resume, and run rAF only while playing synced lyrics
	$effect(() => {
		liveTimeMs = player.currentTimeSec * 1000;
	});

	$effect(() => {
		void player.currentTrack?.id;
		lastScrolledIndex = -1;
		manualScrollPaused = false;
	});

	$effect(() => {
		if (!hasSynced || !player.isPlaying) return;
		let rafId = 0;
		const tick = () => {
			liveTimeMs = player.getExactTimeSec() * 1000;
			rafId = requestAnimationFrame(tick);
		};
		rafId = requestAnimationFrame(tick);
		return () => cancelAnimationFrame(rafId);
	});

	// Smoothly center active lyric line unless user manually scrolled
	$effect(() => {
		const idx = activeIndex;
		if (!hasSynced || idx < 0 || idx === lastScrolledIndex || manualScrollPaused || !containerEl) {
			return;
		}
		lastScrolledIndex = idx;
		scrollToLine(idx);
	});

	function scrollToLine(index: number) {
		if (!containerEl) return;
		const el = containerEl.querySelector<HTMLElement>(`[data-lyric-idx="${index}"]`);
		if (!el) return;
		const reduced =
			typeof window !== 'undefined' &&
			window.matchMedia('(prefers-reduced-motion: reduce)').matches;
		el.scrollIntoView({
			block: 'center',
			behavior: reduced ? 'auto' : 'smooth'
		});
	}

	function handleManualInteract() {
		if (!hasSynced) return;
		manualScrollPaused = true;
		if (resumeTimer) clearTimeout(resumeTimer);
		resumeTimer = setTimeout(() => {
			manualScrollPaused = false;
			if (activeIndex >= 0) scrollToLine(activeIndex);
		}, 4000);
	}

	function syncNow() {
		if (resumeTimer) clearTimeout(resumeTimer);
		manualScrollPaused = false;
		if (activeIndex >= 0) {
			lastScrolledIndex = activeIndex;
			scrollToLine(activeIndex);
		}
	}

	function adjustOffset(deltaMs: number) {
		player.setLyricsOffsetMs(player.lyricsOffsetMs + deltaMs);
	}

	$effect(() => {
		return () => {
			if (resumeTimer) clearTimeout(resumeTimer);
		};
	});
</script>

<div class="lyrics-root" class:fullscreen>
	{#if !player.currentTrack}
		<div class="empty">
			<Icon name="lyrics" size={28} />
			<p>No track playing</p>
			<span>Start playback to view synchronized lyrics.</span>
		</div>
	{:else if player.lyricsLoading}
		<div class="empty">
			<div class="spinner" aria-hidden="true"></div>
			<p>Finding lyrics…</p>
		</div>
	{:else if !player.lyrics || lines.length === 0}
		<div class="empty">
			<Icon name="lyrics" size={28} />
			<p>No lyrics found</p>
			<span>No matching lyrics were found on LRCLIB for this track.</span>
		</div>
	{:else}
		<div class="lyrics-toolbar">
			{#if hasSynced}
				<div class="offset-group" aria-label="Lyrics timing offset">
					<button
						type="button"
						class="tool-btn"
						onclick={() => adjustOffset(-250)}
						disabled={player.lyricsOffsetMs <= -2000}
						aria-label="Delay lyrics by 0.25 seconds"
					>
						-0.25s
					</button>
					<button
						type="button"
						class="offset-val"
						onclick={() => player.setLyricsOffsetMs(0)}
						title="Reset timing offset"
					>
						{player.lyricsOffsetMs === 0
							? 'Sync 0.00s'
							: `${player.lyricsOffsetMs > 0 ? '+' : ''}${(player.lyricsOffsetMs / 1000).toFixed(2)}s`}
					</button>
					<button
						type="button"
						class="tool-btn"
						onclick={() => adjustOffset(250)}
						disabled={player.lyricsOffsetMs >= 2000}
						aria-label="Advance lyrics by 0.25 seconds"
					>
						+0.25s
					</button>
				</div>
			{:else}
				<span class="unsynced-pill">Plain Lyrics</span>
			{/if}

			<div class="right-tools">
				{#if manualScrollPaused && activeIndex >= 0}
					<button type="button" class="sync-pill" onclick={syncNow}>
						Sync to Current Line
					</button>
				{/if}
				{#if onExpandFullscreen && !fullscreen}
					<button
						type="button"
						class="tool-btn"
						onclick={onExpandFullscreen}
						aria-label="Open fullscreen lyrics"
						title="Fullscreen lyrics"
					>
						<Icon name="expand" size={14} />
					</button>
				{/if}
			</div>
		</div>

		<div
			class="lyrics-scroll"
			role="region"
			aria-label="Synchronized lyrics"
			bind:this={containerEl}
			onwheel={handleManualInteract}
			ontouchstart={handleManualInteract}
			aria-live="polite"
		>
			{#each lines as line, i (i)}
				{#if hasSynced}
					<button
						type="button"
						data-lyric-idx={i}
						class="lyric-line synced"
						class:active={i === activeIndex}
						class:near={Math.abs(i - activeIndex) === 1}
						class:past={activeIndex >= 0 && i < activeIndex}
						onclick={() => {
							player.seek(line.timestampMs / 1000);
							syncNow();
						}}
						title={`Jump to ${formatTime(line.timestampMs / 1000)}`}
					>
						{line.text || '♪'}
					</button>
				{:else}
					<p class="lyric-line plain">{line.text}</p>
				{/if}
			{/each}
		</div>
	{/if}
</div>

<style>
	.lyrics-root {
		display: flex;
		flex-direction: column;
		height: 100%;
		min-height: 0;
	}
	.lyrics-toolbar {
		display: flex;
		align-items: center;
		justify-content: space-between;
		gap: var(--space-2);
		padding: var(--space-2) var(--space-3);
		border-bottom: 1px solid var(--divider);
		flex-wrap: wrap;
	}
	.offset-group,
	.right-tools {
		display: flex;
		align-items: center;
		gap: 6px;
	}
	.tool-btn {
		padding: 4px 8px;
		border-radius: var(--radius-full);
		background: var(--surface-elevated);
		border: 1px solid var(--border);
		font-size: 0.74rem;
		color: var(--text-secondary);
		display: inline-flex;
		align-items: center;
	}
	.tool-btn:hover:not(:disabled) {
		border-color: var(--accent);
		color: var(--text-primary);
	}
	.tool-btn:disabled {
		opacity: 0.4;
		cursor: not-allowed;
	}
	.offset-val {
		font-size: 0.74rem;
		font-family: var(--font-mono);
		color: var(--text-secondary);
		padding: 2px 6px;
	}
	.unsynced-pill {
		font-size: 0.74rem;
		color: var(--text-tertiary);
	}
	.sync-pill {
		padding: 4px 10px;
		border-radius: var(--radius-full);
		background: var(--accent);
		color: var(--accent-contrast);
		font-size: 0.74rem;
		font-weight: 600;
	}
	.lyrics-scroll {
		flex: 1;
		overflow-y: auto;
		display: flex;
		flex-direction: column;
		gap: var(--space-2);
		padding: var(--space-4) var(--space-3);
	}
	.fullscreen .lyrics-scroll {
		gap: var(--space-4);
		padding: var(--space-8) var(--space-4);
		max-width: 780px;
		width: 100%;
		margin: 0 auto;
	}
	.lyric-line {
		margin: 0;
		text-align: left;
		font-size: 0.98rem;
		line-height: 1.5;
		color: var(--text-tertiary);
		transition: color var(--duration-fast), opacity var(--duration-fast), transform var(--duration-fast);
	}
	.fullscreen .lyric-line {
		font-size: clamp(1.25rem, 2.8vw, 1.85rem);
		line-height: 1.4;
		font-weight: 600;
	}
	.lyric-line.synced {
		padding: 4px 8px;
		border-radius: var(--radius-sm);
	}
	.lyric-line.synced:hover {
		background: var(--surface-elevated);
		color: var(--text-primary);
	}
	.lyric-line.near {
		color: var(--text-secondary);
	}
	.lyric-line.past {
		opacity: 0.6;
	}
	.lyric-line.active {
		color: var(--accent);
		opacity: 1;
		font-weight: 700;
	}
	.fullscreen .lyric-line.active {
		font-size: clamp(1.45rem, 3.2vw, 2.15rem);
	}
	.lyric-line.plain {
		color: var(--text-secondary);
	}
	.empty {
		height: 100%;
		min-height: 200px;
		display: grid;
		place-content: center;
		justify-items: center;
		text-align: center;
		gap: var(--space-2);
		color: var(--text-tertiary);
		padding: var(--space-6);
	}
	.empty p {
		margin: 0;
		font-weight: 600;
		color: var(--text-secondary);
	}
	.empty span {
		font-size: 0.82rem;
	}
	.spinner {
		width: 24px;
		height: 24px;
		border: 2px solid var(--border);
		border-top-color: var(--accent);
		border-radius: 50%;
		animation: spin 0.8s linear infinite;
	}
	@keyframes spin {
		to {
			transform: rotate(360deg);
		}
	}
</style>
