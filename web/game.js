const $ = id => document.getElementById(id);
let mode, deck, index, active, clocks, scores, letters, misses, hints, timer, last, muted = false, ctx, playing = false, settled = false, audioUnlocked = false;
let dailySongs = [], dailyState = null, dailyReveal = null, clearArmed = false, streak = 0, attempts = 0, hits = 0, difficulty = 'easy', missedSong = null;
let playCategory = 'All', easyChoices = null, easyChoicesIndex = -1;
let playerCount = 2, playerNames = ['Player 1', 'Player 2'], awaitingHandoff = false, lastBattleActive = 0;
let lives = [3, 3], eliminationOrder = [], showingElimination = false, justEliminated = null;
const BATTLE_LIVES = 3;
const EASY_FALLBACK_WORDS = {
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
  13: ['Amplification', 'Improvisation', 'Concertmaster', 'Instrumentals', 'Orchestration'],
  14: ['Reverberations', 'Counterpointed', 'Improvisations', 'Orchestrations', 'Instrumentally'],
  15: ['Characteristics', 'Acknowledgement', 'Instrumentalist', 'Representations'],
  16: ['Responsibilities', 'Uncharacteristic', 'Internationalism', 'Counterclockwise', 'Instrumentalists'],
  17: ['Misinterpretation', 'Counterrevolution', 'Institutionalised', 'Characterizations', 'Internationalists'],
  18: ['Disproportionately', 'Institutionalizing', 'Characteristically', 'Telecommunications'],
  19: ['Incomprehensibility', 'Unconstitutionalism'],
  20: ['Uncharacteristically', 'Internationalization', 'Counterrevolutionary', 'Institutionalization'],
  21: ['Otorhinolaryngologist', 'Incomprehensibilities', 'Electroencephalograms'],
  22: ['Counterrevolutionaries', 'Deinstitutionalization', 'Electroencephalography', 'Honorificabilitudinity']
};
const DAILY_LEN = 10;
const PROFILE_KEY = 'mb-profile';
const DAILY_KEY = 'mb-daily';
const CATEGORY_GROUPS = [
  {label: 'All & Eras', values: ['All', 'TikTok Songs', '2020s', '2010s', '2000s', '90s', 'Classics']},
  {label: 'Genres & Moods', values: ['Pop', 'R&B', 'Hip-Hop & Rap', 'Love Songs', 'Rock', 'Country', 'Dance & Club']}
];
const GENRE_DECADES = ['80s', '90s', '2000s', '2010s', '2020s'];
const GENRES = CATEGORY_GROUPS[1].values;

function genreShortLabel(genre) {
  return genre === 'Hip-Hop & Rap' ? 'Hip-Hop' : genre;
}

function genreDecadeCategory(genre, decade) {
  return `${genre} · ${decade}`;
}

function parseGenreDecade(category) {
  const index = String(category || '').indexOf(' · ');
  if (index <= 0) return null;
  const genre = category.slice(0, index);
  const decade = category.slice(index + 3);
  if (!GENRES.includes(genre) || !GENRE_DECADES.includes(decade)) return null;
  return { genre, decade };
}

function matchesGenre(song, genre) {
  return song.category === genre || (Array.isArray(song.genres) && song.genres.includes(genre));
}

function songInCategory(song, category) {
  if (category === 'All') return true;
  const combo = parseGenreDecade(category);
  if (combo) return matchesGenre(song, combo.genre) && song.decade === combo.decade;
  if (category === 'Classics') return song.category === 'Classics' || song.decade === 'Classics';
  if (GENRE_DECADES.includes(category)) return song.decade === category || song.category === category;
  return song.category === category || (Array.isArray(song.genres) && song.genres.includes(category)) || song.decade === category;
}

function songCountFor(category) {
  const songs = Array.isArray(SONGS) ? SONGS : [];
  return category === 'All' ? songs.length : songs.filter(song => songInCategory(song, category)).length;
}

function categoryLabel(category) {
  if (category === 'All') return 'All Songs';
  const combo = parseGenreDecade(category);
  return combo ? `${combo.decade} ${genreShortLabel(combo.genre)}` : category;
}

function playableGenreDecades(genre) {
  return GENRE_DECADES.filter(decade => songCountFor(genreDecadeCategory(genre, decade)) >= 20);
}

function questionCategoryLabel(question) {
  const selected = selectedPlayCategory();
  return selected && selected !== 'All' ? categoryLabel(selected) : question.category;
}

function shuffleInPlace(items) {
  for (let i = items.length - 1; i > 0; i--) {
    const j = Math.floor(Math.random() * (i + 1));
    [items[i], items[j]] = [items[j], items[i]];
  }
  return items;
}

function matchAnswerCase(word, answer) {
  if (!word || !answer) return word;
  if (answer === answer.toUpperCase() && answer !== answer.toLowerCase()) return word.toUpperCase();
  if (answer === answer.toLowerCase()) return word.toLowerCase();
  return word[0].toUpperCase() + word.slice(1).toLowerCase();
}

function takeSameLengthDistractors(pool, answer, taken, distractors) {
  if (distractors.length >= 3) return;
  const length = answer.length;
  const candidates = [];
  const seen = new Set(taken);
  for (const other of pool) {
    if (other.answer.length !== length) continue;
    const key = other.answer.toLowerCase();
    if (seen.has(key)) continue;
    seen.add(key);
    candidates.push(other.answer);
  }
  shuffleInPlace(candidates);
  for (const candidate of candidates) {
    if (distractors.length >= 3) break;
    taken.add(candidate.toLowerCase());
    distractors.push(matchAnswerCase(candidate, answer));
  }
}

function easyMultipleChoiceOptions(question, category) {
  const answer = question.answer;
  const taken = new Set([answer.toLowerCase()]);
  const distractors = [];
  const catalog = Array.isArray(SONGS) ? SONGS : [];
  const preferred = category === 'All' ? question.category : category;
  takeSameLengthDistractors(catalog.filter(song => songInCategory(song, preferred)), answer, taken, distractors);
  takeSameLengthDistractors(catalog, answer, taken, distractors);
  if (distractors.length < 3) {
    const fallbacks = shuffleInPlace([...(EASY_FALLBACK_WORDS[answer.length] || [])]);
    for (const word of fallbacks) {
      if (distractors.length >= 3) break;
      if (word.length !== answer.length) continue;
      const key = word.toLowerCase();
      if (taken.has(key)) continue;
      taken.add(key);
      distractors.push(matchAnswerCase(word, answer));
    }
  }
  return shuffleInPlace([answer, ...distractors]);
}

