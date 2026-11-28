// Calibrates the route builder's level estimate against real play.
//
// CosmiksQL records your level each time you enter a route section (CosmiksQLCharDB.progress).
// This reads that from your SavedVariables, compares it with the builder's simulated level for
// the same sections, finds the kill-XP multiplier that makes them match, and writes it to
// dev/calibration.json. Rebuild the routes afterwards.
//
// usage: node calibrate.js [path to a character's SavedVariables\CosmiksQL.lua ...]
//        (no arguments: finds every character under the WoW Forever install)
const fs = require("fs");
const path = require("path");
const { execFileSync } = require("child_process");
const { lua, lauxlib, lualib, to_luastring } = require("fengari");

const WOW = process.env.CQH_WOW || "C:\\BO6\\World of Warcraft\\_forever_";
const DEV = path.join(__dirname, "..");

function findSavedVariables() {
  const out = [];
  const acct = path.join(WOW, "WTF", "Account");
  if (!fs.existsSync(acct)) return out;
  for (const a of fs.readdirSync(acct)) for (const realm of safeDirs(path.join(acct, a))) for (const ch of safeDirs(path.join(acct, a, realm))) {
    const f = path.join(acct, a, realm, ch, "SavedVariables", "CosmiksQL.lua");
    if (fs.existsSync(f)) out.push({ file: f, name: `${ch}-${realm}` });
  }
  return out;
}
function safeDirs(d) { try { return fs.readdirSync(d).filter((x) => fs.statSync(path.join(d, x)).isDirectory()); } catch { return []; } }

// Evaluate the SavedVariables file in an empty sandbox and pull out the progress log.
function readProgress(file) {
  const L = lauxlib.luaL_newstate();
  lualib.luaL_openlibs(L);
  const code = `
    local env = {}
    local chunk = assert(load(SRC, "sv", "t", env))
    chunk()
    local db = env.CosmiksQLCharDB or {}
    local out = {}
    for _, e in ipairs(db.progress or {}) do
      out[#out + 1] = string.format("%s|%s|%s|%s", tostring(e.ev), tostring(e.route), tostring(e.lvl), tostring(e.xp))
    end
    RESULT = table.concat(out, "\\n")`;
  lua.lua_pushstring(L, to_luastring(fs.readFileSync(file, "utf8")));
  lua.lua_setglobal(L, to_luastring("SRC"));
  if (lauxlib.luaL_dostring(L, to_luastring(code)) !== 0) throw new Error(lua.lua_tojsstring(L, -1));
  lua.lua_getglobal(L, to_luastring("RESULT"));
  return (lua.lua_tojsstring(L, -1) || "").split("\n").filter(Boolean).map((l) => {
    const [ev, route, lvl, xp] = l.split("|");
    return { ev, route, level: Number(lvl) + Number(xp) };
  });
}

// Simulated level when each section starts, from a builder report.
function simulatedEntries(reportFile) {
  const entries = {};
  for (const line of fs.readFileSync(reportFile, "utf8").split(/\r?\n/)) {
    const m = line.match(/^\s*([\d.]+)\s+(\S+)\s/);
    if (m && !(m[2] in entries)) entries[m[2]] = Number(m[1]);
  }
  return entries;
}

function simulate(pathId, mult) {
  execFileSync(process.execPath, [path.join(__dirname, "build-routes.js"), "forever"], {
    env: { ...process.env, CQH_PATH: pathId, CQH_DRYRUN: "1", CQH_KILL_MULT: String(mult) }, stdio: "ignore",
  });
  return simulatedEntries(path.join(DEV, "reports", `forever-${pathId}.dry.txt`));
}

// Observed entry level per section (first time each section was entered), grouped by race path.
const files = process.argv.slice(2).length ? process.argv.slice(2).map((f) => ({ file: f, name: path.basename(path.dirname(path.dirname(f))) })) : findSavedVariables();
if (!files.length) { console.log("No CosmiksQL SavedVariables found. Play a bit (and /reload or log out once), then run this again."); process.exit(0); }

const observed = {}; // pathId -> { segId: level }
for (const { file, name } of files) {
  const log = readProgress(file);
  const sections = log.filter((e) => e.ev === "section" && e.route !== "done");
  console.log(`${name}: ${log.length} records, ${sections.length} section entries`);
  for (const e of sections) {
    const i = e.route.indexOf("_");
    const pathId = e.route.slice(0, i), seg = e.route.slice(i + 1);
    (observed[pathId] = observed[pathId] || {});
    if (!(seg in observed[pathId])) observed[pathId][seg] = e.level;
  }
}

// The first section a character was seen in may have been entered mid-way; skip it.
const pairsFor = (pathId, sim) => Object.entries(observed[pathId]).slice(1).filter(([seg]) => seg in sim).map(([seg, lvl]) => ({ seg, real: lvl, sim: sim[seg] }));
const bias = (pathId, mult) => {
  const pairs = pairsFor(pathId, simulate(pathId, mult));
  return pairs.length ? pairs.reduce((s, p) => s + (p.sim - p.real), 0) / pairs.length : null;
};

const results = [];
for (const pathId of Object.keys(observed)) {
  const base = pairsFor(pathId, simulate(pathId, 1));
  if (base.length < 2) { console.log(`${pathId}: only ${base.length} usable sections so far - play through a few more zones first.`); continue; }
  // Higher multiplier -> higher simulated levels. Bisect for zero average difference.
  let lo = 0.5, hi = 4;
  for (let i = 0; i < 7; i++) {
    const mid = (lo + hi) / 2;
    if (bias(pathId, mid) > 0) hi = mid; else lo = mid;
  }
  const mult = Math.round(((lo + hi) / 2) * 100) / 100;
  const fitted = pairsFor(pathId, simulate(pathId, mult));
  console.log(`\n${pathId}: best kill-XP multiplier ${mult}`);
  console.log("  section".padEnd(24) + "real".padStart(7) + "  sim@1".padStart(8) + `  sim@${mult}`.padStart(10));
  for (const p of fitted) {
    const b = base.find((x) => x.seg === p.seg);
    console.log(`  ${p.seg.padEnd(22)}${p.real.toFixed(2).padStart(7)}${(b ? b.sim.toFixed(2) : "-").padStart(8)}${p.sim.toFixed(2).padStart(10)}`);
  }
  results.push({ pathId, mult, sections: fitted.length });
}

if (results.length) {
  const total = results.reduce((s, r) => s + r.sections, 0);
  const killMult = Math.round((results.reduce((s, r) => s + r.mult * r.sections, 0) / total) * 100) / 100;
  fs.writeFileSync(path.join(DEV, "calibration.json"), JSON.stringify({ killMult, basedOn: results, updated: new Date().toISOString() }, null, 2));
  console.log(`\nWrote dev/calibration.json (killMult ${killMult}). Rebuild: node tools/build-routes.js forever && node tools/build-routes.js classic`);
}
