import {randomInt, randomUUID} from 'node:crypto';

export const PARTY_MAX_PLAYERS = 20;
export const PARTY_MIN_PLAYERS = 2;
export const PARTY_STARTING_LIVES = 3;
export const PARTY_CODE_ALPHABET = 'ABCDEFGHJKMNPQRSTUVWXYZ';
export const PARTY_QR_PREFIX = 'MBPARTY:';
export const PARTY_IDLE_MS = 20 * 60 * 1000;
export const PARTY_HOST_GRACE_MS = 12 * 1000;
export const PARTY_REVEAL_MS = 4000;
export const PARTY_COUNTDOWN_MS = 3000;
export const PARTY_EASY_MS = 45000;
export const PARTY_HARD_MS = 30000;
export const PARTY_PROTOCOL = 2;
export const PARTY_MODE = 'simultaneous';
export const PARTY_SCORING = 'speed';
// 1st scores 100, then 5 fewer points per place through 18th (15), with 19th
// at 11 and 20th at the 10-point floor so every rank stays strictly decreasing.
export const PARTY_SPEED_POINTS = [
  100, 95, 90, 85, 80, 75, 70, 65, 60, 55, 50, 45, 40, 35, 30, 25, 20, 15, 11, 10,
];

export function partySpeedPoints(rank) {
  const place = Number(rank);
  if (!Number.isInteger(place) || place < 1) return 0;
  return PARTY_SPEED_POINTS[place - 1] ?? PARTY_SPEED_POINTS.at(-1);
}

export function partyPlaceLabel(rank) {
  const place = Number(rank);
  if (!Number.isInteger(place) || place < 1) return '';
  const teen = place % 100;
  if (teen >= 11 && teen <= 13) return `${place}th`;
  switch (place % 10) {
    case 1:
      return `${place}st`;
    case 2:
      return `${place}nd`;
    case 3:
      return `${place}rd`;
    default:
      return `${place}th`;
  }
}

const ERAS = ['Classics', '90s', '2000s', '2010s', '2020s', 'TikTok Songs'];
const GENRES = ['Pop', 'R&B', 'Hip-Hop & Rap', 'Love Songs', 'Rock', 'Country', 'Dance & Club'];
const DECADES = ['80s', '90s', '2000s', '2010s', '2020s'];
const FALLBACKS = {
  1: ['C', 'D', 'G', 'H', 'J', 'K', 'Q', 'V', 'W', 'X', 'Z'],
  2: ['Go', 'Up', 'Me', 'Us', 'Oh', 'La', 'Do', 'Re', 'Mi', 'Fa', 'So', 'Ti'],
  3: ['Jam', 'Gig', 'Mic', 'Hit', 'Pop', 'Rap', 'Dub', 'Mix', 'Wax'],
  4: ['Song', 'Beat', 'Band', 'Tune', 'Jazz', 'Rock', 'Soul', 'Funk', 'Bass', 'Drum'],
  5: ['Music', 'Dance', 'Track', 'Album', 'Lyric', 'Tempo', 'Chord', 'Remix', 'Vinyl', 'Stage'],
  6: ['Melody', 'Rhythm', 'Guitar', 'Chorus', 'Studio', 'Encore', 'Ballad', 'Groove', 'Record', 'Singer'],
  7: ['Harmony', 'Concert', 'Singing', 'Ballads', 'Remixes', 'Anthems', 'Grooves', 'Encores'],
  8: ['Playlist', 'Acoustic', 'Headline', 'Backbeat', 'Downbeat', 'Songbook', 'Overture', 'Choruses'],
  9: ['Orchestra', 'Harmonica', 'Backstage', 'Dancehall', 'Songbirds', 'Nightclub', 'Headliner'],
  10: ['Soundtrack', 'Dancefloor', 'Percussion', 'Headphones', 'Synthesize'],
  11: ['Performance', 'Masterpiece', 'Instruments', 'Chartbuster', 'Microphones'],
  12: ['Instrumental', 'Crowdpleaser', 'Orchestrated', 'Loudspeakers', 'Charttoppers'],
};

export function normalizeRoomCode(value) {
  const raw = String(value ?? '')
    .trim()
    .toUpperCase()
    .replace(new RegExp(`^${PARTY_QR_PREFIX}`), '');
  return raw.replace(/[^A-Z]/g, '');
}

