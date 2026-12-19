<script lang="ts">
	import type { Snippet } from 'svelte';
	import { page } from '$app/state';
	import { getPlayerStore } from '../stores/player.svelte';
	import Icon, { type IconName } from './Icon.svelte';
	import FullScreenLyricsModal from './FullScreenLyricsModal.svelte';
	import NowPlayingModal from './NowPlayingModal.svelte';
	import PlayerBar from './PlayerBar.svelte';
	import QueueLyricsPanel from './QueueLyricsPanel.svelte';
	import YouTubePlayerDock from './YouTubePlayerDock.svelte';

	interface Props {
		children: Snippet;
	}

	let { children }: Props = $props();

	const player = getPlayerStore();

	let activePanel = $state<'queue' | 'lyrics' | null>(null);
	let nowPlayingOpen = $state(false);
	let fullLyricsOpen = $state(false);

	const navItems: Array<{ href: string; label: string; icon: IconName }> = [
		{ href: '/', label: 'Home', icon: 'home' },
		{ href: '/discover', label: 'Discover', icon: 'discover' },
		{ href: '/search', label: 'Search', icon: 'search' },
		{ href: '/library', label: 'Library', icon: 'library' },
		{ href: '/settings', label: 'Settings', icon: 'settings' }
	];

	function isNavActive(href: string): boolean {
		const path = page.url.pathname;
		if (href === '/') return path === '/';
		return path === href || path.startsWith(`${href}/`);
	}

	function togglePanel(mode: 'queue' | 'lyrics') {
		activePanel = activePanel === mode ? null : mode;
	}

	function handleKeydown(event: KeyboardEvent) {
		const target = event.target as HTMLElement | null;
		if (
			target &&
			(target.tagName === 'INPUT' ||
				target.tagName === 'TEXTAREA' ||
				target.tagName === 'SELECT' ||
				target.isContentEditable)
		) {
			return;
		}

		if (event.key === 'Escape') {
			if (fullLyricsOpen) {
				fullLyricsOpen = false;
			} else if (nowPlayingOpen) {
				nowPlayingOpen = false;
			} else if (activePanel) {
				activePanel = null;
			}
			return;
		}

		if (!player.hasTrack) return;

		if (event.code === 'Space') {
			event.preventDefault();
			void player.togglePlay();
		} else if (event.key === 'ArrowRight') {
			event.preventDefault();
			player.seek(player.currentTimeSec + 5);
		} else if (event.key === 'ArrowLeft') {
			event.preventDefault();
			player.seek(Math.max(0, player.currentTimeSec - 5));
		} else if (event.key.toLowerCase() === 'm') {
			player.toggleMute();
		}
	}
</script>

<svelte:window onkeydown={handleKeydown} />

