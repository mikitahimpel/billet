// Every food the recipes use, as the parts its USDZ ships (`Kitchen_food-<food>.usdz`):
// - `whole`: the raw food; `top` its stalk or leaves, which come off at the first cut;
// - `piece0`...: the pieces the knife's three cuts make, in place, so together they are `whole`;
// - looks of their own where cooking changes the shape: `cracked`, `fried`, `pancake`, ...
// Cooking a cut food only browns it, which the app does with a tint.
// Units as kit.js (1 = 10 cm of the room); x across the board, -y toward the player, z up.
import { surface, lathe, hex, mix, smooth, fbm, TAU, clay, setMaterial, subdivide } from "./kit.js";
import { slab, tube, capped, leafShape } from "./shapes.js";
import { sectionBody, cutsAt, pieces } from "./body.js";

const leaf = hex(0x6f8a4e);
const leafDeep = hex(0x4f6a36);
const leafLight = hex(0x93a86a);
const chocolate = hex(0x5a3426);

export function finish(ob, { levels = 1 } = {}) {
  setMaterial(ob, clay());
  if (levels > 0) subdivide(ob, levels);
  return ob.name;
}

const spow = (x, p) => Math.sign(x) * Math.pow(Math.abs(x), p);

// A cut food: its body, where the knife cuts it, and what comes off the top.
function cutFood(prefix, body, fractions, top) {
  const parts = [
    { name: "whole", objects: [finish(sectionBody(`${prefix}_whole`, body))], tris: 1000 },
  ];
  if (top) parts.push({ name: "top", objects: top.map((ob) => finish(ob)), tris: 260 });
  const cuts = cutsAt(body.x0, body.x1, fractions);
  pieces(prefix, body, cuts).forEach((ob, i) => {
    parts.push({ name: `piece${i}`, objects: [finish(ob)], tris: 420 });
  });
  return parts;
}

// Leaves round an axis: a calyx (tomato, strawberry) on the stalk end.
function calyx(prefix, at, { scale = 1, axis = "z", count = 5 } = {}) {
  const obs = [];
  for (let i = 0; i < count; i++) {
    const shape = leafShape({
      length: 0.16 * scale,
      width: 0.04 * scale,
      droop: -0.05 * scale,
      thick: 0.014 * scale,
    });
    const ob = surface(`${prefix}_leaf${i}`, {
      rings: 10,
      segs: 8,
      shape,
      paint: (p, u, v) => mix(leafDeep, leaf, v),
    });
    ob.location = at;
    const spin = (i * TAU) / count + 0.3;
    if (axis === "x") ob.rotation_mode = "YXZ";
    ob.rotation_euler = axis === "z" ? [0, 0, spin] : [spin, Math.PI / 2, 0];
    obs.push(ob);
  }
  const stem = lathe(`${prefix}_stem`, {
    profile: [
      [0, 0],
      [0.014 * scale, 0],
      [0.012 * scale, 0.05 * scale],
      [0.016 * scale, 0.062 * scale],
      [0, 0.066 * scale],
    ],
    segs: 10,
    paint: () => leafDeep,
  });
  stem.location = at;
  stem.rotation_euler = axis === "z" ? [0.25, 0, 0] : [0, -Math.PI / 2 + 0.2, 0];
  obs.push(stem);
  return obs;
}

// MARK: Tomato

function tomatoBody() {
  const R = 0.21;
  const H = 0.175;
  const red = hex(0xe04f3a);
  const deep = hex(0xb8322a);
  const shoulder = hex(0xee7a44);
  const skin = hex(0xd8432f);
  const flesh = hex(0xf0705a);
  const gel = hex(0xf6a77a);
  const seed = hex(0xf7d27a);
  const core = hex(0xf49a80);
  return {
    x0: -R,
    x1: R,
    rings: 36,
    segs: 40,
    section: (x, a) => {
      const s = Math.sqrt(Math.max(1 - (x / R) ** 2, 0));
      let y = Math.cos(a) * R * s;
      let z = H + Math.sin(a) * H * s;
      const lobes = 1 + 0.045 * Math.cos(5 * Math.atan2(y, x) + 0.4) * s;
      y *= lobes;
      const flat = Math.hypot(x, y);
      z -= 0.04 * Math.exp(-(flat * flat) / 0.004) * smooth(H, 2 * H, z);
      return [y, Math.max(z, 0.012)];
    },
    paint: (p) => {
      const v = p[2] / (2 * H);
      const mott = fbm(p, 9);
      let c = mix(deep, red, smooth(0.05, 0.55, v));
      c = mix(c, shoulder, smooth(0.62, 0.9, v) * 0.55 * mott);
      return mix(
        c,
        hex(0xa7a04a),
        smooth(0.95, 1, v) * smooth(0.06, 0, Math.hypot(p[0], p[1])) * 0.6,
      );
    },
    inside: (p, r, a) => {
      if (r > 0.9) return mix(skin, hex(0xc23426), fbm(p, 12) * 0.4);
      const wall = Math.abs(Math.sin(a * 1.5 + 0.3)) < 0.2;
      if (r > 0.76 || wall) return flesh;
      if (r < 0.24) return core;
      const s = fbm([p[1] * 30, p[2] * 30, p[0]], 1, 1);
      return s > 0.7 && r > 0.36 && r < 0.66 ? seed : gel;
    },
  };
}

