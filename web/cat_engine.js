/*!
 * cat_engine.js — procedural 2D cat generator (genome -> pose -> flat shape list).
 * MIT License. Copyright (c) 2026. See LICENSE.
 *
 * No dependencies, no canvas assumptions: buildShapes() returns plain data
 * (ellipses / polygons / polylines) so the same algorithm renders in Canvas2D,
 * SVG, WebGL, or Godot's _draw(). cat_engine.gd is a 1:1 port — keep them in sync.
 */

export const ACTIONS = ["idle", "walk", "run", "jump", "sleep", "scratch", "beg", "sit", "groom", "petme", "stretch", "eat", "fall"];
export const MOODS = ["calm", "happy", "angry", "afraid", "alert", "sleepy"];
export const PATTERNS = ["solid", "tabby", "tuxedo", "calico", "points", "bicolor"];
export const EAR_SHAPES = ["pointed", "rounded", "tufted", "folded"];
export const HEAD_SHAPES = ["round", "wedge", "broad"];
export const TAIL_TYPES = ["long", "plume", "kinked"];
export const EYE_SHAPES = ["round", "almond", "wide"];
export const COLLARS = ["none", "collar", "bell", "bandana"];

const TAU = Math.PI * 2;
const clamp = (v, a, b) => (v < a ? a : v > b ? b : v);
const lerp = (a, b, t) => a + (b - a) * t;
const frac = (v) => v - Math.floor(v);
const ease = (t) => t * t * (3 - 2 * t);

/* ---------------------------------------------------------------- rng ---- */
/* xorshift32 — identical output in JS and GDScript (uint32 masked). */
export function rngFrom(seed) {
  let s = (seed >>> 0) || 0x9e3779b9;
  return function () {
    s = (s ^ (s << 13)) >>> 0;
    s = (s ^ (s >>> 17)) >>> 0;
    s = (s ^ (s << 5)) >>> 0;
    return s / 4294967296;
  };
}

/* ------------------------------------------------------------- colors ---- */
function hsl(h, s, l) {
  h = ((h % 360) + 360) % 360 / 360; s = clamp(s, 0, 100) / 100; l = clamp(l, 0, 100) / 100;
  const q = l < 0.5 ? l * (1 + s) : l + s - l * s, p = 2 * l - q;
  const f = (t) => {
    t = frac(t);
    if (t < 1 / 6) return p + (q - p) * 6 * t;
    if (t < 1 / 2) return q;
    if (t < 2 / 3) return p + (q - p) * (2 / 3 - t) * 6;
    return p;
  };
  return [f(h + 1 / 3) * 255, f(h) * 255, f(h - 1 / 3) * 255];
}
const hex = (c) => "#" + c.map((v) => Math.round(clamp(v, 0, 255)).toString(16).padStart(2, "0")).join("");
const shade = (c, amt) => c.map((v) => (amt >= 0 ? v + (255 - v) * amt : v * (1 + amt)));
const mixc = (a, b, t) => [lerp(a[0], b[0], t), lerp(a[1], b[1], t), lerp(a[2], b[2], t)];

const COATS = [
  ["Midnight", 250, 12, 14], ["Charcoal", 220, 8, 26], ["Slate", 212, 12, 46],
  ["Silver", 208, 8, 70], ["Snow", 44, 16, 91], ["Cream", 38, 42, 84],
  ["Butter", 42, 58, 70], ["Ginger", 27, 68, 55], ["Marmalade", 18, 74, 47],
  ["Cocoa", 22, 38, 30], ["Fawn", 30, 30, 62], ["Smoke", 268, 10, 38],
];
const EYES = [
  [44, 88, 52], [34, 82, 48], [96, 46, 42], [140, 34, 40],
  [22, 72, 46], [205, 62, 58], [193, 34, 74], [50, 46, 46],
];
const NAMES = ["Biscuit", "Pepper", "Mochi", "Juniper", "Waffle", "Onyx", "Clover", "Nimbus", "Pickle", "Saffron",
  "Dusty", "Marlowe", "Tofu", "Bramble", "Comet", "Olive", "Rusty", "Poppy", "Basil", "Winter",
  "Miso", "Hazel", "Domino", "Sprocket", "Fig", "Cinder", "Noodle", "Willow", "Ash", "Butterbean"];

/* ------------------------------------------------------------- genome ---- */
export function makeGenome(seed) {
  const rnd = rngFrom(seed);
  const rr = (a, b) => a + (b - a) * rnd();
  const pick = (arr) => arr[Math.floor(rnd() * arr.length)];
  const chance = (p) => rnd() < p;

  const coat = pick(COATS);
  const bh = coat[1] + rr(-6, 6), bs = coat[2] * rr(0.85, 1.15), bl = coat[3] * rr(0.92, 1.08);
  const base = hsl(bh, bs, bl);
  const patIdx = Math.floor(rnd() * PATTERNS.length);
  const accentCoat = pick(COATS);
  const accent = hsl(accentCoat[1], accentCoat[2], accentCoat[3]);
  const eye1 = pick(EYES), eye2 = pick(EYES);

  const g = {
    seed: seed >>> 0,
    name: pick(NAMES),
    coatName: coat[0],
    hslBase: [bh, bs, bl],
    base,
    dark: shade(base, -0.42),
    light: shade(base, 0.34),
    belly: shade(base, 0.5),
    accent: PATTERNS[patIdx] === "tabby" ? shade(base, -0.38) : accent,
    pattern: patIdx,
    patternCount: Math.floor(rr(4, 9)),
    patternStrength: rr(0.55, 1),
    eye: {
      color: hsl(eye1[0], eye1[1], eye1[2]),
      color2: hsl(eye2[0], eye2[1], eye2[2]),
      hetero: chance(0.12),
      shape: Math.floor(rnd() * 3),
      size: rr(0.85, 1.2),
      pupil: rr(0.25, 0.8),
    },
    ear: {
      shape: Math.floor(rnd() * 4),
      size: rr(0.26, 0.46),
      tuft: chance(0.35) ? rr(0.4, 1) : 0,
      notch: chance(0.16) ? (chance(0.5) ? 1 : 2) : 0,
    },
    head: { shape: Math.floor(rnd() * 3), size: rr(0.88, 1.14), cheek: rr(0, 1) },
    tail: { type: Math.floor(rnd() * 3), length: rr(1.7, 2.7), fluff: rr(0, 1) },
    body: { build: rr(0, 1), size: rr(0.86, 1.16), fur: rr(0, 1) },
    whisker: rr(0.2, 1),
    collar: { type: chance(0.28) ? 1 + Math.floor(rnd() * 3) : 0, color: hsl(rr(0, 360), rr(45, 80), rr(40, 58)) },
  };
  g.body.legs = rr(0.86, 1.14);
  return g;
}

/* Re-derive the palette after a hue/pattern edit in the tool. */
export function refreshPalette(g) {
  if (g.hslBase) g.base = hsl(g.hslBase[0], g.hslBase[1], g.hslBase[2]);
  g.dark = shade(g.base, -0.42);
  g.light = shade(g.base, 0.34);
  g.belly = shade(g.base, 0.5);
  // a hand-picked accent wins; otherwise tabby derives its markings from the coat
  if (PATTERNS[g.pattern] === "tabby" && !g.lockAccent) g.accent = shade(g.base, -0.38);
  return g;
}

/* --------------------------------------------------------------- pose ---- */
function dims(g) {
  const s = g.body.size, b = g.body.build;
  return {
    L: 30 * s * lerp(1.06, 0.9, b),
    H: 8.2 * s * lerp(0.86, 1.18, b),
    leg: 12.6 * s * lerp(1.08, 0.9, b) * (g.body.legs === undefined ? 1 : g.body.legs),
    headR: 9.6 * g.head.size * s,
  };
}

function gait(ph, stride, lift, duty) {
  if (ph < duty) return [stride * (0.5 - ph / duty), 0];
  const u = (ph - duty) / (1 - duty);
  return [stride * (-0.5 + ease(u)), lift * Math.sin(u * Math.PI)];
}

