// Builds, bakes and exports the kitchen's art: run.sh <kind> [ids]. Each asset is built in an empty
// scene, baked to one texture, written as a USD layer (pack.sh makes the USDZ) and rendered once
// for the contact sheets. params: { out, sculta, kind: foods|tools|dishes|appliances|garnish, only? }
import { stage, frame, solo } from "./kit.js";
import { bakePiece, exportUsd } from "./bake.js";
import { FOODS } from "./foods.js";
import { TOOLS } from "./tools.js";
import { DISHES, dishParts, garnish } from "./dishes.js";
import { APPLIANCES } from "./appliances.js";

const KEEP = new Set(["Floor", "Key", "Fill", "Rim", "Cam"]);

// The recipes' wire ids (KitchenInterface's Recipe), which name the recipe book's pictures.
const RECIPE_IDS = [
  "salad",
  "fruitCup",
  "sandwich",
  "pancakes",
  "eggOnToast",
  "soup",
  "cookies",
  "fishAndPotatoes",
  "cake",
  "smoothie",
];

// Texture size per kind: foods and dishes carry several looks in one atlas, and the chop and the
// served dish fill most of the screen, so they need the most pixels to stay sharp up close.
// `icon` names the Shop's or the recipe book's picture of the asset, and the parts it shows.
const KINDS = {
  foods: {
    ids: Object.keys(FOODS),
    size: 2048,
    file: (id) => `food-${id}`,
    build: (id, p) => FOODS[id](p),
  },
  tools: {
    ids: Object.keys(TOOLS),
    size: 1024,
    file: (id) => `tool-${id}`,
    // The board fills the chop's frame: its grain needs the pixels.
    sizes: { board: 2048 },
    build: (id) => TOOLS[id](),
  },
  dishes: {
    ids: Object.keys(DISHES),
    size: 1536,
    file: (id) => `dish-${id}`,
    build: (id, p) => dishParts(id, p),
    icon: (id) => ({ name: `dish-${RECIPE_IDS.indexOf(id)}`, parts: ["dish"] }),
  },
  appliances: {
    ids: Object.keys(APPLIANCES),
    size: 768,
    file: (id) => `appliance-${id}`,
    build: (id) => APPLIANCES[id](params.sculta),
    icon: (id) => ({ name: id, parts: null }),
  },
  garnish: { ids: ["garnish"], size: 256, file: () => "garnish", build: (id, p) => garnish(p) },
};

// A picture on a clear background, the piece alone, from the counter's three-quarter view.
async function icon(names, path) {
  solo(names);
  D.objects.get("Floor").hide_render = true;
  sc.render.film_transparent = true;
  sc.render.resolution_x = 512;
  sc.render.resolution_y = 512;
  await frame(names, { fill: 0.9 });
  await ba.render.frame({ path });
  sc.render.film_transparent = false;
  sc.render.resolution_x = 640;
  sc.render.resolution_y = 640;
}

function clearScene() {
  for (const ob of Array.from(D.objects)) if (!KEEP.has(ob.name)) D.objects.remove(ob);
  for (const me of Array.from(D.meshes)) if (me.users === 0) D.meshes.remove(me);
  for (const im of Array.from(D.images)) if (im.users === 0) D.images.remove(im);
}

stage({ size: 640 });
const sc = C.scene;
sc.view_settings.view_transform = "Standard";
sc.view_settings.look = "None";
sc.view_settings.exposure = -0.75;
const kind = KINDS[params.kind];
const ids = params.only ? params.only.split(",") : kind.ids;
const report = [];
for (const id of ids) {
  clearScene();
  const file = kind.file(id);
  const parts = await kind.build(id, `b_${id}`);
  const res = await bakePiece(file, parts, {
    tris: 1000,
    size: kind.sizes?.[id] ?? kind.size,
    out: `${params.out}/usd/textures`,
  });
  await exportUsd(res.lows, `${params.out}/usd/Kitchen_${file}.usdc`);
  solo(res.lows);
  await frame(res.lows, { fill: 0.85 });
  await ba.render.frame({ path: `${params.out}/look/${file}.png` });
  if (kind.icon) {
    const { name, parts: shown } = kind.icon(id);
    const names = shown ? res.lows.filter((n) => shown.some((s) => n.endsWith(`_${s}`))) : res.lows;
    await icon(names, `${params.out}/icons/Kitchen_${name}.png`);
  }
  report.push({ file, parts: parts.map((p) => p.name), tris: res.tris.reduce((a, b) => a + b, 0) });
}
return { report };
