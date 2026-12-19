<script lang="ts">
	import { collectionStore } from '../stores/collection.svelte';
	import { getPlayerStore } from '../stores/player.svelte';
	import Artwork from './Artwork.svelte';
	import { formatTime } from './format';
	import Icon from './Icon.svelte';

	interface Props {
		activePanel: 'queue' | 'lyrics' | null;
		onTogglePanel: (mode: 'queue' | 'lyrics') => void;
		onExpand: () => void;
	}

	let { activePanel, onTogglePanel, onExpand }: Props = $props();

	const player = getPlayerStore();
	const track = $derived(player.currentTrack);
	const liked = $derived(track ? collectionStore.isLiked(track.id) : false);

	function handleSeek(event: Event) {
		const target = event.currentTarget as HTMLInputElement;
		player.seek(Number(target.value));
	}

	function handleVolume(event: Event) {
		const target = event.currentTarget as HTMLInputElement;
		player.setVolume(Number(target.value));
	}
</script>

{#if track}
	<aside class="player-bar" aria-label="Audio player">
		{#if player.autoplayBlocked || player.error}
			<div class="alert-banner" role="status">
				<span class="alert-text">
					<Icon name="alert" size={15} />
					{player.error?.message ?? 'Tap Play to resume audio playback.'}
				</span>
				<button
					type="button"
					class="alert-action"
					onclick={() => void player.resumeAfterUserGesture()}
				>
					{player.autoplayBlocked ? 'Resume Audio' : 'Retry'}
				</button>
			</div>
		{/if}

		<div class="bar-inner">
			<div class="track-info">
				<button type="button" class="expand-trigger" onclick={onExpand} aria-label="Open now playing">
					<Artwork
						src={track.artworkUrl}
						alt={track.title}
						artist={track.artist}
						album={track.album}
						size="sm"
						active={player.isPlaying}
					/>
				</button>
				<div class="meta">
					<a
						class="title"
						href={`/track/${track.providerId}/${encodeURIComponent(track.externalId)}`}
					>
						{track.title}
					</a>
					<span class="artist">{track.artist}</span>
				</div>
				<button
					type="button"
					class="icon-btn hide-mobile"
					class:liked
					onclick={() => collectionStore.toggleLike(track)}
					aria-label={liked ? 'Remove from Liked Songs' : 'Add to Liked Songs'}
				>
					<Icon name={liked ? 'heart-filled' : 'heart'} size={17} />
				</button>
			</div>

			<div class="center-controls">
				<div class="buttons">
					<button
						type="button"
						class="icon-btn hide-mobile"
						class:active={player.shuffle}
						onclick={() => player.toggleShuffle()}
						aria-label="Toggle shuffle"
					>
						<Icon name="shuffle" size={16} />
					</button>
					<button
						type="button"
						class="icon-btn hide-mobile"
						onclick={() => void player.previous()}
						aria-label="Previous track"
					>
						<Icon name="prev" size={18} />
					</button>
					<button
						type="button"
						class="play-btn"
						onclick={() => void player.togglePlay()}
						aria-label={player.isPlaying ? 'Pause' : 'Play'}
					>
						<Icon name={player.isPlaying ? 'pause' : 'play'} size={18} />
					</button>
					<button
						type="button"
						class="icon-btn"
						onclick={() => void player.next()}
						aria-label="Next track"
					>
						<Icon name="next" size={18} />
					</button>
					<button
						type="button"
						class="icon-btn hide-mobile"
						class:active={player.repeatMode !== 'off'}
						onclick={() => player.cycleRepeatMode()}
						aria-label={`Repeat mode: ${player.repeatMode}`}
					>
						<Icon name={player.repeatMode === 'one' ? 'repeat-one' : 'repeat'} size={16} />
					</button>
				</div>

				<div class="seek-row hide-mobile">
					<span class="time">{formatTime(player.currentTimeSec)}</span>
					<input
						type="range"
						min="0"
						max={player.durationSec > 0 ? player.durationSec : 1}
						step="0.5"
						value={player.currentTimeSec}
						oninput={handleSeek}
						aria-label="Seek track position"
					/>
					<span class="time">{formatTime(player.durationSec)}</span>
				</div>
			</div>

			<div class="right-controls">
				<button
					type="button"
					class="icon-btn hide-mobile"
					class:active={activePanel === 'lyrics'}
					onclick={() => onTogglePanel('lyrics')}
					aria-label="Toggle lyrics"
					title="Lyrics"
				>
					<Icon name="lyrics" size={17} />
				</button>
				<button
					type="button"
					class="icon-btn hide-mobile"
					class:active={activePanel === 'queue'}
					onclick={() => onTogglePanel('queue')}
					aria-label="Toggle queue"
					title="Queue"
				>
					<Icon name="queue" size={17} />
				</button>
				<div class="volume-wrap hide-tablet">
					<button
						type="button"
						class="icon-btn"
						onclick={() => player.toggleMute()}
						aria-label={player.muted ? 'Unmute' : 'Mute'}
					>
						<Icon name={player.muted || player.volume === 0 ? 'mute' : 'volume'} size={17} />
					</button>
					<input
						type="range"
						min="0"
						max="1"
						step="0.02"
						value={player.muted ? 0 : player.volume}
						oninput={handleVolume}
						aria-label="Volume"
					/>
				</div>
				<button
					type="button"
					class="icon-btn"
					onclick={onExpand}
					aria-label="Expand now playing"
					title="Full player"
				>
					<Icon name="expand" size={17} />
				</button>
			</div>
		</div>

		<div class="mobile-progress" aria-hidden="true">
			<div class="mobile-progress-fill" style={`width: ${player.progress * 100}%`}></div>
		</div>
	</aside>
{/if}

<style>
	.player-bar {
		position: fixed;
		left: 0;
		right: 0;
		bottom: 0;
		z-index: 40;
		background: var(--glass-fill);
		backdrop-filter: blur(18px);
		-webkit-backdrop-filter: blur(18px);
		border-top: 1px solid var(--border);
	}
	.alert-banner {
		display: flex;
		align-items: center;
		justify-content: space-between;
		gap: var(--space-3);
		padding: 6px var(--space-4);
		background: var(--surface-elevated);
		border-bottom: 1px solid var(--border);
		font-size: 0.8rem;
	}
	.alert-text {
		display: inline-flex;
		align-items: center;
		gap: 6px;
		color: var(--warning);
	}
	.alert-action {
		padding: 4px 12px;
		border-radius: var(--radius-full);
		background: var(--accent);
		color: var(--accent-contrast);
		font-weight: 600;
		font-size: 0.75rem;
	}
	.bar-inner {
		height: var(--player-bar-height);
		display: grid;
		grid-template-columns: minmax(180px, 1fr) minmax(260px, 1.4fr) minmax(160px, 1fr);
		align-items: center;
		gap: var(--space-4);
		padding: 0 var(--space-4);
	}
	.track-info {
		display: flex;
		align-items: center;
		gap: var(--space-3);
		min-width: 0;
	}
	.expand-trigger {
		border-radius: var(--radius-sm);
	}
	.meta {
		min-width: 0;
		display: flex;
		flex-direction: column;
	}
	.title {
		font-size: 0.88rem;
		font-weight: 600;
		white-space: nowrap;
		overflow: hidden;
		text-overflow: ellipsis;
	}
	.title:hover {
		color: var(--accent);
	}
	.artist {
		font-size: 0.76rem;
		color: var(--text-secondary);
		white-space: nowrap;
		overflow: hidden;
		text-overflow: ellipsis;
	}
	.center-controls {
		display: flex;
		flex-direction: column;
		align-items: center;
		gap: 4px;
	}
	.buttons {
		display: flex;
		align-items: center;
		gap: var(--space-2);
	}
	.play-btn {
		width: 36px;
		height: 36px;
		border-radius: 50%;
		background: var(--accent);
		color: var(--accent-contrast);
		display: grid;
		place-items: center;
	}
	.seek-row {
		width: 100%;
		max-width: 440px;
		display: flex;
		align-items: center;
		gap: var(--space-2);
	}
	.seek-row input[type='range'],
	.volume-wrap input[type='range'] {
		width: 100%;
		accent-color: var(--accent);
		cursor: pointer;
	}
	.time {
		font-size: 0.72rem;
		font-family: var(--font-mono);
		color: var(--text-tertiary);
		min-width: 34px;
		text-align: center;
	}
	.right-controls {
		display: flex;
		align-items: center;
		justify-content: flex-end;
		gap: var(--space-1);
	}
	.volume-wrap {
		display: flex;
		align-items: center;
		gap: 4px;
		width: 112px;
	}
	.icon-btn {
		width: 32px;
		height: 32px;
		border-radius: var(--radius-full);
		display: grid;
		place-items: center;
		color: var(--text-secondary);
	}
	.icon-btn:hover {
		color: var(--text-primary);
		background: var(--surface-overlay);
	}
	.icon-btn.active,
	.icon-btn.liked {
		color: var(--accent);
	}
	.mobile-progress {
		display: none;
		height: 2px;
		background: var(--divider);
	}
	.mobile-progress-fill {
		height: 100%;
		background: var(--accent);
	}
	@media (max-width: 1023px) {
		.hide-tablet {
			display: none;
		}
	}
	@media (max-width: 767px) {
		.player-bar {
			bottom: var(--mobile-nav-height);
		}
		.bar-inner {
			height: 64px;
			grid-template-columns: 1fr auto auto;
			gap: var(--space-2);
			padding: 0 var(--space-3);
		}
		.hide-mobile {
			display: none;
		}
		.mobile-progress {
			display: block;
		}
	}
</style>
