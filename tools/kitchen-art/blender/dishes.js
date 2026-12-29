// Every recipe's served dish (`Kitchen_dish-<recipe>.usdz`): its foods on a plate, in a bowl or
// in a glass, as one piece; a recipe with a heat step also ships `burnt`. The garnishes are their
// own file, put on top by the app. Built from the foods' and tools' own builders.
import bpy from "bpy";
import { Matrix, Euler, Vector } from "mathutils";
import { lathe, hex, mix, smooth, fbm, TAU } from "./kit.js";
import { slab, roundRect } from "./shapes.js";
import {
  finish,
  tomato,
  cucumber,
  strawberry,
  banana,
  potato,
  carrot,
  egg,
  fish,
  batter,
  dough,
  toast,
} from "./foods.js";
import { plate, bowl, glass, sweep } from "./tools.js";

const D = bpy.data;

// Builds a food's or tool's parts and keeps the named ones, renamed under `prefix`.
function take(prefix, build, keep) {
  const parts = build(`${prefix}_src`);
  const out = {};
  for (const part of parts) {
    for (const n of part.objects) {
      const ob = D.objects.get(n);
      if (!ob) continue;
      if (keep && !keep.includes(part.name)) {
        D.objects.remove(ob);
        continue;
      }
      ob.name = `${prefix}_${part.name}_${n}`;
      (out[part.name] ??= []).push(ob.name);
    }
  }
  return out;
}

// Moves objects as one: about the origin, rotation (radians) then translation.
function put(names, { at = [0, 0, 0], rot = [0, 0, 0], scale = 1 } = {}) {
  const m = Matrix.Translation(Vector(at))
    .matmul(Euler(rot, "XYZ").to_matrix().to_4x4())
    .matmul(Matrix.Scale(scale, 4));
  for (const n of names) {
    const ob = D.objects.get(n);
    ob.matrix_basis = m.matmul(ob.matrix_basis);
  }
  return names;
}

// A cut piece laid on its cut face, its middle at the origin and its bottom at 0.
function layFlat(name, side) {
  const ob = D.objects.get(name);
  const me = ob.data;
  const lo = [Infinity, Infinity, Infinity];
  const hi = [-Infinity, -Infinity, -Infinity];
  for (const v of me.vertices) {
    for (let i = 0; i < 3; i++) {
      lo[i] = Math.min(lo[i], v.co[i]);
      hi[i] = Math.max(hi[i], v.co[i]);
    }
  }
  const mid = [(lo[0] + hi[0]) / 2, (lo[1] + hi[1]) / 2, (lo[2] + hi[2]) / 2];
  me.transform(Matrix.Translation(Vector(mid.map((x) => -x))));
  me.transform(Matrix.Rotation((side * Math.PI) / 2, 4, "Y"));
  let floor = Infinity;
  for (const v of me.vertices) floor = Math.min(floor, v.co[2]);
  me.transform(Matrix.Translation(Vector([0, 0, -floor])));
  return name;
}

function tint(names, rgb, k) {
  for (const n of names) {
    const attr = D.objects.get(n).data.color_attributes.get("Col");
    const count = attr.data.length * 4;
    const c = new Float32Array(count);
    attr.data.foreach_get("color", c);
    for (let i = 0; i < count; i += 4) {
      for (let j = 0; j < 3; j++) c[i + j] = c[i + j] * (1 - k) + c[i + j] * rgb[j] * k;
    }
    attr.data.foreach_set("color", c);
  }
  return names;
}

const roast = hex(0xc88a4a);
const charred = hex(0x3a2a20);

function onPlate(id) {
  return take(id, () => plate()).plate;
}

