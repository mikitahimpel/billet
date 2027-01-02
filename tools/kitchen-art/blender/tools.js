// The cooking tools, each the parts its USDZ ships (`Kitchen_tool-<tool>.usdz`), sized from
// KitchenProps (room metres times ten). A part the app moves on its own (the pot's lid) is its own
// part. Units as kit.js.
import bpy from "bpy";
import { surface, lathe, hex, mix, smooth, fbm, TAU } from "./kit.js";
import { slab, roundRect, tube, capped, bladeShape } from "./shapes.js";
import { finish } from "./foods.js";

const cream = hex(0xf4e7d4);
const coral = hex(0xe8826a);
const steel = hex(0xd9e0e6);
const steelShade = hex(0xaab4bd);
const steelEdge = hex(0xf5f8fa);
const brass = hex(0xb8893f);
const brassLight = hex(0xe3c27c);
const charcoal = hex(0x3d3a38);
const slate = hex(0x5a6268);
const walnut = hex(0x5b3a28);
const walnutLight = hex(0x7a5236);
const wood = hex(0xc98f5e);
const woodLight = hex(0xdcae80);
const glassTone = hex(0xd8ebee);
const oak = hex(0xc9a174);
const oakLight = hex(0xd1ae82);
const oakLine = hex(0xaa8257);

// A tube swept along a path: `path(t)` for t in 0..1, `radius(t)`; the ends close to points.
export function sweep(name, { path, radius, rings = 32, segs = 10, paint }) {
  const tangent = (t) => {
    const e = 1e-3;
    const a = path(Math.max(t - e, 0));
    const b = path(Math.min(t + e, 1));
    const d = [b[0] - a[0], b[1] - a[1], b[2] - a[2]];
    const n = Math.hypot(...d) || 1;
    return d.map((x) => x / n);
  };
  const cross = (a, b) => [
    a[1] * b[2] - a[2] * b[1],
    a[2] * b[0] - a[0] * b[2],
    a[0] * b[1] - a[1] * b[0],
  ];
  const norm = (a) => {
    const n = Math.hypot(...a) || 1;
    return a.map((x) => x / n);
  };
  return surface(name, {
    rings,
    segs,
    shape: (u, v) => {
      const p = path(v);
      const t = tangent(v);
      const up = Math.abs(t[2]) > 0.9 ? [1, 0, 0] : [0, 0, 1];
      const n = norm(cross(t, up));
      const b = cross(n, t);
      const r = radius(v) * capped(v, 4);
      const a = u * TAU;
      return [0, 1, 2].map((i) => p[i] + (n[i] * Math.cos(a) + b[i] * Math.sin(a)) * r);
    },
    paint,
  });
}

function grain(p, a, b, scale = 30) {
  const g = fbm([p[0] * 2, p[1] * scale, p[2] * scale], 3, 3);
  return mix(a, b, smooth(0.35, 0.75, g));
}

// Bowl-like things: an outer and an inner profile in one closed lathe, [radius, height] lists.
// `paint(p, inner)` knows which side a point is on.
function vessel(name, { outer, inner, segs = 40, paint }) {
  const profile = [[0, outer[0][1]], ...outer, ...inner, [0, inner[inner.length - 1][1]]];
  const rim = outer.length / (profile.length - 1);
  return lathe(name, { profile, segs, paint: (p, u, v) => paint(p, v > rim + 1e-6) });
}