function basePose(g, t) {
  const d = dims(g);
  const breath = Math.sin(t * TAU * 0.75);
  const P = {
    d,
    torso: { x: 0, y: -(d.leg + d.H * 0.5), ang: 0, len: d.L, h: d.H * (1 + 0.018 * breath), squash: 1 },
    neck: { len: d.H * 1.12, ang: -0.82 },
    headTilt: 0, headR: d.headR, headBob: 0,
    // legs: u = position along torso, dz = depth offset (negative = far side)
    legs: [
      { u: -0.54, dz: -1.9, hind: 1, far: 1, dx: -0.6, dy: 0, lift: 0, ground: 1 },
      { u: 0.5, dz: -1.6, hind: 0, far: 1, dx: -0.2, dy: 0, lift: 0, ground: 1 },
      { u: -0.54, dz: 1.2, hind: 1, far: 0, dx: 0.4, dy: 0, lift: 0, ground: 1 },
      { u: 0.5, dz: 1.0, hind: 0, far: 0, dx: 0.8, dy: 0, lift: 0, ground: 1 },
    ],
    tail: { ang: -Math.PI + 0.55, curl: -1.9, hook: 0, len: d.L * 0.4 * g.tail.length, kink: 0, quiver: 0 },
    ear: { rot: 0, flat: 0 },
    eyeOpen: 1, eyeScale: 1, pupilMul: 1, mouth: 0, tongue: 0,
    puff: 0, hackle: 0, shadow: 1, tuckHead: 0, curl: 0, arch: 0,
  };
  return P;
}

/* Moods may widen eyes the action left open, but never re-open eyes the action
   shut (sleep, groom, a blink, the squint mid-stretch) — a sleeping cat stays asleep. */
function widenEyes(P, amt) {
  if (P.eyeOpen >= 0.5) P.eyeOpen = Math.max(P.eyeOpen, amt);
}

