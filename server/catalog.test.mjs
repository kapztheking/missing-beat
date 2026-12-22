import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';

const songs = JSON.parse(readFileSync(new URL('./songs.json', import.meta.url)));
const eraCategories = ['Classics', '90s', '2000s', '2010s', '2020s', 'TikTok Songs'];
const genreCategories = ['Pop', 'R&B', 'Hip-Hop & Rap', 'Love Songs', 'Rock', 'Country', 'Dance & Club'];
const categories = [...eraCategories, ...genreCategories];
const titleOf = (song) => song.clue.replace('___', song.answer);
const decades = ['80s', '90s', '2000s', '2010s', '2020s'];
const matchesGenre = (song, genre) =>
  song.category === genre || (Array.isArray(song.genres) && song.genres.includes(genre));
const inCategory = (song, category) => {
  if (category.includes(' · ')) {
    const [genre, decade] = category.split(' · ');
    return matchesGenre(song, genre) && song.decade === decade;
  }
  if (category === 'Classics') return song.category === 'Classics' || song.decade === 'Classics';
  if (decades.includes(category)) return song.decade === category || song.category === category;
  return song.category === category || (Array.isArray(song.genres) && song.genres.includes(category)) || song.decade === category;
};

test('catalogue has unique playable puzzles', () => {
  assert.ok(songs.length >= 2200);
  const identities = new Set();
  const entries = new Set();
  const clueAnswers = new Set();
  const clues = new Set();
  for (const song of songs) {
    assert.match(song.answer, /^[a-z]+$/i);
    assert.equal(song.clue.split('___').length, 2);
    assert.ok(song.artist && song.category);
    assert.ok(categories.includes(song.category), song.category);
    if (song.decade) assert.ok(['Classics', '80s', '90s', '2000s', '2010s', '2020s'].includes(song.decade), song.decade);
    if (song.genres) {
      assert.ok(Array.isArray(song.genres));
      assert.equal(new Set(song.genres).size, song.genres.length);
      for (const genre of song.genres) {
        assert.ok(genreCategories.includes(genre), genre);
        assert.notEqual(genre, song.category);
      }
    }
    const identity = `${song.artist}|${song.clue}|${song.answer}`;
    assert.ok(!identities.has(identity), identity);
    identities.add(identity);
    const entry = `${song.artist}|${titleOf(song)}`.toLowerCase();
    assert.ok(!entries.has(entry), entry);
    entries.add(entry);
    const pair = `${song.clue}|${song.answer}`.toLowerCase();
    assert.ok(!clueAnswers.has(pair), pair);
    clueAnswers.add(pair);
    if (song.clue !== '___') {
      const clue = song.clue.toLowerCase();
      assert.ok(!clues.has(clue), clue);
      clues.add(clue);
    }
  }
  const web = readFileSync(new URL('../web/catalog.js', import.meta.url), 'utf8');
  const parsed = JSON.parse(web.slice(web.indexOf('['), web.lastIndexOf(']') + 1));
  assert.deepEqual(parsed, songs);
});

test('decade and special categories stay well populated', () => {
  for (const category of eraCategories) {
    assert.ok(songs.some((song) => song.category === category), category);
  }
  for (const decade of ['90s', '2000s', '2010s', '2020s']) {
    assert.ok(songs.filter((song) => song.category === decade).length >= 300, decade);
  }
  assert.ok(songs.filter((song) => song.category === 'Classics').length >= 200);
  assert.ok(songs.filter((song) => song.category === 'TikTok Songs').length >= 150);
  assert.ok(!songs.some((song) => song.category === '90s & 00s' || song.category === 'Modern'));
});

test('genre and mood categories stay well populated without repeating All Songs', () => {
  const identities = new Set(songs.map((song) => `${song.artist}|${song.clue}|${song.answer}`));
  assert.equal(identities.size, songs.length);
  for (const category of genreCategories) {
    const pool = songs.filter((song) => inCategory(song, category));
    assert.ok(pool.length >= 150, `${category} ${pool.length}`);
    const poolIds = new Set(pool.map((song) => `${song.artist}|${song.clue}|${song.answer}`));
    assert.equal(poolIds.size, pool.length, category);
  }
  assert.ok(songs.some((song) => inCategory(song, 'Country') && /Wallen|Combs|Parton|Cash|Twain|Stapleton|Underwood|Bryan/i.test(song.artist)));
  assert.ok(songs.some((song) => inCategory(song, 'R&B') && /Usher|Alicia Keys|Beyonc|SZA|Weeknd/i.test(song.artist)));
  assert.ok(songs.some((song) => inCategory(song, 'Hip-Hop & Rap') && /Eminem|Drake|Kendrick|Jay-Z|Kanye/i.test(song.artist)));
  assert.ok(songs.some((song) => inCategory(song, 'Love Songs') && /Sheeran|Adele|Legend|Houston|Dion/i.test(song.artist)));
  assert.ok(songs.some((song) => inCategory(song, 'Rock') && /Queen|Nirvana|Oasis|Arctic Monkeys|Foo Fighters/i.test(song.artist)));
  assert.ok(songs.some((song) => inCategory(song, 'Dance & Club') && /Calvin Harris|Avicii|Guetta|Daft Punk|Disclosure/i.test(song.artist)));
  assert.ok(songs.some((song) => inCategory(song, 'Pop') && /Taylor Swift|Dua Lipa|Ariana Grande|Bieber|Rihanna/i.test(song.artist)));
});

test('genre decade buckets stay populated and never empty', () => {
  for (const genre of genreCategories) {
    const shown = decades.filter((decade) => songs.filter((song) => inCategory(song, `${genre} · ${decade}`)).length >= 20);
    assert.ok(shown.length >= 3, `${genre} ${shown.join(',')}`);
    for (const decade of shown) {
      const pool = songs.filter((song) => inCategory(song, `${genre} · ${decade}`));
      assert.ok(pool.length >= 20, `${genre} ${decade} ${pool.length}`);
      assert.ok(pool.every((song) => matchesGenre(song, genre) && song.decade === decade));
    }
  }
  assert.ok(songs.filter((song) => inCategory(song, 'R&B · 90s')).length >= 20);
  assert.ok(songs.filter((song) => inCategory(song, 'Pop · 80s')).length >= 20);
  assert.ok(songs.filter((song) => song.decade).length >= 5000);
});