function lettuce(id) {
  const names = [];
  for (let i = 0; i < 7; i++) {
    const a = (i / 7) * TAU;
    const ob = slab(`${id}_leaf${i}`, {
      outline: (t) => {
        const r = 0.17 * (1 + 0.12 * Math.sin(7 * t) + 0.06 * Math.sin(13 * t));
        return [Math.cos(t) * r * 1.3, Math.sin(t) * r * 0.8];
      },
      thickness: 0.015,
      segs: 40,
      capRings: 5,
      rimRings: 3,
      lift: (x, y) => 0.05 * (x / 0.22) ** 2 + 0.02 * Math.sin(y * 30),
      paint: (p) =>
        mix(
          hex(0xb3c88a),
          hex(0x6f8a4e),
          smooth(0.1, 0.25, Math.hypot(p[0], p[1])) * 0.6 + fbm(p, 14) * 0.2,
        ),
    });
    ob.location = [Math.cos(a) * 0.2, Math.sin(a) * 0.18, 0.03];
    ob.rotation_euler = [0, 0, a];
    names.push(finish(ob));
  }
  return names;
}

// Cut pieces of a food laid flat at the given spots.
function laid(
  id,
  build,
  spots,
  { scale = 1, keep = ["piece1", "piece2", "piece0", "piece3"] } = {},
) {
  const got = take(id, build, keep);
  const names = [];
  spots.forEach(([x, y, z, spin], i) => {
    const part = got[keep[i % keep.length]];
    if (!part) return;
    for (const n of part) {
      layFlat(n, i % 2 ? 1 : -1);
      put([n], { at: [x, y, z], rot: [0, 0, spin ?? i * 1.3], scale });
      names.push(n);
    }
  });
  return names;
}

function salad(id) {
  return [
    ...onPlate(id),
    ...lettuce(id),
    ...laid(
      `${id}_tom`,
      tomato,
      [
        [-0.12, 0.06, 0.06],
        [-0.02, 0.12, 0.07],
        [-0.16, -0.06, 0.06],
      ],
      { scale: 0.7 },
    ),
    ...laid(
      `${id}_cuc`,
      cucumber,
      [
        [0.14, -0.04, 0.06],
        [0.1, -0.16, 0.06],
        [0.2, 0.08, 0.06],
      ],
      { scale: 0.7 },
    ),
  ];
}

function fruitCup(id) {
  return [
    ...take(id, () => bowl()).bowl,
    ...laid(
      `${id}_str`,
      strawberry,
      [
        [-0.12, 0.05, 0.22],
        [0.0, 0.15, 0.24],
        [-0.06, -0.12, 0.25],
        [0.1, 0.02, 0.3],
      ],
      { scale: 0.9 },
    ),
    ...laid(
      `${id}_ban`,
      banana,
      [
        [0.15, -0.1, 0.23],
        [0.12, 0.16, 0.24],
        [-0.17, -0.02, 0.27],
        [0.0, 0.0, 0.33],
      ],
      { scale: 0.85 },
    ),
  ];
}

function sandwich(id) {
  const names = [...onPlate(id)];
  const stack = [];
  const slice = (name, z) => {
    const ob = D.objects.get(toast(id, [0, 0, 0], { name }));
    // Untoasted: the slab's toast paint browns, so lighten it back to crumb.
    tint([ob.name], hex(0xfff0d8), 0.35);
    ob.location = [0, 0, z];
    return ob.name;
  };
  stack.push(slice("bread0", 0.03));
  const cheeseSlice = slab(`${id}_cheese`, {
    outline: roundRect(0.17, 0.17, 7),
    thickness: 0.02,
    segs: 40,
    capRings: 5,
    rimRings: 3,
    lift: (x, y) => -0.03 * Math.max(Math.abs(x), Math.abs(y)) ** 2 * 10,
    paint: (p) => mix(hex(0xf2c94c), hex(0xf7da78), fbm(p, 10) * 0.6),
  });
  cheeseSlice.location = [0.01, 0, 0.085];
  cheeseSlice.rotation_euler = [0, 0, 0.4];
  stack.push(finish(cheeseSlice));
  stack.push(
    ...laid(
      `${id}_tom`,
      tomato,
      [
        [-0.05, 0.02, 0.1],
        [0.06, -0.03, 0.1],
      ],
      { scale: 0.75 },
    ),
  );
  const leaf = lettuce(`${id}_let`).slice(0, 2);
  put(leaf, { at: [0, 0, 0.09], scale: 0.7 });
  stack.push(...leaf);
  stack.push(slice("bread1", 0.15));
  put(stack, { rot: [0, 0, 0.3] });
  return [...names, ...stack];
}

