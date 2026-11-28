-- Records your real level and XP when you enter each route section and at each level-up, so the
-- route builder's level estimate can be calibrated against actual play (dev/tools/calibrate.js
-- reads it from SavedVariables). Stored per character in CosmiksQLCharDB.progress.
local _, ns = ...
local P = { lastRoute = nil }
ns.Progress = P

local MAX_ENTRIES = 1000

local function Add(kind)
    local s = ns.Engine:Current()
    local max = UnitXPMax("player")
    local log = ns.char.progress
    log[#log + 1] = {
        t = time(),
        ev = kind,
        lvl = ns:Level(),
        xp = max and max > 0 and math.floor(UnitXP("player") / max * 1000) / 1000 or 0,
        route = s and s.route and s.route.id or "done",
        step = ns.Engine.index,
    }
    while #log > MAX_ENTRIES do table.remove(log, 1) end
end

-- Called after every sync.
function P:OnRefresh()
    local s = ns.Engine:Current()
    local id = s and s.route and s.route.id or "done"
    if id ~= self.lastRoute then
        self.lastRoute = id
        local log = ns.char.progress
        local last = log[#log]
        if not (last and last.ev == "section" and last.route == id) then Add("section") end
    end
end

function P:OnLevelUp() Add("level") end

function P:Print(count)
    local log = ns.char.progress
    if #log == 0 then ns.Print("No progress recorded yet.") return end
    for i = math.max(1, #log - (count or 10) + 1), #log do
        local e = log[i]
        ns.Print("%s %s: level %d (%d%%) at step %d", date("%m-%d %H:%M", e.t), e.ev == "level" and "level up" or ("entered " .. e.route),
            e.lvl, math.floor(e.xp * 100), e.step or 0)
    end
end
