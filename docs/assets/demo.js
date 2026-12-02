/* Agent Widget demo, The App Mechanic style. Two robots to choose from (A: the app's art, B: a new terminal bot),
   both moved by damped springs and gravity: no keyframes. */
(() => {
'use strict';

const RM = matchMedia('(prefers-reduced-motion: reduce)');
const TAU = Math.PI * 2;
const rand = (a, b) => a + Math.random() * (b - a);
const clamp = (v, a, b) => Math.max(a, Math.min(b, v));

/* ---------- palettes: BotPalette.variants in Sources/AgentWidget/Bot.swift ---------- */
const c = (r, g, b) => `rgb(${Math.round(r * 255)},${Math.round(g * 255)},${Math.round(b * 255)})`;
const ink = c(0.12, 0.12, 0.16), cream = c(1, 0.95, 0.90), white = '#fff';
// GPT blue, softened: shell #5B7FD1, deep #3F5FA8, light #C9D6F2, ice #EEF2FB
const blue = '#5b7fd1', navy = '#3f5fa8', teal = c(0.10, 0.62, 0.60);
const yellow = c(0.98, 0.76, 0.18), pink = c(0.95, 0.40, 0.62), purple = c(0.50, 0.33, 0.85);
const green = c(0.25, 0.68, 0.38), orange = c(0.91, 0.46, 0.22);
const P = (shell, line, screen, eyes, accent, ears, earcaps) => ({ shell, line, screen, eyes, accent, ears, earcaps });
const PAL = (() => {
  const o = orange, deep = c(0.62, 0.25, 0.08), light = c(1, 0.80, 0.64);
  const b = blue, bd = navy, bl = '#c9d6f2', ice = '#eef2fb';
  const g1 = c(0.82, 0.82, 0.84), g2 = c(0.45, 0.45, 0.48), blk = c(0.08, 0.08, 0.09);
  return {
    claude: [
      P(o, ink, cream, ink, blue, o, blue), P(o, blue, cream, navy, blue, o, blue),
      P(white, o, light, deep, o, white, o), P(o, ink, ink, light, o, ink, o),
      P(o, navy, cream, navy, teal, teal, o), P(o, deep, cream, deep, yellow, o, yellow),
      P(light, o, white, deep, purple, o, purple), P(o, ink, cream, ink, green, green, o),
    ],
    gpt: [
      P(b, ink, ice, ink, orange, b, orange), P(b, orange, ice, bd, orange, b, orange),
      P(white, b, bl, bd, b, white, b), P(b, ink, ink, bl, b, ink, b),
      P(b, bd, ice, bd, yellow, yellow, b), P(b, bd, ice, bd, teal, b, teal),
      P(bl, b, white, bd, pink, b, pink), P(b, ink, ice, ink, green, green, b),
    ],
    grok: [
      P(white, blk, g1, blk, blk, white, blk), P(blk, white, g2, white, white, blk, white),
      P(white, blk, blk, white, blk, blk, white), P(g1, blk, white, blk, g2, g1, g2),
      P(blk, g1, white, blk, g1, g2, white), P(white, g2, g1, blk, g2, white, g2),
      P(g2, blk, white, blk, white, g2, white), P(white, blk, white, blk, g2, g1, blk),
    ],
  };
})();
const LAYERS = ['shell', 'ears', 'earcaps', 'accent', 'screen', 'eyes', 'line'];
/* is a colour dark? (rgb(...) or #rrggbb) — face items switch to a light ink on dark screens */
function isDark(col) {
  let r, g, b;
  const m = /rgb\((\d+),(\d+),(\d+)\)/.exec(col);
  if (m) [r, g, b] = m.slice(1).map(Number);
  else { const h = col.replace('#', ''); const x = h.length === 3 ? h.split('').map(v => v + v).join('') : h; [r, g, b] = [0, 2, 4].map(i => parseInt(x.slice(i, i + 2), 16)); }
  return 0.2126 * r + 0.7152 * g + 0.0722 * b < 110;
}

/* ---------- hats: AvatarPainter.head in Avatar.swift, 40-unit space ---------- */
const felt = '#30303d', red = '#db2e45', gold = '#fac438';
function star(x, y, r) {
  let d = '';
  for (let i = 0; i < 10; i++) {
    const a = i * Math.PI / 5 - Math.PI / 2, rr = i % 2 ? r * 0.45 : r;
    d += (i ? 'L' : 'M') + (x + Math.cos(a) * rr).toFixed(2) + ' ' + (y + Math.sin(a) * rr).toFixed(2);
  }
  return `<path d="${d}Z" fill="${gold}"/>`;
}
const HATS = {
  none: '',
  partyHat: `<path d="M12 14.5L20 1.5L28 14.5Z" fill="#fa73b3"/><rect x="17" y="6.5" width="6" height="1.8" fill="${gold}"/><rect x="14.5" y="10.5" width="11" height="1.8" fill="${gold}"/><circle cx="20" cy="1.5" r="2" fill="${gold}"/>`,
  topHat: `<rect x="7.5" y="11" width="25" height="3.2" rx="1.6" fill="${felt}"/><rect x="12" y="0.5" width="16" height="12" rx="1.5" fill="${felt}"/><rect x="12" y="8" width="16" height="2.4" fill="${red}"/>`,
  cap: `<path d="M8 15C8 3 32 3 32 15Z" fill="#1f3361"/><path d="M26 13Q35 11.5 39 15.5L26 15.5Z" fill="#1f3361" opacity=".85"/><ellipse cx="20" cy="6" rx="1.2" ry="1" fill="#fff" opacity=".7"/>`,
  beanie: `<path d="M7.5 14C8 2 32 2 32.5 14Z" fill="#ed5c6b"/><rect x="7" y="11.5" width="26" height="4.5" rx="2" fill="#f08a95"/><circle cx="20" cy="3.5" r="3" fill="#fff"/>`,
  crown: `<path d="M9.5 14.5L9.5 6L14.5 10L20 3L25.5 10L30.5 6L30.5 14.5Z" fill="${gold}"/><circle cx="20" cy="10.9" r="1.4" fill="${red}"/>`,
  wizardHat: `<ellipse cx="20" cy="13.5" rx="14" ry="2.5" fill="#45388c"/><path d="M11 13.5Q17 4 27 0Q25 6 29 13.5Z" fill="#45388c"/>${star(20, 9, 2.2)}`,
  flower: (() => { let s = ''; for (let i = 0; i < 5; i++) { const a = i / 5 * TAU; s += `<circle cx="${(29 + Math.cos(a) * 3).toFixed(2)}" cy="${(12 + Math.sin(a) * 3).toFixed(2)}" r="2.4" fill="#ff8cbf"/>`; } return s + `<circle cx="29" cy="12" r="1.8" fill="${gold}"/>`; })(),
  bow: `<path d="M12 12L6.5 8L6.5 16ZM12 12L17.5 8L17.5 16Z" fill="${red}"/><circle cx="12" cy="12" r="1.7" fill="${red}" opacity=".8"/>`,
  sprout: `<path d="M20 13.5Q21.5 10 20 6" stroke="#4db859" stroke-width="1.4" fill="none"/><path d="M20 7Q15 8.5 13 4Q17 2.5 20 7Z" fill="#4db859"/><path d="M20 6.5Q25 7 26.5 2.5Q22 1.5 20 6.5Z" fill="#4db859"/>`,
};
const HAT_NAMES = { none: 'No hat', topHat: 'Top hat', cap: 'Cap', beanie: 'Beanie', crown: 'Crown', partyHat: 'Party hat', wizardHat: 'Wizard', headphones: 'Headphones', flower: 'Flower', bow: 'Bow', sprout: 'Sprout' };
HATS.headphones = '';   // drawn per robot below: a band over the top, cups on the ears (A) or the sides of the box (B)
const HEADPHONES = {
  // A: raw 40-unit box space; the ears sit at about x 4.7 and 35.1, y 29
  A: `<path d="M4.6 26C3.5 6 36.5 6 35.4 26" fill="none" stroke="${felt}" stroke-width="2.4" stroke-linecap="round"/><rect x="1.4" y="23.2" width="6.4" height="11" rx="2.6" fill="${felt}"/><rect x="32.2" y="23.2" width="6.4" height="11" rx="2.6" fill="${felt}"/>`,
  // B: in its hat space (box sides at x ≈ 2 and 38, middle height y ≈ 25)
  B: `<path d="M2.2 24.5C0.5 2 39.5 2 37.8 24.5" fill="none" stroke="${felt}" stroke-width="2.2" stroke-linecap="round"/><rect x="-1.2" y="19.6" width="5.2" height="11" rx="2.2" fill="${felt}"/><rect x="36" y="19.6" width="5.2" height="11" rx="2.2" fill="${felt}"/>`,
};
/* face items: AvatarPainter.face in Avatar.swift, 40-unit space with the eyes at (15,24) and (25,24) */
const fink = '#21212b';
const FACES = {
  none: '',
  glasses: `<circle cx="14" cy="24" r="5.3" fill="none" stroke="var(--fi, #21212b)" stroke-width="1.5"/><circle cx="26" cy="24" r="5.3" fill="none" stroke="var(--fi, #21212b)" stroke-width="1.5"/><path d="M19.3 24H20.7M8.7 23L5.5 21.5M31.3 23L34.5 21.5" stroke="var(--fi, #21212b)" stroke-width="1.3" stroke-linecap="round"/>`,
  sunglasses: `<rect x="8.4" y="20.5" width="11.4" height="7.4" rx="3" fill="var(--fi, #21212b)"/><rect x="20.2" y="20.5" width="11.4" height="7.4" rx="3" fill="var(--fi, #21212b)"/><rect x="9.9" y="21.6" width="3.6" height="1.6" rx=".8" fill="var(--fg, #fff)" opacity=".5"/><rect x="21.7" y="21.6" width="3.6" height="1.6" rx=".8" fill="var(--fg, #fff)" opacity=".5"/><path d="M19.6 22.4H20.4" stroke="var(--fi, #21212b)" stroke-width="1.6" stroke-linecap="round"/><path d="M8.4 22.4L5.5 21.4M31.6 22.4L34.5 21.4" stroke="var(--fi, #21212b)" stroke-width="1.3" stroke-linecap="round"/>`,
  monocle: `<circle cx="25" cy="24" r="4.4" fill="none" stroke="${gold}" stroke-width="1.5"/><path d="M28.5 27Q32 31 31 36" fill="none" stroke="${gold}" stroke-width=".8" stroke-dasharray="1.2 .8"/>`,
  bowtie: `<path d="M20 36.5L14.5 33.5L14.5 39.5ZM20 36.5L25.5 33.5L25.5 39.5Z" fill="${red}"/><rect x="18.5" y="35" width="3" height="3" rx="1" fill="${red}" opacity=".75"/>`,
};
const FACE_NAMES = { none: 'None', glasses: 'Glasses', sunglasses: 'Sunglasses', monocle: 'Monocle', bowtie: 'Bow tie' };
/* where the 40-unit face sits on each robot (its own art space); glasses and monocle follow the eyes */
const FACE_AT = {
  A: { eyes: 'translate(624.7 813.5) scale(38.9) translate(-20 -24)', bowtie: 'translate(624.7 1268) scale(28) translate(-20 -36.5)' },
  B: { eyes: 'translate(50 63) scale(1.7) translate(-20 -24)', glasses: 'translate(50 63) scale(2.02) translate(-20 -24)', sunglassesAt: 'translate(50 63) scale(2.15) translate(-20 -24)', monocleAt: 'translate(58.5 63) scale(2.1) translate(-25 -24)', bowtie: 'translate(50 87.5) scale(1.45) translate(-20 -36.5)' },
};

/* ---------- which character: A = the app's robot art, B = the new terminal bot ---------- */
let CHAR = 'B';   // Mochi (Classic) = B, the boxy terminal robot (default); Nori (Modern) = A, the round one
try { const v = localStorage.getItem('aw-char'); if (v === 'A' || v === 'B') CHAR = v; } catch (e) { /* private mode */ }
if (/[?&]char=([AB])/.test(location.search)) CHAR = RegExp.$1;
if (/[?&]theme=(light|dark)/.test(location.search)) document.documentElement.dataset.theme = RegExp.$1;
const CLAUDE_B = '#d97757';
const bPal = (prov, p) => prov !== 'claude' ? p : Object.fromEntries(Object.entries(p).map(([k, v]) => [k, v === orange ? CLAUDE_B : v]));

/* ---------- springs ----------
   Semi-implicit Euler: v += (-k(x - target) - c v) dt; x += v dt. c = 2 ζ √k.
   Every channel settles in well under a second; nothing wobbles forever. */
class Spring {
  constructor(x, k, zeta) { this.x = x; this.v = 0; this.t = x; this.k = k; this.c = 2 * zeta * Math.sqrt(k); }
  step(h) { this.v += (-this.k * (this.x - this.t) - this.c * this.v) * h; this.x += this.v * h; }
  snap() { this.x = this.t; this.v = 0; }
}

const G = 9;                // gravity, robot boxes per second²
const HOP_H = 0.22;         // a full hop rises 22 % of the box

/* geometry of the eyes for each character (their own art space) */
const EYES = {
  A: { xs: [430.2, 819.2], y: 813.5, w: 149, h: 212, round: true, look: [46, 34], sw: 46, minH: 34, blush: [[341, 951], [925, 951]], br: 53 },
  B: { xs: [41.5, 58.5], y: 63, w: 7.8, h: 11.6, round: false, rx: 2.4, look: [4.6, 3.4], sw: 2.4, minH: 1.4, blush: [[31.5, 71], [68.5, 71]], br: 3.6 },
};
/* A's antenna, in layer space (1254 units across the layer PNGs): the stalk and ball are cut out so they can swing about the base */
// (the colour layers are the art cropped to its drawing and re-squared, so art pixels map as (x − 74, y − 94) × 1.144)
const antPoly = bottom => [[806, bottom], [806, 258.6], [876.4, 167], [876.4, -16], [1185.4, -16], [1185.4, 292.9], [1019.4, 292.9], [985.1, 287.2], [973.7, 333], [960, bottom]];
const ANT_A = antPoly(366);      // the swinging copy reaches a little lower …
const HOLE_A = antPoly(348);     // … than the hole cut in the body, so a tilt never opens a gap at the base
const pct = ([x, y]) => `${(x / 12.54).toFixed(2)}% ${(y / 12.54).toFixed(2)}%`;
const CLIP_ANT = `polygon(${ANT_A.map(pct).join(',')})`;
// the body copy gets a real hole (an even-odd SVG mask), so no zero-width bridge seams show
const MASK_BODY = `url("data:image/svg+xml,${encodeURIComponent(`<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 1254 1254'><path fill-rule='evenodd' d='M0 0H1254V1254H0Z M${HOLE_A.map(p => p.join(' ')).join(' L')}Z'/></svg>`)}")`;

const SVGNS = 'http://www.w3.org/2000/svg';
let uid = 0;

/* ---------- the robot ---------- */
const bots = new Set();

class Bot {
  constructor(el, opts = {}) {
    this.el = el;
    const [prov, idx] = (opts.pal || el.dataset.pal || 'claude:0').split(':');
    this.prov = prov; this.idx = +idx || 0;
    this.hat = opts.hat || el.dataset.hat || 'none';
    this.face = opts.face || el.dataset.face || 'none';
    this.kind = opts.kind || el.dataset.kind || CHAR;
    this.mini = !!opts.mini || el.hasAttribute('data-mini');
    el.classList.add('bot');
    el.setAttribute('role', 'img');
    el.setAttribute('aria-label', 'Robot agent');
    this.slide = (() => { const s = el.closest('.slide'); return s ? [...s.parentNode.children].indexOf(s) : -1; })();
    this.phase = rand(0, TAU);
    Object.assign(this, {
      t: 0, queue: [], mode: null, modeT: 0,
      y: 0, vy: 0, air: false,
      sq: new Spring(0, 380, 0.42),      // squash (+) / stretch (−), area kept
      rot: new Spring(0, 150, 0.75),     // body tilt and spins, degrees
      sx: new Spring(0, 140, 0.7),       // sideways sway, boxes
      ant: new Spring(0, 200, 0.32),     // antenna lag, degrees (secondary motion)
      hy: new Spring(0, 220, 0.45),      // hat drop
      e: {                                // eye shape springs
        open: new Spring(1, 320, 0.8), happy: new Spring(0, 260, 0.8), wide: new Spring(0, 300, 0.6),
        squint: new Spring(0, 260, 0.8), sleepy: new Spring(0, 160, 0.9), worry: new Spring(0, 240, 0.8),
        lx: new Spring(0, 220, 0.65), ly: new Spring(0, 220, 0.65),
      },
      blinkAt: -9, nextBlink: rand(0.6, 2.5), nextIdle: rand(1.5, 4), glanceUntil: 0,
      prevSqV: 0, prevRotV: 0, prevSxV: 0, floatA: 1,
    });
    this.build();
    this.setMode(opts.mode || el.dataset.mode || 'idle');
    bots.add(this);
  }
  destroy() { bots.delete(this); }

  build() {
    const el = this.el, id = ++uid;
    const shadow = this.mini ? '' : '<div class="bot-shadow"></div>';
    const extras = this.mini ? '' : '<div class="bubble"><i></i><i></i><i></i></div><div class="zz">z</div><div class="badge">!</div>';
    if (this.kind === 'A') {
      const layers = LAYERS.map(l => `<div class="layer l-${l}" style="--m:url(${new URL('assets/bot-' + l + '.png', document.baseURI).href})"></div>`).join('');
      el.innerHTML = `${shadow}<div class="bot-rig"><div class="bot-spin a"><div class="bot-body">` +
        `<div class="lay lay-body">${layers}</div>` +
        `<div class="lay lay-ant"><div class="glow"></div><div class="lay" style="clip-path:${CLIP_ANT}">${layers}</div></div>` +
        `<svg class="eyes-svg" viewBox="0 0 1254 1254" aria-hidden="true"></svg></div>` +
        `<svg class="hat" viewBox="0 0 40 40" aria-hidden="true"><g></g></svg></div>${extras}</div>`;
      this.antEl = el.querySelector('.lay-ant');
      const body = el.querySelector('.lay-body');
      for (const k of ['webkitMask', 'mask']) body.style[k] = `${MASK_BODY} 0 0 / 100% 100% no-repeat`;
      this.glowEl = el.querySelector('.glow');
      this.eyeSvg = el.querySelector('.eyes-svg');
      this.hatG = el.querySelector('.hat g');
      this.layerEls = [...el.querySelectorAll('.layer')];
      el.querySelectorAll('.l-eyes').forEach(n => n.style.display = 'none');   // eyes are drawn live below
    } else {
      el.innerHTML = `${shadow}<div class="bot-rig"><div class="bot-spin b"><svg class="bot-b" viewBox="0 0 100 100" aria-hidden="true">
        <defs><clipPath id="bb${id}"><rect x="13" y="29" width="74" height="59" rx="19"/></clipPath></defs>
        <g class="ant"><circle class="b-glow" cx="66.5" cy="13" r="9"/><path class="b-stalk" d="M61 31C61 24 63 19 65.5 16"/><path class="b-stalk-in" d="M61 31C61 24 63 19 65.5 16"/><circle class="b-ball" cx="66.5" cy="13" r="4.6"/><circle class="b-spark" cx="65" cy="11.5" r="1.3"/></g>
        <rect class="b-foot" x="27.5" y="81" width="17" height="11" rx="5.5"/><rect class="b-foot" x="55.5" y="81" width="17" height="11" rx="5.5"/>
        <rect class="b-body" x="13" y="29" width="74" height="59" rx="19"/>
        <g clip-path="url(#bb${id})"><rect class="b-bar" x="13" y="29" width="74" height="12.5"/><path class="b-barline" d="M13 41.5H87"/></g>
        <circle class="b-dot" cx="23.5" cy="35.3" r="2.1" fill="#ff6a5c"/><circle class="b-dot" cx="30.2" cy="35.3" r="2.1" fill="#ffbe2f"/><circle class="b-dot" cx="36.9" cy="35.3" r="2.1" fill="#2cc84a"/>
        <rect class="b-screen" x="20.5" y="46.5" width="59" height="34" rx="9.5"/>
        <path class="b-shine" d="M25 51.5Q25.5 49.5 28 49.5H39"/>
        <path class="b-prompt" d="M25.6 54.6l2.3 1.8l-2.3 1.8"/>
        <g class="eyes-svg"></g>
        <g class="b-hat" transform="translate(50 30.5) scale(2.05) translate(-20 -14.5)"><g></g></g>
        <rect class="b-outline" x="13" y="29" width="74" height="59" rx="19"/>
      </svg></div></div>${extras}`;
      this.antEl = el.querySelector('.ant');
      this.glowEl = el.querySelector('.b-glow');
      this.eyeSvg = el.querySelector('.eyes-svg');
      this.hatG = el.querySelector('.b-hat g');
      this.bEls = { body: el.querySelectorAll('.b-body'), outline: el.querySelectorAll('.b-outline,.b-stalk,.b-barline'), bar: el.querySelectorAll('.b-bar'), screen: el.querySelectorAll('.b-screen'),
        ball: el.querySelectorAll('.b-ball'), stalkIn: el.querySelectorAll('.b-stalk-in'), feet: el.querySelectorAll('.b-foot'), prompt: el.querySelectorAll('.b-prompt') };
      el.querySelector('.b-outline').setAttribute('fill', 'none');
      // the outline sits under the hat; move the hat above it
      const svg = el.querySelector('.bot-b'); svg.appendChild(el.querySelector('.b-hat'));
    }
    const q = s => el.querySelector(s);
    this.rig = q('.bot-rig'); this.spinEl = q('.bot-spin'); this.shadow = q('.bot-shadow');
    this.badge = q('.badge'); this.bubble = q('.bubble'); this.dots = [...el.querySelectorAll('.bubble i')]; this.zz = q('.zz');
    this.makeEyes();
    this.setPalette(this.prov, this.idx);
    this.setHat(this.hat, false);
    this.setFace(this.face);
    if (this.mode) { const m = this.mode; this.mode = null; this.setMode(m, true); }
  }

  setKind(k) { if (k === this.kind) return; this.kind = k; this.build(); }

  makeEyes() {
    const g = EYES[this.kind], svg = this.eyeSvg;
    const mk = (tag, attrs) => { const n = document.createElementNS(SVGNS, tag); for (const a in attrs) n.setAttribute(a, attrs[a]); svg.appendChild(n); return n; };
    this.coverEls = this.kind === 'A' ? g.xs.map(x => mk('rect', { x: x - 107, y: g.y - 145, width: 214, height: 290, rx: 107 })) : [];
    this.blushEls = g.blush.map(([x, y]) => mk('ellipse', { cx: x, cy: y, rx: g.br * 1.25, ry: g.br * 0.72, fill: '#ff7f98', opacity: 0 }));
    this.eyeEls = g.xs.map(() => ({
      rect: mk('rect', { fill: 'currentColor' }),
      happy: mk('path', { fill: 'none', stroke: 'currentColor', 'stroke-width': g.sw, 'stroke-linecap': 'round' }),
      sleepy: mk('path', { fill: 'none', stroke: 'currentColor', 'stroke-width': g.sw * 0.9, 'stroke-linecap': 'round' }),
      brow: mk('path', { fill: 'none', stroke: 'currentColor', 'stroke-width': g.sw * 0.75, 'stroke-linecap': 'round' }),
    }));
    this.faceMove = mk('g', {}); this.faceStatic = mk('g', {});
  }

  setPalette(prov, idx) {
    this.prov = prov; this.idx = idx;
    if (this.kind === 'A') {
      const p = PAL[prov][idx % 8];
      for (const n of this.layerEls) n.style.setProperty('--c', p[n.className.split('l-')[1]]);
      this.glowEl.style.setProperty('--c', p.accent);
      this.eyeSvg.style.color = p.eyes;
      this.coverEls.forEach(r => r.setAttribute('fill', p.screen));
    } else {
      const p = bPal(prov, PAL[prov][idx % 8]);
      const set = (list, attr, v) => list.forEach(n => n.style[attr] = v);
      set(this.bEls.body, 'fill', p.shell);
      set(this.bEls.outline, 'stroke', p.line);
      set(this.bEls.bar, 'fill', `color-mix(in srgb, ${p.ears} 80%, ${p.line})`);
      set(this.bEls.screen, 'fill', p.screen); set(this.bEls.screen, 'stroke', p.line);
      set(this.bEls.ball, 'fill', p.accent); set(this.bEls.ball, 'stroke', p.line);
      set(this.bEls.stalkIn, 'stroke', p.shell);
      set(this.bEls.feet, 'fill', p.earcaps); set(this.bEls.feet, 'stroke', p.line);
      set(this.bEls.prompt, 'stroke', p.eyes);
      this.glowEl.style.fill = p.accent;
      this.eyeSvg.style.color = p.eyes;
    }
    const p = PAL[prov][idx % 8];
    this.dots.forEach(d => d.style.background = p.accent);
    // glasses and sunglasses: dark ink on light screens, the light eye colour on dark ones
    const dark = isDark(p.screen);
    for (const g of [this.faceMove, this.faceStatic]) {
      g.style.setProperty('--fi', dark ? p.eyes : '#21212b');
      g.style.setProperty('--fg', dark ? p.screen : '#fff');
    }
  }
  setFace(f) {
    this.face = f;
    const at = FACE_AT[this.kind], moves = f === 'glasses' || f === 'sunglasses' || f === 'monocle';
    this.faceMove.innerHTML = moves ? `<g transform="${at[f + 'At'] || (f === 'glasses' && at.glasses) || at.eyes}">${FACES[f]}</g>` : '';
    this.faceStatic.innerHTML = moves || f === 'none' ? '' : `<g transform="${at[f]}">${FACES[f]}</g>`;
  }
  setHat(h, drop = true) {
    this.hat = h;
    if (h === 'headphones') this.hatG.innerHTML = HEADPHONES[this.kind];
    else this.hatG.innerHTML = this.kind === 'A' ? `<g transform="translate(20 15.5) scale(0.95) translate(-20 -13)">${HATS[h] || ''}</g>` : (HATS[h] || '');
    if (drop && h !== 'none' && !RM.matches) { this.hy.x = -0.4; this.hy.v = 0; }
  }
  later(dt, fn) { this.queue.push({ at: this.t + dt, fn }); }

  /* ---- moves: impulses into the springs, physics does the rest ---- */
  hop(power = 1) {
    if (this.mini) power = Math.min(power, 0.5);
    if (RM.matches || this.air) return;
    this.sq.v += 5.5 * power;                                   // crouch
    this.later(0.085, () => {
      if (this.air) return;
      this.air = true; this.vy = -Math.sqrt(2 * G * HOP_H * power);
      this.ant.v += 260 * power;                                // the antenna is left behind on take-off
    });
  }
  spin() { if (RM.matches) return; this.rot.t += 360; this.hop(0.45); }
  squish() { if (RM.matches) return; this.sq.v += 7.5; }
  nod() {
    if (RM.matches) return;
    this.e.ly.t = 0.7; this.sq.v += 3.2;
    this.later(0.28, () => { this.sq.v += 3.2; });
    this.later(0.62, () => { this.e.ly.t = this.baseLy; });
  }
  // the antenna waggles on its own: three quick alternating kicks, the spring does the rest
  antennaWiggle(a = 1) {
    if (RM.matches) return;
    this.ant.v += 520 * a; this.sq.v += 1.2 * a;
    this.later(0.13, () => this.ant.v -= 900 * a);
    this.later(0.27, () => this.ant.v += 700 * a);
  }
  wiggle(a = 1) {
    if (RM.matches) return;
    this.rot.v += 230 * a; this.later(0.12, () => this.rot.v -= 400 * a); this.later(0.26, () => this.rot.v += 230 * a);
  }
  glance(x, y, hold = 0.9) {
    this.e.lx.t = x; this.e.ly.t = y; this.glanceUntil = this.t + hold;
  }

  /* modes: idle, thinking, working, needs, done, sleep, worried */
  setMode(m, quiet = false) {
    if (this.mode === m) return;
    const was = this.mode;
    this.mode = m; this.modeT = this.t;
    const e = this.e;
    e.happy.t = m === 'done' ? 1 : 0;
    e.wide.t = m === 'needs' ? 1 : 0;
    e.squint.t = m === 'working' ? 0.55 : 0;
    e.sleepy.t = m === 'sleep' ? 1 : 0;
    e.worry.t = m === 'worried' ? 1 : 0;
    this.baseLx = 0;
    this.baseLy = m === 'working' ? 0.45 : m === 'thinking' ? -0.55 : m === 'worried' ? 0.25 : 0;
    e.lx.t = this.baseLx; e.ly.t = this.baseLy;
    if (this.badge) {
      this.badge.style.opacity = m === 'needs' ? 1 : 0;
      this.badge.style.transform = m === 'needs' ? 'scale(1)' : 'scale(.4)';
      this.badge.style.transition = 'opacity .3s, transform .45s cubic-bezier(.34,1.56,.64,1)';
      this.bubble.style.opacity = 0; this.zz.style.opacity = 0;
    }
    if (quiet || !was) return;
    if (m === 'done') this.hop(1);
    if (m === 'needs') { this.hop(0.4); this.later(0.5, () => this.wiggle()); }
    if (m === 'working') this.hop(0.45);
    if (m === 'worried') this.wiggle(0.45);
    if (m === 'thinking') this.glance(0.6, -0.7, 0.5);
  }

  step(h) {
    // where it hovers: a slow float, lower and faster while working, on the floor asleep
    const m = this.mode, t = this.t;
    const floatTarget = m === 'sleep' ? 0 : 1;
    this.floatA += (floatTarget - this.floatA) * Math.min(1, h * 3);
    const per = m === 'working' ? 1.3 : 2.6;
    const rest = this.mini ? 0 : -this.floatA * (m === 'working' ? 0.012 : 0.02) * (0.5 + 0.5 * Math.sin(TAU * t / per + this.phase));
    if (this.air) {
      this.vy += G * h; this.y += this.vy * h;
      this.sq.t = -clamp(Math.abs(this.vy) * 0.035, 0, 0.09);          // stretch with speed
      if (this.y >= rest && this.vy > 0) {                              // touch down: speed becomes squash
        const impact = this.vy;
        this.air = false; this.y = rest; this.vy = 0; this.sq.t = 0;
        this.sq.v += impact * 3.6; this.ant.v -= impact * 120;
        if (this.onLand) this.onLand(impact);
      }
    } else {
      this.vy += (-260 * (this.y - rest) - 30 * this.vy) * h; this.y += this.vy * h;
    }
    this.sq.step(h); this.rot.step(h); this.sx.step(h); this.hy.step(h);
    // antenna: driven by how fast the body squashes, turns and sways (secondary motion)
    this.ant.v -= (this.sq.v - this.prevSqV) * 22 + (this.rot.v - this.prevRotV) * 0.35 + (this.sx.v - this.prevSxV) * 260;
    this.prevSqV = this.sq.v; this.prevRotV = this.rot.v; this.prevSxV = this.sx.v;
    this.ant.step(h);
    for (const k in this.e) this.e[k].step(h);
    // a finished spin folds back to 0° once settled
    if (Math.abs(this.rot.t) >= 360 && Math.abs(this.rot.x - this.rot.t) < 0.4 && Math.abs(this.rot.v) < 2) { const r = Math.round(this.rot.t / 360) * 360; this.rot.t -= r; this.rot.x -= r; }
  }

  update(dt) {
    this.t += dt;
    const t = this.t, m = this.mode, mt = t - this.modeT, e = this.e;
    for (let i = this.queue.length - 1; i >= 0; i--) if (this.queue[i].at <= t) { const f = this.queue[i].fn; this.queue.splice(i, 1); f(); }

    // behaviour per mode
    let glowB = 0.2, glowA = 0.35, glowF = 0.6, cursor = 1;
    if (this.glanceUntil && t > this.glanceUntil) { this.glanceUntil = 0; e.lx.t = this.baseLx; e.ly.t = this.baseLy; }
    if (m === 'idle' && !this.glanceUntil && t > this.nextIdle) {   // looks around now and then
      if (Math.random() < 0.3) this.antennaWiggle(0.8); else this.glance(rand(-1, 1), rand(-0.6, 0.4), rand(0.7, 1.3));
      this.nextIdle = t + rand(2.5, 5);
    } else if (m === 'thinking') {
      if (!this.glanceUntil) e.lx.t = Math.sin(mt * 2.2) > 0 ? 0.7 : -0.7;
      glowB = 0.3; glowF = 1.2;
      if (this.kind === 'B') cursor = 0.35 + 0.65 * (0.5 + 0.5 * Math.tanh(6 * Math.sin(TAU * mt * 1.1)));   // eyes blink like a cursor
      if (this.bubble) { this.bubble.style.opacity = 1; this.dots.forEach((d, i) => d.style.opacity = 0.25 + 0.75 * Math.max(0, Math.sin(mt * 6 - i * 0.9))); }
    } else if (m === 'working') {
      glowB = 0.35; glowA = 0.55; glowF = 2;
      if (!this.glanceUntil && t > this.nextIdle) { this.glance(rand(-0.5, 0.5), 0.45, 0.5); this.nextIdle = t + rand(1.2, 2.4); }
    } else if (m === 'needs') {
      glowF = 1.6; glowA = 0.5;
      if (mt > 1.2 && (mt % 2.2) < (mt - dt) % 2.2) this.wiggle(0.8);
    } else if (m === 'done') {
      glowB = 0.4; glowA = 0.15;
    } else if (m === 'sleep') {
      glowB = 0.03; glowA = 0.05; glowF = 0.25;
      if (this.zz) { const zp = (mt % 2.4) / 2.4; this.zz.style.opacity = Math.sin(zp * Math.PI); this.zz.style.transform = `translate(${zp * 30}%, ${-zp * 120}%) scale(${0.7 + zp * 0.6})`; }
    }

    // blink every 2 to 4 s (sometimes twice), never while asleep or smiling
    if (m !== 'sleep' && t > this.nextBlink) { this.blinkAt = t; this.nextBlink = t + rand(2, 4); if (Math.random() < 0.15) this.nextBlink = t + 0.28; }
    const bd = (t - this.blinkAt) / 0.16;
    const blink = bd >= 0 && bd < 1 ? Math.sin(bd * Math.PI) : 0;

    if (RM.matches) {
      this.y = 0; this.vy = 0; this.air = false; this.queue = [];
      [this.sq, this.rot, this.sx, this.ant, this.hy, ...Object.values(e)].forEach(s => s.snap());
    } else {
      const n = Math.ceil(dt / (1 / 240)), h = dt / n;
      for (let i = 0; i < n; i++) this.step(h);
    }

    // body
    const breathe = m === 'sleep' && !RM.matches ? 0.022 * Math.sin(TAU * t / 3.2) : 0;
    const sy = clamp(1 - this.sq.x + breathe, 0.6, 1.4), sx = clamp(1 / (1 - this.sq.x) + breathe * 0.5, 0.6, 1.5);
    this.rig.style.transform = `translate3d(${(this.sx.x * 100).toFixed(2)}%,${(this.y * 100).toFixed(2)}%,0) scale(${sx.toFixed(4)},${sy.toFixed(4)})`;
    this.spinEl.style.transform = `rotate(${this.rot.x.toFixed(2)}deg)`;
    if (this.shadow) {
      const air = clamp(-this.y / 0.25, 0, 1);
      this.shadow.style.transform = `translateX(${(this.sx.x * 100).toFixed(2)}%) scale(${((1 - air * 0.5) * sx).toFixed(4)},1)`;
      this.shadow.style.opacity = (1 - air * 0.55).toFixed(3);
    }
    // antenna and its light
    const g = 0.5 + 0.5 * Math.sin(t * TAU * glowF);
    const glow = RM.matches ? glowB + glowA / 2 : glowB + glowA * g;
    if (this.kind === 'A') {
      this.antEl.style.transform = `rotate(${(this.ant.x * 0.7).toFixed(2)}deg)`;
      this.glowEl.style.opacity = glow.toFixed(3);
      this.glowEl.style.transform = `scale(${(0.85 + 0.3 * g).toFixed(3)})`;
    } else {
      this.antEl.style.transform = `rotate(${this.ant.x.toFixed(2)}deg)`;
      this.glowEl.style.opacity = (glow * 0.9).toFixed(3);
    }
    this.hatG.parentNode.style.transform = this.kind === 'A' ? `translateY(${(this.hy.x * 40).toFixed(2)}px)` : '';
    if (this.kind === 'B') this.hatG.setAttribute('transform', `translate(0 ${(this.hy.x * 12).toFixed(2)})`);
    this.drawEyes(blink, cursor);
  }

  drawEyes(blink, cursor) {
    const G_ = EYES[this.kind], e = this.e;
    const happy = clamp(e.happy.x, 0, 1), sleepy = clamp(e.sleepy.x, 0, 1), worry = clamp(e.worry.x, 0, 1);
    const wide = e.wide.x, squint = clamp(e.squint.x, 0, 1);
    const open = clamp(e.open.x, 0, 1.2) * (1 - blink);
    const lx = e.lx.x * G_.look[0], ly = e.ly.x * G_.look[1];
    const w = G_.w * (1 + 0.22 * wide - 0.05 * squint), h = G_.h * (1 + 0.16 * wide) * (1 - 0.6 * squint) * (1 - 0.3 * worry);
    const shapeOff = Math.max(happy, sleepy);
    this.eyeEls.forEach((el, i) => {
      const cx = G_.xs[i] + lx, cy = G_.y + ly;
      const hh = Math.max(G_.minH, h * open);
      el.rect.setAttribute('x', (cx - w / 2).toFixed(2)); el.rect.setAttribute('y', (cy - hh / 2).toFixed(2));
      el.rect.setAttribute('width', w.toFixed(2)); el.rect.setAttribute('height', hh.toFixed(2));
      el.rect.setAttribute('rx', (G_.round ? Math.min(w, hh) / 2 : Math.min(G_.rx, hh / 2)).toFixed(2));
      el.rect.setAttribute('opacity', ((1 - shapeOff) * cursor).toFixed(3));
      el.happy.setAttribute('d', `M${(cx - w * 0.55).toFixed(1)} ${(cy + h * 0.12).toFixed(1)}Q${cx.toFixed(1)} ${(cy - h * 0.5).toFixed(1)} ${(cx + w * 0.55).toFixed(1)} ${(cy + h * 0.12).toFixed(1)}`);
      el.happy.setAttribute('opacity', (happy * (1 - sleepy)).toFixed(3));
      el.sleepy.setAttribute('d', `M${(cx - w * 0.55).toFixed(1)} ${cy.toFixed(1)}Q${cx.toFixed(1)} ${(cy + h * 0.3).toFixed(1)} ${(cx + w * 0.55).toFixed(1)} ${cy.toFixed(1)}`);
      el.sleepy.setAttribute('opacity', sleepy.toFixed(3));
      const s = i ? -1 : 1;   // inner ends of the brows go up when worried
      el.brow.setAttribute('d', `M${(cx - s * w * 0.62).toFixed(1)} ${(cy - h * 0.62).toFixed(1)}L${(cx + s * w * 0.48).toFixed(1)} ${(cy - h * 0.86).toFixed(1)}`);
      el.brow.setAttribute('opacity', worry.toFixed(3));
    });
    this.blushEls.forEach(b => b.setAttribute('opacity', (happy * 0.55).toFixed(3)));
    this.faceMove.setAttribute('transform', `translate(${(lx * 0.7).toFixed(2)} ${(ly * 0.7).toFixed(2)})`);
  }
}

/* ---------- carousel ---------- */
const track = document.getElementById('track');
const slides = [...track.children];
const dotsEl = document.getElementById('dots');
const prev = document.getElementById('prev'), next = document.getElementById('next');
const slideName = document.getElementById('slideName');
const NAMES = ['01 / Meet', '02 / Outfits', '03 / Reactions', '04 / On your Mac', '05 / Details', '06 / Pick your robot', '07 / Install'];
let cur = 0, dragX = null, dragDX = 0;
slides.forEach((s, i) => {
  const b = document.createElement('button');
  b.className = 'dot'; b.type = 'button'; b.setAttribute('aria-label', NAMES[i]);
  b.addEventListener('click', () => go(i));
  dotsEl.appendChild(b);
});
const hooks = {};
function place(animate) {
  track.style.transition = animate && !RM.matches ? 'transform .62s cubic-bezier(.22,1,.36,1)' : 'none';
  track.style.transform = `translate3d(calc(${-cur * 100}% + ${dragDX}px),0,0)`;
}
function go(i, push = true) {
  i = clamp(i, 0, slides.length - 1);
  const changed = i !== cur;
  cur = i; dragDX = 0; place(push);
  [...dotsEl.children].forEach((d, k) => d.setAttribute('aria-current', k === i ? 'true' : 'false'));
  slides.forEach((s, k) => { s.setAttribute('aria-hidden', k === i ? 'false' : 'true'); s.inert = k !== i; });
  prev.disabled = i === 0; next.disabled = i === slides.length - 1;
  slideName.textContent = NAMES[i];
  if (push) history.replaceState(null, '', '#' + (i + 1));
  if (changed || !push) hooks[i] && hooks[i]();
}
prev.addEventListener('click', () => go(cur - 1));
next.addEventListener('click', () => go(cur + 1));
document.querySelectorAll('[data-go]').forEach(a => a.addEventListener('click', e => { e.preventDefault(); go(+a.dataset.go); }));
addEventListener('keydown', e => {
  if (e.target.closest && e.target.closest('input,textarea')) return;
  if (e.key === 'ArrowRight' || e.key === 'PageDown') go(cur + 1);
  if (e.key === 'ArrowLeft' || e.key === 'PageUp') go(cur - 1);
  if (e.key === 'Home') go(0);
  if (e.key === 'End') go(slides.length - 1);
});
const deck = document.querySelector('.deck');
deck.addEventListener('pointerdown', e => {
  if (e.pointerType === 'mouse' || e.target.closest('button,a,.code')) return;
  dragX = e.clientX; dragDX = 0;
});
addEventListener('pointermove', e => { if (dragX === null) return; dragDX = e.clientX - dragX; place(false); });
const endDrag = () => {
  if (dragX === null) return;
  const d = dragDX; dragX = null;
  if (Math.abs(d) > 60) go(cur + (d < 0 ? 1 : -1)); else { dragDX = 0; place(true); }
};
addEventListener('pointerup', endDrag); addEventListener('pointercancel', endDrag);
addEventListener('hashchange', () => { const n = parseInt(location.hash.slice(1), 10); if (Number.isFinite(n) && n - 1 !== cur) go(n - 1, false); });

/* ---------- build robots ---------- */
document.querySelectorAll('[data-bot]').forEach(el => { el._bot = new Bot(el); });
const B = id => document.getElementById(id)._bot;
const onSlide = i => cur === i;

/* ---------- robot A or B, everywhere ---------- */
function setChar(k) {
  CHAR = k;
  try { localStorage.setItem('aw-char', k); } catch (e) { /* fine */ }
  for (const b of bots) if (!b.el.dataset.kind) b.setKind(k);
  if (window.__redrawPals) window.__redrawPals();
  if (window.__menuSync) window.__menuSync(k);
  document.querySelectorAll('[data-char]').forEach(n => {
    const on = n.dataset.char === k;
    if (n.classList.contains('card')) n.classList.toggle('on', on);
    n.setAttribute('aria-pressed', on ? 'true' : 'false');
  });
}
document.querySelectorAll('[data-char]').forEach(n => n.addEventListener('click', () => {
  setChar(n.dataset.char);
  const hero = B(n.dataset.char === 'A' ? 'heroA' : 'heroB');
  hero.hop(1); hero.setMode('done'); hero.later(1.6, () => hero.setMode('idle'));
}));

/* 01: both robots idle side by side, now and then one does something */
{
  const a = B('heroA'), b = B('heroB');
  const acts = [x => x.hop(1), x => x.antennaWiggle(1), x => x.spin(), x => x.squish(), x => x.nod(), x => x.glance(-1, -0.4, 1.1), x => x.wiggle(0.6)];
  let at = 1.4, k = 0;
  a.tick = t => {
    if (t < at) return;
    const who = k % 2 ? b : a;
    acts[(k >> 1) % acts.length](who); k++; at = t + 1.9;
  };
  hooks[0] = () => { at = a.t + 0.8; };
}

/* 02: outfits */
{
  const bot = B('outfitBot');
  const hatChips = document.getElementById('hatChips'), faceChips = document.getElementById('faceChips'), provChips = document.getElementById('provChips'), palChips = document.getElementById('palChips');
  const note = document.getElementById('outfitNote');
  let auto = true, at = 1, hk = 0;
  const hats = Object.keys(HAT_NAMES), faces = Object.keys(FACE_NAMES);
  const mark = (box, sel) => [...box.children].forEach(c => c.setAttribute('aria-pressed', c.dataset.v === sel ? 'true' : 'false'));
  const label = () => { note.textContent = `${{ claude: 'Claude', gpt: 'GPT', grok: 'Grok' }[bot.prov]} · set ${bot.idx + 1} of 8 · ${HAT_NAMES[bot.hat]} · ${FACE_NAMES[bot.face]}`; };
  const setHat = h => { bot.setHat(h); bot.later(0.36, () => bot.squish()); mark(hatChips, h); label(); };
  const setFace = f => { bot.setFace(f); bot.nod(); mark(faceChips, f); label(); };
  const drawPals = () => {
    palChips.innerHTML = '';
    PAL[bot.prov].forEach((p0, i) => {
      const p = CHAR === 'B' ? bPal(bot.prov, p0) : p0;
      const s = document.createElement('button');
      s.type = 'button'; s.className = 'swatch'; s.dataset.v = String(i);
      s.setAttribute('aria-label', `Colour set ${i + 1}`);
      s.style.background = `linear-gradient(135deg, ${p.shell} 0 58%, ${p.accent} 58% 78%, ${p.screen} 78%)`;
      s.addEventListener('click', () => { auto = false; bot.setPalette(bot.prov, i); bot.hop(0.6); mark(palChips, String(i)); label(); });
      palChips.appendChild(s);
    });
    mark(palChips, String(bot.idx));
  };
  hats.forEach(h => {
    const b = document.createElement('button');
    b.type = 'button'; b.className = 'chip'; b.dataset.v = h; b.textContent = HAT_NAMES[h];
    b.addEventListener('click', () => { auto = false; setHat(h); });
    hatChips.appendChild(b);
  });
  faces.forEach(f => {
    const b = document.createElement('button');
    b.type = 'button'; b.className = 'chip'; b.dataset.v = f; b.textContent = FACE_NAMES[f];
    b.addEventListener('click', () => { auto = false; setFace(f); });
    faceChips.appendChild(b);
  });
  [['claude', 'Claude'], ['gpt', 'GPT'], ['grok', 'Grok']].forEach(([v, n]) => {
    const b = document.createElement('button');
    b.type = 'button'; b.className = 'chip'; b.dataset.v = v; b.textContent = n;
    b.addEventListener('click', () => { auto = false; bot.setPalette(v, 0); bot.hop(0.8); mark(provChips, v); drawPals(); label(); });
    provChips.appendChild(b);
  });
  mark(hatChips, 'none'); mark(faceChips, 'none'); mark(provChips, 'claude'); drawPals(); label();
  bot.tick = t => {
    if (!auto || t < at) return;
    hk++; at = t + 1.9;
    setHat(hats[hk % hats.length]);
    if (hk % 2 === 0) bot.later(0.6, () => setFace(faces[(hk / 2) % faces.length]));
    if (hk % hats.length === 0) {
      const provs = ['claude', 'gpt', 'grok'], p = provs[(provs.indexOf(bot.prov) + 1) % 3];
      bot.setPalette(p, (hk / hats.length) % 8 | 0); mark(provChips, p); drawPals(); label();
    }
  };
  hooks[1] = () => { at = bot.t + 0.5; drawPals(); };
  window.__redrawPals = drawPals;
}

/* 03: it reacts to what Claude does */
{
  const R = [
    { ev: '> add a dark mode toggle', name: 'Gets a new prompt', does: 'Perks up, antenna wiggles',
      run: b => { b.setMode('idle'); b.antennaWiggle(1); b.glance(0, -0.5, 0.8); }, again: 2.2 },
    { ev: 'Read src/forecast.ts', name: 'Reads a file', does: 'Glances over at it',
      run: b => { b.setMode('idle'); b.glance(-0.9, 0.5, 1.2); }, again: 2.6 },
    { ev: 'Thinking…', name: 'Thinks it over', does: 'Looks up, dots in a bubble', run: b => b.setMode('thinking') },
    { ev: 'Bash  npm test', name: 'Runs the tests', does: 'Squints and gets to work', run: b => b.setMode('working') },
    { ev: 'AskUserQuestion', name: 'Asks you something', does: 'Wide eyes and a !', run: b => b.setMode('needs') },
    { ev: '✗ 2 tests failed', name: 'A test fails', does: 'Worried brows, a little shake', run: b => b.setMode('worried'), again: 3 },
    { ev: '✓ Done in 3m 12s', name: 'Finishes', does: 'Happy eyes and a hop', run: b => { b.setMode('done'); b.hop(1); }, again: 2.4, reset: b => b.setMode('idle') },
    { ev: 'No activity · 10 min', name: 'Nothing for a while', does: 'Dozes off', run: b => b.setMode('sleep') },
  ];
  const list = document.getElementById('reactList'), cap = document.getElementById('reactCap'), note = document.getElementById('reactNote');
  const big = B('reactBot');
  const rows = R.map((r, i) => {
    const row = document.createElement('button');
    row.type = 'button'; row.className = 'card react-row';
    row.innerHTML = `<div class="bot" data-mode="idle"></div><div><b></b><code></code></div><em></em>`;
    row.querySelector('b').textContent = r.name;
    row.querySelector('code').textContent = r.ev;
    row.querySelector('em').textContent = r.does;
    list.appendChild(row);
    const bot = new Bot(row.firstElementChild, { pal: `claude:${[0, 4, 1, 5, 7, 6, 0][i]}` });
    bot.slide = 2; bot.nextAgain = 0.4 + i * 0.2;
    bot.tick = t => {   // each little robot keeps doing its reaction
      if (t < bot.nextAgain) return;
      if (r.again) { if (r.reset) r.reset(bot); bot.later(0.15, () => r.run(bot)); bot.nextAgain = t + r.again; }
      else { r.run(bot); bot.nextAgain = Infinity; }
    };
    row.addEventListener('click', () => { pick(i); hold = big.t + 9; note.textContent = 'Picked'; });
    return { row, bot };
  });
  let k = 0, at = 0, hold = 0;
  const pick = i => {
    k = i; at = big.t + 3.2;
    rows.forEach((r, j) => r.row.classList.toggle('on', j === i));
    big.setMode('idle', true);
    big.later(0.05, () => R[i].run(big));
    cap.innerHTML = '<b></b><span></span>';
    cap.firstChild.textContent = R[i].name; cap.lastChild.textContent = R[i].does;
  };
  pick(0);
  big.tick = t => { if (t > at && t > hold) { note.textContent = 'Auto'; pick((k + 1) % R.length); } };
  hooks[2] = () => { pick(0); rows.forEach((r, i) => { r.bot.nextAgain = r.bot.t + 0.3 + i * 0.15; r.bot.setMode('idle', true); }); };
}

/* 04: the panel, scripted like a real session */
{
  const $ = id => document.getElementById(id);
  const rowsDone = $('rowsDone'), rowsRun = $('rowsRun');
  const secDone = $('secDone'), secRun = $('secRun'), empty = $('pEmpty'), summary = $('pSummary'), crowd = $('crowd');
  const color = { claude: 'var(--claude)', gpt: 'var(--gpt)', grok: 'var(--grok)' };
  const AG = [
    { id: 'a', prov: 'claude', pal: 0, hat: 'wizardHat', face: 'glasses', model: 'Opus 5.5', proj: 'weather-app', from: 0.8, end: 13,
      ph: [[0.8, 'thinking', 'Thinking'], [2.4, 'running', 'Reading src/forecast.ts'], [5.5, 'running', 'Editing src/forecast.ts'], [9, 'running', 'Running the tests'], [13, 'done', 'Done, waiting for you']], p0: 2.4 },
    { id: 'a1', parent: 'a', prov: 'claude', pal: 4, hat: 'beanie', face: 'none', model: 'Haiku 5.5', proj: 'Check the icons', from: 5, end: 10.5, gone: 11.8,
      ph: [[5, 'thinking', 'Thinking'], [6.2, 'running', 'Read assets/icons.svg'], [10.5, 'done', 'Done']], p0: 6.2 },
    { id: 'b', prov: 'gpt', pal: 1, hat: 'topHat', face: 'sunglasses', model: 'GPT-5.1 Codex', proj: 'landing-page', from: 3.2, end: 19,
      ph: [[3.2, 'thinking', 'Thinking'], [4.2, 'running', 'Drawing the hero section'], [11, 'running', 'Fixing the mobile layout'], [19, 'done', 'Done, waiting for you']], p0: 4.2 },
    { id: 'c', prov: 'grok', pal: 0, hat: 'crown', face: 'monocle', model: 'Grok 4', proj: 'data-pipeline', from: 7.4, end: 21.5,
      ph: [[7.4, 'thinking', 'Thinking'], [8.4, 'running', 'Reading schema.sql'], [9.8, 'needs', 'Waiting for your answer'], [15.5, 'running', 'Writing the migration'], [21.5, 'done', 'Done, waiting for you']], p0: 15.5 },
  ];
  const LOOP = 26;
  let t0 = null, live = {}, crowdBots = {};

  function reset() {
    Object.values(live).forEach(r => { r.bot.destroy(); r.el.remove(); });
    Object.values(crowdBots).forEach(b => { b.destroy(); b.el.remove(); });
    live = {}; crowdBots = {};
  }
  function makeRow(a) {
    const el = document.createElement('div');
    el.className = 'row enter' + (a.parent ? ' sub' : '');
    el.style.setProperty('--k', color[a.prov]);
    el.innerHTML = `<div></div><div class="r-main"><div class="r-top"><span class="r-model"></span><span class="r-proj"></span><span class="r-stat"></span></div><div class="r-doing"></div><div class="r-bar"><i></i></div></div>`;
    el.querySelector('.r-model').textContent = (a.parent ? '↳ ' : '') + a.model;
    el.querySelector('.r-proj').textContent = a.proj;
    const bot = new Bot(el.firstElementChild, { pal: `${a.prov}:${a.pal}`, hat: a.hat, face: a.face, mode: 'thinking' });
    bot.slide = 3;
    requestAnimationFrame(() => requestAnimationFrame(() => el.classList.remove('enter')));
    return { el, bot, stat: el.querySelector('.r-stat'), doing: el.querySelector('.r-doing'), bar: el.querySelector('.r-bar i'), state: null };
  }
  function badge(r, text, k, bg) { r.stat.textContent = text; r.stat.style.setProperty('--sk', k); r.stat.style.setProperty('--sb', bg); }

  function frame(t) {
    let running = 0, done = 0;
    for (const a of AG) {
      if (t < a.from) continue;
      if (a.gone && t >= a.gone) {
        const r = live[a.id];
        if (r && !r.leaving) { r.leaving = true; r.el.classList.add('enter'); setTimeout(() => { r.bot.destroy(); r.el.remove(); }, 450); }
        continue;
      }
      let r = live[a.id];
      if (!r) {
        r = live[a.id] = makeRow(a);
        if (a.parent && live[a.parent]) live[a.parent].el.after(r.el); else rowsRun.appendChild(r.el);
        if (!a.parent) {
          const cb = document.createElement('div');
          crowd.appendChild(cb);
          crowdBots[a.id] = new Bot(cb, { pal: `${a.prov}:${a.pal}`, hat: a.hat, face: a.face, mode: 'idle' });
          crowdBots[a.id].slide = 3; crowdBots[a.id].hop(0.8);
        }
      }
      const ph = a.ph.filter(p => p[0] <= t).pop();
      const [, st, doing] = ph;
      if (r.state !== st) {
        r.state = st;
        r.bot.setMode({ thinking: 'thinking', running: 'working', needs: 'needs', done: 'done' }[st]);
        if (st === 'done' && !a.parent) { rowsDone.prepend(r.el); r.el.classList.add('enter'); requestAnimationFrame(() => requestAnimationFrame(() => r.el.classList.remove('enter'))); }
        if (crowdBots[a.id]) crowdBots[a.id].setMode(st === 'done' ? 'done' : 'idle');
      }
      r.doing.textContent = doing;
      const pct = st === 'done' ? 1 : t < a.p0 ? 0 : Math.floor(clamp((t - a.p0) / (a.end - a.p0), 0, 0.999) * 5) / 5;
      r.bar.style.transform = `scaleX(${st === 'thinking' ? 0.04 : Math.max(pct, 0.04)})`;
      if (st === 'done') { badge(r, 'Done', 'var(--ok)', 'var(--ok-soft)'); if (!a.parent) done++; }
      else if (st === 'needs') { badge(r, 'Needs you', 'var(--warn)', 'var(--warn-soft)'); running++; }
      else if (st === 'thinking') { badge(r, 'Thinking', color[a.prov], `var(--${a.prov}-soft)`); running++; }
      else { badge(r, pct > 0 ? `${Math.round(pct * 100)}%` : 'Running', color[a.prov], `var(--${a.prov}-soft)`); running++; }
    }
    const any = Object.keys(live).length;
    empty.hidden = any > 0;
    secDone.hidden = !rowsDone.children.length; secRun.hidden = !rowsRun.children.length;
    secDone.firstElementChild.textContent = `Completed ${rowsDone.children.length}`;
    secRun.firstElementChild.textContent = `Running ${rowsRun.querySelectorAll('.row:not(.sub)').length}`;
    const parts = [];
    if (running) parts.push(`${running} running`);
    if (done) parts.push(`${done} done`);
    summary.textContent = parts.length ? parts.join(', ') : 'Nothing running';
    mbCount.textContent = running ? String(running) : '';
    mbRun = running;
  }

  // menu bar: the orange Claude robot (palette 0), awake and bobbing while agents run
  const mbIcon = $('mbIcon');
  mbIcon.innerHTML = '<span></span><span id="mbCount"></span>';
  mbIcon.setAttribute('aria-label', 'Agent Widget menu bar icon');
  const mbBot = new Bot(mbIcon.firstElementChild, { pal: 'claude:0', mini: true });
  mbBot.slide = 3;
  const mbCount = $('mbCount');
  let mbRun = 0;
  const clock = $('mbClock');
  const tickClock = () => { const d = new Date(); clock.textContent = d.toLocaleTimeString([], { hour: 'numeric', minute: '2-digit' }); };
  tickClock(); setInterval(tickClock, 15000);

  hooks[3] = () => { reset(); t0 = null; };
  panelTick = (now) => {
    if (!onSlide(3)) return;
    if (t0 === null) t0 = now;
    let t = now - t0;
    if (t > LOOP) { reset(); t0 = now; t = 0; }
    frame(t);
    const panel = $('panel');
    panel.style.opacity = t > LOOP - 0.8 ? String(clamp((LOOP - t) / 0.8, 0, 1)) : '1';
    mbBot.setMode(mbRun ? 'working' : 'idle', true);
  };
}
var panelTick;

/* 05: click a row for the details (the app's expanded row, live) */
{
  const $ = id => document.getElementById(id);
  const wrap = $('drowWrap'), row = $('drow'), nowT = $('nowT'), stepT = $('stepT'), callouts = $('callouts');
  let open = false, openAt = Infinity, start = 0, touched = false;
  const set = v => { open = v; wrap.classList.toggle('open', v); row.setAttribute('aria-expanded', String(v)); };
  row.addEventListener('click', () => { touched = true; set(!open); B('detBot').hop(0.5); });
  // callouts light up their part of the row
  const parts = [...wrap.querySelectorAll('.dpart')];
  callouts.querySelectorAll('li').forEach(li => {
    const on = v => { parts.forEach(p => p.classList.toggle('hl', v && p.dataset.part === li.dataset.part)); li.classList.toggle('hl', v); if (v && !open) set(true); };
    li.addEventListener('mouseenter', () => on(true)); li.addEventListener('mouseleave', () => on(false));
    li.tabIndex = 0; li.addEventListener('focus', () => on(true)); li.addEventListener('blur', () => on(false));
  });
  const secs = s => s < 60 ? `${Math.floor(s)}s` : `${Math.floor(s / 60)}m ${Math.floor(s % 60)}s`;
  hooks[4] = () => { touched = false; set(false); start = clockS; openAt = clockS + 1.1; };
  detailTick = now => {
    if (!onSlide(4)) return;
    if (!touched && !open && now > openAt) { set(true); openAt = Infinity; }
    const t = 23 + (now - start);
    nowT.textContent = secs(t); stepT.textContent = secs(t);
  };
}
var detailTick;

/* 06: pick your robot from the menu bar (a pointer shows the way, then you can click) */
{
  const $ = id => document.getElementById(id);
  const scr = $('mScreen'), menu = $('mMenu'), chars = $('miChars'), sub = $('mSub'), ptr = $('mPtr'), icon = $('mIcon');
  const picks = [...sub.querySelectorAll('[data-pick]')];
  const local = () => [...scr.querySelectorAll('[data-bot]')].map(el => el._bot);
  let kind = 'B', hold = 0, step = 0, at = 0;
  const choose = (k, fromUser) => {
    kind = k;
    picks.forEach(p => { const on = p.dataset.pick === k; p.classList.toggle('on', on); p.setAttribute('aria-checked', String(on)); });
    local().forEach((b, i) => { b.setKind(k); b.later(0.05 + i * 0.12, () => b.hop(0.7)); });
    if (fromUser) setChar(k);
  };
  const openMenu = v => { menu.classList.toggle('show', v); icon.classList.toggle('pressed', v); if (!v) { chars.classList.remove('hot'); sub.classList.remove('show'); picks.forEach(p => p.classList.remove('hot')); } };
  const openSub = v => { chars.classList.toggle('hot', v); sub.classList.toggle('show', v); };
  // pointer: moves to the middle-left of an element, in screen coordinates
  const pointAt = (el, fx = 0.5, fy = 0.6) => {
    const a = scr.getBoundingClientRect(), r = el.getBoundingClientRect();
    ptr.style.transform = `translate(${(r.left - a.left + r.width * fx).toFixed(1)}px, ${(r.top - a.top + r.height * fy).toFixed(1)}px)`;
  };
  const park = () => { const a = scr.getBoundingClientRect(); ptr.style.transform = `translate(${(a.width * 0.62).toFixed(1)}px, ${(a.height * 0.86).toFixed(1)}px)`; };
  const press = () => { ptr.classList.add('click'); setTimeout(() => ptr.classList.remove('click'), 160); };
  // the loop: open the menu, Characters ▸, pick the other robot, close; repeat
  const script = () => {
    const target = kind === 'B' ? 'A' : 'B', item = picks.find(p => p.dataset.pick === target);
    return [
      [0.9, () => pointAt(icon, 0.35, 0.6)],
      [0.7, () => { press(); openMenu(true); }],
      [0.5, () => pointAt(chars, 0.3, 0.55)],
      [0.55, () => { chars.classList.add('hot'); openSub(true); }],
      [0.35, () => pointAt(item, 0.25, 0.55)],
      [0.6, () => item.classList.add('hot')],
      [0.35, () => { press(); choose(target, false); }],
      [0.25, () => openMenu(false)],
      [0.4, () => park()],
      [2.6, () => {}],
    ];
  };
  let seq = script();
  // the visitor's own clicks
  icon.addEventListener('click', () => { hold = clockS + 12; openMenu(!menu.classList.contains('show')); });
  chars.addEventListener('mouseenter', () => { hold = clockS + 12; openSub(true); });
  chars.addEventListener('click', e => { if (e.target === chars || e.target.classList.contains('tri')) { hold = clockS + 12; openSub(!sub.classList.contains('show')); } });
  chars.addEventListener('keydown', e => { if (e.key === 'Enter' || e.key === ' ' || e.key === 'ArrowRight') { e.preventDefault(); hold = clockS + 12; openSub(true); picks[0].focus(); } });
  picks.forEach(p => {
    p.addEventListener('mouseenter', () => { picks.forEach(q => q.classList.toggle('hot', q === p)); });
    p.addEventListener('click', e => { e.stopPropagation(); hold = clockS + 12; choose(p.dataset.pick, true); setTimeout(() => openMenu(false), 180); });
  });
  menu.addEventListener('mouseenter', () => { hold = clockS + 12; });
  window.__menuSync = k => { if (k !== kind) choose(k, false); };
  hooks[5] = () => { openMenu(false); park(); kind = CHAR === 'A' ? 'A' : 'B'; choose(kind, false); seq = script(); step = 0; at = clockS + 0.6; hold = 0; };
  menuTick = now => {
    if (!onSlide(5) || now < hold) return;
    if (now < at) return;
    if (step >= seq.length) { seq = script(); step = 0; }
    const [wait, fn] = seq[step++]; fn(); at = now + wait;
  };
}
var menuTick;

/* 07: install */
{
  B('endBot').tick = function (t) { if (!this._n || t > this._n) { this.hop(0.8); this._n = t + 2.6; } };
  const btn = document.getElementById('copyBtn');
  btn.addEventListener('click', async () => {
    const text = 'git clone https://github.com/theappmechanic/agent-widget\ncd agent-widget && ./build.sh\nopen ~/Applications/"Agent Widget.app"';
    try { await navigator.clipboard.writeText(text); btn.textContent = 'Copied'; } catch { btn.textContent = 'Select and copy'; }
    setTimeout(() => btn.textContent = 'Copy', 1600);
  });
}

/* ---------- one loop for every robot ---------- */
let last = performance.now(), clockS = 0;
function loop(now) {
  const dt = Math.min(0.05, (now - last) / 1000); last = now; clockS += dt;
  for (const b of bots) {
    if (b.slide !== -1 && b.slide !== cur && !(dragX !== null && Math.abs(b.slide - cur) === 1)) continue;
    if (b.tick) b.tick(b.t);
    b.update(dt);
  }
  if (panelTick) panelTick(clockS);
  if (detailTick) detailTick(clockS);
  if (menuTick) menuTick(clockS);
  requestAnimationFrame(loop);
}

setChar(CHAR);
const start = parseInt(location.hash.slice(1), 10);
go(Number.isFinite(start) ? start - 1 : 0, false);
requestAnimationFrame(loop);
window.__demo = { go, bots, get cur() { return cur; } };
})();