function pancakes(id, burnt) {
  const got = take(id, batter, [burnt ? "pancakeBurnt" : "pancake"]);
  const one = got[burnt ? "pancakeBurnt" : "pancake"];
  const names = [...onPlate(id)];
  for (let i = 0; i < 3; i++) {
    const copy = one.map((n) => {
      const ob = D.objects.get(n).copy();
      ob.data = ob.data.copy();
      ob.name = `${n}_${i}`;
      bpy.context.scene.collection.objects.link(ob);
      return ob.name;
    });
    put(copy, { at: [0.01 * i, -0.01 * i, 0.03 + i * 0.058], rot: [0, 0, i * 1.7] });
    names.push(...copy);
  }
  for (const n of one) D.objects.remove(D.objects.get(n));
  if (burnt) return names;
  const syrup = slab(`${id}_syrup`, {
    outline: (a) => {
      const r = 0.2 * (1 + 0.25 * Math.max(Math.sin(5 * a), 0) ** 3);
      return [Math.cos(a) * r, Math.sin(a) * r];
    },
    thickness: 0.012,
    segs: 48,
    capRings: 5,
    rimRings: 3,
    at: [0.02, -0.02, 0.2],
    paint: () => hex(0xc8782a),
  });
  const butter = slab(`${id}_butter`, {
    outline: roundRect(0.06, 0.05, 6),
    thickness: 0.04,
    segs: 24,
    capRings: 4,
    rimRings: 4,
    at: [0.0, 0.0, 0.21],
    paint: () => hex(0xf7e08a),
  });
  names.push(finish(syrup), finish(butter));
  names.push(
    ...laid(
      `${id}_str`,
      strawberry,
      [
        [-0.16, -0.12, 0.2],
        [0.12, 0.15, 0.2],
      ],
      { scale: 0.7, keep: ["piece1", "piece2"] },
    ),
  );
  return names;
}

function eggOnToast(id, burnt) {
  const names = [...onPlate(id), toast(id, [0, 0, 0.03])];
  const got = take(`${id}_egg`, egg, [burnt ? "friedBurnt" : "fried"]);
  const fried = got[burnt ? "friedBurnt" : "fried"];
  put(fried, { at: [0.0, 0.0, 0.095], scale: 0.62, rot: [0, 0, 0.6] });
  return [...names, ...fried];
}

function soup(id, burnt) {
  const names = [...take(id, () => bowl()).bowl];
  const top = slab(`${id}_soup`, {
    outline: (a) => [Math.cos(a) * 0.4, Math.sin(a) * 0.4],
    thickness: 0.02,
    segs: 48,
    capRings: 10,
    rimRings: 3,
    at: [0, 0, 0.255],
    paint: (p) => {
      const r = Math.hypot(p[0] - 0.05, p[1] - 0.03);
      let c = burnt ? hex(0x5a2a1e) : mix(hex(0xd9533a), hex(0xe46a44), fbm(p, 8) * 0.6);
      if (!burnt && Math.abs(r - 0.12 - 0.02 * Math.sin(Math.atan2(p[1], p[0]) * 3)) < 0.014)
        c = hex(0xfff3e2);
      if (burnt && fbm(p, 30) > 0.68) c = hex(0x1e140e);
      return c;
    },
  });
  names.push(finish(top));
  const bits = laid(
    `${id}_car`,
    carrot,
    [
      [-0.18, 0.1, 0.262],
      [0.2, -0.12, 0.262],
      [-0.06, -0.2, 0.262],
    ],
    { scale: 0.55 },
  );
  if (burnt) tint(bits, charred, 0.8);
  return [...names, ...bits];
}