export function tomato(prefix) {
  return cutFood(prefix, tomatoBody(), [0.3, 0.5, 0.7], calyx(`${prefix}_top`, [0, 0, 0.31]));
}

// MARK: Cucumber

export function cucumber(prefix) {
  const L = 0.4;
  const R = 0.1;
  const dark = hex(0x4c7638);
  const mid = hex(0x5f8a46);
  const stripe = hex(0x8fb46a);
  const body = {
    x0: -L,
    x1: L,
    rings: 48,
    segs: 32,
    section: (x, a) => {
      const k = capped((x + L) / (2 * L), 3.2);
      const r = R * k * (1 + 0.025 * Math.cos(6 * a)) * (1 - 0.08 * ((x + L) / (2 * L)));
      return [Math.cos(a) * r, R + 0.01 * (x / L) ** 2 + Math.sin(a) * r];
    },
    paint: (p, u, v) => {
      let c = mix(dark, mid, smooth(0.3, 0.7, fbm([p[0] * 0.6, p[1], p[2]], 8)));
      const lines = Math.abs(Math.sin(Math.atan2(p[2] - R, p[1]) * 5 + p[0] * 2));
      c = mix(c, stripe, smooth(0.85, 1, lines) * 0.5);
      if (fbm(p, 40) > 0.72) c = mix(c, hex(0xc8dca0), 0.6);
      return mix(c, hex(0xb9b26a), smooth(0.96, 1, v) * 0.6);
    },
    inside: (p, r, a) => {
      if (r > 0.93) return dark;
      if (r > 0.82) return hex(0xa9c886);
      if (r < 0.5) {
        const seedLine = Math.abs(Math.sin(a * 1.5)) < 0.12 && r > 0.18 && r < 0.42;
        return seedLine ? hex(0xf2f0d0) : hex(0xd8e8b0);
      }
      return hex(0xc6df9a);
    },
  };
  return cutFood(prefix, body, [0.24, 0.5, 0.76]);
}

// MARK: Carrot

function carrotGreens(prefix, at) {
  const obs = [];
  for (let i = 0; i < 4; i++) {
    const t = i / 3 - 0.5;
    const stalk = tube(`${prefix}_stalk${i}`, {
      x0: 0,
      x1: 0.26 + 0.05 * Math.cos(i * 2),
      rings: 10,
      segs: 8,
      radius: (v) => [0.014 * (1 - 0.6 * v), 0.014 * (1 - 0.6 * v)],
      bend: (v) => [0, 0.05 * v * v],
      paint: (p, u, v) => mix(leafDeep, leafLight, v),
    });
    stalk.location = at;
    stalk.rotation_euler = [0, -0.25 - 0.15 * Math.abs(t), t * 1.1];
    obs.push(stalk);
  }
  return obs;
}

export function carrot(prefix) {
  const L = 0.32;
  const R = 0.105;
  const orange = hex(0xf08a3c);
  const deep = hex(0xd86a24);
  const body = {
    x0: -L,
    x1: L,
    rings: 44,
    segs: 28,
    section: (x, a) => {
      const t = (x + L) / (2 * L);
      const r =
        R *
        Math.pow(Math.min(t * 1.02, 1), 0.75) *
        capped(t, 6) *
        (1 + 0.03 * Math.sin(a * 3 + t * 9));
      return [Math.cos(a) * r, R + Math.sin(a) * r - 0.02 * (1 - t)];
    },
    paint: (p, u, v) => {
      const groove = smooth(0.82, 1, Math.abs(Math.sin(p[0] * 34 + fbm(p, 4) * 3)));
      let c = mix(orange, deep, groove * 0.6 + fbm(p, 10) * 0.2);
      return mix(c, hex(0x9aa04a), smooth(0.97, 1, v) * 0.7);
    },
    inside: (p, r) => {
      if (r > 0.92) return deep;
      if (r < 0.42) return hex(0xf7b060);
      return mix(hex(0xf59a48), orange, smooth(0.42, 0.9, r));
    },
  };
  return cutFood(prefix, body, [0.3, 0.52, 0.74], carrotGreens(`${prefix}_top`, [L - 0.01, 0, R]));
}

