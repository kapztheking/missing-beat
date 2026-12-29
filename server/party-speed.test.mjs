import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {
  PARTY_SPEED_POINTS,
  PartyHub,
  partyPlaceLabel,
  partySpeedPoints,
} from './party.mjs';

const catalog = JSON.parse(readFileSync(new URL('./songs.json', import.meta.url)));
const songs = catalog.filter((song) => song.category === 'Classics').slice(0, 24);

class FakeSocket {
  constructor() {
    this.closed = false;
    this.messages = [];
    this.onmessage = null;
    this.onclose = null;
  }

  send(text) {
    this.messages.push(JSON.parse(text));
  }

  close() {
    if (this.closed) return;
    this.closed = true;
    this.onclose?.();
  }

  emit(payload) {
    this.onmessage?.(JSON.stringify(payload));
  }

  latest() {
    return [...this.messages].reverse().find((message) => message.type === 'state' || message.type === 'welcome');
  }

  errors() {
    return this.messages.filter((message) => message.type === 'error');
  }
}

function songFor(question) {
  return songs.find((song) => song.clue === question.clue && song.artist === question.artist);
}

function setup({playerCount = 3, clock = {now: 1000}, options = {}} = {}) {
  const hub = new PartyHub({
    now: () => clock.now,
    songs,
    random: (max) => 0,
    easyMs: 5000,
    hardMs: 5000,
    revealMs: 20,
    idleMs: 60_000,
    countdownMs: 0,
    ...options,
  });
  const sockets = Array.from({length: playerCount}, () => new FakeSocket());
  for (const socket of sockets) hub.attach(socket);
  sockets[0].emit({type: 'create', name: 'Ada', difficulty: 'easy', category: 'Classics'});
  const created = sockets[0].latest();
  const names = [
    'Bea', 'Cy', 'Dee', 'Eve', 'Fay', 'Gus', 'Hal', 'Ivy', 'Jan', 'Kit',
    'Lou', 'Max', 'Ned', 'Ora', 'Pip', 'Quin', 'Rae', 'Sol', 'Tess',
  ];
  for (let i = 1; i < playerCount; i++) {
    sockets[i].emit({type: 'join', code: created.code, name: names[i - 1]});
  }
  sockets[0].emit({type: 'start'});
  return {hub, sockets, clock, question: sockets[0].latest().question, song: songFor(sockets[0].latest().question)};
}

function player(state, name) {
  return state.players.find((entry) => entry.name === name);
}

test('speed points and place labels follow a clear decreasing scale', () => {
  assert.deepEqual(PARTY_SPEED_POINTS, [
    100, 95, 90, 85, 80, 75, 70, 65, 60, 55, 50, 45, 40, 35, 30, 25, 20, 15, 11, 10,
  ]);
  assert.equal(PARTY_SPEED_POINTS.length, 20);
  for (let rank = 1; rank < PARTY_SPEED_POINTS.length; rank++) {
    assert.ok(PARTY_SPEED_POINTS[rank] < PARTY_SPEED_POINTS[rank - 1]);
    assert.ok(PARTY_SPEED_POINTS[rank] >= 10);
  }
  assert.equal(partySpeedPoints(1), 100);
  assert.equal(partySpeedPoints(2), 95);
  assert.equal(partySpeedPoints(3), 90);
  assert.equal(partySpeedPoints(8), 65);
  assert.equal(partySpeedPoints(9), 60);
  assert.equal(partySpeedPoints(19), 11);
  assert.equal(partySpeedPoints(20), 10);
  assert.equal(partySpeedPoints(21), 10);
  assert.equal(partySpeedPoints(0), 0);
  assert.equal(partyPlaceLabel(1), '1st');
  assert.equal(partyPlaceLabel(2), '2nd');
  assert.equal(partyPlaceLabel(3), '3rd');
  assert.equal(partyPlaceLabel(4), '4th');
  assert.equal(partyPlaceLabel(11), '11th');
  assert.equal(partyPlaceLabel(20), '20th');
});

