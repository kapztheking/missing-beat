import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';

const songs = JSON.parse(readFileSync(new URL('./songs.json', import.meta.url)));
const categories = ['Classics', '90s', '2000s', '2010s', '2020s', 'TikTok Songs'];
const titleOf = (song) => song.clue.replace('___', song.answer);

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
  for (const category of categories) {
    assert.ok(songs.some((song) => song.category === category), category);
  }
  for (const decade of ['90s', '2000s', '2010s', '2020s']) {
    assert.ok(songs.filter((song) => song.category === decade).length >= 300, decade);
  }
  assert.ok(songs.filter((song) => song.category === 'Classics').length >= 200);
  assert.ok(songs.filter((song) => song.category === 'TikTok Songs').length >= 150);
  assert.ok(!songs.some((song) => song.category === '90s & 00s' || song.category === 'Modern'));
});
