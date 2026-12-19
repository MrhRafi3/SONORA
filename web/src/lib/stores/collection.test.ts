import { describe, expect, it } from 'vitest';
import type { Track } from '../api/types';
import { createCollectionStore } from './collection.svelte';
import { COLLECTION_STORAGE_KEY, type StorageLike } from './storage';

class MemoryStorage implements StorageLike {
	private data = new Map<string, string>();
	getItem(key: string) {
		return this.data.get(key) ?? null;
	}
	setItem(key: string, value: string) {
		this.data.set(key, value);
	}
	removeItem(key: string) {
		this.data.delete(key);
	}
}

function makeTrack(id: string, artist = 'Artist'): Track {
	return {
		id: `remote:audius:${id}`,
		providerId: 'audius',
		externalId: id,
		title: `Track ${id}`,
		artist,
		album: 'Album',
		durationMs: 180_000,
		artworkUrl: `https://cdn.example/${id}.jpg`,
		audioFormat: 'MP3',
		sampleRate: '44.1 kHz',
		bitDepth: '320 kbps'
	};
}

describe('collectionStore', () => {
	it('persists likes, history, playlists, and recent searches across reload', () => {
		const storage = new MemoryStorage();
		let tick = 1_000_000;
		const store1 = createCollectionStore({ storage, now: () => (tick += 1000) });

		const t1 = makeTrack('1', 'Luna');
		const t2 = makeTrack('2', 'Sol');

		expect(store1.toggleLike(t1)).toBe(true);
		expect(store1.isLiked(t1.id)).toBe(true);

		store1.recordPlay(t1);
		store1.recordPlay(t2);
		store1.recordPlay(t1);

		expect(store1.recentlyPlayed.map((t) => t.id)).toEqual([t1.id, t2.id]);
		expect(store1.listeningHistory).toHaveLength(3);
		expect(store1.totalPlays).toBe(3);
		expect(store1.artistPlayCounts).toEqual({ Luna: 2, Sol: 1 });

		const pl = store1.createPlaylist('Late Night', 'Ambient mixes');
		expect(pl).not.toBeNull();
		store1.addTrackToPlaylist(pl!.id, t1);
		store1.addRecentSearch('Ambient');
		store1.addRecentSearch('ambient');

		// Reload from storage
		const store2 = createCollectionStore({ storage });
		expect(store2.isLiked(t1.id)).toBe(true);
		expect(store2.recentlyPlayed.map((t) => t.id)).toEqual([t1.id, t2.id]);
		expect(store2.playlists).toHaveLength(1);
		expect(store2.playlists[0].tracks).toHaveLength(1);
		expect(store2.recentSearches).toEqual(['ambient']);
		expect(store2.totalPlays).toBe(3);

		// Saved albums, followed artists, and playlist reordering
		store2.addTrackToPlaylist(pl!.id, t2);
		store2.reorderPlaylistTrack(pl!.id, 1, 0);
		expect(store2.getPlaylist(pl!.id)?.tracks.map((t) => t.id)).toEqual([t2.id, t1.id]);

		expect(
			store2.toggleSaveAlbum({
				id: 'alb_1',
				title: 'Dreamscapes',
				artist: 'Luna',
				tracks: [t1]
			})
		).toBe(true);
		expect(store2.toggleFollowArtist({ name: 'Luna' })).toBe(true);

		const store3 = createCollectionStore({ storage });
		expect(store3.isAlbumSaved('alb_1')).toBe(true);
		expect(store3.isArtistFollowed('luna')).toBe(true);
	});

	it('drops corrupted items during hydration without crashing', () => {
		const storage = new MemoryStorage();
		storage.setItem(
			COLLECTION_STORAGE_KEY,
			JSON.stringify({
				likedSongs: [{ bad: true }, makeTrack('valid')],
				recentlyPlayed: 'not-an-array',
				listeningHistory: [{ track: { bad: true }, playedAt: 'bad-date' }],
				playlists: [{ id: '', name: 'Empty ID' }],
				recentSearches: ['  ', 42, 'Jazz', 'jazz'],
				totalPlays: -5
			})
		);

		const store = createCollectionStore({ storage });
		expect(store.likedSongs).toHaveLength(1);
		expect(store.likedSongs[0].externalId).toBe('valid');
		expect(store.recentlyPlayed).toEqual([]);
		expect(store.listeningHistory).toEqual([]);
		expect(store.playlists).toEqual([]);
		expect(store.recentSearches).toEqual(['Jazz']);
		expect(store.totalPlays).toBe(0);
	});
});
