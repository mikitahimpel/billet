// Turns a look-dev piece (vertex-painted, subdivided objects) into what ships: one decimated mesh
// per part, smart UVs packed into one atlas, the colour baked from the high-poly with a little
// ambient occlusion, one material, written as USDZ (y up, metres, room scale).
import bpy from "bpy";
import { Matrix, Vector } from "mathutils";

const D = bpy.data;
const C = bpy.context;

// Model units are 10 cm (kit.js); the room's metres are a tenth of them.
const ROOM_SCALE = 0.1;
// How much the baked occlusion darkens creases: enough to seat parts on each other, not grime.
const AO_STRENGTH = 0.45;
// Occlusion reach in model units: a part shades its neighbour, not the whole piece.
const AO_DISTANCE = 0.12;
// Enough for clay colour at phone size; the textures are most of the kitchen's download.
const JPEG_QUALITY = 92;
// How far apart the parts stand while baking: wider than any piece.
const PART_SPACING = 4;

function deselectAll() {
  for (const ob of Array.from(D.objects)) {
    if (ob && ob.users_scene.length > 0) ob.select_set(false);
  }
}

// A real mesh of an object as evaluated (modifiers applied), in world space, as a new object.
function evaluatedCopy(ob, name) {
  const dg = C.evaluated_depsgraph_get();
  const me = D.meshes.new_from_object(ob.evaluated_get(dg));
  me.transform(ob.matrix_world);
  me.name = name;
  const copy = D.objects.new(name, me);
  C.scene.collection.objects.link(copy);
  return copy;
}

function join(objects, name) {
  deselectAll();
  for (const ob of objects) ob.select_set(true);
  C.view_layer.objects.active = objects[0];
  bpy.ops.object.join({}, { active_object: objects[0], selected_objects: objects });
  objects[0].name = name;
  objects[0].data.name = name;
  return objects[0];
}

// Normals weighted by face area: a large flat face keeps its own normal up to its edge, so the
// long triangles the decimation leaves on it don't shade as a pillow.
function weighted(ob) {
  const mod = ob.modifiers.new("Weighted", "WEIGHTED_NORMAL");
  mod.mode = "FACE_AREA";
  mod.keep_sharp = true;
  const flat = evaluatedCopy(ob, ob.name + "_w");
  const name = ob.name;
  D.objects.remove(ob);
  flat.name = name;
  flat.data.name = name;
  return flat;
}

function triangles(ob) {
  let n = 0;
  for (const p of ob.data.polygons) n += p.loop_total - 2;
  return n;
}

function decimate(ob, target) {
  const tris = triangles(ob);
  if (tris <= target) return ob;
  const mod = ob.modifiers.new("Dec", "DECIMATE");
  mod.ratio = target / tris;
  mod.use_collapse_triangulate = true;
  const low = evaluatedCopy(ob, ob.name + "_dec");
  D.objects.remove(ob);
  return low;
}

// Every part of a piece shares one UV atlas, so they are unwrapped together.
function unwrap(objects) {
  deselectAll();
  for (const ob of objects) {
    ob.select_set(true);
    if (ob.data.uv_layers.length === 0) ob.data.uv_layers.new({ name: "UVMap" });
  }
  C.view_layer.objects.active = objects[0];
  bpy.ops.object.mode_set({ mode: "EDIT" });
  bpy.ops.mesh.select_all({ action: "SELECT" });
  bpy.ops.uv.smart_project({ angle_limit: 1.15, island_margin: 0.015, area_weight: 0.6 });
  bpy.ops.uv.pack_islands({ margin: 0.012, rotate: true });
  bpy.ops.object.mode_set({ mode: "OBJECT" });
}

function bakeMaterial(name, image, roughness) {
  const m = D.materials.new(name);
  const nt = m.node_tree;
  const bsdf = nt.nodes.get("Principled BSDF");
  const tex = nt.nodes.new("ShaderNodeTexImage");
  tex.image = image;
  tex.interpolation = "Linear";
  nt.links.new(tex.outputs.get("Color"), bsdf.inputs.get("Base Color"));
  bsdf.inputs.get("Roughness").default_value = roughness;
  nt.nodes.active = tex;
  return m;
}

function bakePass(type, lows, highs, passFilter) {
  deselectAll();
  for (const ob of highs) ob.select_set(true);
  for (const ob of lows) ob.select_set(true);
  const results = [];
  for (const low of lows) {
    C.view_layer.objects.active = low;
    bpy.ops.object.bake({
      type,
      pass_filter: passFilter,
      use_selected_to_active: true,
      cage_extrusion: 0.04,
      max_ray_distance: 0.12,
      margin: 6,
      use_clear: false,
    });
    results.push(low.name);
  }
  return results;
}

// Drops what an earlier bake of the same piece left, so a rerun starts clean.
function forget(id, parts) {
  for (const suffix of ["_col", "_ao", "_tex"]) {
    const img = D.images.get(id + suffix);
    if (img) D.images.remove(img);
  }
  for (const part of parts) {
    const ob = D.objects.get(`${id}_${part.name}`);
    if (ob) D.objects.remove(ob);
  }
  const mat = D.materials.get(`${id}_bakeCol`);
  if (mat) D.materials.remove(mat);
}

