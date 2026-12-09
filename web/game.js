const $ = id => document.getElementById(id);
let mode, deck, index, active, clocks, scores, letters, misses, hints, timer, last, muted = false, ctx, playing = false, settled = false, audioUnlocked = false;
let dailySongs = [], dailyState = null, dailyReveal = null, clearArmed = false;
const PROFILE_KEY = 'mb-profile';
const DAILY_KEY = 'mb-daily';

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

function tone(ok) {
  if (muted) return;
  unlockAudio();
  if (!ctx) return;
  try {
    const osc = ctx.createOscillator();
    const gain = ctx.createGain();
    osc.frequency.value = ok ? 660 : 180;
    gain.gain.setValueAtTime(.08, ctx.currentTime);
    gain.gain.exponentialRampToValueAtTime(.001, ctx.currentTime + .18);
    osc.connect(gain).connect(ctx.destination);
    osc.start();
    osc.stop(ctx.currentTime + .2);
  } catch { /* ignore a single missed beep */ }
}

function show(id) {
  playing = false;
  clearInterval(timer);
  for (const name of ['menu', 'game', 'result', 'daily', 'profile']) $(name).hidden = name !== id;
  document.body.dataset.screen = id;
}

function menu() { show('menu'); renderWho(); }

function blankProfile() { return { name: '', xp: 0, history: [] }; }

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
  if (mode === 'duel') remember('Local battle', scores.join(' / '), Math.max(scores[0], scores[1]));
  else remember(mode === 'hang' ? 'Hangman' : 'Solo', `${scores[0]} pts`, scores[0]);
}

function start(m) {
  unlockAudio();
  mode = m;
  const category = $('category').value;
  deck = (Array.isArray(SONGS) ? SONGS : []).filter(song => category === 'All' || song.category === category);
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
  index = active = misses = 0;
  letters = new Set();
  hints = 3;
  clocks = m === 'duel' ? [45, 45] : [60];
  scores = [0, 0];
  settled = false;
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
  if (!playing || mode === 'hang') return;
  const now = performance.now();
  clocks[active] = Math.max(0, clocks[active] - (now - last) / 1000);
  last = now;
  if (!clocks[active]) finish();
  else stats();
}

function stats() {
  $('stats').textContent = mode === 'duel'
    ? `P${active + 1} turn • ${Math.ceil(clocks[0])}s / ${Math.ceil(clocks[1])}s`
    : mode === 'hang'
      ? `${6 - misses} lives • ${scores[0]} pts`
      : `${Math.ceil(clocks[0])}s • ${scores[0]} pts`;
  $('bar').max = mode === 'hang' ? 6 : mode === 'duel' ? 45 : 60;
  $('bar').value = mode === 'hang' ? 6 - misses : clocks[active];
}

function draw() {
  const question = deck[index];
  stats();
  $('artist').textContent = `${question.artist} • ${question.category}`;
  $('clue').textContent = question.clue;
  $('mask').textContent = [...question.answer.toUpperCase()].map(letter => letters.has(letter) ? letter : '_').join(' ');
  $('keys').replaceChildren(...[...'ABCDEFGHIJKLMNOPQRSTUVWXYZ'].map(letter => {
    const button = document.createElement('button');
    button.type = 'button';
    button.textContent = letter;
    button.disabled = letters.has(letter);
    button.onclick = () => guess(letter, true);
    return button;
  }));
  $('hint').disabled = !hints || mode === 'duel';
  $('hint').textContent = `Hint (${hints})`;
  $('answer').value = '';
}

function next() {
  index++;
  letters.clear();
  if (index >= deck.length) { finish(); return; }
  draw();
}

function guess(value, letter = false) {
  if (!playing) return;
  tick();
  if (!playing) return;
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
  } else if (value === answer) {
    win();
    return;
  }
  tone(false);
  $('message').textContent = 'Try again';
  if (mode === 'hang') {
    misses++;
    if (misses >= 6) { finish(); return; }
  } else {
    clocks[active] = Math.max(0, clocks[active] - 3);
    if (!clocks[active]) { finish(); return; }
  }
  draw();
}

function win() {
  tone(true);
  scores[active] += 100;
  $('message').textContent = 'Correct! +100';
  if (mode === 'duel') active = 1 - active;
  next();
}

