<script lang="ts">
	import { onMount } from 'svelte';
	import { YouTubeIframeBackend } from '../audio/youtube-backend';
	import { getPlayerStore } from '../stores/player.svelte';
	import Icon from './Icon.svelte';

	const player = getPlayerStore();

	let mountEl = $state<HTMLDivElement | null>(null);
	let expanded = $state(false);

	const isYouTubeActive = $derived(player.currentTrack?.providerId === 'youtube_official');
	const watchUrl = $derived(
		player.currentTrack?.providerId === 'youtube_official'
			? `https://www.youtube.com/watch?v=${encodeURIComponent(player.currentTrack.externalId)}`
			: null
	);

	onMount(() => {
		const backend = new YouTubeIframeBackend({
			getContainer: () => mountEl
		});
		player.registerBackend('youtube_official', backend);
		return () => {
			backend.dispose();
		};
	});
</script>

<div
	class="yt-dock"
	class:visible={isYouTubeActive}
	class:expanded
	aria-label="Official YouTube Player"
>
	{#if isYouTubeActive}
		<div class="yt-bar">
			<span class="yt-badge">Official YouTube Video Player</span>
			<div class="yt-actions">
				{#if watchUrl}
					<a href={watchUrl} target="_blank" rel="noopener noreferrer" title="Open on YouTube">
						<Icon name="external" size={14} />
					</a>
				{/if}
				<button
					type="button"
					onclick={() => (expanded = !expanded)}
					aria-label={expanded ? 'Compact YouTube player' : 'Expand YouTube player'}
				>
					<Icon name="expand" size={14} />
				</button>
			</div>
		</div>
	{/if}
	<div class="yt-frame" bind:this={mountEl}></div>
</div>

<style>
	.yt-dock {
		position: fixed;
		right: var(--space-4);
		bottom: calc(var(--player-bar-height) + var(--space-3));
		z-index: 44;
		width: 280px;
		background: var(--surface-elevated);
		border: 1px solid var(--border);
		border-radius: var(--radius-md);
		overflow: hidden;
		box-shadow: 0 12px 32px rgba(0, 0, 0, 0.45);
		display: none;
	}
	.yt-dock.visible {
		display: flex;
		flex-direction: column;
	}
	.yt-dock.expanded {
		width: min(480px, calc(100vw - 32px));
	}
	.yt-bar {
		display: flex;
		align-items: center;
		justify-content: space-between;
		padding: 6px 10px;
		border-bottom: 1px solid var(--divider);
		font-size: 0.72rem;
		font-weight: 600;
		color: var(--text-secondary);
	}
	.yt-actions {
		display: flex;
		align-items: center;
		gap: 8px;
	}
	.yt-frame {
		width: 100%;
		aspect-ratio: 16 / 9;
		min-height: 158px;
		background: #000;
	}
	@media (max-width: 767px) {
		.yt-dock {
			right: var(--space-2);
			bottom: calc(var(--mobile-nav-height) + 74px);
			width: min(260px, calc(100vw - 16px));
		}
	}
</style>
