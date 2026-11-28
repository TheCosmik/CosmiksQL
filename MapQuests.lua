-- World map quest markers: a yellow "!" on the world map at every quest giver with a quest you
-- can pick up, even in places you haven't explored yet. Done quests (and quests in your log)
-- disappear. A grey "!" is a quest you're one or two levels short of. Quests far below your
-- level are left off. Hover a marker for its quests; click it to point the arrow at the giver.
-- On by default; Options > Display, or /cql mapquests.
--
-- Data: ns.QuestStartData (Routes/<Flavor>/QuestStarts.lua, dev/tools/build-queststarts.js).
-- Markers are drawn on zone maps; one marker per giver spot lists all of its quests.
local _, ns = ...
local MQ = { pins = {}, byMap = nil }
ns.MapQuests = MQ

local ICON = "Interface\\GossipFrame\\AvailableQuestIcon"
local SIZE = 18
local AHEAD = 2      -- show quests up to this many levels above you, greyed out
local BEHIND = 6     -- hide quests this many levels below you (no longer worth the XP)
local RACE_BIT = { Human = 1, Dwarf = 4, NightElf = 8, Gnome = 64 }
local CLASS_BIT = { WARRIOR = 1, PALADIN = 2, HUNTER = 4, ROGUE = 8, PRIEST = 16, SHAMAN = 64, MAGE = 128,
    WARLOCK = 256, DRUID = 1024 }

-- [map] = { { qid, x, y }, ... }, built once from the data.
function MQ:Index()
    if self.byMap then return self.byMap end
    local by = {}
    for qid, d in pairs(ns.QuestStartData or {}) do
        local spots = d[10]
        for i = 1, #spots, 3 do
            local map = spots[i]
            by[map] = by[map] or {}
            table.insert(by[map], { qid, spots[i + 1], spots[i + 2] })
        end
    end
    self.byMap = by
    return by
end

-- Plain bit test (the game has bit.band; the loop is for the test runner).
local function bit_and(a, b)
    if bit and bit.band then return bit.band(a, b) end
    local r, v = 0, 1
    while a > 0 and b > 0 do
        if a % 2 == 1 and b % 2 == 1 then r = r + v end
        a, b, v = math.floor(a / 2), math.floor(b / 2), v * 2
    end
    return r
end

local function Done(qid) return ns.Quests:IsTurnedIn(qid) end

local function AnyDone(list)
    if list == 0 then return true end
    for _, q in ipairs(list) do if Done(q) then return true end end
    return false
end

local function AllDone(list)
    if list == 0 then return true end
    for _, q in ipairs(list) do if not Done(q) then return false end end
    return true
end