// MARK: Potato

export function potato(prefix) {
  const A = 0.27;
  const B = 0.19;
  const H = 0.15;
  const skinA = hex(0xc99a62);
  const skinB = hex(0xa97a48);
  const body = {
    x0: -A,
    x1: A,
    rings: 36,
    segs: 36,
    section: (x, a) => {
      const s = Math.sqrt(Math.max(1 - (x / A) ** 2, 0));
      const lump = 1 + 0.06 * (fbm([x * 4, Math.cos(a), Math.sin(a)], 1.4) - 0.5) * s;
      return [Math.cos(a) * B * s * lump, H + Math.sin(a) * H * s * lump];
    },
    paint: (p) => {
      let c = mix(skinA, skinB, fbm(p, 7) * 0.8);
      if (fbm(p, 26) > 0.74) c = mix(c, hex(0x7a5232), 0.7);
      return c;
    },
    inside: (p, r) => {
      if (r > 0.94) return skinB;
      return mix(hex(0xf6e7b8), hex(0xeed59a), smooth(0.3, 0.9, r) * 0.6 + fbm(p, 20) * 0.15);
    },
  };
  return cutFood(prefix, body, [0.28, 0.5, 0.72]);
}

// MARK: Strawberry

export function strawberry(prefix) {
  const x0 = -0.13;
  const x1 = 0.16;
  const R = 0.12;
  const red = hex(0xe5484d);
  const deep = hex(0xb82a34);
  const body = {
    x0,
    x1,
    rings: 36,
    segs: 36,
    section: (x, a) => {
      const t = (x - x0) / (x1 - x0);
      const r =
        R * Math.pow(Math.max(1 - Math.pow(t, 2.2), 0), 0.62) * Math.pow(smooth(0, 0.18, t), 0.35);
      return [Math.cos(a) * r, R * 0.92 + Math.sin(a) * r];
    },
    paint: (p, u, v) => {
      let c = mix(deep, red, smooth(0.0, 0.5, p[2] / (2 * R) + 0.2) * (0.8 + 0.2 * fbm(p, 9)));
      const cell = (p[0] * 26) % 1;
      const ring =
        ((Math.atan2(p[2] - R, p[1]) / TAU) * 14 + (Math.floor(p[0] * 26) % 2) * 0.5) % 1;
      if (
        Math.abs(cell) > 0.35 &&
        Math.abs(cell) < 0.65 &&
        Math.abs(ring) > 0.38 &&
        Math.abs(ring) < 0.62 &&
        v > 0.08
      ) {
        c = hex(0xf7d27a);
      }
      return mix(c, hex(0xf2e2a0), smooth(0.93, 1, v) * 0.5);
    },
    inside: (p, r) => {
      if (r > 0.9) return red;
      if (r < 0.32) return hex(0xfbe0d8);
      return mix(hex(0xf59a9a), hex(0xe8505a), smooth(0.4, 0.9, r));
    },
  };
  return cutFood(
    prefix,
    body,
    [0.3, 0.52, 0.74],
    calyx(`${prefix}_top`, [x0 + 0.01, 0, R * 0.92], { scale: 0.85, axis: "x" }),
  );
}

// MARK: Banana

export function banana(prefix) {
  const L = 0.42;
  const R = 0.095;
  const yellow = hex(0xf2d45c);
  const green = hex(0xa8b84a);
  const speck = hex(0x7a5a2a);
  const bend = (x) => 0.2 * (x / L) ** 2;
  const body = {
    x0: -L,
    x1: L,
    rings: 48,
    segs: 30,
    section: (x, a) => {
      const t = (x + L) / (2 * L);
      const k = capped(t, 2.4) * (1 - 0.15 * Math.abs(t - 0.5));
      const r = R * k * (1 + 0.07 * Math.cos(5 * a));
      return [Math.cos(a) * r, R * 0.95 + bend(x) + Math.sin(a) * r];
    },
    paint: (p, u, v) => {
      let c = mix(yellow, green, smooth(0.86, 1, v) * 0.8 + smooth(0.08, 0, v) * 0.3);
      if (fbm(p, 30) > 0.7) c = mix(c, speck, 0.6);
      if (v > 0.985 || v < 0.015) c = hex(0x4a3a22);
      return c;
    },
    inside: (p, r) => {
      if (r > 0.9) return hex(0xebd48a);
      if (r < 0.18) return hex(0xe8d8a0);
      return hex(0xf7ebc0);
    },
  };
  return cutFood(prefix, body, [0.28, 0.5, 0.72]);
}

