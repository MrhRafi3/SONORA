import type { ListeningHistoryEntry, Track } from '../api/types';
import {
	COLLECTION_STORAGE_KEY,
	getDefaultStorage,
	readJson,
	sanitizeTrack,
	type StorageLike,
	writeJson
} from './storage';

const MAX_RECENTLY_PLAYED = 50;
const MAX_LISTENING_HISTORY = 100;
const MAX_RECENT_SEARCHES = 20;

export interface OnlinePlaylist {
	id: string;
	name: string;
	description: string;
	tracks: Track[];
	createdAt: string;
	updatedAt: string;
}

export interface SavedAlbum {
	id: string;
	title: string;
	artist: string;
	artworkUrl?: string;
	tracks: Track[];
	savedAt: string;
}

export interface FollowedArtist {
	id: string;
	name: string;
	artworkUrl?: string;
	followedAt: string;
}

export interface CollectionStoreOptions {
	storage?: StorageLike | null;
	now?: () => number;
}

interface PersistedCollection {
	likedSongs: Track[];
	savedAlbums: SavedAlbum[];
	followedArtists: FollowedArtist[];
	recentlyPlayed: Track[];
	listeningHistory: ListeningHistoryEntry[];
	playlists: OnlinePlaylist[];
	recentSearches: string[];
	totalPlays: number;
	artistPlayCounts: Record<string, number>;
}