<div class="app-shell" class:has-player={player.hasTrack} class:has-panel={activePanel !== null}>
	<aside class="sidebar" aria-label="Primary navigation">
		<a class="brand" href="/">
			<img src="/icons/Icon-192.png" alt="SONORA" width="28" height="28" />
			<div class="brand-text">
				<span class="brand-name">SONORA</span>
				<span class="brand-sub">MRH STUDIO</span>
			</div>
		</a>

		<nav class="nav-list">
			{#each navItems as item (item.href)}
				<a
					href={item.href}
					class="nav-link"
					class:active={isNavActive(item.href)}
					aria-current={isNavActive(item.href) ? 'page' : undefined}
				>
					<Icon name={item.icon} size={19} />
					<span>{item.label}</span>
				</a>
			{/each}
		</nav>
	</aside>

	<main class="main-content">
		{@render children()}
	</main>

	{#if activePanel}
		<aside class="side-drawer" aria-label={activePanel === 'queue' ? 'Queue' : 'Lyrics'}>
			<QueueLyricsPanel
				mode={activePanel}
				onModeChange={(m) => (activePanel = m)}
				onClose={() => (activePanel = null)}
				onOpenFullLyrics={() => (fullLyricsOpen = true)}
			/>
		</aside>
	{/if}

	<PlayerBar
		{activePanel}
		onTogglePanel={togglePanel}
		onExpand={() => (nowPlayingOpen = true)}
	/>

	<nav class="mobile-nav" aria-label="Mobile navigation">
		{#each navItems as item (item.href)}
			<a
				href={item.href}
				class="mobile-link"
				class:active={isNavActive(item.href)}
				aria-current={isNavActive(item.href) ? 'page' : undefined}
			>
				<Icon name={item.icon} size={20} />
				<span>{item.label}</span>
			</a>
		{/each}
	</nav>

	<NowPlayingModal
		open={nowPlayingOpen}
		onClose={() => (nowPlayingOpen = false)}
		onOpenFullLyrics={() => {
			nowPlayingOpen = false;
			fullLyricsOpen = true;
		}}
	/>

	<FullScreenLyricsModal open={fullLyricsOpen} onClose={() => (fullLyricsOpen = false)} />

	<YouTubePlayerDock />
</div>

<style>
	.app-shell {
		min-height: 100vh;
		display: grid;
		grid-template-columns: var(--sidebar-width) 1fr;
	}
	.app-shell.has-panel {
		grid-template-columns: var(--sidebar-width) 1fr 340px;
	}
	.sidebar {
		position: sticky;
		top: 0;
		height: 100vh;
		padding: var(--space-5) var(--space-3);
		background: var(--bg-elevated);
		border-right: 1px solid var(--divider);
		display: flex;
		flex-direction: column;
		gap: var(--space-6);
	}
	.brand {
		display: flex;
		align-items: center;
		gap: var(--space-3);
		padding: 0 var(--space-2);
	}
	.brand img {
		border-radius: var(--radius-sm);
	}
	.brand-text {
		display: flex;
		flex-direction: column;
		line-height: 1.15;
	}
	.brand-name {
		font-weight: 700;
		font-size: 1rem;
		letter-spacing: 0.06em;
	}
	.brand-sub {
		font-size: 0.65rem;
		color: var(--text-tertiary);
		letter-spacing: 0.08em;
	}
	.nav-list {
		display: flex;
		flex-direction: column;
		gap: 4px;
	}
	.nav-link {
		display: flex;
		align-items: center;
		gap: var(--space-3);
		padding: 10px 12px;
		border-radius: var(--radius-md);
		color: var(--text-secondary);
		font-weight: 500;
		font-size: 0.94rem;
		transition: background-color var(--duration-fast), color var(--duration-fast);
	}
	.nav-link:hover {
		background: var(--surface);
		color: var(--text-primary);
	}
	.nav-link.active {
		background: var(--surface-elevated);
		color: var(--accent);
		font-weight: 600;
	}
	.main-content {
		min-width: 0;
		padding: var(--space-6) var(--space-6) var(--space-10);
	}
	.app-shell.has-player .main-content {
		padding-bottom: calc(var(--player-bar-height) + 40px);
	}
	.side-drawer {
		position: sticky;
		top: 0;
		height: 100vh;
		border-left: 1px solid var(--divider);
		background: var(--bg-elevated);
	}
	.app-shell.has-player .side-drawer {
		height: calc(100vh - var(--player-bar-height));
	}
	.mobile-nav {
		display: none;
	}

	@media (max-width: 1023px) {
		.app-shell {
			grid-template-columns: 72px 1fr;
		}
		.app-shell.has-panel {
			grid-template-columns: 72px 1fr;
		}
		.brand-text,
		.nav-link span {
			display: none;
		}
		.nav-link {
			justify-content: center;
			padding: 12px;
		}
		.side-drawer {
			position: fixed;
			right: 0;
			top: 0;
			bottom: var(--player-bar-height);
			width: min(360px, 92vw);
			height: auto;
			z-index: 45;
			box-shadow: -12px 0 32px rgba(0, 0, 0, 0.35);
		}
	}

	@media (max-width: 767px) {
		.app-shell,
		.app-shell.has-panel {
			grid-template-columns: 1fr;
		}
		.sidebar {
			display: none;
		}
		.main-content {
			padding: var(--space-4) var(--space-4) calc(var(--mobile-nav-height) + 28px);
		}
		.app-shell.has-player .main-content {
			padding-bottom: calc(var(--mobile-nav-height) + 92px);
		}
		.mobile-nav {
			position: fixed;
			left: 0;
			right: 0;
			bottom: 0;
			height: var(--mobile-nav-height);
			z-index: 42;
			background: var(--bg-elevated);
			border-top: 1px solid var(--divider);
			display: grid;
			grid-template-columns: repeat(5, 1fr);
		}
		.mobile-link {
			display: flex;
			flex-direction: column;
			align-items: center;
			justify-content: center;
			gap: 3px;
			font-size: 0.7rem;
			color: var(--text-secondary);
		}
		.mobile-link.active {
			color: var(--accent);
			font-weight: 600;
		}
	}
</style>