// MARK: Cheese

export function cheese(prefix) {
  const x0 = -0.24;
  const x1 = 0.26;
  const W = 0.2;
  const H = 0.12;
  const gold = hex(0xf2c94c);
  const rind = hex(0xe0ae34);
  const hole = hex(0xd8a42e);
  const holes = [
    [-0.1, 0.05, 0.03],
    [0.06, -0.04, 0.025],
    [-0.02, 0.09, 0.02],
    [0.14, 0.0, 0.018],
    [-0.16, -0.08, 0.026],
  ];
  const body = {
    x0,
    x1,
    rings: 40,
    segs: 36,
    section: (x, a) => {
      const t = (x - x0) / (x1 - x0);
      const w =
        W * (1 - t * 0.92) * Math.pow(smooth(0, 0.04, t), 0.5) * Math.pow(smooth(1, 0.97, t), 0.3);
      const h = H * Math.pow(smooth(0, 0.04, t), 0.5) * Math.pow(smooth(1, 0.97, t), 0.3);
      const c = Math.cos(a);
      const s = Math.sin(a);
      return [w * spow(c, 2 / 7), H + h * spow(s, 2 / 7)];
    },
    paint: (p) => {
      let c = mix(gold, rind, smooth(-0.2, -0.24, p[0]) + fbm(p, 12) * 0.15);
      for (const [hx, hy, hr] of holes) {
        if (Math.hypot(p[0] - hx, p[1] - hy) < hr && p[2] > 2 * H - 0.02) c = hole;
      }
      return c;
    },
    inside: (p, r) => {
      const pit = fbm([p[0] * 3, p[1] * 3, p[2] * 3], 6);
      return pit > 0.7 ? hole : mix(hex(0xf7d870), gold, r * 0.6);
    },
  };
  return cutFood(prefix, body, [0.26, 0.48, 0.7]);
}

// MARK: Bread

const loafOutline = (w, h) => (a) => {
  const c = Math.cos(a);
  const s = Math.sin(a);
  if (s >= 0) return [w * 1.2 * spow(c, 2 / 2.2), h * (0.15 + 0.85 * spow(s, 2 / 2.2))];
  return [w * (1 + 0.2 * Math.pow(1 + s, 3)) * spow(c, 2 / 8), h * (0.15 + 1.15 * spow(s, 2 / 8))];
};

function breadPaint({ toast = 0, burnt = 0, w = 0.17, h = 0.19, at = [0, 0, 0] }) {
  const crust = hex(0xc98a4a);
  const crumb = hex(0xf3ddb0);
  const golden = hex(0xdc9a4c);
  const deepCrust = hex(0x9a5a2a);
  const char = hex(0x2a1c14);
  const ash = hex(0x5a3a26);
  return { crust, crumb, golden, deepCrust, char, ash, w, h, at, toast, burnt };
}

function toastSlice(name, at, { toast = 0, burnt = 0 }) {
  const k = breadPaint({ toast, burnt });
  const { w, h } = k;
  return slab(name, {
    outline: loafOutline(w, h),
    thickness: 0.05,
    segs: 56,
    capRings: 9,
    rimRings: 6,
    at,
    paint: (p, u, v) => {
      const lx = (p[0] - at[0]) / w;
      const ly = (p[1] - at[1]) / h;
      const ring = v * 24;
      const onFace = ring < 8 || ring > 16;
      const o = loafOutline(w, h)(Math.atan2(ly * h, lx * w));
      const edge = Math.hypot(lx * w, ly * h) / Math.hypot(o[0], o[1]);
      const holes = fbm([lx * 6, ly * 6, 0.3], 1.6, 3);
      let c;
      if (!onFace || edge > 0.88) {
        c = mix(k.crust, k.deepCrust, 0.45 + 0.4 * toast);
      } else {
        c = mix(k.crumb, hex(0xd9b27a), smooth(0.58, 0.72, holes) * 0.7);
        const heat = toast * (0.7 + 0.3 * smooth(0.4, 0.95, edge)) * (0.85 + 0.4 * fbm(p, 14));
        c = mix(c, k.golden, heat);
      }
      c = mix(c, k.char, Math.min(burnt * (0.75 + 0.35 * fbm(p, 10)), 1));
      return mix(c, k.ash, burnt * smooth(0.6, 0.8, fbm(p, 22)) * 0.4);
    },
  });
}

export function toast(prefix, at = [0, 0, 0], { burnt = 0, name = "toast" } = {}) {
  return finish(toastSlice(`${prefix}_${name}`, at, { toast: 1, burnt }));
}