// `parts`: [{name, objects}] -- each part becomes one mesh prim in the USDZ (a slice, a state).
export async function bakePiece(id, parts, { tris = 1200, size = 512, roughness = 0.6, out }) {
  const sc = C.scene;
  C.view_layer.update();
  const engine = sc.render.engine;
  sc.render.engine = "CYCLES";
  sc.cycles.device = "GPU";
  sc.cycles.samples = 16;
  forget(id, parts);
  const color = D.images.new(`${id}_col`, size, size, { alpha: false });
  const ao = D.images.new(`${id}_ao`, size, size, { alpha: false });
  const highs = [];
  const lows = [];
  const share = tris / parts.length;
  for (const part of parts) {
    const copies = part.objects.map((n, i) =>
      evaluatedCopy(D.objects.get(n), `${id}_${part.name}_hi${i}`),
    );
    for (const n of part.objects) D.objects.get(n).hide_render = true;
    const hi = copies.length > 1 ? join(copies, `${id}_${part.name}_hi`) : copies[0];
    highs.push(hi);
    const lo = decimate(evaluatedCopy(hi, `${id}_${part.name}_tmp`), part.tris ?? share);
    lo.name = `${id}_${part.name}`;
    lo.data.name = lo.name;
    // Cut faces and hard edges stay crisp; the clay's curves stay smooth.
    lo.data.set_sharp_from_angle({ angle: 1.05 });
    lows.push(part.flatTop ? weighted(lo) : lo);
  }
  // Only this piece takes part: other pieces, the floor and the look-dev set would shadow it.
  const hidden = [];
  const own = new Set([...highs, ...lows].map((o) => o.name));
  for (const ob of Array.from(D.objects)) {
    if (!own.has(ob.name) && !ob.hide_render) {
      ob.hide_render = true;
      hidden.push(ob.name);
    }
  }
  C.scene.world.light_settings.distance = AO_DISTANCE;
  // A part with a material of its own (the board's oak) bakes from it; the rest from the clay.
  highs.forEach((hi, i) => {
    if (parts[i].ownMaterial) return;
    const src = D.objects.get(hi.name);
    src.data.materials.clear();
    src.data.materials.append(D.materials.get("Clay"));
  });
  // The parts of one file overlap (a whole food and its pieces, a dish and its burnt look): each is
  // baked apart from the others, so no part takes another's colour or shadow.
  const apart = (i, sign) => Matrix.Translation(Vector([sign * PART_SPACING * i, 0, 0]));
  highs.forEach((hi, i) => hi.data.transform(apart(i, 1)));
  lows.forEach((lo, i) => lo.data.transform(apart(i, 1)));
  unwrap(lows);
  const colMat = bakeMaterial(`${id}_bakeCol`, color, roughness);
  for (const lo of lows) {
    lo.data.materials.clear();
    lo.data.materials.append(colMat);
  }
  bakePass("DIFFUSE", lows, highs, ["COLOR"]);
  colMat.node_tree.nodes.active.image = ao;
  sc.cycles.samples = 64;
  bakePass("AO", lows, highs, []);
  colMat.node_tree.nodes.active.image = color;
  // Colour times a softened occlusion, in place.
  const n = size * size * 4;
  const c = new Float32Array(n);
  const a = new Float32Array(n);
  color.pixels.foreach_get(c);
  ao.pixels.foreach_get(a);
  for (let i = 0; i < n; i += 4) {
    const k = 1 - AO_STRENGTH * (1 - a[i]);
    c[i] *= k;
    c[i + 1] *= k;
    c[i + 2] *= k;
  }
  color.pixels.foreach_set(c);
  const texture = await saveJpeg(color, `${out}/${id}.jpg`);
  lows.forEach((lo, i) => lo.data.transform(apart(i, -1)));
  for (const hi of highs) D.objects.remove(hi);
  for (const name of hidden) D.objects.get(name).hide_render = false;
  sc.render.engine = engine;
  const saved = D.images.load(texture, { check_existing: false });
  saved.name = `${id}_tex`;
  colMat.node_tree.nodes.active.image = saved;
  return { lows: lows.map((o) => o.name), tris: lows.map(triangles), texture };
}

// A baked colour image as a JPEG in sRGB: the plain view transform, not the look-dev one.
async function saveJpeg(image, path) {
  const vs = C.scene.view_settings;
  const view = vs.view_transform;
  const look = vs.look;
  vs.view_transform = "Standard";
  vs.look = "None";
  C.scene.render.image_settings.quality = JPEG_QUALITY;
  await ba.image.save({ image: image.name, path });
  vs.view_transform = view;
  vs.look = look;
  return path;
}

// Blender's z-up, front -y, model units to the app's y-up, front +z, metres:
// (x, y, z) -> (x, z, -y) * ROOM_SCALE. pack.sh then marks the stage y-up.
function toRoom() {
  const turn = Matrix.Rotation(-Math.PI / 2, 4, "X");
  return Matrix.Scale(ROOM_SCALE, 4).matmul(turn);
}

// Writes the parts as one USD layer with its texture beside it; pack.sh makes the USDZ.
export async function exportUsd(names, path) {
  const objects = names.map((n) => D.objects.get(n));
  for (const ob of objects) {
    ob.hide_render = false;
    ob.hide_viewport = false;
  }
  const world = C.scene.world;
  C.scene.world = null;
  const m = toRoom();
  for (const ob of objects) ob.data.transform(m);
  const result = await ba.asset.export({ objects: names, path });
  const back = m.inverted();
  for (const ob of objects) ob.data.transform(back);
  C.scene.world = world;
  return result;
}