function applyAction(P, g, action, t) {
  const d = P.d, L = P.legs;
  const setG = (i, dx, lift) => { L[i].ground = 1; L[i].dx = dx; L[i].lift = lift; };
  const setR = (i, dx, dy) => { L[i].ground = 0; L[i].dx = dx; L[i].dy = dy; };

  switch (action) {
    case "walk":
    case "run": {
      const run = action === "run";
      const stride = d.leg * (run ? 0.8 : 0.62);
      const lift = d.leg * (run ? 0.44 : 0.24);
      const offs = run ? [0.52, 0.04, 0.6, 0.0] : [0.5, 0.75, 0.0, 0.25];
      const duty = run ? 0.46 : 0.68;
      for (let i = 0; i < 4; i++) {
        const s = gait(frac(t + offs[i]), stride, lift, duty);
        setG(i, s[0] + (L[i].hind ? -1 : 1), s[1]);
      }
      if (run) {
        P.torso.y -= Math.abs(Math.sin(t * TAU)) * d.leg * 0.16;
        P.torso.ang = Math.sin(t * TAU) * 0.13;
      }
      P.tail.ang = -Math.PI + (run ? 0.72 : 0.58);
      P.tail.curl = -1.55 + Math.sin(t * TAU) * 0.45;
      P.headBob = run ? Math.sin(t * TAU * 2) * 1.2 : 0;
      break;
    }
    case "jump": {
      // 0-.18 coil, .18-.5 launch+rise, .5-.82 fall, .82-1 land
      let bodyLift = 0, pitch = 0, tuck = 0;
      if (t < 0.18) { const u = t / 0.18; bodyLift = -d.leg * 0.42 * ease(u); pitch = 0.1 * u; tuck = 0.2 * u; }
      else if (t < 0.5) { const u = (t - 0.18) / 0.32; bodyLift = lerp(-d.leg * 0.42, d.leg * 1.55, ease(u)); pitch = lerp(0.1, -0.36, ease(u)); tuck = lerp(0.2, 1, u); }
      else if (t < 0.82) { const u = (t - 0.5) / 0.32; bodyLift = lerp(d.leg * 1.55, 0, ease(u)); pitch = lerp(-0.36, 0.22, ease(u)); tuck = lerp(1, 0.35, u); }
      else { const u = (t - 0.82) / 0.18; bodyLift = -d.leg * 0.3 * Math.sin(u * Math.PI); pitch = lerp(0.22, 0, ease(u)); tuck = 0.35 * (1 - u); }
      P.torso.y -= bodyLift;
      P.torso.ang = pitch;
      const air = clamp(bodyLift / (d.leg * 0.9), 0, 1);
      setR(0, -d.L * 0.1 + air * d.L * 0.12, d.leg * lerp(1, 0.42, tuck));
      setR(1, d.L * 0.06 + air * d.L * 0.2, d.leg * lerp(1, 0.5, tuck));
      setR(2, -d.L * 0.06 + air * d.L * 0.14, d.leg * lerp(1, 0.36, tuck));
      setR(3, d.L * 0.1 + air * d.L * 0.24, d.leg * lerp(1, 0.44, tuck));
      P.tail.ang = -Math.PI + 0.9 + air * 0.55;
      P.tail.curl = -0.7 + air * 0.5;
      P.shadow = 1 - air * 0.6;
      P.eyeOpen = 1;
      break;
    }
    case "fall": {
      const w = Math.sin(t * TAU);
      P.torso.y -= d.leg * 0.5;
      P.torso.ang = -0.12 + w * 0.16;
      setR(0, -d.L * 0.16, d.leg * 0.62);
      setR(1, d.L * 0.2, d.leg * 0.5);
      setR(2, -d.L * 0.22, d.leg * 0.5);
      setR(3, d.L * 0.26, d.leg * 0.4);
      P.tail.ang = -Math.PI + 1.5;
      P.tail.curl = -0.35 + w * 0.4;
      P.ear.flat = 0.7; P.pupilMul = 1.5; P.mouth = 0.55; P.shadow = 0.25;
      break;
    }
    case "sit": {
      P.torso.ang = -0.55;
      P.torso.y = -(d.leg * 0.62 + d.H * 0.5);
      P.neck.ang = -0.95;
      setG(0, d.L * 0.06, 0); setG(2, d.L * 0.09, 0);
      L[0].fold = 1; L[2].fold = 1;
      setG(1, -d.L * 0.01, 0); setG(3, d.L * 0.03, 0);
      P.tail.ang = -Math.PI + 0.1; P.tail.curl = -2.1 + Math.sin(t * TAU * 0.5) * 0.25;
      P.headBob = Math.sin(t * TAU * 0.6) * 0.4;
      const bl = frac(t * 0.75 + 0.3); P.eyeOpen = bl < 0.05 ? 0.12 : 1;
      break;
    }
    case "scratch": {
      const ph = frac(t * 2.4);
      const rake = ph < 0.4 ? ease(ph / 0.4) : 1 - ease((ph - 0.4) / 0.6);
      P.torso.ang = -0.58;
      P.torso.y = -(d.leg * 0.7 + d.H * 0.5);
      P.neck.ang = -0.82;
      setG(0, d.L * 0.07, 0); L[0].fold = 1;
      setG(2, d.L * 0.1, 0); L[2].fold = 1;
      // both front paws out front and high, alternating the downstroke
      setR(1, d.L * 0.5, -d.leg * (0.16 + 0.3 * rake));
      setR(3, d.L * 0.56, -d.leg * (0.16 + 0.3 * (1 - rake)));
      P.tail.ang = -Math.PI + 0.2; P.tail.curl = -1.7;
      P.headTilt = -0.2;
      P.mouth = 0.25 * rake;
      P.pupilMul = 0.85;
      break;
    }
    case "beg": {
      const ph = frac(t * 2);
      const paddle = ph < 0.45 ? ease(ph / 0.45) : 1 - ease((ph - 0.45) / 0.55);
      P.torso.ang = -0.98;                                   // sits up tall
      P.torso.y = -(d.leg * 0.6 + d.H * 0.5);
      P.neck.ang = -0.72;
      setG(0, d.L * 0.12, 0); L[0].fold = 1;
      setG(2, d.L * 0.16, 0); L[2].fold = 1;
      // both front paws in phase — the difference from scratch, which alternates
      setR(1, d.L * (0.2 + 0.05 * paddle), d.leg * (0.2 - 0.34 * paddle));
      setR(3, d.L * (0.3 + 0.05 * paddle), d.leg * (0.14 - 0.34 * paddle));
      P.tail.ang = -Math.PI + 0.1; P.tail.curl = -2.2;
      P.headTilt = 0.04 + paddle * 0.06;
      P.mouth = 0.14 + paddle * 0.22;
      P.eyeOpen = 1;
      P.pupilMul = 1.3;
      P.ear.rot = 0.26;
      break;
    }
    case "groom": {
      const ph = frac(t * 1.5);
      const lickY = Math.sin(ph * TAU * 2) * 0.5 + 0.5;
      P.torso.ang = -0.5;
      P.torso.y = -(d.leg * 0.6 + d.H * 0.5);
      setG(0, -d.L * 0.05, 0); L[0].fold = 1;
      setG(2, 0, 0); L[2].fold = 1;
      setG(1, d.L * 0.02, 0);
      setR(3, d.L * 0.2, d.leg * 0.72);
      P.neck.ang = -0.2 - lickY * 0.35;
      P.headTilt = 0.5 + lickY * 0.2;
      P.tongue = 0.4 + lickY * 0.6;
      P.eyeOpen = 0.35;
      P.tail.ang = -Math.PI + 0.15; P.tail.curl = -2.3;
      break;
    }
    case "sleep": {
      const br = Math.sin(t * TAU) * 0.5 + 0.5;
      P.curl = 1;
      P.torso.y = -(d.H * 1.05 + 1);
      P.torso.len = d.L * 0.82;
      P.torso.h = d.H * (1.32 + 0.05 * br);
      P.torso.ang = 0.06;
      P.neck.ang = 0.55; P.neck.len = d.L * 0.2;
      P.headTilt = 0.35;
      P.tuckHead = 1;
      for (let i = 0; i < 4; i++) { setR(i, (L[i].hind ? -1 : 1) * d.L * 0.16, d.H * 0.72); L[i].fold = 1; }
      P.tail.ang = -Math.PI + 0.05; P.tail.curl = -3.3; P.tail.len = d.L * 0.39 * g.tail.length;
      P.eyeOpen = 0; P.ear.rot = -0.18; P.shadow = 1.15;
      break;
    }
    case "stretch": {
      const u = ease(Math.sin(t * TAU - Math.PI / 2) * 0.5 + 0.5);
      P.torso.ang = 0.42 * u;                                 // nose down, rump up
      P.torso.y = -(d.leg * (1 - 0.12 * u) + d.H * 0.5);
      P.neck.ang = -0.5 - 0.05 * u;                            // head stays up, not on the floor
      P.headTilt = 0.06 * u;
      setG(0, -d.L * (0.04 + 0.07 * u), 0);
      setG(2, -d.L * (0.01 + 0.06 * u), 0);
      setG(1, d.L * (0.1 + 0.36 * u), 0);                      // front paws reach out front
      setG(3, d.L * (0.15 + 0.38 * u), 0);
      P.tail.ang = -Math.PI + 1.2 + u * 0.5; P.tail.curl = -0.5;
      P.mouth = 0.75 * u; P.eyeOpen = 1 - 0.8 * u; P.tongue = 0.5 * u;
      break;
    }
    case "eat": {
      const bob = Math.sin(t * TAU * 3) * 0.5 + 0.5;
      P.torso.ang = 0.16;
      P.torso.y = -(d.leg * 0.9 + d.H * 0.5);
      P.neck.ang = 0.35 + bob * 0.2;
      P.headTilt = 0.62;
      P.mouth = bob * 0.5;
      P.tongue = bob * 0.35;
      setG(0, -d.L * 0.06, 0); setG(2, 0, 0); setG(1, d.L * 0.06, 0); setG(3, d.L * 0.12, 0);
      P.tail.ang = -Math.PI + 0.55; P.tail.curl = -1.1 + Math.sin(t * TAU) * 0.3;
      P.eyeOpen = 0.5;
      break;
    }
    case "petme": {
      // rises onto straight legs and pushes the spine up into the hand
      const u = ease(Math.sin(t * TAU - Math.PI / 2) * 0.5 + 0.5);
      P.arch = u;
      P.torso.y = -(d.leg * (1 + 0.1 * u) + d.H * 0.5);
      P.torso.ang = 0.06 * u;
      setG(0, -d.L * (0.04 - 0.02 * u), 0);
      setG(2, d.L * 0.02, 0);
      setG(1, d.L * (0.02 + 0.04 * u), 0);
      setG(3, d.L * (0.06 + 0.04 * u), 0);
      P.neck.ang = -0.7 + 0.24 * u;
      P.headTilt = 0.16 * u;
      P.tail.ang = -Math.PI / 2 - 0.05;
      P.tail.curl = -0.1;
      P.tail.hook = 1.5 + 0.35 * u;
      P.ear.rot = 0.1;
      P.eyeOpen = 1 - 0.72 * u;
      P.mouth = 0.1 * u;
      break;
    }
    default: { // idle
      const br = Math.sin(t * TAU);
      P.torso.y -= br * 0.4;
      P.headBob = br * 0.35;
      P.tail.ang = -Math.PI + 0.5 + Math.sin(t * TAU * 0.5) * 0.14;
      P.tail.curl = -1.85 + Math.sin(t * TAU * 0.5 + 0.6) * 0.35;
      const bl = frac(t * 0.6 + 0.17); P.eyeOpen = bl < 0.045 ? 0.1 : 1;
      P.ear.rot = frac(t * 0.37) < 0.06 ? 0.22 : 0;
      break;
    }
  }
}

function applyMood(P, g, mood, t, action) {
  const d = P.d;
  const grounded = action !== "jump" && action !== "fall" && action !== "pounce";
  switch (mood) {
    case "happy":
      if (P.curl < 1) {
        P.tail.ang = -Math.PI / 2 - 0.06;
        P.tail.curl = -0.12;
        P.tail.hook = 2.0;
      }
      P.ear.rot = 0.18; P.eyeOpen *= 0.82; P.mouth = Math.max(P.mouth, 0.12);
      P.pupilMul *= 1.05;
      break;
    case "angry":
      P.puff = 1; P.hackle = 1;
      P.ear.flat = 1; P.ear.rot = -0.55;
      P.pupilMul *= 0.22;
      P.mouth = Math.max(P.mouth, 0.6);
      widenEyes(P, 0.9);
      if (grounded) {
        P.torso.ang -= 0.08;
        P.torso.y -= d.H * 0.12;
        P.tail.ang = -Math.PI + 0.12;
        P.tail.curl = -0.35 + Math.sin(t * TAU * 2) * 0.7;
      }
      break;
    case "afraid":
      P.puff = 0.75; P.hackle = 0.5;
      P.ear.flat = 1; P.ear.rot = -0.7;
      P.pupilMul *= 1.85;
      P.eyeScale *= 1.25;   // saucer eyes
      widenEyes(P, 1);
      if (grounded) {
        P.torso.y += d.leg * 0.34;
        P.torso.ang += 0.05;
        P.neck.ang += 0.3;
        P.headTilt += 0.1;
        for (const l of P.legs) if (l.ground) l.dx *= 0.55;
        P.tail.ang = 1.5; P.tail.curl = -2.4 + Math.sin(t * TAU) * 0.1;
      }
      break;
    case "alert":
      P.ear.rot = 0.3;
      P.pupilMul *= 1.3;
      widenEyes(P, 1);
      if (grounded && P.curl < 1) {
        P.neck.ang -= 0.22;
        P.tail.ang = -Math.PI + 0.72;
        P.tail.curl = -0.55 + Math.sin(t * TAU * 0.7) * 0.18;
      }
      break;
    case "sleepy":
      P.eyeOpen *= 0.32;
      P.ear.rot = -0.12;
      P.pupilMul *= 1.15;
      if (grounded) { P.neck.ang += 0.2; P.headBob += Math.sin(t * TAU * 0.4) * 0.9; P.tail.curl *= 0.7; }
      break;
    default: // calm
      P.tail.curl += Math.sin(t * TAU * 0.5) * 0.12;
      break;
  }
}

