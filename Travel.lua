-- Travel planner: the fastest way from where you are to the current step, using walking/riding,
-- the flight paths you know, boats and the Darnassus portal. The arrow points at the first leg
-- ("Go to Gryth Thurden and fly to Booty Bay"); the guide window lists the whole trip.
--
-- Costs are seconds: walking ~7 yd/s (11 with a mount from 40) with a 30% detour allowance,
-- flying ~25 yd/s plus take-off/landing, boats ~2.5 minutes (wait + crossing), the portal 5 s.
-- Flight paths are only used between flight masters this character knows (learned from the
-- flight map whenever it opens; your race's capital is known from the start).
local _, ns = ...
local T = { cache = nil }
ns.Travel = T

local TELDRASSIL, DARNASSUS, RUTTHERAN_Y = 1438, 1457, 88
-- Feralas: Feathermoon Stronghold's island (Sardor Isle) lies west of this x; you need the ferry.
local FERALAS, FERALAS_ISLAND_X = 1444, 37
local WALK_DETOUR = 1.3
local FLY_SPEED, FLY_OVERHEAD = 25, 15
local BOAT_COST, PORTAL_COST = 150, 5
local REPLAN_SECONDS = 2

-- Boat piers, the Darnassus <-> Rut'theran portal and the Deeprun Tram.
-- Sources (2026-11-24), check with /cql here when passing through:
--   measured in game: Rut'theran pier; Menethil south pier = Theramore boat (Adam Lind says so).
--   Wowhead Forever (via fan guides): Menethil loop pier 4.5, 56.7; Auberdine loop pier 32.3, 44.1;
--     Southshore 50.7, 70.4; Stormwind boat 30.5, 40.9 (Auberdine) and 21.8, 56.9 (Stormwind Harbor);
--     Feathermoon ferry 31.0, 39.5 (island) and 43.5, 42.6 (Forgotten Coast).
--   Questie dock NPC spawns: Auberdine north pier (Rut'theran boat), roughly.
--   Rough: Theramore, Ratchet, Booty Bay.
-- `name` is the pier you walk to; `town` is the town it's in ("take the boat to Auberdine").
local DOCKS = {
    menethil_s = { map = 1437, x = 5.3, y = 63.1, name = "the south pier in Menethil Harbor", town = "Menethil Harbor" },
    menethil_n = { map = 1437, x = 4.5, y = 56.7, name = "the north pier in Menethil Harbor", town = "Menethil Harbor" },
    southshore = { map = 1424, x = 50.7, y = 70.4, name = "the Southshore dock", town = "Southshore" },
    auberdine_s = { map = 1439, x = 32.3, y = 44.1, name = "the south pier in Auberdine", town = "Auberdine" },
    auberdine_n = { map = 1439, x = 33.2, y = 40.2, name = "the north pier in Auberdine", town = "Auberdine" },
    auberdine_w = { map = 1439, x = 30.5, y = 40.9, name = "the Stormwind boat's pier in Auberdine (straight out from town)", town = "Auberdine" },
    stormwind = { map = 1453, x = 21.8, y = 56.9, name = "the southernmost dock in Stormwind Harbor", town = "Stormwind" },
    theramore = { map = 1445, x = 71.5, y = 56.0, name = "the Theramore docks", town = "Theramore" },
    ratchet = { map = 1413, x = 63.7, y = 38.6, name = "the Ratchet docks", town = "Ratchet" },
    bootybay = { map = 1434, x = 25.9, y = 73.1, name = "the Booty Bay docks", town = "Booty Bay" },
    rutheran = { map = TELDRASSIL, x = 55.2, y = 94.4, name = "the Rut'theran Village pier", town = "Rut'theran Village" },
    feathermoon = { map = FERALAS, x = 31.0, y = 39.5, name = "the Feathermoon ferry dock", town = "Feathermoon Stronghold" },
    forgottencoast = { map = FERALAS, x = 43.5, y = 42.6, name = "the ferry dock on the Forgotten Coast", town = "the Forgotten Coast" },
}
-- Boat routes (Forever Atlas and Output Lag boat guides, 2026-11). Two-way unless `oneway`.
-- Forever replaced the Menethil <-> Auberdine boat with a one-way loop
-- Menethil -> Southshore -> Auberdine -> Menethil. Riding past a stop is its own route with
-- `legs` crossings and a `note`; it costs a little less than getting off and back on.
-- Not modelled: Steamwheedle Port <-> Powderfuse Port (the Riverglades map ID isn't known yet).
local BOATS = {
    { "auberdine_w", "stormwind" },
    { "menethil_n", "southshore", oneway = true },
    { "southshore", "auberdine_s", oneway = true },
    { "auberdine_s", "menethil_n", oneway = true },
    { "menethil_n", "auberdine_s", oneway = true, legs = 2, note = "it stops at Southshore first - stay aboard" },
    { "southshore", "menethil_n", oneway = true, legs = 2, note = "it stops at Auberdine first - stay aboard" },
    { "auberdine_s", "southshore", oneway = true, legs = 2, note = "it stops at Menethil Harbor first - stay aboard" },
    { "menethil_s", "theramore" }, { "auberdine_n", "rutheran" }, { "bootybay", "ratchet" },
    { "feathermoon", "forgottencoast" },
}
-- Classic Era still has the original boats: a two-way Menethil <-> Auberdine boat, no Stormwind
-- Harbor boat and no Southshore stop. (Forever is WOW_PROJECT_CAMELOT, as Questie checks it.)
local FOREVER = WOW_PROJECT_ID ~= nil and WOW_PROJECT_ID == (WOW_PROJECT_CAMELOT or 18)
if not FOREVER then
    BOATS = {
        { "menethil_n", "auberdine_s" },
        { "menethil_s", "theramore" }, { "auberdine_n", "rutheran" }, { "bootybay", "ratchet" },
        { "feathermoon", "forgottencoast" },
    }
end
-- Links between two points: { end 1, end 2, cost = seconds, ride = what you take }; each end's
-- `dest` is where it takes you.
local PORTALS = {
    { { map = DARNASSUS, x = 30.0, y = 41.0, name = "the pink portal in Darnassus (west side of the Temple Gardens)", dest = "Rut'theran Village" },
      { map = TELDRASSIL, x = 55.0, y = 89.0, name = "the portal in Rut'theran Village", dest = "Darnassus" },
      cost = PORTAL_COST, ride = "the portal" },
    -- Deeprun Tram: Dwarven District (Stormwind, Wowhead Forever via loreforeverwow.com; another
    -- guide says 66.6, 34.7) and Tinker Town (Ironforge). A tram every minute or so, ~1 min ride.
    { { map = 1453, x = 69.6, y = 30.3, name = "the Deeprun Tram in the Dwarven District", dest = "Ironforge" },
      { map = 1455, x = 76.3, y = 51.2, name = "the Deeprun Tram in Tinker Town", dest = "Stormwind" },
      cost = 90, ride = "the Deeprun Tram" },
}
local CAPITAL = { Human = 352, Dwarf = 1573, Gnome = 1573, NightElf = 3838 }

------------------------------------------------------------------ geometry
local worldCache = {}
local function World(map, x, y)
    local key = map .. ":" .. x .. ":" .. y
    local c = worldCache[key]
    if c == nil then
        local ok, cont, pos = pcall(C_Map.GetWorldPosFromMapPos, map, CreateVector2D(x / 100, y / 100))
        c = (ok and pos) and { cont = cont, x = pos.x, y = pos.y } or false
        worldCache[key] = c
    end
    return c or nil
end

-- The Eastern Kingdoms aren't one open field: the mountains between the north (Ironforge, Loch
-- Modan, Wetlands...) and the south (Stormwind, Elwynn, Redridge...) can't be walked through, and
-- Searing Gorge is walled off (a locked gate from Loch Modan; most people fly in). A straight
-- walk between these areas would cut through mountains, so it isn't allowed: the planner has to
-- use a flight, the Deeprun Tram or a boat. Zones not listed share their continent's main area.
local AREA = {
    -- Eastern Kingdoms, south of the mountains
    [1453] = "ek_south", [1429] = "ek_south", [1436] = "ek_south", [1433] = "ek_south", [1431] = "ek_south",
    [1434] = "ek_south", [1428] = "ek_south", [1430] = "ek_south", [1435] = "ek_south", [1419] = "ek_south",
    -- Eastern Kingdoms, north of the mountains
    [1455] = "ek_north", [1426] = "ek_north", [1432] = "ek_north", [1437] = "ek_north", [1418] = "ek_north",
    [1417] = "ek_north", [1424] = "ek_north", [1416] = "ek_north", [1421] = "ek_north", [1420] = "ek_north",
    [1458] = "ek_north", [1425] = "ek_north", [1422] = "ek_north", [1423] = "ek_north",
    -- Searing Gorge
    [1427] = "searing",
}
T.AREA = AREA

-- Walkable region: the top of Teldrassil (with Darnassus), Rut'theran at its foot, Feathermoon's
-- island, or an area of a continent you can walk around in.
local function Region(p)
    if p.map == DARNASSUS then return "teldrassil" end
    if p.map == TELDRASSIL then return p.y >= RUTTHERAN_Y and "rutheran" or "teldrassil" end
    if p.map == FERALAS and p.x < FERALAS_ISLAND_X then return "feathermoon" end
    local w = World(p.map, p.x, p.y)
    if not w then return nil end
    return "c" .. tostring(w.cont) .. (AREA[p.map] and (":" .. AREA[p.map]) or "")
end
T.Region = Region

local function Dist(a, b)
    local wa, wb = World(a.map, a.x, a.y), World(b.map, b.x, b.y)
    if not (wa and wb) or wa.cont ~= wb.cont then return nil end
    return math.sqrt((wa.x - wb.x) ^ 2 + (wa.y - wb.y) ^ 2)
end

local function RunSpeed() return ns:Level() >= 40 and 11.2 or 7 end

------------------------------------------------------------------ known flight paths
local function Known()
    local k = ns.char.flights
    local _, race = UnitRace("player")
    if CAPITAL[race] then k[CAPITAL[race]] = true end -- every character starts with this one
    return k
end

local function FlightMasters() return (ns.TravelData and ns.TravelData.flightMasters) or {} end

-- Called when the flight map opens: you know the master you're standing at, and every node the
-- map shows as reachable. Node names look like "Sentinel Hill, Westfall".
function T:LearnFromTaxiMap()
    local here = ns.Travel:PlayerSpot()
    local known = Known()
    if here then
        local best, bestD
        for _, fm in ipairs(FlightMasters()) do
            local d = Dist(here, fm)
            if d and (not bestD or d < bestD) then best, bestD = fm, d end
        end
        if best and bestD < 60 then known[best.id] = true end
    end
    local n = NumTaxiNodes and NumTaxiNodes() or 0
    for i = 1, n do
        local okN, name = pcall(TaxiNodeName, i)
        local okT, kind = pcall(TaxiNodeGetType, i)
        if okN and okT and name and (kind == "REACHABLE" or kind == "CURRENT") then
            local town = name:match("^([^,]+)")
            for _, fm in ipairs(FlightMasters()) do
                if fm.town == town then known[fm.id] = true end
            end
        end
    end
    self.cache = nil
end

------------------------------------------------------------------ planning
function T:PlayerSpot()
    local map = C_Map.GetBestMapForUnit("player")
    if not map then return nil end
    local pos = C_Map.GetPlayerMapPosition(map, "player")
    if not pos then return nil end
    local x, y = pos:GetXY()
    if not x or (x == 0 and y == 0) then return nil end
    return { map = map, x = x * 100, y = y * 100 }
end

-- Dijkstra over: you, the step, known flight masters, docks and portal ends. `open` treats each
-- continent as one walkable area (the fallback when the walls leave no way there).
local function Plan(start, goal, open)
    local Region = open and function(p)
        local r = Region(p)
        return r and (r:match("^(c%d+)") or r) or nil
    end or Region
    local nodes = { { p = start, kind = "start" }, { p = goal, kind = "goal" } }
    local known = Known()
    for _, fm in ipairs(FlightMasters()) do
        if known[fm.id] then nodes[#nodes + 1] = { p = fm, kind = "fm", fm = fm } end
    end
    local dockIndex = {}
    for key, d in pairs(DOCKS) do nodes[#nodes + 1] = { p = d, kind = "dock", dock = key }; dockIndex[key] = #nodes end
    local portalEnds = {}
    for pi, pair in ipairs(PORTALS) do
        for e = 1, 2 do nodes[#nodes + 1] = { p = pair[e], kind = "portal", portal = pi, side = e }; portalEnds[#portalEnds + 1] = #nodes end
    end
    for _, n in ipairs(nodes) do n.region = Region(n.p) end

    local speed = RunSpeed()
    local function edges(i)
        local out, a = {}, nodes[i]
        for j, b in ipairs(nodes) do
            if j ~= i and a.region and a.region == b.region then
                local d = Dist(a.p, b.p)
                if d then out[#out + 1] = { j, d * WALK_DETOUR / speed, "walk" } end
            end
        end
        if a.kind == "fm" then
            for j, b in ipairs(nodes) do
                if j ~= i and b.kind == "fm" then
                    local d = Dist(a.p, b.p)
                    if d then out[#out + 1] = { j, d / FLY_SPEED + FLY_OVERHEAD, "fly" } end
                end
            end
        end
        if a.kind == "dock" then
            for _, route in ipairs(BOATS) do
                local other = (route[1] == a.dock and route[2]) or (not route.oneway and route[2] == a.dock and route[1])
                if other then out[#out + 1] = { dockIndex[other], BOAT_COST * (route.legs or 1) - 10 * ((route.legs or 1) - 1), "boat", route } end
            end
        end
        if a.kind == "portal" then
            for _, j in ipairs(portalEnds) do
                local b = nodes[j]
                if b.portal == a.portal and b.side ~= a.side then out[#out + 1] = { j, PORTALS[a.portal].cost, "portal", PORTALS[a.portal] } end
            end
        end
        return out
    end

    local dist, prev, how, via, done = { [1] = 0 }, {}, {}, {}, {}
    while true do
        local u, best
        for i, d in pairs(dist) do if not done[i] and (not best or d < best) then u, best = i, d end end
        if not u or u == 2 then break end
        done[u] = true
        for _, e in ipairs(edges(u)) do
            local v, cost, kind = e[1], e[2], e[3]
            local nd = best + cost
            if not done[v] and (not dist[v] or nd < dist[v]) then dist[v], prev[v], how[v], via[v] = nd, u, kind, e[4] end
        end
    end
    if not dist[2] then return nil end

    local legs, v = {}, 2
    while prev[v] do
        table.insert(legs, 1, { kind = how[v], from = nodes[prev[v]], to = nodes[v], route = via[v] })
        v = prev[v]
    end
    return legs, dist[2]
end

T.Plan = Plan -- for the tests

local function NodeName(n)
    if n.kind == "fm" then return n.fm.town end
    if n.kind == "dock" then return DOCKS[n.dock].name end
    if n.kind == "portal" then return n.p.name end
    return "your destination"
end

local function BoatText(leg)
    local note = leg.route and leg.route.note
    return "take the boat to " .. DOCKS[leg.to.dock].town .. (note and (" (" .. note .. ")") or "")
end

local function PortalText(leg)
    return "take " .. ((leg.route and leg.route.ride) or "the portal") .. " to " .. leg.from.p.dest
end

-- Turns the leg list into instructions; consecutive walking legs are merged.
local function Describe(legs)
    local out = {}
    for i, leg in ipairs(legs) do
        local nextLeg = legs[i + 1]
        if leg.kind == "walk" then
            if leg.to.kind ~= "goal" then
                local action = nextLeg and (nextLeg.kind == "fly" and ("and fly to " .. nextLeg.to.fm.town)
                    or nextLeg.kind == "boat" and ("and " .. BoatText(nextLeg))
                    or nextLeg.kind == "portal" and ("and " .. PortalText(nextLeg))) or ""
                local where = leg.to.kind == "fm" and (leg.to.fm.name .. " (flight master, " .. leg.to.fm.town .. ")") or NodeName(leg.to)
                out[#out + 1] = { p = leg.to.p, text = "Go to " .. where .. " " .. action }
            end
        elseif leg.kind == "fly" then
            if i == 1 then out[#out + 1] = { p = leg.from.p, text = "Fly to " .. leg.to.fm.town .. " from " .. leg.from.fm.name } end
        elseif leg.kind == "boat" then
            if i == 1 then
                local t = BoatText(leg)
                out[#out + 1] = { p = leg.from.p, text = t:sub(1, 1):upper() .. t:sub(2) }
            end
        elseif leg.kind == "portal" then
            if i == 1 then
                local t = PortalText(leg)
                out[#out + 1] = { p = leg.from.p, text = t:sub(1, 1):upper() .. t:sub(2) }
            end
        end
    end
    return out
end

-- The first stop to head for before `step` (nil when going straight there is fastest), plus the
-- full list of instructions for the guide window.
function T:Hop(step)
    if not (step and step.map and step.x) then return nil end
    local now = GetTime()
    local here = self:PlayerSpot()
    if not here then return nil end
    local c = self.cache
    if c and c.step == step and c.map == here.map and now - c.t < REPLAN_SECONDS then return c.hop, c.list end

    local goal = { map = step.map, x = step.x, y = step.y }
    local legs = Plan(here, goal) or Plan(here, goal, true)
    local list = legs and Describe(legs) or {}
    local first = list[1]
    local hop = first and { map = first.p.map, x = first.p.x, y = first.p.y, text = first.text } or nil
    self.cache = { step = step, map = here.map, t = now, hop = hop, list = list }
    return hop, list
end

function T:Enable()
    local f = CreateFrame("Frame")
    pcall(f.RegisterEvent, f, "TAXIMAP_OPENED")
    f:SetScript("OnEvent", function() T:LearnFromTaxiMap() end)
end