function cookies(id, burnt) {
  const key = burnt ? "cookiesBurnt" : "cookies";
  const got = take(id, dough, [key]);
  const names = [...onPlate(id)];
  // The six cookies of the tray: four round the plate, one in the middle, one leaning on it.
  const spots = [
    [-0.17, -0.1, 0.03, 0],
    [0.17, -0.1, 0.03, 0],
    [-0.15, 0.15, 0.03, 0],
    [0.15, 0.15, 0.03, 0],
    [0, 0.0, 0.03, 0],
    [0.02, -0.04, 0.1, 0.35],
  ];
  const byCookie = {};
  for (const n of got[key]) {
    const m = n.match(new RegExp(`${key}(\\d)`));
    (byCookie[m ? m[1] : "0"] ??= []).push(n);
  }
  Object.entries(byCookie).forEach(([k, obs], i) => {
    const cx = [-0.4, 0, 0.4][Number(k) % 3];
    const cy = Number(k) < 3 ? -0.24 : 0.24;
    put(obs, { at: [-cx, -cy, 0] });
    const [x, y, z, tilt] = spots[i % spots.length];
    put(obs, { at: [x, y, z], rot: [tilt, 0, i] });
    names.push(...obs);
  });
  return names;
}

function fishAndPotatoes(id, burnt) {
  const key = burnt ? "filletBurnt" : "fillet";
  const got = take(`${id}_fish`, fish, [key]);
  put(got[key], { at: [-0.1, 0.06, 0.03], rot: [0, 0, 0.35], scale: 0.85 });
  const spuds = laid(
    `${id}_pot`,
    potato,
    [
      [0.2, -0.16, 0.035],
      [0.3, -0.02, 0.035],
      [0.14, -0.28, 0.035],
      [0.08, -0.12, 0.08],
    ],
    { scale: 0.62 },
  );
  tint(spuds, burnt ? charred : roast, burnt ? 0.85 : 0.55);
  return [...onPlate(id), ...got[key], ...spuds];
}

function cake(id, burnt) {
  const h = 0.34;
  const r = 0.34;
  const body = lathe(`${id}_cake`, {
    profile: [
      [0, 0],
      [r, 0],
      [r, h * 0.45],
      [r * 1.005, h * 0.55],
      [r, h],
      [r * 0.9, h + 0.03],
      [0, h + 0.035],
    ],
    segs: 48,
    at: [0, 0, 0.03],
    paint: (p) => {
      const z = (p[2] - 0.03) / h;
      const drip = 0.12 * Math.max(Math.sin(Math.atan2(p[1], p[0]) * 9), 0) ** 2;
      let c;
      if (z > 0.86 - drip) c = hex(0xfbe2e6);
      else if (Math.abs(z - 0.5) < 0.05) c = hex(0xe5484d);
      else c = mix(hex(0xf0cc88), hex(0xe6b46e), fbm(p, 12) * 0.5);
      return burnt ? mix(c, charred, 0.85 + 0.15 * fbm(p, 10)) : c;
    },
  });
  const names = [...onPlate(id), finish(body)];
  if (burnt) return names;
  const berries = take(`${id}_str`, strawberry, ["whole", "top"]);
  const one = [...berries.whole, ...berries.top];
  for (let i = 0; i < 5; i++) {
    const a = (i / 5) * TAU;
    const copy = one.map((n) => {
      const ob = D.objects.get(n).copy();
      ob.data = ob.data.copy();
      ob.name = `${n}_${i}`;
      bpy.context.scene.collection.objects.link(ob);
      return ob.name;
    });
    // Standing tip up on the frosting.
    put(copy, { rot: [0, -Math.PI / 2, 0], scale: 0.45 });
    put(copy, { at: [Math.cos(a) * 0.22, Math.sin(a) * 0.22, 0.03 + h + 0.0], rot: [0, 0, a] });
    names.push(...copy);
  }
  for (const n of one) D.objects.remove(D.objects.get(n));
  return names;
}

