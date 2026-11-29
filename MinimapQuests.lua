-- Minimap markers: the world map's quest markers (! to pick up, ? to turn in, objective dots)
-- on the minimap too, for whatever is within its range around you. The arrow's target sits on
-- the minimap's edge when it's further away, pointing the way. Follows the minimap's zoom and the
-- game's "Rotate Minimap" setting. On by default; Options > Display, or /cql minimap.
local _, ns = ...
local MM = { pins = {}, items = {} }
ns.MinimapQuests = MM

-- How many yards across the minimap shows at each zoom level (0-5), outdoors and indoors
-- (the same numbers map addons such as HereBeDragons use).
local OUTDOOR = { [0] = 466 + 2 / 3, [1] = 400, [2] = 333 + 1 / 3, [3] = 266 + 2 / 3, [4] = 200, [5] = 133 + 1 / 3 }
local INDOOR = { [0] = 300, [1] = 240, [2] = 180, [3] = 120, [4] = 80, [5] = 50 }
local SIZES = { start = 12, turnin = 13, objective = 8, hop = 11, target = 16, friend = 12 }
local IsSecret = issecretvalue or function() return false end

local function Facing()
    local ok, f = pcall(GetPlayerFacing)
    if ok and type(f) == "number" and not IsSecret(f) then return f end
end

local function World(map, x, y)
    local ok, cont, pos = pcall(C_Map.GetWorldPosFromMapPos, map, CreateVector2D(x / 100, y / 100))
    if ok and pos then return cont, pos.x, pos.y end
end

local function PlayerWorld()
    local map = C_Map.GetBestMapForUnit("player")
    if not map then return nil end
    local ok, p = pcall(C_Map.GetPlayerMapPosition, map, "player")
    if not ok or not p then return nil end
    local x, y = p:GetXY()
    if not x or IsSecret(x) then return nil end
    local cont, wx, wy = World(map, x * 100, y * 100)
    return map, cont, wx, wy
end

