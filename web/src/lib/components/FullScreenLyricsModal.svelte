<script lang="ts">
	import { getPlayerStore } from '../stores/player.svelte';
	import Artwork from './Artwork.svelte';
	import { formatTime } from './format';
	import Icon from './Icon.svelte';
	import LyricsView from './LyricsView.svelte';

	interface Props {
		open: boolean;
		onClose: () => void;
	}

	let { open, onClose }: Props = $props();

	const player = getPlayerStore();
	const track = $derived(player.currentTrack);

	function handleSeek(event: Event) {
		const target = event.currentTarget as HTMLInputElement;
		player.seek(Number(target.value));
	}
</script>

{#if open && track}
	<div class="lyrics-modal" role="dialog" aria-modal="true" aria-label="Fullscreen Lyrics">
		<div class="modal-inner">
			<header class="top-bar">
				<div class="track-mini">
					<Artwork src={track.artworkUrl} alt={track.title} size="sm" />
					<div class="meta">
						<span class="title">{track.title}</span>
						<span class="artist">{track.artist}</span>
					</div>
				</div>
				<button type="button" class="icon-btn" onclick={onClose} aria-label="Close fullscreen lyrics">
					<Icon name="close" size={20} />
				</button>
			</header>

			<div class="lyrics-stage">
				<LyricsView fullscreen={true} />
			</div>

			<footer class="bottom-controls">
				<div class="seek-row">
					<span>{formatTime(player.currentTimeSec)}</span>
					<input
						type="range"
						min="0"
						max={player.durationSec > 0 ? player.durationSec : 1}
						step="0.5"
						value={player.currentTimeSec}
						oninput={handleSeek}
						aria-label="Seek track position"
					/>
					<span>{formatTime(player.durationSec)}</span>
				</div>
				<div class="transport">
					<button
						type="button"
						class="icon-btn"
						onclick={() => void player.previous()}
						aria-label="Previous track"
					>
						<Icon name="prev" size={22} />
					</button>
					<button
						type="button"
						class="play-main"
						onclick={() => void player.togglePlay()}
						aria-label={player.isPlaying ? 'Pause' : 'Play'}
					>
						<Icon name={player.isPlaying ? 'pause' : 'play'} size={24} />
					</button>
					<button
						type="button"
						class="icon-btn"
						onclick={() => void player.next()}
						aria-label="Next track"
					>
						<Icon name="next" size={22} />
					</button>
				</div>
			</footer>
		</div>
	</div>
{/if}

<style>
	.lyrics-modal {
		position: fixed;
		inset: 0;
		z-index: 65;
		background-color: var(--bg);
		background-image: radial-gradient(circle at top, var(--accent-glow), transparent 58%);
		display: flex;
		flex-direction: column;
	}
	.modal-inner {
		flex: 1;
		min-height: 0;
		max-width: 960px;
		width: 100%;
		margin: 0 auto;
		padding: var(--space-4);
		display: flex;
		flex-direction: column;
		gap: var(--space-3);
	}
	.top-bar {
		display: flex;
		align-items: center;
		justify-content: space-between;
		gap: var(--space-3);
	}
	.track-mini {
		display: flex;
		align-items: center;
		gap: var(--space-3);
		min-width: 0;
	}
	.meta {
		min-width: 0;
		display: flex;
		flex-direction: column;
	}
	.title {
		font-weight: 700;
		font-size: 0.96rem;
		white-space: nowrap;
		overflow: hidden;
		text-overflow: ellipsis;
	}
	.artist {
		font-size: 0.82rem;
		color: var(--text-secondary);
		white-space: nowrap;
		overflow: hidden;
		text-overflow: ellipsis;
	}
	.lyrics-stage {
		flex: 1;
		min-height: 0;
	}
	.bottom-controls {
		display: flex;
		flex-direction: column;
		align-items: center;
		gap: var(--space-3);
		padding-top: var(--space-2);
		border-top: 1px solid var(--divider);
	}
	.seek-row {
		width: 100%;
		max-width: 560px;
		display: flex;
		align-items: center;
		gap: var(--space-2);
		font-size: 0.75rem;
		font-family: var(--font-mono);
		color: var(--text-tertiary);
	}
	.seek-row input[type='range'] {
		flex: 1;
		accent-color: var(--accent);
	}
	.transport {
		display: flex;
		align-items: center;
		gap: var(--space-5);
	}
	.play-main {
		width: 52px;
		height: 52px;
		border-radius: 50%;
		background: var(--accent);
		color: var(--accent-contrast);
		display: grid;
		place-items: center;
	}
	.icon-btn {
		width: 38px;
		height: 38px;
		border-radius: var(--radius-full);
		display: grid;
		place-items: center;
		color: var(--text-secondary);
	}
	.icon-btn:hover {
		background: var(--surface-elevated);
		color: var(--text-primary);
	}
</style>