function currentEasyChoices(question) {
  if (easyChoices && easyChoicesIndex === index) return easyChoices;
  easyChoices = easyMultipleChoiceOptions(question, playCategory);
  easyChoicesIndex = index;
  return easyChoices;
}

function paintGenreDecades() {
  const strip = $('genreDecades');
  const select = $('category');
  if (!strip || !select) return;
  const genre = GENRES.includes(select.value) ? select.value : '';
  strip.hidden = !genre;
  if (!genre) {
    strip.replaceChildren();
    return;
  }
  const chips = [
    { value: genre, label: `All ${genreShortLabel(genre)} · ${songCountFor(genre)}` },
    ...playableGenreDecades(genre).map(decade => ({
      value: genreDecadeCategory(genre, decade),
      label: `${decade} · ${songCountFor(genreDecadeCategory(genre, decade))}`
    }))
  ];
  if (!select.dataset.playCategory || (select.dataset.playCategory !== genre && parseGenreDecade(select.dataset.playCategory)?.genre !== genre)) {
    select.dataset.playCategory = genre;
  }
  strip.replaceChildren(...chips.map(chip => {
    const button = document.createElement('button');
    button.type = 'button';
    button.textContent = chip.label;
    button.className = select.dataset.playCategory === chip.value ? 'selected' : '';
    button.onclick = () => {
      select.dataset.playCategory = chip.value;
      paintGenreDecades();
    };
    return button;
  }));
}

function selectedPlayCategory() {
  const select = $('category');
  if (!select) return 'All';
  if (GENRES.includes(select.value)) return select.dataset.playCategory || select.value;
  return select.value;
}

function paintCategoryOptions() {
  const select = $('category');
  if (!select) return;
  const current = select.value || 'All';
  select.replaceChildren(...CATEGORY_GROUPS.map(group => {
    const optgroup = document.createElement('optgroup');
    optgroup.label = group.label;
    for (const value of group.values) {
      const option = document.createElement('option');
      option.value = value;
      option.textContent = `${categoryLabel(value)} · ${songCountFor(value)} songs`;
      optgroup.append(option);
    }
    return optgroup;
  }));
  select.value = current;
  paintGenreDecades();
}

function unlockAudio() {
  try {
    const AC = window.AudioContext || window.webkitAudioContext;
    if (!AC) return;
    if (!ctx) ctx = new AC();
    if (ctx.state === 'suspended') ctx.resume();
    if (!audioUnlocked) {
      const osc = ctx.createOscillator();
      const gain = ctx.createGain();
      gain.gain.value = 0;
      osc.connect(gain).connect(ctx.destination);
      osc.start();
      osc.stop(ctx.currentTime + 0.02);
      audioUnlocked = true;
    }
  } catch { /* this phone has no Web Audio */ }
}

let musicOn = true;
let musicTimer = null;
let musicAt = 0;
let musicStep = 0;
let musicGain = null;
function loadAudioPrefs() {
  try {
    muted = localStorage.getItem('mb-sfx') === '0';
    musicOn = localStorage.getItem('mb-music') !== '0';
  } catch { /* keep defaults: effects on, music on */ }
}
function saveAudioPrefs() {
  try {
    localStorage.setItem('mb-sfx', muted ? '0' : '1');
    localStorage.setItem('mb-music', musicOn ? '1' : '0');
  } catch { /* private mode */ }
}
function paintAudioButtons() {
  if ($('sfx')) $('sfx').textContent = muted ? 'SFX off' : 'SFX on';
  if ($('music')) $('music').textContent = musicOn ? 'Music on' : 'Music off';
}
function musicTempo() { return mode === 'rush' && playing ? 82 : 76; }
function stopMusic() {
  clearInterval(musicTimer);
  musicTimer = null;
  if (musicGain && ctx) {
    const now = ctx.currentTime;
    musicGain.gain.cancelScheduledValues(now);
    musicGain.gain.setValueAtTime(0, now);
  }
}
function duckMusic() {
  if (!musicGain || !ctx || !musicOn) return;
  const now = ctx.currentTime;
  musicGain.gain.cancelScheduledValues(now);
  musicGain.gain.setValueAtTime(0.035, now);
  musicGain.gain.linearRampToValueAtTime(0.09, now + 0.45);
}
function warmChord(time, freqs, length, amp) {
  freqs.forEach((freq, i) => {
    const osc = ctx.createOscillator();
    const gain = ctx.createGain();
    osc.type = i % 2 === 0 ? 'sine' : 'triangle';
    osc.frequency.setValueAtTime(freq, time);
    gain.gain.setValueAtTime(0.0001, time);
    gain.gain.exponentialRampToValueAtTime(amp, time + 0.22);
    gain.gain.exponentialRampToValueAtTime(0.0001, time + length);
    osc.connect(gain).connect(musicGain);
    osc.start(time);
    osc.stop(time + length + 0.04);
  });
}
function ensureMusic() {
  unlockAudio();
  if (!ctx || !musicOn || document.hidden) return;
  if (!musicGain) {
    musicGain = ctx.createGain();
    musicGain.gain.value = 0.09;
    musicGain.connect(ctx.destination);
  } else {
    musicGain.gain.setTargetAtTime(0.09, ctx.currentTime, 0.08);
  }
  if (musicTimer) return;
  musicAt = ctx.currentTime + 0.06;
  musicStep = 0;
  musicTimer = setInterval(scheduleMusic, 280);
  scheduleMusic();
}
function scheduleMusic() {
  if (!ctx || !musicOn || document.hidden || !musicGain) return;
  const beat = 60 / musicTempo();
  const bar = beat * 4;
  const chords = [
    [65.41, 130.81, 164.81, 196.00, 246.94],
    [55.00, 110.00, 130.81, 164.81, 196.00],
    [43.65, 87.31, 110.00, 130.81, 164.81],
    [49.00, 98.00, 123.47, 146.83, 164.81],
  ];
  while (musicAt < ctx.currentTime + 0.8) {
    const chord = chords[musicStep % chords.length];
    warmChord(musicAt, chord, bar * 0.96, 0.035);
    musicAt += bar;
    musicStep++;
  }
}
function buzz(pattern) { if (muted) return; try { navigator.vibrate?.(pattern); } catch { /* some browsers block vibration */ } }
function burst() {
  const layer = $('burst');
  if (!layer) return;
  layer.replaceChildren();
  for (let i = 0; i < 16; i++) {
    const bit = document.createElement('span');
    bit.textContent = '♫';
    bit.style.left = `${Math.random() * 100}%`;
    bit.style.animationDelay = `${Math.random() * .12}s`;
    layer.appendChild(bit);
  }
  setTimeout(() => layer.replaceChildren(), 900);
}
function tone(kind) {
  const ok = kind === true || kind === 'ok' || kind === 'streak';
  if (muted) return;
  unlockAudio();
  duckMusic();
  if (!ctx) return;
  const notes = kind === 'streak' ? [523, 659, 784] : [ok ? 660 : 180];
  try {
    notes.forEach((freq, i) => {
      const osc = ctx.createOscillator();
      const gain = ctx.createGain();
      const start = ctx.currentTime + i * .09;
      osc.frequency.value = freq;
      gain.gain.setValueAtTime(.08, start);
      gain.gain.exponentialRampToValueAtTime(.001, start + .16);
      osc.connect(gain).connect(ctx.destination);
      osc.start(start);
      osc.stop(start + .18);
    });
  } catch { /* ignore a single missed beep */ }
}