/* Resolve torso/head/leg/tail geometry into world points. */
function resolve(P, g) {
  const T = P.torso, ca = Math.cos(T.ang), sa = Math.sin(T.ang);
  // torso-normalized (u along length, v across height) -> world
  P.tp = (u, v) => [T.x + (u * T.len * 0.5) * ca - (v * T.h) * sa, T.y + (u * T.len * 0.5) * sa + (v * T.h) * ca];

  const nb = P.tp(0.7, -0.42);
  const na = T.ang + P.neck.ang;
  P.head = {
    x: nb[0] + Math.cos(na) * P.neck.len,
    y: nb[1] + Math.sin(na) * P.neck.len + P.headBob,
    ang: T.ang + P.headTilt,
    r: P.headR,
  };
  if (P.tuckHead) { P.head.x = nb[0] + P.neck.len * 0.75; P.head.y = nb[1] + P.neck.len * 0.35; }
  P.neckBase = nb;
  const fc = Math.cos(P.head.ang), fs = Math.sin(P.head.ang);
  // head-normalized: u = forward (nose), v = down (chin), in head radii
  P.hp = (u, v) => [P.head.x + (u * fc - v * fs) * P.head.r, P.head.y + (u * fs + v * fc) * P.head.r];

  for (const l of P.legs) {
    const a = P.tp(l.u, 0.1);
    l.ax = a[0] + l.dz; l.ay = a[1];
    l.px = l.ax + l.dx;
    l.py = l.ground ? -l.lift : l.ay + l.dy;
    // Cats are digitigrade: they stand on the toes with a long near-vertical
    // metatarsus/metacarpus, so each limb is three segments, not two.
    // hind: hip -> stifle (points FORWARD) -> hock (points BACK) -> paw
    // front: shoulder -> elbow (points BACK) -> carpus -> paw
    const reach = P.d.leg + P.d.H * 0.4;          // anchor height when standing
    const pastern = reach * (l.hind ? 0.3 : 0.22); // metatarsus / metacarpus
    // the hock/carpus sits above the paw, biased toward vertical
    const vx = l.ax - l.px, vy = l.ay - l.py;
    const vl = Math.hypot(vx, vy) || 1;
    const bx = (vx / vl) * 0.32, by = (vy / vl) * 0.32 - 0.68;
    const bl = Math.hypot(bx, by) || 1;
    const wx = l.px + (bx / bl) * pastern, wy = l.py + (by / bl) * pastern;
    // Bone lengths are CONSTANTS derived from the standing drop — never from the
    // current target, or the limb would stretch as the paw moves. Their sum
    // exceeds the drop, which is what produces the resting bend: a shallow one in
    // front (the foreleg reads as a column) and the deep hock zigzag behind.
    const drop = reach - pastern;
    // The foreleg is a near-column: its bones total only 1.10x the drop, so the
    // elbow swings ~2.6 units and stays tucked inside the chest. Only the hind
    // limb gets the deep hock zigzag (1.26x), or the two cross under the belly.
    const j = ik(l.ax, l.ay, wx, wy,
      drop * (l.hind ? 0.56 : 0.46), drop * (l.hind ? 0.7 : 0.64), l.hind ? -1 : 1);
    l.chain = [l.ax, l.ay, j[0], j[1], j[2], j[3], l.px, l.py];
    l.knee = j;
    l.paw = [l.px, l.py];
  }

  const hip = P.tp(-0.86, -0.3);
  P.tail.pts = tailPoints(hip[0], hip[1], P.tail.ang + P.torso.ang * 0.6, P.tail.curl, P.tail.len, g.tail.type, P.tail.quiver, P.tail.hook);
  return P;
}

function ik(ax, ay, px, py, l1, l2, flip) {
  let dx = px - ax, dy = py - ay;
  let dist = Math.hypot(dx, dy);
  if (dist < 0.001) dist = 0.001;
  const maxd = (l1 + l2) * 0.998;
  if (dist > maxd) { dx *= maxd / dist; dy *= maxd / dist; dist = maxd; }
  const a = Math.atan2(dy, dx);
  const b = Math.acos(clamp((dist * dist + l1 * l1 - l2 * l2) / (2 * dist * l1), -1, 1));
  const ang = a + b * flip;
  return [ax + Math.cos(ang) * l1, ay + Math.sin(ang) * l1, ax + dx, ay + dy];
}

function tailPoints(x, y, ang, curl, len, type, quiver, hook) {
  // Type never scales length — that is the length gene's job alone.
  const n = 10, L = len;
  const step = L / n, pts = [x, y];
  const hookFrom = Math.floor(n * 0.62), hookSpan = Math.max(1, n - hookFrom);
  let a = ang, px = x, py = y;
  for (let i = 1; i <= n; i++) {
    const u = i / n;
    let bend = curl / n;
    if (i > hookFrom) bend += hook / hookSpan;                 // question-mark tip
    if (type === 2 && i === n - 3) bend += 1.1;                // kinked
    a += bend + quiver * Math.sin(u * 9) * 0.05;
    px += Math.cos(a) * step; py += Math.sin(a) * step;
    pts.push(px, py);
  }
  return pts;
}

/* Runtime face controls, applied after action and mood so they always win.
   Multipliers stack on whatever the mood did; the rest replace the value:
     { eyeScale, pupilScale,                       // multiply
       eyeOpen, mouth, tongue, earRot, earFlat, puff, hackle, headTilt }  // set */
function applyOverrides(P, o) {
  if (!o) return;
  if (o.eyeScale !== undefined) P.eyeScale *= o.eyeScale;
  if (o.pupilScale !== undefined) P.pupilMul *= o.pupilScale;
  if (o.eyeOpen !== undefined) P.eyeOpen = o.eyeOpen;
  if (o.mouth !== undefined) P.mouth = o.mouth;
  if (o.tongue !== undefined) P.tongue = o.tongue;
  if (o.earRot !== undefined) P.ear.rot = o.earRot;
  if (o.earFlat !== undefined) P.ear.flat = o.earFlat;
  if (o.puff !== undefined) P.puff = o.puff;
  if (o.hackle !== undefined) P.hackle = o.hackle;
  if (o.headTilt !== undefined) P.headTilt = o.headTilt;
}

export function pose(g, action, mood, t, overrides) {
  const P = basePose(g, t);
  applyAction(P, g, action, t);
  applyMood(P, g, mood, t, action);
  applyOverrides(P, overrides);
  return resolve(P, g);
}

/* ------------------------------------------------------------- shapes ---- */
const ell = (x, y, rx, ry, rot, f, a) => ({ k: "e", x, y, rx, ry, rot: rot || 0, f, a: a === undefined ? 1 : a });
const poly = (p, f, a) => ({ k: "p", p, f, a: a === undefined ? 1 : a });
const line = (p, w, f, a) => ({ k: "l", p, w, f, a: a === undefined ? 1 : a });

/* Irregular closed blob — coat patches read as fur, not as stamped circles. */
function blob(cx, cy, rx, ry, rot, seed, n, amp) {
  const p = [], c = Math.cos(rot), s = Math.sin(rot);
  const N = n || 14, A = amp === undefined ? 0.15 : amp;
  for (let i = 0; i < N; i++) {
    const a = (i / N) * TAU;
    const r = 1 + A * Math.sin(i * 1.7 + seed) + A * 0.55 * Math.sin(i * 2.9 + seed * 1.7);
    const ux = Math.cos(a) * rx * r, uy = Math.sin(a) * ry * r;
    p.push(cx + ux * c - uy * s, cy + ux * s + uy * c);
  }
  return p;
}

