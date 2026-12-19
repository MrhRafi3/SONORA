<script lang="ts">
	import { page } from '$app/state';
	import { unifiedCatalog } from '$lib/api/catalog';
	import type { Track } from '$lib/api/types';
	import Icon from '$lib/components/Icon.svelte';
	import TrackRow from '$lib/components/TrackRow.svelte';
	import { getPlayerStore } from '$lib/stores/player.svelte';

	const player = getPlayerStore();

	const categoryName = $derived(decodeURIComponent(page.params.name ?? 'Music'));

	let tracks = $state<Track[]>([]);
	let loading = $state(true);
	let errorMessage = $state<string | null>(null);
	let loadSeq = 0;

	$effect(() => {
		const cat = categoryName;
		void loadCategory(cat);
	});

	async function loadCategory(name: string) {
		const seq = ++loadSeq;
		loading = true;
		errorMessage = null;
		try {
			const res = await unifiedCatalog.searchTracks(`${name} music`, { limit: 24 });
			if (seq !== loadSeq) return;
			tracks = res.tracks;
		} catch (error) {
			if (seq !== loadSeq) return;
			errorMessage = error instanceof Error ? error.message : 'Unable to load category.';
		} finally {
			if (seq === loadSeq) loading = false;
		}
	}
</script>

<svelte:head>
	<title>{categoryName} — Discover — SONORA</title>
</svelte:head>

<div class="page">
	<header class="head">
		<div>
			<a class="back" href="/discover">← Discover</a>
			<h1>{categoryName}</h1>
		</div>
		{#if tracks.length > 0}
			<button
				type="button"
				class="play-all"
				onclick={() => void player.setQueue(tracks, 0, true)}
			>
				<Icon name="play" size={14} />
				<span>Play All</span>
			</button>
		{/if}
	</header>

	{#if loading}
		<div class="state-box" aria-busy="true">
			<p>Loading {categoryName} tracks…</p>
		</div>
	{:else if errorMessage}
		<div class="state-box">
			<Icon name="alert" size={26} />
			<p>{errorMessage}</p>
			<button type="button" class="play-all" onclick={() => void loadCategory(categoryName)}>
				Retry
			</button>
		</div>
	{:else if tracks.length === 0}
		<div class="state-box">
			<Icon name="music" size={26} />
			<p>No tracks found for {categoryName}.</p>
		</div>
	{:else}
		<div class="track-list">
			{#each tracks as track (track.id)}
				<TrackRow {track} queue={tracks} />
			{/each}
		</div>
	{/if}
</div>

<style>
	.page {
		max-width: 1000px;
		margin: 0 auto;
		display: flex;
		flex-direction: column;
		gap: var(--space-5);
	}
	.head {
		display: flex;
		align-items: flex-end;
		justify-content: space-between;
		gap: var(--space-3);
	}
	.back {
		font-size: 0.84rem;
		color: var(--accent);
		font-weight: 600;
	}
	h1 {
		margin: 4px 0 0;
		font-size: clamp(1.6rem, 3vw, 2.2rem);
	}
	.play-all {
		display: inline-flex;
		align-items: center;
		gap: 6px;
		padding: 8px 16px;
		border-radius: var(--radius-full);
		background: var(--accent);
		color: var(--accent-contrast);
		font-weight: 600;
		font-size: 0.85rem;
	}
	.track-list {
		display: flex;
		flex-direction: column;
		gap: 2px;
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
	.state-box p {
		margin: 0;
	}
</style>