export function bread(prefix) {
  const L = 0.27;
  const w = 0.15;
  const h = 0.13;
  const k = breadPaint({});
  const outline = loafOutline(w, h);
  const body = {
    x0: -L,
    x1: L,
    rings: 44,
    segs: 44,
    section: (x, a) => {
      const t = (x + L) / (2 * L);
      const e = capped(t, 7);
      const [y, z] = outline(a);
      return [y * e, h + z * e];
    },
    paint: (p) => {
      const up = smooth(0.12, 0.26, p[2]);
      let c = mix(k.crust, hex(0xa8642e), up * 0.8);
      const score = Math.abs(Math.sin((p[0] * 4.2 + p[1] * 2.2) * Math.PI));
      if (up > 0.6 && score < 0.16 && Math.abs(p[0]) < 0.2) c = mix(hex(0xf0dcb4), k.crust, 0.25);
      return mix(c, hex(0x8a4a20), fbm(p, 10) * 0.25);
    },
    inside: (p, r) => {
      if (r > 0.9) return mix(k.crust, k.deepCrust, 0.4);
      const holes = fbm([p[1] * 6, p[2] * 6, p[0]], 1.6, 3);
      return mix(k.crumb, hex(0xd9b27a), smooth(0.58, 0.72, holes) * 0.7);
    },
  };
  const parts = cutFood(prefix, body, [0.25, 0.5, 0.75]);
  parts.push({ name: "toast", objects: [toast(prefix)], tris: 500 });
  parts.push({
    name: "toastBurnt",
    objects: [toast(prefix, [0, 0, 0], { burnt: 1, name: "toastBurnt" })],
    tris: 500,
  });
  return parts;
}

// MARK: Egg

function eggShell(name, at) {
  const shell = hex(0xf6e7d0);
  const freckle = hex(0xe0c29c);
  const profile = [];
  for (let i = 0; i <= 20; i++) {
    const t = i / 20;
    const z = (0.31 * (1 - Math.cos(Math.PI * t))) / 2;
    const r = 0.12 * Math.pow(Math.sin(Math.PI * t), 0.9) * (1 + 0.12 * (0.5 - t));
    profile.push([r, z]);
  }
  const ob = lathe(name, {
    profile,
    segs: 32,
    at: [0, 0, -0.155],
    paint: (p) => mix(shell, freckle, smooth(0.6, 0.8, fbm(p, 18)) * 0.6),
  });
  ob.location = [at[0], at[1], at[2] + 0.118];
  ob.rotation_euler = [0, Math.PI / 2 - 0.12, 0.5];
  return ob;
}

function eggOnPan(prefix, name, { fried = 0, burnt = 0 }) {
  const white = hex(0xfcf8ee);
  const raw = hex(0xf2efe4);
  const lace = hex(0xe0a75a);
  const lacedeep = hex(0xb8742e);
  const char = hex(0x3a2618);
  const R = 0.27;
  const outline = (a) => {
    const r =
      R *
      (1 + 0.1 * Math.sin(3 * a + 0.5) + 0.06 * Math.sin(7 * a + 1.3) + 0.03 * Math.sin(13 * a));
    return [Math.cos(a) * r, Math.sin(a) * r * 0.92];
  };
  const whiteOb = slab(`${prefix}_${name}White`, {
    outline,
    thickness: fried ? 0.035 : 0.03,
    segs: 64,
    capRings: 10,
    rimRings: 5,
    lift: (x, y, k) => k * 0.02 * Math.max(0, 1 - Math.hypot(x, y) / (R * 0.7)),
    paint: (p) => {
      const a = Math.atan2(p[1], p[0]);
      const o = outline(a);
      const edge = Math.hypot(p[0], p[1]) / Math.hypot(o[0], o[1]);
      if (!fried) return mix(raw, hex(0xe6ead8), smooth(0.4, 1, edge) * 0.5);
      const crisp = smooth(0.72, 0.98, edge) * (0.6 + 0.5 * fbm(p, 16));
      let c = mix(white, lace, crisp);
      c = mix(c, lacedeep, smooth(0.9, 1.0, edge) * 0.7);
      return mix(c, char, burnt * (0.55 + 0.45 * smooth(0.3, 0.9, edge)));
    },
  });
  const yolkCol = burnt > 0.5 ? hex(0x9a6a2a) : hex(0xf7b02a);
  const yolk = surface(`${prefix}_${name}Yolk`, {
    rings: 16,
    segs: 28,
    shape: (u, v) => {
      const a = u * TAU;
      const r = 0.095 * Math.sin(Math.PI * v);
      const z = (0.075 * (1 - Math.cos(Math.PI * v))) / 2;
      return [0.03 + Math.cos(a) * r, -0.02 + Math.sin(a) * r, 0.03 + z];
    },
    paint: (p, u, v) => mix(yolkCol, hex(0xfbd35a), smooth(0.5, 1, v) * 0.5),
  });
  return [finish(whiteOb), finish(yolk)];
}

