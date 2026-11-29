-- World map quest markers: a yellow "!" on the world map at every quest giver with a quest you
-- can pick up, even in places you haven't explored yet. Done quests (and quests in your log)
-- disappear. A grey "!" is a quest you're one or two levels short of. Quests far below your
-- level are left off. Hover a marker for its quests; click it to point the arrow at the giver.
-- On by default; Options > Display, or /cql mapquests.
--
-- Data: ns.QuestStartData (Routes/<Flavor>/QuestStarts.lua, dev/tools/build-queststarts.js).
-- One marker per giver spot lists all of its quests. Also drawn: turn-ins (?) and objectives (dots)
-- for quests in your log, and the arrow's target; on continent maps as well as zone maps.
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

------------------------------------------------------------------ what to draw
-- Besides the "!" givers: for quests in your log, a "?" where to turn in a finished one and a
-- small dot at each unfinished objective; and the arrow's target (with the next travel stop
-- when there is one). On a continent map everything from its zones is drawn, smaller.

local KIND = {
    start = { tex = ICON, zone = 18, cont = 11, level = 3 },
    turnin = { tex = "Interface\\GossipFrame\\ActiveQuestIcon", zone = 18, cont = 13, level = 4 },
    objective = { tex = "Interface\\COMMON\\Indicator-Yellow", zone = 12, cont = 8, level = 2 },
    hop = { tex = "Interface\\COMMON\\Indicator-Green", zone = 16, cont = 12, level = 5 },
    target = { tex = "Interface\\AddOns\\CosmiksQL\\Media\\Arrow", zone = 26, cont = 22, level = 6, green = true },
    friend = { tex = "Interface\\COMMON\\Indicator-Gray", zone = 18, cont = 14, level = 7, class = true }, -- in their class colour
}
MQ.KIND = KIND

local rects = {}
-- Where a spot on `src` (0-100) is on `view` (0-100), or nil when `src` isn't on that map.
function MQ:Project(src, x, y, view)
    if src == view then return x, y end
    local key = src .. ">" .. view
    local r = rects[key]
    if r == nil then
        r = false
        if C_Map and C_Map.GetMapRectOnMap then
            local ok, minX, maxX, minY, maxY = pcall(C_Map.GetMapRectOnMap, src, view)
            if ok and type(minX) == "number" and maxX and maxX > minX and maxY > minY then r = { minX, maxX, minY, maxY } end
        end
        rects[key] = r
    end
    if not r then return nil end
    return (r[1] + x / 100 * (r[2] - r[1])) * 100, (r[3] + y / 100 * (r[4] - r[3])) * 100
end

