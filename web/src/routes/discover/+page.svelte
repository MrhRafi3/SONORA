<script lang="ts">
	import { onMount } from 'svelte';
	import { unifiedCatalog } from '$lib/api/catalog';
	import {
		groupPopularArtists,
		groupRecommendedAlbums,
		type AlbumSummary,
		type ArtistSummary
	} from '$lib/api/feed';
	import type { Track } from '$lib/api/types';
	import Artwork from '$lib/components/Artwork.svelte';
	import Icon from '$lib/components/Icon.svelte';
	import { collectionStore } from '$lib/stores/collection.svelte';
	import { getPlayerStore } from '$lib/stores/player.svelte';

	const CATEGORIES = [
		{ name: 'Pop', color: '#6b4249' },
		{ name: 'Rock', color: '#5c423b' },
		{ name: 'Electronic', color: '#3e5663' },
		{ name: 'Hip-Hop', color: '#4f465c' },
		{ name: 'Indie', color: '#5d6242' },
		{ name: 'Jazz', color: '#5e4e39' },
		{ name: 'Classical', color: '#4b4252' },
		{ name: 'Ambient', color: '#394457' },
		{ name: 'Lo-Fi', color: '#3d524a' }
	] as const;

	const player = getPlayerStore();

	let feedTracks = $state<Track[]>([]);
	let loading = $state(true);
	let radioStarting = $state(false);

	const albums = $derived<AlbumSummary[]>(groupRecommendedAlbums(feedTracks, 8));
	const artists = $derived<ArtistSummary[]>(groupPopularArtists(feedTracks, 8));

	onMount(async () => {
		try {
			feedTracks = await unifiedCatalog.getTrendingTracks(20);
		} finally {
			loading = false;
		}
	});

	async function startRadio() {
		radioStarting = true;
		try {
			const seeds =
				collectionStore.recentlyPlayed.length > 0 ? collectionStore.recentlyPlayed : feedTracks;
			if (seeds.length > 0) {
				player.setShuffle(true);
				await player.setQueue(seeds, 0, true);
			} else {
				const res = await unifiedCatalog.searchTracks('indie electronic chill', { limit: 20 });
				if (res.tracks.length > 0) {
					player.setShuffle(true);
					await player.setQueue(res.tracks, 0, true);
				}
			}
		} finally {
			radioStarting = false;
		}
	}
</script>

<svelte:head>
	<title>Discover — SONORA</title>
</svelte:head>