-- Rebuild the list of things to show (every couple of seconds, or when quests change): the
-- world map's items for the zone you're in, with their world positions.
function MM:Collect()
    wipe(self.items)
    if not ns.db.minimapQuests then return end
    local map = C_Map.GetBestMapForUnit("player")
    if not map then return end
    local ok, items = pcall(ns.MapQuests.Items, ns.MapQuests, map)
    if not ok then return end
    local function Keep(it)
        local cont, wx, wy = World(it.src, it.sx, it.sy)
        if cont then
            it.cont, it.wx, it.wy = cont, wx, wy
            self.items[#self.items + 1] = it
        end
    end
    for _, it in ipairs(items) do
        if it.kind ~= "target" and it.kind ~= "hop" and it.kind ~= "friend" then Keep(it) end
    end
    for _, fr in ipairs(ns.Friends and ns.Friends:Known() or {}) do
        if fr.map then Keep({ kind = "friend", src = fr.map, sx = fr.x, sy = fr.y, friend = fr }) end
    end
    -- The arrow's target (and next stop) wherever they are, not only in this zone.
    if ns.db.mapTarget then
        local t = ns:ArrowTarget()
        if t and t.map and t.x then
            local label, text = ns.Engine:Describe(t)
            Keep({ kind = "target", src = t.map, sx = t.x, sy = t.y, text = (label or "") .. " " .. (text or "") })
            local hop = ns.Travel:Hop(t)
            if hop and hop.map then Keep({ kind = "hop", src = hop.map, sx = hop.x, sy = hop.y, text = hop.text }) end
        end
    end
end

local function Pin(i)
    local p = MM.pins[i]
    if not p then
        p = CreateFrame("Button", nil, Minimap)
        p:SetFrameStrata("MEDIUM")
        p:SetFrameLevel((Minimap.GetFrameLevel and Minimap:GetFrameLevel() or 0) + 5)
        p.tex = p:CreateTexture(nil, "OVERLAY")
        p.tex:SetAllPoints()
        p:SetScript("OnEnter", function(self) ns.MapQuests:Tooltip(self) end)
        p:SetScript("OnLeave", GameTooltip_Hide)
        p:SetScript("OnClick", function(self) ns.MapQuests:Click(self.item) end)
        MM.pins[i] = p
    end
    return p
end

-- Place the pins around you. Called often (it's only arithmetic).
function MM:Draw()
    local n = 0
    local map, cont, px, py = PlayerWorld()
    if map and Minimap and Minimap:IsShown() and #self.items > 0 then
        local zoom = Minimap:GetZoom() or 0
        local indoors = IsIndoors and IsIndoors()
        local yards = ((indoors and INDOOR or OUTDOOR)[zoom] or 300) / 2 -- radius in yards
        local radius = (Minimap:GetWidth() or 140) / 2                 -- radius in pixels
        local rotate = GetCVar and GetCVar("rotateMinimap") == "1"
        local facing = rotate and Facing() or 0
        local cos, sin = math.cos(facing), math.sin(facing)
        for _, it in ipairs(self.items) do
            if it.cont == cont then
                -- World x points north and world y points west; on the minimap right is east.
                local east, north = -(it.wy - py), it.wx - px
                if rotate then east, north = east * cos + north * sin, -east * sin + north * cos end
                local dist = math.sqrt(east * east + north * north)
                local edge = it.kind == "target" or it.kind == "hop" or it.kind == "friend"
                if dist <= yards or edge then
                    local scale = radius / yards
                    local dx, dy = east * scale, north * scale
                    local r = math.sqrt(dx * dx + dy * dy)
                    local limit = radius - 6
                    if r > limit then dx, dy = dx / r * limit, dy / r * limit end -- pinned to the edge
                    n = n + 1
                    local k, p = ns.MapQuests.KIND[it.kind], Pin(n)
                    p.item = it
                    local size = SIZES[it.kind] or 10
                    p:SetSize(size, size)
                    p.tex:SetTexture(k.tex)
                    if k.green then p.tex:SetVertexColor(ns.UI.GREEN[1], ns.UI.GREEN[2], ns.UI.GREEN[3])
                    elseif k.class then
                        local c = it.friend and it.friend.class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[it.friend.class]
                        if c then p.tex:SetVertexColor(c.r, c.g, c.b) else p.tex:SetVertexColor(0.3, 0.7, 1) end
                    else p.tex:SetVertexColor(1, 1, 1) end
                    local grey = it.kind == "start" and it.marker and not it.marker.open
                    p.tex:SetDesaturated(grey)
                    p.tex:SetAlpha((grey and 0.7 or 1) * ((r > limit) and 0.85 or 1))
                    p:ClearAllPoints()
                    p:SetPoint("CENTER", Minimap, "CENTER", dx, dy)
                    p.dx, p.dy = dx, dy
                    p:Show()
                end
            end
        end
    end
    for i = n + 1, #self.pins do self.pins[i]:Hide(); self.pins[i].item = nil end
    self.shownCount = n
end

function MM:Toggle()
    ns.db.minimapQuests = not ns.db.minimapQuests
    ns.Print("Markers on the minimap %s.", ns.OnOff(ns.db.minimapQuests))
    self:Collect(); self:Draw()
end

function MM:Enable()
    if not Minimap then return end
    local f = CreateFrame("Frame")
    for _, e in ipairs({ "QUEST_TURNED_IN", "QUEST_ACCEPTED", "QUEST_REMOVED", "QUEST_LOG_UPDATE", "PLAYER_LEVEL_UP",
        "ZONE_CHANGED_NEW_AREA", "PLAYER_ENTERING_WORLD" }) do
        pcall(f.RegisterEvent, f, e)
    end
    local dirty = true
    f:SetScript("OnEvent", function() dirty = true end)
    local sinceCollect, sinceDraw = 0, 0
    f:SetScript("OnUpdate", function(_, dt)
        sinceCollect, sinceDraw = sinceCollect + dt, sinceDraw + dt
        if dirty or sinceCollect > 2 then
            dirty, sinceCollect = false, 0
            MM:Collect()
        end
        if sinceDraw >= 0.05 then sinceDraw = 0; MM:Draw() end
    end)
end