function furRing(cx, cy, rx, ry, rot, spikes, amp, phase) {
  const p = [], c = Math.cos(rot), s = Math.sin(rot);
  for (let i = 0; i < spikes * 2; i++) {
    const a = (i / (spikes * 2)) * TAU;
    const r = 1 + (i % 2 ? 0 : amp) * (0.7 + 0.3 * Math.sin(i * 1.7 + phase));
    const ux = Math.cos(a) * rx * r, uy = Math.sin(a) * ry * r;
    p.push(cx + ux * c - uy * s, cy + ux * s + uy * c);
  }
  return p;
}

function strip(pts, w0, w1) {
  const n = pts.length / 2, left = [], right = [];
  for (let i = 0; i < n; i++) {
    const x = pts[i * 2], y = pts[i * 2 + 1];
    let dx, dy;
    if (i === 0) { dx = pts[2] - x; dy = pts[3] - y; }
    else if (i === n - 1) { dx = x - pts[(i - 1) * 2]; dy = y - pts[(i - 1) * 2 + 1]; }
    else { dx = pts[(i + 1) * 2] - pts[(i - 1) * 2]; dy = pts[(i + 1) * 2 + 1] - pts[(i - 1) * 2 + 1]; }
    const len = Math.hypot(dx, dy) || 1;
    const w = lerp(w0, w1, n > 1 ? i / (n - 1) : 0);
    const nx = (-dy / len) * w, ny = (dx / len) * w;
    left.push(x + nx, y + ny); right.push(x - nx, y - ny);
  }
  const p = left.slice();
  for (let i = n - 1; i >= 0; i--) p.push(right[i * 2], right[i * 2 + 1]);
  return p;
}

/* Signed field for the body mass (torso ellipse union chest ball): < 0 = inside. */
function bodyField(P, x, y) {
  const T = P.torso, ca = Math.cos(T.ang), sa = Math.sin(T.ang);
  const dx = x - T.x, dy = y - T.y;
  const lx = dx * ca + dy * sa, ly = -dx * sa + dy * ca;
  const ax = lx / (T.len * 0.5), ay = ly / T.h;
  const f1 = ax * ax + ay * ay - 1;
  const c = P.tp(0.52, 0.08), cr = T.h * 0.87;
  const ex = x - c[0], ey = y - c[1];
  const f2 = (ex * ex + ey * ey) / (cr * cr) - 1;
  return Math.min(f1, f2);
}

/* The two points where the head outline crosses the body outline (the neck line).
   Walks the head's perimeter, bisects each sign change. null unless exactly two. */
function headBodyChord(P, hrx, hry, hrot) {
  const N = 72, cs = Math.cos(hrot), sn = Math.sin(hrot);
  const at = (a) => {
    const ux = Math.cos(a) * hrx, uy = Math.sin(a) * hry;
    return [P.head.x + ux * cs - uy * sn, P.head.y + ux * sn + uy * cs];
  };
  const hits = [];
  let prevA = 0, prevP = at(0), prevIn = bodyField(P, prevP[0], prevP[1]) < 0;
  for (let i = 1; i <= N; i++) {
    const a = (i / N) * TAU, p = at(a), inside = bodyField(P, p[0], p[1]) < 0;
    if (inside !== prevIn) {
      let lo = prevA, hi = a;
      for (let k = 0; k < 16; k++) {
        const mid = (lo + hi) * 0.5, q = at(mid);
        if ((bodyField(P, q[0], q[1]) < 0) === prevIn) lo = mid; else hi = mid;
      }
      hits.push(at((lo + hi) * 0.5));
    }
    prevA = a; prevIn = inside;
  }
  return hits.length === 2 ? hits : null;
}

function earPoly(P, g, side) {
  // side: +1 near ear, -1 far ear. All coords in head radii (u = forward, v = down).
  const e = g.ear;
  const tufted = EAR_SHAPES[e.shape] === "tufted";
  const h = 0.45 + e.size * (tufted ? 1.15 : 0.95);
  const bu = side > 0 ? 0.1 : -0.44, bv = -0.76;
  const hw = (0.24 + e.size * 0.15) * (tufted ? 0.82 : 1);
  let a = (side > 0 ? 0.34 : -0.06) + P.ear.rot * (side > 0 ? 1 : 0.8);
  a -= P.ear.flat * 1.3 * (side > 0 ? 1 : 0.85);
  const tipU = bu + Math.sin(a) * h, tipV = bv - Math.cos(a) * h;
  const A = P.hp(bu - hw, bv + 0.16);
  const B = P.hp(bu + hw, bv + 0.08);
  const tip = P.hp(tipU, tipV);
  const shape = EAR_SHAPES[e.shape];
  let p;
  if (shape === "rounded") {
    const m1 = P.hp(lerp(bu - hw, tipU, 0.72) - 0.05, lerp(bv, tipV, 0.8));
    const m2 = P.hp(lerp(bu + hw, tipU, 0.72) + 0.05, lerp(bv, tipV, 0.76));
    p = [A[0], A[1], m1[0], m1[1], tip[0], tip[1], m2[0], m2[1], B[0], B[1]];
  } else if (shape === "folded") {
    const k1 = P.hp(lerp(bu - hw, tipU, 0.7), lerp(bv, tipV, 0.72));
    const fold = P.hp(tipU + Math.sin(a + 1.5) * 0.34, tipV + 0.3);
    p = [A[0], A[1], k1[0], k1[1], fold[0], fold[1], B[0], B[1]];
  } else {
    p = [A[0], A[1], tip[0], tip[1], B[0], B[1]];
  }
  if ((e.notch === 1 && side > 0) || (e.notch === 2 && side < 0)) {
    const n1 = P.hp(lerp(bu - hw, tipU, 0.44), lerp(bv, tipV, 0.48));
    const n2 = P.hp(lerp(bu - hw, tipU, 0.56) + 0.13, lerp(bv, tipV, 0.6));
    const n3 = P.hp(lerp(bu - hw, tipU, 0.74), lerp(bv, tipV, 0.76));
    p = [A[0], A[1], n1[0], n1[1], n2[0], n2[1], n3[0], n3[1], tip[0], tip[1], B[0], B[1]];
  }
  const cx = (A[0] + B[0] + tip[0]) / 3, cy = (A[1] + B[1] + tip[1]) / 3;
  const inner = [];
  for (const q of [A, tip, B]) inner.push(lerp(q[0], cx, 0.36), lerp(q[1], cy, 0.36));
  return { p, inner, tip, a: A, b: B };
}