function show(id) {
  if (id !== 'game' && id !== 'daily') clearArtistBackground();
  playing = false;
  clearInterval(timer);
  for (const name of ['menu', 'game', 'result', 'daily', 'profile']) $(name).hidden = name !== id;
  document.body.dataset.screen = id;
}

function menu() { hideHandoff(); show('menu'); renderWho(); }

function blankProfile() { return { name: '', xp: 0, history: [], played: 0, bestScore: 0, bestStreak: 0, correct: 0, attempts: 0 }; }

function loadJSON(key, fallback) {
  try {
    const raw = localStorage.getItem(key);
    if (!raw) return fallback;
    const data = JSON.parse(raw);
    return data && typeof data === 'object' ? data : fallback;
  } catch { return fallback; }
}

function saveJSON(key, value) {
  try { localStorage.setItem(key, JSON.stringify(value)); } catch { /* private mode */ }
}

function profile() {
  const data = loadJSON(PROFILE_KEY, blankProfile());
  data.name = typeof data.name === 'string' ? data.name : '';
  data.xp = Number.isFinite(data.xp) ? data.xp : 0;
  data.history = Array.isArray(data.history) ? data.history : [];
  return data;
}

function renderWho() {
  const data = profile();
  $('who').textContent = data.name ? `${data.name} · ${data.xp} pts on this phone` : `Guest · ${data.xp} pts on this phone`;
  if ($('profilePill')) {
    $('profilePill').textContent = data.name
      ? `Playing as ${data.name} · Best ${data.bestScore || 0}`
      : 'Set your name · save your high scores';
  }
}

function defaultPlayerName(index) { return `Player ${index + 1}`; }

function clampPlayers(count) {
  const value = Number(count) || 2;
  return Math.min(8, Math.max(2, Math.round(value)));
}

function battleLivesLabel(count) {
  const remaining = Math.max(0, Math.min(BATTLE_LIVES, count));
  return `${'♥'.repeat(remaining)}${'♡'.repeat(BATTLE_LIVES - remaining)}`;
}

function livingPlayers() {
  return lives.map((value, index) => value > 0 ? index : -1).filter(index => index >= 0);
}

function nextLivingPlayer(from = active) {
  for (let step = 1; step <= playerCount; step++) {
    const slot = (from + step) % playerCount;
    if (lives[slot] > 0) return slot;
  }
  return from;
}

function battleClockStart() {
  return difficulty === 'hard' ? 45 : 45;
}

function readPlayerNames(count) {
  return Array.from({ length: count }, (_, i) => {
    const input = $(`name${i}`);
    const raw = input ? String(input.value || '').trim() : '';
    return raw || defaultPlayerName(i);
  });
}

function setPlayerCount(count) {
  playerCount = clampPlayers(count);
  for (let n = 2; n <= 8; n++) {
    $(`players${n}`)?.classList.toggle('selected', playerCount === n);
    if (n >= 3) {
      const wrap = $(`name${n - 1}Wrap`);
      if (wrap) wrap.hidden = playerCount < n;
    }
  }
}

function eliminationPlace(player) {
  const slot = eliminationOrder.indexOf(player);
  return slot < 0 ? eliminationOrder.length : slot;
}

function battleStandings() {
  const order = Array.from({ length: playerCount }, (_, i) => i);
  order.sort((a, b) => {
    const aOut = lives[a] <= 0, bOut = lives[b] <= 0;
    if (aOut !== bOut) return aOut ? 1 : -1;
    if (!aOut && lives[b] !== lives[a]) return lives[b] - lives[a];
    if (aOut && eliminationPlace(b) !== eliminationPlace(a)) return eliminationPlace(b) - eliminationPlace(a);
    if (scores[b] !== scores[a]) return scores[b] - scores[a];
    return a - b;
  });
  const rows = [];
  for (let i = 0; i < order.length; i++) {
    const index = order[i];
    const prev = i > 0 ? order[i - 1] : null;
    const tied = prev !== null && (lives[index] <= 0) === (lives[prev] <= 0) && (
      lives[index] <= 0
        ? eliminationPlace(index) === eliminationPlace(prev) && scores[index] === scores[prev]
        : lives[index] === lives[prev] && scores[index] === scores[prev]
    );
    rows.push({
      index,
      name: playerNames[index],
      score: scores[index],
      lives: lives[index],
      eliminated: lives[index] <= 0,
      place: tied ? rows[i - 1].place : i + 1,
    });
  }
  return rows;
}

