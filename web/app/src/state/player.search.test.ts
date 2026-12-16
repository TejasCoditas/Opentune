// @vitest-environment happy-dom
import { beforeEach, expect, it, vi } from 'vitest';
import type { Track } from '@/data/music/types';
import type { Candidate } from '@/playback/queue/builder';

/*
 * The queue follows the song that plays: a radio or a crossfade that was
 * asked for one song and answers once another has started doesn't land on it.
 */

const fake = vi.hoisted(() => ({
  /** Each fetchRadio call, by seed, answered when the test says so. */
  radios: [] as { seed: string; answer: (candidates: Candidate[]) => void }[],
  /** Each engine load, answered when the test says so. */
  loads: [] as { videoId: string; answer: () => void }[],
}));

vi.mock('@/data/music/api', () => ({
  fetchRadio: (seed: string) => new Promise<Candidate[]>((answer) => fake.radios.push({ seed, answer })),
}));
vi.mock('@/playback/youtube/videoDeck', () => ({ followVideo: () => {} }));
vi.mock('@/playback/youtube/engine', () => ({
  YouTubeEngine: class {
    onFatal = () => {};
    onRecovered = () => {};
    load(videoId: string) {
      return new Promise((resolve) =>
        fake.loads.push({
          videoId,
          answer: () => resolve({ videoId, title: videoId, author: 'An Artist', durationSec: 200, thumbnails: [], client: 'WEB_REMIX', format: '251 opus', loudnessDb: null }),
        }),
      );
    }
    stop() {
      return Promise.resolve();
    }
  },
}));

const track = (id: string, artist = 'An Artist'): Track => ({
  videoId: id,
  title: `Song ${id}`,
  artists: [{ name: artist, id: null }],
  album: null,
  durationSec: 200,
  explicit: false,
  thumbnail: null,
  index: null,
  plays: null,
});
/** A radio of [count] songs by different artists, so the per-artist caps keep them all. */
const radio = (prefix: string, count = 3): Candidate[] =>
  Array.from({ length: count }, (_, i) => ({ track: track(`${prefix}${i}`, `${prefix} artist ${i}`), isVideo: false }));

async function player() {
  const { queryClient } = await import('@/lib/queryClient');
  const { extensionQueryKey } = await import('@/extension/useExtension');
  queryClient.setQueryData(extensionQueryKey, { info: { capabilities: ['yt'] } });
  return import('./player');
}

const ids = (queue: { track: Track }[]) => queue.map((e) => e.track.videoId);
/** Lets the awaited loads and imports settle. */
const settle = async () => {
  for (let i = 0; i < 10; i++) await new Promise((resolve) => setTimeout(resolve, 0));
};
function found<T>(list: () => T[], test: (item: T) => boolean, what: string): Promise<T> {
  return vi.waitFor(() => {
    const item = list().find(test);
    if (!item) throw new Error(`nothing yet: ${what}`);
    return item;
  });
}
const pendingLoad = (videoId: string) => found(() => fake.loads, (l) => l.videoId === videoId, `load of ${videoId}`);
const pendingRadio = (seed: string) => found(() => fake.radios, (r) => r.seed === seed, `radio for ${seed}`);

beforeEach(() => {
  localStorage.clear();
  vi.resetModules();
  fake.radios = [];
  fake.loads = [];
});

/*
 * A song picked from search while a playlist plays: the song plays now, and the
 * playlist's remaining songs stay queued in their order behind it.
 */
const playlist = ['p1', 'p2', 'p3', 'p4'].map((id) => track(id));
const PLAYLIST = { title: 'Mix', type: 'playlist' as const, id: 'PL1' };

it('plays a song found in the playlist, then the rest of the playlist in order', async () => {
  const { usePlayer } = await player();
  usePlayer.getState().playTracks(playlist, 0, PLAYLIST);
  (await pendingLoad('p1')).answer();
  // The in-playlist find hands the full playlist and the matched index over.
  usePlayer.getState().playTracks(playlist, 2, PLAYLIST);
  (await pendingLoad('p3')).answer();
  await settle();
  const { queue, index } = usePlayer.getState();
  expect(queue[index]!.track.videoId).toBe('p3');
  expect(ids(queue.slice(index))).toEqual(['p3', 'p4']);
});

it('keeps the playlist queued after a song picked from global search', async () => {
  const { usePlayer } = await player();
  usePlayer.getState().playTracks(playlist, 0, PLAYLIST);
  (await pendingLoad('p1')).answer();
  // A search result while the playlist plays.
  usePlayer.getState().playTrack(track('s1', 'Other'), { title: 'Search', type: 'other' }, { keepContext: true });
  (await pendingLoad('s1')).answer();
  await settle();
  const { queue, index } = usePlayer.getState();
  expect(queue[index]!.track.videoId).toBe('s1');
  expect(ids(queue.slice(index + 1)).slice(0, 3)).toEqual(['p2', 'p3', 'p4']);
});

it('shuffling while the last song of a list plays still leaves the rest of the list to come', async () => {
  const { usePlayer } = await player();
  // The list started from its last song, as from a search in it.
  usePlayer.getState().playTracks(playlist, 3, PLAYLIST);
  (await pendingLoad('p4')).answer();
  await settle();
  expect(ids(usePlayer.getState().queue.slice(usePlayer.getState().index + 1))).toEqual([]);

  usePlayer.getState().toggleShuffle();
  let { queue, index } = usePlayer.getState();
  expect(queue[index]!.track.videoId).toBe('p4');
  expect(ids(queue.slice(index + 1)).sort()).toEqual(['p1', 'p2', 'p3']);

  // Off again: the list's own order, the playing song untouched.
  usePlayer.getState().toggleShuffle();
  ({ queue, index } = usePlayer.getState());
  expect(queue[index]!.track.videoId).toBe('p4');
  expect(ids(queue.slice(index + 1))).toEqual(['p1', 'p2', 'p3']);
});
