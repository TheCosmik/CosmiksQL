// Builds Routes/<Flavor>/*.lua from the route source files in dev/routes/.
//
// For every step it looks up, in Questie's data for the target client:
//   accept / turnin: where the quest giver / turn-in NPC or object stands
//   complete: the densest cluster of the mobs, objects or loot sources the quest needs
// and it simulates the run (quest log, prerequisites, race limits, quest XP and kill XP)
// so mistakes in the route order show up as errors before anything reaches the game.
//
// usage: node build-routes.js [forever|classic]
const fs = require("fs");
const path = require("path");
process.env.CQH_FLAVOR = process.argv[2] || process.env.CQH_FLAVOR || "forever";
const D = require("./db");

const FLAVOR = process.env.CQH_FLAVOR;
const OUT_DIR = path.join(__dirname, "..", "..", "Routes", FLAVOR === "forever" ? "Forever" : "Classic");
const REPORT_DIR = path.join(__dirname, "..", "reports");
// Extra kills per objective area (mobs on the way, around and respawning). Calibrated so the
// 1-20 Human route lands near 19 before its final grind, which matches standard routes.
const INCIDENTAL_KILLS = 10;
// Scales all kill XP. Tuned against real play by dev/tools/calibrate.js (dev/calibration.json);
// CQH_KILL_MULT overrides it for a single run.
const CALIBRATION = (() => { try { return JSON.parse(fs.readFileSync(path.join(__dirname, "..", "calibration.json"), "utf8")); } catch { return {}; } })();
const KILL_MULT = Number(process.env.CQH_KILL_MULT || CALIBRATION.killMult || 1);
// XP needed to go from level i to i+1 (Classic Era values; 31+ are approximate).
const XP_TO_LEVEL = [0, 400, 900, 1400, 2100, 2800, 3600, 4500, 5400, 6500, 7600, 8800, 10100, 11400, 12900, 14400, 16000, 17700, 19400, 21300, 23200,
  25200, 27300, 29400, 31700, 34000, 36400, 38900, 41400, 44300, 47400, 50800, 54500, 58600, 62800, 67100, 71600, 76100, 80800, 85700, 90700,
  95800, 101000, 106300, 111800, 117500, 123200, 129100, 135100, 141200, 147500, 153900, 160400, 167100, 173900, 180800, 187900, 195000, 202300, 209800];

// ---------------------------------------------------------------- location helpers
const dist = (a, b) => Math.hypot(a[0] - b[0], a[1] - b[1]);

function spawnsIn(kind, id, preferArea) {
  const all = D.spawnsOf(kind, id);
  const areas = Object.keys(all).filter((z) => D.AREA_TO_MAP[z] && all[z].length);
  if (!areas.length) return null;
  const area = areas.includes(String(preferArea)) ? String(preferArea) : areas[0];
  return { area: Number(area), points: all[area] };
}

// Nearest spawn of the first NPC/object that has one; prefers the route's zone.
function standingAt(npcs, objects, area, prev) {
  const cands = [];
  for (const n of npcs) { const s = spawnsIn("npc", n, area); if (s) cands.push({ ...s, name: D.npcName(n) }); }
  for (const o of objects) { const s = spawnsIn("object", o, area); if (s) cands.push({ ...s, name: D.objectName(o) }); }
  if (!cands.length) return null;
  const pick = cands.find((c) => c.area === area) || cands[0];
  let best = pick.points[0];
  if (prev && prev.area === pick.area) for (const p of pick.points) if (dist(p, prev.at) < dist(best, prev.at)) best = p;
  return { area: pick.area, at: best, name: pick.name };
}

// Densest group of points; among nearly-as-dense groups, the one closest to where you are.
function cluster(byArea, area, prev) {
  const zones = Object.keys(byArea).filter((z) => D.AREA_TO_MAP[z] && byArea[z].length);
  if (!zones.length) return null;
  zones.sort((a, b) => byArea[b].length - byArea[a].length);
  const z = zones.includes(String(area)) ? String(area) : zones[0];
  const pts = byArea[z];
  const R = 5;
  const scored = pts.map((p) => ({ p, n: pts.filter((q) => dist(p, q) <= R) }));
  const max = Math.max(...scored.map((s) => s.n.length));
  let good = scored.filter((s) => s.n.length >= Math.max(1, max * 0.6));
  if (prev && prev.area === Number(z)) good.sort((a, b) => dist(a.p, prev.at) - dist(b.p, prev.at));
  else good.sort((a, b) => b.n.length - a.n.length);
  const n = good[0].n;
  const at = [n.reduce((s, q) => s + q[0], 0) / n.length, n.reduce((s, q) => s + q[1], 0) / n.length];
  return { area: Number(z), at };
}

