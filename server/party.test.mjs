import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {createGameServer} from './api.mjs';
import {easyChoices, normalizeRoomCode, partySpeedPoints, songInCategory} from './party.mjs';

const catalog = JSON.parse(readFileSync(new URL('./songs.json', import.meta.url)));
const songs = catalog.slice(0, 40);

function wait(ms) {
  return new Promise((resolve) => setTimeout(resolve, ms));
}

async function listen(options = {}) {
  const server = createGameServer({
    songs,
    ...options,
    partyOptions: {countdownMs: 0, ...options.partyOptions},
  });
  await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
  const {port} = server.address();
  return {server, url: `ws://127.0.0.1:${port}/party`, http: `http://127.0.0.1:${port}`};
}

async function close(server) {
  server.closeAllConnections();
  await new Promise((resolve) => server.close(resolve));
}

class Client {
  constructor(url) {
    this.url = url;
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
      const waiter = {
        match,
        resolve: (data) => {
          clearTimeout(timer);
          resolve(data);
        },
      };
      const existing = this.messages.find(match);
      if (existing) {
        waiter.resolve(existing);
        return;
      }
      this.waiters.push(waiter);
    });
  }

  waitFor(match, timeout = 2000) {
    const latest = this.messages.at(-1);
    if (latest && match(latest)) return Promise.resolve(latest);
    return new Promise((resolve, reject) => {
      const timer = setTimeout(() => reject(new Error('Timed out waiting for party message')), timeout);
      this.waiters.push({
        match,
        resolve: (data) => {
          clearTimeout(timer);
          resolve(data);
        },
      });
    });
  }

  latestState() {
    return [...this.messages].reverse().find((message) => message.type === 'state' || message.type === 'welcome');
  }

  close() {
    this.socket.close();
  }
}

test('room codes skip confusable characters and QR payloads normalize', () => {
  assert.equal(normalizeRoomCode('mbparty:abck'), 'ABCK');
  assert.equal(normalizeRoomCode(' abck '), 'ABCK');
});

test('easy choices are identical for the same seeded question', () => {
  const song = songs[0];
  let seed = 7;
  const rng = (max) => {
    seed = (seed * 1664525 + 1013904223) >>> 0;
    return seed % max;
  };
  const first = easyChoices(song, 'All', songs, rng);
  seed = 7;
  const second = easyChoices(song, 'All', songs, rng);
  assert.deepEqual(first, second);
  assert.equal(first.length, 4);
  assert.ok(first.includes(song.answer));
});

test('genre decade categories filter the party deck', () => {
  const sample = catalog.find((song) => song.genres?.includes('R&B') && song.decade === '90s');
  assert.ok(sample);
  assert.equal(songInCategory(sample, 'R&B · 90s'), true);
  assert.equal(songInCategory(sample, 'Country · 90s'), false);
});

test('R&B and decade rooms can be hosted, joined, and started', async () => {
  const decades = ['R&B', 'R&B · 80s', 'R&B · 90s', 'R&B · 2000s', 'R&B · 2010s', 'R&B · 2020s'];
  for (const category of decades) {
    const pool = catalog.filter((song) => songInCategory(song, category));
    assert.ok(pool.length >= 20, `${category} ${pool.length}`);
  }
  const {server, url} = await listen({songs: catalog});
  const host = new Client(url);
  const guest = new Client(url);
  try {
    await Promise.all([host.ready, guest.ready]);
    host.send({type: 'create', name: 'Kapz', difficulty: 'easy', category: 'R&B'});
    const created = await host.next((message) => message.type === 'welcome');
    assert.equal(created.category, 'R&B');
    guest.send({type: 'join', code: created.code, name: 'Bea'});
    await guest.next((message) => message.type === 'welcome');
    host.send({type: 'configure', category: 'R&B · 90s'});
    const configured = await host.next((message) => message.category === 'R&B · 90s');
    assert.equal(configured.category, 'R&B · 90s');
    host.send({type: 'start'});
    const question = await host.next((message) => message.phase === 'question');
    const song = catalog.find(
      (entry) => entry.clue === question.question.clue && entry.artist === question.question.artist,
    );
    assert.ok(song);
    assert.equal(songInCategory(song, 'R&B · 90s'), true);
  } finally {
    host.close();
    guest.close();
    await close(server);
  }
});

test('host creates a room, guests join, lobby stays live, late join is blocked', async () => {
  const {server, url} = await listen();
  const host = new Client(url);
  const guest = new Client(url);
  try {
    await Promise.all([host.ready, guest.ready]);
    host.send({type: 'create', name: 'Ada', difficulty: 'easy', category: 'All'});
    const created = await host.next((message) => message.type === 'welcome');
    assert.match(created.code, /^[ABCDEFGHJKMNPQRSTUVWXYZ]{4}$/);
    assert.equal(created.qr, `MBPARTY:${created.code}`);
    assert.equal(created.players.length, 1);
    guest.send({type: 'join', code: created.code.toLowerCase(), name: 'Bea'});
    const joined = await guest.next((message) => message.type === 'welcome');
    assert.equal(joined.players.length, 2);
    await host.next((message) => message.type === 'state' && message.players.length === 2);
    const late = new Client(url);
    await late.ready;
    host.send({type: 'start'});
    await host.next((message) => message.phase === 'question');
    late.send({type: 'join', code: created.code, name: 'Cy'});
    const blocked = await late.next((message) => message.type === 'error');
    assert.match(blocked.error, /already started/i);
    late.close();
  } finally {
    host.close();
    guest.close();
    await close(server);
  }
});