function smoothie(id) {
  const names = [...take(id, () => glass()).glass];
  const h = 0.7;
  const drink = lathe(`${id}_drink`, {
    profile: [
      [0, 0.065],
      [0.18, 0.065],
      [0.2, h * 0.5],
      [0.228, h * 0.88],
      [0.15, h * 0.9],
      [0, h * 0.905],
    ],
    segs: 40,
    paint: (p) =>
      p[2] > h * 0.875 ? hex(0xfbd6dc) : mix(hex(0xf29aa8), hex(0xe8808f), fbm(p, 10) * 0.5),
  });
  const straw = sweep(`${id}_straw`, {
    path: (t) => [0.05 + 0.12 * t, 0.02, 0.2 + 0.75 * t],
    radius: () => 0.022,
    rings: 24,
    segs: 10,
    paint: (p) => (Math.sin(p[2] * 60) > 0.3 ? hex(0xe98a5b) : hex(0xfff3e2)),
  });
  names.push(finish(drink), finish(straw));
  names.push(
    ...laid(`${id}_str`, strawberry, [[-0.2, 0.0, h * 0.86, 0.3]], {
      scale: 0.8,
      keep: ["piece1"],
    }),
  );
  return names;
}

// Which recipes can come out burnt: those with a fry, stir or bake step.
export const DISHES = {
  salad: { build: salad, burns: false },
  fruitCup: { build: fruitCup, burns: false },
  sandwich: { build: sandwich, burns: false },
  pancakes: { build: pancakes, burns: true },
  eggOnToast: { build: eggOnToast, burns: true },
  soup: { build: soup, burns: true },
  cookies: { build: cookies, burns: true },
  fishAndPotatoes: { build: fishAndPotatoes, burns: true },
  cake: { build: cake, burns: true },
  smoothie: { build: smoothie, burns: false },
};

export function dishParts(recipe, prefix) {
  const d = DISHES[recipe];
  const parts = [{ name: "dish", objects: d.build(`${prefix}_ok`, false), tris: 2400 }];
  if (d.burns) parts.push({ name: "burnt", objects: d.build(`${prefix}_bu`, true), tris: 2000 });
  return parts;
}

// The garnishes, each centred on the origin, laid on a dish's top by the app.
export function garnish(prefix) {
  const herb = [];
  for (let i = 0; i < 3; i++) {
    const ob = slab(`${prefix}_herb${i}`, {
      outline: (a) => [Math.cos(a) * 0.05, Math.sin(a) * 0.022 * (1 - 0.6 * Math.cos(a))],
      thickness: 0.008,
      segs: 20,
      capRings: 3,
      rimRings: 2,
      lift: (x) => 0.01 * (x / 0.05) ** 2,
      paint: (p) => mix(hex(0x93a86a), hex(0x6f8a4e), fbm(p, 20) * 0.6),
    });
    ob.location = [Math.cos(i * 2.1) * 0.03, Math.sin(i * 2.1) * 0.03, 0.004 * i];
    ob.rotation_euler = [0, 0, i * 2.1];
    herb.push(finish(ob));
  }
  const heart = slab(`${prefix}_heart`, {
    outline: (a) => {
      const t = a;
      const x = 16 * Math.sin(t) ** 3;
      const y = 13 * Math.cos(t) - 5 * Math.cos(2 * t) - 2 * Math.cos(3 * t) - Math.cos(4 * t);
      return [x * 0.005, y * 0.005];
    },
    thickness: 0.02,
    segs: 48,
    capRings: 5,
    rimRings: 4,
    paint: () => hex(0xe5484d),
  });
  const tones = [0xe5484d, 0xf2c94c, 0x9db88a, 0x7fa7d9, 0xfff3e2];
  const sprinkles = [];
  for (let i = 0; i < 18; i++) {
    const a = i * 2.4;
    const r = 0.03 + (i % 6) * 0.025;
    const ob = sweep(`${prefix}_sprinkle${i}`, {
      path: (t) => [
        Math.cos(a) * r + (t - 0.5) * 0.04 * Math.cos(a * 3),
        Math.sin(a) * r + (t - 0.5) * 0.04 * Math.sin(a * 3),
        0.008,
      ],
      radius: () => 0.008,
      rings: 6,
      segs: 6,
      paint: () => hex(tones[i % tones.length]),
    });
    sprinkles.push(finish(ob, { levels: 0 }));
  }
  return [
    { name: "herb", objects: herb, tris: 200 },
    { name: "heart", objects: [finish(heart)], tris: 200 },
    { name: "sprinkles", objects: sprinkles, tris: 400 },
  ];
}
