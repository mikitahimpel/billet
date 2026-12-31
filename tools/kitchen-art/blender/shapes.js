// Shape families the foods and tools are made from: slabs with a rounded rim (toast, cheese,
// boards, fried egg), blades, handles and leaves. Units as kit.js: 1 = 10 cm of the room.
import { surface, TAU, smooth } from "./kit.js";

// A flat piece cut from an outline: flat bottom and top, a rim rounded by half the thickness.
// `outline(a)` gives [x, y] for an angle a in 0..TAU; `lift(x, y)` bends the top (domes, sags).
export function slab(
  name,
  { outline, thickness, segs = 48, capRings = 6, rimRings = 8, lift, paint, at = [0, 0, 0] },
) {
  const rr = thickness / 2;
  const rings = capRings * 2 + rimRings;
  const normalAt = (a) => {
    const e = 1e-3;
    const p0 = outline(a - e);
    const p1 = outline(a + e);
    const tx = p1[0] - p0[0];
    const ty = p1[1] - p0[1];
    const len = Math.hypot(tx, ty) || 1;
    return [ty / len, -tx / len];
  };
  return surface(name, {
    rings,
    segs,
    shape: (u, v) => {
      const a = u * TAU;
      const o = outline(a);
      const n = normalAt(a);
      const inner = [o[0] - n[0] * rr, o[1] - n[1] * rr];
      const ring = v * rings;
      let x;
      let y;
      let z;
      if (ring <= capRings) {
        const k = ring / capRings;
        x = inner[0] * k;
        y = inner[1] * k;
        z = 0;
      } else if (ring >= capRings + rimRings) {
        const k = (rings - ring) / capRings;
        x = inner[0] * k;
        y = inner[1] * k;
        z = thickness;
      } else {
        const th = -Math.PI / 2 + (Math.PI * (ring - capRings)) / rimRings;
        x = inner[0] + n[0] * rr * Math.cos(th);
        y = inner[1] + n[1] * rr * Math.cos(th);
        z = rr + rr * Math.sin(th);
      }
      if (lift) z += lift(x, y, z / thickness);
      return [at[0] + x, at[1] + y, at[2] + z];
    },
    paint,
  });
}

// A rounded-rectangle outline: half sizes w, h and a squareness n (2 is an ellipse, 6 boxy).
export function roundRect(w, h, n = 5) {
  return (a) => {
    const c = Math.cos(a);
    const s = Math.sin(a);
    return [
      w * Math.sign(c) * Math.pow(Math.abs(c), 2 / n),
      h * Math.sign(s) * Math.pow(Math.abs(s), 2 / n),
    ];
  };
}

// A body along x from x0 to x1 with an elliptical section; `radius(t)` gives [half height, half
// width] at t in 0..1, and the ends close to poles.
export function tube(name, { x0, x1, radius, rings = 24, segs = 20, bend, paint, at = [0, 0, 0] }) {
  return surface(name, {
    rings,
    segs,
    shape: (u, v) => {
      const a = u * TAU;
      const [ry, rz] = radius(v);
      const x = x0 + (x1 - x0) * v;
      const off = bend ? bend(v) : [0, 0];
      return [at[0] + x, at[1] + Math.sin(a) * rz + off[1], at[2] + Math.cos(a) * ry + off[0]];
    },
    paint,
  });
}

// Ends that are flat with rounded edges, for handles and pills: 0 at the poles, 1 inside.
export function capped(v, sharpness = 6) {
  const t = 2 * v - 1;
  return Math.pow(Math.max(1 - Math.pow(Math.abs(t), sharpness), 0), 1 / sharpness);
}

// A chef's knife lying on its side: tip at -x, heel at 0, edge down (-z), spine up. The spine runs
// straight and drops only near the tip; the edge is straight under the heel and sweeps up in a
// belly to meet the spine at the point. The section is a wedge: full `thick` at the spine, a
// hair at the edge.
export function bladeShape({ length, height, thick }) {
  const tipHeight = 0.55;
  const spine = (t) => height * (tipHeight + (1 - tipHeight) * smooth(-0.1, 0.5, t));
  const edge = (t) => height * tipHeight * Math.pow(1 - smooth(0, 0.5, t), 1.25);
  return (u, v) => {
    const t = v;
    const x = -length * (1 - t);
    const ys = spine(t);
    const ye = edge(t);
    if (v <= 0 || v >= 1) return [x, 0, (ys + ye) / 2];
    const phi = u * TAU;
    const w = 0.5 - 0.5 * Math.cos(phi);
    const z = ye + (ys - ye) * w;
    const y = thick * Math.sin(phi) * Math.pow(w, 0.8) * (0.3 + 0.7 * smooth(0, 0.25, t));
    return [x, y, z];
  };
}

// A leaf of the calyx: a thin pointed blade from the stem outward, curling down at the tip.
export function leafShape({ length, width, droop, thick = 0.008 }) {
  return (u, v) => {
    const phi = u * TAU;
    const along = v;
    const half = width * Math.sin(Math.PI * Math.pow(along, 0.7)) * (1 - along * 0.3);
    const x = length * along;
    const y = Math.cos(phi) * half;
    const z = Math.sin(phi) * thick * (1 - along) - droop * along * along;
    return [x, y, z];
  };
}