export function egg(prefix) {
  return [
    { name: "whole", objects: [finish(eggShell(`${prefix}_whole`, [0, 0, 0]))], tris: 600 },
    { name: "cracked", objects: eggOnPan(prefix, "cracked", {}), tris: 700 },
    { name: "fried", objects: eggOnPan(prefix, "fried", { fried: 1 }), tris: 800 },
    {
      name: "friedBurnt",
      objects: eggOnPan(prefix, "friedBurnt", { fried: 1, burnt: 1 }),
      tris: 800,
    },
  ];
}

// MARK: Fish

export function fish(prefix) {
  const L = 0.36;
  const back = hex(0x7f98ab);
  const side = hex(0x9fb4c4);
  const belly = hex(0xe4ecf0);
  // Lying on its side, flat to the board: its back toward +y, its head toward +x.
  const body = tube(`${prefix}_wholeBody`, {
    x0: -L,
    x1: L,
    rings: 40,
    segs: 28,
    radius: (v) => {
      const k =
        Math.pow(Math.sin(Math.PI * Math.min(v * 1.08, 1)), 0.7) * (1 - 0.35 * Math.pow(1 - v, 3));
      return [0.07 * k, 0.12 * k];
    },
    at: [0, 0, 0.07],
    paint: (p) => {
      const up = p[1] / 0.12;
      let c = mix(belly, side, smooth(-0.7, 0.0, up));
      c = mix(c, back, smooth(0.3, 0.9, up));
      if (fbm(p, 24) > 0.7 && up > -0.2) c = mix(c, hex(0x5a6e7e), 0.5);
      const eye = Math.hypot(p[0] - 0.25, p[1] - 0.02);
      if (eye < 0.03 && p[2] > 0.1) c = eye < 0.018 ? hex(0x1e2226) : hex(0xf4f4f0);
      if (Math.abs(p[0] - 0.17) < 0.008 && p[2] > 0.09) c = mix(c, hex(0x5a6e7e), 0.6);
      return c;
    },
  });
  const tail = slab(`${prefix}_wholeTail`, {
    outline: (a) => {
      const c = Math.cos(a);
      const s = Math.sin(a);
      const fork = 1 - 0.45 * Math.pow(Math.max(-c, 0), 3) * (1 - Math.abs(s));
      return [-L - 0.06 + c * 0.1 * fork, s * 0.14 * (0.7 + 0.3 * Math.max(-c, 0))];
    },
    thickness: 0.02,
    segs: 40,
    capRings: 6,
    rimRings: 4,
    at: [0, 0, 0.06],
    paint: () => side,
  });
  const fin = slab(`${prefix}_wholeFin`, {
    outline: (a) => [0.0 + Math.cos(a) * 0.09, 0.12 + Math.max(Math.sin(a), -0.3) * 0.06],
    thickness: 0.014,
    segs: 24,
    capRings: 5,
    rimRings: 4,
    at: [0, 0, 0.065],
    paint: () => back,
  });
  return [
    { name: "whole", objects: [finish(body), finish(tail), finish(fin)], tris: 1000 },
    { name: "fillet", objects: [fillet(prefix, "fillet", 0)], tris: 600 },
    { name: "filletBurnt", objects: [fillet(prefix, "filletBurnt", 1)], tris: 600 },
  ];
}

function fillet(prefix, name, burnt) {
  const flesh = hex(0xeab084);
  const sear = hex(0xc47a44);
  const grill = hex(0x6a3a20);
  const char = hex(0x2a1c14);
  const outline = (a) => {
    const c = Math.cos(a);
    const s = Math.sin(a);
    const taper = 1 - 0.35 * smooth(0, 1, -c);
    return [c * 0.32, s * 0.13 * taper];
  };
  const ob = slab(`${prefix}_${name}`, {
    outline,
    thickness: 0.07,
    segs: 48,
    capRings: 8,
    rimRings: 6,
    lift: (x, y, k) => k * 0.025 * Math.max(0, 1 - Math.hypot(x / 0.32, y / 0.13)),
    paint: (p) => {
      let c = mix(flesh, sear, 0.4 + 0.3 * fbm(p, 10));
      const flake = Math.abs(Math.sin((p[0] * 0.8 + Math.abs(p[1]) * 0.6) * 40));
      c = mix(c, hex(0xf6d2b0), smooth(0.9, 1, flake) * 0.4);
      const bar = Math.abs(Math.sin((p[0] + p[1] * 0.8) * 30));
      if (p[2] > 0.06 && bar < 0.2) c = grill;
      return mix(c, char, burnt * (0.7 + 0.3 * fbm(p, 12)));
    },
  });
  return finish(ob);
}

