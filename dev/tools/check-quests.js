// For route authoring: does the data have a giver, objective and turn-in location for each quest?
// usage: node check-quests.js 1234 5678 ...    (or a zone id with --zone 440 --min 40 --max 60)
const D = require("./db");

function where(kind, ids) {
  for (const id of ids) {
    const sp = D.spawnsOf(kind, id);
    const z = Object.keys(sp).find((k) => D.AREA_TO_MAP[k] && sp[k].length);
    if (z) return `${D.AREA_NAME[z]} ${sp[z][0].map((v) => v.toFixed(1)).join(",")}`;
  }
  return null;
}

function objectiveOk(q) {
  const has = (kind, id) => Object.keys(D.spawnsOf(kind, id)).some((z) => D.AREA_TO_MAP[z]);
  if (!q.creatureObj.length && !q.objectObj.length && !q.itemObj.length && !q.killCredit.length && !q.triggerEnd) return "none";
  const okC = q.creatureObj.every((o) => has("npc", o.id));
  const okO = q.objectObj.every((o) => has("object", o.id));
  const okI = q.itemObj.every((o) => { const s = D.itemSources(o.id); return s.npcs.some((n) => has("npc", n)) || s.objects.some((n) => has("object", n)); });
  const okK = q.killCredit.every((k) => k.ids.some((n) => has("npc", n)));
  return okC && okO && okI && okK ? "ok" : "MISSING";
}

function check(id) {
  const q = D.quest(id);
  if (!q) return `${id} not found`;
  const giver = where("npc", q.startNpcs) || where("object", q.startObjects) || (q.startItems.length ? "[item]" : null);
  const ender = where("npc", q.endNpcs) || where("object", q.endObjects);
  const obj = objectiveOk(q);
  const elite = q.creatureObj.some((o) => D.db.npcs[o.id] && D.db.npcs[o.id][6] > 0) ? " ELITE" : "";
  const status = giver && ender && obj !== "MISSING" && !elite ? "OK " : "BAD";
  return `${status} ${id} ${q.name} [${q.level}/${q.reqLevel}] give=${giver || "?"} obj=${obj} end=${ender || "?"} pre=${q.preSingle.concat(q.preGroup).join("|") || "-"} xp=${(D.db.xp[id] || [])[1] || "?"}${elite}`;
}

const args = process.argv.slice(2);
if (args[0] === "--zone") {
  const area = args[1], min = Number(args[3] || 1), max = Number(args[5] || 60);
  for (const id of Object.keys(D.db.quests)) {
    const q = D.quest(id);
    if (!D.allianceOk(q) || q.classes || (q.specialFlags & 1) || q.level < min || q.level > max) continue;
    const z = [...q.startNpcs.map((n) => D.spawnsOf("npc", n)), ...q.startObjects.map((o) => D.spawnsOf("object", o))].some((sp) => sp[area]);
    if (z) console.log(check(id));
  }
} else {
  for (const a of args) console.log(check(Number(a)));
}