export function qrPayload(code) {
  return `${PARTY_QR_PREFIX}${code}`;
}

export function songInCategory(song, category) {
  if (!category || category === 'All') return true;
  if (category.includes(' · ')) {
    const [genre, decade] = category.split(' · ');
    return matchesGenre(song, genre) && song.decade === decade;
  }
  if (category === 'Classics') return song.category === 'Classics' || song.decade === 'Classics';
  if (DECADES.includes(category)) return song.decade === category || song.category === category;
  return (
    song.category === category ||
    (Array.isArray(song.genres) && song.genres.includes(category)) ||
    song.decade === category
  );
}

function matchesGenre(song, genre) {
  return song.category === genre || (Array.isArray(song.genres) && song.genres.includes(genre));
}

function matchAnswerCase(word, answer) {
  if (!word || !answer) return word;
  if (answer === answer.toUpperCase() && answer !== answer.toLowerCase()) return word.toUpperCase();
  if (answer === answer.toLowerCase()) return word.toLowerCase();
  return word[0].toUpperCase() + word.slice(1).toLowerCase();
}

function shuffle(list, rng) {
  const copy = [...list];
  for (let i = copy.length - 1; i > 0; i--) {
    const j = rng(i + 1);
    [copy[i], copy[j]] = [copy[j], copy[i]];
  }
  return copy;
}

function takeDistractors(pool, answer, taken, distractors, rng) {
  if (distractors.length >= 3) return;
  const candidates = [];
  const seen = new Set(taken);
  for (const other of pool) {
    if (other.answer.length !== answer.length) continue;
    const key = other.answer.toLowerCase();
    if (seen.has(key)) continue;
    seen.add(key);
    candidates.push(other.answer);
  }
  for (const candidate of shuffle(candidates, rng)) {
    if (distractors.length >= 3) break;
    taken.add(candidate.toLowerCase());
    distractors.push(matchAnswerCase(candidate, answer));
  }
}

export function easyChoices(song, category, catalog, rng) {
  const answer = song.answer;
  const taken = new Set([answer.toLowerCase()]);
  const distractors = [];
  const preferred = !category || category === 'All' ? song.category : category;
  takeDistractors(
    catalog.filter((other) => songInCategory(other, preferred)),
    answer,
    taken,
    distractors,
    rng,
  );
  takeDistractors(catalog, answer, taken, distractors, rng);
  if (distractors.length < 3) {
    for (const word of shuffle(FALLBACKS[answer.length] ?? [], rng)) {
      if (distractors.length >= 3) break;
      if (word.length !== answer.length) continue;
      const key = word.toLowerCase();
      if (taken.has(key)) continue;
      taken.add(key);
      distractors.push(matchAnswerCase(word, answer));
    }
  }
  return shuffle([answer, ...distractors], rng);
}

function distance(a, b) {
  const row = Array.from({length: b.length + 1}, (_, i) => i);
  for (let i = 0; i < a.length; i++) {
    let last = i + 1;
    for (let j = 0; j < b.length; j++) {
      const next = Math.min(row[j + 1] + 1, last + 1, row[j] + (a[i] === b[j] ? 0 : 1));
      row[j] = last;
      last = next;
    }
    row[b.length] = last;
  }
  return row[b.length];
}

export function answersMatch(value, answer, difficulty) {
  const got = String(value ?? '')
    .trim()
    .toLowerCase();
  const want = String(answer ?? '').toLowerCase();
  if (!got) return false;
  if (got === want) return true;
  if (difficulty !== 'hard' || want.length < 4 || Math.abs(got.length - want.length) > 1) return false;
  return distance(got, want) <= 1;
}

function cleanName(value) {
  const name = String(value ?? '')
    .trim()
    .replace(/\s+/g, ' ')
    .slice(0, 16);
  return name;
}

function cleanCategory(value) {
  const category = String(value ?? 'All').trim() || 'All';
  if (category === 'All' || ERAS.includes(category) || GENRES.includes(category) || DECADES.includes(category)) {
    return category;
  }
  if (category.includes(' · ')) {
    const [genre, decade] = category.split(' · ');
    if (GENRES.includes(genre) && DECADES.includes(decade)) return category;
  }
  return 'All';
}

function cleanDifficulty(value) {
  return value === 'hard' ? 'hard' : 'easy';
}