// Oak for the board, in the board's own coordinates: long bands of grain along x with darker
// late-wood lines, drawn per texel at bake time, since its vertices are too sparse to hold grain.
// The vertex colour multiplies it, so the handle's hole stays dark.
function oakMaterial() {
  const existing = bpy.data.materials.get("Oak");
  if (existing) return existing;
  const m = bpy.data.materials.new("Oak");
  const nt = m.node_tree;
  const bsdf = nt.nodes.get("Principled BSDF");
  const coord = nt.nodes.new("ShaderNodeTexCoord");
  // Flat oak: one even tone, fine fibres along the board's length, and a few thin growth lines. Wide light and dark
  // bands read as ridges, a corrugated board, once the bake shades them.
  const fibreMap = nt.nodes.new("ShaderNodeMapping");
  fibreMap.inputs.get("Scale").default_value = [0.06, 1, 1];
  nt.links.new(coord.outputs.get("Object"), fibreMap.inputs.get("Vector"));
  const fibre = nt.nodes.new("ShaderNodeTexNoise");
  fibre.inputs.get("Scale").default_value = 45;
  fibre.inputs.get("Detail").default_value = 8;
  fibre.inputs.get("Roughness").default_value = 0.65;
  nt.links.new(fibreMap.outputs.get("Vector"), fibre.inputs.get("Vector"));
  const fibreRamp = nt.nodes.new("ShaderNodeValToRGB");
  fibreRamp.color_ramp.elements[0].position = 0.3;
  fibreRamp.color_ramp.elements[0].color = [...oakLight, 1];
  fibreRamp.color_ramp.elements[1].position = 0.75;
  fibreRamp.color_ramp.elements[1].color = [...oakLine, 1];
  nt.links.new(fibre.outputs.get("Fac"), fibreRamp.inputs.get("Fac"));
  const fibres = nt.nodes.new("ShaderNodeMix");
  fibres.data_type = "RGBA";
  fibres.inputs.get("Factor").default_value = 0.55;
  fibres.inputs[6].default_value = [...oak, 1];
  nt.links.new(fibreRamp.outputs.get("Color"), fibres.inputs[7]);

  const ringMap = nt.nodes.new("ShaderNodeMapping");
  ringMap.inputs.get("Scale").default_value = [0.6, 1, 1];
  nt.links.new(coord.outputs.get("Object"), ringMap.inputs.get("Vector"));
  const ring = nt.nodes.new("ShaderNodeTexWave");
  ring.wave_type = "BANDS";
  ring.bands_direction = "Y";
  ring.inputs.get("Scale").default_value = 2.5;
  ring.inputs.get("Distortion").default_value = 12;
  ring.inputs.get("Detail").default_value = 3;
  ring.inputs.get("Detail Scale").default_value = 0.6;
  nt.links.new(ringMap.outputs.get("Vector"), ring.inputs.get("Vector"));
  // Only the crest of each band, as a hairline.
  const ringRamp = nt.nodes.new("ShaderNodeValToRGB");
  ringRamp.color_ramp.elements[0].position = 0.93;
  ringRamp.color_ramp.elements[0].color = [0, 0, 0, 1];
  ringRamp.color_ramp.elements[1].position = 0.98;
  ringRamp.color_ramp.elements[1].color = [1, 1, 1, 1];
  nt.links.new(ring.outputs.get("Fac"), ringRamp.inputs.get("Fac"));
  const rings = nt.nodes.new("ShaderNodeMix");
  rings.data_type = "RGBA";
  rings.inputs[7].default_value = [...oakLine, 1];
  nt.links.new(ringRamp.outputs.get("Color"), rings.inputs.get("Factor"));
  nt.links.new(fibres.outputs[2], rings.inputs[6]);

  const col = nt.nodes.new("ShaderNodeVertexColor");
  col.layer_name = "Col";
  const tint = nt.nodes.new("ShaderNodeMix");
  tint.data_type = "RGBA";
  tint.blend_type = "MULTIPLY";
  tint.inputs.get("Factor").default_value = 1;
  nt.links.new(rings.outputs[2], tint.inputs[6]);
  nt.links.new(col.outputs.get("Color"), tint.inputs[7]);
  nt.links.new(tint.outputs[2], bsdf.inputs.get("Base Color"));
  bsdf.inputs.get("Roughness").default_value = 0.55;
  return m;
}

export function board() {
  const top = 0.12;
  const ob = slab("board", {
    outline: (a) => {
      const [x, y] = roundRect(0.85, 0.55, 8)(a);
      // A handle tab with its hole on the right.
      const tab = Math.abs(y) < 0.17 && x > 0 ? 0.18 * smooth(0.17, 0.12, Math.abs(y)) : 0;
      return [x + tab, y];
    },
    thickness: top,
    segs: 64,
    capRings: 8,
    rimRings: 6,
    // White multiplies the oak unchanged; the hole is dark.
    paint: (p) => (Math.hypot(p[0] - 0.92, p[1]) < 0.05 ? walnut : [1, 1, 1]),
  });
  finish(ob);
  ob.data.materials.clear();
  ob.data.materials.append(oakMaterial());
  return [{ name: "board", objects: [ob.name], tris: 2400, ownMaterial: true, flatTop: true }];
}

