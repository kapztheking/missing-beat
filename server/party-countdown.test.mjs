import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {createGameServer} from './api.mjs';
import {
  PARTY_COUNTDOWN_MS,
  PARTY_EASY_MS,
  PARTY_SPEED_POINTS,
  PartyHub,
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

function setup({
  playerCount = 2,
  clock = {now: 1000},
  options = {},
  countdownSupport = true,
} = {}) {
  const hub = new PartyHub({
    now: () => clock.now,
    songs,
    random: (max) => 0,
    easyMs: 5000,
    hardMs: 5000,
    revealMs: 20,
    idleMs: 60_000,
    countdownMs: PARTY_COUNTDOWN_MS,
    ...options,
  });
  const sockets = Array.from({length: playerCount}, () => new FakeSocket());
  for (const socket of sockets) hub.attach(socket);
  sockets[0].emit({
    type: 'create',
    name: 'Ada',
    difficulty: 'easy',
    category: 'Classics',
    countdown: Array.isArray(countdownSupport)
      ? countdownSupport[0] === true
      : countdownSupport === true,
  });
  const created = sockets[0].latest();
  const names = ['Bea', 'Cy', 'Dee'];
  for (let i = 1; i < playerCount; i++) {
    sockets[i].emit({
      type: 'join',
      code: created.code,
      name: names[i - 1],
      countdown: Array.isArray(countdownSupport)
        ? countdownSupport[i] === true
        : countdownSupport === true,
    });
  }
  return {hub, sockets, clock, created};
}

function assertLegacyFields(state) {
  assert.equal(typeof state.code, 'string');
  assert.equal(typeof state.hostId, 'string');
  assert.equal(typeof state.difficulty, 'string');
  assert.equal(typeof state.category, 'string');
  assert.equal(typeof state.you.lives, 'number');
  assert.equal(typeof state.you.score, 'number');
  assert.equal(Array.isArray(state.players), true);
  assert.equal(state.protocol, 2);
  assert.equal(state.mode, 'simultaneous');
  assert.equal(state.scoring, 'speed');
  assert.deepEqual(state.speedPoints, PARTY_SPEED_POINTS);
}

test('start holds a shared 3-second countdown and does not deal the first question yet', () => {
  const {sockets, clock} = setup();
  sockets[0].emit({type: 'start'});
  const host = sockets[0].latest();
  const guest = sockets[1].latest();
  assert.equal(PARTY_COUNTDOWN_MS, 3000);
  assert.equal(host.phase, 'countdown');
  assert.equal(guest.phase, 'countdown');
  assert.equal(host.question, null);
  assert.equal(guest.question, null);
  assert.equal(host.countdownDeadline, clock.now + 3000);
  assert.equal(guest.countdownDeadline, host.countdownDeadline);
  assert.equal(host.countdownRemainingMs, 3000);
  assert.equal(guest.countdownRemainingMs, 3000);
  assertLegacyFields(host);
  assertLegacyFields(guest);
});

test('answers during the countdown are rejected and do not score', () => {
  const {sockets} = setup();
  sockets[0].emit({type: 'start'});
  sockets[0].emit({type: 'answer', value: 'Caroline'});
  sockets[1].emit({type: 'answer', value: 'Caroline'});
  assert.match(sockets[0].errors().at(-1).error, /No question to answer/);
  assert.match(sockets[1].errors().at(-1).error, /No question to answer/);
  const state = sockets[0].latest();
  assert.equal(state.phase, 'countdown');
  assert.equal(state.you.score, 0);
  assert.equal(state.players.every((player) => player.score === 0), true);
  assert.equal(state.players.every((player) => player.answered === false), true);
});

test('the first question timer starts only after the countdown ends', () => {
  const {hub, sockets, clock} = setup({options: {easyMs: PARTY_EASY_MS}});
  sockets[0].emit({type: 'start'});
  const startedAt = clock.now;
  clock.now = startedAt + 2999;
  hub.tick();
  assert.equal(sockets[0].latest().phase, 'countdown');
  assert.equal(sockets[0].latest().question, null);
  clock.now = startedAt + 3000;
  hub.tick();
  const question = sockets[0].latest();
  const guest = sockets[1].latest();
  assert.equal(question.phase, 'question');
  assert.equal(guest.phase, 'question');
  assert.ok(question.question.clue);
  assert.equal(question.question.clue, guest.question.clue);
  assert.equal(question.question.deadline, guest.question.deadline);
  assert.equal(question.question.deadline, clock.now + PARTY_EASY_MS);
  assert.equal(question.question.remainingMs, PARTY_EASY_MS);
  assert.equal(question.countdownDeadline, null);
  assert.equal(question.countdownRemainingMs, 0);
  const song = songFor(question.question);
  sockets[0].emit({type: 'answer', value: song.answer});
  assert.equal(sockets[0].latest().you.score, 100);
});

test('play again uses the same countdown before the rematch question', () => {
  const {hub, sockets, clock} = setup({options: {easyMs: 100, revealMs: 10}});
  sockets[0].emit({type: 'start'});
  clock.now += 3000;
  hub.tick();
  for (let life = 0; life < 3; life++) {
    const state = sockets[0].latest();
    const song = songFor(state.question);
    sockets[0].emit({type: 'answer', value: song.answer});
    clock.now += 150;
    hub.tick();
    if (life < 2) {
      clock.now += 20;
      hub.tick();
    }
  }
  const results = sockets[0].latest();
  assert.equal(results.phase, 'results');
  sockets[0].emit({type: 'playAgain'});
  const again = sockets[0].latest();
  const guest = sockets[1].latest();
  assert.equal(again.phase, 'countdown');
  assert.equal(guest.phase, 'countdown');
  assert.equal(again.question, null);
  assert.equal(again.countdownDeadline, clock.now + 3000);
  assert.equal(again.players.every((player) => player.lives === 3 && player.score === 0), true);
  clock.now += 3000;
  hub.tick();
  assert.equal(sockets[0].latest().phase, 'question');
  assert.equal(sockets[0].latest().question.remainingMs, 100);
});

test('reconnect during the countdown restores the same remaining splash', () => {
  const {hub, sockets, clock, created} = setup();
  const token = sockets[1].messages.find((message) => message.type === 'welcome').token;
  sockets[0].emit({type: 'start'});
  clock.now += 1200;
  sockets[1].close();
  const resumed = new FakeSocket();
  hub.attach(resumed);
  resumed.emit({type: 'reconnect', code: created.code, token, countdown: true});
  const back = resumed.messages.find((message) => message.type === 'welcome');
  assert.equal(back.phase, 'countdown');
  assert.equal(back.question, null);
  assert.equal(back.you.name, 'Bea');
  assert.equal(back.countdownDeadline, 4000);
  assert.equal(back.countdownRemainingMs, 1800);
  clock.now = 4000;
  hub.tick();
  assert.equal(resumed.latest().phase, 'question');
  assert.equal(sockets[0].latest().question.deadline, resumed.latest().question.deadline);
});

test('late join stays blocked during the countdown, matching an already started game', () => {
  const {hub, sockets, created} = setup();
  sockets[0].emit({type: 'start'});
  const late = new FakeSocket();
  hub.attach(late);
  late.emit({type: 'join', code: created.code, name: 'Cy'});
  assert.match(late.errors().at(-1).error, /already started/i);
});

test('leaving during the countdown can finish the room if only one player remains', () => {
  const {sockets} = setup();
  sockets[0].emit({type: 'start'});
  sockets[1].emit({type: 'leave'});
  const state = sockets[0].latest();
  assert.equal(state.phase, 'results');
  assert.equal(state.result, 'Ada wins');
});

test('legacy 1.0.5 clients still see original snapshot fields while the countdown runs', () => {
  const {hub, sockets, clock} = setup();
  sockets[0].emit({type: 'start'});
  const countdown = sockets[0].latest();
  assert.equal(countdown.phase, 'countdown');
  assert.equal(countdown.question, null);
  assertLegacyFields(countdown);
  clock.now += 3000;
  hub.tick();
  const question = sockets[0].latest();
  assert.equal(question.phase, 'question');
  assert.equal(typeof question.question.clue, 'string');
  assert.equal(typeof question.question.artist, 'string');
  assert.equal(Array.isArray(question.question.choices), true);
  assert.equal(typeof question.question.deadline, 'number');
  sockets[0].emit({type: 'answer', value: songFor(question.question).answer});
  sockets[1].emit({type: 'answer', value: 'zzzz'});
  const reveal = sockets[0].latest();
  assert.equal(reveal.phase, 'reveal');
  assert.equal(reveal.you.lastCorrect, true);
  assert.equal(reveal.question.answer, songFor(question.question).answer);
});

test('websocket clients share the countdown and cannot answer before the question', async () => {
  let clock = 10_000;
  const server = createGameServer({
    songs,
    now: () => clock,
    partyOptions: {countdownMs: 3000, easyMs: 5000, revealMs: 40, idleMs: 60_000},
  });
  await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
  const url = `ws://127.0.0.1:${server.address().port}/party`;

  class Client {
    constructor() {
      this.messages = [];
      this.waiters = [];
      this.socket = new WebSocket(url);
      this.ready = new Promise((resolve, reject) => {
        this.socket.addEventListener('open', resolve);
        this.socket.addEventListener('error', reject);
      });
      this.socket.addEventListener('message', (event) => {
        const data = JSON.parse(String(event.data));
        this.messages.push(data);
        this.waiters = this.waiters.filter((waiter) => {
          if (waiter.match(data)) {
            waiter.resolve(data);
            return false;
          }
          return true;
        });
      });
    }

    send(payload) {
      this.socket.send(JSON.stringify(payload));
    }

    next(match, timeout = 2000) {
      return new Promise((resolve, reject) => {
        const timer = setTimeout(() => reject(new Error('Timed out waiting for party message')), timeout);
        const existing = this.messages.find(match);
        if (existing) {
          clearTimeout(timer);
          resolve(existing);
          return;
        }
        this.waiters.push({
          match,
          resolve: (data) => {
            clearTimeout(timer);
            resolve(data);
          },
        });
      });
    }

    close() {
      this.socket.close();
    }
  }

  const host = new Client();
  const guest = new Client();
  try {
    await Promise.all([host.ready, guest.ready]);
    host.send({type: 'create', name: 'Ada', difficulty: 'easy', category: 'Classics', countdown: true});
    const created = await host.next((message) => message.type === 'welcome');
    guest.send({type: 'join', code: created.code, name: 'Bea', countdown: true});
    await guest.next((message) => message.type === 'welcome');
    host.send({type: 'start'});
    const hostCountdown = await host.next((message) => message.phase === 'countdown');
    const guestCountdown = await guest.next((message) => message.phase === 'countdown');
    assert.equal(hostCountdown.question, null);
    assert.equal(guestCountdown.countdownDeadline, hostCountdown.countdownDeadline);
    host.send({type: 'answer', value: 'Caroline'});
    const blocked = await host.next((message) => message.type === 'error');
    assert.match(blocked.error, /No question to answer/);
    clock += 3000;
    server.party.tick();
    const question = await host.next((message) => message.phase === 'question');
    const guestQuestion = await guest.next((message) => message.phase === 'question');
    assert.equal(question.question.deadline, guestQuestion.question.deadline);
    assert.equal(question.question.remainingMs, 5000);
    host.send({type: 'answer', value: songFor(question.question).answer});
    guest.send({type: 'answer', value: 'nope'});
    const reveal = await host.next((message) => message.phase === 'reveal' || message.phase === 'results');
    assert.equal(reveal.you.score, 100);
  } finally {
    host.close();
    guest.close();
    server.closeAllConnections();
    await new Promise((resolve) => server.close(resolve));
  }
});

test('an old-only room starts immediately with the first question, matching live 1.0.5', () => {
  const {sockets, clock} = setup({countdownSupport: false, options: {easyMs: PARTY_EASY_MS}});
  sockets[0].emit({type: 'start'});
  const host = sockets[0].latest();
  const guest = sockets[1].latest();
  assert.equal(host.phase, 'question');
  assert.equal(guest.phase, 'question');
  assert.ok(host.question.clue);
  assert.equal(host.question.clue, guest.question.clue);
  assert.equal(host.question.deadline, clock.now + PARTY_EASY_MS);
  assert.equal(host.countdownDeadline, null);
  assert.equal(host.countdownRemainingMs, 0);
  const song = songFor(host.question);
  sockets[0].emit({type: 'answer', value: song.answer});
  assert.equal(sockets[0].latest().you.score, 100);
});

test('a mixed room skips the countdown so every phone gets the question together', () => {
  const {sockets, clock} = setup({
    countdownSupport: [true, false],
    options: {easyMs: PARTY_EASY_MS},
  });
  sockets[0].emit({type: 'start'});
  const host = sockets[0].latest();
  const guest = sockets[1].latest();
  assert.equal(host.phase, 'question');
  assert.equal(guest.phase, 'question');
  assert.equal(host.question.clue, guest.question.clue);
  assert.equal(host.question.deadline, guest.question.deadline);
  assert.equal(host.question.deadline, clock.now + PARTY_EASY_MS);
  assert.equal(host.countdownDeadline, null);
  sockets[1].emit({type: 'answer', value: songFor(guest.question).answer});
  assert.equal(sockets[1].latest().you.score, 100);
});

test('play again in a mixed room also starts immediately', () => {
  const {hub, sockets, clock} = setup({
    countdownSupport: [true, false],
    options: {easyMs: 100, revealMs: 10},
  });
  sockets[0].emit({type: 'start'});
  assert.equal(sockets[0].latest().phase, 'question');
  for (let life = 0; life < 3; life++) {
    const state = sockets[0].latest();
    sockets[0].emit({type: 'answer', value: songFor(state.question).answer});
    clock.now += 150;
    hub.tick();
    if (life < 2) {
      clock.now += 20;
      hub.tick();
    }
  }
  assert.equal(sockets[0].latest().phase, 'results');
  sockets[0].emit({type: 'playAgain'});
  const again = sockets[0].latest();
  assert.equal(again.phase, 'question');
  assert.ok(again.question.clue);
  assert.equal(again.countdownDeadline, null);
});

test('reconnect can announce countdown support for a later rematch', () => {
  const {hub, sockets, created} = setup({countdownSupport: [true, false]});
  const token = sockets[1].messages.find((message) => message.type === 'welcome').token;
  sockets[1].close();
  const resumed = new FakeSocket();
  hub.attach(resumed);
  resumed.emit({type: 'reconnect', code: created.code, token, countdown: true});
  sockets[0].emit({type: 'start'});
  assert.equal(sockets[0].latest().phase, 'countdown');
  assert.equal(resumed.latest().phase, 'countdown');
});
