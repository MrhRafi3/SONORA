<script lang="ts">
	import { onMount } from 'svelte';
	import { unifiedCatalog } from '$lib/api/catalog';
	import { groupPopularArtists, groupRecommendedAlbums } from '$lib/api/feed';
	import type { Track } from '$lib/api/types';
	import Artwork from '$lib/components/Artwork.svelte';
	import Icon from '$lib/components/Icon.svelte';
	import TrackRow from '$lib/components/TrackRow.svelte';
	import { collectionStore } from '$lib/stores/collection.svelte';
	import { getPlayerStore } from '$lib/stores/player.svelte';
	import {
		HOME_FEED_CACHE_STORAGE_KEY,
		readJson,
		sanitizeTrack,
		writeJson
	} from '$lib/stores/storage';

	const GENRES = ['All', 'Electronic', 'Indie', 'Rock', 'Pop', 'Hip-Hop', 'Lo-Fi', 'Jazz'] as const;

	const player = getPlayerStore();

	let selectedGenre = $state<string>('All');
	let trending = $state<Track[]>([]);
	let newReleases = $state<Track[]>([]);
	let loading = $state(true);
	let errorMessage = $state<string | null>(null);
	let loadSeq = 0;

	const allFeedTracks = $derived([...trending, ...newReleases]);
	const recommendedAlbums = $derived(groupRecommendedAlbums(allFeedTracks, 6));
	const popularArtists = $derived(groupPopularArtists(allFeedTracks, 6));

	function hydrateFeedCache(): void {
		const cached = readJson<Record<string, unknown>>(HOME_FEED_CACHE_STORAGE_KEY);
		if (!cached) return;
		const cachedTrending = Array.isArray(cached.trending)
			? cached.trending.map(sanitizeTrack).filter((t): t is Track => t !== null)
			: [];
		const cachedNew = Array.isArray(cached.newReleases)
			? cached.newReleases.map(sanitizeTrack).filter((t): t is Track => t !== null)
			: [];
		if (cachedTrending.length > 0 || cachedNew.length > 0) {
			if (typeof cached.genre === 'string' && GENRES.includes(cached.genre as (typeof GENRES)[number])) {
				selectedGenre = cached.genre;
			}
			trending = cachedTrending;
			newReleases = cachedNew;
			loading = false;
		}
	}

	async function loadFeed(genre: string) {
		const seq = ++loadSeq;
		const hasWarm = trending.length > 0;
		loading = !hasWarm;
		errorMessage = null;
		try {
			const [mainList, newRes] = await Promise.all([
				genre === 'All'
					? unifiedCatalog.getTrendingTracks(20)
					: unifiedCatalog.searchTracks(`${genre} music`, { limit: 16 }).then((r) => r.tracks),
				unifiedCatalog
					.searchTracks(genre === 'All' ? 'new music 2026' : `new ${genre} release`, { limit: 8 })
					.then((r) => r.tracks)
					.catch(() => [] as Track[])
			]);
			if (seq !== loadSeq) return;
			trending = mainList;
			newReleases = newRes.filter((t) => !mainList.some((m) => m.id === t.id));
			if (trending.length > 0 || newReleases.length > 0) {
				writeJson(HOME_FEED_CACHE_STORAGE_KEY, {
					genre,
					trending: trending.slice(0, 16),
					newReleases: newReleases.slice(0, 8),
					cachedAt: Date.now()
				});
			}
		} catch (error) {
			if (seq !== loadSeq) return;
			if (trending.length === 0) {
				errorMessage = error instanceof Error ? error.message : 'Unable to load music feed.';
			}
		} finally {
			if (seq === loadSeq) loading = false;
		}
	}

	function selectGenre(genre: string) {
		if (selectedGenre === genre && trending.length > 0) return;
		selectedGenre = genre;
		trending = [];
		newReleases = [];
		void loadFeed(genre);
	}

	onMount(() => {
		hydrateFeedCache();
		void loadFeed(selectedGenre);
	});
</script>

<svelte:head>
	<title>SONORA — Home</title>
</svelte:head>

