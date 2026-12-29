import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {createGameServer} from './api.mjs';

const catalog = JSON.parse(readFileSync(new URL('./songs.json', import.meta.url)));

class Client {
  constructor(url) {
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

  next(match, timeout = 8000) {
    const found = [...this.messages].reverse().find(match);
    if (found) return Promise.resolve(found);
    return this.waitFor(match, timeout);
  }

  waitFor(match, timeout = 8000) {
    return new Promise((resolve, reject) => {
      const timer = setTimeout(() => reject(new Error('Timed out in party e2e')), timeout);
      const waiter = {
        match,
        resolve: (data) => {
          clearTimeout(timer);
          resolve(data);
        },
      };
      this.waiters.push(waiter);
      const found = [...this.messages].reverse().find(match);
      if (found) {
        this.waiters = this.waiters.filter((entry) => entry !== waiter);
        waiter.resolve(found);
      }
    });
  }

  close() {
    this.socket.close();
  }
}

function songFor(question) {
  return catalog.find((song) => song.clue === question.clue && song.artist === question.artist);
}

test('twenty phones play a full party game to a single winner', async () => {
  const server = createGameServer({
    songs: catalog,
    partyOptions: {easyMs: 5000, revealMs: 80, idleMs: 60_000, countdownMs: 50},
  });
  await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
  const url = `ws://127.0.0.1:${server.address().port}/party`;
  const names = [
    'Ada', 'Bea', 'Cy', 'Dee', 'Eve', 'Fay', 'Gus', 'Hal', 'Ivy', 'Jan',
    'Kit', 'Lou', 'Max', 'Ned', 'Ora', 'Pip', 'Quin', 'Rae', 'Sol', 'Tess',
  ];
  const clients = names.map(() => new Client(url));
  try {
    await Promise.all(clients.map((client) => client.ready));
    clients[0].send({type: 'create', name: names[0], difficulty: 'easy', category: 'All', countdown: true});
    const created = await clients[0].next((message) => message.type === 'welcome');
    assert.equal(created.players.length, 1);
    for (let i = 1; i < clients.length; i++) {
      clients[i].send({type: 'join', code: created.qr, name: names[i], countdown: true});
      await clients[i].next((message) => message.type === 'welcome');
    }
    const lobby = await clients[0].next((message) => message.players.length === 20);
    assert.equal(lobby.phase, 'lobby');
    assert.equal(lobby.maxPlayers, 20);
    clients[0].send({type: 'start'});
    const seen = new Set();
    let guard = 0;
    while (guard++ < 80) {
      const states = await Promise.all(
        clients.map((client) =>
          client.messages.some((message) => message.phase === 'results')
            ? client.next((message) => message.phase === 'results')
            : client.next((message) => message.phase === 'question' || message.phase === 'results'),
        ),
      );
      if (states[0].phase === 'results') break;
      const question = states[0].question;
      for (const state of states) {
        assert.equal(state.question.clue, question.clue);
        assert.deepEqual(state.question.choices, question.choices);
        assert.equal(state.question.deadline, question.deadline);
        assert.equal(state.question.answer, undefined);
      }
      seen.add(`${question.clue}|${question.artist}`);
      const song = songFor(question);
      assert.ok(song);
      for (let i = 0; i < clients.length; i++) {
        const you = states[i].you;
        if (you.eliminated) continue;
        const miss = question.choices.find((choice) => choice !== song.answer) ?? 'nope';
        // Keep Ada alive and knock everyone else out over three shared questions.
        const value = i === 0 ? song.answer : miss;
        clients[i].send({type: 'answer', value});
      }
      await Promise.all(
        clients.map((client) =>
          client.next((message) => message.phase === 'reveal' || message.phase === 'results'),
        ),
      );
      for (const client of clients) {
        client.messages = client.messages.filter((message) => message.phase === 'results');
      }
    }
    const results = await Promise.all(clients.map((client) => client.next((message) => message.phase === 'results')));
    for (const state of results) {
      assert.equal(state.result, 'Ada wins');
      assert.equal(state.winner, 'Ada');
      assert.equal(state.standings[0].name, 'Ada');
      assert.equal(state.standings.length, 20);
      assert.ok(state.standings.slice(1).every((row) => row.eliminated));
    }
    const places = results[0].standings.map((row) => row.name);
    assert.equal(places[0], 'Ada');
    assert.deepEqual(new Set(places).size, 20);
    assert.ok(seen.size >= 3);
  } finally {
    for (const client of clients) client.close();
    server.closeAllConnections();
    await new Promise((resolve) => server.close(resolve));
  }
});
