<script lang="ts">
	import type { Track } from '$lib/api/types';
	import Artwork from '$lib/components/Artwork.svelte';
	import Icon from '$lib/components/Icon.svelte';
	import TrackRow from '$lib/components/TrackRow.svelte';
	import { collectionStore } from '$lib/stores/collection.svelte';
	import { getPlayerStore } from '$lib/stores/player.svelte';

	type LibraryTab = 'liked' | 'playlists' | 'albums' | 'artists' | 'history';
	type SortMode = 'recent' | 'title' | 'artist';

	const player = getPlayerStore();

	let activeTab = $state<LibraryTab>('liked');
	let filterQuery = $state('');
	let sortMode = $state<SortMode>('recent');
	let newPlaylistName = $state('');
	let selectedPlaylistId = $state<string | null>(null);
	let trackForPlaylist = $state<Track | null>(null);
	let renamingPlaylistId = $state<string | null>(null);
	let renameInput = $state('');

	const selectedPlaylist = $derived(
		selectedPlaylistId ? collectionStore.getPlaylist(selectedPlaylistId) : undefined
	);

	function filterAndSortTracks(list: readonly Track[]): Track[] {
		const q = filterQuery.trim().toLowerCase();
		let out = q
			? list.filter(
					(t) =>
						t.title.toLowerCase().includes(q) ||
						t.artist.toLowerCase().includes(q) ||
						t.album.toLowerCase().includes(q)
				)
			: [...list];
		if (sortMode === 'title') {
			out = [...out].sort((a, b) => a.title.localeCompare(b.title));
		} else if (sortMode === 'artist') {
			out = [...out].sort((a, b) => a.artist.localeCompare(b.artist));
		}
		return out;
	}

	const filteredLiked = $derived(filterAndSortTracks(collectionStore.likedSongs));
	const filteredHistory = $derived(filterAndSortTracks(collectionStore.recentlyPlayed));

	function startRename(id: string, currentName: string) {
		renamingPlaylistId = id;
		renameInput = currentName;
	}

	function submitRename(event: SubmitEvent, id: string) {
		event.preventDefault();
		if (renameInput.trim()) {
			collectionStore.renamePlaylist(id, renameInput);
		}
		renamingPlaylistId = null;
	}

	function handleCreatePlaylist(event: SubmitEvent) {
		event.preventDefault();
		const created = collectionStore.createPlaylist(newPlaylistName);
		if (created) {
			newPlaylistName = '';
			selectedPlaylistId = created.id;
		}
	}

	function assignToPlaylist(playlistId: string) {
		if (!trackForPlaylist) return;
		collectionStore.addTrackToPlaylist(playlistId, trackForPlaylist);
		trackForPlaylist = null;
	}
</script>

<svelte:head>
	<title>Library — SONORA</title>
</svelte:head>

