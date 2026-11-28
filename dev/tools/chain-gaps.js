// Which unused quest chains in a level band are worth adding by hand?
// usage: node chain-gaps.js <route lua file> [minLevel] [maxLevel]
const fs = require("fs");
const D = require("./db");
const [file, minL = 44, maxL = 56] = process.argv.slice(2);
const used = new Set([...fs.readFileSync(file, "utf8").matchAll(/qid = (\d+)/g)].map((m) => Number(m[1])));
const isElite = (n) => D.db.npcs[n] && D.db.npcs[n][6] > 0;
const SKIP = /Warsong|Arathi Basin|Care Package|Brigadier|Signets|Darkmoon|Anachronos|Path of the|Commission|Naxxramas|Onyxia|Molten|Blackwing|Scholomance|Stratholme|Dire Maul|Blackrock|Zul'Gurub|Uldaman|Maraudon|Sunken|Zul'Farrak|Razorfen/i;

function where(npcs, objs) {
  for (const [kind, ids] of [["npc", npcs], ["object", objs]]) for (const id of ids) {
    const sp = D.spawnsOf(kind, id);
    const z = Object.keys(sp).find((k) => D.AREA_TO_MAP[k] && sp[k].length);
    if (z) return `${D.AREA_NAME[z]} ${sp[z][0].map((v) => v.toFixed(0)).join(",")}`;
  }
  return "?";
}
const ok = (q) => D.allianceOk(q) && !q.classes && !(q.specialFlags & 3) && !D.db.quests[q.id][18] && !SKIP.test(q.name) && q.reqLevel < 60;
const solo = (q) => !q.creatureObj.some((o) => isElite(o.id)) && !q.itemObj.some((o) => D.itemSources(o.id).npcs.some(isElite));

// Walk back to the first unused quest of each chain.
function root(q, seen = new Set()) {
  const pre = q.preSingle.concat(q.preGroup).map(D.quest).filter(Boolean).filter((p) => !used.has(p.id) && ok(p));
  if (!pre.length || seen.has(q.id)) return q;
  seen.add(q.id);
  return root(pre[0], seen);
}

const chains = {};
for (const id of Object.keys(D.db.quests)) {
  const q = D.quest(id);
  if (!q || used.has(q.id) || !ok(q) || !solo(q) || q.level < minL || q.level > maxL) continue;
  const xp = (D.db.xp[id] || [])[1] || 0;
  const r = root(q);
  (chains[r.id] = chains[r.id] || { r, xp: 0, n: 0 });
  chains[r.id].xp += xp; chains[r.id].n++;
}
Object.values(chains).sort((a, b) => b.xp - a.xp).slice(0, 40).forEach(({ r, xp, n }) => {
  const pre = r.preSingle.concat(r.preGroup);
  console.log(`${String(xp).padStart(6)}xp ${String(n).padStart(2)}q  ${r.id} ${r.name} [${r.level}/${r.reqLevel}] start=${where(r.startNpcs, r.startObjects)}${r.startItems.length ? " (item)" : ""} end=${where(r.endNpcs, r.endObjects)}${pre.length ? " needs=" + pre.map((p) => p + (used.has(p) ? "(on route)" : "")).join("|") : ""}`);
});
