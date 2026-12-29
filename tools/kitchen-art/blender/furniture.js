// The kitchen's furniture: modelled in Sculta (tools/kitchen-art/sculta/furniture-*.sculta) with
// one part per material, named `<part>_<tone>`, then painted, softened and baked like the
// appliances. Each ships as `Kitchen_furniture-<id>.usdz`.
import { hex, mix, fbm, smooth } from "./kit.js";
import { appliance, tone, mottle } from "./appliances.js";

const tones = {
  ...tone,
  wood: hex(0xc4946a),
  woodDark: hex(0x8a5a3c),
  linen: hex(0xf3e6d2),
  amber: hex(0xe9c9a0),
  terracotta: hex(0xd8653f),
};

// Wood grain along x, the clay's mottle on everything else.
function painter(name) {
  const key = name.split("_").pop();
  const base = tones[key] ?? tones.oat;
  if (key === "wood" || key === "walnut") {
    return (p) => {
      const grain = fbm([p[0] * 0.6, p[1] * 14, p[2] * 14], 2, 3);
      return mix(base, mix(base, hex(0x6a4028), 0.35), smooth(0.45, 0.75, grain));
    };
  }
  return (p) => mottle(base, p, 0.1);
}

const PARTS = {
  island: ["top_wood", "body_oat", "plinth_walnut", "doors_sage", "knobs_steel"],
  table: ["top_wood", "cloth_linen", "stem_walnut"],
  chair: ["seat_wood", "cushion_coral", "legs_walnut", "posts_walnut", "back_wood"],
  stool: ["seat_wood", "cushion_coral", "legs_walnut", "ring_walnut"],
  shelf: [
    "boards_wood",
    "brackets_walnut",
    "jar1_amber",
    "jar2_ember",
    "jar3_sage",
    "lids_terracotta",
    "plates_cream",
    "bowl1_cream",
    "bowl2_coral",
    "bowl3_sage",
  ],
};

function build(id, dir) {
  const paints = {};
  for (const part of PARTS[id]) {
    paints[part] = { name: part.split("_")[0], paint: painter(part), tris: 400, bevel: 0.012 };
  }
  return appliance(id, `${dir}/furniture-${id}.glb`, paints);
}

export const FURNITURE = Object.fromEntries(
  Object.keys(PARTS).map((id) => [id, (dir) => build(id, dir)]),
);