// MARK: Batter and dough

// A round top surface: batter in the bowl, at the bowl's fill height (the bowl is a tool).
function disc(name, { radius, thickness, wobble = 0, lift, paint, at = [0, 0, 0], segs = 48 }) {
  return slab(name, {
    outline: (a) => {
      const r = radius * (1 + wobble * (Math.sin(3 * a + 0.7) * 0.6 + Math.sin(7 * a + 2) * 0.4));
      return [Math.cos(a) * r, Math.sin(a) * r];
    },
    thickness,
    segs,
    capRings: 10,
    rimRings: 4,
    lift,
    paint,
    at,
  });
}

export function batter(prefix) {
  const cream = hex(0xf4e2b0);
  const pale = hex(0xf7eac4);
  const flour = hex(0xfbf3dc);
  const golden = hex(0xdb9e52);
  const deep = hex(0xb8743a);
  const char = hex(0x2e2016);
  // In the bowl: the surface sits at its fill line, 0.245 up.
  const fill = 0.235;
  const lumpy = disc(`${prefix}_lumpy`, {
    radius: 0.36,
    thickness: 0.02,
    at: [0, 0, fill],
    lift: (x, y, k) => k * 0.03 * Math.pow(Math.max(0, fbm([x * 4, y * 4, 1], 1.5) - 0.45), 1.2),
    paint: (p) => mix(cream, flour, smooth(0.5, 0.65, fbm([p[0] * 4, p[1] * 4, 1], 1.5))),
  });
  const smoothTop = disc(`${prefix}_smooth`, {
    radius: 0.37,
    thickness: 0.02,
    at: [0, 0, fill],
    paint: (p) => {
      const r = Math.hypot(p[0], p[1]);
      const swirl = Math.sin(Math.atan2(p[1], p[0]) * 2 + r * 30);
      return mix(pale, hex(0xead6a0), smooth(0.7, 1, swirl) * 0.5 * smooth(0.05, 0.25, r));
    },
  });
  const pour = disc(`${prefix}_pour`, {
    radius: 0.24,
    thickness: 0.025,
    wobble: 0.05,
    paint: (p) => mix(pale, cream, fbm(p, 8) * 0.4),
  });
  const cake = (name, burnt) => {
    const k = (p) => {
      let c = mix(hex(0xf0cc88), golden, smooth(0.2, 0.3, p[2]) * 0.8);
      c = mix(c, deep, smooth(0.26, 0.3, p[2]) * smooth(0.18, 0.34, Math.hypot(p[0], p[1])) * 0.5);
      return mix(c, char, burnt * (0.7 + 0.3 * fbm(p, 10)));
    };
    return disc(`${prefix}_${name}`, {
      radius: 0.34,
      thickness: 0.3,
      lift: (x, y, kk) => kk * 0.05 * Math.max(0, 1 - Math.hypot(x, y) / 0.34),
      paint: k,
    });
  };
  const pancake = (name, burnt) =>
    disc(`${prefix}_${name}`, {
      radius: 0.28,
      thickness: 0.055,
      wobble: 0.02,
      lift: (x, y, k) => k * 0.012 * Math.max(0, 1 - Math.hypot(x, y) / 0.28),
      paint: (p) => {
        const r = Math.hypot(p[0], p[1]) / 0.28;
        let c = mix(golden, hex(0xeec27a), smooth(0.8, 1, r));
        c = mix(c, deep, smooth(0.55, 0.7, fbm(p, 9)) * 0.5 * (p[2] > 0.04 ? 1 : 0.4));
        if (p[2] > 0.05 && fbm(p, 40) > 0.75) c = mix(c, hex(0xf3d9a0), 0.6);
        return mix(c, char, burnt * (0.75 + 0.25 * fbm(p, 12)));
      },
    });
  return [
    { name: "lumpy", objects: [finish(lumpy)], tris: 500 },
    { name: "smooth", objects: [finish(smoothTop)], tris: 400 },
    { name: "pour", objects: [finish(pour)], tris: 400 },
    { name: "pancake", objects: [finish(pancake("pancake", 0))], tris: 500 },
    { name: "pancakeBurnt", objects: [finish(pancake("pancakeBurnt", 1))], tris: 500 },
    { name: "cake", objects: [finish(cake("cake", 0))], tris: 500 },
    { name: "cakeBurnt", objects: [finish(cake("cakeBurnt", 1))], tris: 500 },
  ];
}

