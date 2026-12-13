// Made-up answers for the Shop page of the stand-in (stand-in.mjs): the catalog, its history,
// saves with versions, the shelf order and picture uploads, kept in memory.
import { createHash } from "node:crypto";

const HOUR = 3_600_000;
const DAY = 24 * HOUR;
const now = Date.now();
const MAX_ART_BYTES = 1024 * 1024;

const bundled = (id) => ({ _tag: "Bundled", id });

const seed = [
  {
    id: "armchair",
    kind: "furniture",
    name: "Velvet armchair",
    rarity: "common",
    price: 120,
    section: "furniture",
    asset: bundled("armchair"),
  },
  {
    id: "reading-lamp",
    kind: "furniture",
    name: "Reading lamp",
    blurb: "Warm light for {cat}'s evenings.",
    rarity: "rare",
    price: 240,
    section: "furniture",
    asset: bundled("lamp-brass"),
    sale: { price: 180, from: now - DAY, until: now + 3 * DAY },
  },
  {
    id: "fern",
    kind: "decor",
    name: "Fern",
    rarity: "common",
    price: 60,
    section: "decor",
    asset: bundled("fern"),
    deal: { discount: 0.25, order: 0 },
  },
  {
    id: "moon-mochi",
    kind: "mochi",
    name: "Moon mochi",
    mood: "Dreamy",
    rarity: "epic",
    price: 400,
    section: "mochi",
    asset: bundled("mochi-moon"),
    isNew: true,
  },
  {
    id: "ink-dusk",
    kind: "ink",
    name: "Dusk ink",
    rarity: "rare",
    price: 150,
    section: "inks",
    asset: bundled("ink-dusk"),
    plus: true,
  },
  {
    id: "old-rug",
    kind: "decor",
    name: "Old rug",
    rarity: "common",
    price: 40,
    section: "decor",
    asset: bundled("rug-old"),
  },
];

let items = seed.map((item, index) => ({
  item: { ...item, sortOrder: (index + 1) * 10 },
  active: item.id !== "old-rug",
  version: item.id === "reading-lamp" ? 3 : 1,
  createdAt: now - 40 * DAY,
  createdBy: "owner@example.com",
  updatedAt: now - (index + 1) * 5 * HOUR,
  updatedBy: index % 2 === 0 ? "owner@example.com" : "teammate@example.com",
}));

let nextChange = 1;
const snapshot = (entry) => ({ ...entry.item, active: entry.active });
let changes = [
  {
    id: nextChange++,
    itemId: "reading-lamp",
    at: now - 2 * DAY,
    by: "teammate@example.com",
    action: "edit",
    before: { ...items[1].item, price: 260, active: true },
    after: snapshot(items[1]),
  },
  {
    id: nextChange++,
    itemId: "old-rug",
    at: now - 6 * HOUR,
    by: "owner@example.com",
    action: "deactivate",
    before: { ...items[5].item, active: true },
    after: snapshot(items[5]),
  },
];

const art = new Map();

// `before` is null for a create, as the Worker writes an absent field (`respondJson`).
const log = (itemId, action, before, after) => {
  changes = [
    { id: nextChange++, itemId, at: Date.now(), by: "owner@example.com", action, before, after },
    ...changes,
  ];
};

/** The rules `shopItemProblem` checks on the Worker, enough to see a 400 on the page. */
const problemOf = (item) => {
  if (item.kind === "ink" && !item.id.startsWith("ink-")) return "An ink's id starts with ink-.";
  if (item.sale !== undefined && item.sale.price >= item.price) {
    return "A sale price must be below the price.";
  }
  return undefined;
};

const readBytes = async (request) => {
  const chunks = [];
  for await (const chunk of request) chunks.push(chunk);
  return Buffer.concat(chunks);
};

const typeOf = (bytes) => {
  if (bytes.subarray(0, 4).toString("hex") === "89504e47") return "png";
  if (bytes.subarray(0, 3).toString("hex") === "ffd8ff") return "jpg";
  if (bytes.subarray(0, 4).toString() === "RIFF" && bytes.subarray(8, 12).toString() === "WEBP") {
    return "webp";
  }
  return undefined;
};

const ART_TYPES = { png: "image/png", jpg: "image/jpeg", webp: "image/webp" };

