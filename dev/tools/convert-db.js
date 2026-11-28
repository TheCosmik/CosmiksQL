// Converts Questie's Classic data files (dev/.cache/classic*DB.lua) into dev/.cache/db.json.
// The data is a "return { ... }" Lua table inside a long string; we evaluate it in a
// fengari VM with an empty environment (pure data, no functions available).
const fs = require("fs");
const path = require("path");
const { lua, lauxlib, lualib, to_luastring, to_jsstring } = require("fengari");

const cache = path.join(__dirname, "..", ".cache");
const SERIALIZE = `
local function ser(v, out)
  local t = type(v)
  if t == "table" then
    out[#out+1] = "{"
    local first = true
    for k, x in pairs(v) do
      if not first then out[#out+1] = "," end
      first = false
      out[#out+1] = string.format("%q:", tostring(k))
      ser(x, out)
    end
    out[#out+1] = "}"
  elseif t == "string" then
    out[#out+1] = string.format("%q", v):gsub("\\\\\\n", "\\\\n")
  elseif t == "number" then
    out[#out+1] = (v ~= v or v == math.huge or v == -math.huge) and "null" or string.format("%.14g", v)
  elseif t == "boolean" then
    out[#out+1] = tostring(v)
  else
    out[#out+1] = "null"
  end
end
local chunk = assert(load(DATA, "data", "t", {}))
local out = {}
ser(chunk(), out)
RESULT = table.concat(out)
`;

function convert(file, marker) {
  const src = fs.readFileSync(path.join(cache, file), "latin1");
  const start = src.indexOf(marker + " = [[");
  if (start < 0) throw new Error("marker not found in " + file);
  const bodyStart = src.indexOf("[[", start) + 2;
  const bodyEnd = src.indexOf("]]", bodyStart);
  const body = src.slice(bodyStart, bodyEnd);
  const L = lauxlib.luaL_newstate();
  lualib.luaL_openlibs(L);
  lua.lua_pushstring(L, to_luastring(body));
  lua.lua_setglobal(L, to_luastring("DATA"));
  if (lauxlib.luaL_dostring(L, to_luastring(SERIALIZE)) !== 0) throw new Error(lua.lua_tojsstring(L, -1));
  lua.lua_getglobal(L, to_luastring("RESULT"));
  const json = lua.lua_tojsstring(L, -1);
  // %q escapes are Lua-style; convert the few that differ from JSON.
  const fixed = json.replace(/\\(\d{1,3})/g, (_, n) => "\\u" + Number(n).toString(16).padStart(4, "0"));
  return JSON.parse(fixed);
}

// usage: node convert-db.js [forever|classic]   (Forever is the default target client)
const flavor = process.argv[2] || "forever";
const db = {
  flavor,
  quests: convert(`${flavor}QuestDB.lua`, "QuestieDB.questData"),
  npcs: convert(`${flavor}NpcDB.lua`, "QuestieDB.npcData"),
  objects: convert(`${flavor}ObjectDB.lua`, "QuestieDB.objectData"),
  items: convert(`${flavor}ItemDB.lua`, "QuestieDB.itemData"),
  xp: {},
};
// Quest XP: plain "[questId] = {level, xp}," lines.
const xpFile = path.join(cache, `${flavor}XP.lua`);
if (fs.existsSync(xpFile)) {
  for (const m of fs.readFileSync(xpFile, "latin1").matchAll(/\[(\d+)\] = \{(\d+), (\d+)\}/g)) {
    db.xp[m[1]] = [Number(m[2]), Number(m[3])];
  }
}
fs.writeFileSync(path.join(cache, `db-${flavor}.json`), JSON.stringify(db));
console.log("xp", Object.keys(db.xp).length);
for (const k of Object.keys(db)) console.log(k, Object.keys(db[k]).length);