-- The zone maps to gather markers from for the map being looked at, and whether it's a continent.
function MQ:Zones(view)
    local info = C_Map.GetMapInfo and C_Map.GetMapInfo(view)
    local continent = info and Enum and Enum.UIMapType and info.mapType == Enum.UIMapType.Continent
    if not continent then return { view }, false end
    local out = {}
    local ok, kids = pcall(C_Map.GetMapChildrenInfo, view, nil, true)
    if ok and type(kids) == "table" then
        for _, k in ipairs(kids) do
            if k.mapID and k.mapID >= 1411 and k.mapID <= 1458 then out[#out + 1] = k.mapID end
        end
    end
    return out, true
end

-- Everything to draw on `view`: { kind, x, y (on view), src, sx, sy (on its own map), ... }.
function MQ:Items(view)
    local items = {}
    local zones, continent = self:Zones(view)
    local function Add(kind, src, x, y, t)
        local vx, vy = self:Project(src, x, y, view)
        if not vx or vx < 0 or vx > 100 or vy < 0 or vy > 100 then return end
        t.kind, t.x, t.y, t.src, t.sx, t.sy = kind, vx, vy, src, x, y
        items[#items + 1] = t
    end
    local onView = {}
    for _, z in ipairs(zones) do onView[z] = true end
    if ns.db.mapQuests then
        for _, z in ipairs(zones) do
            for _, m in ipairs(self:Markers(z)) do
                if m.open or not continent then Add("start", z, m.x, m.y, { marker = m }) end
            end
        end
        -- Quests in your log: turn-ins and unfinished objectives (the same spots focus uses).
        for qid, q in pairs(ns.Quests.log or {}) do
            local ok, places = pcall(ns.Focus.Places, ns.Focus, qid, q)
            for _, p in ipairs(ok and places or {}) do
                if p.map and onView[p.map] then
                    Add(p.type == "turnin" and "turnin" or "objective", p.map, p.x, p.y,
                        { qid = qid, quest = q.title, note = p.note, npc = p.npc })
                end
            end
        end
    end
    -- CosmiksQL friends who share their location.
    if ns.Friends then
        for _, fr in ipairs(ns.Friends:Known()) do
            if fr.map then Add("friend", fr.map, fr.x, fr.y, { friend = fr }) end
        end
    end
    if ns.db.mapTarget then
        local t = ns:ArrowTarget()
        if t and t.map and t.x then
            local label, text = ns.Engine:Describe(t)
            Add("target", t.map, t.x, t.y, { text = (label or "") .. " " .. (text or "") })
            local hop = ns.Travel:Hop(t)
            if hop and hop.map then Add("hop", hop.map, hop.x, hop.y, { text = hop.text }) end
        end
    end
    return items, continent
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
        p:SetFrameStrata("HIGH")
        p.tex = p:CreateTexture(nil, "OVERLAY")
        p.tex:SetAllPoints()
        p:SetScript("OnEnter", function(self) MQ:Tooltip(self) end)
        p:SetScript("OnLeave", GameTooltip_Hide)
        p:SetScript("OnClick", function(self) MQ:Click(self.item) end)
        MQ.pins[i] = p
    end
    return p
end

function MQ:Click(it)
    if not it then return end
    if it.kind == "start" then
        ns:GoTo(it.marker.giver, "", it.src, it.sx, it.sy)
    elseif it.kind == "friend" then
        ns.Friends:GoTo(it.friend.key)
    elseif it.kind == "turnin" or it.kind == "objective" then
        if ns.db.focus then ns.Focus:Pick(it.qid) else ns:GoTo(it.npc or it.quest, "", it.src, it.sx, it.sy) end
    end
end

function MQ:Tooltip(pin)
    local it = pin.item
    if not it then return end
    GameTooltip:SetOwner(pin, "ANCHOR_RIGHT")
    if it.kind == "start" then
        local m = it.marker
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
    elseif it.kind == "turnin" then
        GameTooltip:AddLine("Turn in: " .. (it.quest or "?"), 1, 0.82, 0)
        if it.npc then GameTooltip:AddLine(it.npc, 1, 1, 1) end
        GameTooltip:AddLine("Click: point the arrow at this quest.", 0.25, 0.88, 0.4)
    elseif it.kind == "objective" then
        GameTooltip:AddLine(it.quest or "?", 1, 0.82, 0)
        GameTooltip:AddLine("Quest objective: go here for", 0.7, 0.7, 0.7)
        -- What's left to do, straight from your quest log ("Mottled Screecher slain: 3/10").
        local q = ns.Quests.log[it.qid]
        local listed = false
        for _, o in ipairs(q and q.objectives or {}) do
            if not o.done and type(o.text) == "string" then
                local mine = not it.note or o.text:lower():find(it.note:lower(), 1, true)
                if mine then GameTooltip:AddLine("- " .. o.text, 1, 1, 1); listed = true end
            end
        end
        if not listed and it.note then GameTooltip:AddLine("- " .. it.note, 1, 1, 1) end
        GameTooltip:AddLine("Click: point the arrow at this quest.", 0.25, 0.88, 0.4)
    elseif it.kind == "target" then
        GameTooltip:AddLine("The arrow is pointing here", 0.25, 0.88, 0.4)
        GameTooltip:AddLine(it.text or "", 1, 1, 1, true)
    elseif it.kind == "friend" then
        local fr = it.friend
        GameTooltip:AddLine(fr.label, 1, 1, 1)
        GameTooltip:AddLine((fr.zone or "") .. (fr.level and ("  level " .. fr.level) or ""), 0.7, 0.7, 0.7)
        GameTooltip:AddLine("CosmiksQL friend. Click: the arrow takes you to them.", 0.25, 0.88, 0.4)
    elseif it.kind == "hop" then
        GameTooltip:AddLine("Next stop on the way", 0.25, 0.88, 0.4)
        GameTooltip:AddLine(it.text or "", 1, 1, 1, true)
    end
    GameTooltip:Show()
end

function MQ:Refresh()
    local canvas = Canvas()
    if not canvas then return end
    local view = WorldMapFrame:IsShown() and WorldMapFrame:GetMapID()
    local items, continent = {}, false
    if view then items, continent = self:Items(view) end
    local okW, w = pcall(canvas.GetWidth, canvas)
    local okH, h = pcall(canvas.GetHeight, canvas)
    local okS, scale = pcall(WorldMapFrame.GetCanvasScale, WorldMapFrame)
    if not (okW and okH) then return end
    scale = (okS and type(scale) == "number" and scale > 0) and scale or 1
    local base = (canvas.GetFrameLevel and canvas:GetFrameLevel()) or 0
    if type(base) ~= "number" then base = 0 end
    for i, it in ipairs(items) do
        local k = KIND[it.kind]
        local p = Pin(i, canvas)
        p.item = it
        p.marker = it.marker -- quest givers only
        local size = continent and k.cont or k.zone
        p:SetSize(size, size)
        p.tex:SetTexture(k.tex)
        if k.green then p.tex:SetVertexColor(ns.UI.GREEN[1], ns.UI.GREEN[2], ns.UI.GREEN[3])
        elseif k.class then
            local c = it.friend and it.friend.class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[it.friend.class]
            if c then p.tex:SetVertexColor(c.r, c.g, c.b) else p.tex:SetVertexColor(0.3, 0.7, 1) end
        else p.tex:SetVertexColor(1, 1, 1) end
        local grey = it.kind == "start" and not it.marker.open
        p.tex:SetDesaturated(grey)
        p.tex:SetAlpha(grey and 0.7 or 1)
        if p.SetFrameLevel then p:SetFrameLevel(base + 10 + k.level) end
        -- Keep the icon the same size on screen however far the map is zoomed in.
        p:SetScale(1 / scale)
        p:ClearAllPoints()
        p:SetPoint("CENTER", canvas, "TOPLEFT", it.x / 100 * w * scale, -it.y / 100 * h * scale)
        p:Show()
    end
    for i = #items + 1, #self.pins do self.pins[i]:Hide(); self.pins[i].item, self.pins[i].marker = nil, nil end
    self.shownCount, self.items = #items, items
end

function MQ:Toggle()
    ns.db.mapQuests = not ns.db.mapQuests
    ns.Print("Quest markers on the world map %s.", ns.OnOff(ns.db.mapQuests))
    self:Refresh()
end

function MQ:ToggleTarget()
    ns.db.mapTarget = not ns.db.mapTarget
    ns.Print("Arrow target on the world map %s.", ns.OnOff(ns.db.mapTarget))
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
    for _, e in ipairs({ "QUEST_TURNED_IN", "QUEST_ACCEPTED", "QUEST_REMOVED", "QUEST_LOG_UPDATE", "PLAYER_LEVEL_UP" }) do
        pcall(f.RegisterEvent, f, e)
    end
    local queued = false
    f:SetScript("OnEvent", function()
        if queued then return end
        queued = true
        C_Timer.After(0.5, function() queued = false; Again() end)
    end)
    -- The arrow's target moves as you play; keep the map's copy of it current while it's open.
    local elapsed = 0
    f:SetScript("OnUpdate", function(_, dt)
        elapsed = elapsed + dt
        if elapsed < 2 then return end
        elapsed = 0
        if ns.db.mapTarget then Again() end
    end)
end
