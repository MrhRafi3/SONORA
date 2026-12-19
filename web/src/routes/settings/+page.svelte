<script lang="ts">
	import type { AccentId, ThemeMode } from '$lib/api/types';
	import { collectionStore } from '$lib/stores/collection.svelte';
	import { getPlayerStore } from '$lib/stores/player.svelte';
	import { preferencesStore } from '$lib/stores/preferences.svelte';

	const player = getPlayerStore();

	const themeModes: Array<{ id: ThemeMode; label: string }> = [
		{ id: 'dark', label: 'Dark Obsidian' },
		{ id: 'light', label: 'Light Porcelain' },
		{ id: 'system', label: 'System' }
	];

	const accents: Array<{ id: AccentId; name: string; swatch: string }> = [
		{ id: 'rose', name: 'Rose Blush', swatch: '#E8C5C9' },
		{ id: 'amber', name: 'Amber Warmth', swatch: '#E59866' },
		{ id: 'copper', name: 'Rose Copper', swatch: '#E07A5F' },
		{ id: 'gold', name: 'Champagne Gold', swatch: '#E5C07B' },
		{ id: 'emerald', name: 'Emerald Velvet', swatch: '#52B788' },
		{ id: 'sapphire', name: 'Sapphire Tube', swatch: '#5DADE2' }
	];
</script>

<svelte:head>
	<title>Settings — SONORA</title>
</svelte:head>

<div class="page">
	<h1>Settings</h1>

	<section class="card">
		<h2>Theme Mode</h2>
		<p class="desc">Choose your preferred surface appearance for SONORA Web.</p>
		<div class="option-row">
			{#each themeModes as mode (mode.id)}
				<button
					type="button"
					class="option-pill"
					class:active={preferencesStore.themeMode === mode.id}
					onclick={() => preferencesStore.setThemeMode(mode.id)}
				>
					{mode.label}
				</button>
			{/each}
		</div>
	</section>

	<section class="card">
		<h2>Accent Palette</h2>
		<p class="desc">All six SONORA signature accents.</p>
		<div class="accent-grid">
			{#each accents as item (item.id)}
				<button
					type="button"
					class="accent-card"
					class:active={preferencesStore.accent === item.id}
					onclick={() => preferencesStore.setAccent(item.id)}
				>
					<span class="swatch" style={`background-color: ${item.swatch}`}></span>
					<span>{item.name}</span>
				</button>
			{/each}
		</div>
	</section>

	<section class="card">
		<h2>Playback Defaults</h2>
		<div class="pref-row">
			<span>Default Volume ({Math.round(preferencesStore.volume * 100)}%)</span>
			<input
				type="range"
				min="0"
				max="1"
				step="0.05"
				value={preferencesStore.volume}
				oninput={(e) => player.setVolume(Number((e.currentTarget as HTMLInputElement).value))}
				aria-label="Default volume"
			/>
		</div>
		<div class="pref-row">
			<span>Shuffle Playback</span>
			<button
				type="button"
				class="option-pill"
				class:active={preferencesStore.shuffle}
				onclick={() => player.toggleShuffle()}
			>
				{preferencesStore.shuffle ? 'On' : 'Off'}
			</button>
		</div>
	</section>

	<section class="card">
		<h2>Browser Storage</h2>
		<p class="desc">
			Likes, playlists, listening history, and theme preferences are stored locally in your
			browser.
		</p>
		<div class="option-row">
			<button type="button" class="danger-btn" onclick={() => collectionStore.clearHistory()}>
				Clear Listening History
			</button>
			<button type="button" class="danger-btn" onclick={() => preferencesStore.reset()}>
				Reset Appearance Defaults
			</button>
		</div>
	</section>

	<section class="card">
		<h2>About SONORA Web</h2>
		<p class="desc">
			SONORA Web v1 by <strong>MRH STUDIO</strong> — Audius &amp; Internet Archive open streaming,
			synchronized LRCLIB lyrics, and native HTML5 audio playback.
		</p>
	</section>
</div>

<style>
	.page {
		max-width: 780px;
		margin: 0 auto;
		display: flex;
		flex-direction: column;
		gap: var(--space-5);
	}
	h1 {
		margin: 0;
		font-size: clamp(1.5rem, 3vw, 2rem);
	}
	h2 {
		margin: 0;
		font-size: 1.05rem;
	}
	.card {
		background: var(--surface);
		border: 1px solid var(--border);
		border-radius: var(--radius-lg);
		padding: var(--space-5);
		display: flex;
		flex-direction: column;
		gap: var(--space-3);
	}
	.desc {
		margin: 0;
		font-size: 0.88rem;
		color: var(--text-secondary);
	}
	.option-row {
		display: flex;
		flex-wrap: wrap;
		gap: var(--space-2);
	}
	.option-pill {
		padding: 8px 16px;
		border-radius: var(--radius-full);
		background: var(--surface-elevated);
		border: 1px solid var(--border);
		font-size: 0.85rem;
		font-weight: 500;
	}
	.option-pill.active {
		background: var(--accent);
		border-color: var(--accent);
		color: var(--accent-contrast);
		font-weight: 600;
	}
	.accent-grid {
		display: grid;
		grid-template-columns: repeat(auto-fill, minmax(165px, 1fr));
		gap: var(--space-2);
	}
	.accent-card {
		display: flex;
		align-items: center;
		gap: var(--space-2);
		padding: 10px 12px;
		border-radius: var(--radius-md);
		background: var(--surface-elevated);
		border: 1px solid var(--border);
		font-size: 0.86rem;
		font-weight: 500;
	}
	.accent-card.active {
		border-color: var(--accent);
		color: var(--accent);
	}
	.swatch {
		width: 16px;
		height: 16px;
		border-radius: 50%;
		flex-shrink: 0;
	}
	.pref-row {
		display: flex;
		align-items: center;
		justify-content: space-between;
		gap: var(--space-4);
		font-size: 0.9rem;
	}
	.pref-row input[type='range'] {
		width: 180px;
		accent-color: var(--accent);
	}
	.danger-btn {
		padding: 8px 16px;
		border-radius: var(--radius-full);
		border: 1px solid var(--border);
		font-size: 0.84rem;
		color: var(--text-secondary);
	}
	.danger-btn:hover {
		border-color: var(--error);
		color: var(--error);
	}
</style>
