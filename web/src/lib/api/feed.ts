import type { Track } from './types';

export interface AlbumSummary {
	id: string;
	title: string;
	artist: string;
	artworkUrl?: string;
	tracks: Track[];
}

export interface ArtistSummary {
	name: string;
	artworkUrl?: string;
	tracks: Track[];
}

export function groupRecommendedAlbums(tracks: readonly Track[], limit = 8): AlbumSummary[] {
	const map = new Map<string, Track[]>();
	for (const t of tracks) {
		const album = t.album.trim();
		const key =
			!album || album.toLowerCase() === 'single'
				? `${t.artist.toLowerCase()}::${t.title.toLowerCase()}`
				: `${t.artist.toLowerCase()}::${album.toLowerCase()}`;
		const list = map.get(key) ?? [];
		list.push(t);
		map.set(key, list);
	}

	const albums: AlbumSummary[] = [];
	for (const [key, list] of map.entries()) {
		if (albums.length >= limit) break;
		const first = list[0];
		const title =
			first.album.trim() && first.album.trim().toLowerCase() !== 'single'
				? first.album.trim()
				: first.title;
		const artworkUrl = list.find((t) => t.artworkUrl)?.artworkUrl;
		albums.push({
			id: `alb_${key.replace(/[^a-z0-9]+/g, '_').slice(0, 48)}`,
			title,
			artist: first.artist,
			artworkUrl,
			tracks: list
		});
	}
	return albums;
}

export function groupPopularArtists(tracks: readonly Track[], limit = 8): ArtistSummary[] {
	const map = new Map<string, Track[]>();
	for (const t of tracks) {
		const primaryArtist = t.artist.split(/[,&•]/)[0]?.trim();
		if (!primaryArtist) continue;
		const list = map.get(primaryArtist) ?? [];
		list.push(t);
		map.set(primaryArtist, list);
	}

	const artists: ArtistSummary[] = [];
	for (const [name, list] of map.entries()) {
		if (artists.length >= limit) break;
		const artworkUrl = list.find((t) => t.artworkUrl)?.artworkUrl;
		artists.push({ name, artworkUrl, tracks: list });
	}
	return artists;
}
