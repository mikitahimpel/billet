// Foods the knife cuts are bodies along x: at each x a closed section in the y-z plane. The whole
// food is the body from end to end; a piece is the body between two cut planes, closed by flat
// caps painted with the food's inside. The pieces put together are the whole food, so the knife
// can cut it where the app's lines are and the pieces fall from where they were.
import { surface, TAU } from "./kit.js";

// The middle of a section, for the cap's rings and the inside's radius.
function sectionCentre(section, x) {
  let y = 0;
  let z = 0;
  const n = 24;
  for (let i = 0; i < n; i++) {
    const p = section(x, (i / n) * TAU);
    y += p[0];
    z += p[1];
  }
  return [y / n, z / n];
}

// `section(x, a)` gives [y, z] for an angle a round the body's axis; it must close to a point at
// x0 and x1. `paint(p, u, v)` colours the skin, `inside(p, r, a)` the caps (r 0 middle, 1 rim).
export function sectionBody(
  name,
  { x0, x1, section, rings = 40, segs = 40, capRings = 10, paint, inside, from, to },
) {
  const whole = from === undefined && to === undefined;
  if (whole) {
    return surface(name, {
      rings,
      segs,
      shape: (u, v) => {
        const x = x0 + (x1 - x0) * v;
        const [y, z] = section(x, u * TAU);
        return [x, y, z];
      },
      paint,
    });
  }
  const a = from ?? x0;
  const b = to ?? x1;
  const capA = from !== undefined;
  const capB = to !== undefined;
  const bodyRings = Math.max(4, Math.round((rings * (b - a)) / (x1 - x0)));
  const ra = capA ? capRings : 0;
  const rb = capB ? capRings : 0;
  const total = ra + bodyRings + rb;
  const centreA = sectionCentre(section, a);
  const centreB = sectionCentre(section, b);
  // Which part of the piece a ring index is on: the first cap, the skin, or the second cap.
  const at = (u, v) => {
    const ring = v * total;
    const angle = u * TAU;
    if (capA && ring <= ra) {
      const k = ring / ra;
      const [y, z] = section(a, angle);
      return {
        p: [a, centreA[0] + (y - centreA[0]) * k, centreA[1] + (z - centreA[1]) * k],
        cap: k,
      };
    }
    if (capB && ring >= ra + bodyRings) {
      const k = (total - ring) / rb;
      const [y, z] = section(b, angle);
      return {
        p: [b, centreB[0] + (y - centreB[0]) * k, centreB[1] + (z - centreB[1]) * k],
        cap: k,
      };
    }
    const t = (ring - ra) / bodyRings;
    const x = a + (b - a) * t;
    const [y, z] = section(x, angle);
    return { p: [x, y, z], cap: -1 };
  };
  return surface(name, {
    rings: total,
    segs,
    shape: (u, v) => at(u, v).p,
    paint: (p, u, v) => {
      const hit = at(u, v);
      if (hit.cap >= 0 && hit.cap < 0.999) return inside(p, hit.cap, u * TAU);
      const vv = (p[0] - x0) / (x1 - x0);
      return paint(p, u, vv);
    },
  });
}

// The cut planes at fractions of the body's length.
export function cutsAt(x0, x1, fractions) {
  return fractions.map((f) => x0 + (x1 - x0) * f);
}

// Every piece between the cuts, named `${prefix}_piece${i}`.
export function pieces(prefix, body, cuts) {
  const edges = [undefined, ...cuts, undefined];
  const out = [];
  for (let i = 0; i < edges.length - 1; i++) {
    out.push(sectionBody(`${prefix}_piece${i}`, { ...body, from: edges[i], to: edges[i + 1] }));
  }
  return out;
}
