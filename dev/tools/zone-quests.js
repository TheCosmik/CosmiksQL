// Lists Alliance quests whose giver stands in an area, sorted by level, for route authoring.
// usage: node zone-quests.js <areaId> [maxLevel]
const D = require("./db");
const area = String(process.argv[2]);
const maxLevel = Number(process.argv[3] || 99);
const rows = [];
for (const id of Object.keys(D.db.quests)) {
  const q = D.quest(id);
  if (!D.allianceOk(q) || q.classes || (q.specialFlags & 1) || q.level > maxLevel) continue;
  let where = null;
  for (const n of q.startNpcs) { const s = D.spawnsOf("npc", n)[area]; if (s && s.length) { where = `${D.npcName(n)} ${s[0][0].toFixed(1)},${s[0][1].toFixed(1)}`; break; } }
  if (!where) for (const o of q.startObjects) { const s = D.spawnsOf("object", o)[area]; if (s && s.length) { where = `[obj] ${D.objectName(o)} ${s[0][0].toFixed(1)},${s[0][1].toFixed(1)}`; break; } }
  if (!where && q.startItems.length && String(q.zone) === area) where = `[item] ${D.itemName(q.startItems[0])}`;
  if (!where) continue;
  const end = q.endNpcs.map(D.npcName).concat(q.endObjects.map(D.objectName)).join("/");
  // Elite targets (npc rank > 0) usually mean a group quest.
  const targets = q.creatureObj.map((o) => o.id).concat(q.itemObj.flatMap((o) => D.itemSources(o.id).npcs.slice(0, 4)));
  const elite = targets.some((n) => D.db.npcs[n] && D.db.npcs[n][6] > 0) ? " [ELITE]" : "";
  const objZones = new Set();
  for (const n of targets) for (const z of Object.keys(D.spawnsOf("npc", n))) objZones.add(z);
  const inst = [...objZones].some((z) => !D.AREA_TO_MAP[z]) && ![...objZones].some((z) => D.AREA_TO_MAP[z]) ? " [DUNGEON]" : "";
  const races = q.races && (q.races & 77) !== 77 ? " races=" + q.races : "";
  const pre = (q.preSingle.length ? " pre1=" + q.preSingle.join("|") : "") + (q.preGroup.length ? " preAll=" + q.preGroup.join("+") : "");
  const xp = D.db.xp[q.id] ? " xp" + D.db.xp[q.id][1] : "";
  rows.push([q.level, `${q.level}/${q.reqLevel}  ${q.id}  ${q.name}  <${where}> -> ${end}${pre}${races}${xp}${elite}${inst}${q.breadcrumbFor ? " breadcrumb->" + q.breadcrumbFor : ""}`]);
}
rows.sort((a, b) => a[0] - b[0]).forEach((r) => console.log(r[1]));