// Chocolate chips pressed into a top surface.
function chips(prefix, spots, z, size = 0.03) {
  return spots.map(([x, y], i) => {
    const ob = surface(`${prefix}_chip${i}`, {
      rings: 6,
      segs: 8,
      shape: (u, v) => {
        const a = u * TAU;
        const r = size * Math.sin(Math.PI * v) * (1 - 0.3 * v);
        return [
          x + Math.cos(a) * r,
          y + Math.sin(a) * r,
          z(x, y) - size * 0.4 + (size * 1.1 * (1 - Math.cos(Math.PI * v))) / 2,
        ];
      },
      paint: () => chocolate,
    });
    return ob;
  });
}

const grid6 = [
  [-0.4, -0.24],
  [0, -0.24],
  [0.4, -0.24],
  [-0.4, 0.24],
  [0, 0.24],
  [0.4, 0.24],
];

function doughBall(name, at, r) {
  return surface(name, {
    rings: 14,
    segs: 22,
    shape: (u, v) => {
      const a = u * TAU;
      const s = Math.sin(Math.PI * v);
      const lump = 1 + 0.06 * (fbm([Math.cos(a) * 3, Math.sin(a) * 3, v * 3], 1) - 0.5);
      return [
        at[0] + Math.cos(a) * r * s * lump,
        at[1] + Math.sin(a) * r * s * lump,
        at[2] + r * 0.62 * (1 - Math.cos(Math.PI * v)),
      ];
    },
    paint: (p) => mix(hex(0xebcb98), hex(0xd8b27a), fbm(p, 14) * 0.5),
  });
}

function cookie(name, at, burnt) {
  const top = (x, y) =>
    at[2] + 0.05 + 0.012 * Math.max(0, 1 - Math.hypot(x - at[0], y - at[1]) / 0.15);
  const ob = disc(name, {
    radius: 0.15,
    thickness: 0.05,
    wobble: 0.04,
    segs: 32,
    at,
    lift: (x, y, k) => k * 0.012 * Math.max(0, 1 - Math.hypot(x, y) / 0.15),
    paint: (p) => {
      const r = Math.hypot(p[0] - at[0], p[1] - at[1]) / 0.15;
      let c = mix(hex(0xe2b06a), hex(0xc8863e), smooth(0.6, 1, r) * 0.8 + fbm(p, 16) * 0.2);
      return mix(c, hex(0x2a1c14), burnt * (0.7 + 0.3 * fbm(p, 12)));
    },
  });
  const spots = [
    [0.05, 0.03],
    [-0.06, 0.04],
    [0.0, -0.07],
    [-0.04, -0.02],
    [0.08, -0.05],
  ].map(([x, y]) => [at[0] + x, at[1] + y]);
  return [ob, ...chips(name, spots, top, 0.026)];
}

export function dough(prefix) {
  const ball = doughBall(`${prefix}_ball`, [0, 0, 0], 0.3);
  const ballTop = (x, y) => 0.372 * Math.sqrt(Math.max(1 - (x * x + y * y) / 0.09, 0)) + 0.0;
  const ballChips = chips(
    `${prefix}_ball`,
    [
      [0.1, 0.05],
      [-0.12, 0.1],
      [0.02, -0.14],
      [-0.08, -0.06],
      [0.16, -0.1],
      [0.0, 0.17],
    ],
    (x, y) => 0.186 + ballTop(x, y) * 0.5,
    0.035,
  );
  const balls = [];
  grid6.forEach(([x, y], i) => {
    balls.push(doughBall(`${prefix}_balls${i}`, [x, y, 0], 0.12));
    balls.push(
      ...chips(
        `${prefix}_balls${i}`,
        [
          [x + 0.04, y + 0.02],
          [x - 0.04, y - 0.03],
        ],
        () => 0.14,
        0.022,
      ),
    );
  });
  const cookies = (name, burnt) =>
    grid6.flatMap(([x, y], i) => cookie(`${prefix}_${name}${i}`, [x, y, 0], burnt));
  return [
    { name: "ball", objects: [ball, ...ballChips].map((o) => finish(o)), tris: 800 },
    { name: "balls", objects: balls.map((o) => finish(o)), tris: 900 },
    { name: "cookies", objects: cookies("cookies", 0).map((o) => finish(o)), tris: 1000 },
    { name: "cookiesBurnt", objects: cookies("cookiesBurnt", 1).map((o) => finish(o)), tris: 1000 },
  ];
}

export const FOODS = {
  tomato,
  cucumber,
  carrot,
  potato,
  strawberry,
  banana,
  bread,
  cheese,
  egg,
  fish,
  batter,
  dough,
};