export function createCollectionStore(options: CollectionStoreOptions = {}) {
	const storage = options.storage === undefined ? getDefaultStorage() : options.storage;
	const now = options.now ?? Date.now;

	const initial = hydrate(storage);

	let likedSongs = $state<Track[]>(initial.likedSongs);
	let savedAlbums = $state<SavedAlbum[]>(initial.savedAlbums);
	let followedArtists = $state<FollowedArtist[]>(initial.followedArtists);
	let recentlyPlayed = $state<Track[]>(initial.recentlyPlayed);
	let listeningHistory = $state<ListeningHistoryEntry[]>(initial.listeningHistory);
	let playlists = $state<OnlinePlaylist[]>(initial.playlists);
	let recentSearches = $state<string[]>(initial.recentSearches);
	let totalPlays = $state<number>(initial.totalPlays);
	let artistPlayCounts = $state<Record<string, number>>(initial.artistPlayCounts);

	function persist(): void {
		const payload: PersistedCollection = {
			likedSongs,
			savedAlbums,
			followedArtists,
			recentlyPlayed,
			listeningHistory,
			playlists,
			recentSearches,
			totalPlays,
			artistPlayCounts
		};
		writeJson(COLLECTION_STORAGE_KEY, payload, storage);
	}

	return {
		get likedSongs() {
			return likedSongs;
		},
		get savedAlbums() {
			return savedAlbums;
		},
		get followedArtists() {
			return followedArtists;
		},
		get recentlyPlayed() {
			return recentlyPlayed;
		},
		get listeningHistory() {
			return listeningHistory;
		},
		get playlists() {
			return playlists;
		},
		get recentSearches() {
			return recentSearches;
		},
		get totalPlays() {
			return totalPlays;
		},
		get artistPlayCounts() {
			return artistPlayCounts;
		},

		isLiked(trackId: string): boolean {
			return likedSongs.some((t) => t.id === trackId);
		},

		toggleLike(track: Track): boolean {
			const exists = likedSongs.some((t) => t.id === track.id);
			if (exists) {
				likedSongs = likedSongs.filter((t) => t.id !== track.id);
				persist();
				return false;
			}
			likedSongs = [track, ...likedSongs];
			persist();
			return true;
		},

		removeLike(trackId: string): void {
			if (!likedSongs.some((t) => t.id === trackId)) return;
			likedSongs = likedSongs.filter((t) => t.id !== trackId);
			persist();
		},

		isAlbumSaved(albumId: string): boolean {
			return savedAlbums.some((a) => a.id === albumId);
		},

		toggleSaveAlbum(album: Omit<SavedAlbum, 'savedAt'>): boolean {
			if (savedAlbums.some((a) => a.id === album.id)) {
				savedAlbums = savedAlbums.filter((a) => a.id !== album.id);
				persist();
				return false;
			}
			savedAlbums = [{ ...album, savedAt: new Date(now()).toISOString() }, ...savedAlbums];
			persist();
			return true;
		},

		isArtistFollowed(name: string): boolean {
			const norm = name.trim().toLowerCase();
			return followedArtists.some((a) => a.name.trim().toLowerCase() === norm);
		},

		toggleFollowArtist(artist: { name: string; artworkUrl?: string }): boolean {
			const norm = artist.name.trim().toLowerCase();
			if (!norm) return false;
			if (followedArtists.some((a) => a.name.trim().toLowerCase() === norm)) {
				followedArtists = followedArtists.filter((a) => a.name.trim().toLowerCase() !== norm);
				persist();
				return false;
			}
			followedArtists = [
				{
					id: `artist_${norm.replace(/[^a-z0-9]+/g, '_')}`,
					name: artist.name.trim(),
					artworkUrl: artist.artworkUrl,
					followedAt: new Date(now()).toISOString()
				},
				...followedArtists
			];
			persist();
			return true;
		},

		recordPlay(track: Track): void {
			const timestamp = new Date(now()).toISOString();
			recentlyPlayed = [track, ...recentlyPlayed.filter((t) => t.id !== track.id)].slice(
				0,
				MAX_RECENTLY_PLAYED
			);
			listeningHistory = [{ track, playedAt: timestamp }, ...listeningHistory].slice(
				0,
				MAX_LISTENING_HISTORY
			);
			totalPlays += 1;
			const artistKey = track.artist.trim() || 'Unknown Artist';
			artistPlayCounts = {
				...artistPlayCounts,
				[artistKey]: (artistPlayCounts[artistKey] ?? 0) + 1
			};
			persist();
		},

		clearHistory(): void {
			recentlyPlayed = [];
			listeningHistory = [];
			persist();
		},

		createPlaylist(name: string, description = ''): OnlinePlaylist | null {
			const trimmedName = name.trim();
			if (!trimmedName) return null;
			const iso = new Date(now()).toISOString();
			const playlist: OnlinePlaylist = {
				id: `pl_${now()}_${Math.random().toString(36).slice(2, 7)}`,
				name: trimmedName,
				description: description.trim(),
				tracks: [],
				createdAt: iso,
				updatedAt: iso
			};
			playlists = [playlist, ...playlists];
			persist();
			return playlist;
		},

		renamePlaylist(id: string, name: string, description?: string): void {
			const trimmedName = name.trim();
			if (!trimmedName) return;
			const iso = new Date(now()).toISOString();
			playlists = playlists.map((pl) =>
				pl.id === id
					? {
							...pl,
							name: trimmedName,
							description: description !== undefined ? description.trim() : pl.description,
							updatedAt: iso
						}
					: pl
			);
			persist();
		},

		deletePlaylist(id: string): void {
			if (!playlists.some((pl) => pl.id === id)) return;
			playlists = playlists.filter((pl) => pl.id !== id);
			persist();
		},

		addTrackToPlaylist(playlistId: string, track: Track): void {
			const iso = new Date(now()).toISOString();
			playlists = playlists.map((pl) => {
				if (pl.id !== playlistId) return pl;
				if (pl.tracks.some((t) => t.id === track.id)) return pl;
				return {
					...pl,
					tracks: [...pl.tracks, track],
					updatedAt: iso
				};
			});
			persist();
		},

		removeTrackFromPlaylist(playlistId: string, trackId: string): void {
			const iso = new Date(now()).toISOString();
			playlists = playlists.map((pl) => {
				if (pl.id !== playlistId) return pl;
				return {
					...pl,
					tracks: pl.tracks.filter((t) => t.id !== trackId),
					updatedAt: iso
				};
			});
			persist();
		},

		reorderPlaylistTrack(playlistId: string, fromIndex: number, toIndex: number): void {
			const iso = new Date(now()).toISOString();
			playlists = playlists.map((pl) => {
				if (pl.id !== playlistId) return pl;
				if (
					fromIndex < 0 ||
					fromIndex >= pl.tracks.length ||
					toIndex < 0 ||
					toIndex >= pl.tracks.length ||
					fromIndex === toIndex
				) {
					return pl;
				}
				const nextTracks = [...pl.tracks];
				const [moved] = nextTracks.splice(fromIndex, 1);
				nextTracks.splice(toIndex, 0, moved);
				return { ...pl, tracks: nextTracks, updatedAt: iso };
			});
			persist();
		},

		getPlaylist(id: string): OnlinePlaylist | undefined {
			return playlists.find((pl) => pl.id === id);
		},

		addRecentSearch(query: string): void {
			const trimmed = query.trim();
			if (!trimmed) return;
			const lower = trimmed.toLowerCase();
			recentSearches = [
				trimmed,
				...recentSearches.filter((q) => q.toLowerCase() !== lower)
			].slice(0, MAX_RECENT_SEARCHES);
			persist();
		},

		removeRecentSearch(query: string): void {
			const lower = query.trim().toLowerCase();
			recentSearches = recentSearches.filter((q) => q.toLowerCase() !== lower);
			persist();
		},

		clearRecentSearches(): void {
			recentSearches = [];
			persist();
		},

		clearAll(): void {
			likedSongs = [];
			savedAlbums = [];
			followedArtists = [];
			recentlyPlayed = [];
			listeningHistory = [];
			playlists = [];
			recentSearches = [];
			totalPlays = 0;
			artistPlayCounts = {};
			persist();
		}
	};
}

