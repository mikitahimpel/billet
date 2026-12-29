// Shared builders for the kitchen's food and tools, run in Baku (Psychoscript, bpy-style JS).
// Units: one Blender unit is 10 cm of the room (a tomato is 0.4 wide). Export scales by 0.1.
import bpy from "bpy";
import { Vector } from "mathutils";

const D = bpy.data;
const C = bpy.context;

export const TAU = Math.PI * 2;

export function hex(rgb) {
  const r = ((rgb >> 16) & 255) / 255;
  const g = ((rgb >> 8) & 255) / 255;
  const b = (rgb & 255) / 255;
  return [srgbToLinear(r), srgbToLinear(g), srgbToLinear(b)];
}

function srgbToLinear(c) {
  return c <= 0.04045 ? c / 12.92 : Math.pow((c + 0.055) / 1.055, 2.4);
}

export function mix(a, b, t) {
  const k = Math.min(Math.max(t, 0), 1);
  return [a[0] + (b[0] - a[0]) * k, a[1] + (b[1] - a[1]) * k, a[2] + (b[2] - a[2]) * k];
}

export function smooth(e0, e1, x) {
  const t = Math.min(Math.max((x - e0) / (e1 - e0), 0), 1);
  return t * t * (3 - 2 * t);
}

// Cheap value noise in 3D, deterministic, for clay mottling and char patches.
function hash3(x, y, z) {
  let h = (x * 374761393 + y * 668265263 + z * 2147483647) | 0;
  h = Math.imul(h ^ (h >>> 13), 1274126177);
  return ((h ^ (h >>> 16)) >>> 0) / 4294967295;
}

export function noise3(x, y, z) {
  const xi = Math.floor(x);
  const yi = Math.floor(y);
  const zi = Math.floor(z);
  const fx = x - xi;
  const fy = y - yi;
  const fz = z - zi;
  const u = fx * fx * (3 - 2 * fx);
  const v = fy * fy * (3 - 2 * fy);
  const w = fz * fz * (3 - 2 * fz);
  let acc = 0;
  for (let dz = 0; dz < 2; dz++) {
    for (let dy = 0; dy < 2; dy++) {
      for (let dx = 0; dx < 2; dx++) {
        const wt = (dx ? u : 1 - u) * (dy ? v : 1 - v) * (dz ? w : 1 - w);
        acc += wt * hash3(xi + dx, yi + dy, zi + dz);
      }
    }
  }
  return acc;
}

export function fbm(p, scale, octaves = 3) {
  let amp = 0.5;
  let freq = scale;
  let sum = 0;
  for (let i = 0; i < octaves; i++) {
    sum += amp * noise3(p[0] * freq + 17.3 * i, p[1] * freq, p[2] * freq);
    freq *= 2.03;
    amp *= 0.5;
  }
  return sum / (1 - Math.pow(0.5, octaves));
}

// A closed surface from a function of (around, up), both 0..1, with a pole at each end.
// `shape(u, v)` returns a point; `paint(p, u, v)` returns a linear RGB colour.
export function surface(name, { rings, segs, shape, paint }) {
  const positions = [];
  const colors = [];
  const push = (p, u, v) => {
    positions.push(p[0], p[1], p[2]);
    const c = paint(p, u, v);
    colors.push(c[0], c[1], c[2], 1);
  };
  push(shape(0, 0), 0, 0);
  for (let r = 1; r < rings; r++) {
    const v = r / rings;
    for (let s = 0; s < segs; s++) push(shape(s / segs, v), s / segs, v);
  }
  push(shape(0, 1), 0, 1);
  const top = 1 + (rings - 1) * segs;
  const faces = [];
  const sizes = [];
  const ring = (r, s) => 1 + (r - 1) * segs + (s % segs);
  for (let s = 0; s < segs; s++) {
    faces.push(0, ring(1, s + 1), ring(1, s));
    sizes.push(3);
  }
  for (let r = 1; r < rings - 1; r++) {
    for (let s = 0; s < segs; s++) {
      faces.push(ring(r, s), ring(r, s + 1), ring(r + 1, s + 1), ring(r + 1, s));
      sizes.push(4);
    }
  }
  for (let s = 0; s < segs; s++) {
    faces.push(top, ring(rings - 1, s), ring(rings - 1, s + 1));
    sizes.push(3);
  }
  return meshObject(name, positions, faces, sizes, colors);
}