test('snapshots advertise simultaneous speed scoring without dropping legacy fields', () => {
  const {sockets} = setup({playerCount: 2});
  const state = sockets[0].latest();
  assert.equal(state.phase, 'question');
  assert.equal(state.protocol, 2);
  assert.equal(state.mode, 'simultaneous');
  assert.equal(state.scoring, 'speed');
  assert.deepEqual(state.speedPoints, PARTY_SPEED_POINTS);
  assert.equal(state.maxPlayers, 20);
  assert.equal(state.minPlayers, 2);
  assert.equal(state.question.clue.length > 0, true);
  assert.equal(state.question.answer, undefined);
  assert.equal(state.you.lives, 3);
  assert.equal(state.you.score, 0);
  assert.equal(state.you.answered, false);
  assert.equal(Array.isArray(state.players), true);
  assert.equal(state.players.length, 2);
  assert.equal(typeof state.code, 'string');
  assert.equal(typeof state.hostId, 'string');
  assert.equal(typeof state.you.lives, 'number');
  assert.equal(typeof state.you.score, 'number');
});

test('correct answers score by exact arrival order: 1st 100, 2nd 95, 3rd 90', () => {
  const {sockets, song} = setup({playerCount: 3});
  sockets[1].emit({type: 'answer', value: song.answer});
  const afterFirst = sockets[0].latest();
  assert.equal(afterFirst.phase, 'question');
  assert.equal(player(afterFirst, 'Bea').score, 100);
  assert.equal(player(afterFirst, 'Bea').lastRank, 1);
  assert.equal(player(afterFirst, 'Bea').lastPoints, 100);
  assert.equal(player(afterFirst, 'Bea').leading, true);
  assert.deepEqual(afterFirst.leaderIds, [player(afterFirst, 'Bea').id]);
  assert.equal(afterFirst.you.lastCorrect, null);

  sockets[2].emit({type: 'answer', value: song.answer});
  const afterSecond = sockets[2].latest();
  assert.equal(afterSecond.phase, 'question');
  assert.equal(afterSecond.you.lastRank, 2);
  assert.equal(afterSecond.you.lastPoints, 95);
  assert.equal(player(afterSecond, 'Bea').score, 100);
  assert.equal(player(afterSecond, 'Cy').score, 95);
  assert.equal(player(afterSecond, 'Bea').leading, true);

  sockets[0].emit({type: 'answer', value: song.answer});
  const reveal = sockets[0].latest();
  assert.equal(reveal.phase, 'reveal');
  assert.equal(player(reveal, 'Bea').score, 100);
  assert.equal(player(reveal, 'Cy').score, 95);
  assert.equal(player(reveal, 'Ada').score, 90);
  assert.equal(reveal.you.lastRank, 3);
  assert.equal(reveal.you.lastPoints, 90);
  assert.equal(reveal.reveal.answer, song.answer);
  assert.deepEqual(
    reveal.reveal.placements.map((row) => [row.name, row.rank, row.points]),
    [
      ['Bea', 1, 100],
      ['Cy', 2, 95],
      ['Ada', 3, 90],
    ],
  );
});

test('wrong answers and timeouts earn 0 and do not take a speed rank', () => {
  const {hub, sockets, clock, song} = setup({playerCount: 3});
  sockets[0].emit({type: 'answer', value: 'nope'});
  const locked = sockets[0].latest();
  assert.equal(locked.you.lastCorrect, false);
  assert.equal(locked.you.lastPoints, 0);
  assert.equal(player(locked, 'Ada').score, 0);
  assert.equal(player(locked, 'Ada').lives, 3);

  sockets[1].emit({type: 'answer', value: song.answer});
  const afterCorrect = sockets[1].latest();
  assert.equal(afterCorrect.you.lastRank, 1);
  assert.equal(afterCorrect.you.lastPoints, 100);

  clock.now += 6000;
  hub.tick();
  const reveal = sockets[0].latest();
  assert.equal(reveal.phase, 'reveal');
  assert.equal(player(reveal, 'Ada').score, 0);
  assert.equal(player(reveal, 'Ada').lives, 2);
  assert.equal(player(reveal, 'Bea').score, 100);
  assert.equal(player(reveal, 'Bea').lives, 3);
  assert.equal(player(reveal, 'Cy').score, 0);
  assert.equal(player(reveal, 'Cy').lives, 2);
  const ada = reveal.reveal.results.find((row) => row.name === 'Ada');
  const cy = reveal.reveal.results.find((row) => row.name === 'Cy');
  assert.equal(ada.correct, false);
  assert.equal(ada.points, 0);
  assert.equal(ada.rank, null);
  assert.equal(cy.timedOut, true);
  assert.equal(cy.points, 0);
});

