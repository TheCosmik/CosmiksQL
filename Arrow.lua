-- The draggable arrow that points toward the current step.
local _, ns = ...
local A = {}
ns.Arrow = A

local TEXTURE = "Interface\\AddOns\\CosmiksQL\\Media\\Arrow"
local UPDATE_RATE = 0.03
local pi, atan2, sqrt, abs = math.pi, math.atan2, math.sqrt, math.abs

-- Per-map orientation in world space. World coords are yards; map (0,0) is the top-left
-- corner. We measure which world direction is "map east" and "map south" so we never
-- depend on the sign conventions of the world axes.
local geoCache = {}
local function MapGeo(mapID)
    local g = geoCache[mapID]
    if g ~= nil then return g or nil end
    local _, w0 = C_Map.GetWorldPosFromMapPos(mapID, CreateVector2D(0, 0))
    local _, w1 = C_Map.GetWorldPosFromMapPos(mapID, CreateVector2D(1, 0))
    local _, w2 = C_Map.GetWorldPosFromMapPos(mapID, CreateVector2D(0, 1))
    if not (w0 and w1 and w2) then geoCache[mapID] = false return nil end
    local ex, ey = w1.x - w0.x, w1.y - w0.y
    local sx, sy = w2.x - w0.x, w2.y - w0.y
    local el, sl = sqrt(ex * ex + ey * ey), sqrt(sx * sx + sy * sy)
    if el == 0 or sl == 0 then geoCache[mapID] = false return nil end
    g = { ex = ex / el, ey = ey / el, sx = sx / sl, sy = sy / sl }
    geoCache[mapID] = g
    return g
end

-- Returns distance in yards and the bearing (radians, counter-clockwise from north,
-- the same convention as GetPlayerFacing). Second return is a reason string on failure.
local function Locate(step)
    local pmap = C_Map.GetBestMapForUnit("player")
    if not pmap then return nil, "nopos" end
    local ppos = C_Map.GetPlayerMapPosition(pmap, "player")
    if not ppos then return nil, "nopos" end
    local geo = MapGeo(pmap)
    if not geo then return nil, "nopos" end
    local pc, pw = C_Map.GetWorldPosFromMapPos(pmap, ppos)
    local tc, tw = C_Map.GetWorldPosFromMapPos(step.map, CreateVector2D(step.x / 100, step.y / 100))
    if not (pw and tw) then return nil, "nopos" end
    if pc ~= tc then return nil, "continent" end
    local dx, dy = tw.x - pw.x, tw.y - pw.y
    local east = dx * geo.ex + dy * geo.ey
    local south = dx * geo.sx + dy * geo.sy
    return sqrt(dx * dx + dy * dy), atan2(-east, -south)
end

-- Forever can hand addons restricted ("secret") values in some situations; arithmetic on
-- them errors. Treat any failure as "no position right now".
local IsSecret = issecretvalue or function() return false end
local function SafeLocate(step)
    local ok, d, b = pcall(Locate, step)
    if not ok then return nil, "nopos" end
    return d, b
end
local function SafeFacing()
    local ok, f = pcall(GetPlayerFacing)
    if not ok or f == nil or IsSecret(f) then return nil end
    return f
end

-- Yards from the player to a step, or nil if it can't be measured (other continent, instance).
function A:Distance(step)
    if not (step and step.x and step.map) then return nil end
    local d = SafeLocate(step)
    return d
end

local function Lerp(a, b, t) return a + (b - a) * t end

-- Green when you're facing it, through yellow, to red when it's behind you.
local function ArrowColor(off)
    local t = abs(off) / pi
    if t < 0.5 then
        local k = t * 2
        return Lerp(0.25, 1, k), 1, Lerp(0.3, 0.1, k)
    end
    local k = (t - 0.5) * 2
    return 1, Lerp(1, 0.2, k), 0.1
end

