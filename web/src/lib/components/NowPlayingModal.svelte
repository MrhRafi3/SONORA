<script lang="ts">
	import { collectionStore } from '../stores/collection.svelte';
	import { getPlayerStore } from '../stores/player.svelte';
	import Artwork from './Artwork.svelte';
	import { formatProviderLabel, formatTime } from './format';
	import Icon from './Icon.svelte';
	import QueueLyricsPanel from './QueueLyricsPanel.svelte';

	interface Props {
		open: boolean;
		onClose: () => void;
		onOpenFullLyrics?: () => void;
	}

	let { open, onClose, onOpenFullLyrics }: Props = $props();

	const player = getPlayerStore();
	let panelMode = $state<'queue' | 'lyrics'>('lyrics');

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

{#if open && track}
	<div class="modal-backdrop" role="dialog" aria-modal="true" aria-label="Now Playing">
		<div class="modal-shell">
			<header class="modal-header">
				<span class="brand">NOW PLAYING • {formatProviderLabel(track.providerId)}</span>
				<button type="button" class="icon-btn" onclick={onClose} aria-label="Close now playing">
					<Icon name="close" size={20} />
				</button>
			</header>

			<div class="modal-grid">
				<section class="player-column">
					<Artwork
						src={track.artworkUrl}
						alt={track.title}
						artist={track.artist}
						album={track.album}
						size="xl"
					/>

					<div class="track-header">
						<div class="track-text">
							<a
								href={`/track/${track.providerId}/${encodeURIComponent(track.externalId)}`}
								onclick={onClose}
							>
								<h2>{track.title}</h2>
							</a>
							<p>{track.artist}</p>
							{#if track.licenseInfo || track.attributionUrl}
								<div class="attribution">
									{#if track.licenseInfo}
										<span>{track.licenseInfo}</span>
									{/if}
									{#if track.attributionUrl}
										<a href={track.attributionUrl} target="_blank" rel="noopener noreferrer">
											Source <Icon name="external" size={12} />
										</a>
									{/if}
								</div>
							{/if}
						</div>

						<button
							type="button"
							class="icon-btn"
							class:liked
							onclick={() => collectionStore.toggleLike(track)}
							aria-label={liked ? 'Remove from Liked Songs' : 'Add to Liked Songs'}
						>
							<Icon name={liked ? 'heart-filled' : 'heart'} size={22} />
						</button>
					</div>

					<div class="seek-section">
						<input
							type="range"
							min="0"
							max={player.durationSec > 0 ? player.durationSec : 1}
							step="0.5"
							value={player.currentTimeSec}
							oninput={handleSeek}
							aria-label="Seek track position"
						/>
						<div class="time-row">
							<span>{formatTime(player.currentTimeSec)}</span>
							<span>{formatTime(player.durationSec)}</span>
						</div>
					</div>

					<div class="transport">
						<button
							type="button"
							class="icon-btn"
							class:active={player.shuffle}
							onclick={() => player.toggleShuffle()}
							aria-label="Toggle shuffle"
						>
							<Icon name="shuffle" size={19} />
						</button>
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
						<button
							type="button"
							class="icon-btn"
							class:active={player.repeatMode !== 'off'}
							onclick={() => player.cycleRepeatMode()}
							aria-label={`Repeat mode: ${player.repeatMode}`}
						>
							<Icon name={player.repeatMode === 'one' ? 'repeat-one' : 'repeat'} size={19} />
						</button>
					</div>

					<div class="volume-row">
						<button
							type="button"
							class="icon-btn"
							onclick={() => player.toggleMute()}
							aria-label={player.muted ? 'Unmute' : 'Mute'}
						>
							<Icon name={player.muted || player.volume === 0 ? 'mute' : 'volume'} size={18} />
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
				</section>

				<section class="side-column">
					<QueueLyricsPanel
						mode={panelMode}
						onModeChange={(m) => (panelMode = m)}
						{onOpenFullLyrics}
					/>
				</section>
			</div>
		</div>
	</div>
{/if}

<style>
	.modal-backdrop {
		position: fixed;
		inset: 0;
		z-index: 60;
		background: var(--bg);
		display: flex;
		flex-direction: column;
	}
	.modal-shell {
		flex: 1;
		min-height: 0;
		max-width: 1200px;
		width: 100%;
		margin: 0 auto;
		display: flex;
		flex-direction: column;
		padding: var(--space-4);
		gap: var(--space-4);
	}
	.modal-header {
		display: flex;
		align-items: center;
		justify-content: space-between;
	}
	.brand {
		font-size: 0.72rem;
		font-weight: 700;
		letter-spacing: 0.1em;
		color: var(--text-tertiary);
	}
	.modal-grid {
		flex: 1;
		min-height: 0;
		display: grid;
		grid-template-columns: 1fr 1fr;
		gap: var(--space-6);
		align-items: center;
	}
	.player-column {
		display: flex;
		flex-direction: column;
		align-items: center;
		gap: var(--space-4);
		max-width: 440px;
		width: 100%;
		justify-self: center;
	}
	.track-header {
		width: 100%;
		display: flex;
		align-items: flex-start;
		justify-content: space-between;
		gap: var(--space-3);
	}
	.track-text {
		min-width: 0;
	}
	.track-text h2 {
		margin: 0;
		font-size: 1.3rem;
		line-height: 1.25;
	}
	.track-text h2:hover {
		color: var(--accent);
	}
	.track-text p {
		margin: 4px 0 0;
		color: var(--text-secondary);
		font-size: 0.95rem;
	}
	.attribution {
		margin-top: 6px;
		display: flex;
		align-items: center;
		gap: var(--space-2);
		font-size: 0.75rem;
		color: var(--text-tertiary);
	}
	.attribution a {
		display: inline-flex;
		align-items: center;
		gap: 4px;
		color: var(--accent);
	}
	.seek-section {
		width: 100%;
		display: flex;
		flex-direction: column;
		gap: 4px;
	}
	.seek-section input[type='range'],
	.volume-row input[type='range'] {
		width: 100%;
		accent-color: var(--accent);
		cursor: pointer;
	}
	.time-row {
		display: flex;
		justify-content: space-between;
		font-size: 0.75rem;
		font-family: var(--font-mono);
		color: var(--text-tertiary);
	}
	.transport {
		display: flex;
		align-items: center;
		gap: var(--space-4);
	}
	.play-main {
		width: 56px;
		height: 56px;
		border-radius: 50%;
		background: var(--accent);
		color: var(--accent-contrast);
		display: grid;
		place-items: center;
		transition: transform var(--duration-fast) var(--ease-standard);
	}
	.play-main:hover {
		transform: scale(1.05);
	}
	.volume-row {
		width: 100%;
		max-width: 240px;
		display: flex;
		align-items: center;
		gap: var(--space-2);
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
	.icon-btn.active,
	.icon-btn.liked {
		color: var(--accent);
	}
	.side-column {
		height: 100%;
		min-height: 300px;
		max-height: 75vh;
		background: var(--surface);
		border: 1px solid var(--border);
		border-radius: var(--radius-lg);
		overflow: hidden;
	}
	@media (max-width: 899px) {
		.modal-shell {
			overflow-y: auto;
		}
		.modal-grid {
			grid-template-columns: 1fr;
			align-items: start;
		}
		.side-column {
			min-height: 340px;
			max-height: 440px;
		}
	}
</style>