function battleResultText() {
  const living = livingPlayers();
  if (living.length === 1) return `${playerNames[living[0]]} wins`;
  const leaders = battleStandings().filter(row => row.place === 1);
  if (leaders.length === 1) return `${leaders[0].name} wins`;
  return `Tie: ${leaders.map(row => row.name).join(' & ')}`;
}

function paintScoreboard() {
  const board = $('scoreboard');
  if (!board) return;
  board.hidden = mode !== 'duel';
  if (mode !== 'duel') {
    board.replaceChildren();
    return;
  }
  board.replaceChildren(...playerNames.map((name, i) => {
    const out = lives[i] <= 0;
    const cell = document.createElement('div');
    cell.className = `player${i === active && !out ? ' active' : ''}${out ? ' out' : ''}`;
    cell.dataset.player = String(i);
    const label = document.createElement('div');
    label.className = 'name';
    label.textContent = name;
    const heartLine = document.createElement('div');
    heartLine.className = 'lives';
    heartLine.textContent = out ? 'OUT' : battleLivesLabel(lives[i]);
    const meta = document.createElement('div');
    meta.className = 'meta';
    meta.textContent = `${scores[i]} pts`;
    cell.append(label, heartLine, meta);
    return cell;
  }));
}

function showElimination(player) {
  showingElimination = true;
  justEliminated = player;
  awaitingHandoff = false;
  if ($('handoff')) $('handoff').hidden = true;
  if ($('elimination')) $('elimination').hidden = false;
  if ($('eliminationPlayer')) $('eliminationPlayer').textContent = `${playerNames[player]} is out of lives`;
}

function hideElimination() {
  showingElimination = false;
  justEliminated = null;
  if ($('elimination')) $('elimination').hidden = true;
  last = performance.now();
}

function continueAfterElimination() {
  hideElimination();
  if (!playing) {
    finish();
    return;
  }
  showHandoff();
  lastBattleActive = active;
}

function showHandoff() {
  awaitingHandoff = true;
  $('handoff').hidden = false;
  $('handoffPlayer').textContent = `${playerNames[active]} · your turn`;
}

function hideHandoff() {
  awaitingHandoff = false;
  if ($('handoff')) $('handoff').hidden = true;
  last = performance.now();
}

function remember(modeName, detail, xp, extra) {
  const data = profile();
  data.xp += xp;
  const row = { at: new Date().toISOString(), mode: modeName, detail, ...extra };
  data.history = [row, ...data.history.filter(item => !(extra && extra.day && item.day === extra.day && item.mode === modeName))].slice(0, 20);
  saveJSON(PROFILE_KEY, data);
  renderWho();
}

function settle() {
  if (settled) return;
  settled = true;
  const data = profile();
  const score = mode === 'duel' ? Math.max(...scores) : scores[0];
  data.played = (data.played || 0) + 1;
  data.bestScore = Math.max(data.bestScore || 0, score);
  data.bestStreak = Math.max(data.bestStreak || 0, streak);
  data.correct = (data.correct || 0) + hits;
  data.attempts = (data.attempts || 0) + attempts;
  saveJSON(PROFILE_KEY, data);
  const label = mode === 'duel' ? 'Local battle' : mode === 'hang' ? 'Hangman' : mode === 'rush' ? 'Rush' : 'Solo';
  remember(label, mode === 'duel' ? scores.join(' / ') : `${scores[0]} pts`, score);
}

function start(m, players) {
  unlockAudio();
  mode = m;
  if (m === 'duel') setPlayerCount(players || playerCount);
  playerNames = m === 'duel' ? readPlayerNames(playerCount) : ['Player 1'];
  difficulty = difficulty === 'hard' ? 'hard' : 'easy';
  const category = selectedPlayCategory();
  playCategory = category;
  easyChoices = null;
  easyChoicesIndex = -1;
  deck = (Array.isArray(SONGS) ? SONGS : []).filter(song => songInCategory(song, category));
  if (!deck.length) {
    menu();
    $('soonNote').hidden = false;
    $('soonNote').textContent = 'No songs in that category.';
    return;
  }
  for (let i = deck.length - 1; i > 0; i--) {
    const j = Math.floor(Math.random() * (i + 1));
    [deck[i], deck[j]] = [deck[j], deck[i]];
  }
  index = active = misses = streak = attempts = hits = 0;
  letters = new Set();
  hints = 1;
  clocks = m === 'duel' ? Array.from({ length: playerCount }, () => 45) : [60];
  scores = m === 'duel' ? Array.from({ length: playerCount }, () => 0) : [0, 0];
  lives = m === 'duel' ? Array.from({ length: playerCount }, () => BATTLE_LIVES) : [BATTLE_LIVES];
  eliminationOrder = [];
  settled = false;
  missedSong = null;
  awaitingHandoff = false;
  showingElimination = false;
  justEliminated = null;
  lastBattleActive = 0;
  hideHandoff();
  hideElimination();
  $('menu').hidden = true;
  $('result').hidden = true;
  $('daily').hidden = true;
  $('profile').hidden = true;
  $('game').hidden = false;
  document.body.dataset.screen = 'game';
  $('message').textContent = '';
  playing = true;
  last = performance.now();
  clearInterval(timer);
  timer = setInterval(tick, 100);
  draw();
}

function tick() {
  if (!playing || mode === 'hang' || awaitingHandoff || showingElimination) return;
  const now = performance.now();
  clocks[active] = Math.max(0, clocks[active] - (now - last) / 1000);
  last = now;
  if (!clocks[active]) {
    if (mode === 'duel') battleTimeout();
    else finish();
  } else stats();
}

function stats() {
  $('stats').textContent = mode === 'duel'
    ? `${playerNames[active]} · your turn · ${Math.ceil(clocks[active])}s`
    : mode === 'hang'
      ? `${6 - misses} lives • ${scores[0]} pts`
      : `${Math.ceil(clocks[0])}s • ${scores[0]} pts`;
  $('bar').max = mode === 'hang' ? 6 : mode === 'duel' ? 45 : 60;
  $('bar').value = mode === 'hang' ? 6 - misses : clocks[active];
  paintScoreboard();
}