function eyeShapes(P, g, side, out) {
  const open = clamp(P.eyeOpen, 0, 1);
  const r = P.head.r;
  // eyeScale is the runtime "saucer eyes" knob (mood + overrides). Bigger eyes
  // drift apart a little so the two never merge; the cap keeps them on the head.
  const scl = clamp(P.eyeScale, 0.4, 2.5), spread = (scl - 1) * 0.07;
  const u = side > 0 ? 0.42 + spread : -0.3 - spread, v = -0.06;
  const c = P.hp(u, v);
  const es = Math.min(g.eye.size * r * 0.25 * scl, r * 0.4);
  const shape = EYE_SHAPES[g.eye.shape];
  let rx = es * (shape === "almond" ? 1.35 : shape === "wide" ? 1.05 : 1.0);
  let ry = es * (shape === "almond" ? 0.72 : shape === "wide" ? 1.2 : 1.0);
  if (side < 0) { rx *= 0.92; ry *= 0.94; }
  const rot = P.head.ang + (side > 0 ? 0.06 : -0.06);
  const iris = side > 0 || !g.eye.hetero ? g.eye.color : g.eye.color2;
  if (open < 0.12) {
    out.push(line([c[0] - rx, c[1], c[0] + rx, c[1] + ry * 0.15], Math.max(1, es * 0.32), hex(g.dark)));
    return;
  }
  out.push(ell(c[0], c[1], rx, ry * open, rot, hex(shade(iris, -0.55)), 1));
  out.push(ell(c[0], c[1], rx * 0.9, ry * open * 0.9, rot, hex(iris), 1));
  const pw = clamp(g.eye.pupil * P.pupilMul, 0.06, 1.15);
  out.push(ell(c[0], c[1], rx * 0.9 * lerp(0.14, 0.92, clamp(pw, 0, 1)), ry * open * 0.92, rot, "#141018", 1));
  out.push(ell(c[0] - rx * 0.3, c[1] - ry * open * 0.34, rx * 0.2, ry * open * 0.2, rot, "#ffffff", 0.75));
  if (open < 0.85) out.push(line([c[0] - rx, c[1] - ry * open, c[0] + rx, c[1] - ry * open * 0.82], Math.max(1, es * 0.24), hex(g.dark), 0.8));
}