-- "open" (can pick it up), "soon" (a level or two short) or nil (don't show).
function MQ:State(qid)
    local d = ns.QuestStartData and ns.QuestStartData[qid]
    if not d then return nil end
    if Done(qid) or ns.Quests:InLog(qid) then return nil end
    local race = RACE_BIT[select(2, UnitRace("player")) or ""] or 0
    if d[3] ~= 0 and bit_and(d[3], race) == 0 then return nil end
    local class = CLASS_BIT[select(2, UnitClass("player")) or ""] or 0
    if d[4] ~= 0 and bit_and(d[4], class) == 0 then return nil end
    if not AnyDone(d[7]) or not AllDone(d[8]) then return nil end
    if d[9] ~= 0 then
        for _, q in ipairs(d[9]) do if Done(q) or ns.Quests:InLog(q) then return nil end end
    end
    local level = ns:Level()
    if d[1] > 0 and d[1] < level - BEHIND then return nil end
    if d[2] > level + AHEAD then return nil end
    return d[2] > level and "soon" or "open"
end

-- Markers for a map: { { x, y, quests = { { qid, state }, ... }, giver }, ... }, one per spot.
function MQ:Markers(map)
    local spots, out = {}, {}
    for _, e in ipairs(self:Index()[map] or {}) do
        local state = self:State(e[1])
        if state then
            local key = string.format("%.0f:%.0f", e[2] * 2, e[3] * 2) -- givers within ~half a map percent share one
            local m = spots[key]
            if not m then
                m = { x = e[2], y = e[3], quests = {}, giver = ns.QuestStartData[e[1]][6] }
                spots[key] = m
                out[#out + 1] = m
            end
            m.quests[#m.quests + 1] = { e[1], state }
            if state == "open" then m.open = true end
        end
    end
    return out
end

------------------------------------------------------------------ drawing
local function Canvas()
    if not WorldMapFrame then return nil end
    local ok, c = pcall(WorldMapFrame.GetCanvas, WorldMapFrame)
    return ok and c or nil
end

local function Pin(i, canvas)
    local p = MQ.pins[i]
    if not p then
        p = CreateFrame("Button", nil, canvas)
        p:SetSize(SIZE, SIZE)
        p:SetFrameStrata("HIGH")
        p.tex = p:CreateTexture(nil, "OVERLAY")
        p.tex:SetAllPoints()
        p.tex:SetTexture(ICON)
        p:SetScript("OnEnter", function(self) MQ:Tooltip(self) end)
        p:SetScript("OnLeave", GameTooltip_Hide)
        p:SetScript("OnClick", function(self)
            local m = self.marker
            if m then ns:GoTo(m.giver, "", self.map, m.x, m.y) end
        end)
        MQ.pins[i] = p
    end
    return p
end

function MQ:Tooltip(pin)
    local m = pin.marker
    if not m then return end
    GameTooltip:SetOwner(pin, "ANCHOR_RIGHT")
    GameTooltip:AddLine(m.giver, 1, 1, 1)
    for _, q in ipairs(m.quests) do
        local d = ns.QuestStartData[q[1]]
        if q[2] == "open" then
            GameTooltip:AddLine(string.format("[%d] %s", d[1], d[5]), 1, 0.82, 0)
        else
            GameTooltip:AddLine(string.format("[%d] %s  (from level %d)", d[1], d[5], d[2]), 0.6, 0.6, 0.6)
        end
    end
    GameTooltip:AddLine("Click: point the arrow here.", 0.25, 0.88, 0.4)
    GameTooltip:Show()
end

function MQ:Refresh()
    local canvas = Canvas()
    if not canvas then return end
    local shown = ns.db.mapQuests and WorldMapFrame:IsShown()
    local map = shown and WorldMapFrame:GetMapID()
    local markers = map and self:Markers(map) or {}
    local okW, w = pcall(canvas.GetWidth, canvas)
    local okH, h = pcall(canvas.GetHeight, canvas)
    local okS, scale = pcall(WorldMapFrame.GetCanvasScale, WorldMapFrame)
    if not (okW and okH) then return end
    scale = (okS and type(scale) == "number" and scale > 0) and scale or 1
    for i, m in ipairs(markers) do
        local p = Pin(i, canvas)
        p.marker, p.map = m, map
        -- Keep the icon the same size on screen however far the map is zoomed in.
        p:SetScale(1 / scale)
        p:ClearAllPoints()
        p:SetPoint("CENTER", canvas, "TOPLEFT", m.x / 100 * w * scale, -m.y / 100 * h * scale)
        p.tex:SetDesaturated(not m.open)
        p.tex:SetAlpha(m.open and 1 or 0.7)
        p:Show()
    end
    for i = #markers + 1, #self.pins do self.pins[i]:Hide(); self.pins[i].marker = nil end
    self.shownCount = #markers
end

function MQ:Toggle()
    ns.db.mapQuests = not ns.db.mapQuests
    ns.Print("Quest markers on the world map %s.", ns.OnOff(ns.db.mapQuests))
    self:Refresh()
end

function MQ:Enable()
    if not WorldMapFrame then return end
    local function Again() if WorldMapFrame:IsShown() then MQ:Refresh() end end
    WorldMapFrame:HookScript("OnShow", function() MQ:Refresh() end)
    for _, method in ipairs({ "OnMapChanged", "OnCanvasScaleChanged", "OnCanvasSizeChanged" }) do
        if WorldMapFrame[method] then hooksecurefunc(WorldMapFrame, method, Again) end
    end
    local f = CreateFrame("Frame")
    for _, e in ipairs({ "QUEST_TURNED_IN", "QUEST_ACCEPTED", "QUEST_REMOVED", "PLAYER_LEVEL_UP" }) do
        pcall(f.RegisterEvent, f, e)
    end
    f:SetScript("OnEvent", function() C_Timer.After(0.5, Again) end)
end