test('three misses still eliminate a player while others keep racing', () => {
  const {hub, sockets, clock} = setup({playerCount: 2, options: {easyMs: 100, revealMs: 10}});
  for (let life = 0; life < 3; life++) {
    const state = sockets[0].latest();
    const song = songFor(state.question);
    sockets[1].emit({type: 'answer', value: song.answer});
    clock.now += 150;
    hub.tick();
    const reveal = sockets[0].latest();
    assert.equal(player(reveal, 'Ada').lives, 2 - life);
    assert.equal(player(reveal, 'Bea').score, 100 * (life + 1));
    if (life < 2) {
      assert.equal(reveal.phase, 'reveal');
      clock.now += 20;
      hub.tick();
      assert.equal(sockets[0].latest().phase, 'question');
    }
  }
  const results = sockets[0].latest();
  assert.equal(results.phase, 'results');
  assert.equal(results.result, 'Bea wins');
  assert.equal(player(results, 'Ada').eliminated, true);
  assert.equal(results.standings[0].name, 'Bea');
});

test('legacy clients can still answer with the original payload and read old fields', () => {
  const {sockets, song} = setup({playerCount: 2});
  sockets[0].emit({type: 'answer', value: song.answer});
  sockets[1].emit({type: 'answer', value: 'zzzz'});
  const reveal = sockets[0].latest();
  assert.equal(reveal.phase, 'reveal');
  assert.equal(reveal.you.answered, true);
  assert.equal(reveal.you.lastCorrect, true);
  assert.equal(reveal.you.score, 100);
  assert.equal(reveal.question.answer, song.answer);
  assert.equal(reveal.question.title.includes(song.answer), true);
  assert.equal(player(reveal, 'Bea').lives, 2);
  assert.equal(reveal.reveal.results.length, 2);
  assert.equal(typeof reveal.code, 'string');
  assert.equal(typeof reveal.hostId, 'string');
});

test('tied scores share the lead and a later faster player can take it', () => {
  const {hub, sockets, clock, song} = setup({playerCount: 2});
  sockets[0].emit({type: 'answer', value: song.answer});
  sockets[1].emit({type: 'answer', value: song.answer});
  clock.now += 30;
  hub.tick();
  const next = sockets[0].latest();
  assert.equal(next.phase, 'question');
  const song2 = songFor(next.question);
  sockets[1].emit({type: 'answer', value: song2.answer});
  sockets[0].emit({type: 'answer', value: song2.answer});
  const reveal = sockets[0].latest();
  assert.equal(player(reveal, 'Ada').score, 195);
  assert.equal(player(reveal, 'Bea').score, 195);
  assert.equal(player(reveal, 'Ada').leading, true);
  assert.equal(player(reveal, 'Bea').leading, true);
  assert.equal(reveal.leaderIds.length, 2);

  clock.now += 30;
  hub.tick();
  const third = sockets[0].latest();
  const song3 = songFor(third.question);
  sockets[0].emit({type: 'answer', value: song3.answer});
  const live = sockets[0].latest();
  assert.equal(live.phase, 'question');
  assert.equal(player(live, 'Ada').score, 295);
  assert.equal(player(live, 'Ada').leading, true);
  assert.equal(player(live, 'Bea').leading, false);
});

test('twenty correct answers fill every speed rank without ties on the same question', () => {
  const {sockets, song} = setup({playerCount: 20});
  for (let i = 0; i < sockets.length; i++) {
    sockets[i].emit({type: 'answer', value: song.answer});
  }
  const reveal = sockets[0].latest();
  assert.equal(reveal.phase, 'reveal');
  const names = [
    'Ada', 'Bea', 'Cy', 'Dee', 'Eve', 'Fay', 'Gus', 'Hal', 'Ivy', 'Jan',
    'Kit', 'Lou', 'Max', 'Ned', 'Ora', 'Pip', 'Quin', 'Rae', 'Sol', 'Tess',
  ];
  const scores = names.map((name, index) => [player(reveal, name).score, PARTY_SPEED_POINTS[index]]);
  for (const [score, expected] of scores) assert.equal(score, expected);
  assert.equal(player(reveal, 'Ivy').lastRank, 9);
  assert.equal(player(reveal, 'Ivy').lastPoints, 60);
  assert.equal(player(reveal, 'Sol').lastRank, 19);
  assert.equal(player(reveal, 'Sol').lastPoints, 11);
  assert.equal(player(reveal, 'Tess').lastRank, 20);
  assert.equal(player(reveal, 'Tess').lastPoints, 10);
  assert.deepEqual(
    reveal.reveal.placements.map((row) => row.rank),
    [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20],
  );
});