/** `GET /v1/shop/art/<key>`: what the panel previews an uploaded picture from. */
export const serveShopArt = (response, url) => {
  const key = url.pathname.slice("/v1/shop/art/".length);
  const found = art.get(key);
  if (found === undefined) {
    response.writeHead(404, { "content-type": "text/plain" });
    response.end("not found");
    return;
  }
  response.writeHead(200, { "content-type": found.type, "cache-control": "no-store" });
  response.end(found.bytes);
};

export const answerShop = async (request, response, url, stand) => {
  const { json, readBody, options } = stand;
  const respond = (status, value) => {
    json(response, status, value);
    return true;
  };
  const { pathname } = url;
  if (pathname === "/admin/api/shop-items" && request.method === "GET") {
    if (options.fail) return respond(500, { message: "stand-in failure" });
    return respond(200, { items: options.empty ? [] : items });
  }
  if (pathname === "/admin/api/shop-history" && request.method === "GET") {
    return respond(200, { changes });
  }
  if (pathname === "/admin/api/shop-items" && request.method === "POST") {
    const { item, active } = await readBody(request);
    if (items.some((entry) => entry.item.id === item.id))
      return respond(409, { _tag: "Exists", message: "An item with this id exists already." });
    const problem = problemOf(item);
    if (problem !== undefined) return respond(400, { _tag: "Refused", message: problem });
    const at = Date.now();
    const made = {
      item,
      active,
      version: 1,
      createdAt: at,
      createdBy: "owner@example.com",
      updatedAt: at,
      updatedBy: "owner@example.com",
    };
    items = [...items, made];
    log(item.id, "create", null, snapshot(made));
    return respond(201, made);
  }
  const one = pathname.match(/^\/admin\/api\/shop-items\/([^/]+)$/);
  if (one !== null && request.method === "PUT") {
    const id = decodeURIComponent(one[1]);
    const { item, active, expectedVersion } = await readBody(request);
    const before = items.find((entry) => entry.item.id === id);
    if (before === undefined) return respond(404, { _tag: "NotFound" });
    if (item.id !== id)
      return respond(400, { _tag: "Refused", message: "An item's id never changes." });
    const problem = problemOf(item);
    if (problem !== undefined) return respond(400, { _tag: "Refused", message: problem });
    if (options.conflict || expectedVersion !== before.version) {
      return respond(409, {
        _tag: "Conflict",
        current: before.version + (options.conflict ? 1 : 0),
      });
    }
    const saved = {
      ...before,
      item,
      active,
      version: before.version + 1,
      updatedAt: Date.now(),
      updatedBy: "owner@example.com",
    };
    items = items.map((entry) => (entry.item.id === id ? saved : entry));
    const action = before.active === active ? "edit" : active ? "activate" : "deactivate";
    log(id, action, snapshot(before), snapshot(saved));
    return respond(200, saved);
  }
  if (pathname === "/admin/api/shop-order" && request.method === "PUT") {
    const { ids } = await readBody(request);
    const at = Date.now();
    const before = items.map((entry) => entry.item.id);
    items = items
      .map((entry) => {
        const place = ids.indexOf(entry.item.id);
        if (place === -1) return entry;
        return {
          ...entry,
          item: { ...entry.item, sortOrder: (place + 1) * 10 },
          updatedAt: at,
          updatedBy: "owner@example.com",
        };
      })
      .toSorted(
        (a, b) => a.item.sortOrder - b.item.sortOrder || a.item.id.localeCompare(b.item.id),
      );
    log("*", "reorder", before, ids);
    return respond(200, { items });
  }
  if (pathname === "/admin/api/shop-art" && request.method === "POST") {
    if (Number(request.headers["content-length"] ?? "0") > MAX_ART_BYTES) {
      return respond(413, { _tag: "TooLarge", message: "The picture is over 1 MiB." });
    }
    const bytes = await readBytes(request);
    const type = typeOf(bytes);
    if (type === undefined || bytes.length === 0 || bytes.length > MAX_ART_BYTES) {
      return respond(400, {
        _tag: "Refused",
        message: "Send a WebP, PNG or JPEG of at most 1 MiB.",
      });
    }
    const key = `${createHash("sha256").update(bytes).digest("hex").slice(0, 16)}.${type}`;
    art.set(key, { bytes, type: ART_TYPES[type] });
    return respond(201, { key });
  }
  return false;
};
