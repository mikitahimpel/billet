// The appliances: hard parts modelled in Sculta (tools/kitchen-art/sculta, exact cuts, watertight,
// one part per moving piece), imported here, softened with a bevel, painted and baked like the
// rest. Each ships as `Kitchen_appliance-<id>.usdz` with its moving parts named.
import bpy from "bpy";
import { Matrix } from "mathutils";
import { hex, mix, smooth, fbm, clay, setMaterial } from "./kit.js";

const D = bpy.data;

export const tone = {
  sage: hex(0x9db88a),
  sageDeep: hex(0x7e9c6c),
  cream: hex(0xfff3e2),
  oat: hex(0xe9dcc6),
  coral: hex(0xe98a5b),
  walnut: hex(0x5b3a28),
  steel: hex(0xd6dee4),
  steelDark: hex(0x8e9aa4),
  charcoal: hex(0x2b323a),
  slate: hex(0x4a5560),
  glass: hex(0xdcebee),
  ember: hex(0xf2a65e),
  cavity: hex(0x3b2a22),
};

function importParts(glb) {
  const before = new Set(Array.from(D.objects).map((o) => o.name));
  bpy.ops.import_scene.gltf({ filepath: glb });
  const added = Array.from(D.objects).filter((o) => !before.has(o.name));
  for (const ob of added) {
    // glTF nodes come in as meshes under empties: keep the meshes, in world space, by the node's name.
    if (ob.type !== "MESH") continue;
    ob.data.transform(ob.matrix_world);
    ob.parent = null;
    ob.matrix_world = Matrix.Identity(4);
  }
  for (const ob of added) if (ob.type !== "MESH") D.objects.remove(ob);
  return added.filter((o) => o.type === "MESH" && D.objects.get(o.name));
}

// Hard parts take one colour per face, from its middle and its normal: Sculta's faces are large, and a colour
// per vertex would smear across them, where a colour per face stops at the model's own edges.
function paintFaces(ob, paint) {
  const me = ob.data;
  const old = me.color_attributes.get("Col");
  if (old) me.color_attributes.remove(old);
  const attr = me.color_attributes.new("Col", "FLOAT_COLOR", "CORNER");
  const out = new Float32Array(me.loops.length * 4);
  for (const poly of me.polygons) {
    const c = poly.center;
    const n = poly.normal;
    const col = paint([c.x, c.y, c.z], [n.x, n.y, n.z]);
    for (let k = 0; k < poly.loop_total; k++)
      out.set([col[0], col[1], col[2], 1], (poly.loop_start + k) * 4);
  }
  attr.data.foreach_set("color", out);
}

function soften(ob, width) {
  const bevel = ob.modifiers.new("Soft", "BEVEL");
  bevel.width = width;
  bevel.segments = 3;
  bevel.limit_method = "ANGLE";
  bevel.angle_limit = 0.6;
  bevel.harden_normals = false;
  ob.data.shade_smooth();
}

// Imports one appliance's parts, renames them `${id}_${part}` and paints each by `paints[part]`.
export async function appliance(id, glb, paints, { bevel = 0.025 } = {}) {
  const obs = importParts(glb);
  const parts = [];
  for (const ob of obs) {
    const base = ob.name.replace(/\.\d+$/, "");
    const part = Object.keys(paints)
      .sort((a, b) => b.length - a.length)
      .find((k) => base === k || base.startsWith(k));
    if (!part) {
      D.objects.remove(ob);
      continue;
    }
    ob.name = `${id}_${paints[part].name}`;
    await ba.mesh.bmesh_ops({
      object: ob.name,
      ops: [{ op: "merge_by_distance", distance: 0.0005 }, { op: "recalc_normals" }],
    });
    paintFaces(ob, paints[part].paint);
    soften(ob, paints[part].bevel ?? bevel);
    setMaterial(ob, clay());
    parts.push({ name: paints[part].name, objects: [ob.name], tris: paints[part].tris ?? 600 });
  }
  return parts;
}

export const mottle = (c, p, k = 0.12) => mix(c, mix(c, [0, 0, 0], 0.25), fbm(p, 10) * k);