// A lathe: profile points [radius, height] from bottom pole to top pole, swept round y (Blender z).
export function lathe(name, { profile, segs, wobble, paint, at = [0, 0, 0] }) {
  const rings = profile.length - 1;
  return surface(name, {
    rings,
    segs,
    shape: (u, v) => {
      const i = Math.round(v * rings);
      const [rad, h] = profile[i];
      const a = u * TAU;
      const k = wobble ? wobble(u, v) : 1;
      return [at[0] + Math.cos(a) * rad * k, at[1] + Math.sin(a) * rad * k, at[2] + h];
    },
    paint,
  });
}

export function meshObject(name, positions, faces, sizes, colors) {
  const me = D.meshes.new(name);
  const ob = D.objects.new(name, me);
  C.scene.collection.objects.link(ob);
  const vcount = positions.length / 3;
  me.vertices.add(vcount);
  me.vertices.foreach_set("co", new Float32Array(positions));
  me.loops.add(faces.length);
  me.loops.foreach_set("vertex_index", new Int32Array(faces));
  me.polygons.add(sizes.length);
  const starts = [];
  let acc = 0;
  for (const n of sizes) {
    starts.push(acc);
    acc += n;
  }
  me.polygons.foreach_set("loop_start", new Int32Array(starts));
  me.update();
  me.validate();
  if (colors) {
    const attr = me.color_attributes.new("Col", "FLOAT_COLOR", "POINT");
    attr.data.foreach_set("color", new Float32Array(colors));
  }
  me.shade_smooth();
  return ob;
}

// Repaints an object's vertex colours from a function of its world position and normal.
export function repaint(ob, paint) {
  const me = ob.data;
  let attr = me.color_attributes.get("Col");
  if (!attr) attr = me.color_attributes.new("Col", "FLOAT_COLOR", "POINT");
  const n = me.vertices.length;
  const co = new Float32Array(n * 3);
  const no = new Float32Array(n * 3);
  me.vertices.foreach_get("co", co);
  me.vertices.foreach_get("normal", no);
  const mw = ob.matrix_world;
  const out = new Float32Array(n * 4);
  for (let i = 0; i < n; i++) {
    const w = mw.matmul(Vector([co[i * 3], co[i * 3 + 1], co[i * 3 + 2]]));
    const c = paint([w.x, w.y, w.z], [no[i * 3], no[i * 3 + 1], no[i * 3 + 2]], i);
    out.set([c[0], c[1], c[2], 1], i * 4);
  }
  attr.data.foreach_set("color", out);
}

// The clay material every piece shares: vertex colour, soft roughness, a breath of subsurface and
// a fine bump so the surface reads as hand-made, not plastic.
export function clay(name = "Clay", { roughness = 0.62, sheen = 0.0, bump = 0.25 } = {}) {
  const existing = D.materials.get(name);
  if (existing) return existing;
  const m = D.materials.new(name);
  const nt = m.node_tree;
  const bsdf = nt.nodes.get("Principled BSDF");
  const col = nt.nodes.new("ShaderNodeVertexColor");
  col.layer_name = "Col";
  nt.links.new(col.outputs.get("Color"), bsdf.inputs.get("Base Color"));
  bsdf.inputs.get("Roughness").default_value = roughness;
  bsdf.inputs.get("Subsurface Weight").default_value = 0.08;
  bsdf.inputs.get("Subsurface Radius").default_value = [0.06, 0.03, 0.02];
  bsdf.inputs.get("Sheen Weight").default_value = sheen;
  const tex = nt.nodes.new("ShaderNodeTexNoise");
  tex.inputs.get("Scale").default_value = 60;
  tex.inputs.get("Detail").default_value = 3;
  const bp = nt.nodes.new("ShaderNodeBump");
  bp.inputs.get("Strength").default_value = bump;
  bp.inputs.get("Distance").default_value = 0.004;
  nt.links.new(tex.outputs.get("Fac"), bp.inputs.get("Height"));
  nt.links.new(bp.outputs.get("Normal"), bsdf.inputs.get("Normal"));
  return m;
}

export function setMaterial(ob, mat) {
  ob.data.materials.clear();
  ob.data.materials.append(mat);
}