// Standing on its edge, blade toward -x: the chop game holds it this way; the app lays it down.
export function knife() {
  const length = 0.74;
  const height = 0.2;
  const blade = surface("knife_blade", {
    rings: 72,
    segs: 24,
    shape: (u, v) => bladeShape({ length, height, thick: 0.016 })(u, v),
    paint: (p) => {
      // A bright bevel along the edge, a fine line where it meets the flat, a darker spine.
      const h = p[2] / height;
      let c = mix(steelEdge, steel, smooth(0.17, 0.2, h));
      c = mix(c, slate, (1 - smooth(0.0, 0.02, Math.abs(h - 0.2))) * 0.45);
      c = mix(c, steelShade, smooth(0.8, 0.98, h) * 0.55);
      return mix(c, steelShade, fbm(p, 40) * 0.08);
    },
  });
  const bolster = tube("knife_bolster", {
    x0: -0.004,
    x1: 0.04,
    rings: 12,
    segs: 24,
    radius: (v) => {
      const k = capped(v, 10);
      return [0.104 * k * (1 - 0.12 * v), 0.024 * k];
    },
    at: [0, 0, 0.1],
    paint: () => steelShade,
  });
  const handle = surface("knife_handle", {
    rings: 40,
    segs: 28,
    shape: (u, v) => {
      // A rounded-rectangle section, a little fuller in the middle and rising to a heel at the end.
      const x0 = 0.035;
      const x1 = 0.47;
      const k = capped(v, 6);
      const swell = 1 + 0.08 * Math.sin(Math.PI * v) + 0.06 * smooth(0.75, 1, v);
      const a = u * TAU;
      const c = Math.cos(a);
      const s = Math.sin(a);
      const n = 3.2;
      const zr = 0.062 * k * swell;
      const yr = 0.032 * k * swell;
      return [
        x0 + (x1 - x0) * v,
        yr * Math.sign(s) * Math.pow(Math.abs(s), 2 / n),
        0.1 + 0.012 * smooth(0.7, 1, v) + zr * Math.sign(c) * Math.pow(Math.abs(c), 2 / n),
      ];
    },
    paint: (p) => {
      let c = grain(p, walnut, walnutLight);
      for (const rx of [0.12, 0.25, 0.38]) {
        const d = Math.hypot(p[0] - rx, p[2] - 0.1);
        if (d < 0.016) c = mix(brassLight, brass, d / 0.016);
      }
      return c;
    },
  });
  return [{ name: "knife", objects: [finish(blade), finish(bolster), finish(handle)], tris: 2400 }];
}

export function bowl() {
  const r = 0.45;
  const h = 0.34;
  const ob = vessel("bowl", {
    outer: [
      [r * 0.5, 0],
      [r * 0.56, 0.03],
      [r * 0.85, h * 0.45],
      [r, h],
      [r * 1.04, h + 0.02],
    ],
    inner: [
      [r * 0.95, h + 0.025],
      [r * 0.9, h * 0.8],
      [r * 0.7, h * 0.35],
      [r * 0.4, 0.06],
    ],
    paint: (p, inner) => (inner && p[2] < h ? coral : mix(cream, hex(0xead9c0), fbm(p, 12) * 0.4)),
  });
  return [{ name: "bowl", objects: [finish(ob)], tris: 900 }];
}

export function whisk() {
  // Standing in a bowl, handle up and leaning back a little: as KitchenProps did.
  const handle = sweep("whisk_handle", {
    path: (t) => [0, 0.06 * t, 0.56 + 0.6 * t],
    radius: () => 0.05,
    rings: 16,
    segs: 14,
    paint: (p, u, v) => (v < 0.12 ? steel : coral),
  });
  const wires = [];
  for (let i = 0; i < 4; i++) {
    const yaw = (i * Math.PI) / 4;
    const ob = sweep(`whisk_wire${i}`, {
      path: (t) => {
        const a = Math.PI * (2 * t - 1);
        const x = Math.sin(a) * 0.13 * (1 - 0.35 * Math.cos(a));
        const z = 0.58 - (Math.cos(a) + 1) * 0.27 * 0.95;
        return [Math.cos(yaw) * x, Math.sin(yaw) * x, z + 0.02];
      },
      radius: () => 0.009,
      rings: 40,
      segs: 6,
      paint: () => steel,
    });
    wires.push(ob);
  }
  return [{ name: "whisk", objects: [handle, ...wires].map((o) => finish(o)), tris: 1200 }];
}

export function plate() {
  const r = 0.55;
  const ob = vessel("plate", {
    outer: [
      [r * 0.6, 0.01],
      [r * 0.66, 0.035],
      [r * 0.95, 0.075],
      [r, 0.09],
    ],
    inner: [
      [r * 0.97, 0.092],
      [r * 0.7, 0.052],
      [r * 0.62, 0.028],
    ],
    segs: 48,
    paint: (p) => {
      const rr = Math.hypot(p[0], p[1]) / r;
      if (p[2] > 0.06 && Math.abs(rr - 0.84) < 0.015) return coral;
      return mix(hex(0xfbf5ea), cream, smooth(0.6, 1, rr) * 0.6);
    },
  });
  return [{ name: "plate", objects: [finish(ob)], tris: 700 }];
}

