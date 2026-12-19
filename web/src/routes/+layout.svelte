<script lang="ts">
	import '$lib/styles/tokens.css';
	import '$lib/styles/global.css';
	import AppShell from '$lib/components/AppShell.svelte';
	import '$lib/stores/preferences.svelte';

	let { children } = $props();
</script>

<AppShell>
	{@render children()}
</AppShell>