export function buildShapes(g, action, mood, t, overrides) {
  const P = pose(g, action, mood, t, overrides);
  const s = [];
  const base = hex(g.base), dark = hex(g.dark), light = hex(g.light), belly = hex(g.belly), accent = hex(g.accent);
  const farRGB = mixc(g.base, [18, 16, 24], 0.42), farC = hex(farRGB);
  const T = P.torso;
  const pat = PATTERNS[g.pattern];
  const fur = g.body.fur, puff = P.puff;

  // ground shadow
  s.push(ell(T.x, -1.2, T.len * 0.55 * P.shadow, 3.4 * P.shadow, 0, "#000000", 0.2 * P.shadow));

  // tail (behind body)
  const plume = TAIL_TYPES[g.tail.type] === "plume";
  const tw = 1.7 + g.tail.fluff * 1.1 + fur * 0.4 + puff * 1.9;
  const twTip = tw * (plume ? 1.35 : 0.62) + g.tail.fluff * 0.7;
  const tp2 = P.tail.pts, tn = tp2.length / 2;
  s.push(poly(strip(tp2, tw, twTip), base));
  for (let i = 1; i < tn - 1; i++) {                 // round every bend, kink included
    const jr = lerp(tw, twTip, i / (tn - 1));
    s.push(ell(tp2[i * 2], tp2[i * 2 + 1], jr, jr, 0, base));
  }
  if (pat === "tabby") {
    for (let i = 1; i < tn; i += 2) {
      const rr2 = lerp(tw, twTip, i / (tn - 1)) * 1.02;
      s.push(ell(tp2[i * 2], tp2[i * 2 + 1], rr2, rr2, 0, accent, 0.9 * g.patternStrength));
    }
  } else if (pat === "points" || pat === "bicolor") {
    const cut = Math.max(1, Math.floor(tn * 0.55));
    s.push(poly(strip(tp2.slice(cut * 2), lerp(tw, twTip, cut / (tn - 1)), twTip), pat === "points" ? dark : accent));
  }
  const tipx = tp2[tp2.length - 2], tipy = tp2[tp2.length - 1];
  const tipCol = pat === "points" ? dark : pat === "bicolor" ? accent : plume ? light : base;
  s.push(ell(tipx, tipy, twTip, twTip, 0, tipCol));

  // far legs
  for (const l of P.legs) if (l.far) pushLeg(s, P, g, l, farC, true);

  // fur silhouette
  const amp = 0.05 + fur * 0.1 + puff * 0.3;
  s.push(poly(furRing(T.x, T.y, T.len * 0.52, T.h * 1.06, T.ang, 15, amp, g.seed % 7), base));
  if (P.hackle > 0) {
    const p = [];
    for (let i = 0; i <= 7; i++) {
      const u = -0.6 + (i / 7) * 1.1;
      const a = P.tp(u, -1.0);
      const b = P.tp(u + 0.05, -1.0 - (0.35 + 0.35 * Math.sin(i * 1.3)) * P.hackle);
      p.push(a[0], a[1], b[0], b[1]);
    }
    s.push(poly(p, dark, 0.9 * P.hackle));
  }

  // torso
  s.push(ell(T.x, T.y, T.len * 0.5, T.h, T.ang, base));
  const rump = P.tp(-0.52, -0.06), chest = P.tp(0.52, 0.08);
  s.push(ell(rump[0], rump[1], T.h * 0.92, T.h * 0.98, T.ang, base));
  s.push(ell(chest[0], chest[1], T.h * 0.88, T.h * 0.84, T.ang, base));
  // belly
  const bl = P.tp(0.0, 0.6);
  s.push(ell(bl[0], bl[1], T.len * 0.32, T.h * 0.3, T.ang, belly, 0.5));
  if (P.arch > 0) {
    const hm = P.tp(-0.06, -0.72 - 0.3 * P.arch);
    s.push(ell(hm[0], hm[1], T.len * 0.36, T.h * (0.45 + 0.4 * P.arch), T.ang, base));
  }

  // Near legs go UNDER the coat pattern so a patch paints across the haunch,
  // the way markings actually run over a cat's leg. The hip cap uses the body
  // colour, or it punches a visible disc out of whatever patch it lands on.
  const nearLegC = hex(mixc(g.base, g.dark, 0.14));
  for (const l of P.legs) if (!l.far) pushLeg(s, P, g, l, nearLegC, false, base);

  // coat pattern on the torso and haunch
  if (pat === "tabby") {
    const n = g.patternCount;
    for (let i = 0; i < n; i++) {
      const u = -0.62 + (i / (n - 1 || 1)) * 1.15;
      const w = 0.055 + 0.02 * Math.sin(i * 2.1);
      const h = -1 + 0.42 + 0.16 * Math.sin(i * 1.7);
      const a = P.tp(u - w, -0.95), b = P.tp(u + w, -0.95), c = P.tp(u + w * 0.5, h), d2 = P.tp(u - w * 0.5, h);
      s.push(poly([a[0], a[1], b[0], b[1], c[0], c[1], d2[0], d2[1]], accent, 0.9 * g.patternStrength));
    }
  } else if (pat === "tuxedo") {
    const bib = P.tp(0.58, 0.52);
    s.push(ell(bib[0], bib[1], T.h * 0.46, T.h * 0.5, T.ang, "#f6f3ee", 0.95));
    const bel = P.tp(0.0, 0.66);
    s.push(ell(bel[0], bel[1], T.len * 0.26, T.h * 0.24, T.ang, "#f6f3ee", 0.85));
  } else if (pat === "calico") {
    const spots = [[-0.42, -0.3, 0.42], [0.14, -0.42, 0.32], [-0.06, 0.2, 0.34], [0.46, -0.1, 0.26]];
    for (let i = 0; i < spots.length; i++) {
      const c = P.tp(spots[i][0], spots[i][1]);
      s.push(poly(blob(c[0], c[1], T.h * spots[i][2] * 1.25, T.h * spots[i][2], T.ang, g.seed % 13 + i * 2.3, 13, 0.19),
        i % 2 ? accent : hex(shade(g.base, -0.5)), 0.92 * g.patternStrength));
    }
  } else if (pat === "bicolor") {
    const c = P.tp(-0.46, -0.06);
    s.push(poly(blob(c[0], c[1], T.len * 0.3, T.h * 0.92, T.ang, g.seed % 11, 16, 0.13), accent, 0.95));
  }


  // neck
  const nb = P.neckBase;
  const neckW = T.h * (0.85 + fur * 0.22 + puff * 0.4);
  s.push(line([nb[0], nb[1], P.head.x, P.head.y], neckW, base));

  // head
  const hshape = HEAD_SHAPES[g.head.shape];
  const hrx = P.head.r * (hshape === "broad" ? 1.14 : hshape === "wedge" ? 0.94 : 1.02);
  const hry = P.head.r * (hshape === "broad" ? 0.96 : hshape === "wedge" ? 1.04 : 1.0);
  const hrot = P.head.ang;

  // ears (far first)
  for (const side of [-1, 1]) {
    const E = earPoly(P, g, side);
    s.push(poly(E.p, side < 0 ? farC : base));
    if (pat === "points") s.push(poly(E.p, dark, 0.5));
    s.push(poly(E.inner, hex(mixc(g.base, [234, 172, 178], 0.62)), side < 0 ? 0.45 : 0.8));
    if (g.ear.tuft > 0.3 || EAR_SHAPES[g.ear.shape] === "tufted") {
      const tk = EAR_SHAPES[g.ear.shape] === "tufted" ? Math.max(0.75, g.ear.tuft) : g.ear.tuft;
      for (let i = 0; i < 2; i++) {
        const k = 0.34 + i * 0.24;
        const bx = lerp(E.a[0], E.tip[0], k), by = lerp(E.a[1], E.tip[1], k);
        const tx = lerp(bx, E.b[0], 0.3) + (E.a[0] - E.b[0]) * 0.1 * tk;
        const ty = by + (E.tip[1] - E.a[1]) * 0.16 * tk;
        s.push(line([bx, by, tx, ty], Math.max(0.7, P.head.r * 0.07), light, side < 0 ? 0.45 : 0.8));
      }
    }
  }

  if (puff > 0 || fur > 0.5) {
    s.push(poly(furRing(P.head.x, P.head.y, hrx * 1.02, hry * 1.02, hrot, 13, 0.04 + fur * 0.08 + puff * 0.16, 2), base));
  }
  s.push(ell(P.head.x, P.head.y, hrx, hry, hrot, base));
  // cheeks
  // Cheeks sit out at the jawline so the slider actually moves the outline, but
  // the range is deliberately small: flush at 0, a soft jowl at 1 — no ruff.
  const ck = g.head.cheek;
  const c1 = P.hp(0.46, 0.38), c2 = P.hp(-0.48, 0.34);
  const cw = hrx * (0.48 + ck * 0.26), chh = hry * (0.32 + ck * 0.14);
  s.push(ell(c1[0], c1[1], cw, chh, hrot, base));
  s.push(ell(c2[0], c2[1], cw * 0.94, chh * 0.96, hrot, base));

  // face pattern
  if (pat === "points") {
    const m = P.hp(0.08, 0.3);
    s.push(ell(m[0], m[1], hrx * 0.52, hry * 0.48, hrot, dark, 0.7));
  } else if (pat === "tabby") {
    for (let i = 0; i < 3; i++) {
      const a = P.hp(-0.24 + i * 0.24, -0.72), b = P.hp(-0.18 + i * 0.2, -0.28);
      s.push(line([a[0], a[1], b[0], b[1]], hrx * 0.1, accent, 0.85 * g.patternStrength));
    }
  } else if (pat === "tuxedo" || pat === "bicolor") {
    const m = P.hp(0.1, 0.24);
    s.push(ell(m[0], m[1], hrx * 0.26, hry * 0.62, hrot, "#f6f3ee", 0.95));
  } else if (pat === "calico") {
    const m = P.hp(-0.42, -0.28);
    s.push(ell(m[0], m[1], hrx * 0.46, hry * 0.42, hrot, accent, 0.9));
  }

  // muzzle
  const mz = P.hp(0.1, 0.44);
  s.push(ell(mz[0], mz[1], hrx * 0.32, hry * 0.24, hrot, hex(shade(g.base, 0.3)), 0.9));
  const nose = P.hp(0.14, 0.3);
  s.push(ell(nose[0], nose[1], hrx * 0.1, hry * 0.085, hrot, hex(mixc(g.dark, [226, 148, 156], 0.55))));
  // mouth — philtrum down from the nose, then the two-arc cat "w"
  const mw = Math.max(1.1, hrx * 0.085), mCol = hex(g.dark);
  const chin = 0.62 + P.mouth * 0.2;
  // starts clear of the nose (its lower edge sits at ~0.385 head radii)
  const ph0 = P.hp(0.14, 0.46), ph1 = P.hp(0.14, chin);
  s.push(line([ph0[0], ph0[1], ph1[0], ph1[1]], mw, mCol, 0.9));
  const arcW = 0.24 + P.mouth * 0.06;
  for (const dir of [1, -1]) {
    const p = [];
    for (let i = 0; i <= 6; i++) {
      const u = i / 6, iu = 1 - u;
      // quadratic bezier: corner of the mouth swings out and back up
      const bu = iu * iu * 0.14 + 2 * iu * u * (0.14 + dir * arcW * 0.62) + u * u * (0.14 + dir * arcW);
      // corners end level with the start, never above it — an upswept pair reads
      // as a permanent smile
      const bv = iu * iu * chin + 2 * iu * u * (chin + 0.14 + P.mouth * 0.12) + u * u * (chin + 0.03);
      const q = P.hp(bu, bv);
      p.push(q[0], q[1]);
    }
    s.push(line(p, mw, mCol, 0.9));
  }
  if (P.mouth > 0.35) {
    const mo = P.hp(0.14, 0.56 + P.mouth * 0.1);
    s.push(ell(mo[0], mo[1], hrx * 0.19, hry * 0.17 * P.mouth, hrot, "#2b1a20"));
    const f1 = P.hp(0.3, 0.48), f2 = P.hp(0.24, 0.64);
    s.push(poly([f1[0], f1[1], f2[0], f2[1], f1[0] - hrx * 0.12, f1[1] + hry * 0.03], "#fffaf4", 0.95));
  }
  if (P.tongue > 0) {
    const tg = P.hp(0.14, 0.62 + P.tongue * 0.16);
    s.push(ell(tg[0], tg[1], hrx * 0.16, hry * 0.13 * P.tongue, hrot, "#e77b8e"));
  }
  // collar / accessory — sits at the throat, under the whiskers and face
  const collar = COLLARS[g.collar.type];
  if (collar !== "none") {
    const ux = nb[0] - P.head.x, uy = nb[1] - P.head.y;
    const ul = Math.hypot(ux, uy) || 1;
    const dx = ux / ul, dy = uy / ul;
    const r = P.head.r;
    // X and Y: where the head outline meets the body outline. The collar is that chord.
    const chord = headBodyChord(P, hrx, hry, hrot);
    const cCol = hex(g.collar.color);
    let X, Y;
    if (chord) {
      X = chord[0]; Y = chord[1];
    } else {
      // head clear of the body (airborne poses): fall back to the neck's own width
      const w = T.h * 0.55;
      X = [P.head.x + dx * r * 1.0 - dy * w, P.head.y + dy * r * 1.0 + dx * w];
      Y = [P.head.x + dx * r * 1.0 + dy * w, P.head.y + dy * r * 1.0 - dx * w];
    }
    if (Y[1] < X[1]) { const t2 = X; X = Y; Y = t2; }   // Y = lower end (throat side)
    const cdx = Y[0] - X[0], cdy = Y[1] - X[1];
    const clen = Math.hypot(cdx, cdy) || 1;
    const bnx = (-cdy / clen), bny = (cdx / clen);
    const bt = Math.max(0.7, r * 0.085);
    if (collar === "bandana") {
      const mx = (X[0] + Y[0]) * 0.5, my = (X[1] + Y[1]) * 0.5;
      s.push(poly([X[0], X[1], Y[0], Y[1], mx + dx * r * 0.1, my + clen * 0.95], cCol, 0.96));
    }
    s.push(poly([
      X[0] + bnx * bt, X[1] + bny * bt,
      Y[0] + bnx * bt, Y[1] + bny * bt,
      Y[0] - bnx * bt, Y[1] - bny * bt,
      X[0] - bnx * bt, X[1] - bny * bt,
    ], collar === "bandana" ? hex(shade(g.collar.color, -0.28)) : cCol));
    if (collar === "bell") {
      const blx = Y[0] - (cdx / clen) * r * 0.12, bly = Y[1] - (cdy / clen) * r * 0.12 + r * 0.14;
      s.push(ell(blx, bly, r * 0.14, r * 0.14, 0, "#f0c14b"));
      s.push(ell(blx, bly + r * 0.05, r * 0.05, r * 0.038, 0, "#8a6a12"));
    }
  }
  // whiskers — three each side of the muzzle. Endpoints sit on a circle of radius
  // wl around each root, so every whisker is exactly the same length.
  const wl = 0.4 + g.whisker * 0.55;
  const fan = [-0.34, 0, 0.34];
  for (let i = 0; i < 3; i++) {
    const ru = 0.38 + i * 0.06;
    const ex = Math.cos(fan[i]) * wl, ey = Math.sin(fan[i]) * wl;
    const o1 = P.hp(0.24, ru), t1 = P.hp(0.24 + ex, ru + ey);
    s.push(line([o1[0], o1[1], t1[0], t1[1]], Math.max(0.55, P.head.r * 0.045), "#f6efe4", 0.5));
    const o2 = P.hp(-0.02, ru), t2 = P.hp(-0.02 - ex, ru + ey);
    s.push(line([o2[0], o2[1], t2[0], t2[1]], Math.max(0.5, P.head.r * 0.04), "#f6efe4", 0.28));
  }

  // eyes
  eyeShapes(P, g, -1, s);
  eyeShapes(P, g, 1, s);
  // brow for angry
  if (mood === "angry") {
    for (const side of [1, -1]) {
      const a = P.hp(side > 0 ? 0.14 : -0.5, -0.32), b = P.hp(side > 0 ? 0.5 : -0.14, -0.2);
      s.push(line([a[0], a[1], b[0], b[1]], Math.max(1, hrx * 0.09), hex(g.dark), 0.85));
    }
  }

  return s;
}