function handoffBattleTurn() {
  index++;
  letters.clear();
  hints = 1;
  easyChoices = null;
  easyChoicesIndex = -1;
  streak = 0;
  if (index >= deck.length) { finish(); return; }
  if (livingPlayers().length <= 1) { finish(); return; }
  active = nextLivingPlayer(active);
  clocks[active] = 45;
  draw();
}

function loseBattleLife(timeout) {
  lives[active] = Math.max(0, lives[active] - 1);
  const remaining = lives[active];
  if (remaining <= 0) {
    lives[active] = 0;
    if (!eliminationOrder.includes(active)) eliminationOrder.push(active);
    missedSong = deck[index];
    $('message').textContent = `${playerNames[active]} is OUT!`;
    const eliminated = active;
    if (livingPlayers().length <= 1) {
      playing = false;
      clearInterval(timer);
      showElimination(eliminated);
      return;
    }
    showElimination(eliminated);
    handoffBattleTurn();
    return;
  }
  $('message').textContent = timeout
    ? `Time! ${remaining} ${remaining === 1 ? 'life' : 'lives'} left`
    : `Missed! ${remaining} ${remaining === 1 ? 'life' : 'lives'} left`;
  if (timeout) {
    missedSong = deck[index];
    const previous = active;
    handoffBattleTurn();
    if (playing && active !== previous) showHandoff();
    lastBattleActive = active;
  } else {
    draw();
  }
}

function battleTimeout() {
  clocks[active] = 0;
  loseBattleLife(true);
}

const artistPhotoCache = new Map();
function primaryArtist(artist) {
  let value = String(artist || '').trim();
  value = value.split(/\s+(feat\.?|ft\.?|featuring)\s+/i)[0].trim();
  if (value.includes(' & ')) value = value.split(' & ')[0].trim();
  return value;
}
function deezerJsonp(query) {
  return new Promise((resolve) => {
    const callback = `mbDeezer${Date.now()}${Math.floor(Math.random() * 1000)}`;
    const script = document.createElement('script');
    const timer = setTimeout(() => {
      cleanup();
      resolve(null);
    }, 4000);
    function cleanup() {
      clearTimeout(timer);
      script.remove();
      try { delete window[callback]; } catch { window[callback] = undefined; }
    }
    window[callback] = (payload) => {
      cleanup();
      resolve(payload);
    };
    script.onerror = () => {
      cleanup();
      resolve(null);
    };
    script.src = `https://api.deezer.com/search/artist?q=${encodeURIComponent(query)}&limit=1&output=jsonp&callback=${callback}`;
    document.body.appendChild(script);
  });
}
async function artistPhotoUrl(artist) {
  const key = primaryArtist(artist).toLowerCase();
  if (!key) return null;
  if (artistPhotoCache.has(key)) return artistPhotoCache.get(key);
  try {
    const payload = await deezerJsonp(key);
    const picture = payload?.data?.[0]?.picture_xl || payload?.data?.[0]?.picture_big || null;
    artistPhotoCache.set(key, picture);
    return picture;
  } catch {
    artistPhotoCache.set(key, null);
    return null;
  }
}
function clearArtistBackground() {
  const bg = $('artistBg');
  if (!bg) return;
  bg.classList.remove('visible');
  bg.style.backgroundImage = '';
}
async function paintArtistBackground(artist, nextArtist) {
  const bg = $('artistBg');
  if (!bg) return;
  if (nextArtist) artistPhotoUrl(nextArtist);
  const url = await artistPhotoUrl(artist);
  if (!url) {
    clearArtistBackground();
    return;
  }
  const image = new Image();
  image.onload = () => {
    bg.style.backgroundImage = `url("${url}")`;
    bg.classList.add('visible');
  };
  image.onerror = () => clearArtistBackground();
  image.src = url;
}

function draw() {
  const question = deck[index];
  stats();
  paintArtistBackground(question.artist, deck[index + 1]?.artist);
  $('artist').textContent = `${question.artist} • ${questionCategoryLabel(question)}`;
  $('clue').textContent = question.clue;
  $('mask').textContent = [...question.answer.toUpperCase()].map(letter => letters.has(letter) ? letter : '_').join(' ');
  const qwerty = ['QWERTYUIOP', 'ASDFGHJKL', 'ZXCVBNM'];
  $('keys').replaceChildren(...qwerty.map(row => {
    const line = document.createElement('div');
    line.className = 'key-row';
    line.append(...[...row].map(letter => {
      const button = document.createElement('button');
      button.type = 'button';
      button.textContent = letter;
      button.disabled = letters.has(letter);
      button.onclick = () => guess(letter, true);
      return button;
    }));
    return line;
  }));
  $('hint').disabled = !hints || mode === 'duel';
  $('hint').textContent = `Hint (${hints})`;
  $('answer').value = '';
  const easy = difficulty === 'easy' && mode !== 'hang';
  $('form').hidden = easy;
  $('choices').hidden = !easy;
  if (easy) {
    const options = currentEasyChoices(question);
    const rendered = [...$('choices').children].map(button => button.textContent);
    const sameButtons = rendered.length === options.length && rendered.every((text, i) => text === options[i]);
    if (!sameButtons) {
      $('choices').replaceChildren(...options.map(text => {
        const button = document.createElement('button');
        button.type = 'button';
        button.className = 'primary';
        button.textContent = text;
        button.onclick = () => guess(text);
        return button;
      }));
    }
  }
}

