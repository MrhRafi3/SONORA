<script lang="ts">
	import { getPlayerStore } from '../stores/player.svelte';
	import Artwork from './Artwork.svelte';
	import Icon from './Icon.svelte';
	import LyricsView from './LyricsView.svelte';

	interface Props {
		mode: 'queue' | 'lyrics';
		onModeChange?: (mode: 'queue' | 'lyrics') => void;
		onClose?: () => void;
		onOpenFullLyrics?: () => void;
	}

	let { mode, onModeChange, onClose, onOpenFullLyrics }: Props = $props();

	const player = getPlayerStore();
	let dragFromIndex = $state<number | null>(null);

	function handleDrop(targetIndex: number) {
		if (dragFromIndex !== null && dragFromIndex !== targetIndex) {
			player.reorderQueue(dragFromIndex, targetIndex);
		}
		dragFromIndex = null;
	}
</script>

<div class="panel">
	<header class="panel-header">
		<div class="tabs" role="tablist" aria-label="Player panel">
			<button
				type="button"
				role="tab"
				aria-selected={mode === 'queue'}
				class:active={mode === 'queue'}
				onclick={() => onModeChange?.('queue')}
			>
				Queue ({player.queue.length})
			</button>
			<button
				type="button"
				role="tab"
				aria-selected={mode === 'lyrics'}
				class:active={mode === 'lyrics'}
				onclick={() => onModeChange?.('lyrics')}
			>
				Lyrics
			</button>
		</div>

		{#if onClose}
			<button type="button" class="close-btn" onclick={onClose} aria-label="Close panel">
				<Icon name="close" size={18} />
			</button>
		{/if}
	</header>

	<div class="panel-body">
		{#if mode === 'queue'}
			{#if player.queue.length === 0}
				<div class="empty">
					<Icon name="queue" size={28} />
					<p>Your queue is empty</p>
					<span>Play a track or tap + on any song to build a queue.</span>
				</div>
			{:else}
				<div class="queue-actions">
					<span>Up Next</span>
					<button type="button" class="text-btn" onclick={() => player.clearQueue()}>
						Clear queue
					</button>
				</div>

				<ul class="queue-list">
					{#each player.queue as track, i (track.id + ':' + i)}
						{@const isActive = i === player.queueIndex}
						<li
							class="queue-item"
							class:active={isActive}
							draggable="true"
							ondragstart={() => (dragFromIndex = i)}
							ondragover={(e) => e.preventDefault()}
							ondrop={() => handleDrop(i)}
							ondragend={() => (dragFromIndex = null)}
						>
							<button
								type="button"
								class="queue-select"
								onclick={() => void player.jumpTo(i)}
							>
								<Artwork src={track.artworkUrl} alt={track.title} size="sm" active={isActive} />
								<div class="q-meta">
									<span class="q-title">{track.title}</span>
									<span class="q-artist">{track.artist}</span>
								</div>
							</button>
							<div class="q-actions">
								<button
									type="button"
									class="order-btn"
									disabled={i === 0}
									onclick={() => player.reorderQueue(i, i - 1)}
									aria-label={`Move ${track.title} up`}
									title="Move up"
								>
									↑
								</button>
								<button
									type="button"
									class="order-btn"
									disabled={i === player.queue.length - 1}
									onclick={() => player.reorderQueue(i, i + 1)}
									aria-label={`Move ${track.title} down`}
									title="Move down"
								>
									↓
								</button>
								<button
									type="button"
									class="remove-btn"
									onclick={() => player.removeFromQueue(i)}
									aria-label={`Remove ${track.title} from queue`}
								>
									<Icon name="close" size={15} />
								</button>
							</div>
						</li>
					{/each}
				</ul>
			{/if}
		{:else}
			<LyricsView onExpandFullscreen={onOpenFullLyrics} />
		{/if}
	</div>
</div>

<style>
	.panel {
		display: flex;
		flex-direction: column;
		height: 100%;
		min-height: 0;
	}
	.panel-header {
		display: flex;
		align-items: center;
		justify-content: space-between;
		gap: var(--space-2);
		padding: var(--space-3) var(--space-4);
		border-bottom: 1px solid var(--divider);
	}
	.tabs {
		display: flex;
		gap: var(--space-1);
		background: var(--bg);
		padding: 3px;
		border-radius: var(--radius-full);
	}
	.tabs button {
		padding: 5px 12px;
		border-radius: var(--radius-full);
		font-size: 0.8rem;
		font-weight: 600;
		color: var(--text-secondary);
		transition: background-color var(--duration-fast), color var(--duration-fast);
	}
	.tabs button.active {
		background: var(--surface-elevated);
		color: var(--text-primary);
	}
	.close-btn {
		width: 32px;
		height: 32px;
		display: grid;
		place-items: center;
		border-radius: var(--radius-full);
		color: var(--text-secondary);
	}
	.close-btn:hover {
		background: var(--surface-overlay);
		color: var(--text-primary);
	}
	.panel-body {
		flex: 1;
		overflow-y: auto;
		padding: var(--space-3);
	}
	.queue-actions {
		display: flex;
		align-items: center;
		justify-content: space-between;
		padding: 0 var(--space-2) var(--space-2);
		font-size: 0.78rem;
		color: var(--text-tertiary);
	}
	.text-btn {
		color: var(--accent);
		font-weight: 600;
	}
	.queue-list {
		list-style: none;
		margin: 0;
		padding: 0;
		display: flex;
		flex-direction: column;
		gap: 4px;
	}
	.queue-item {
		display: grid;
		grid-template-columns: 1fr auto;
		align-items: center;
		gap: var(--space-2);
		padding: 6px;
		border-radius: var(--radius-sm);
	}
	.queue-item:hover {
		background: var(--surface-elevated);
	}
	.queue-item.active {
		background: var(--surface-overlay);
	}
	.queue-select {
		display: flex;
		align-items: center;
		gap: var(--space-2);
		min-width: 0;
		text-align: left;
	}
	.q-meta {
		min-width: 0;
		display: flex;
		flex-direction: column;
	}
	.q-title {
		font-size: 0.85rem;
		font-weight: 600;
		white-space: nowrap;
		overflow: hidden;
		text-overflow: ellipsis;
	}
	.queue-item.active .q-title {
		color: var(--accent);
	}
	.q-artist {
		font-size: 0.76rem;
		color: var(--text-secondary);
		white-space: nowrap;
		overflow: hidden;
		text-overflow: ellipsis;
	}
	.q-actions {
		display: flex;
		align-items: center;
		gap: 2px;
	}
	.order-btn {
		width: 24px;
		height: 24px;
		border-radius: var(--radius-full);
		display: grid;
		place-items: center;
		font-size: 0.72rem;
		color: var(--text-tertiary);
	}
	.order-btn:hover:not(:disabled) {
		color: var(--text-primary);
		background: var(--surface);
	}
	.order-btn:disabled {
		opacity: 0.3;
		cursor: not-allowed;
	}
	.remove-btn {
		width: 28px;
		height: 28px;
		display: grid;
		place-items: center;
		border-radius: var(--radius-full);
		color: var(--text-tertiary);
	}
	.remove-btn:hover {
		color: var(--error);
		background: var(--surface);
	}
	.empty {
		height: 100%;
		min-height: 220px;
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
</style>