export function oven(dir) {
  return appliance("oven", `${dir}/oven.glb`, {
    ovenBody: {
      name: "body",
      tris: 1600,
      paint: (p, n) => {
        if (p[2] < 0.07) return tone.walnut;
        const inCavity =
          Math.abs(p[0]) < 0.67 && p[1] > -0.69 && p[2] > 0.1 && p[2] < 0.97 && n[1] < 0.9;
        if (inCavity && p[1] > -0.58)
          return mix(tone.cavity, tone.ember, smooth(0.3, 0.1, Math.abs(p[2] - 0.75)) * 0.25);
        if (p[1] < -0.6 && p[2] > 1.05 && p[2] < 1.22) {
          if (Math.abs(p[0]) < 0.17) return hex(0x2e3a2a);
          if (Math.abs(Math.abs(p[0]) - 0.46) < 0.08) return tone.walnut;
          return tone.oat;
        }
        if (n[2] > 0.9 && p[2] > 1.3) return mottle(tone.sageDeep, p);
        return mottle(tone.sage, p);
      },
    },
    ovenDoor: {
      name: "door",
      tris: 700,
      bevel: 0.015,
      paint: (p) => (p[1] < -0.65 ? tone.steel : mottle(tone.cream, p, 0.08)),
    },
    ovenWindow: { name: "window", tris: 40, bevel: 0.004, paint: () => tone.cavity },
    ovenRack: { name: "rack", tris: 60, bevel: 0.004, paint: () => tone.steelDark },
  });
}

export function blender(dir) {
  return appliance("blender", `${dir}/blender.glb`, {
    blenderBase: {
      name: "base",
      tris: 700,
      paint: (p) => (p[1] < -0.36 && p[2] > 0.1 && p[2] < 0.3 ? tone.slate : mottle(tone.cream, p)),
    },
    blenderButton: { name: "button", tris: 120, bevel: 0.01, paint: () => tone.coral },
    blenderJar: {
      name: "jar",
      tris: 900,
      bevel: 0.01,
      paint: (p) => (p[0] > 0.33 ? tone.slate : tone.glass),
    },
    blenderLid: {
      name: "lid",
      tris: 300,
      bevel: 0.015,
      paint: (p) => (p[2] > 1.49 ? tone.charcoal : tone.slate),
    },
    blenderBlades: { name: "blades", tris: 60, bevel: 0.004, paint: () => tone.steel },
  });
}

export function mixer(dir) {
  return appliance("mixer", `${dir}/mixer.glb`, {
    mixerBody: {
      name: "body",
      tris: 1600,
      paint: (p) =>
        p[0] > 0.195 && Math.abs(p[1] - 0.32) < 0.16 && Math.abs(p[2] - 1.12) < 0.04
          ? tone.slate
          : mottle(tone.coral, p),
    },
    mixerKnob: { name: "knob", tris: 80, bevel: 0.01, paint: () => tone.cream },
    mixerBowl: {
      name: "bowl",
      tris: 900,
      bevel: 0.01,
      paint: (p) => mix(tone.steel, tone.steelDark, smooth(0.6, 0.2, p[2]) * 0.5),
    },
    mixerBeater: { name: "beater", tris: 400, bevel: 0.005, paint: () => tone.steel },
  });
}

export function stove(dir) {
  return appliance("stove", `${dir}/hob.glb`, {
    hob: {
      name: "hob",
      tris: 900,
      paint: (p) => {
        if (p[2] > 0.075 && Math.abs(p[0]) < 1.0 && p[1] > -0.6) return tone.charcoal;
        if (Math.hypot(p[0], p[1] + 0.78) < 0.03) return tone.ember;
        return mottle(tone.cream, p);
      },
    },
    hobRing0: { name: "ring0", tris: 500, bevel: 0.004, paint: () => tone.slate },
    hobRing1: { name: "ring1", tris: 500, bevel: 0.004, paint: () => tone.slate },
    hobKnob0: {
      name: "knob0",
      tris: 120,
      bevel: 0.01,
      paint: (p) => (p[1] < -0.83 ? tone.cream : tone.walnut),
    },
    hobKnob1: {
      name: "knob1",
      tris: 120,
      bevel: 0.01,
      paint: (p) => (p[1] < -0.83 ? tone.cream : tone.walnut),
    },
  });
}

export const APPLIANCES = { oven, blender, mixer, stove };
