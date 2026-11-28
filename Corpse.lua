-- Corpse arrow: while you're a ghost the arrow points at your body, and goes back to the route
-- (or your focus quest, or a found NPC) the moment you're alive again.
local _, ns = ...
local C = {}
ns.Corpse = C

local function IsGhost() return UnitIsGhost and UnitIsGhost("player") and true or false end

-- Your corpse's spot on the map you're on, or a map above it (the zone, then the continent).
-- What the game said, kept in CosmiksQLDB.corpseDebug while you're a ghost (for fixing).
local function Note(diag, text) diag[#diag + 1] = text end

local function Where()
    local diag = {}
    ns.db.corpseDebug = diag
    local here = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
    Note(diag, "map " .. tostring(here) .. ", C_DeathInfo " .. tostring(C_DeathInfo ~= nil and C_DeathInfo.GetCorpseMapPosition ~= nil)
        .. ", old API " .. tostring(GetCorpseMapPosition ~= nil))
    if C_DeathInfo and C_DeathInfo.GetCorpseMapPosition then
        local map = here
        for _ = 1, 4 do
            if not map then break end
            local ok, pos = pcall(C_DeathInfo.GetCorpseMapPosition, map)
            local x, y
            if ok and type(pos) == "table" then
                x, y = pos.x, pos.y
                if pos.GetXY then x, y = pos:GetXY() end
            end
            Note(diag, string.format("  map %s: ok=%s pos=%s x=%s y=%s", tostring(map), tostring(ok), type(pos), tostring(x), tostring(y)))
            if type(x) == "number" and type(y) == "number" and (x > 0 or y > 0) then return map, x * 100, y * 100 end
            local info = C_Map.GetMapInfo and C_Map.GetMapInfo(map)
            map = info and info.parentMapID
            if map == 0 then map = nil end
        end
    end
    -- Older clients: the corpse on the map you're on, 0-1.
    if GetCorpseMapPosition and here then
        local ok, x, y = pcall(GetCorpseMapPosition)
        Note(diag, string.format("  old API: ok=%s x=%s y=%s", tostring(ok), tostring(x), tostring(y)))
        if ok and type(x) == "number" and type(y) == "number" and (x > 0 or y > 0) then return here, x * 100, y * 100 end
    end
end

function C:Update()
    if not IsGhost() then
        local was = self.target ~= nil
        self.target = nil
        return was
    end
    local map, x, y = Where()
    if not map then
        local was = self.target ~= nil
        self.target = nil
        return was
    end
    local t = self.target
    if t and t.map == map and math.abs(t.x - x) < 0.05 and math.abs(t.y - y) < 0.05 then return false end
    self.target = { type = "corpse", key = "corpse", npc = "Your corpse", text = "Run back to your corpse",
        map = map, x = x, y = y }
    return true
end

function C:Target() return self.target end

function C:Enable()
    local f = CreateFrame("Frame")
    for _, e in ipairs({ "PLAYER_DEAD", "PLAYER_ALIVE", "PLAYER_UNGHOST", "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA" }) do
        pcall(f.RegisterEvent, f, e)
    end
    local function Check()
        local wasGhost = C.target ~= nil
        if C:Update() then
            if C.target and not wasGhost then ns.Print("The arrow points to your corpse until you're alive again.") end
            ns:Refresh()
        end
    end
    f:SetScript("OnEvent", Check)
    -- The corpse position can take a while to show up after releasing (and the events above don't
    -- always come in the same order), so while you're a ghost keep looking once a second.
    local elapsed = 0
    f:SetScript("OnUpdate", function(_, dt)
        elapsed = elapsed + dt
        if elapsed < 1 then return end
        elapsed = 0
        if IsGhost() ~= (C.target ~= nil) then Check() end
    end)
    self:Update()
end
