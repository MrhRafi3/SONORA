<script lang="ts">
	import { onlineArtworkClient } from '../api/artwork';
	import Icon from './Icon.svelte';

	interface Props {
		src?: string;
		alt: string;
		artist?: string;
		album?: string;
		size?: 'sm' | 'md' | 'lg' | 'xl';
		active?: boolean;
	}

	let { src, alt, artist, album, size = 'md', active = false }: Props = $props();
	let primaryFailed = $state(false);
	let enrichedSrc = $state<string | null>(null);
	let enrichedFailed = $state(false);
	let lookupStarted = $state(false);

	$effect(() => {
		void src;
		void artist;
		void album;
		primaryFailed = false;
		enrichedSrc = null;
		enrichedFailed = false;
		lookupStarted = false;
	});

	$effect(() => {
		const needsFallback = (!src || primaryFailed) && !lookupStarted && Boolean(artist);
		if (!needsFallback || !artist) return;
		lookupStarted = true;
		let cancelled = false;
		void onlineArtworkClient
			.resolveVerifiedArtwork({ artist, album, title: alt })
			.then((url) => {
				if (!cancelled && url) enrichedSrc = url;
			});
		return () => {
			cancelled = true;
		};
	});

	const effectiveSrc = $derived(
		src && !primaryFailed ? src : enrichedSrc && !enrichedFailed ? enrichedSrc : null
	);

	function handleImgError() {
		if (src && !primaryFailed) {
			primaryFailed = true;
		} else {
			enrichedFailed = true;
		}
	}
</script>

<div class="artwork size-{size}" class:active>
	{#if effectiveSrc}
		<img
			src={effectiveSrc}
			{alt}
			loading="lazy"
			decoding="async"
			onerror={handleImgError}
		/>
	{:else}
		<div class="fallback" aria-hidden="true">
			<Icon name="music" size={size === 'sm' ? 16 : size === 'xl' ? 40 : 22} />
		</div>
	{/if}
</div>

<style>
	.artwork {
		position: relative;
		flex-shrink: 0;
		border-radius: var(--radius-sm);
		overflow: hidden;
		background: var(--surface-elevated);
		border: 1px solid var(--divider);
		aspect-ratio: 1;
	}
	.size-sm {
		width: 44px;
		height: 44px;
	}
	.size-md {
		width: 52px;
		height: 52px;
	}
	.size-lg {
		width: 100%;
		border-radius: var(--radius-md);
	}
	.size-xl {
		width: min(320px, 72vw);
		border-radius: var(--radius-lg);
		box-shadow: 0 20px 48px rgba(0, 0, 0, 0.45);
	}
	.active {
		border-color: var(--accent);
	}
	img {
		width: 100%;
		height: 100%;
		object-fit: cover;
	}
	.fallback {
		width: 100%;
		height: 100%;
		display: grid;
		place-items: center;
		color: var(--text-tertiary);
		background: linear-gradient(135deg, var(--surface-elevated), var(--surface));
	}
</style>
