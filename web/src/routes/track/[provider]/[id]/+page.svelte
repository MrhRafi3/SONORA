<script lang="ts">
	import { page } from '$app/state';
	import { unifiedCatalog } from '$lib/api/catalog';
	import { lrclibClient } from '$lib/api/lyrics';
	import type { ProviderId, Track, TrackLyrics } from '$lib/api/types';
	import Artwork from '$lib/components/Artwork.svelte';
	import { formatDurationMs, formatProviderLabel } from '$lib/components/format';
	import Icon from '$lib/components/Icon.svelte';
	import { collectionStore } from '$lib/stores/collection.svelte';
	import { getPlayerStore } from '$lib/stores/player.svelte';

	const player = getPlayerStore();

	let track = $state<Track | null>(null);
	let lyrics = $state<TrackLyrics | null>(null);
	let loading = $state(true);
	let errorMessage = $state<string | null>(null);
	let loadSeq = 0;

	const providerParam = $derived(page.params.provider ?? '');
	const idParam = $derived(page.params.id ? decodeURIComponent(page.params.id) : '');
	const isCurrent = $derived(track ? player.currentTrack?.id === track.id : false);
	const isCurrentPlaying = $derived(isCurrent && player.isPlaying);
	const liked = $derived(track ? collectionStore.isLiked(track.id) : false);

	$effect(() => {
		const provider = providerParam;
		const externalId = idParam;
		void loadTrack(provider, externalId);
	});

	async function loadTrack(provider: string, externalId: string) {
		const seq = ++loadSeq;
		loading = true;
		errorMessage = null;
		track = null;
		lyrics = null;

		if (
			provider !== 'audius' &&
			provider !== 'internet_archive' &&
			provider !== 'youtube_official'
		) {
			errorMessage = `Unsupported provider "${provider}".`;
			loading = false;
			return;
		}

		try {
			const fetched = await unifiedCatalog.getTrackById(provider as ProviderId, externalId);
			if (seq !== loadSeq) return;
			if (!fetched) {
				errorMessage = 'Track not found or unavailable for streaming.';
				return;
			}
			track = fetched;
			const fetchedLyrics = await lrclibClient.getBestLyrics(fetched.id, {
				title: fetched.title,
				artist: fetched.artist,
				album: fetched.album,
				durationSec: fetched.durationMs > 0 ? Math.round(fetched.durationMs / 1000) : undefined
			});
			if (seq !== loadSeq) return;
			lyrics = fetchedLyrics;
		} catch (error) {
			if (seq !== loadSeq) return;
			errorMessage = error instanceof Error ? error.message : 'Unable to load track.';
		} finally {
			if (seq === loadSeq) loading = false;
		}
	}

	function handlePlayToggle() {
		if (!track) return;
		if (isCurrent) {
			void player.togglePlay();
		} else {
			void player.playTrack(track);
		}
	}
</script>

<svelte:head>
	<title>{track ? `${track.title} — ${track.artist} — SONORA` : 'Track — SONORA'}</title>
</svelte:head>