<div class="page">
	<header class="page-header">
		<div>
			<h1>Discover</h1>
			<p class="subtitle">Browse genres, recommended albums, and open-catalog artists</p>
		</div>
		<button type="button" class="radio-btn" disabled={radioStarting} onclick={() => void startRadio()}>
			<Icon name="shuffle" size={16} />
			<span>{radioStarting ? 'Starting Radio…' : 'Start Radio'}</span>
		</button>
	</header>

	<section class="section">
		<h2>Browse Categories</h2>
		<div class="category-grid">
			{#each CATEGORIES as cat (cat.name)}
				<a
					class="cat-card"
					href={`/category/${encodeURIComponent(cat.name)}`}
					style={`background: linear-gradient(135deg, ${cat.color}, rgba(28,30,34,0.92));`}
				>
					<span>{cat.name}</span>
				</a>
			{/each}
		</div>
	</section>

	{#if !loading && albums.length > 0}
		<section class="section">
			<h2>Recommended Albums</h2>
			<div class="shelf-grid">
				{#each albums as album (album.id)}
					{@const saved = collectionStore.isAlbumSaved(album.id)}
					<div class="album-card">
						<button
							type="button"
							class="art-btn"
							onclick={() => void player.setQueue(album.tracks, 0, true)}
							aria-label={`Play ${album.title}`}
						>
							<Artwork src={album.artworkUrl} alt={album.title} artist={album.artist} size="lg" />
						</button>
						<div class="card-foot">
							<div class="card-meta">
								<span class="card-title">{album.title}</span>
								<span class="card-sub">{album.artist}</span>
							</div>
							<button
								type="button"
								class="mini-btn"
								class:active={saved}
								onclick={() => collectionStore.toggleSaveAlbum(album)}
								aria-label={saved ? `Unsave ${album.title}` : `Save ${album.title}`}
								title={saved ? 'Remove from Saved Albums' : 'Save Album'}
							>
								<Icon name={saved ? 'heart-filled' : 'heart'} size={15} />
							</button>
						</div>
					</div>
				{/each}
			</div>
		</section>
	{/if}

	{#if !loading && artists.length > 0}
		<section class="section">
			<h2>Popular Artists</h2>
			<div class="artist-grid">
				{#each artists as artist (artist.name)}
					{@const followed = collectionStore.isArtistFollowed(artist.name)}
					<div class="artist-card">
						<a href={`/search?q=${encodeURIComponent(artist.name)}`} class="artist-link">
							<Artwork src={artist.artworkUrl} alt={artist.name} size="md" />
							<span class="artist-name">{artist.name}</span>
						</a>
						<button
							type="button"
							class="follow-btn"
							class:active={followed}
							onclick={() =>
								collectionStore.toggleFollowArtist({
									name: artist.name,
									artworkUrl: artist.artworkUrl
								})}
						>
							{followed ? 'Following' : 'Follow'}
						</button>
					</div>
				{/each}
			</div>
		</section>
	{/if}
</div>

<style>
	.page {
		max-width: 1120px;
		margin: 0 auto;
		display: flex;
		flex-direction: column;
		gap: var(--space-6);
	}
	.page-header {
		display: flex;
		align-items: flex-end;
		justify-content: space-between;
		gap: var(--space-4);
		flex-wrap: wrap;
	}
	h1 {
		margin: 0;
		font-size: clamp(1.6rem, 3vw, 2.2rem);
	}
	h2 {
		margin: 0;
		font-size: 1.15rem;
	}
	.subtitle {
		margin: 4px 0 0;
		color: var(--text-secondary);
		font-size: 0.92rem;
	}
	.radio-btn {
		display: inline-flex;
		align-items: center;
		gap: 8px;
		padding: 9px 18px;
		border-radius: var(--radius-full);
		background: var(--accent);
		color: var(--accent-contrast);
		font-weight: 600;
		font-size: 0.86rem;
	}
	.section {
		display: flex;
		flex-direction: column;
		gap: var(--space-3);
	}
	.category-grid {
		display: grid;
		grid-template-columns: repeat(auto-fill, minmax(175px, 1fr));
		gap: var(--space-3);
	}
	.cat-card {
		height: 82px;
		padding: var(--space-4);
		border-radius: var(--radius-lg);
		border: 1px solid rgba(255, 255, 255, 0.1);
		display: flex;
		align-items: flex-end;
		font-weight: 700;
		font-size: 1.02rem;
		color: #fff;
		transition: transform var(--duration-fast) var(--ease-standard);
	}
	.cat-card:hover {
		transform: translateY(-2px);
	}
	.shelf-grid {
		display: grid;
		grid-template-columns: repeat(auto-fill, minmax(156px, 1fr));
		gap: var(--space-4);
	}
	.album-card {
		display: flex;
		flex-direction: column;
		gap: 8px;
		min-width: 0;
	}
	.art-btn {
		border-radius: var(--radius-md);
	}
	.card-foot {
		display: flex;
		align-items: flex-start;
		justify-content: space-between;
		gap: 6px;
	}
	.card-meta {
		min-width: 0;
		display: flex;
		flex-direction: column;
	}
	.card-title {
		font-size: 0.88rem;
		font-weight: 600;
		white-space: nowrap;
		overflow: hidden;
		text-overflow: ellipsis;
	}
	.card-sub {
		font-size: 0.78rem;
		color: var(--text-secondary);
		white-space: nowrap;
		overflow: hidden;
		text-overflow: ellipsis;
	}
	.mini-btn {
		width: 28px;
		height: 28px;
		border-radius: 50%;
		display: grid;
		place-items: center;
		color: var(--text-secondary);
		flex-shrink: 0;
	}
	.mini-btn.active {
		color: var(--accent);
	}
	.artist-grid {
		display: grid;
		grid-template-columns: repeat(auto-fill, minmax(220px, 1fr));
		gap: var(--space-3);
	}
	.artist-card {
		display: flex;
		align-items: center;
		justify-content: space-between;
		gap: var(--space-2);
		padding: 10px;
		border-radius: var(--radius-md);
		background: var(--surface);
		border: 1px solid var(--border);
	}
	.artist-link {
		display: flex;
		align-items: center;
		gap: var(--space-3);
		min-width: 0;
	}
	.artist-name {
		font-weight: 600;
		font-size: 0.9rem;
		white-space: nowrap;
		overflow: hidden;
		text-overflow: ellipsis;
	}
	.follow-btn {
		padding: 5px 12px;
		border-radius: var(--radius-full);
		border: 1px solid var(--border);
		font-size: 0.76rem;
		font-weight: 600;
		color: var(--text-secondary);
		flex-shrink: 0;
	}
	.follow-btn.active {
		background: var(--accent);
		border-color: var(--accent);
		color: var(--accent-contrast);
	}
</style>