test('duplicate names, full rooms, and missing rooms are rejected', async () => {
  const {server, url} = await listen();
  const clients = [];
  try {
    const host = new Client(url);
    clients.push(host);
    await host.ready;
    host.send({type: 'create', name: 'Ada'});
    const created = await host.next((message) => message.type === 'welcome');
    const dup = new Client(url);
    clients.push(dup);
    await dup.ready;
    dup.send({type: 'join', code: created.code, name: 'ada'});
    assert.match((await dup.next((message) => message.type === 'error')).error, /taken/i);
    for (let i = 0; i < 19; i++) {
      const guest = new Client(url);
      clients.push(guest);
      await guest.ready;
      guest.send({type: 'join', code: created.code, name: `P${i}`});
      const joined = await guest.next((message) => message.type === 'welcome', 4000);
      assert.equal(joined.players.length, i + 2);
    }
    const extra = new Client(url);
    clients.push(extra);
    await extra.ready;
    extra.send({type: 'join', code: created.code, name: 'Late'});
    assert.match((await extra.next((message) => message.type === 'error')).error, /full/i);
    extra.send({type: 'join', code: 'ZZZZ', name: 'Nobody'});
    assert.match((await extra.next((message) => message.type === 'error' && /not found/i.test(message.error))).error, /not found/i);
  } finally {
    for (const client of clients) client.close();
    await close(server);
  }
});

test('every phone sees the same question, choices, and deadline', async () => {
  const {server, url} = await listen({partyOptions: {easyMs: 5000, revealMs: 40}});
  const host = new Client(url);
  const guest = new Client(url);
  try {
    await Promise.all([host.ready, guest.ready]);
    host.send({type: 'create', name: 'Ada', difficulty: 'easy', category: 'Classics'});
    const created = await host.next((message) => message.type === 'welcome');
    guest.send({type: 'join', code: created.code, name: 'Bea'});
    await guest.next((message) => message.type === 'welcome');
    host.send({type: 'start'});
    const hostQ = await host.next((message) => message.phase === 'question');
    const guestQ = await guest.next((message) => message.phase === 'question');
    assert.equal(hostQ.question.clue, guestQ.question.clue);
    assert.equal(hostQ.question.artist, guestQ.question.artist);
    assert.deepEqual(hostQ.question.choices, guestQ.question.choices);
    assert.equal(hostQ.question.deadline, guestQ.question.deadline);
    assert.equal(hostQ.question.answer, undefined);
    assert.equal(hostQ.question.choices.length, 4);
    const song = songs.find(
      (entry) => entry.clue === hostQ.question.clue && entry.artist === hostQ.question.artist,
    );
    host.send({type: 'answer', value: song.answer});
    guest.send({type: 'answer', value: 'nope'});
    const reveal = await host.next((message) => message.phase === 'reveal' || message.phase === 'results');
    const guestReveal = await guest.next((message) => message.phase === 'reveal' || message.phase === 'results');
    assert.equal(reveal.question.answer, song.answer);
    assert.equal(guestReveal.players.find((player) => player.name === 'Bea').lives, 2);
    assert.equal(reveal.players.find((player) => player.name === 'Ada').score, partySpeedPoints(1));
    assert.equal(reveal.scoring, 'speed');
    assert.equal(reveal.you.lastRank, 1);
  } finally {
    host.close();
    guest.close();
    await close(server);
  }
});

test('timeouts cost a life and three misses eliminate a player', async () => {
  let clock = 1000;
  const {server, url} = await listen({
    now: () => clock,
    partyOptions: {easyMs: 100, revealMs: 10, idleMs: 60_000},
  });
  const host = new Client(url);
  const guest = new Client(url);
  try {
    await Promise.all([host.ready, guest.ready]);
    host.send({type: 'create', name: 'Ada'});
    const created = await host.next((message) => message.type === 'welcome');
    guest.send({type: 'join', code: created.code, name: 'Bea'});
    await guest.next((message) => message.type === 'welcome');
    host.send({type: 'start'});
    let question = await host.next((message) => message.phase === 'question');
    for (let life = 0; life < 3; life++) {
      const song = songs.find(
        (entry) => entry.clue === question.question.clue && entry.artist === question.question.artist,
      );
      guest.send({type: 'answer', value: song.answer});
      await host.waitFor((message) => message.players?.find((player) => player.name === 'Bea')?.answered === true);
      clock += 150;
      server.party.tick();
      const state = await host.waitFor(
        (message) =>
          (message.phase === 'reveal' || message.phase === 'results') &&
          message.players.find((player) => player.name === 'Ada').lives === 2 - life,
      );
      assert.equal(state.players.find((player) => player.name === 'Bea').lives, 3);
      if (life < 2) {
        clock += 20;
        server.party.tick();
        question = await host.waitFor(
          (message) => message.phase === 'question' && message.question.index === life + 1,
        );
      }
    }
    const results = await host.waitFor((message) => message.phase === 'results');
    assert.equal(results.result, 'Bea wins');
    assert.equal(results.standings[0].name, 'Bea');
    assert.equal(results.standings[1].name, 'Ada');
  } finally {
    host.close();
    guest.close();
    await close(server);
  }
});