<div class="page">
	{#if loading}
		<div class="state-box" aria-busy="true">
			<p>Loading track…</p>
		</div>
	{:else if errorMessage || !track}
		<div class="state-box">
			<Icon name="alert" size={28} />
			<p>{errorMessage ?? 'Track unavailable.'}</p>
			<a class="back-link" href="/">Back to Home</a>
		</div>
	{:else}
		<section class="hero">
			<Artwork src={track.artworkUrl} alt={track.title} size="xl" />
			<div class="hero-meta">
				<span class="badge">{formatProviderLabel(track.providerId)} • {track.audioFormat}</span>
				<h1>{track.title}</h1>
				<p class="artist">{track.artist}</p>
				<div class="specs">
					<span>{track.album}</span>
					{#if track.durationMs > 0}
						<span>• {formatDurationMs(track.durationMs)}</span>
					{/if}
					{#if track.licenseInfo}
						<span>• {track.licenseInfo}</span>
					{/if}
				</div>

				<div class="actions">
					<button type="button" class="play-btn" onclick={handlePlayToggle}>
						<Icon name={isCurrentPlaying ? 'pause' : 'play'} size={17} />
						<span>{isCurrentPlaying ? 'Pause' : 'Play'}</span>
					</button>
					<button type="button" class="secondary-btn" onclick={() => player.enqueue(track!)}>
						<Icon name="plus" size={16} />
						<span>Queue</span>
					</button>
					<button
						type="button"
						class="secondary-btn"
						class:liked
						onclick={() => collectionStore.toggleLike(track!)}
					>
						<Icon name={liked ? 'heart-filled' : 'heart'} size={16} />
						<span>{liked ? 'Liked' : 'Like'}</span>
					</button>
					{#if track.attributionUrl}
						<a
							class="secondary-btn"
							href={track.attributionUrl}
							target="_blank"
							rel="noopener noreferrer"
						>
							<Icon name="external" size={15} />
							<span>Original Source</span>
						</a>
					{/if}
				</div>
			</div>
		</section>

		<section class="lyrics-section">
			<h2>Lyrics</h2>
			{#if !lyrics || lyrics.lines.length === 0}
				<p class="muted">No lyrics available for this track.</p>
			{:else}
				<div class="lyrics-box">
					{#each lyrics.lines as line, i (i)}
						<p>{line.text || '♪'}</p>
					{/each}
				</div>
			{/if}
		</section>
	{/if}
</div>

<style>
	.page {
		max-width: 960px;
		margin: 0 auto;
		display: flex;
		flex-direction: column;
		gap: var(--space-6);
	}
	.hero {
		display: grid;
		grid-template-columns: auto 1fr;
		gap: var(--space-6);
		align-items: end;
	}
	.hero-meta {
		min-width: 0;
		display: flex;
		flex-direction: column;
		gap: var(--space-2);
	}
	.badge {
		align-self: flex-start;
		padding: 4px 10px;
		border-radius: var(--radius-full);
		background: var(--surface-elevated);
		border: 1px solid var(--border);
		font-size: 0.72rem;
		font-weight: 700;
		letter-spacing: 0.06em;
		color: var(--accent);
	}
	h1 {
		margin: 0;
		font-size: clamp(1.5rem, 3.5vw, 2.4rem);
		line-height: 1.15;
	}
	.artist {
		margin: 0;
		font-size: 1.08rem;
		color: var(--text-secondary);
		font-weight: 500;
	}
	.specs {
		display: flex;
		flex-wrap: wrap;
		gap: 6px;
		font-size: 0.84rem;
		color: var(--text-tertiary);
	}
	.actions {
		display: flex;
		flex-wrap: wrap;
		gap: var(--space-2);
		margin-top: var(--space-3);
	}
	.play-btn {
		display: inline-flex;
		align-items: center;
		gap: 8px;
		padding: 10px 22px;
		border-radius: var(--radius-full);
		background: var(--accent);
		color: var(--accent-contrast);
		font-weight: 600;
	}
	.secondary-btn {
		display: inline-flex;
		align-items: center;
		gap: 6px;
		padding: 10px 16px;
		border-radius: var(--radius-full);
		background: var(--surface);
		border: 1px solid var(--border);
		font-size: 0.88rem;
		font-weight: 500;
	}
	.secondary-btn:hover {
		border-color: var(--accent);
	}
	.secondary-btn.liked {
		color: var(--accent);
		border-color: var(--accent);
	}
	.lyrics-section {
		background: var(--surface);
		border: 1px solid var(--border);
		border-radius: var(--radius-lg);
		padding: var(--space-5);
	}
	.lyrics-section h2 {
		margin: 0 0 var(--space-3);
		font-size: 1.1rem;
	}
	.lyrics-box {
		display: flex;
		flex-direction: column;
		gap: var(--space-2);
		line-height: 1.6;
		color: var(--text-secondary);
	}
	.lyrics-box p,
	.muted {
		margin: 0;
	}
	.muted {
		color: var(--text-tertiary);
	}
	.state-box {
		padding: var(--space-8);
		border-radius: var(--radius-lg);
		border: 1px solid var(--border);
		background: var(--surface);
		display: grid;
		justify-items: center;
		text-align: center;
		gap: var(--space-3);
	}
	.back-link {
		padding: 8px 16px;
		border-radius: var(--radius-full);
		background: var(--accent);
		color: var(--accent-contrast);
		font-weight: 600;
		font-size: 0.86rem;
	}
	@media (max-width: 767px) {
		.hero {
			grid-template-columns: 1fr;
			justify-items: center;
			text-align: center;
		}
		.badge {
			align-self: center;
		}
		.specs,
		.actions {
			justify-content: center;
		}
	}
</style>