export function subdivide(ob, levels = 1) {
  const mod = ob.modifiers.new("Subd", "SUBSURF");
  mod.levels = levels;
  mod.render_levels = levels;
  return mod;
}

export function place(ob, { at = [0, 0, 0], rot = [0, 0, 0], scale = [1, 1, 1] } = {}) {
  ob.location = at;
  ob.rotation_euler = rot;
  ob.scale = scale;
  return ob;
}

// The look-dev stage: warm off-white sweep, a soft key from the upper left, a fill and a rim,
// AgX, EEVEE. Close to the shop tiles' light so the pieces are judged as they will be seen.
export function stage({ size = 768 } = {}) {
  const sc = C.scene;
  sc.render.resolution_x = size;
  sc.render.resolution_y = size;
  sc.render.engine = "BLENDER_EEVEE";
  sc.eevee.taa_render_samples = 64;
  sc.view_settings.view_transform = "AgX";
  sc.view_settings.look = "AgX - Punchy";
  let world = D.worlds.get("Kitchen");
  if (!world) world = D.worlds.new("Kitchen");
  sc.world = world;
  const bg = world.node_tree.nodes.get("Background");
  bg.inputs.get("Color").default_value = [...hex(0xf3e9dc), 1];
  bg.inputs.get("Strength").default_value = 0.35;
  if (!D.objects.get("Floor")) {
    bpy.ops.mesh.primitive_plane_add({ size: 40, location: [0, 0, 0] });
    const floor = C.active_object;
    floor.name = "Floor";
    const fm = D.materials.new("FloorMat");
    fm.node_tree.nodes.get("Principled BSDF").inputs.get("Base Color").default_value = [
      ...hex(0xefe3d3),
      1,
    ];
    fm.node_tree.nodes.get("Principled BSDF").inputs.get("Roughness").default_value = 0.9;
    floor.data.materials.append(fm);
  }
  const light = (name, loc, energy, size, color) => {
    let ob = D.objects.get(name);
    if (!ob) {
      const ld = D.lights.new(name, "AREA");
      ob = D.objects.new(name, ld);
      sc.collection.objects.link(ob);
    }
    ob.location = loc;
    ob.data.energy = energy;
    ob.data.size = size;
    ob.data.color = color;
    ob.rotation_euler = Vector([0, 0, 0]).sub(Vector(loc)).to_track_quat("-Z", "Y").to_euler();
    return ob;
  };
  light("Key", [-3, -3, 5], 650, 3, [1, 0.95, 0.88]);
  light("Fill", [4, -2, 2.5], 160, 4, [0.92, 0.95, 1]);
  light("Rim", [1, 5, 4], 400, 2, [1, 0.93, 0.85]);
  let cam = D.objects.get("Cam");
  if (!cam) {
    cam = D.objects.new("Cam", D.cameras.new("Cam"));
    sc.collection.objects.link(cam);
  }
  cam.data.lens = 85;
  cam.data.clip_start = 0.01;
  sc.camera = cam;
  return cam;
}

// Aims the camera from the shop tiles' 3/4 direction and frames the subjects.
export async function frame(names, { fill = 0.72, elevation = 0.62, yaw = -0.62 } = {}) {
  const cam = D.objects.get("Cam");
  const dist = 12;
  const loc = [
    Math.sin(yaw) * dist * Math.cos(elevation),
    -Math.cos(yaw) * dist * Math.cos(elevation),
    Math.sin(elevation) * dist,
  ];
  cam.location = loc;
  cam.rotation_euler = Vector([0, 0, 0.1]).sub(Vector(loc)).to_track_quat("-Z", "Y").to_euler();
  C.view_layer.update();
  await ba.camera.fit({ objects: names, fill, apply: true });
}

// Hides every object but `keep` (and the stage) from the render.
export function solo(keep) {
  const stageNames = new Set(["Floor", "Key", "Fill", "Rim", "Cam"]);
  for (const ob of D.objects) {
    const on = stageNames.has(ob.name) || keep.includes(ob.name);
    ob.hide_render = !on;
    ob.hide_viewport = !on;
  }
}

export function clear(prefix) {
  for (const ob of Array.from(D.objects)) {
    if (ob.name.startsWith(prefix)) D.objects.remove(ob);
  }
}
