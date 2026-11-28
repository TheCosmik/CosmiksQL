// Shared helpers over dev/.cache/db.json (Questie Classic data).
const fs = require("fs");
const path = require("path");
const FLAVOR = process.env.CQH_FLAVOR || "forever";
const db = JSON.parse(fs.readFileSync(path.join(__dirname, "..", ".cache", `db-${FLAVOR}.json`), "utf8"));
// Questie only ships quest XP for Forever; the 1-60 quests and rewards are the same on Classic Era.
if (!Object.keys(db.xp || {}).length) {
  const f = path.join(__dirname, "..", ".cache", "db-forever.json");
  if (fs.existsSync(f)) db.xp = JSON.parse(fs.readFileSync(f, "utf8")).xp;
}

// Lua tables were serialized as objects with string keys; turn 1..n keys into an array.
function arr(t) {
  if (t == null) return [];
  if (Array.isArray(t)) return t;
  const out = [];
  for (const k of Object.keys(t)) if (/^\d+$/.test(k)) out[Number(k) - 1] = t[k];
  return out.filter((v) => v !== undefined);
}

// Questie area IDs -> uiMapIDs the game's C_Map API uses, from QuestieDB's reviewed table
// (support/Forever/Zones/areaIdToUiMapId.lua, downloaded to dev/.cache). Zone-level maps only.
const AREA_TO_MAP = {};
const AREA_NAME = {};
{
  const src = fs.readFileSync(path.join(__dirname, "..", ".cache", "areaIdToUiMapId.lua"), "utf8");
  // Lines look like "    [12] = 1429, -- Elwynn Forest" or "    [77] = 1426, -- Anvilmar -> Dun Morogh".
  for (const m of src.matchAll(/^\s*\[(\d+)\] = (\d+), -- ([^\r\n]+)$/gm)) {
    // Outdoor zone and city maps only (1411-1458). Dungeon maps are excluded: the game hides
    // your position inside instances, so the arrow can't guide you there anyway.
    const map = Number(m[2]);
    if (map >= 1411 && map <= 1458 && AREA_TO_MAP[m[1]] === undefined) {
      AREA_TO_MAP[m[1]] = Number(m[2]);
      AREA_NAME[m[1]] = m[3].split("->").pop().trim();
    }
  }
}
const RACE = { Human: 1, Orc: 2, Dwarf: 4, NightElf: 8, Scourge: 16, Tauren: 32, Gnome: 64, Troll: 128 };

function quest(id) {
  const q = db.quests[id];
  if (!q) return null;
  const started = q[2] || {}, finished = q[3] || {}, obj = q[10] || {};
  return {
    id: Number(id), name: q[1],
    startNpcs: arr(started[1]), startObjects: arr(started[2]), startItems: arr(started[3]),
    endNpcs: arr(finished[1]), endObjects: arr(finished[2]),
    reqLevel: q[4] || 1, level: q[5] || 1, races: q[6] || 0, classes: q[7] || 0,
    objectivesText: arr(q[8]), triggerEnd: q[9] || null,
    creatureObj: arr(obj[1]).map((o) => ({ id: arr(o)[0], text: arr(o)[1] })),
    objectObj: arr(obj[2]).map((o) => ({ id: arr(o)[0], text: arr(o)[1] })),
    itemObj: arr(obj[3]).map((o) => ({ id: arr(o)[0], text: arr(o)[1] })),
    killCredit: arr(obj[5]).map((o) => ({ ids: arr(arr(o)[0]), base: arr(o)[1], text: arr(o)[2] })),
    preGroup: arr(q[12]), preSingle: arr(q[13]), exclusiveTo: arr(q[16]), zone: q[17],
    specialFlags: q[24] || 0, breadcrumbFor: q[27] || null, parent: q[25] || null,
  };
}

// spawns: { [areaId]: [[x,y], ...] }
function spawnsOf(kind, id) {
  const row = kind === "npc" ? db.npcs[id] : db.objects[id];
  if (!row) return {};
  const sp = kind === "npc" ? row[7] : row[4];
  const out = {};
  for (const zone of Object.keys(sp || {})) {
    out[zone] = arr(sp[zone]).map((p) => arr(p)).filter((p) => p.length === 2 && p[0] >= 0);
  }
  return out;
}
const npcName = (id) => (db.npcs[id] ? db.npcs[id][1] : "npc#" + id);
const objectName = (id) => (db.objects[id] ? db.objects[id][1] : "object#" + id);
const itemName = (id) => (db.items[id] ? db.items[id][1] : "item#" + id);
function itemSources(id) {
  const it = db.items[id];
  if (!it) return { npcs: [], objects: [] };
  return { npcs: arr(it[2]), objects: arr(it[3]) };
}

function allianceOk(q) { return !q.races || (q.races & 77) !== 0; }

// Drop rates from Questie's Wowhead-derived table (dev/.cache/foreverItemDrops.lua):
// { [itemId]: { [npcId]: percent } }. Only the first (Wowhead) table is read.
let DROPS = null;
function dropRates(itemId) {
  if (!DROPS) {
    DROPS = {};
    const f = path.join(__dirname, "..", ".cache", "foreverItemDrops.lua");
    if (fs.existsSync(f)) {
      const src = fs.readFileSync(f, "latin1");
      const start = src.indexOf("wowheadData = [[");
      const body = src.slice(start, src.indexOf("]]", start));
      let item = null;
      for (const line of body.split(/\r?\n/)) {
        let m = line.match(/^\s{4}\[(\d+)\] = \{/);
        if (m) { item = m[1]; DROPS[item] = {}; continue; }
        m = line.match(/^\s{8}\[(\d+)\] = ([\d.]+),/);
        if (m && item) DROPS[item][m[1]] = Number(m[2]);
      }
    }
  }
  return DROPS[itemId] || {};
}

module.exports = { db, arr, quest, dropRates, spawnsOf, npcName, objectName, itemName, itemSources, allianceOk, AREA_TO_MAP, AREA_NAME, RACE };