function addSpawns(acc, all) {
  for (const z of Object.keys(all)) (acc[z] = acc[z] || []).push(...all[z]);
}

function objectivePoints(q) {
  const acc = {};
  const names = [];
  for (const o of q.creatureObj) { addSpawns(acc, D.spawnsOf("npc", o.id)); names.push(D.npcName(o.id)); }
  for (const k of q.killCredit) for (const id of k.ids) { addSpawns(acc, D.spawnsOf("npc", id)); names.push(D.npcName(id)); }
  for (const o of q.objectObj) { addSpawns(acc, D.spawnsOf("object", o.id)); names.push(D.objectName(o.id)); }
  for (const o of q.itemObj) {
    const src = D.itemSources(o.id);
    for (const n of src.npcs) addSpawns(acc, D.spawnsOf("npc", n));
    for (const ob of src.objects) addSpawns(acc, D.spawnsOf("object", ob));
    names.push(D.itemName(o.id));
  }
  if (q.triggerEnd) {
    const te = q.triggerEnd, coords = te[2] || {};
    for (const z of Object.keys(coords)) (acc[z] = acc[z] || []).push(...D.arr(coords[z]).map(D.arr));
  }
  return { acc, names };
}

// ---------------------------------------------------------------- XP model
function questXP(id, charLevel) {
  const row = D.db.xp[id];
  if (!row) return 0;
  const [qLevel, xp] = row;
  const mult = Math.min(10, Math.max(1, 2 * (qLevel - charLevel) + 20));
  return Math.round((xp * mult) / 10);
}
function mobXP(mobLevel, charLevel) {
  const diff = mobLevel - charLevel;
  const base = charLevel * 5 + 45;
  if (diff >= 0) return Math.round(base * (1 + 0.05 * Math.min(diff, 4)));
  const gray = charLevel <= 5 ? 0 : charLevel <= 39 ? charLevel - Math.floor(charLevel / 10) - 5 : charLevel - 1 - Math.floor(charLevel / 5);
  if (mobLevel <= gray) return 0;
  const zd = charLevel < 8 ? 5 : charLevel < 10 ? 6 : charLevel < 12 ? 7 : charLevel < 16 ? 8 : charLevel < 20 ? 9 : 11;
  return Math.round(base * (1 + diff / zd));
}
// Kills a "complete" step costs: counts parsed from the objective text; loot needs ~1.7 kills each.
function killsFor(q) {
  const text = q.objectivesText.join(" ");
  const nums = [...text.matchAll(/\b(\d+)\b/g)].map((m) => Number(m[1])).filter((n) => n > 0 && n < 40);
  const total = nums.reduce((s, n) => s + n, 0) || (q.creatureObj.length + q.itemObj.length) * 6;
  const lootFactor = q.itemObj.length && !q.creatureObj.length ? 1.7 : 1;
  const mobs = [];
  for (const o of q.creatureObj) mobs.push(o.id);
  for (const o of q.itemObj) mobs.push(...D.itemSources(o.id).npcs.slice(0, 3));
  const levels = mobs.map((m) => D.db.npcs[m]).filter(Boolean).map((n) => (n[4] + n[5]) / 2);
  const lvl = levels.length ? levels.reduce((a, b) => a + b, 0) / levels.length : 0;
  return { kills: q.objectObj.length && !mobs.length ? 0 : Math.round(total * lootFactor), mobLevel: lvl };
}

