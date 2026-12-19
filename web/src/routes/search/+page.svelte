<script lang="ts">
	import { goto } from '$app/navigation';
	import { page } from '$app/state';
	import { unifiedCatalog } from '$lib/api/catalog';
	import { groupSearchResults } from '$lib/api/ranking';
	import type { ProviderId, Track } from '$lib/api/types';
	import Icon from '$lib/components/Icon.svelte';
	import TrackRow from '$lib/components/TrackRow.svelte';
	import { collectionStore } from '$lib/stores/collection.svelte';

	type ProviderFilter = 'all' | ProviderId;

	let queryInput = $state('');
	let activeQuery = $state('');
	let providerFilter = $state<ProviderFilter>('all');
	let tracks = $state<Track[]>([]);
	let hasMore = $state(false);
	let currentPage = $state(1);
	let loading = $state(false);
	let loadingMore = $state(false);
	let providerErrors = $state<Partial<Record<ProviderId, string>>>({});
	let searchSeq = 0;

	const grouped = $derived(groupSearchResults(tracks));

	$effect(() => {
		const urlQuery = page.url.searchParams.get('q') ?? '';
		const rawProv = page.url.searchParams.get('provider');
		const urlProvider: ProviderFilter =
			rawProv === 'audius' || rawProv === 'internet_archive' || rawProv === 'youtube_official'
				? rawProv
				: 'all';

		if (urlQuery !== activeQuery || urlProvider !== providerFilter) {
			queryInput = urlQuery;
			activeQuery = urlQuery;
			providerFilter = urlProvider;
			if (urlQuery.trim()) {
				void runSearch(urlQuery, urlProvider, 1, false);
			} else {
				searchSeq += 1;
				loading = false;
				loadingMore = false;
				tracks = [];
				hasMore = false;
				providerErrors = {};
			}
		}
	});

	async function runSearch(
		query: string,
		provider: ProviderFilter,
		pageNum: number,
		append: boolean
	) {
		const trimmed = query.trim();
		if (!trimmed) return;
		const seq = ++searchSeq;
		if (append) loadingMore = true;
		else loading = true;

		try {
			const res = await unifiedCatalog.searchTracks(trimmed, {
				limit: 20,
				page: pageNum,
				providerId: provider === 'all' ? undefined : provider,
				onPartialResult: append
					? undefined
					: (partial) => {
							if (seq !== searchSeq) return;
							tracks = partial.tracks;
						}
			});
			if (seq !== searchSeq) return;
			tracks = append ? mergeUnique(tracks, res.tracks) : res.tracks;
			hasMore = res.hasMore;
			currentPage = pageNum;
			providerErrors = res.providerErrors;
		} finally {
			if (seq === searchSeq) {
				loading = false;
				loadingMore = false;
			}
		}
	}

	function mergeUnique(existing: Track[], incoming: Track[]): Track[] {
		const seen = new Set(existing.map((t) => t.id));
		const next = [...existing];
		for (const item of incoming) {
			if (!seen.has(item.id)) {
				seen.add(item.id);
				next.push(item);
			}
		}
		return next;
	}

	function submitSearch(event?: SubmitEvent) {
		event?.preventDefault();
		const trimmed = queryInput.trim();
		if (!trimmed) return;
		collectionStore.addRecentSearch(trimmed);
		const params = new URLSearchParams();
		params.set('q', trimmed);
		if (providerFilter !== 'all') params.set('provider', providerFilter);
		void goto(`/search?${params.toString()}`, { keepFocus: true, noScroll: true });
	}

	function setFilter(next: ProviderFilter) {
		providerFilter = next;
		const trimmed = queryInput.trim();
		if (!trimmed) return;
		const params = new URLSearchParams();
		params.set('q', trimmed);
		if (next !== 'all') params.set('provider', next);
		void goto(`/search?${params.toString()}`, { keepFocus: true, noScroll: true });
	}

	function pickRecent(term: string) {
		queryInput = term;
		submitSearch();
	}