function hydrate(storage: StorageLike | null): PersistedCollection {
	const empty: PersistedCollection = {
		likedSongs: [],
		savedAlbums: [],
		followedArtists: [],
		recentlyPlayed: [],
		listeningHistory: [],
		playlists: [],
		recentSearches: [],
		totalPlays: 0,
		artistPlayCounts: {}
	};

	const raw = readJson<Record<string, unknown>>(COLLECTION_STORAGE_KEY, storage);
	if (!raw) return empty;

	const likedSongs = sanitizeTrackList(raw.likedSongs);
	const savedAlbums: SavedAlbum[] = [];
	if (Array.isArray(raw.savedAlbums)) {
		for (const item of raw.savedAlbums) {
			if (!item || typeof item !== 'object') continue;
			const a = item as Record<string, unknown>;
			const id = typeof a.id === 'string' ? a.id.trim() : '';
			const title = typeof a.title === 'string' ? a.title.trim() : '';
			const artist = typeof a.artist === 'string' ? a.artist.trim() : '';
			if (!id || !title || !artist) continue;
			savedAlbums.push({
				id,
				title,
				artist,
				artworkUrl:
					typeof a.artworkUrl === 'string' && a.artworkUrl.startsWith('https://')
						? a.artworkUrl
						: undefined,
				tracks: sanitizeTrackList(a.tracks),
				savedAt: typeof a.savedAt === 'string' ? a.savedAt : new Date(0).toISOString()
			});
		}
	}

	const followedArtists: FollowedArtist[] = [];
	if (Array.isArray(raw.followedArtists)) {
		for (const item of raw.followedArtists) {
			if (!item || typeof item !== 'object') continue;
			const a = item as Record<string, unknown>;
			const id = typeof a.id === 'string' ? a.id.trim() : '';
			const name = typeof a.name === 'string' ? a.name.trim() : '';
			if (!id || !name) continue;
			followedArtists.push({
				id,
				name,
				artworkUrl:
					typeof a.artworkUrl === 'string' && a.artworkUrl.startsWith('https://')
						? a.artworkUrl
						: undefined,
				followedAt: typeof a.followedAt === 'string' ? a.followedAt : new Date(0).toISOString()
			});
		}
	}

	const recentlyPlayed = sanitizeTrackList(raw.recentlyPlayed).slice(0, MAX_RECENTLY_PLAYED);

	const listeningHistory: ListeningHistoryEntry[] = [];
	if (Array.isArray(raw.listeningHistory)) {
		for (const item of raw.listeningHistory) {
			if (!item || typeof item !== 'object') continue;
			const entry = item as Record<string, unknown>;
			const track = sanitizeTrack(entry.track);
			if (!track) continue;
			const playedAt =
				typeof entry.playedAt === 'string' && !Number.isNaN(Date.parse(entry.playedAt))
					? entry.playedAt
					: new Date(0).toISOString();
			listeningHistory.push({ track, playedAt });
			if (listeningHistory.length >= MAX_LISTENING_HISTORY) break;
		}
	}

	const playlists: OnlinePlaylist[] = [];
	if (Array.isArray(raw.playlists)) {
		for (const item of raw.playlists) {
			if (!item || typeof item !== 'object') continue;
			const pl = item as Record<string, unknown>;
			const id = typeof pl.id === 'string' ? pl.id.trim() : '';
			const name = typeof pl.name === 'string' ? pl.name.trim() : '';
			if (!id || !name) continue;
			playlists.push({
				id,
				name,
				description: typeof pl.description === 'string' ? pl.description : '',
				tracks: sanitizeTrackList(pl.tracks),
				createdAt:
					typeof pl.createdAt === 'string' ? pl.createdAt : new Date(0).toISOString(),
				updatedAt:
					typeof pl.updatedAt === 'string' ? pl.updatedAt : new Date(0).toISOString()
			});
		}
	}

	const recentSearches: string[] = [];
	if (Array.isArray(raw.recentSearches)) {
		const seen = new Set<string>();
		for (const item of raw.recentSearches) {
			if (typeof item !== 'string') continue;
			const trimmed = item.trim();
			if (!trimmed) continue;
			const lower = trimmed.toLowerCase();
			if (seen.has(lower)) continue;
			seen.add(lower);
			recentSearches.push(trimmed);
			if (recentSearches.length >= MAX_RECENT_SEARCHES) break;
		}
	}

	const totalPlays =
		typeof raw.totalPlays === 'number' && Number.isFinite(raw.totalPlays) && raw.totalPlays >= 0
			? Math.trunc(raw.totalPlays)
			: 0;

	const artistPlayCounts: Record<string, number> = {};
	if (raw.artistPlayCounts && typeof raw.artistPlayCounts === 'object' && !Array.isArray(raw.artistPlayCounts)) {
		for (const [artist, count] of Object.entries(raw.artistPlayCounts)) {
			if (typeof count === 'number' && Number.isFinite(count) && count > 0) {
				artistPlayCounts[artist] = Math.trunc(count);
			}
		}
	}

	return {
		likedSongs,
		savedAlbums,
		followedArtists,
		recentlyPlayed,
		listeningHistory,
		playlists,
		recentSearches,
		totalPlays,
		artistPlayCounts
	};
}

function sanitizeTrackList(raw: unknown): Track[] {
	if (!Array.isArray(raw)) return [];
	const result: Track[] = [];
	for (const item of raw) {
		const track = sanitizeTrack(item);
		if (track) result.push(track);
	}
	return result;
}

export type CollectionStore = ReturnType<typeof createCollectionStore>;
export const collectionStore = createCollectionStore();