// ---------------------------------------------------------------- build
const issues = [];
const err = (ctx, msg) => issues.push(`ERROR ${ctx}: ${msg}`);
const warn = (ctx, msg) => issues.push(`warn  ${ctx}: ${msg}`);
const fmt = (n) => Math.round(n * 10) / 10;
const lua = (s) => '"' + String(s).replace(/\\/g, "\\\\").replace(/"/g, '\\"') + '"';

// ---------------------------------------------------------------- auto-fill
const SKIP_NAMES = /Warsong|Arathi Basin|Care Package|Brigadier|Signets|Present|Gift|Darkmoon|Lunar|Leather|Imperial Plate|Anachronos|Path of the|Commission|Cenarion Battle|Elder |Winter Veil|Hallow|Midsummer|Noblegarden|Brewfest|Love is|Children|Naxxramas|Attunement|Onyxia|Molten Core|Blackwing|Scholomance|Stratholme|Dire Maul|Blackrock Spire|Blackrock Depths|Zul'Gurub|Ahn'Qiraj|Uldaman|Maraudon|Sunken Temple|Zul'Farrak|Razorfen|Gnomeregan|Deadmines|Scarlet Monastery|Shadowfang|Wailing Caverns|Blackfathom|Stockade/i;
// Quests auto-fill should never pick, with the reason.
const SKIP_IDS = new Set([
  4766, // Mayara Brightwing: 660 XP delivery whose only follow-up is a Blackrock dungeon quest
]);
const isElite = (npcId) => D.db.npcs[npcId] && D.db.npcs[npcId][6] > 0;
// questId -> quests that list it as a prerequisite.
const UNLOCKS = {};
for (const id of Object.keys(D.db.quests)) {
  const q = D.quest(id);
  for (const p of q.preSingle.concat(q.preGroup)) (UNLOCKS[p] = UNLOCKS[p] || []).push(q.id);
}

// How many zones ahead a quest may be carried before its objectives / turn-in are reached.
const MAX_AHEAD = 8;

// Areas where any of these NPCs/objects stand.
function areasOf(npcs, objects) {
  const set = new Set();
  for (const n of npcs) for (const [z, pts] of Object.entries(D.spawnsOf("npc", n))) if (pts.length && D.AREA_TO_MAP[z]) set.add(z);
  for (const o of objects) for (const [z, pts] of Object.entries(D.spawnsOf("object", o))) if (pts.length && D.AREA_TO_MAP[z]) set.add(z);
  return set;
}

// First route segment at or after `from` (and within MAX_AHEAD of `start`) in one of these areas.
function segFor(segs, areas, from, start) {
  for (let j = from; j < segs.length && j - start <= MAX_AHEAD; j++) if (areas.has(String(segs[j].area))) return j;
  return -1;
}

// Solo quests you can pick up here, now, at a level where they're still worth doing. The
// objectives and turn-in may be in this zone or in one of the next few zones on the route; each
// candidate says which segment its objectives (objSeg) and turn-in (endSeg) belong to.
function fillCandidates(seg, segIndex, segs, st, used, raceMask) {
  const area = String(seg.area);
  const out = [];
  const why = {}; const no = (r) => { why[r] = (why[r] || 0) + 1; };
  for (const id of Object.keys(D.db.quests)) {
    const qid = Number(id);
    if (used.has(qid) || st.turnedIn.has(qid) || st.log.has(qid)) continue;
    const q = D.quest(id);
    if (!q || !D.allianceOk(q) || (q.races && !(q.races & raceMask)) || q.classes || (q.specialFlags & 3)) continue;
    const raw = D.db.quests[id];
    const starterSrc = !q.startNpcs.length && !q.startObjects.length && q.startItems.length ? D.itemSources(q.startItems[0]) : null;
    const gz = [
      ...q.startNpcs.map((n) => D.spawnsOf("npc", n)), ...q.startObjects.map((o) => D.spawnsOf("object", o)),
      ...(starterSrc ? [...starterSrc.npcs.map((n) => D.spawnsOf("npc", n)), ...starterSrc.objects.map((o) => D.spawnsOf("object", o))] : []),
    ].some((sp) => sp[area]);
    if (!gz) continue;
    if (q.reqLevel >= 60) { no("level"); continue; } // level 60 quests are raid/endgame content
    if (SKIP_IDS.has(qid)) continue;
    // raw[21] (required source items) is fine: those are usually handed to you by the giver, and the
    // objective-location check below still has to pass.
    if (raw[18] || q.parent || SKIP_NAMES.test(q.name)) { no("skill/items/parent/name"); continue; } // professions, extra items, sub-quests
    // From 45 up, unlocking a zone's quests with a short grind beats grinding at the end.
    const reach = st.level >= 45 ? 3 : 2;
    // A low quest still counts when it unlocks a follow-up that is worth doing (e.g. a delivery
    // that opens a zone's chain).
    const tooLow = q.level < st.level - 5 && !(UNLOCKS[q.id] || []).some((f) => D.quest(f).level >= st.level - 5);
    if (q.reqLevel > st.level + reach || tooLow || q.level > st.level + reach + 3) { no("level"); continue; }
    // Only grind 2+ levels up for a quest that pays for it (at least 2% of the level).
    if (q.reqLevel >= st.level + 2 && ((D.db.xp[q.id] || [])[1] || 0) < 0.02 * XP_TO_LEVEL[Math.min(st.level, 59)]) { no("level"); continue; }
    if (seg.fill.max && q.level > seg.fill.max) continue;
    if (q.preGroup.length && !q.preGroup.every((p) => st.turnedIn.has(p))) { no("prereq"); continue; }
    if (q.preSingle.length && !q.preSingle.some((p) => st.turnedIn.has(p))) { no("prereq"); continue; }
    if (q.exclusiveTo.some((x) => st.turnedIn.has(x) || st.log.has(x) || used.has(x))) continue;
    // Item-started: only when the starter comes from an object (guaranteed) or one or two named,
    // non-elite mobs in this zone (named drops are near-certain).
    let itemGiver = null;
    if (!q.startNpcs.length && !q.startObjects.length) {
      const src = q.startItems.length ? D.itemSources(q.startItems[0]) : { npcs: [], objects: [] };
      const okNpcs = src.npcs.length >= 1 && src.npcs.length <= 2 && !src.npcs.some(isElite);
      if (!(src.objects.length || okNpcs)) continue;
      const acc = {};
      src.npcs.forEach((n) => addSpawns(acc, D.spawnsOf("npc", n)));
      src.objects.forEach((o) => addSpawns(acc, D.spawnsOf("object", o)));
      if (!(acc[area] && acc[area].length)) continue;
      itemGiver = cluster({ [area]: acc[area] }, seg.area, null);
      if (!itemGiver) continue;
    }
    const giver = itemGiver || standingAt(q.startNpcs, q.startObjects, seg.area, null);
    if (!giver || String(giver.area) !== area) continue;
    const targets = q.creatureObj.map((o) => o.id).concat(q.itemObj.flatMap((o) => D.itemSources(o.id).npcs));
    // Elite targets are fine once they are 3+ levels below you (normal elites only, not bosses).
    const hardElite = (n) => isElite(n) && !(D.db.npcs[n][6] === 1 && D.db.npcs[n][5] <= st.level - 3);
    if (targets.some(hardElite) || q.killCredit.some((k) => k.ids.some(hardElite))) { no("elite"); continue; }
    const hasObj = q.creatureObj.length || q.itemObj.length || q.objectObj.length || q.killCredit.length || q.triggerEnd;
    let obj = null;
    let objSeg = segIndex;
    if (hasObj) {
      const { acc } = objectivePoints(q);
      // Every objective needs locations, all in one zone that the route visits soon.
      const parts = [
        ...q.creatureObj.map((o) => D.spawnsOf("npc", o.id)),
        ...q.objectObj.map((o) => D.spawnsOf("object", o.id)),
        ...q.itemObj.map((o) => { const s = D.itemSources(o.id); const a = {}; s.npcs.forEach((n) => addSpawns(a, D.spawnsOf("npc", n))); s.objects.forEach((b) => addSpawns(a, D.spawnsOf("object", b))); return a; }),
        ...q.killCredit.map((k) => { const a = {}; k.ids.forEach((n) => addSpawns(a, D.spawnsOf("npc", n))); return a; }),
      ];
      if (q.triggerEnd) { const a = {}; for (const [z, pts] of Object.entries(q.triggerEnd[2] || {})) a[z] = D.arr(pts).map(D.arr); parts.push(a); }
      const common = new Set(Object.keys(acc).filter((z) => D.AREA_TO_MAP[z] && parts.every((p) => p[z] && p[z].length)));
      objSeg = segFor(segs, common, segIndex, segIndex);
      if (objSeg < 0) { no("objective elsewhere/missing"); continue; }
      const objArea = String(segs[objSeg].area);
      obj = cluster({ [objArea]: acc[objArea] }, segs[objSeg].area, null);
      if (!obj) continue;
    }
    const endSeg = segFor(segs, areasOf(q.endNpcs, q.endObjects), objSeg, segIndex);
    if (endSeg < 0) { no("ender elsewhere"); continue; }
    const ender = standingAt(q.endNpcs, q.endObjects, segs[endSeg].area, null);
    if (!ender) continue;
    out.push({ q, giver: giver.at, ender: ender.at, obj: obj && obj.at, objSeg, endSeg });
  }
  if (process.env.CQH_DEBUG_FILL) console.log("fill", seg.id, "level", st.level, "took", out.length, JSON.stringify(why));
  return out;
}

// Nearest-neighbour ordering from where you are.
function tour(items, start, pos) {
  const left = items.slice();
  const order = [];
  let here = start ? start.at : null;
  while (left.length) {
    let bi = 0;
    if (here) {
      let bd = Infinity;
      left.forEach((it, i) => { const d = dist(pos(it), here); if (d < bd) { bd = d; bi = i; } });
    }
    const [it] = left.splice(bi, 1);
    order.push(it);
    here = pos(it);
  }
  return order;
}

function buildPath(pathId, pathDef) {
  const raceMask = pathDef.races.reduce((m, r) => m | D.RACE[r], 0);
  const st = { level: 1, xp: 0, log: new Set(), done: new Set(), turnedIn: new Set(), grindXP: 0, questXP: 0, killXP: 0 };
  const out = [];
  const report = [];
  let prev = null;

  const gain = (amount) => {
    st.xp += amount;
    while (st.level < 60 && st.xp >= XP_TO_LEVEL[st.level]) { st.xp -= XP_TO_LEVEL[st.level]; st.level++; }
  };
  const levelStr = () => st.level >= 60 ? "60.00" : `${st.level}.${String(Math.floor((st.xp / XP_TO_LEVEL[st.level]) * 100)).padStart(2, "0")}`;

  // Every quest written by hand anywhere in this path; auto-fill never adds these.
  const used = new Set(pathDef.segments.flatMap((sg) => sg.steps).filter((s) => s.qid).map((s) => s.qid));
  // segment index -> quest parts (complete / turn-in) queued there by auto-fill in an earlier zone.
  const pending = {};

  pathDef.segments.forEach((seg, segIndex) => {
    const steps = [];
    const processStep = (s, i) => {
      // If questing alone leaves you under-leveled for the next pickup, grind right here first.
      // Placed just before the quest that needs it (not at the zone entrance), and skipped in
      // game when you're already high enough.
      const gq = s.type === "accept" && D.quest(s.qid);
      if (gq && gq.reqLevel > st.level && prev) {
        let xpNeeded = 0;
        while (st.level < gq.reqLevel) { xpNeeded += XP_TO_LEVEL[st.level] - st.xp; gain(XP_TO_LEVEL[st.level] - st.xp); }
        st.grindXP += xpNeeded;
        steps.push({
          type: "grind", level: gq.reqLevel, map: D.AREA_TO_MAP[prev.area], x: fmt(prev.at[0]), y: fmt(prev.at[1]),
          note: `Grind to level ${gq.reqLevel} on mobs nearby - ${gq.name} needs it. Skipped automatically if you're already there.`,
        });
        report.push(`${levelStr().padStart(6)}  ${seg.id.padEnd(18)} grind    level ${gq.reqLevel} (auto: for ${gq.name})`);
      }
      const ctx = `${pathId}/${seg.id}#${i + 1}`;
      const step = { type: s.type };
      let q = null;
      if (s.qid) {
        q = D.quest(s.qid);
        if (!q) { err(ctx, `quest ${s.qid} not in ${FLAVOR} data`); return; }
        if (s.name && s.name.toLowerCase() !== q.name.toLowerCase()) err(ctx, `quest ${s.qid} is "${q.name}", not "${s.name}"`);
        step.qid = q.id; step.quest = q.name; step.ql = q.level;
        if (q.races && !(q.races & raceMask)) err(ctx, `${q.name} is not available to ${pathDef.races.join("/")}`);
      }
      let loc = null;

      if (s.type === "accept") {
        if (st.log.has(q.id) || st.turnedIn.has(q.id)) err(ctx, `${q.name} accepted twice`);
        if (q.preGroup.length && !q.preGroup.every((p) => st.turnedIn.has(p))) err(ctx, `${q.name} needs all of [${q.preGroup.map((p) => D.quest(p)?.name || p).join(", ")}] turned in first`);
        if (q.preSingle.length && !q.preSingle.some((p) => st.turnedIn.has(p))) err(ctx, `${q.name} needs one of [${q.preSingle.map((p) => D.quest(p)?.name || p).join(", ")}] turned in first`);
        if (q.parent && !st.log.has(q.parent)) err(ctx, `${q.name} needs parent quest ${q.parent} in the log`);
        for (const x of q.exclusiveTo) if (st.log.has(x) || st.turnedIn.has(x)) err(ctx, `${q.name} is exclusive with ${x}`);
        if (q.reqLevel > st.level) err(ctx, `${q.name} needs level ${q.reqLevel}, simulated level is ${levelStr()}`);
        st.log.add(q.id);
        if (st.log.size > 20) err(ctx, `quest log over 20 (${st.log.size})`);
        if (q.startItems.length && !q.startNpcs.length && !q.startObjects.length) {
          const src = D.itemSources(q.startItems[0]);
          const acc = {};
          src.npcs.forEach((n) => addSpawns(acc, D.spawnsOf("npc", n)));
          src.objects.forEach((o) => addSpawns(acc, D.spawnsOf("object", o)));
          loc = cluster(acc, seg.area, prev);
          step.note = `Loot ${D.itemName(q.startItems[0])} and right-click it to start the quest.`;
        } else {
          loc = standingAt(q.startNpcs, q.startObjects, seg.area, prev);
          if (loc) step.npc = loc.name;
        }
        if (q.reqLevel > 1) step.lvl = q.reqLevel;
      } else if (s.type === "complete") {
        if (!st.log.has(q.id)) err(ctx, `complete ${q.name} but it isn't in the log`);
        const { acc, names } = objectivePoints(q);
        loc = cluster(acc, seg.area, prev);
        if (!loc && !s.at) warn(ctx, `no objective locations for ${q.name} - set at:[x,y]`);
        step.note = (q.objectivesText[0] || "").replace(/,? ?(then )?(and )?(return|report|bring|go back|speak)[^.]*\.?$/i, ".").replace(/\.\.$/, ".").trim();
        if (!q.creatureObj.length && !q.itemObj.length && !q.objectObj.length && !q.killCredit.length && !q.triggerEnd) warn(ctx, `${q.name} has no objectives; complete step is pointless`);
        const k = killsFor(q);
        for (let n = 0; n < k.kills; n++) { const m = mobXP(k.mobLevel || st.level, st.level) * KILL_MULT; st.killXP += m; gain(m); }
        // Mobs you can't avoid on the way to and around each objective area.
        for (let n = 0; n < INCIDENTAL_KILLS; n++) { const m = mobXP(st.level, st.level) * KILL_MULT; st.killXP += m; gain(m); }
        st.done.add(q.id);
      } else if (s.type === "turnin") {
        if (!st.log.has(q.id)) err(ctx, `turn in ${q.name} but it isn't in the log`);
        const hasObj = q.creatureObj.length || q.itemObj.length || q.objectObj.length || q.killCredit.length || q.triggerEnd;
        if (hasObj && !st.done.has(q.id)) err(ctx, `turn in ${q.name} before completing it`);
        loc = standingAt(q.endNpcs, q.endObjects, seg.area, prev);
        if (loc) step.npc = loc.name;
        st.log.delete(q.id);
        st.turnedIn.add(q.id);
        { const qx = questXP(q.id, st.level); st.questXP += qx; gain(qx); }
        if (s.reward) step.reward = s.reward;
      } else if (s.type === "grind") {
        step.level = s.level;
        const before = st.level;
        let need = 0;
        while (st.level < s.level) { const left = XP_TO_LEVEL[st.level] - st.xp; need += left; gain(left); }
        if (before >= s.level) warn(ctx, `grind to ${s.level} not needed (simulated ${levelStr()})`);
        st.grindXP += need;
        step.note = s.note || `Grind until level ${s.level}.`;
        // (XP estimates stay in dev/reports; the in-game text leaves them out.)
      } else if (s.type === "goto") {
        step.text = s.text;
      }

      if (s.npcId) {
        loc = standingAt([s.npcId], [], seg.area, prev);
        if (!loc) err(ctx, `NPC ${s.npcId} has no spawn in the data`);
        else step.npc = loc.name;
      }
      if (s.at) loc = { area: s.area || seg.area, at: s.at };
      if (!loc && (s.type === "grind" || s.type === "goto")) loc = prev;
      if (!loc) { err(ctx, `no location for ${s.type} ${q ? q.name : ""}`); return; }
      if (!D.AREA_TO_MAP[loc.area]) { err(ctx, `area ${loc.area} has no uiMapID mapping`); return; }
      step.map = D.AREA_TO_MAP[loc.area];
      step.x = fmt(loc.at[0]); step.y = fmt(loc.at[1]);
      if (s.note) step.note = s.note;
      if (s.npc) step.npc = s.npc;
      prev = { area: loc.area, at: loc.at };
      steps.push(step);
      report.push(`${levelStr().padStart(6)}  ${seg.id.padEnd(18)} ${s.type.padEnd(8)} ${(step.quest || step.text || ("level " + (step.level || ""))).padEnd(40)} ${(step.npc || "").padEnd(28)} ${D.AREA_NAME[loc.area] || loc.area} ${step.x},${step.y}${s.auto ? "  (auto)" : ""}`);
    };
    // A zone's closing travel or grind step stays last, after any auto-filled quests.
    const manual = seg.steps.slice();
    const mine = pending[segIndex] || [];
    const tail = (seg.fill || mine.length) && manual.length && ["goto", "grind"].includes(manual[manual.length - 1].type) ? manual.pop() : null;
    manual.forEach(processStep);
    let n = manual.length;

    // Quests picked up in an earlier zone whose objectives / turn-in are here.
    const doPending = (type) => {
      const items = mine.filter((p) => p.type === type && st.log.has(p.c.q.id));
      for (const p of tour(items, prev, (p) => (type === "complete" ? p.c.obj : p.c.ender))) {
        processStep({ type, qid: p.c.q.id, auto: true }, n++);
      }
    };
    doPending("complete");
    doPending("turnin");

    // Auto-fill: add more quests in waves (pick up everything available, do this zone's
    // objectives nearest-first, turn in what ends here), repeating for chain follow-ups. Parts that
    // belong to a later zone are queued for it.
    if (seg.fill) {
      for (let wave = 0; wave < 8; wave++) {
        const room = 20 - st.log.size;
        if (room <= 0) break;
        let cands = fillCandidates(seg, segIndex, pathDef.segments, st, used, raceMask);
        if (!cands.length) break;
        cands = tour(cands, prev, (c) => c.giver).slice(0, room);
        cands.forEach((c) => used.add(c.q.id));
        for (const c of cands) processStep({ type: "accept", qid: c.q.id, auto: true }, n++);
        const here = (c, s) => s === segIndex;
        for (const c of tour(cands.filter((c) => c.obj && here(c, c.objSeg)), prev, (c) => c.obj)) processStep({ type: "complete", qid: c.q.id, auto: true }, n++);
        for (const c of tour(cands.filter((c) => here(c, c.endSeg)), prev, (c) => c.ender)) processStep({ type: "turnin", qid: c.q.id, auto: true }, n++);
        for (const c of cands) {
          if (c.obj && c.objSeg !== segIndex) (pending[c.objSeg] = pending[c.objSeg] || []).push({ type: "complete", c });
          if (c.endSeg !== segIndex) (pending[c.endSeg] = pending[c.endSeg] || []).push({ type: "turnin", c });
        }
      }
    }
    if (tail) processStep(tail, seg.steps.length);
    out.push({ seg, steps, order: segIndex + 1 });
  });

  if (st.log.size) warn(pathId, `still in log at the end: ${[...st.log].map((id) => D.quest(id).name).join(", ")}`);

  // For level-based skipping: which later route quests each accepted quest unlocks. The addon
  // keeps an outleveled quest on the route while something it unlocks is still worth doing.
  const accepts = out.flatMap((o) => o.steps).filter((s) => s.type === "accept");
  accepts.forEach((s, i) => {
    const unlocks = accepts.slice(i + 1).filter((r) => {
      const rq = D.quest(r.qid);
      return rq.preSingle.includes(s.qid) || rq.preGroup.includes(s.qid);
    }).map((r) => r.qid);
    if (unlocks.length) s.unlocks = [...new Set(unlocks)];
  });
  report.push(`\nEnd: level ${levelStr()}, quest XP ${Math.round(st.questXP)}, kill XP ${Math.round(st.killXP)}, grind XP ${Math.round(st.grindXP)}`);
  return { out, report, raceMask, final: levelStr() };
}

function emit(pathId, pathDef, built) {
  const lines = [
    `-- GENERATED by dev/tools/build-routes.js (${FLAVOR} data) from dev/routes/${pathDef.file}. Edit the source, not this file.`,
    "local _, ns = ...",
    "",
  ];
  const races = pathDef.races.map((r) => `${r} = true`).join(", ");
  for (const { seg, steps, order } of built.out) {
    const map = D.AREA_TO_MAP[seg.area];
    lines.push("ns:RegisterRoute({");
    lines.push(`    id = ${lua(pathId + "_" + seg.id)}, name = ${lua(seg.name)}, faction = "Alliance",`);
    lines.push(`    races = { ${races} }, order = ${order}, map = ${map},`);
    lines.push(`    steps = {`);
    for (const st of steps) {
      const f = [`type = ${lua(st.type)}`];
      if (st.qid) f.push(`qid = ${st.qid}`, `quest = ${lua(st.quest)}`, `ql = ${st.ql}`);
      if (st.unlocks) f.push(`unlocks = { ${st.unlocks.join(", ")} }`);
      if (st.npc) f.push(`npc = ${lua(st.npc)}`);
      if (st.text) f.push(`text = ${lua(st.text)}`);
      if (st.level) f.push(`level = ${st.level}`);
      if (st.map !== map) f.push(`map = ${st.map}`);
      f.push(`x = ${st.x}`, `y = ${st.y}`);
      if (st.lvl) f.push(`lvl = ${st.lvl}`);
      if (st.reward) f.push(`reward = ${st.reward}`);
      if (st.note) f.push(`note = ${lua(st.note)}`);
      lines.push(`        { ${f.join(", ")} },`);
    }
    lines.push(`    },`);
    lines.push(`})`);
    lines.push("");
  }
  return lines.join("\n");
}

// ---------------------------------------------------------------- main
const src = require(path.join(__dirname, "..", "routes"));
fs.mkdirSync(OUT_DIR, { recursive: true });
fs.mkdirSync(REPORT_DIR, { recursive: true });
const files = [];
for (const [pathId, pathDef] of Object.entries(src)) {
  if (process.env.CQH_PATH && process.env.CQH_PATH !== pathId) continue; // calibrate.js: one path only
  const built = buildPath(pathId, pathDef);
  const file = `${pathDef.luaName}.lua`;
  if (!process.env.CQH_DRYRUN) fs.writeFileSync(path.join(OUT_DIR, file), emit(pathId, pathDef, built));
  fs.writeFileSync(path.join(REPORT_DIR, `${FLAVOR}-${pathId}${process.env.CQH_DRYRUN ? ".dry" : ""}.txt`), built.report.join("\n"));
  files.push(file);
  const n = built.out.reduce((s, o) => s + o.steps.length, 0);
  console.log(`${pathId}: ${n} steps, ends at level ${built.final}`);
}
for (const i of issues) console.log(i);
console.log(issues.some((i) => i.startsWith("ERROR")) ? "BUILD HAS ERRORS" : "build ok");
console.log(`Wrote ${files.map((f) => path.join(path.basename(OUT_DIR), f)).join(", ")}`);