function points() { return 100 * Math.min(4, 1 + streak); }
function distance(a, b) {
  const row = Array.from({ length: b.length + 1 }, (_, i) => i);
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
function matches(value, answer) {
  if (value === answer) return true;
  if (difficulty !== 'hard' || answer.length < 4 || Math.abs(value.length - answer.length) > 1) return false;
  return distance(value, answer) <= 1;
}
function next() {
  index++;
  letters.clear();
  hints = 1;
  easyChoices = null;
  easyChoicesIndex = -1;
  if (index >= deck.length) { finish(); return; }
  draw();
}

function guess(value, letter = false) {
  if (!playing || awaitingHandoff || showingElimination) return;
  tick();
  if (!playing || showingElimination) return;
  const answer = deck[index].answer.toUpperCase();
  value = value.trim().toUpperCase();
  if (!value) return;
  if (letter) {
    letters.add(value);
    if (answer.includes(value)) {
      if ([...answer].every(char => letters.has(char))) win();
      else draw();
      return;
    }
  } else if (matches(value, answer)) {
    win();
    return;
  }
  streak = 0;
  attempts++;
  tone('bad');
  buzz([45]);
  $('message').textContent = 'Try again';
  if (mode === 'hang') {
    misses++;
    if (misses >= 6) { missedSong = deck[index]; finish(); return; }
  } else if (mode === 'duel' && letter) {
    clocks[active] = Math.max(0, clocks[active] - 2);
    if (!clocks[active]) { battleTimeout(); return; }
  } else if (mode === 'duel') {
    loseBattleLife(false);
    return;
  } else {
    clocks[active] = Math.max(0, clocks[active] - 3);
    if (!clocks[active]) { finish(); return; }
  }
  draw();
}

function win() {
  const pts = points();
  scores[active] += pts;
  streak++;
  hits++;
  attempts++;
  tone(streak >= 3 ? 'streak' : 'ok');
  buzz(streak >= 3 ? [12, 30, 12, 30, 24] : [18, 24, 18]);
  burst();
  $('message').textContent = `Correct! +${pts}`;
  if (mode === 'duel') {
    active = nextLivingPlayer(active);
    clocks[active] = 45;
  }
  next();
  if (playing && mode === 'duel' && active !== lastBattleActive) showHandoff();
  lastBattleActive = active;
}

function songTitle(song) {
  return String(song.clue || '').replace('___', song.answer);
}

function paintResult() {
  const hangmanLoss = mode === 'hang' && missedSong;
  $('resultSubtitle').hidden = !hangmanLoss;
  $('resultAnswer').hidden = !hangmanLoss;
  $('resultScore').hidden = !hangmanLoss;
  $('resultHome').hidden = !(hangmanLoss || mode === 'duel');
  $('again').textContent = hangmanLoss || mode === 'duel' ? 'Play Again' : 'Play again';
  if ($('podium')) $('podium').hidden = mode !== 'duel';
  if (hangmanLoss) {
    $('resultText').textContent = 'Game Over';
    $('resultSubtitle').textContent = 'You ran out of lives';
    $('resultAnswer').textContent = `The answer was: ${songTitle(missedSong)} — ${missedSong.artist}`;
    $('resultScore').textContent = `Score: ${scores[0]} · Level ${1 + Math.floor(hits / 3)}`;
    return;
  }
  $('resultSubtitle').textContent = '';
  $('resultAnswer').textContent = '';
  $('resultScore').textContent = '';
  if (mode === 'duel') {
    $('resultText').textContent = battleResultText();
    const standings = battleStandings();
    $('podium').replaceChildren(...standings.map(row => {
      const item = document.createElement('li');
      if (row.place === 1) item.className = 'lead';
      const tied = standings.filter(other => other.place === row.place).length > 1;
      const suffix = row.place === 1 ? '1st' : row.place === 2 ? '2nd' : row.place === 3 ? '3rd' : `${row.place}th`;
      item.innerHTML = `<span class="place">${tied ? `${suffix} · tie` : suffix}</span><span class="who"></span><span class="pts">${row.eliminated ? 'OUT' : battleLivesLabel(row.lives)} · ${row.score} pts</span>`;
      item.querySelector('.who').textContent = row.name;
      return item;
    }));
    return;
  }
  if ($('podium')) $('podium').replaceChildren();
  $('resultText').textContent = `Game over • ${scores[0]} points`;
}

function finish() {
  playing = false;
  awaitingHandoff = false;
  hideHandoff();
  if (showingElimination) return;
  hideElimination();
  clearInterval(timer);
  clearArtistBackground();
  $('game').hidden = true;
  $('result').hidden = false;
  document.body.dataset.screen = 'result';
  paintResult();
  settle();
}

function utcDay() { return new Date().toISOString().slice(0, 10); }

async function digestHex(text) {
  if (globalThis.crypto && crypto.subtle) {
    const bytes = new TextEncoder().encode(text);
    const buffer = await crypto.subtle.digest('SHA-256', bytes);
    return [...new Uint8Array(buffer)].map(byte => byte.toString(16).padStart(2, '0')).join('');
  }
  let hash = 2166136261;
  for (let i = 0; i < text.length; i++) {
    hash ^= text.charCodeAt(i);
    hash = Math.imul(hash, 16777619);
  }
  return (hash >>> 0).toString(16).padStart(8, '0');
}

async function buildDaily() {
  const day = utcDay();
  const ranked = [];
  for (const song of SONGS) ranked.push({ song, hex: await digestHex(day + song.artist + song.clue + song.answer) });
  ranked.sort((a, b) => a.hex < b.hex ? -1 : a.hex > b.hex ? 1 : 0);
  return ranked.slice(0, DAILY_LEN).map(item => item.song);
}

function loadDaily() {
  const day = utcDay();
  const saved = loadJSON(DAILY_KEY, null);
  if (!saved || saved.day !== day || !Number.isInteger(saved.index)) return { day, index: 0, score: 0 };
  return { day, index: Math.min(DAILY_LEN, saved.index), score: saved.score || 0, marks: Array.isArray(saved.marks) ? saved.marks : [] };
}

function drawDaily() {
  $('dailyStats').textContent = `Daily ${Math.min(dailyState.index, DAILY_LEN)}/${DAILY_LEN} · ${dailyState.score} correct`;
  $('dailyNext').hidden = true;
  if (!dailySongs.length) {
    $('dailyMeta').textContent = '';
    $('dailyClue').textContent = 'Daily is unavailable';
    $('dailyForm').hidden = true;
    return;
  }
  if (dailyReveal) {
    const question = dailyReveal.question;
    $('dailyMeta').textContent = `${question.artist} • ${question.category} • ${dailyState.day} UTC`;
    $('dailyClue').textContent = question.clue;
    $('dailyMessage').textContent = dailyReveal.correct ? 'Correct! +100' : `Answer: ${question.answer}`;
    $('dailyForm').hidden = true;
    $('dailyNext').hidden = false;
    $('dailyNext').textContent = dailyState.index >= DAILY_LEN ? 'See result' : 'Next';
    return;
  }
  if (dailyState.index >= DAILY_LEN) {
    $('dailyMeta').textContent = `${dailyState.day} UTC · one attempt · resets at midnight UTC`;
    $('dailyClue').textContent = 'That’s today’s ten.';
    $('dailyMessage').textContent = `${(dailyState.marks || []).join('')}\n${dailyState.score}/${DAILY_LEN}. Come back tomorrow.`;
    $('dailyForm').hidden = true;
    $('dailyShare').hidden = false;
    return;
  }
  $('dailyShare').hidden = true;
  const question = dailySongs[dailyState.index];
  paintArtistBackground(question.artist, dailySongs[dailyState.index + 1]?.artist);
  $('dailyMeta').textContent = `${question.artist} • ${question.category} • ${dailyState.day} UTC`;
  $('dailyClue').textContent = question.clue;
  $('dailyMessage').textContent = '';
  $('dailyForm').hidden = false;
  $('dailyAnswer').value = '';
}

async function openDaily() {
  unlockAudio();
  show('daily');
  $('dailyMessage').textContent = 'Picking today’s ten…';
  $('dailyForm').hidden = true;
  try {
    dailySongs = await buildDaily();
    dailyState = loadDaily();
    dailyReveal = null;
    drawDaily();
  } catch {
    dailySongs = [];
    dailyState = loadDaily();
    $('dailyMessage').textContent = 'Daily is unavailable right now. Solo, local battle, and hangman still work.';
  }
}

function submitDaily(value) {
  if (submitDaily.lock || !dailyState || dailyState.index >= DAILY_LEN || dailyReveal) return;
  submitDaily.lock = true;
  try {
    const question = dailySongs[dailyState.index];
    if (!question) return;
    const correct = value.trim().toLowerCase() === question.answer.toLowerCase();
    dailyState.marks = dailyState.marks || [];
    dailyState.marks.push(correct ? '🟩' : '🟥');
    if (correct) {
      dailyState.score++;
      remember('Daily', `${dailyState.score}/${DAILY_LEN} · ${dailyState.day}`, 100, { day: dailyState.day });
    } else {
      remember('Daily', `${dailyState.score}/${DAILY_LEN} · ${dailyState.day}`, 0, { day: dailyState.day });
    }
    dailyState.index++;
    saveJSON(DAILY_KEY, dailyState);
    dailyReveal = { question, correct };
    if (correct) tone(true);
    else tone(false);
    drawDaily();
  } finally {
    submitDaily.lock = false;
  }
}

function renderProfile() {
  const data = profile();
  $('name').value = data.name;
  $('nameError').textContent = '';
  const accuracy = data.attempts ? `${Math.round(100 * (data.correct || 0) / data.attempts)}%` : '–';
  $('profileStats').textContent = `${data.name || 'Guest'} · ${data.xp} points. Best ${data.bestScore || 0}, best streak ${data.bestStreak || 0}. Games ${data.played || 0}, accuracy ${accuracy}.`;
  $('history').replaceChildren(...data.history.map(item => {
    const li = document.createElement('li');
    li.textContent = `${item.mode || 'Game'} · ${item.detail || ''}`.trim();
    return li;
  }));
  if (!data.history.length) {
    const li = document.createElement('li');
    li.textContent = 'No saved games yet.';
    $('history').replaceChildren(li);
  }
  clearArmed = false;
  $('clearProfile').textContent = 'Clear saved profile';
}

function openProfile() {
  unlockAudio();
  show('profile');
  renderProfile();
}

function saveName(name) {
  const trimmed = name.trim();
  if (!/^[\p{L}\p{N} _-]{3,24}$/u.test(trimmed)) {
    $('nameError').textContent = 'Use 3–24 letters, numbers, or spaces.';
    return;
  }
  const data = profile();
  data.name = trimmed;
  saveJSON(PROFILE_KEY, data);
  $('nameError').textContent = 'Saved on this phone.';
  renderWho();
  renderProfile();
  $('nameError').textContent = 'Saved on this phone.';
}

function apiBase() {
  try {
    const query = new URLSearchParams(location.search).get('api');
    if (query) return query.replace(/\/$/, '');
  } catch { /* file pages have no search to worry about */ }
  const configured = typeof window.GAME_API === 'string' ? window.GAME_API.trim() : '';
  return configured.replace(/\/$/, '');
}

function markSoon(which) {
  const online = $('net').dataset.online === 'yes';
  const what = which === 'ranked' ? 'Ranked matches' : which === 'room' ? 'Online rooms' : 'The leaderboard';
  $('soonNote').hidden = false;
  $('soonNote').textContent = online
    ? `${what} are coming soon in the browser. Nothing was sent to the server.`
    : `${what} are coming soon. This page is playing offline, so nothing failed.`;
}

async function probeApi() {
  const base = apiBase();
  if (!base) {
    $('net').dataset.online = 'no';
    $('net').textContent = 'Offline on this phone. No server needed.';
    return;
  }
  $('net').textContent = 'Checking the game server…';
  const controller = new AbortController();
  const timerId = setTimeout(() => controller.abort(), 2500);
  try {
    const response = await fetch(`${base}/health`, { signal: controller.signal, cache: 'no-store' });
    if (!response.ok) throw new Error('down');
    $('net').dataset.online = 'yes';
    $('net').textContent = 'Server connected. Ranked play in the browser is coming soon.';
  } catch {
    $('net').dataset.online = 'no';
    $('net').textContent = 'Server unreachable. Playing on this phone.';
  } finally {
    clearTimeout(timerId);
  }
}

function keepInputVisible(input) {
  input.addEventListener('focus', () => {
    setTimeout(() => input.scrollIntoView({ block: 'center' }), 300);
  });
}

$('form').onsubmit = event => { event.preventDefault(); unlockAudio(); guess($('answer').value); };
$('pass').onclick = () => {
  unlockAudio();
  if (!playing || awaitingHandoff || showingElimination) return;
  tick();
  if (!playing || showingElimination) return;
  $('message').textContent = `Answer: ${deck[index].answer}`;
  if (mode === 'hang') { if (++misses >= 6) { missedSong = deck[index]; return finish(); } }
  else {
    clocks[active] = Math.max(0, clocks[active] - 5);
    if (!clocks[active]) {
      if (mode === 'duel') return battleTimeout();
      return finish();
    }
  }
  next();
};
$('hint').onclick = () => {
  unlockAudio();
  if (!playing || !hints || mode === 'duel') return;
  const letter = [...deck[index].answer.toUpperCase()].find(char => !letters.has(char));
  if (letter) { hints--; scores[active] = Math.max(0, scores[active] - 25); guess(letter, true); }
};
$('home').onclick = menu;
$('again').onclick = () => {
  if (mode === 'hang' && missedSong) start('hang');
  else if (mode === 'duel') start('duel', playerCount);
  else menu();
};
$('resultHome').onclick = menu;
for (let n = 2; n <= 8; n++) {
  const button = $(`players${n}`);
  if (button) button.onclick = () => setPlayerCount(n);
}
$('handoffContinue').onclick = () => hideHandoff();
$('eliminationContinue').onclick = () => continueAfterElimination();
$('sfx').onclick = () => {
  unlockAudio();
  muted = !muted;
  saveAudioPrefs();
  paintAudioButtons();
};
$('music').onclick = () => {
  unlockAudio();
  musicOn = !musicOn;
  saveAudioPrefs();
  paintAudioButtons();
  if (musicOn) ensureMusic();
  else stopMusic();
};
let pendingMode = null, pendingPlayers = 2;
function openDifficulty(modeName, players) {
  pendingMode = modeName;
  if (modeName === 'duel') {
    const requested = Number(players);
    if (requested === 2) setPlayerCount(2);
    else setPlayerCount(playerCount > 2 ? playerCount : (requested || 4));
    pendingPlayers = playerCount;
  } else {
    pendingPlayers = 2;
  }
  difficulty = 'easy';
  $('setup').hidden = false;
}
function closeDifficulty() {
  pendingMode = null;
  $('setup').hidden = true;
}
document.querySelectorAll('[data-mode]').forEach(button => {
  button.onclick = () => openDifficulty(button.dataset.mode, button.dataset.players);
});
$('difficultyEasy').onclick = () => { difficulty = 'easy'; const modeName = pendingMode, players = pendingPlayers; closeDifficulty(); start(modeName, players); };
$('difficultyHard').onclick = () => { difficulty = 'hard'; const modeName = pendingMode, players = pendingPlayers; closeDifficulty(); start(modeName, players); };
$('setupBack').onclick = closeDifficulty;
$('category').onchange = () => { $('category').dataset.playCategory = ''; paintGenreDecades(); };
setPlayerCount(2);
$('dailyOpen').onclick = () => { openDaily(); };
$('dailyHome').onclick = menu;
$('dailyForm').onsubmit = event => { event.preventDefault(); unlockAudio(); submitDaily($('dailyAnswer').value); };
$('dailyNext').onclick = () => { dailyReveal = null; drawDaily(); };
$('dailyShare').onclick = () => {
  const marks = (dailyState?.marks || []).join('');
  const text = `Missing Beat ${dailyState?.day || ''}\n${marks}\n${dailyState?.score || 0}/${DAILY_LEN}`;
  if (navigator.share) navigator.share({ title: 'Missing Beat', text }).catch(() => {});
  else if (navigator.clipboard) navigator.clipboard.writeText(text).then(() => { $('dailyMessage').textContent = 'Result copied'; }).catch(() => {});
};
difficulty = 'easy';
$('profileOpen').onclick = openProfile;
if ($('profilePill')) $('profilePill').onclick = openProfile;
$('profileHome').onclick = menu;
$('nameForm').onsubmit = event => {
  event.preventDefault();
  try { saveName($('name').value); }
  catch { $('nameError').textContent = 'Could not save on this phone.'; }
};
$('leaderboard').onclick = () => markSoon('board');
document.querySelectorAll('[data-soon]').forEach(button => { button.onclick = () => markSoon(button.dataset.soon); });
$('clearProfile').onclick = () => {
  if (!clearArmed) {
    clearArmed = true;
    $('clearProfile').textContent = 'Tap again to clear';
    return;
  }
  try { localStorage.removeItem(PROFILE_KEY); } catch { /* already empty */ }
  renderProfile();
  renderWho();
  $('nameError').textContent = 'Cleared from this phone.';
};
for (const input of document.querySelectorAll('input')) keepInputVisible(input);
loadAudioPrefs();
paintAudioButtons();
addEventListener('pointerdown', event => {
  unlockAudio();
  const toggle = event.target && event.target.closest && event.target.closest('#music, #sfx');
  if (!toggle && musicOn) ensureMusic();
});
addEventListener('touchstart', event => {
  unlockAudio();
  const toggle = event.target && event.target.closest && event.target.closest('#music, #sfx');
  if (!toggle && musicOn) ensureMusic();
}, { passive: true });
function resumeMusic() {
  if (!ctx || !audioUnlocked || !musicOn || document.hidden) return;
  ctx.resume().then(() => ensureMusic()).catch(() => {});
}
addEventListener('visibilitychange', () => {
  if (!ctx) return;
  if (document.hidden) ctx.suspend();
  else resumeMusic();
});
addEventListener('pagehide', () => { if (ctx) ctx.suspend(); });
addEventListener('pageshow', resumeMusic);
paintCategoryOptions();
renderWho();
probeApi();

if ('serviceWorker' in navigator && (location.protocol === 'https:' || location.hostname === 'localhost' || location.hostname === '127.0.0.1')) {
  navigator.serviceWorker.register('sw.js').catch(() => {});
}