export class PartyHub {
  constructor({
    now = Date.now,
    songs = [],
    random = randomInt,
    idleMs = PARTY_IDLE_MS,
    hostGraceMs = PARTY_HOST_GRACE_MS,
    revealMs = PARTY_REVEAL_MS,
    countdownMs = PARTY_COUNTDOWN_MS,
    easyMs = PARTY_EASY_MS,
    hardMs = PARTY_HARD_MS,
  } = {}) {
    this.now = now;
    this.songs = songs;
    this.random = random;
    this.idleMs = idleMs;
    this.hostGraceMs = hostGraceMs;
    this.revealMs = revealMs;
    this.countdownMs = countdownMs;
    this.easyMs = easyMs;
    this.hardMs = hardMs;
    this.rooms = new Map();
    this.sockets = new Map();
  }

  roomCount() {
    return this.rooms.size;
  }

  attach(socket) {
    const session = {socket, room: null, player: null};
    this.sockets.set(socket, session);
    socket.onmessage = (raw) => this.#onMessage(session, raw);
    socket.onclose = () => this.#onClose(session);
  }

  tick() {
    const now = this.now();
    for (const [code, room] of this.rooms) {
      if (now - room.lastActive > this.idleMs) {
        this.#closeRoom(room, 'Room expired');
        this.rooms.delete(code);
        continue;
      }
      this.#maybeMigrateHost(room, now);
      if (room.phase === 'countdown' && now >= room.countdownUntil) this.#dealQuestion(room, now);
      else if (room.phase === 'question' && now >= room.deadline) this.#resolveQuestion(room, now);
      else if (room.phase === 'reveal' && now >= room.revealUntil) this.#advanceAfterReveal(room, now);
    }
  }

