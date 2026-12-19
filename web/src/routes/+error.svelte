<script lang="ts">
	import { page } from '$app/state';
	import Icon from '$lib/components/Icon.svelte';
</script>

<svelte:head>
	<title>{page.status} — SONORA</title>
</svelte:head>

<div class="error-page" role="alert">
	<Icon name="alert" size={32} />
	<h1>{page.status === 404 ? 'Page not found' : `Error ${page.status}`}</h1>
	<p>{page.error?.message ?? 'The requested page could not be loaded.'}</p>
	<a class="home-link" href="/">Back to Home</a>
</div>

<style>
	.error-page {
		max-width: 520px;
		margin: var(--space-10) auto;
		padding: var(--space-8);
		border-radius: var(--radius-lg);
		border: 1px solid var(--border);
		background: var(--surface);
		display: grid;
		justify-items: center;
		text-align: center;
		gap: var(--space-3);
	}
	h1 {
		margin: 0;
		font-size: 1.4rem;
	}
	p {
		margin: 0;
		color: var(--text-secondary);
	}
	.home-link {
		margin-top: var(--space-2);
		padding: 9px 18px;
		border-radius: var(--radius-full);
		background: var(--accent);
		color: var(--accent-contrast);
		font-weight: 600;
		font-size: 0.88rem;
	}
</style>