<div class="page">
	<header class="page-header">
		<div>
			<h1>Library</h1>
			<p class="subtitle">
				{collectionStore.likedSongs.length} liked • {collectionStore.playlists.length} playlists •
				{collectionStore.totalPlays} total plays
			</p>
		</div>
	</header>

	<div class="tabs" role="tablist" aria-label="Library sections">
		<button
			type="button"
			role="tab"
			aria-selected={activeTab === 'liked'}
			class:active={activeTab === 'liked'}
			onclick={() => (activeTab = 'liked')}
		>
			Liked Songs ({collectionStore.likedSongs.length})
		</button>
		<button
			type="button"
			role="tab"
			aria-selected={activeTab === 'playlists'}
			class:active={activeTab === 'playlists'}
			onclick={() => (activeTab = 'playlists')}
		>
			Playlists ({collectionStore.playlists.length})
		</button>
		<button
			type="button"
			role="tab"
			aria-selected={activeTab === 'albums'}
			class:active={activeTab === 'albums'}
			onclick={() => (activeTab = 'albums')}
		>
			Albums ({collectionStore.savedAlbums.length})
		</button>
		<button
			type="button"
			role="tab"
			aria-selected={activeTab === 'artists'}
			class:active={activeTab === 'artists'}
			onclick={() => (activeTab = 'artists')}
		>
			Artists ({collectionStore.followedArtists.length})
		</button>
		<button
			type="button"
			role="tab"
			aria-selected={activeTab === 'history'}
			class:active={activeTab === 'history'}
			onclick={() => (activeTab = 'history')}
		>
			History ({collectionStore.recentlyPlayed.length})
		</button>
	</div>

	{#if activeTab === 'liked' || activeTab === 'history'}
		<div class="filter-bar">
			<input
				type="search"
				bind:value={filterQuery}
				placeholder="Filter library tracks…"
				aria-label="Filter library tracks"
			/>
			<select bind:value={sortMode} aria-label="Sort tracks">
				<option value="recent">Recently Added</option>
				<option value="title">Title (A–Z)</option>
				<option value="artist">Artist (A–Z)</option>
			</select>
		</div>
	{/if}

	{#if activeTab === 'liked'}
		{#if collectionStore.likedSongs.length === 0}
			<div class="state-box">
				<Icon name="heart" size={28} />
				<p>No liked songs yet</p>
				<span>Tap the heart icon on any track to save it here.</span>
			</div>
		{:else}
			<div class="section-bar">
				<button
					type="button"
					class="primary-btn"
					onclick={() => void player.setQueue(collectionStore.likedSongs, 0, true)}
				>
					<Icon name="play" size={14} />
					<span>Play Liked</span>
				</button>
			</div>
			<div class="track-list">
				{#each filteredLiked as track (track.id)}
					<TrackRow
						{track}
						queue={filteredLiked}
						onAddToPlaylist={(t) => (trackForPlaylist = t)}
					/>
				{/each}
			</div>
		{/if}
	{:else if activeTab === 'playlists'}
		<form class="create-form" onsubmit={handleCreatePlaylist}>
			<input
				type="text"
				bind:value={newPlaylistName}
				placeholder="New playlist name…"
				aria-label="New playlist name"
			/>
			<button type="submit" class="primary-btn">Create</button>
		</form>

		{#if collectionStore.playlists.length === 0}
			<div class="state-box">
				<Icon name="playlist" size={28} />
				<p>No playlists yet</p>
				<span>Create a playlist above and add tracks from Liked Songs or History.</span>
			</div>
		{:else}
			<div class="playlist-layout">
				<div class="playlist-list">
					{#each collectionStore.playlists as pl (pl.id)}
						<div class="pl-card" class:selected={selectedPlaylistId === pl.id}>
							<button
								type="button"
								class="pl-select"
								onclick={() => {
									selectedPlaylistId = pl.id;
									renamingPlaylistId = null;
								}}
							>
								<Artwork src={pl.tracks[0]?.artworkUrl} alt={pl.name} size="sm" />
								<div class="pl-meta">
									<span class="pl-name">{pl.name}</span>
									<span class="pl-count">{pl.tracks.length} tracks</span>
								</div>
							</button>
							<button
								type="button"
								class="icon-btn"
								onclick={() => {
									if (selectedPlaylistId === pl.id) selectedPlaylistId = null;
									collectionStore.deletePlaylist(pl.id);
								}}
								aria-label={`Delete playlist ${pl.name}`}
							>
								<Icon name="trash" size={16} />
							</button>
						</div>
					{/each}
				</div>

				<div class="playlist-detail">
					{#if selectedPlaylist}
						<div class="detail-head">
							{#if renamingPlaylistId === selectedPlaylist.id}
								<form
									class="rename-form"
									onsubmit={(e) => submitRename(e, selectedPlaylist.id)}
								>
									<input
										type="text"
										bind:value={renameInput}
										aria-label="Playlist name"
									/>
									<button type="submit" class="primary-btn">Save</button>
									<button
										type="button"
										class="ghost-btn"
										onclick={() => (renamingPlaylistId = null)}
									>
										Cancel
									</button>
								</form>
							{:else}
								<div>
									<h2>{selectedPlaylist.name}</h2>
									<p class="subtitle">{selectedPlaylist.tracks.length} tracks</p>
								</div>
								<div class="detail-actions">
									<button
										type="button"
										class="ghost-btn"
										onclick={() => startRename(selectedPlaylist.id, selectedPlaylist.name)}
									>
										Rename
									</button>
									{#if selectedPlaylist.tracks.length > 0}
										<button
											type="button"
											class="primary-btn"
											onclick={() => void player.setQueue(selectedPlaylist.tracks, 0, true)}
										>
											<Icon name="play" size={14} />
											<span>Play</span>
										</button>
									{/if}
								</div>
							{/if}
						</div>

						{#if selectedPlaylist.tracks.length === 0}
							<div class="state-box">
								<p>This playlist is empty</p>
								<span>Use the playlist button on any track in Liked Songs or History to add it.</span>
							</div>
						{:else}
							<div class="track-list">
								{#each selectedPlaylist.tracks as track, i (track.id)}
									<div class="playlist-track-wrap">
										<div class="reorder-btns">
											<button
												type="button"
												class="mini-order"
												disabled={i === 0}
												onclick={() =>
													collectionStore.reorderPlaylistTrack(selectedPlaylist.id, i, i - 1)}
												aria-label={`Move ${track.title} up`}
											>
												↑
											</button>
											<button
												type="button"
												class="mini-order"
												disabled={i === selectedPlaylist.tracks.length - 1}
												onclick={() =>
													collectionStore.reorderPlaylistTrack(selectedPlaylist.id, i, i + 1)}
												aria-label={`Move ${track.title} down`}
											>
												↓
											</button>
										</div>
										<div class="playlist-track-main">
											<TrackRow
												{track}
												queue={selectedPlaylist.tracks}
												removeLabel="Remove from playlist"
												onRemove={(t) =>
													collectionStore.removeTrackFromPlaylist(selectedPlaylist.id, t.id)}
											/>
										</div>
									</div>
								{/each}
							</div>
						{/if}
					{:else}
						<div class="state-box">
							<p>Select a playlist</p>
							<span>Choose a playlist on the left to view or play its tracks.</span>
						</div>
					{/if}
				</div>
			</div>
		{/if}
	{:else if activeTab === 'albums'}
		{#if collectionStore.savedAlbums.length === 0}
			<div class="state-box">
				<Icon name="music" size={28} />
				<p>No saved albums yet</p>
				<span>Save albums from Discover to see them here.</span>
			</div>
		{:else}
			<div class="saved-grid">
				{#each collectionStore.savedAlbums as album (album.id)}
					<div class="saved-card">
						<button
							type="button"
							class="saved-art"
							onclick={() => void player.setQueue(album.tracks, 0, true)}
							aria-label={`Play ${album.title}`}
						>
							<Artwork src={album.artworkUrl} alt={album.title} artist={album.artist} size="lg" />
						</button>
						<div class="saved-foot">
							<div class="pl-meta">
								<span class="pl-name">{album.title}</span>
								<span class="pl-count">{album.artist}</span>
							</div>
							<button
								type="button"
								class="icon-btn"
								onclick={() => collectionStore.toggleSaveAlbum(album)}
								aria-label={`Remove ${album.title}`}
							>
								<Icon name="trash" size={15} />
							</button>
						</div>
					</div>
				{/each}
			</div>
		{/if}
	{:else if activeTab === 'artists'}
		{#if collectionStore.followedArtists.length === 0}
			<div class="state-box">
				<Icon name="music" size={28} />
				<p>No followed artists yet</p>
				<span>Follow artists on Discover to build your roster.</span>
			</div>
		{:else}
			<div class="artist-list">
				{#each collectionStore.followedArtists as artist (artist.id)}
					<div class="artist-row">
						<a href={`/search?q=${encodeURIComponent(artist.name)}`} class="pl-select">
							<Artwork src={artist.artworkUrl} alt={artist.name} size="sm" />
							<span class="pl-name">{artist.name}</span>
						</a>
						<button
							type="button"
							class="ghost-btn"
							onclick={() => collectionStore.toggleFollowArtist({ name: artist.name })}
						>
							Unfollow
						</button>
					</div>
				{/each}
			</div>
		{/if}
	{:else if collectionStore.recentlyPlayed.length === 0}
		<div class="state-box">
			<Icon name="music" size={28} />
			<p>No listening history yet</p>
			<span>Tracks you play will appear here automatically.</span>
		</div>
	{:else}
		<div class="section-bar">
			<button
				type="button"
				class="primary-btn"
				onclick={() => void player.setQueue(collectionStore.recentlyPlayed, 0, true)}
			>
				<Icon name="play" size={14} />
				<span>Play Recent</span>
			</button>
			<button type="button" class="ghost-btn" onclick={() => collectionStore.clearHistory()}>
				Clear History
			</button>
		</div>
		<div class="track-list">
			{#each filteredHistory as track (track.id)}
				<TrackRow
					{track}
					queue={filteredHistory}
					onAddToPlaylist={(t) => (trackForPlaylist = t)}
				/>
			{/each}
		</div>
	{/if}
</div>

{#if trackForPlaylist}
	<div class="picker-backdrop" role="dialog" aria-modal="true" aria-label="Add to playlist">
		<div class="picker-card">
			<div class="picker-head">
				<h3>Add “{trackForPlaylist.title}” to playlist</h3>
				<button
					type="button"
					class="icon-btn"
					onclick={() => (trackForPlaylist = null)}
					aria-label="Close"
				>
					<Icon name="close" size={18} />
				</button>
			</div>
			{#if collectionStore.playlists.length === 0}
				<p class="subtitle">Create a playlist first in the Playlists tab.</p>
			{:else}
				<div class="picker-list">
					{#each collectionStore.playlists as pl (pl.id)}
						<button type="button" class="picker-item" onclick={() => assignToPlaylist(pl.id)}>
							<span>{pl.name}</span>
							<span class="pl-count">{pl.tracks.length} tracks</span>
						</button>
					{/each}
				</div>
			{/if}
		</div>
	</div>
{/if}

<style>
	.page {
		max-width: 1080px;
		margin: 0 auto;
		display: flex;
		flex-direction: column;
		gap: var(--space-5);
	}
	h1,
	h2,
	h3 {
		margin: 0;
	}
	.subtitle {
		margin: 4px 0 0;
		color: var(--text-secondary);
		font-size: 0.88rem;
	}
	.tabs {
		display: flex;
		gap: var(--space-2);
		flex-wrap: wrap;
	}
	.tabs button {
		padding: 8px 16px;
		border-radius: var(--radius-full);
		background: var(--surface);
		border: 1px solid var(--border);
		font-size: 0.85rem;
		font-weight: 500;
		color: var(--text-secondary);
	}
	.tabs button.active {
		background: var(--accent);
		border-color: var(--accent);
		color: var(--accent-contrast);
		font-weight: 600;
	}
	.filter-bar {
		display: flex;
		gap: var(--space-2);
		flex-wrap: wrap;
	}
	.filter-bar input,
	.filter-bar select {
		padding: 8px 12px;
		border-radius: var(--radius-md);
		background: var(--surface);
		border: 1px solid var(--border);
		font-size: 0.85rem;
		outline: none;
	}
	.filter-bar input {
		flex: 1;
		min-width: 180px;
	}
	.playlist-track-wrap {
		display: grid;
		grid-template-columns: auto 1fr;
		align-items: center;
		gap: 4px;
	}
	.playlist-track-main {
		min-width: 0;
	}
	.reorder-btns {
		display: flex;
		flex-direction: column;
		gap: 2px;
	}
	.mini-order {
		width: 22px;
		height: 20px;
		border-radius: 4px;
		font-size: 0.7rem;
		color: var(--text-tertiary);
		display: grid;
		place-items: center;
	}
	.mini-order:hover:not(:disabled) {
		background: var(--surface-overlay);
		color: var(--text-primary);
	}
	.mini-order:disabled {
		opacity: 0.3;
	}
	.saved-grid {
		display: grid;
		grid-template-columns: repeat(auto-fill, minmax(156px, 1fr));
		gap: var(--space-4);
	}
	.saved-card {
		display: flex;
		flex-direction: column;
		gap: 6px;
	}
	.saved-art {
		border-radius: var(--radius-md);
	}
	.saved-foot {
		display: flex;
		align-items: center;
		justify-content: space-between;
		gap: 6px;
	}
	.artist-list {
		display: flex;
		flex-direction: column;
		gap: var(--space-2);
	}
	.artist-row {
		display: flex;
		align-items: center;
		justify-content: space-between;
		padding: 10px 12px;
		border-radius: var(--radius-md);
		background: var(--surface);
		border: 1px solid var(--border);
	}
	.section-bar {
		display: flex;
		align-items: center;
		gap: var(--space-3);
	}
	.primary-btn {
		display: inline-flex;
		align-items: center;
		gap: 6px;
		padding: 8px 16px;
		border-radius: var(--radius-full);
		background: var(--accent);
		color: var(--accent-contrast);
		font-size: 0.85rem;
		font-weight: 600;
	}
	.ghost-btn {
		padding: 8px 16px;
		border-radius: var(--radius-full);
		border: 1px solid var(--border);
		font-size: 0.85rem;
		color: var(--text-secondary);
	}
	.ghost-btn:hover {
		border-color: var(--error);
		color: var(--error);
	}
	.create-form {
		display: flex;
		gap: var(--space-2);
		max-width: 460px;
	}
	.create-form input {
		flex: 1;
		padding: 9px 14px;
		border-radius: var(--radius-full);
		background: var(--surface);
		border: 1px solid var(--border);
		outline: none;
	}
	.create-form input:focus {
		border-color: var(--accent);
	}
	.playlist-layout {
		display: grid;
		grid-template-columns: 280px 1fr;
		gap: var(--space-5);
		align-items: start;
	}
	.playlist-list {
		display: flex;
		flex-direction: column;
		gap: var(--space-2);
	}
	.pl-card {
		display: grid;
		grid-template-columns: 1fr auto;
		align-items: center;
		gap: var(--space-2);
		padding: 8px;
		border-radius: var(--radius-md);
		background: var(--surface);
		border: 1px solid var(--border);
	}
	.pl-card.selected {
		border-color: var(--accent);
		background: var(--surface-elevated);
	}
	.pl-select {
		display: flex;
		align-items: center;
		gap: var(--space-2);
		min-width: 0;
		text-align: left;
	}
	.pl-meta {
		min-width: 0;
		display: flex;
		flex-direction: column;
	}
	.pl-name {
		font-weight: 600;
		font-size: 0.88rem;
		white-space: nowrap;
		overflow: hidden;
		text-overflow: ellipsis;
	}
	.pl-count {
		font-size: 0.76rem;
		color: var(--text-tertiary);
	}
	.detail-head {
		display: flex;
		align-items: center;
		justify-content: space-between;
		gap: var(--space-3);
		margin-bottom: var(--space-3);
		flex-wrap: wrap;
	}
	.detail-actions,
	.rename-form {
		display: flex;
		align-items: center;
		gap: var(--space-2);
		flex-wrap: wrap;
	}
	.rename-form input {
		padding: 7px 12px;
		border-radius: var(--radius-full);
		background: var(--surface);
		border: 1px solid var(--border);
		outline: none;
	}
	.rename-form input:focus {
		border-color: var(--accent);
	}
	.track-list {
		display: flex;
		flex-direction: column;
		gap: 2px;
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
		color: var(--error);
		background: var(--surface-overlay);
	}
	.state-box {
		padding: var(--space-8);
		border-radius: var(--radius-lg);
		border: 1px solid var(--border);
		background: var(--surface);
		display: grid;
		justify-items: center;
		text-align: center;
		gap: var(--space-2);
		color: var(--text-secondary);
	}
	.state-box p {
		margin: 0;
		font-weight: 600;
		color: var(--text-primary);
	}
	.state-box span {
		font-size: 0.85rem;
	}
	.picker-backdrop {
		position: fixed;
		inset: 0;
		z-index: 70;
		background: rgba(0, 0, 0, 0.55);
		display: grid;
		place-items: center;
		padding: var(--space-4);
	}
	.picker-card {
		width: min(400px, 100%);
		background: var(--surface-elevated);
		border: 1px solid var(--border);
		border-radius: var(--radius-lg);
		padding: var(--space-4);
		display: flex;
		flex-direction: column;
		gap: var(--space-3);
	}
	.picker-head {
		display: flex;
		justify-content: space-between;
		align-items: center;
		gap: var(--space-2);
	}
	.picker-list {
		display: flex;
		flex-direction: column;
		gap: 6px;
	}
	.picker-item {
		display: flex;
		justify-content: space-between;
		align-items: center;
		padding: 10px 12px;
		border-radius: var(--radius-md);
		background: var(--surface);
		border: 1px solid var(--border);
	}
	.picker-item:hover {
		border-color: var(--accent);
	}
	@media (max-width: 767px) {
		.playlist-layout {
			grid-template-columns: 1fr;
		}
	}
</style>