export function glass() {
  const h = 0.7;
  const ob = vessel("glass", {
    outer: [
      [0.19, 0],
      [0.2, 0.04],
      [0.22, h * 0.5],
      [0.25, h],
    ],
    inner: [
      [0.23, h],
      [0.2, h * 0.5],
      [0.18, 0.06],
    ],
    segs: 40,
    paint: (p) => mix(glassTone, hex(0xffffff), smooth(0.4, 0.7, p[2] / h) * 0.3),
  });
  return [{ name: "glass", objects: [finish(ob)], tris: 600 }];
}

export function pan() {
  const r = 0.5;
  const body = vessel("pan_body", {
    outer: [
      [r * 0.82, 0],
      [r * 0.92, 0.04],
      [r, 0.14],
      [r * 1.02, 0.15],
    ],
    inner: [
      [r * 0.96, 0.15],
      [r * 0.88, 0.05],
      [r * 0.5, 0.04],
    ],
    segs: 48,
    paint: (p, inner) => (inner ? slate : charcoal),
  });
  const handle = tube("pan_handle", {
    x0: r * 0.95,
    x1: r + 0.72,
    rings: 20,
    segs: 16,
    radius: (v) => {
      const k = capped(v, 5);
      return [0.035 * k * (1 + 0.3 * v), 0.06 * k];
    },
    bend: (v) => [0.06 * v, 0],
    at: [0, 0, 0.11],
    paint: (p) => (p[0] < r + 0.12 ? charcoal : grain(p, walnut, walnutLight)),
  });
  return [{ name: "pan", objects: [finish(body), finish(handle)], tris: 1000 }];
}

export function pot() {
  const r = 0.4;
  const h = 0.5;
  const body = vessel("pot_body", {
    outer: [
      [r * 0.9, 0],
      [r, 0.04],
      [r, h],
      [r * 1.04, h + 0.02],
    ],
    inner: [
      [r * 0.94, h + 0.02],
      [r * 0.94, 0.08],
      [r * 0.6, 0.06],
    ],
    segs: 44,
    paint: (p, inner) => (inner ? hex(0x7a4a3a) : coral),
  });
  const handles = [-1, 1].map((side, i) =>
    tube(`pot_handle${i}`, {
      x0: side * (r - 0.02),
      x1: side * (r + 0.12),
      rings: 10,
      segs: 12,
      radius: (v) => [0.035 * capped(v, 4), 0.07 * capped(v, 4)],
      at: [0, 0, h - 0.08],
      paint: (p) => grain(p, walnut, walnutLight),
    }),
  );
  const lid = lathe("pot_lid", {
    profile: [
      [0, -0.02],
      [r * 1.05, -0.02],
      [r * 1.05, 0],
      [r * 0.95, 0.03],
      [r * 0.5, 0.1],
      [0.07, 0.12],
      [0.07, 0.17],
      [0, 0.18],
    ],
    segs: 40,
    at: [0, 0, h + 0.04],
    paint: (p) => (p[2] > h + 0.14 ? cream : hex(0xd26a4a)),
  });
  return [
    { name: "pot", objects: [body, ...handles].map((o) => finish(o)), tris: 1000 },
    { name: "lid", objects: [finish(lid)], tris: 400 },
  ];
}

export function spoon() {
  const bowlPart = surface("spoon_bowl", {
    rings: 14,
    segs: 20,
    shape: (u, v) => {
      const a = u * TAU;
      const s = Math.sin(Math.PI * v);
      return [
        Math.cos(a) * 0.08 * s,
        Math.sin(a) * 0.11 * s - 0.0,
        0.03 * (1 - Math.cos(Math.PI * v)) - 0.03,
      ];
    },
    paint: (p) => grain(p, wood, woodLight),
  });
  bowlPart.location = [0, 0, 0.03];
  const stick = sweep("spoon_stick", {
    path: (t) => [0, 0.08 + 0.9 * t, 0.03 + 0.12 * t],
    radius: () => 0.028,
    rings: 18,
    segs: 10,
    paint: (p) => grain(p, wood, woodLight),
  });
  return [{ name: "spoon", objects: [finish(bowlPart), finish(stick)], tris: 500 }];
}