<div class="page">
	<header class="page-header">
		<div>
			<h1>Home</h1>
			<p class="subtitle">High-resolution online streaming by MRH STUDIO</p>
		</div>
		<div class="header-actions">
			<a class="search-cta" href="/discover">
				<Icon name="discover" size={16} />
				<span>Discover</span>
			</a>
			<a class="search-cta" href="/search">
				<Icon name="search" size={16} />
				<span>Search</span>
			</a>
		</div>
	</header>

	<div class="genre-row" role="tablist" aria-label="Genre filter">
		{#each GENRES as genre (genre)}
			<button
				type="button"
				role="tab"
				aria-selected={selectedGenre === genre}
				class="chip"
				class:active={selectedGenre === genre}
				onclick={() => selectGenre(genre)}
			>
				{genre}
			</button>
		{/each}
	</div>

	{#if collectionStore.recentlyPlayed.length > 0}
		<section class="section">
			<div class="section-head">
				<h2>Recently Played</h2>
				<a href="/library" class="see-all">View Library</a>
			</div>
			<div class="card-grid">
				{#each collectionStore.recentlyPlayed.slice(0, 6) as track (track.id)}
					<div class="card">
						<button
							type="button"
							class="card-play"
							onclick={() => void player.playTrack(track, collectionStore.recentlyPlayed)}
							aria-label={`Play ${track.title}`}
						>
							<Artwork
								src={track.artworkUrl}
								alt={track.title}
								artist={track.artist}
								album={track.album}
								size="lg"
							/>
							<span class="card-badge" aria-hidden="true">
								<Icon
									name={player.currentTrack?.id === track.id && player.isPlaying ? 'pause' : 'play'}
									size={18}
								/>
							</span>
						</button>
						<a
							class="card-title"
							href={`/track/${track.providerId}/${encodeURIComponent(track.externalId)}`}
						>
							{track.title}
						</a>
						<span class="card-sub">{track.artist}</span>
					</div>
				{/each}
			</div>
		</section>
	{/if}

	<section class="section">
		<div class="section-head">
			<h2>{selectedGenre === 'All' ? 'Trending Now' : `${selectedGenre} Highlights`}</h2>
			{#if trending.length > 0}
				<button
					type="button"
					class="play-all-btn"
					onclick={() => void player.setQueue(trending, 0, true)}
				>
					<Icon name="play" size={14} />
					<span>Play All</span>
				</button>
			{/if}
		</div>

		{#if loading}
			<div class="skeleton-list" aria-busy="true" aria-label="Loading tracks">
				{#each Array(6) as _, i (i)}
					<div class="skeleton-row"></div>
				{/each}
			</div>
		{:else if errorMessage}
			<div class="state-box">
				<Icon name="alert" size={28} />
				<p>{errorMessage}</p>
				<button type="button" class="retry-btn" onclick={() => void loadFeed(selectedGenre)}>
					Try again
				</button>
			</div>
		{:else if trending.length === 0}
			<div class="state-box">
				<Icon name="music" size={28} />
				<p>No tracks available for {selectedGenre} right now.</p>
			</div>
		{:else}
			<div class="track-list">
				{#each trending.slice(0, 12) as track (track.id)}
					<TrackRow {track} queue={trending} />
				{/each}
			</div>
		{/if}
	</section>

	{#if recommendedAlbums.length > 0}
		<section class="section">
			<div class="section-head">
				<h2>Recommended Albums</h2>
				<a href="/discover" class="see-all">Explore All</a>
			</div>
			<div class="card-grid">
				{#each recommendedAlbums as album (album.id)}
					<div class="card">
						<button
							type="button"
							class="card-play"
							onclick={() => void player.setQueue(album.tracks, 0, true)}
							aria-label={`Play album ${album.title}`}
						>
							<Artwork src={album.artworkUrl} alt={album.title} artist={album.artist} size="lg" />
							<span class="card-badge" aria-hidden="true">
								<Icon name="play" size={18} />
							</span>
						</button>
						<span class="card-title">{album.title}</span>
						<span class="card-sub">{album.artist}</span>
					</div>
				{/each}
			</div>
		</section>
	{/if}

	{#if popularArtists.length > 0}
		<section class="section">
			<div class="section-head">
				<h2>Popular Artists</h2>
			</div>
			<div class="artist-chips">
				{#each popularArtists as artist (artist.name)}
					<a class="artist-pill" href={`/search?q=${encodeURIComponent(artist.name)}`}>
						<Artwork src={artist.artworkUrl} alt={artist.name} size="sm" />
						<span>{artist.name}</span>
					</a>
				{/each}
			</div>
		</section>
	{/if}

	{#if newReleases.length > 0}
		<section class="section">
			<div class="section-head">
				<h2>New Releases</h2>
			</div>
			<div class="track-list">
				{#each newReleases as track (track.id)}
					<TrackRow {track} queue={newReleases} />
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
	.header-actions {
		display: flex;
		gap: var(--space-2);
	}
	h1 {
		margin: 0;
		font-size: clamp(1.6rem, 3vw, 2.2rem);
		letter-spacing: -0.02em;
	}
	.subtitle {
		margin: 4px 0 0;
		color: var(--text-secondary);
		font-size: 0.92rem;
	}
	.search-cta {
		display: inline-flex;
		align-items: center;
		gap: var(--space-2);
		padding: 9px 15px;
		border-radius: var(--radius-full);
		background: var(--surface-elevated);
		border: 1px solid var(--border);
		font-size: 0.85rem;
		font-weight: 600;
	}
	.search-cta:hover {
		border-color: var(--accent);
		color: var(--accent);
	}
	.genre-row {
		display: flex;
		gap: var(--space-2);
		overflow-x: auto;
		padding-bottom: 4px;
	}
	.chip {
		flex-shrink: 0;
		padding: 7px 14px;
		border-radius: var(--radius-full);
		background: var(--surface);
		border: 1px solid var(--border);
		font-size: 0.84rem;
		font-weight: 500;
		color: var(--text-secondary);
	}
	.chip.active {
		background: var(--accent);
		border-color: var(--accent);
		color: var(--accent-contrast);
		font-weight: 600;
	}
	.section {
		display: flex;
		flex-direction: column;
		gap: var(--space-3);
	}
	.section-head {
		display: flex;
		align-items: center;
		justify-content: space-between;
		gap: var(--space-3);
	}
	h2 {
		margin: 0;
		font-size: 1.15rem;
	}
	.see-all {
		font-size: 0.84rem;
		font-weight: 600;
		color: var(--accent);
	}
	.play-all-btn {
		display: inline-flex;
		align-items: center;
		gap: 6px;
		padding: 7px 14px;
		border-radius: var(--radius-full);
		background: var(--accent);
		color: var(--accent-contrast);
		font-size: 0.82rem;
		font-weight: 600;
	}
	.card-grid {
		display: grid;
		grid-template-columns: repeat(auto-fill, minmax(150px, 1fr));
		gap: var(--space-4);
	}
	.card {
		display: flex;
		flex-direction: column;
		gap: 6px;
		min-width: 0;
	}
	.card-play {
		position: relative;
		border-radius: var(--radius-md);
	}
	.card-badge {
		position: absolute;
		right: 8px;
		bottom: 8px;
		width: 36px;
		height: 36px;
		border-radius: 50%;
		background: var(--accent);
		color: var(--accent-contrast);
		display: grid;
		place-items: center;
		opacity: 0;
		transition: opacity var(--duration-fast);
		box-shadow: 0 6px 16px rgba(0, 0, 0, 0.35);
	}
	.card-play:hover .card-badge,
	.card-play:focus-visible .card-badge {
		opacity: 1;
	}
	.card-title {
		font-size: 0.88rem;
		font-weight: 600;
		white-space: nowrap;
		overflow: hidden;
		text-overflow: ellipsis;
	}
	.card-title:hover {
		color: var(--accent);
	}
	.card-sub {
		font-size: 0.78rem;
		color: var(--text-secondary);
		white-space: nowrap;
		overflow: hidden;
		text-overflow: ellipsis;
	}
	.artist-chips {
		display: flex;
		flex-wrap: wrap;
		gap: var(--space-2);
	}
	.artist-pill {
		display: inline-flex;
		align-items: center;
		gap: var(--space-2);
		padding: 6px 14px 6px 6px;
		border-radius: var(--radius-full);
		background: var(--surface);
		border: 1px solid var(--border);
		font-size: 0.86rem;
		font-weight: 600;
	}
	.artist-pill:hover {
		border-color: var(--accent);
		color: var(--accent);
	}
	.track-list {
		display: flex;
		flex-direction: column;
		gap: 2px;
	}
	.skeleton-list {
		display: flex;
		flex-direction: column;
		gap: 8px;
	}
	.skeleton-row {
		height: 58px;
		border-radius: var(--radius-md);
		background: linear-gradient(
			90deg,
			var(--surface) 25%,
			var(--surface-elevated) 50%,
			var(--surface) 75%
		);
		background-size: 200% 100%;
		animation: shimmer 1.2s infinite;
	}
	@keyframes shimmer {
		from {
			background-position: 200% 0;
		}
		to {
			background-position: -200% 0;
		}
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
		color: var(--text-secondary);
	}
	.state-box p {
		margin: 0;
	}
	.retry-btn {
		padding: 8px 16px;
		border-radius: var(--radius-full);
		background: var(--accent);
		color: var(--accent-contrast);
		font-weight: 600;
		font-size: 0.85rem;
	}
</style>
