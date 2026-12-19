<script lang="ts">
	import type { Track } from '../api/types';
	import { collectionStore } from '../stores/collection.svelte';
	import { getPlayerStore } from '../stores/player.svelte';
	import Artwork from './Artwork.svelte';
	import { formatDurationMs, formatProviderLabel } from './format';
	import Icon from './Icon.svelte';

	interface Props {
		track: Track;
		queue?: readonly Track[];
		onAddToPlaylist?: (track: Track) => void;
		onRemove?: (track: Track) => void;
		removeLabel?: string;
	}

	let { track, queue, onAddToPlaylist, onRemove, removeLabel = 'Remove' }: Props = $props();

	const player = getPlayerStore();

	const isCurrent = $derived(player.currentTrack?.id === track.id);
	const isCurrentPlaying = $derived(isCurrent && player.isPlaying);
	const liked = $derived(collectionStore.isLiked(track.id));
	const trackHref = $derived(`/track/${track.providerId}/${encodeURIComponent(track.externalId)}`);

	function handlePlayToggle() {
		if (isCurrent) {
			void player.togglePlay();
		} else {
			void player.playTrack(track, queue);
		}
	}
</script>

<div class="track-row" class:current={isCurrent}>
	<button
		type="button"
		class="play-trigger"
		onclick={handlePlayToggle}
		aria-label={isCurrentPlaying ? `Pause ${track.title}` : `Play ${track.title}`}
	>
		<Artwork
			src={track.artworkUrl}
			alt={track.title}
			artist={track.artist}
			album={track.album}
			size="sm"
			active={isCurrent}
		/>
		<span class="play-overlay" aria-hidden="true">
			<Icon name={isCurrentPlaying ? 'pause' : 'play'} size={16} />
		</span>
	</button>

	<div class="meta">
		<a class="title" href={trackHref}>{track.title}</a>
		<div class="sub">
			<span class="artist">{track.artist}</span>
			<span class="provider-pill">{formatProviderLabel(track.providerId)}</span>
		</div>
	</div>

	<span class="duration">
		{track.durationMs > 0 ? formatDurationMs(track.durationMs) : 'Stream'}
	</span>

	<div class="actions">
		<button
			type="button"
			class="icon-btn"
			class:liked
			onclick={() => collectionStore.toggleLike(track)}
			aria-label={liked ? `Unlike ${track.title}` : `Like ${track.title}`}
			title={liked ? 'Remove from Liked Songs' : 'Add to Liked Songs'}
		>
			<Icon name={liked ? 'heart-filled' : 'heart'} size={17} />
		</button>

		<button
			type="button"
			class="icon-btn"
			onclick={() => player.enqueue(track)}
			aria-label={`Add ${track.title} to queue`}
			title="Add to queue"
		>
			<Icon name="plus" size={17} />
		</button>

		{#if onAddToPlaylist}
			<button
				type="button"
				class="icon-btn"
				onclick={() => onAddToPlaylist(track)}
				aria-label={`Add ${track.title} to playlist`}
				title="Add to playlist"
			>
				<Icon name="playlist" size={17} />
			</button>
		{/if}

		{#if onRemove}
			<button
				type="button"
				class="icon-btn danger"
				onclick={() => onRemove(track)}
				aria-label={`${removeLabel} ${track.title}`}
				title={removeLabel}
			>
				<Icon name="trash" size={16} />
			</button>
		{/if}
	</div>
</div>

<style>
	.track-row {
		display: grid;
		grid-template-columns: auto 1fr auto auto;
		align-items: center;
		gap: var(--space-3);
		padding: var(--space-2) var(--space-3);
		border-radius: var(--radius-md);
		transition: background-color var(--duration-fast) var(--ease-standard);
	}
	.track-row:hover {
		background: var(--surface);
	}
	.track-row.current {
		background: var(--surface-elevated);
	}
	.play-trigger {
		position: relative;
		border-radius: var(--radius-sm);
	}
	.play-overlay {
		position: absolute;
		inset: 0;
		display: grid;
		place-items: center;
		border-radius: var(--radius-sm);
		background: rgba(20, 21, 24, 0.62);
		color: #fff;
		opacity: 0;
		transition: opacity var(--duration-fast) var(--ease-standard);
	}
	.play-trigger:hover .play-overlay,
	.play-trigger:focus-visible .play-overlay,
	.track-row.current .play-overlay {
		opacity: 1;
	}
	.meta {
		min-width: 0;
		display: flex;
		flex-direction: column;
		gap: 2px;
	}
	.title {
		font-size: 0.94rem;
		font-weight: 600;
		white-space: nowrap;
		overflow: hidden;
		text-overflow: ellipsis;
	}
	.title:hover {
		color: var(--accent);
	}
	.sub {
		display: flex;
		align-items: center;
		gap: var(--space-2);
		min-width: 0;
		font-size: 0.8rem;
		color: var(--text-secondary);
	}
	.artist {
		white-space: nowrap;
		overflow: hidden;
		text-overflow: ellipsis;
	}
	.provider-pill {
		flex-shrink: 0;
		font-size: 0.68rem;
		padding: 1px 6px;
		border-radius: var(--radius-full);
		border: 1px solid var(--border);
		color: var(--text-tertiary);
	}
	.duration {
		font-size: 0.8rem;
		font-family: var(--font-mono);
		color: var(--text-tertiary);
	}
	.actions {
		display: flex;
		align-items: center;
		gap: 2px;
	}
	.icon-btn {
		width: 32px;
		height: 32px;
		display: grid;
		place-items: center;
		border-radius: var(--radius-full);
		color: var(--text-secondary);
		transition: color var(--duration-fast), background-color var(--duration-fast);
	}
	.icon-btn:hover {
		color: var(--text-primary);
		background: var(--surface-overlay);
	}
	.icon-btn.liked {
		color: var(--accent);
	}
	.icon-btn.danger:hover {
		color: var(--error);
	}
	@media (max-width: 639px) {
		.track-row {
			grid-template-columns: auto 1fr auto;
			padding: var(--space-2);
		}
		.duration {
			display: none;
		}
	}
</style>