function pushLeg(s, P, g, l, col, far, cap) {
  const w = P.d.leg * (0.12 + g.body.build * 0.035) * (far ? 0.9 : 1) * (1 + g.body.fur * 0.12 + P.puff * 0.22);
  const pat = PATTERNS[g.pattern];
  const c = l.chain;
  // one limb, thick at the haunch and tapering to the ankle, with a rounded
  // cap where it meets the torso so the join reads as a shoulder/haunch
  s.push(ell(c[0], c[1], w * 1.72, w * 1.72, 0, cap === undefined ? col : cap));
  s.push(poly(strip(c, w * 1.6, w * 0.44), col));
  const paw = P.d.leg * 0.055 + w * 0.46;
  s.push(ell(c[6], c[7], paw * 1.5, paw, 0, col));
  let sock = null;
  if (pat === "tuxedo") sock = [246, 243, 238];
  else if (pat === "points") sock = g.dark;
  if (sock) {
    const sc = hex(far ? mixc(sock, [18, 16, 24], 0.42) : sock);
    s.push(poly(strip([c[4], c[5], c[6], c[7]], w * 0.58, w * 0.46), sc));
    s.push(ell(c[6], c[7], paw * 1.5, paw, 0, sc));
  }
}


/* ------------------------------------------------------------- bounds ---- */
/* Silhouette bbox in cat units. Never hardcode fit constants against it —
   a long tail can make a cat 1.6x wider than its body. */
export function bounds(g, action, mood, t) {
  return boundsOfShapes(buildShapes(g, action, mood, t));
}

export function boundsOfShapes(shapes) {
  let x0 = 1e9, y0 = 1e9, x1 = -1e9, y1 = -1e9;
  for (const sh of shapes) {
    if (sh.k === "e") {
      const r = Math.max(sh.rx, sh.ry);
      if (sh.x - r < x0) x0 = sh.x - r;
      if (sh.x + r > x1) x1 = sh.x + r;
      if (sh.y - r < y0) y0 = sh.y - r;
      if (sh.y + r > y1) y1 = sh.y + r;
    } else {
      const pad = sh.k === "l" ? sh.w * 0.5 : 0;
      for (let i = 0; i < sh.p.length; i += 2) {
        if (sh.p[i] - pad < x0) x0 = sh.p[i] - pad;
        if (sh.p[i] + pad > x1) x1 = sh.p[i] + pad;
        if (sh.p[i + 1] - pad < y0) y0 = sh.p[i + 1] - pad;
        if (sh.p[i + 1] + pad > y1) y1 = sh.p[i + 1] + pad;
      }
    }
  }
  return { minX: x0, minY: y0, maxX: x1, maxY: y1, w: x1 - x0, h: y1 - y0, cx: (x0 + x1) / 2 };
}

/* Union bbox across actions and phases — use this to pick ONE scale for a whole
   animation or spritesheet, so the cat does not resize between frames. */
export function boundsOver(g, actions, mood, frames) {
  let b = null;
  for (const a of actions) {
    for (let f = 0; f < frames; f++) {
      const c = bounds(g, a, mood, f / frames);
      if (!b) { b = c; continue; }
      b.minX = Math.min(b.minX, c.minX); b.minY = Math.min(b.minY, c.minY);
      b.maxX = Math.max(b.maxX, c.maxX); b.maxY = Math.max(b.maxY, c.maxY);
    }
  }
  b.w = b.maxX - b.minX; b.h = b.maxY - b.minY; b.cx = (b.minX + b.maxX) / 2;
  return b;
}

/* Scale + origin that fits the whole silhouette into boxW x boxH, bottom-aligned
   and horizontally centred on the bbox (not on the feet). maxScale caps zoom. */
export function fitBox(g, actions, mood, frames, boxW, boxH, margin, maxScale) {
  const b = boundsOver(g, actions, mood, frames);
  const m = margin === undefined ? 0.92 : margin;
  let scale = Math.min((boxW * m) / b.w, (boxH * m) / b.h);
  if (maxScale !== undefined) scale = Math.min(scale, maxScale);
  return {
    scale, bounds: b,
    originX: boxW / 2 - b.cx * scale,
    originY: boxH - (boxH - b.h * scale) / 2 - b.maxY * scale,
  };
}

/* -------------------------------------------------------- canvas draw ---- */
export function drawShapes(ctx, shapes) {
  for (const sh of shapes) {
    ctx.globalAlpha = sh.a;
    if (sh.k === "e") {
      ctx.beginPath();
      ctx.ellipse(sh.x, sh.y, Math.max(0.01, sh.rx), Math.max(0.01, sh.ry), sh.rot, 0, TAU);
      ctx.fillStyle = sh.f; ctx.fill();
    } else if (sh.k === "p") {
      ctx.beginPath();
      ctx.moveTo(sh.p[0], sh.p[1]);
      for (let i = 2; i < sh.p.length; i += 2) ctx.lineTo(sh.p[i], sh.p[i + 1]);
      ctx.closePath();
      ctx.fillStyle = sh.f; ctx.fill();
    } else {
      ctx.beginPath();
      ctx.moveTo(sh.p[0], sh.p[1]);
      for (let i = 2; i < sh.p.length; i += 2) ctx.lineTo(sh.p[i], sh.p[i + 1]);
      ctx.strokeStyle = sh.f; ctx.lineWidth = Math.max(0.4, sh.w);
      ctx.lineJoin = "round"; ctx.lineCap = "round"; ctx.stroke();
    }
  }
  ctx.globalAlpha = 1;
}

/* Draw a cat into ctx at (x,y) baseline, `scale` px per cat unit. */
export function drawCat(ctx, g, action, mood, t, x, y, scale, flip, overrides) {
  ctx.save();
  ctx.translate(x, y);
  ctx.scale(flip ? -scale : scale, scale);
  drawShapes(ctx, buildShapes(g, action, mood, t, overrides));
  ctx.restore();
}

export const helpers = { hex, hsl, shade, mixc, clamp, lerp };