export function spatula() {
  const head = slab("spatula_head", {
    outline: roundRect(0.18, 0.16, 6),
    thickness: 0.02,
    segs: 40,
    capRings: 5,
    rimRings: 4,
    at: [-0.16, 0, 0],
    paint: (p) =>
      Math.abs(Math.sin(p[1] * 40)) < 0.25 && Math.abs(p[0] + 0.16) < 0.12 ? hex(0xc96f4a) : coral,
  });
  const stick = sweep("spatula_stick", {
    path: (t) => [0.02 + 0.6 * t, 0, 0.02 + 0.06 * t],
    radius: () => 0.035,
    rings: 16,
    segs: 10,
    paint: (p) => grain(p, walnut, walnutLight),
  });
  return [{ name: "spatula", objects: [finish(head), finish(stick)], tris: 500 }];
}

export function cloche() {
  const r = 0.6;
  const prof = [];
  for (let i = 0; i <= 12; i++) {
    const a = (i / 12) * (Math.PI / 2);
    prof.push([r * Math.cos(a), 0.04 + r * 0.82 * Math.sin(a)]);
  }
  const dome = vessel("cloche_dome", {
    outer: [[r + 0.03, 0], ...prof.slice(0, -1)],
    inner: [
      [0.05, 0.04 + r * 0.82 - 0.02],
      [r - 0.03, 0.04],
    ],
    segs: 48,
    paint: (p) => mix(steel, steelShade, smooth(0.3, 0.0, p[2]) * 0.5 + fbm(p, 12) * 0.1),
  });
  const knob = lathe("cloche_knob", {
    profile: [
      [0, 0],
      [0.04, 0],
      [0.04, 0.08],
      [0.08, 0.1],
      [0.08, 0.16],
      [0, 0.18],
    ],
    segs: 20,
    at: [0, 0, 0.04 + r * 0.82 - 0.01],
    paint: (p) => (p[2] > 0.04 + r * 0.82 + 0.08 ? coral : steelShade),
  });
  return [{ name: "cloche", objects: [finish(dome), finish(knob)], tris: 900 }];
}

export function tray() {
  const ob = slab("tray", {
    outline: roundRect(0.75, 0.5, 10),
    thickness: 0.03,
    segs: 56,
    capRings: 6,
    rimRings: 4,
    paint: () => slate,
  });
  const rim = sweep("tray_rim", {
    path: (t) => {
      const [x, y] = roundRect(0.74, 0.49, 10)(t * TAU);
      return [x, y, 0.05];
    },
    radius: () => 0.03,
    rings: 64,
    segs: 8,
    paint: () => charcoal,
  });
  const paper = slab("tray_paper", {
    outline: roundRect(0.68, 0.44, 10),
    thickness: 0.006,
    segs: 40,
    capRings: 4,
    rimRings: 2,
    at: [0, 0, 0.03],
    paint: (p) => mix(hex(0xf3e6d2), hex(0xe6d4b8), fbm(p, 8) * 0.5),
  });
  return [{ name: "tray", objects: [ob, rim, paper].map((o) => finish(o)), tris: 600 }];
}

// The garnish jar the plate game shakes: glass with sprinkles inside, a perforated lid.
export function shaker() {
  const jar = lathe("shaker_jar", {
    profile: [
      [0, 0],
      [0.09, 0],
      [0.1, 0.02],
      [0.1, 0.24],
      [0.09, 0.26],
      [0, 0.26],
    ],
    segs: 28,
    paint: (p) => {
      const tones = [0xe5484d, 0xf2c94c, 0x9db88a, 0x7fa7d9, 0xfff3e2];
      if (p[2] < 0.16 && fbm(p, 50) > 0.55) return hex(tones[Math.floor(fbm(p, 70) * 10) % 5]);
      return glassTone;
    },
  });
  const lid = lathe("shaker_lid", {
    profile: [
      [0, 0.25],
      [0.105, 0.25],
      [0.105, 0.31],
      [0.09, 0.32],
      [0, 0.32],
    ],
    segs: 28,
    paint: (p) => (p[2] > 0.315 && fbm(p, 60) > 0.6 ? hex(0x9a3a2a) : coral),
  });
  return [{ name: "shaker", objects: [finish(jar), finish(lid)], tris: 500 }];
}

export const TOOLS = {
  board,
  knife,
  bowl,
  whisk,
  plate,
  glass,
  pan,
  pot,
  spoon,
  spatula,
  cloche,
  tray,
  shaker,
};
