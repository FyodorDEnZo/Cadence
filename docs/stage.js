// The home page is a 40-second song. Where you've scrolled to is its playhead, t, and draw(t) puts everything in its
// place for that moment. "Lock it" plays the song, which scrolls the page; scroll yourself and you're in charge again.
{
const $ = id => document.getElementById(id), show = $('show'), stage = $('stage'), mac = $('mac'), screen = $('screen'), wall = $('wall');
const calm = matchMedia('(prefers-reduced-motion: reduce)');
const END = 40, START = 2, LOOP = 8;  // the films and the beat start at START; each look sings the same eight seconds
const CUTS = [[0, 'camcorder'], [6, 'northern-lights'], [14, 'cut-paste'], [16, 'chrome'], [18, 'silk'], [20, 'film-roll'], [30, 'cut-paste']];
// When each line starts, and when its words land. The first one is sung by the Mac at the same time.
const LINES = [[6, [0, .5, 1, 2, 2.25, 2.5, 3]], [14, [0, .5, 1, 1.5, 2]], [22, [0, .25, .5, 1, 1.5, 2, 2.5]], [30]];
const make = (tag, set = {}, ...kids) => { const e = Object.assign(document.createElement(tag), set); e.append(...kids); return e; };
const clamp = (x, a = 0, b = 1) => Math.min(b, Math.max(a, x));
const ramp = (t, a, b) => { const x = clamp((t - a) / (b - a)); return x * x * (3 - 2 * x); };
const glide = (t, a, b) => { const x = clamp((t - a) / (b - a)); return x < .5 ? 8 * x ** 4 : 1 - (-2 * x + 2) ** 4 / 2; };
const mix = (a, b, x) => a + (b - a) * x;
const set = (e, o) => { e.style.opacity = o; e.style.visibility = o > .01 ? 'visible' : 'hidden'; };

let t = 0, goal = 0, stuck = 0, touring = false, frozen = calm.matches, near = true, box = {};
const words = [...$('lyrics').children].map(li => {
  const h = li.querySelector('h2'), spans = h.textContent.split(' ').map(w => make('span', {textContent: w}));
  h.replaceChildren(...spans.flatMap((s, i) => i ? [' ', s] : [s]));
  return spans;
});

// MARK: films

const films = new Map();
function film(name) {
  if (!films.has(name)) {
    const v = make('video', {muted: true, loop: true, playsInline: true, preload: 'auto', poster: `stage/${name}-wide.jpg`, src: `stage/${name}-wide.mp4`});
    v.setAttribute('aria-hidden', 'true'); v.tabIndex = -1;
    films.set(name, v);
    $('off').before(v);
  }
  return films.get(name);
}
const nameAt = t => CUTS.findLast(c => c[0] <= Math.max(t, 0))[1];
const apart = (a, b) => { const d = ((a - b) % LOOP + LOOP) % LOOP; return d > LOOP / 2 ? d - LOOP : d; };
let lead = null, choir = null, waited = 0;

/// Plays what's on screen, and the next film unseen just before its turn, all at the same point in the song.
function run() {
  const next = film(nameAt(t)), live = near && !frozen && t > START - .1, was = lead;
  // On a slow computer the last film keeps singing until the next is ready to take over mid-word.
  const late = live && was && !was.paused && next !== was && (next.paused || next.seeking || next.readyState < 3 || Math.abs(apart(next.currentTime, was.currentTime)) > .15);
  if (!late) waited = 0; else waited ||= performance.now();
  if (next !== lead && (!late || performance.now() - waited > 2500)) {
    if (was && was.readyState && Math.abs(apart(next.currentTime, was.currentTime)) > .1) next.currentTime = was.currentTime;
    lead = next;
    for (const v of films.values()) v.classList.toggle('on', v === lead);
  }
  const ready = live ? [lead, next, film(nameAt(t + 1)), ...(choir && t > 28 ? [choir] : [])] : [];
  for (const v of [...films.values(), ...(choir ? [choir] : [])]) {
    if (!ready.includes(v)) { if (!v.paused) v.pause(); continue; }
    if (v.paused) { if (v !== lead && Math.abs(apart(v.currentTime, lead.currentTime)) > .05) v.currentTime = lead.currentTime; v.play().catch(() => {}); }
    else if (v !== lead && !v.seeking && Math.abs(apart(v.currentTime, lead.currentTime)) > .12) v.currentTime = (lead.currentTime + .05) % LOOP;
  }
  if (t <= START - .1 && lead.currentTime > .05 && !lead.seeking) lead.currentTime = 0;
}

// MARK: the light in the room comes from the film itself

const dab = make('canvas', {width: 8, height: 5}).getContext('2d'), soft = make('canvas', {width: 40, height: 25}).getContext('2d'), glow = $('glow').getContext('2d'), spill = $('spill').getContext('2d');
let lit = 0;
function light(now) {
  if (now - lit < 45 || !lead || lead.readyState < 2) return;
  lit = now;
  dab.drawImage(lead, 0, 0, 8, 5);
  soft.imageSmoothingQuality = 'high';
  soft.drawImage(dab.canvas, 0, 0, 40, 25);
  for (const [c, r] of [[glow, [120, 75, 15, 120, 75, 118]], [spill, [120, 0, 8, 120, 0, 126]]]) {
    c.globalCompositeOperation = 'copy';
    c.imageSmoothingQuality = 'high';
    c.filter = 'saturate(1.5)';
    if (c === spill) { c.setTransform(1, 0, 0, -1, 0, 150); } else c.setTransform(1, 0, 0, 1, 0, 0);
    c.drawImage(soft.canvas, 0, 0, 240, 150);
    c.setTransform(1, 0, 0, c === glow ? .625 * 1.02 : 1, 0, c === glow ? 27 : 0);
    c.globalCompositeOperation = 'destination-in';
    const g = c.createRadialGradient(...r);
    for (let i = 0; i <= 8; i++) g.addColorStop(i / 8, `rgba(0,0,0,${((1 + Math.cos(i / 8 * Math.PI)) / 2) ** 1.2})`);
    c.fillStyle = g;
    c.fillRect(0, -200, 240, 700);
  }
}

// MARK: where things go

const LID = .6465, TALL = .668;  // the lid's and the whole Mac's height, for a width of 1
function measure() {
  const w = stage.clientWidth, h = stage.clientHeight, up = w / h < 1, side = parseFloat(getComputedStyle($('hello')).left);
  const hello = $('hello').offsetHeight + parseFloat(getComputedStyle($('hello')).bottom);
  const fit = (wide, high) => Math.min(wide, high / TALL);
  const box1 = (width, x, foot) => ({width, x: x - width / 2, y: foot - width * TALL});
  const W = fit(w * (up ? .86 : .66), h - hello - 88 - (up ? 24 : 34));
  const intro = box1(W, w / 2, h - hello - (up ? 24 : 34));
  if (up) intro.y = mix(66, intro.y, .5);
  const big = up ? Math.min(w * 1.62, h * .9) : fit(w * .88, h - 64 - 92), solo = box1(big, w / 2, up ? h * .48 + big * TALL / 2 : h - 88);
  const half = fit(up ? w * .84 : w * .49, up ? h * .36 : h * .7), beside = up ? box1(half, w / 2, Math.max(76, h * .115) + half * TALL) : box1(half, w - side - half * .535, h * .48 + half * TALL / 2);
  const wallW = Math.max(w * 1.04, (h * 1.04) * 1.6), yours = wallW * 438 / 2240, one = yours / .971;
  const among = {width: one, x: w / 2 - one / 2, y: h / 2 - one * (.0145 + .607 / 2)};
  box = {w, h, up, side, W, intro, solo, beside, among, wallW};
  mac.style.fontSize = W / 100 + 'px';
  wall.style.width = wallW + 'px'; wall.style.height = wallW / 1.6 + 'px';
  const glowW = 2.5;
  Object.assign($('glow').style, {width: W * glowW + 'px', height: W * glowW / 1.6 + 'px'});
  Object.assign($('spill').style, {width: W * 1.9 + 'px', height: W * .42 + 'px'});
  const card = up ? Math.min(w * .3, h * .2) : Math.min(half * .36, h * .36);
  $('cards').style.width = (box.card = card) + 'px';
  const l = $('lyrics');
  l.style.top = up ? beside.y + half * TALL + 34 + 'px' : h * .25 + 'px';
  box.tops = [...l.children].map(li => li.offsetTop);
  goal = place();
}
const length = () => show.offsetHeight - stage.offsetHeight;
const place = () => clamp(-show.getBoundingClientRect().top / length()) * END;
const scrollFor = s => show.offsetTop + s / END * length();

function at(a, b, x) { return {width: a.width * (b.width / a.width) ** x, x: 0, y: 0, ...{cx: mix(a.x + a.width / 2, b.x + b.width / 2, x), cy: mix(a.y + a.width * LID / 2, b.y + b.width * LID / 2, x)}}; }

function draw() {
  const {W, intro, solo, beside, among, wallW, h} = box, dark = ramp(t, .1, .95), root = show.style;
  root.setProperty('--d', dark.toFixed(3));
  set($('hello'), 1 - ramp(t, .05, .7));
  $('hello').inert = t > .5;
  set($('home'), t < .22 ? 1 : 0);
  set($('off'), t < .22 ? 0 : 1 - ramp(t, 1.5, 2));
  set($('clock'), ramp(t, 1.1, 1.7));

  // the camera: closer, then aside for the words, then back until the Mac is one of many
  const jump = (a, b) => calm.matches ? +(t >= (a + b) / 2) : glide(t, a, b);
  const pull = jump(30, 34);
  let m = t < 5 ? at(intro, solo, jump(.5, 2)) : t < 29 ? at(solo, beside, jump(5, 6.3)) : at(beside, among, pull);
  const s = m.width / W, x = m.cx - m.width / 2, y = m.cy - m.width * LID / 2, foot = y + m.width * TALL;
  mac.style.transform = `translate(${x}px,${y}px) scale(${s})`;
  const shell = 1 - ramp(t, 31, 33);
  mac.style.setProperty('--shell', shell);
  for (const e of [mac.querySelector('.base'), $('notch')]) set(e, shell);
  mac.querySelector('.lid').style.background = mac.querySelector('.lid').style.boxShadow = shell < 1 ? 'none' : '';

  const beat = lead && !frozen && t > START ? 1 - (lead.currentTime * 2 % 1) : 0, bright = ramp(t, 1.6, 2.1) * (1 - ramp(t, 30.5, 33));
  $('glow').style.transform = `translate(${m.cx - m.width * 1.25}px,${m.cy - m.width * 1.25 / 1.6}px) scale(${s})`;
  $('glow').style.opacity = bright * (.82 + .18 * beat * beat);
  $('desk').style.transform = `translateY(${foot - 1}px)`;
  set($('desk'), 1 - ramp(t, 30.5, 32));
  $('spill').style.transform = `translate(${m.cx - m.width * .95}px,${foot}px) scale(${s})`;
  $('spill').style.opacity = bright * (.5 + .12 * beat * beat);

  // the lines
  const now = LINES.findLastIndex(l => t >= l[0] - .05), list = $('lyrics');
  const seen = ramp(t, 5.6, 6) * (1 - ramp(t, 29.6, 30.1));
  set(list, seen);
  if (seen > 0) {
    const k = clamp(now, 0, 2);
    list.style.transform = `translateY(${-box.tops[k]}px)`;
    [...list.children].forEach((li, i) => { li.className = i < k ? 'past' : i === k ? 'now' : i === k + 1 ? 'next' : 'later'; });
    words.forEach((spans, i) => spans.forEach((w, j) => w.classList.toggle('lit', i < k || (i === k && t >= LINES[i][0] + LINES[i][1][j] - .04))));
  }

  // the cards come up out of the Mac
  const c = ramp(t, 22.4, 22.6) * (1 - ramp(t, 29.3, 29.9)), card = box.card;
  set($('cards'), c);
  if (c) {
    const midX = m.cx, midY = m.cy - card * .62;
    $('cards').style.transform = `translate(${midX - card / 2}px,${midY}px)`;
    [...$('cards').children].forEach((img, i) => {
      const p = calm.matches ? 1 : 1 - (1 - clamp((t - 22.5 - i * .5) / .7)) ** 4, side = [-1, 1, 0][i];
      img.style.transform = `translate(${side * 92 * p}%,${(1 - p) * 70 + Math.abs(side) * 7}%) rotate(${side * 7 * p}deg) scale(${mix(.5, 1, p)})`;
      img.style.opacity = clamp(p * 3);
    });
  }

  // the wall is always built round the Mac's screen, so pulling back reveals it
  const k = m.width * .971 / (wallW * 438 / 2240), there = ramp(t, 30, 30.8);
  set(wall, there);
  if (there) wall.style.transform = `translate(${m.cx - wallW * k / 2}px,${m.y + m.cy + m.width * (.0145 + .607 / 2 - LID / 2) - wallW / 1.6 * k / 2}px) scale(${k})`;
  set($('veil'), ramp(t, 30.6, 32.5));
  set($('all'), ramp(t, 33.6, 34.4));
  wall.inert = $('all').inert = t < 33.6;
  if (t < 33.6) $('tag').style.opacity = 0;

  set($('bar'), ramp(t, 1, 1.8));
  $('bar').inert = t < 1;
  if (document.activeElement !== $('seek') || touring) $('seek').value = t;
  $('seek').style.setProperty('--p', t / END * 100 + '%');
  $('time').textContent = '0:' + String(Math.floor(t)).padStart(2, '0');
  const tint = dark > .5 && place() < END - .01 ? '#060609' : '#ffffff', meta = document.querySelector('meta[name=theme-color]');
  if (meta.content !== tint) meta.content = tint;
}

// MARK: time

let before = performance.now(), told = null;
function tick(now) {
  const dt = Math.min((now - before) / 1000, .1);
  before = now;
  if (touring) {
    if (Math.abs(scrollY - told) > 6) tour(false);  // someone dragged the scroll bar
    else {
      if (t < START) t = Math.min(t + dt, lead.readyState > 2 ? START : START - .15);
      else if (lead && !lead.paused && !lead.seeking) t = Math.min(END, t + clamp(apart(lead.currentTime, t - START), 0, .25));
      // A browser that won't play the film, or is still fetching it, doesn't hold up the page for long.
      if (lead.paused || lead.readyState < 3) { if (t >= START - .16 && (stuck += dt) > 2) t = Math.min(END, t + dt); } else stuck = 0;
      goal = t;
      scrollTo({top: scrollFor(t), behavior: 'instant'});
      told = scrollY;
      if (t >= END) { tour(false); $('get').scrollIntoView({behavior: 'smooth'}); }
    }
  } else t = calm.matches || Math.abs(goal - t) < .002 ? goal : mix(t, goal, 1 - Math.exp(-dt * 11));
  if (near) { run(); draw(); if (t > START - .5 && t < 33) light(now); }
  requestAnimationFrame(tick);
}

function hold(on) {
  frozen = on;
  button(!on);
}
function button(on) {
  $('play').setAttribute('aria-pressed', on);
  $('play').setAttribute('aria-label', on ? 'Pause' : 'Play');
}
function tour(on) {
  touring = on;
  if (on) { frozen = false; stuck = 0; told = scrollY; }
  button(on);
}
addEventListener('scroll', () => { if (!touring) goal = place(); }, {passive: true});
const mine = () => { if (touring) { tour(false); goal = place(); } };
addEventListener('wheel', mine, {passive: true});
addEventListener('touchmove', mine, {passive: true});
addEventListener('keydown', e => { if (/^(Arrow|Page|Home|End)|^ $/.test(e.key) && !/BUTTON|INPUT|A|SUMMARY/.test(e.target.tagName)) mine(); });
new ResizeObserver(measure).observe(stage);
document.fonts?.ready.then(measure);
new IntersectionObserver(([e]) => { near = e.isIntersecting; if (!near) { for (const v of films.values()) v.pause(); choir?.pause(); } }).observe(stage);

$('lock').addEventListener('click', () => {
  $('play').focus({preventScroll: true});
  hear(true);
  if (calm.matches) { hold(false); scrollTo({top: scrollFor(3), behavior: 'instant'}); return; }  // no moving page
  scrollTo({top: scrollFor(0), behavior: 'instant'});
  t = goal = 0;
  tour(true);
});
$('play').addEventListener('click', () => {
  if (calm.matches) return hold(!frozen);
  if (touring) { tour(false); frozen = true; } else { t = goal = place(); if (t > END - 1) t = goal = START; scrollTo({top: scrollFor(t), behavior: 'instant'}); follow(); tour(true); }
});
/// Picking up mid-song, the film jumps to the page's place, so the words land together again.
function follow() { if (t > START && lead) { const s = (t - START) % LOOP; lead.currentTime = s; for (const v of films.values()) if (v !== lead) v.currentTime = s; } }
$('seek').addEventListener('input', () => { const s = +$('seek').value; if (touring) tour(false); goal = s; scrollTo({top: scrollFor(s), behavior: 'instant'}); });

const clock = () => {
  const d = new Date(), time = d.toLocaleTimeString([], {hour: 'numeric', minute: '2-digit'}).replace(/\s?[ap]\.?m\.?/i, '');
  for (const e of document.querySelectorAll('.time')) e.textContent = time;
  $('clock').querySelector('span').textContent = d.toLocaleDateString([], {weekday: 'long', month: 'long', day: 'numeric'});
};
clock();
setInterval(clock, 5000);

// MARK: the wall: ten by ten, with your Mac where the middle four would be

fetch('looks/looks.json').then(r => r.json()).then(({looks}) => {
  let k = 0;
  for (let cell = 0; cell < 100; cell++) {
    const x = cell % 10, y = Math.floor(cell / 10);
    if ((x === 4 || x === 5) && (y === 4 || y === 5)) continue;
    const look = looks[k++ * 37 % 96], a = make('a', {href: `looks/#${look.slug}`, tabIndex: -1});
    a.setAttribute('aria-label', look.look.name);
    a.style.left = x * 10 + '%'; a.style.top = y * 10 + '%';
    wall.append(a);
  }
}).catch(() => {});
wall.setAttribute('aria-hidden', 'true');  // the same looks are on the looks page, in order
wall.addEventListener('pointerover', e => {
  const a = e.target.closest('a'), tag = $('tag');
  if (!a) { tag.style.opacity = 0; return; }
  const r = a.getBoundingClientRect();
  tag.textContent = a.getAttribute('aria-label');
  tag.style.transform = `translate(${clamp(r.left + r.width / 2 - tag.offsetWidth / 2, 8, box.w - tag.offsetWidth - 8)}px,${Math.max(70, r.top - stage.getBoundingClientRect().top - 38)}px)`;
  tag.style.opacity = 1;
});
wall.addEventListener('pointerleave', () => { $('tag').style.opacity = 0; });

/// The rest of the films wait until the page itself is up.
function fetchRest() {
  for (const [, name] of CUTS) film(name);
  if (choir) return;
  choir = make('video', {muted: true, loop: true, playsInline: true, preload: 'auto', poster: 'stage/choir.jpg', src: 'stage/choir.mp4'});
  choir.tabIndex = -1;
  wall.prepend(choir);
}
/// In Low Power Mode, Safari won't play even a silent film until you've clicked, and then only those started by the
/// click. So the first click starts them all, and run() pauses the ones that aren't on.
function unlock() {
  fetchRest();
  for (const v of [...films.values(), choir]) {
    if (v.paused) v.play().catch(() => {});
    if (!near) v.pause();
  }
}
addEventListener('click', unlock, {once: true, capture: true});
film('camcorder');
addEventListener('load', () => setTimeout(fetchRest, 600));

// MARK: sound — a small original beat, played live and kept on the film's clock

let audio = null, out = null, step = -1, timer = 0;
const CHORDS = [[57, 60, 64, 71], [53, 57, 60, 67], [48, 55, 64, 67], [55, 59, 62, 69]];
const hz = n => 440 * 2 ** ((n - 69) / 12);
function tone(type, freq, at, length, volume, cut = 20000, rise = .008) {
  const o = audio.createOscillator(), g = audio.createGain(), f = audio.createBiquadFilter();
  o.type = type; o.frequency.value = freq; f.type = 'lowpass'; f.frequency.value = cut;
  g.gain.setValueAtTime(0, at); g.gain.linearRampToValueAtTime(volume, at + rise); g.gain.exponentialRampToValueAtTime(.0008, at + length);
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
  const chord = CHORDS[n >> 4], k = n % 16, full = t > 29.5;
  if (k % 4 === 0) { const o = tone('sine', 150, at, .3, .8); o.frequency.setValueAtTime(150, at); o.frequency.exponentialRampToValueAtTime(43, at + .11); }
  if (k % 8 === 4) hiss(at, .17, .35, 1400);
  if (k % 4 === 2 && t > 5.5) hiss(at, .05, .22, 7500);
  if ([0, 3, 6, 10, 14].includes(k)) tone('sawtooth', hz(chord[0] - 24), at, .24, .3, 420);
  if (k % 2 === 0) tone('triangle', hz(chord[(n / 2 * 3) % 4] + 12), at, .34, .11, 3200);
  if (k === 0) for (const note of chord) tone('sawtooth', hz(note), at, 1.9, .035, 1100);
  // everyone joins in at the end: each note a few voices wide
  if (k === 0 && full) for (const note of chord) for (const off of [-.09, .07, 12.05]) tone('sawtooth', hz(note + off), at, 2.1, .03, 1700, .12);
}
function schedule() {
  if (!lead || lead.paused || !near || t < START - .05) return;
  const reach = lead.currentTime + .14, last = Math.floor(reach / .125);
  if (step > last + 1 || step < last - 3) step = last - 1;  // it looped, or jumped
  while (step < last) { step++; if (step < 64) play(step, Math.max(audio.currentTime, audio.currentTime + step * .125 - lead.currentTime)); }
}
async function hear(on) {
  $('sound').setAttribute('aria-pressed', on);
  clearInterval(timer);
  if (!on) { audio?.suspend(); return; }
  if (!audio) {
    audio = new AudioContext();
    out = audio.createDynamicsCompressor();
    const volume = audio.createGain();
    volume.gain.value = .5;
    out.connect(volume).connect(audio.destination);
  }
  await audio.resume();
  step = -1;
  if (t < 1) { hiss(audio.currentTime + .1, .05, .5, 2600); tone('sine', 92, audio.currentTime + .1, .16, .5); }  // the click of the lock
  timer = setInterval(schedule, 30);
}
$('sound').addEventListener('click', () => hear($('sound').getAttribute('aria-pressed') !== 'true'));

$('copy').addEventListener('click', async () => {
  try { await navigator.clipboard.writeText($('cmd').textContent); $('copy').textContent = 'Copied'; }
  catch { getSelection().selectAllChildren($('cmd')); $('copy').textContent = 'Press ⌘C'; }
  setTimeout(() => { $('copy').textContent = 'Copy'; }, 1800);
});

measure();
t = goal;  // reloaded part-way down
run();
draw();
requestAnimationFrame(tick);
}