function finish() {
  playing = false;
  clearInterval(timer);
  $('game').hidden = true;
  $('result').hidden = false;
  document.body.dataset.screen = 'result';
  $('resultText').textContent = mode === 'duel'
    ? `Player ${clocks[active] === 0 ? 2 - active : scores[0] === scores[1] ? active + 1 : scores[0] > scores[1] ? 1 : 2} wins • ${scores.join(' / ')}`
    : `Game over • ${scores[0]} points`;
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
  for (const song of SONGS) ranked.push({ song, hex: await digestHex(day + song.artist + song.clue) });
  ranked.sort((a, b) => a.hex < b.hex ? -1 : a.hex > b.hex ? 1 : 0);
  return ranked.slice(0, 5).map(item => item.song);
}

function loadDaily() {
  const day = utcDay();
  const saved = loadJSON(DAILY_KEY, null);
  if (!saved || saved.day !== day || !Number.isInteger(saved.index)) return { day, index: 0, score: 0 };
  return { day, index: Math.min(5, saved.index), score: saved.score || 0 };
}

function drawDaily() {
  $('dailyStats').textContent = `Daily ${Math.min(dailyState.index, 5)}/5 · ${dailyState.score} correct`;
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
    $('dailyNext').textContent = dailyState.index >= 5 ? 'See result' : 'Next';
    return;
  }
  if (dailyState.index >= 5) {
    $('dailyMeta').textContent = `${dailyState.day} UTC · resets at midnight UTC`;
    $('dailyClue').textContent = 'That’s today’s five.';
    $('dailyMessage').textContent = `${dailyState.score}/5 correct. Come back tomorrow.`;
    $('dailyForm').hidden = true;
    return;
  }
  const question = dailySongs[dailyState.index];
  $('dailyMeta').textContent = `${question.artist} • ${question.category} • ${dailyState.day} UTC`;
  $('dailyClue').textContent = question.clue;
  $('dailyMessage').textContent = '';
  $('dailyForm').hidden = false;
  $('dailyAnswer').value = '';
}

async function openDaily() {
  unlockAudio();
  show('daily');
  $('dailyMessage').textContent = 'Picking today’s five…';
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
  if (submitDaily.lock || !dailyState || dailyState.index >= 5 || dailyReveal) return;
  submitDaily.lock = true;
  try {
    const question = dailySongs[dailyState.index];
    if (!question) return;
    const correct = value.trim().toLowerCase() === question.answer.toLowerCase();
    if (correct) {
      dailyState.score++;
      remember('Daily', `${dailyState.score}/5 · ${dailyState.day}`, 100, { day: dailyState.day });
    } else {
      remember('Daily', `${dailyState.score}/5 · ${dailyState.day}`, 0, { day: dailyState.day });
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
  $('profileStats').textContent = data.name
    ? `${data.name} · ${data.xp} points saved on this phone`
    : `${data.xp} points saved on this phone. Add a nickname if you want one.`;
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
  if (!playing) return;
  tick();
  if (!playing) return;
  $('message').textContent = `Answer: ${deck[index].answer}`;
  if (mode === 'hang') { if (++misses >= 6) return finish(); }
  else {
    clocks[active] = Math.max(0, clocks[active] - 5);
    if (!clocks[active]) return finish();
  }
  next();
};
$('hint').onclick = () => {
  unlockAudio();
  if (!playing || !hints || mode === 'duel') return;
  const letter = [...deck[index].answer.toUpperCase()].find(char => !letters.has(char));
  if (letter) { hints--; guess(letter, true); }
};
$('home').onclick = menu;
$('again').onclick = menu;
$('sound').onclick = () => {
  unlockAudio();
  muted = !muted;
  $('sound').textContent = muted ? 'Sound off' : 'Sound on';
};
document.querySelectorAll('[data-mode]').forEach(button => { button.onclick = () => start(button.dataset.mode); });
$('dailyOpen').onclick = () => { openDaily(); };
$('dailyHome').onclick = menu;
$('dailyForm').onsubmit = event => { event.preventDefault(); unlockAudio(); submitDaily($('dailyAnswer').value); };
$('dailyNext').onclick = () => { dailyReveal = null; drawDaily(); };
$('profileOpen').onclick = openProfile;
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
addEventListener('pointerdown', unlockAudio);
addEventListener('touchstart', unlockAudio, { passive: true });
renderWho();
probeApi();

if ('serviceWorker' in navigator && (location.protocol === 'https:' || location.hostname === 'localhost' || location.hostname === '127.0.0.1')) {
  navigator.serviceWorker.register('sw.js').catch(() => {});
}