test('reconnect restores a locked phone and host migration keeps the room alive', async () => {
  let clock = 5000;
  const {server, url} = await listen({now: () => clock, partyOptions: {hostGraceMs: 50, idleMs: 10_000}});
  const host = new Client(url);
  const guest = new Client(url);
  try {
    await Promise.all([host.ready, guest.ready]);
    host.send({type: 'create', name: 'Ada'});
    const created = await host.next((message) => message.type === 'welcome');
    guest.send({type: 'join', code: created.code, name: 'Bea'});
    const joined = await guest.next((message) => message.type === 'welcome');
    guest.close();
    await host.waitFor((message) => message.players?.some((player) => player.name === 'Bea' && player.connected === false));
    const resumed = new Client(url);
    await resumed.ready;
    resumed.send({type: 'reconnect', code: created.code, token: joined.token});
    const back = await resumed.next((message) => message.type === 'welcome');
    assert.equal(back.you.name, 'Bea');
    assert.equal(back.players.find((player) => player.name === 'Bea').connected, true);
    host.close();
    await resumed.waitFor((message) => message.players?.some((player) => player.name === 'Ada' && player.connected === false));
    clock += 80;
    server.party.tick();
    const migrated = await resumed.waitFor((message) => message.hostId === back.you.id);
    assert.equal(migrated.you.host, true);
    resumed.close();
  } finally {
    await close(server);
  }
});

test('expired rooms disappear after inactivity', async () => {
  let clock = 0;
  const {server, url, http} = await listen({now: () => clock, partyOptions: {idleMs: 1000}});
  const host = new Client(url);
  try {
    await host.ready;
    host.send({type: 'create', name: 'Ada'});
    const created = await host.next((message) => message.type === 'welcome');
    clock = 1500;
    server.party.tick();
    const health = await fetch(`${http}/health`).then((res) => res.json());
    assert.equal(health.status, 'ok');
    assert.equal(health.partyRooms, 0);
    const late = new Client(url);
    await late.ready;
    late.send({type: 'join', code: created.code, name: 'Bea'});
    assert.match((await late.next((message) => message.type === 'error')).error, /not found/i);
    late.close();
  } finally {
    host.close();
    await close(server);
  }
});

test('hard mode accepts a typed answer and play again restarts the same room', async () => {
  const {server, url} = await listen({partyOptions: {hardMs: 4000, revealMs: 30, easyMs: 4000}});
  const host = new Client(url);
  const guest = new Client(url);
  try {
    await Promise.all([host.ready, guest.ready]);
    host.send({type: 'create', name: 'Ada', difficulty: 'hard', category: 'All'});
    const created = await host.next((message) => message.type === 'welcome');
    guest.send({type: 'join', code: created.code, name: 'Bea'});
    await guest.next((message) => message.type === 'welcome');
    host.send({type: 'configure', difficulty: 'hard', category: '90s'});
    await host.next((message) => message.category === '90s' && message.difficulty === 'hard');
    host.send({type: 'start'});
    const question = await host.next((message) => message.phase === 'question');
    assert.equal(question.question.choices, null);
    const song = catalog.find(
      (entry) => entry.clue === question.question.clue && entry.artist === question.question.artist,
    );
    host.send({type: 'answer', value: song.answer});
    guest.send({type: 'answer', value: 'zzzz'});
    await host.waitFor((message) => message.phase === 'reveal' || message.phase === 'results');
    for (let i = 0; i < 8; i++) {
      const state = host.latestState();
      if (state.phase === 'results') break;
      const next = await host.waitFor((message) => message.phase === 'question' || message.phase === 'results');
      if (next.phase === 'results') break;
      const current = catalog.find(
        (entry) => entry.clue === next.question.clue && entry.artist === next.question.artist,
      );
      host.send({type: 'answer', value: current.answer});
      guest.send({type: 'answer', value: 'nope'});
      await host.waitFor((message) => message.phase === 'reveal' || message.phase === 'results');
    }
    const results = await host.next((message) => message.phase === 'results');
    assert.equal(results.result, 'Ada wins');
    assert.equal(results.standings[0].name, 'Ada');
    host.send({type: 'playAgain'});
    const again = await host.waitFor((message) => message.phase === 'question' && message.players.every((player) => player.lives === 3));
    assert.equal(again.code, created.code);
    guest.send({type: 'playAgain'});
    assert.match((await guest.waitFor((message) => message.type === 'error')).error, /host|results/i);
  } finally {
    host.close();
    guest.close();
    await close(server);
  }
});