  #rng(max) {
    return this.random(max);
  }

  #code() {
    for (let attempt = 0; attempt < 40; attempt++) {
      let code = '';
      for (let i = 0; i < 4; i++) code += PARTY_CODE_ALPHABET[this.#rng(PARTY_CODE_ALPHABET.length)];
      if (!this.rooms.has(code)) return code;
    }
    throw new Error('Could not allocate a room code');
  }

  #send(player, payload) {
    if (player?.socket && !player.socket.closed) player.socket.send(JSON.stringify(payload));
  }

  #error(session, error) {
    session.socket.send(JSON.stringify({type: 'error', error}));
  }

  #touch(room) {
    room.lastActive = this.now();
  }

  #playerByToken(room, token) {
    return room.players.find((player) => player.token === token) ?? null;
  }

  #living(room) {
    return room.players.filter((player) => player.lives > 0 && !player.left);
  }

  #connected(room) {
    return room.players.filter((player) => player.connected && !player.left);
  }

  #broadcast(room) {
    for (const player of room.players) {
      if (player.connected) this.#send(player, {type: 'state', ...this.snapshot(room, player)});
    }
  }

  snapshot(room, viewer) {
    const now = this.now();
    const question = room.question
      ? {
          index: room.question.index,
          clue: room.question.clue,
          artist: room.question.artist,
          category: room.question.category,
          mask: room.question.mask,
          choices: room.question.choices,
          deadline: room.deadline,
          remainingMs: Math.max(0, room.deadline - now),
          answer: room.phase === 'reveal' || room.phase === 'results' ? room.question.answer : undefined,
          title: room.phase === 'reveal' || room.phase === 'results' ? room.question.title : undefined,
        }
      : null;
    return {
      code: room.code,
      qr: qrPayload(room.code),
      phase: room.phase,
      hostId: room.hostId,
      difficulty: room.difficulty,
      category: room.category,
      you: viewer
        ? {
            id: viewer.id,
            name: viewer.name,
            host: viewer.id === room.hostId,
            lives: viewer.lives,
            score: viewer.score,
            answered: viewer.answered,
            lastCorrect: viewer.lastCorrect,
            lastRank: viewer.lastRank,
            lastPoints: viewer.lastPoints,
            eliminated: viewer.lives <= 0,
            left: viewer.left,
          }
        : null,
      players: room.players
        .filter((player) => !player.left || room.phase !== 'lobby')
        .map((player) => ({
          id: player.id,
          name: player.name,
          host: player.id === room.hostId,
          lives: player.lives,
          score: player.score,
          connected: player.connected,
          answered: player.answered,
          lastCorrect: room.phase === 'reveal' || room.phase === 'results' ? player.lastCorrect : undefined,
          lastRank: player.lastRank,
          lastPoints: player.lastPoints,
          leading: this.#leaderIds(room).includes(player.id),
          eliminated: player.lives <= 0,
          left: player.left,
        })),
      question,
      countdownDeadline: room.phase === 'countdown' ? room.countdownUntil : null,
      countdownRemainingMs:
        room.phase === 'countdown' ? Math.max(0, room.countdownUntil - now) : 0,
      reveal: room.phase === 'reveal' ? room.lastReveal : null,
      result: room.phase === 'results' ? room.result : null,
      standings: room.phase === 'results' ? room.standings : null,
      winner: room.phase === 'results' ? room.winner : null,
      protocol: PARTY_PROTOCOL,
      mode: PARTY_MODE,
      scoring: PARTY_SCORING,
      speedPoints: PARTY_SPEED_POINTS,
      maxPlayers: PARTY_MAX_PLAYERS,
      minPlayers: PARTY_MIN_PLAYERS,
      leaderIds: this.#leaderIds(room),
    };
  }

  #leaderIds(room) {
    const seated = room.players.filter((player) => !player.left);
    if (!seated.length) return [];
    const top = Math.max(...seated.map((player) => player.score));
    if (top <= 0) return [];
    return seated.filter((player) => player.score === top).map((player) => player.id);
  }

  #welcome(session, room, player) {
    session.room = room;
    session.player = player;
    player.socket = session.socket;
    player.connected = true;
    player.disconnectedAt = null;
    this.#send(player, {
      type: 'welcome',
      token: player.token,
      ...this.snapshot(room, player),
    });
    this.#broadcast(room);
  }

  #onMessage(session, raw) {
    let body;
    try {
      body = JSON.parse(raw);
    } catch {
      return this.#error(session, 'Invalid JSON');
    }
    if (!body || typeof body !== 'object' || Array.isArray(body)) return this.#error(session, 'Invalid message');
    try {
      this.tick();
      switch (body.type) {
        case 'create':
          return this.#create(session, body);
        case 'join':
          return this.#join(session, body);
        case 'reconnect':
          return this.#reconnect(session, body);
        case 'configure':
          return this.#configure(session, body);
        case 'start':
          return this.#start(session);
        case 'answer':
          return this.#answer(session, body);
        case 'playAgain':
          return this.#playAgain(session);
        case 'leave':
          return this.#leave(session);
        case 'ping':
          session.socket.send(JSON.stringify({type: 'pong', now: this.now()}));
          return;
        default:
          return this.#error(session, 'Unknown message');
      }
    } catch (error) {
      this.#error(session, error.message || 'Server error');
    }
  }

  #create(session, body) {
    if (session.room) throw new Error('Already in a room');
    if (this.rooms.size >= 500) throw new Error('Capacity reached');
    const name = cleanName(body.name);
    if (!name) throw new Error('Enter a name');
    const room = {
      code: this.#code(),
      hostId: null,
      difficulty: cleanDifficulty(body.difficulty),
      category: cleanCategory(body.category),
      phase: 'lobby',
      players: [],
      deck: [],
      index: 0,
      question: null,
      deadline: 0,
      countdownUntil: 0,
      revealUntil: 0,
      lastReveal: null,
      result: null,
      standings: null,
      winner: null,
      eliminationOrder: [],
      lastActive: this.now(),
      hostGoneAt: null,
      answerSeq: 0,
      correctCount: 0,
    };
    const player = this.#makePlayer(name);
    this.#announceCountdown(player, body);
    room.hostId = player.id;
    room.players.push(player);
    this.rooms.set(room.code, room);
    this.#welcome(session, room, player);
  }

  #join(session, body) {
    if (session.room) throw new Error('Already in a room');
    const code = normalizeRoomCode(body.code);
    const room = this.rooms.get(code);
    if (!room) throw new Error('Room not found');
    if (room.phase !== 'lobby') throw new Error('Game already started');
    if (room.players.filter((player) => !player.left).length >= PARTY_MAX_PLAYERS) throw new Error('Room is full');
    const name = cleanName(body.name);
    if (!name) throw new Error('Enter a name');
    if (room.players.some((player) => !player.left && player.name.toLowerCase() === name.toLowerCase())) {
      throw new Error('That name is taken');
    }
    const player = this.#makePlayer(name);
    this.#announceCountdown(player, body);
    room.players.push(player);
    this.#touch(room);
    this.#welcome(session, room, player);
  }

  #reconnect(session, body) {
    const code = normalizeRoomCode(body.code);
    const room = this.rooms.get(code);
    if (!room) throw new Error('Room expired or missing');
    const player = this.#playerByToken(room, body.token);
    if (!player || player.left) throw new Error('Could not reconnect');
    const previous = player.socket;
    player.socket = session.socket;
    if (previous && previous !== session.socket && !previous.closed) previous.close();
    this.#announceCountdown(player, body);
    if (player.id === room.hostId) room.hostGoneAt = null;
    this.#touch(room);
    this.#welcome(session, room, player);
  }

  #configure(session, body) {
    const {room, player} = this.#require(session);
    if (player.id !== room.hostId) throw new Error('Only the host can change settings');
    if (room.phase !== 'lobby') throw new Error('Game already started');
    if (body.difficulty) room.difficulty = cleanDifficulty(body.difficulty);
    if (body.category) room.category = cleanCategory(body.category);
    this.#touch(room);
    this.#broadcast(room);
  }

  #start(session) {
    const {room, player} = this.#require(session);
    if (player.id !== room.hostId) throw new Error('Only the host can start');
    if (room.phase !== 'lobby' && room.phase !== 'results') throw new Error('Game already started');
    const seated = room.players.filter((entry) => !entry.left);
    if (seated.length < PARTY_MIN_PLAYERS) throw new Error('Need at least 2 players');
    this.#beginGame(room);
  }

  #playAgain(session) {
    const {room, player} = this.#require(session);
    if (player.id !== room.hostId) throw new Error('Only the host can start another game');
    if (room.phase !== 'results') throw new Error('Wait for the results');
    const seated = room.players.filter((entry) => !entry.left);
    if (seated.length < PARTY_MIN_PLAYERS) throw new Error('Need at least 2 players');
    this.#beginGame(room);
  }

  #beginGame(room) {
    const pool = this.songs.filter((song) => songInCategory(song, room.category));
    if (!pool.length) throw new Error('No songs in that category');
    room.deck = shuffle(pool, (max) => this.#rng(max));
    room.index = 0;
    room.eliminationOrder = [];
    room.result = null;
    room.standings = null;
    room.winner = null;
    room.lastReveal = null;
    for (const player of room.players) {
      if (player.left) continue;
      player.lives = PARTY_STARTING_LIVES;
      player.score = 0;
      player.streak = 0;
      player.answered = false;
      player.answer = null;
      player.lastCorrect = null;
      player.lastRank = null;
      player.lastPoints = 0;
      player.answerSeq = 0;
    }
    this.#touch(room);
    if (this.countdownMs > 0 && this.#roomSupportsCountdown(room)) {
      this.#beginCountdown(room, this.now());
      return;
    }
    this.#dealQuestion(room, this.now());
  }

  #roomSupportsCountdown(room) {
    const seated = room.players.filter((player) => !player.left);
    return seated.length > 0 && seated.every((player) => player.supportsCountdown);
  }

  #announceCountdown(player, body) {
    if (body?.countdown === true) player.supportsCountdown = true;
  }

  #beginCountdown(room, now) {
    room.phase = 'countdown';
    room.question = null;
    room.deadline = 0;
    room.countdownUntil = now + this.countdownMs;
    room.revealUntil = 0;
    room.lastReveal = null;
    room.answerSeq = 0;
    room.correctCount = 0;
    for (const player of room.players) {
      player.answered = player.lives <= 0 || player.left;
      player.answer = null;
      player.lastCorrect = null;
      player.lastRank = null;
      player.lastPoints = 0;
      player.answerSeq = 0;
    }
    this.#broadcast(room);
  }

  #dealQuestion(room, now) {
    if (room.index >= room.deck.length) {
      this.#finish(room);
      return;
    }
    const song = room.deck[room.index];
    const rng = (max) => this.#rng(max);
    const choices =
      room.difficulty === 'easy' ? easyChoices(song, room.category, this.songs, rng) : null;
    room.question = {
      index: room.index,
      clue: song.clue,
      answer: song.answer,
      artist: song.artist,
      category: song.category,
      title: song.clue.replace('___', song.answer),
      mask: song.answer
        .toUpperCase()
        .split('')
        .map(() => '_')
        .join(' '),
      choices,
    };
    room.phase = 'question';
    room.deadline = now + (room.difficulty === 'hard' ? this.hardMs : this.easyMs);
    room.countdownUntil = 0;
    room.revealUntil = 0;
    room.answerSeq = 0;
    room.correctCount = 0;
    for (const player of room.players) {
      player.answered = player.lives <= 0 || player.left;
      player.answer = null;
      player.lastCorrect = null;
      player.lastRank = null;
      player.lastPoints = 0;
      player.answerSeq = 0;
    }
    this.#broadcast(room);
  }

  #answer(session, body) {
    const {room, player} = this.#require(session);
    if (room.phase !== 'question') throw new Error('No question to answer');
    if (player.lives <= 0 || player.left) throw new Error('You are out');
    if (player.answered) throw new Error('Already answered');
    if (typeof body.value !== 'string' || body.value.length > 100) throw new Error('Invalid answer');
    player.answered = true;
    player.answer = body.value;
    player.answerSeq = ++room.answerSeq;
    const correct = answersMatch(player.answer, room.question.answer, room.difficulty);
    player.lastCorrect = correct;
    if (correct) {
      room.correctCount += 1;
      player.lastRank = room.correctCount;
      player.lastPoints = partySpeedPoints(player.lastRank);
      player.score += player.lastPoints;
      player.streak += 1;
    } else {
      player.lastRank = null;
      player.lastPoints = 0;
      player.streak = 0;
    }
    this.#touch(room);
    const waiting = this.#living(room).filter((entry) => !entry.answered);
    if (!waiting.length) this.#resolveQuestion(room, this.now());
    else this.#broadcast(room);
  }

  #resolveQuestion(room, now) {
    if (room.phase !== 'question' || !room.question) return;
    const results = [];
    for (const player of this.#living(room)) {
      const timedOut = !player.answered;
      const correct = !timedOut && player.lastCorrect === true;
      if (timedOut) {
        player.lastCorrect = false;
        player.lastRank = null;
        player.lastPoints = 0;
        player.streak = 0;
      }
      if (!correct) {
        player.lives = Math.max(0, player.lives - 1);
        if (player.lives <= 0 && !room.eliminationOrder.includes(player.id)) {
          room.eliminationOrder.push(player.id);
        }
      }
      results.push({
        id: player.id,
        name: player.name,
        correct,
        timedOut,
        rank: correct ? player.lastRank : null,
        points: correct ? player.lastPoints : 0,
        score: player.score,
        lives: player.lives,
        eliminated: player.lives <= 0,
      });
    }
    const placements = [...results].sort((a, b) => {
      if (a.correct !== b.correct) return a.correct ? -1 : 1;
      if (a.correct && b.correct) return (a.rank ?? 99) - (b.rank ?? 99);
      if (a.timedOut !== b.timedOut) return a.timedOut ? 1 : -1;
      return a.name.localeCompare(b.name);
    });
    room.lastReveal = {
      answer: room.question.answer,
      title: room.question.title,
      artist: room.question.artist,
      results,
      placements,
    };
    room.phase = 'reveal';
    room.revealUntil = now + this.revealMs;
    this.#touch(room);
    if (this.#living(room).length <= 1) {
      this.#finish(room);
      return;
    }
    this.#broadcast(room);
  }

  #advanceAfterReveal(room, now) {
    if (this.#living(room).length <= 1) {
      this.#finish(room);
      return;
    }
    room.index += 1;
    this.#dealQuestion(room, now);
  }

  #standings(room) {
    const seated = room.players.filter((player) => !player.left || room.eliminationOrder.includes(player.id));
    const rows = seated.map((player) => ({
      id: player.id,
      name: player.name,
      score: player.score,
      lives: player.lives,
      eliminated: player.lives <= 0,
      eliminationOrder: room.eliminationOrder.indexOf(player.id),
    }));
    rows.sort((a, b) => {
      if (a.eliminated !== b.eliminated) return a.eliminated ? 1 : -1;
      if (!a.eliminated) {
        if (b.lives !== a.lives) return b.lives - a.lives;
      } else if (b.eliminationOrder !== a.eliminationOrder) {
        return b.eliminationOrder - a.eliminationOrder;
      }
      if (b.score !== a.score) return b.score - a.score;
      return a.name.localeCompare(b.name);
    });
    let place = 1;
    return rows.map((row, index) => {
      if (index > 0) {
        const prev = rows[index - 1];
        const tied =
          prev.eliminated === row.eliminated &&
          (row.eliminated
            ? prev.eliminationOrder === row.eliminationOrder && prev.score === row.score
            : prev.lives === row.lives && prev.score === row.score);
        if (!tied) place = index + 1;
      }
      return {...row, place};
    });
  }

  #finish(room) {
    const living = this.#living(room);
    room.standings = this.#standings(room);
    if (living.length === 1) {
      room.winner = living[0].name;
      room.result = `${living[0].name} wins`;
    } else {
      const leaders = room.standings.filter((row) => row.place === 1);
      if (leaders.length === 1) {
        room.winner = leaders[0].name;
        room.result = `${leaders[0].name} wins`;
      } else if (leaders.length > 1) {
        room.winner = null;
        room.result = `Tie: ${leaders.map((row) => row.name).join(' & ')}`;
      } else {
        room.winner = null;
        room.result = 'Draw';
      }
    }
    room.phase = 'results';
    room.deadline = 0;
    room.countdownUntil = 0;
    this.#touch(room);
    this.#broadcast(room);
  }

  #leave(session) {
    const room = session.room;
    const player = session.player;
    if (!room || !player) return;
    player.left = true;
    player.connected = false;
    player.socket = null;
    if (room.phase === 'lobby') {
      room.players = room.players.filter((entry) => entry.id !== player.id);
      if (room.hostId === player.id) {
        const next = this.#connected(room)[0] ?? room.players[0];
        if (next) room.hostId = next.id;
      }
    } else if (player.lives > 0) {
      player.lives = 0;
      if (!room.eliminationOrder.includes(player.id)) room.eliminationOrder.push(player.id);
    }
    session.room = null;
    session.player = null;
    this.#touch(room);
    if (!room.players.some((entry) => !entry.left)) {
      this.rooms.delete(room.code);
      return;
    }
    if (room.phase === 'question' && this.#living(room).every((entry) => entry.answered)) {
      this.#resolveQuestion(room, this.now());
    } else if (
      (room.phase === 'countdown' || room.phase === 'question' || room.phase === 'reveal') &&
      this.#living(room).length <= 1
    ) {
      this.#finish(room);
    } else {
      this.#maybeMigrateHost(room, this.now(), true);
      this.#broadcast(room);
    }
  }

  #onClose(session) {
    this.sockets.delete(session.socket);
    const player = session.player;
    const room = session.room;
    if (!player || !room) return;
    if (player.socket !== session.socket) return;
    player.connected = false;
    player.socket = null;
    player.disconnectedAt = this.now();
    if (player.id === room.hostId) room.hostGoneAt = this.now();
    this.#touch(room);
    this.#broadcast(room);
  }

  #maybeMigrateHost(room, now, force = false) {
    const host = room.players.find((player) => player.id === room.hostId);
    if (host && host.connected && !host.left) {
      room.hostGoneAt = null;
      return;
    }
    if (!force && room.hostGoneAt && now - room.hostGoneAt < this.hostGraceMs) return;
    const next = this.#connected(room).find((player) => player.id !== room.hostId);
    if (next) {
      room.hostId = next.id;
      room.hostGoneAt = null;
      this.#broadcast(room);
      return;
    }
    if (!this.#connected(room).length && room.phase !== 'lobby' && force) {
      this.#closeRoom(room, 'Host left');
      this.rooms.delete(room.code);
    }
  }

  #closeRoom(room, reason) {
    for (const player of room.players) {
      this.#send(player, {type: 'error', error: reason});
      player.socket?.close();
    }
  }

  #makePlayer(name) {
    return {
      id: randomUUID(),
      token: randomUUID(),
      name,
      lives: PARTY_STARTING_LIVES,
      score: 0,
      streak: 0,
      connected: false,
      answered: false,
      answer: null,
      lastCorrect: null,
      lastRank: null,
      lastPoints: 0,
      answerSeq: 0,
      left: false,
      socket: null,
      disconnectedAt: null,
      supportsCountdown: false,
    };
  }

  #require(session) {
    if (!session.room || !session.player) throw new Error('Join a room first');
    return {room: session.room, player: session.player};
  }
}
