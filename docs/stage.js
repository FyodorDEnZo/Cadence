// The home page: the stage that sings, the words you scroll through, the line you tap, and the wall of looks.
{
const $ = id => document.getElementById(id), root = document.documentElement;
const calm = matchMedia('(prefers-reduced-motion: reduce)'), tall = matchMedia('(max-aspect-ratio: 4/5)');
const LOOKS = [['cut-paste', 'Cut & Paste'], ['northern-lights', 'Northern Lights'], ['chrome', 'Chrome'], ['silk', 'Silk'],
               ['halftone', 'Halftone'], ['camcorder', 'Camcorder'], ['diary', 'Diary'], ['film-roll', 'Film Roll']];
const LENGTH = 8;  // every look sings the same eight seconds: four bars at 120 beats a minute
const make = (tag, set = {}, ...kids) => { const e = Object.assign(document.createElement(tag), set); e.append(...kids); return e; };

// MARK: the stage

let now = Math.max(0, LOOKS.findIndex(l => l[0] === root.dataset.look));
let video = null, seen = true, held = calm.matches, chosen = false, turn = 0;
const films = new Map();

function film(slug) {
  const key = slug + (tall.matches ? '-tall' : '-wide');
  if (!films.has(key)) {
    const v = make('video', {muted: true, playsInline: true, preload: 'auto', poster: `stage/${key}.jpg`, src: `stage/${key}.mp4`});
    v.setAttribute('aria-hidden', 'true');
    v.tabIndex = -1;
    v.addEventListener('ended', () => {
      if (v !== video) return;
      // Left alone, it moves on at the end of each round; once you've picked a look, or scrolled past, it stays.
      if (chosen || !seen) { v.currentTime = 0; v.play().catch(() => {}); } else show(now + 1, 0);
    });
    films.set(key, v);
    $('screens').append(v);
  }
  return films.get(key);
}

const buttons = LOOKS.map(([slug, name], i) => {
  const bar = make('i'), button = make('button', {type: 'button'}, make('img', {src: `stage/${slug}-wide.jpg`, alt: '', decoding: 'async'}),
    make('span', {className: 'bar'}, bar), make('span', {className: 'n', textContent: name}));
  button.addEventListener('click', () => { chosen = true; show(i); });
  button.addEventListener('pointerenter', () => film(slug), {once: true});
  $('looks').append(make('li', {}, button));
  return {button, bar};
});

/// Changes look without missing a beat: the next film starts from the same moment in the song.
async function show(i, at) {
  now = (i + LOOKS.length) % LOOKS.length;
  const mine = ++turn, slug = LOOKS[now][0], next = film(slug), last = video;
  buttons.forEach((b, k) => b.button.setAttribute('aria-pressed', k === now));
  const time = () => at ?? (last ? last.currentTime : calm.matches ? 3.4 : 0);
  const wear = () => {
    if (mine !== turn) return;
    root.dataset.look = slug;
    try { localStorage.look = slug; } catch {}
    for (const f of films.values()) f.classList.toggle('on', f === next);
    if (last && last !== next) setTimeout(() => { if (video !== last) last.pause(); }, 260);
    video = next;
    setTimeout(() => { if (mine === turn) film(LOOKS[(now + 1) % LOOKS.length][0]); }, 1200);  // ready for the next one
  };
  if (next === last) { if (at !== undefined) next.currentTime = at; wear(); if (!held) next.play().catch(() => {}); return; }
  if (next.readyState < 1) await new Promise(r => { next.addEventListener('loadedmetadata', r, {once: true}); next.addEventListener('error', r, {once: true}); });
  if (mine !== turn) return;
  next.currentTime = Math.min(time(), LENGTH - .05);
  if (!held) next.play().catch(() => {});
  if (next.seeking || next.readyState < 2) await new Promise(r => { next.addEventListener('seeked', r, {once: true}); setTimeout(r, 1500); });
  if (!held && last && !last.paused && Math.abs(next.currentTime - last.currentTime) > .08 && at === undefined) next.currentTime = Math.min(last.currentTime + .03, LENGTH - .05);
  wear();
}

function hold(on) {
  held = on;
  $('hold').setAttribute('aria-pressed', on);
  $('hold').setAttribute('aria-label', on ? 'Play' : 'Pause');
  if (video) on ? video.pause() : video.play().catch(() => {});
}
$('hold').addEventListener('click', () => hold(!held));
tall.addEventListener('change', () => show(now));
new IntersectionObserver(([e]) => {
  seen = e.isIntersecting;
  if (video && !held) seen ? video.play().catch(() => {}) : video.pause();
}, {threshold: .15}).observe($('stage'));
addEventListener('keydown', e => {
  if (!seen || e.metaKey || e.ctrlKey || e.altKey || /INPUT|TEXTAREA/.test(e.target.tagName)) return;
  const step = {ArrowRight: 1, ArrowLeft: -1}[e.key];
  if (step) { e.preventDefault(); chosen = true; show(now + step); }
});

function tick() {
  if (seen && video) {
    const part = Math.min(video.currentTime / LENGTH, 1);
    buttons.forEach((b, k) => { b.bar.style.transform = `scaleX(${k === now ? part : 0})`; });
  }
  requestAnimationFrame(tick);
}
requestAnimationFrame(tick);

const clock = () => {
  const d = new Date();
  $('clock').querySelector('b').textContent = d.toLocaleTimeString([], {hour: 'numeric', minute: '2-digit'}).replace(/\s?[ap]\.?m\.?/i, '');
  $('clock').querySelector('span').textContent = d.toLocaleDateString([], {weekday: 'long', month: 'long', day: 'numeric'});
};
clock();
setInterval(clock, 5000);

// MARK: sound — a small original beat, played live and kept on the film's clock

let audio = null, out = null, step = -1, beatTimer = 0;
const CHORDS = [[57, 60, 64, 71], [53, 57, 60, 67], [48, 55, 64, 67], [55, 59, 62, 69]];
const hz = n => 440 * 2 ** ((n - 69) / 12);

function tone(type, freq, at, length, volume, cut = 20000) {
  const o = audio.createOscillator(), g = audio.createGain(), f = audio.createBiquadFilter();
  o.type = type; o.frequency.value = freq; f.type = 'lowpass'; f.frequency.value = cut;
  g.gain.setValueAtTime(0, at); g.gain.linearRampToValueAtTime(volume, at + .008); g.gain.exponentialRampToValueAtTime(.0008, at + length);
  o.connect(f).connect(g).connect(out); o.start(at); o.stop(at + length + .05);
  return o;
}
function hiss(at, length, volume, low) {
  const buffer = audio.createBuffer(1, audio.sampleRate * length, audio.sampleRate), data = buffer.getChannelData(0);
  for (let i = 0; i < data.length; i++) data[i] = (Math.random() * 2 - 1) * (1 - i / data.length) ** 3;
  const s = audio.createBufferSource(), f = audio.createBiquadFilter(), g = audio.createGain();
  s.buffer = buffer; f.type = 'highpass'; f.frequency.value = low; g.gain.value = volume;
  s.connect(f).connect(g).connect(out); s.start(at);
}
function play(n, at) {  // n counts sixteenths through the four bars
  const chord = CHORDS[n >> 4], k = n % 16;
  if (k % 4 === 0) { const o = tone('sine', 150, at, .3, .8); o.frequency.setValueAtTime(150, at); o.frequency.exponentialRampToValueAtTime(43, at + .11); }
  if (k % 8 === 4) hiss(at, .17, .35, 1400);
  if (k % 4 === 2) hiss(at, .05, .22, 7500);
  if ([0, 3, 6, 10, 14].includes(k)) tone('sawtooth', hz(chord[0] - 24), at, .24, .3, 420);
  if (k % 2 === 0) tone('triangle', hz(chord[(n / 2 * 3) % 4] + 12), at, .34, .11, 3200);
  if (k === 0) for (const note of chord) tone('sawtooth', hz(note), at, 1.9, .035, 1100);
}
function schedule() {
  if (!video || video.paused || held) return;
  const reach = video.currentTime + .14, last = Math.floor(reach / .125);
  if (step > last + 1 || step < last - 3) step = last - 1;  // it looped, or jumped
  while (step < last) { step++; if (step < 64) play(step, Math.max(audio.currentTime, audio.currentTime + step * .125 - video.currentTime)); }
}
$('sound').addEventListener('click', async () => {
  const on = $('sound').getAttribute('aria-pressed') !== 'true';
  $('sound').setAttribute('aria-pressed', on);
  clearInterval(beatTimer);
  if (!on) { audio?.suspend(); return; }
  if (!audio) {
    audio = new AudioContext();
    out = audio.createDynamicsCompressor();
    const volume = audio.createGain();
    volume.gain.value = .5;
    out.connect(volume).connect(audio.destination);
  }
  await audio.resume();
  if (held) hold(false);
  step = -1;
  beatTimer = setInterval(schedule, 30);
});

// MARK: words that light as you scroll

{
  const p = $('sung').querySelector('p'), words = p.textContent.trim().split(/\s+/).map(w => make('span', {textContent: w}));
  p.replaceChildren(...words.flatMap(w => [w, ' ']));
  let waiting = false;
  const sing = () => {
    waiting = false;
    const box = p.getBoundingClientRect(), from = innerHeight * .82, to = innerHeight * .36;
    const part = (from - box.top) / (from - to + box.height * .72), at = Math.floor(part * words.length);
    words.forEach((w, i) => { w.classList.toggle('lit', i <= at); w.classList.toggle('now', i === at); });
  };
  addEventListener('scroll', () => { if (!waiting) { waiting = true; requestAnimationFrame(sing); } }, {passive: true});
  addEventListener('resize', sing);
  sing();
}

// MARK: tap a line

{
  const board = $('board'), line = $('line'), pad = $('pad'), field = $('words'), [big, small] = pad.children;
  const hows = [['slam', 'Slam'], ['tape', 'Tape'], ['glow', 'Glow'], ['rise', 'Rise']];
  let words = [], taps = [], timers = [];
  const say = (a, b) => { big.textContent = a; small.textContent = b; };
  const clear = () => { timers.forEach(clearTimeout); timers = []; words.forEach(w => w.classList.remove('lit')); };
  function reset() {
    clear();
    words = field.value.trim().split(/\s+/).filter(Boolean).slice(0, 14).map(w => make('span', {textContent: w}));
    line.replaceChildren(...words);
    taps = [];
    pad.disabled = !words.length;
    say(words.length ? 'Tap here' : 'Type a line first', words.length ? 'or press the space bar, once for each word' : '');
  }
  function replay() {
    clear();
    const end = taps.at(-1) - taps[0];
    words.forEach((w, i) => timers.push(setTimeout(() => w.classList.add('lit'), taps[i] - taps[0] + 350)));
    if (!calm.matches) timers.push(setTimeout(replay, end + 1900));
  }
  function tap() {
    if (!words.length) return;
    if (taps.length >= words.length) { taps = []; clear(); }
    taps.push(performance.now());
    words[taps.length - 1].classList.add('lit');
    board.classList.add('hit');
    setTimeout(() => board.classList.remove('hit'), 80);
    const left = words.length - taps.length;
    if (left) return say('Keep going', `${left} more ${left === 1 ? 'word' : 'words'}`);
    say('That’s your timing', 'tap to do it again');
    timers.push(setTimeout(replay, 900));
  }
  pad.addEventListener('pointerdown', e => { if (e.button === 0) { e.preventDefault(); pad.focus({preventScroll: true}); tap(); } });
  pad.addEventListener('keydown', e => { if (e.key === 'Enter' && !e.repeat) { e.preventDefault(); tap(); } });
  pad.addEventListener('click', e => { if (e.detail === 0 && e.pointerType === '') tap(); });  // screen readers
  let inView = false;
  const near = new IntersectionObserver(([e]) => { inView = e.isIntersecting; if (!inView) timers.forEach(clearTimeout); else if (taps.length && taps.length === words.length) replay(); }, {threshold: .6});
  near.observe(board);
  addEventListener('keydown', e => {
    if (e.code !== 'Space' || !inView || (e.target !== document.body && e.target !== pad)) return;
    e.preventDefault();
    if (!e.repeat) tap();
  });
  pad.addEventListener('keyup', e => { if (e.code === 'Space') e.preventDefault(); });
  field.addEventListener('input', reset);
  const set = document.querySelector('.how');
  for (const [how, name] of hows) {
    const b = make('button', {type: 'button', textContent: name});
    b.setAttribute('aria-pressed', how === 'slam');
    b.addEventListener('click', () => {
      board.dataset.how = how;
      for (const other of set.querySelectorAll('button')) other.setAttribute('aria-pressed', other === b);
      if (taps.length === words.length && words.length) replay();
    });
    set.append(b);
  }
  reset();
}

// MARK: the wall

fetch('looks/looks.json').then(r => r.json()).then(({looks}) => {
  $('wall').querySelector('h2').textContent = `${looks.length} looks`;
  const order = looks.map((l, i) => [i * 37 % looks.length, l]).sort((a, b) => a[0] - b[0]).map(x => x[1]);  // mixed, the same way each time
  for (const row of [order.slice(0, 12), order.slice(12, 24)]) {
    const lane = make('div', {className: 'lane'});
    for (const copy of calm.matches ? [0] : [0, 1]) for (const l of row) {
      const a = make('a', {href: `looks/#${l.slug}`}, make('img', {src: `looks/previews/${l.slug}.jpg`, alt: copy ? '' : l.look.name, loading: 'lazy'}), make('b', {textContent: l.look.name}));
      if (copy) { a.tabIndex = -1; a.setAttribute('aria-hidden', 'true'); }
      a.addEventListener('pointerenter', () => {
        if (calm.matches || a.querySelector('video')) return;
        const v = make('video', {muted: true, loop: true, playsInline: true, src: `looks/previews/${l.slug}.mp4`});
        v.addEventListener('playing', () => a.querySelector('img').after(v), {once: true});
        v.play().catch(() => {});
        a.addEventListener('pointerleave', () => { v.pause(); v.remove(); }, {once: true});
      });
      lane.append(a);
    }
    $('wall').append(lane);
  }
}).catch(() => {});

$('copy').addEventListener('click', async () => {
  try { await navigator.clipboard.writeText($('cmd').textContent); $('copy').textContent = 'Copied'; }
  catch { getSelection().selectAllChildren($('cmd')); $('copy').textContent = 'Press ⌘C'; }
  setTimeout(() => { $('copy').textContent = 'Copy'; }, 1800);
});

hold(calm.matches);
show(now);
}