function A:Create()
    local db = ns.db.arrow
    local f = CreateFrame("Button", "CosmiksQLArrow", UIParent)
    f:SetSize(72, 72)
    f:SetPoint(db.point, UIParent, db.point, db.x, db.y)
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:RegisterForClicks("RightButtonUp")
    f:SetFrameStrata("MEDIUM")

    f.tex = f:CreateTexture(nil, "ARTWORK")
    f.tex:SetAllPoints()
    f.tex:SetTexture(TEXTURE)

    f.dist = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    f.dist:SetPoint("TOP", f, "BOTTOM", 0, -2)
    f.label = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.label:SetPoint("TOP", f.dist, "BOTTOM", 0, -2)
    f.label:SetWidth(220)
    f.label:SetWordWrap(true)

    f:SetScript("OnDragStart", function(self)
        if not ns.db.arrow.locked then self:StartMoving() end
    end)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, _, x, y = self:GetPoint()
        db.point, db.x, db.y = point, x, y
    end)
    f:SetScript("OnClick", function() ns.Guide:Toggle() end)
    f:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine("CosmiksQL")
        GameTooltip:AddLine("Drag to move, right-click for the guide.", 1, 1, 1)
        GameTooltip:AddLine("/cql lock to lock it in place.", 0.7, 0.7, 0.7)
        GameTooltip:Show()
    end)
    f:SetScript("OnLeave", GameTooltip_Hide)

    local elapsed, sincePick = 0, 0
    f:SetScript("OnUpdate", function(_, dt)
        elapsed = elapsed + dt
        sincePick = sincePick + dt
        if sincePick >= 2 then -- re-check which nearby objective is closest
            sincePick = 0
            local routeMoved = ns.ready and ns.Engine:PickNearest()
            local focusMoved = ns.ready and ns.Focus:Update()
            if routeMoved or focusMoved then
                ns.Guide:Update()
                A:SetStep(ns:ArrowTarget())
            end
        end
        if elapsed < UPDATE_RATE then return end
        elapsed = 0
        A:Tick()
    end)

    self.frame = f
    self:ApplyScale()
    if not db.shown then f:Hide() end
end

function A:ApplyScale() if self.frame then self.frame:SetScale(ns.db.arrow.scale) end end

function A:Toggle()
    local db = ns.db.arrow
    db.shown = not db.shown
    if db.shown then self.frame:Show() else self.frame:Hide() end
end

function A:SetStep(step)
    self.step = step and step.x and step.map and step or nil
    if step and not self.step then
        self.frame.tex:Hide()
        self.frame.dist:SetText("")
        self.frame.label:SetText(select(2, ns.Engine:Describe(step)))
    elseif not step then
        self.frame.tex:Hide()
        self.frame.dist:SetText(#ns.Engine.steps == 0 and "" or "|cff40ff40Done!|r")
        self.frame.label:SetText(#ns.Engine.steps == 0 and "No route for this character yet" or "Route complete")
    end
end

function A:Tick()
    local s, f = self.step, self.frame
    if not s or not f:IsShown() then return end

    -- Across water (Teldrassil, the other continent)? Point at the next stop on the way first.
    local hop = ns.Travel:Hop(s)
    if hop ~= self.hop then
        self.hop = hop
        ns.Guide:Update()
    end
    if hop then s = hop end

    local dist, bearing = SafeLocate(s)
    local where = hop and hop.text or s.npc or (s.type == "grind" and "Grind spot") or s.quest or s.text or ""
    if not dist then
        f.tex:Hide()
        if bearing == "continent" then
            f.dist:SetText("|cffffd200Travel|r")
            f.label:SetText("Head to " .. ns.Engine:ZoneName(s))
        else
            f.dist:SetText("")
            f.label:SetText(where)
        end
        return
    end

    local arrive = ns.db.arriveYards
    if dist <= arrive then
        f.tex:Show()
        f.tex:SetRotation(0)
        f.tex:SetVertexColor(0.3, 1, 0.3)
        f.dist:SetText("|cff40ff40Here|r")
        f.label:SetText(where)
        if not hop and s.manual then -- reached a /cql find target: back to the route
            ns:ClearGoTo(true)
            return
        end
        if not hop and s.type == "goto" and not ns.char.reached[s.key] then
            ns.char.reached[s.key] = true
            ns:QueueRefresh()
        end
        return
    end

    local facing = SafeFacing()
    f.label:SetText(where)
    f.dist:SetText(string.format("%d yd", math.floor(dist + 0.5)))
    if not facing then -- e.g. inside an instance
        f.tex:Hide()
        return
    end
    local off = bearing - facing
    off = (off + pi) % (2 * pi) - pi
    f.tex:Show()
    f.tex:SetRotation(off)
    f.tex:SetVertexColor(ArrowColor(off))
end