</script>

<svelte:head>
	<title>{activeQuery ? `${activeQuery} — Search — SONORA` : 'Search — SONORA'}</title>
</svelte:head>

<div class="page">
	<header class="search-header">
		<h1>Search</h1>
		<form class="search-form" onsubmit={submitSearch}>
			<div class="input-wrap">
				<Icon name="search" size={18} />
				<input
					type="search"
					bind:value={queryInput}
					placeholder="Search tracks, artists, live concerts…"
					aria-label="Search tracks and artists"
				/>
			</div>
			<button type="submit" class="submit-btn">Search</button>
		</form>

		<div class="filter-row" role="tablist" aria-label="Provider filter">
			<button
				type="button"
				role="tab"
				aria-selected={providerFilter === 'all'}
				class="chip"
				class:active={providerFilter === 'all'}
				onclick={() => setFilter('all')}
			>
				All Providers
			</button>
			<button
				type="button"
				role="tab"
				aria-selected={providerFilter === 'audius'}
				class="chip"
				class:active={providerFilter === 'audius'}
				onclick={() => setFilter('audius')}
			>
				Audius
			</button>
			<button
				type="button"
				role="tab"
				aria-selected={providerFilter === 'internet_archive'}
				class="chip"
				class:active={providerFilter === 'internet_archive'}
				onclick={() => setFilter('internet_archive')}
			>
				Archive.org
			</button>
			<button
				type="button"
				role="tab"
				aria-selected={providerFilter === 'youtube_official'}
				class="chip"
				class:active={providerFilter === 'youtube_official'}
				onclick={() => setFilter('youtube_official')}
			>
				YouTube
			</button>
		</div>
	</header>

	{#if Object.keys(providerErrors).length > 0}
		<div class="warning-banner" role="status">
			<Icon name="alert" size={16} />
			<span>
				Some providers had issues:
				{Object.entries(providerErrors)
					.map(
						([k, v]) =>
							`${k === 'audius' ? 'Audius' : k === 'youtube_official' ? 'YouTube' : 'Archive.org'}: ${v}`
					)
					.join(' • ')}
			</span>
		</div>
	{/if}

	{#if !activeQuery.trim()}
		{#if collectionStore.recentSearches.length > 0}
			<section class="recent-section">
				<div class="recent-head">
					<h2>Recent Searches</h2>
					<button
						type="button"
						class="clear-btn"
						onclick={() => collectionStore.clearRecentSearches()}
					>
						Clear
					</button>
				</div>
				<div class="recent-chips">
					{#each collectionStore.recentSearches as term (term)}
						<button type="button" class="recent-chip" onclick={() => pickRecent(term)}>
							{term}
						</button>
					{/each}
				</div>
			</section>
		{:else}
			<div class="state-box">
				<Icon name="search" size={30} />
				<p>Search Audius and Internet Archive</p>
				<span>Find independent artists, Creative Commons releases, and live recordings.</span>
			</div>
		{/if}
	{:else if loading && tracks.length === 0}
		<div class="state-box" aria-busy="true">
			<p>Searching for “{activeQuery}”…</p>
		</div>
	{:else if tracks.length === 0}
		<div class="state-box">
			<Icon name="music" size={30} />
			<p>No results for “{activeQuery}”</p>
			<span>Try a different keyword or switch providers.</span>
		</div>
	{:else}
		<section class="results">
			{#if grouped.original.length > 0}
				<div class="result-group">
					<h2 class="group-heading">Top Matches</h2>
					{#each grouped.original as track (track.id)}
						<TrackRow {track} queue={tracks} />
					{/each}
				</div>
			{/if}

			{#if grouped.remixesAndCovers.length > 0}
				<div class="result-group">
					<h2 class="group-heading">Remixes &amp; Covers</h2>
					{#each grouped.remixesAndCovers as track (track.id)}
						<TrackRow {track} queue={tracks} />
					{/each}
				</div>
			{/if}

			{#if grouped.liveAndAlternate.length > 0}
				<div class="result-group">
					<h2 class="group-heading">Live &amp; Alternate Versions</h2>
					{#each grouped.liveAndAlternate as track (track.id)}
						<TrackRow {track} queue={tracks} />
					{/each}
				</div>
			{/if}

			{#if hasMore}
				<div class="load-more-wrap">
					<button
						type="button"
						class="load-more-btn"
						disabled={loadingMore}
						onclick={() => void runSearch(activeQuery, providerFilter, currentPage + 1, true)}
					>
						{loadingMore ? 'Loading…' : 'Load more'}
					</button>
				</div>
			{/if}
		</section>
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
	h1 {
		margin: 0 0 var(--space-3);
		font-size: clamp(1.5rem, 3vw, 2rem);
	}
	.search-form {
		display: flex;
		gap: var(--space-2);
	}
	.input-wrap {
		flex: 1;
		display: flex;
		align-items: center;
		gap: var(--space-2);
		padding: 0 var(--space-3);
		border-radius: var(--radius-md);
		background: var(--surface);
		border: 1px solid var(--border);
		color: var(--text-secondary);
	}
	.input-wrap:focus-within {
		border-color: var(--accent);
	}
	.input-wrap input {
		width: 100%;
		padding: 11px 0;
		border: none;
		background: transparent;
		color: var(--text-primary);
		outline: none;
	}
	.submit-btn {
		padding: 0 var(--space-5);
		border-radius: var(--radius-md);
		background: var(--accent);
		color: var(--accent-contrast);
		font-weight: 600;
	}
	.filter-row {
		display: flex;
		gap: var(--space-2);
		margin-top: var(--space-3);
		flex-wrap: wrap;
	}
	.chip {
		padding: 6px 14px;
		border-radius: var(--radius-full);
		background: var(--surface);
		border: 1px solid var(--border);
		font-size: 0.83rem;
		color: var(--text-secondary);
	}
	.chip.active {
		background: var(--accent);
		border-color: var(--accent);
		color: var(--accent-contrast);
		font-weight: 600;
	}
	.warning-banner {
		display: flex;
		align-items: center;
		gap: var(--space-2);
		padding: var(--space-3) var(--space-4);
		border-radius: var(--radius-md);
		background: var(--surface-elevated);
		border: 1px solid var(--warning);
		color: var(--warning);
		font-size: 0.84rem;
	}
	.recent-head {
		display: flex;
		justify-content: space-between;
		align-items: center;
		margin-bottom: var(--space-3);
	}
	.recent-head h2 {
		margin: 0;
		font-size: 1.05rem;
	}
	.clear-btn {
		font-size: 0.82rem;
		color: var(--accent);
		font-weight: 600;
	}
	.recent-chips {
		display: flex;
		flex-wrap: wrap;
		gap: var(--space-2);
	}
	.recent-chip {
		padding: 7px 14px;
		border-radius: var(--radius-full);
		background: var(--surface);
		border: 1px solid var(--border);
		font-size: 0.85rem;
	}
	.recent-chip:hover {
		border-color: var(--accent);
	}
	.results {
		display: flex;
		flex-direction: column;
		gap: var(--space-5);
	}
	.result-group {
		display: flex;
		flex-direction: column;
		gap: 2px;
	}
	.group-heading {
		margin: 0 0 var(--space-2);
		font-size: 0.92rem;
		font-weight: 700;
		letter-spacing: 0.03em;
		color: var(--text-secondary);
		text-transform: uppercase;
	}
	.load-more-wrap {
		display: flex;
		justify-content: center;
		padding-top: var(--space-4);
	}
	.load-more-btn {
		padding: 9px 20px;
		border-radius: var(--radius-full);
		background: var(--surface-elevated);
		border: 1px solid var(--border);
		font-weight: 600;
		font-size: 0.86rem;
	}
	.load-more-btn:hover:not(:disabled) {
		border-color: var(--accent);
		color: var(--accent);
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
</style>
