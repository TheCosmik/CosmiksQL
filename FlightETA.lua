-- Flight ETA (on by default; Options > Display, or /cql flight): while you're on a flight, a bar at
-- the top of the screen shows where you're flying, the time left, and what the arrow will point
-- at when you land. Flight times are learned: the first time a route is a guess from the distance
-- (marked "~"), after that it's the real time it took.
local _, ns = ...
local FE = {}
ns.FlightETA = FE

local FLY_SPEED = 27   -- yards per second, for a first guess
local DETOUR = 1.25    -- flight paths curve around things
local OVERHEAD = 8     -- take-off and landing

local function Town(name) return type(name) == "string" and name:match("^([^,]+)") or name end

-- The flight master data for a town ("Stormwind"), from TravelData.
local function Master(town)
    for _, fm in ipairs((ns.TravelData and ns.TravelData.flightMasters) or {}) do
        if fm.town == town then return fm end
    end
end

local function World(fm)
    local ok, cont, pos = pcall(C_Map.GetWorldPosFromMapPos, fm.map, CreateVector2D(fm.x / 100, fm.y / 100))
    if ok and pos then return cont, pos.x, pos.y end
end

-- Seconds for a flight, and whether it's a guess.
function FE:Estimate(from, to)
    local key = (from or "?") .. ">" .. (to or "?")
    local known = ns.db.flightTimes and ns.db.flightTimes[key]
    if known then return known, false end
    local a, b = Master(from), Master(to)
    if a and b then
        local ca, ax, ay = World(a)
        local cb, bx, by = World(b)
        if ca and cb and ca == cb then
            return math.sqrt((ax - bx) ^ 2 + (ay - by) ^ 2) * DETOUR / FLY_SPEED + OVERHEAD, true
        end
    end
    return nil, true
end

-- The flight map: remember where you're flying from and to when you pick a destination.
function FE:OnTakeTaxi(index)
    if not (NumTaxiNodes and TaxiNodeName) then return end
    local from
    for i = 1, NumTaxiNodes() do
        local ok, kind = pcall(TaxiNodeGetType, i)
        if ok and kind == "CURRENT" then from = Town(TaxiNodeName(i)) end
    end
    local ok, to = pcall(TaxiNodeName, index)
    self.pending = { from = from, to = ok and Town(to) or nil, at = GetTime() }
end

function FE:Frame()
    if self.frame then return self.frame end
    local f = ns.UI.Panel("CosmiksQLFlight")
    f:SetSize(300, 46)
    f:SetPoint("TOP", UIParent, "TOP", 0, -110)
    f:SetFrameStrata("HIGH")
    f.bar = CreateFrame("StatusBar", nil, f)
    f.bar:SetPoint("TOPLEFT", 6, -6)
    f.bar:SetPoint("TOPRIGHT", -6, -6)
    f.bar:SetHeight(16)
    f.bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
    f.bar:SetStatusBarColor(ns.UI.GREEN[1], ns.UI.GREEN[2], ns.UI.GREEN[3], 0.8)
    f.bar:SetMinMaxValues(0, 1)
    f.text = f.bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.text:SetPoint("CENTER", 0, 0)
    f.next = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    f.next:SetPoint("BOTTOMLEFT", 8, 6)
    f.next:SetPoint("BOTTOMRIGHT", -8, 6)
    f.next:SetJustifyH("LEFT")
    f.next:SetWordWrap(false)
    f:Hide()
    self.frame = f
    return f
end

local function Clock(s)
    s = math.max(0, math.floor(s + 0.5))
    return string.format("%d:%02d", math.floor(s / 60), s % 60)
end

-- Called often: start, update or finish the flight.
function FE:Tick()
    local flying = UnitOnTaxi and UnitOnTaxi("player")
    local now = GetTime()
    if flying and not self.flight then
        local p = self.pending
        if p and now - p.at < 30 then
            local secs, guess = self:Estimate(p.from, p.to)
            self.flight = { from = p.from, to = p.to, start = now, secs = secs, guess = guess }
        else
            self.flight = { start = now } -- a flight we didn't see start (e.g. after /reload)
        end
        self.pending = nil
    elseif not flying and self.flight then
        local fl = self.flight
        -- Landed: remember how long it took (only for whole flights we saw from the start).
        if fl.from and fl.to and now - fl.start > 10 then
            ns.db.flightTimes = ns.db.flightTimes or {}
            ns.db.flightTimes[fl.from .. ">" .. fl.to] = math.floor(now - fl.start + 0.5)
        end
        self.flight = nil
    end
    local f = self.frame
    if not (self.flight and ns.db.flightETA) then
        if f then f:Hide() end
        return
    end
    f = self:Frame()
    local fl = self.flight
    local elapsed = now - fl.start
    local where = fl.to and ("Flying to " .. fl.to) or "Flying"
    if fl.secs then
        local left = fl.secs - elapsed
        f.bar:SetValue(math.min(1, elapsed / fl.secs))
        f.text:SetText(string.format("%s  -  %s%s", where, fl.guess and "~" or "", left > 0 and (Clock(left) .. " left") or "landing"))
    else
        f.bar:SetValue(0)
        f.text:SetText(where .. "  -  " .. Clock(elapsed))
    end
    local t = ns:ArrowTarget()
    if t then
        local label, text = ns.Engine:Describe(t)
        f.next:SetText("When you land: " .. (label or "") .. " " .. (text or ""))
    else
        f.next:SetText("")
    end
    f:Show()
end

function FE:Toggle()
    ns.db.flightETA = not ns.db.flightETA
    ns.Print("Flight ETA %s.", ns.OnOff(ns.db.flightETA))
    self:Tick()
end

function FE:Enable()
    if TakeTaxiNode then hooksecurefunc("TakeTaxiNode", function(index) FE:OnTakeTaxi(index) end) end
    local f = CreateFrame("Frame")
    local elapsed = 0
    f:SetScript("OnUpdate", function(_, dt)
        elapsed = elapsed + dt
        if elapsed < 0.25 then return end
        elapsed = 0
        FE:Tick()
    end)
end
