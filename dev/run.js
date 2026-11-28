// Runs dev/test.lua against the addon with a mocked WoW API (dev/mock.lua).
// usage (from dev/): node run.js ..
const fs = require("fs");
const path = require("path");
const { lua, lauxlib, lualib, to_luastring } = require("fengari");
const addon = path.resolve(process.argv[2] || "..");

// Load files in the order the Forever TOC lists them.
const toc = fs.readFileSync(path.join(addon, "CosmiksQL_Forever.toc"), "utf8");
const files = toc.split(/\r?\n/).map((l) => l.trim()).filter((l) => l && !l.startsWith("#"));

const L = lauxlib.luaL_newstate();
lualib.luaL_openlibs(L);
lua.lua_newtable(L);
files.forEach((f, i) => {
  lua.lua_pushstring(L, to_luastring(fs.readFileSync(path.join(addon, f.replace(/\\/g, path.sep)), "utf8")));
  lua.lua_setfield(L, -2, to_luastring(f));
});
lua.lua_setglobal(L, to_luastring("SRC"));
lua.lua_newtable(L);
files.forEach((f, i) => {
  lua.lua_pushstring(L, to_luastring(f));
  lua.lua_rawseti(L, -2, i + 1);
});
lua.lua_setglobal(L, to_luastring("FILES"));

for (const f of ["mock.lua", "test.lua"]) {
  const code = fs.readFileSync(path.join(__dirname, f));
  if (lauxlib.luaL_loadbuffer(L, code, null, to_luastring("@" + f)) !== 0 || lua.lua_pcall(L, 0, 0, 0) !== 0) {
    console.log("ERROR:", lua.lua_tojsstring(L, -1));
    process.exit(1);
  }
}
