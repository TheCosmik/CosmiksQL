-- NPC search (/cql find, or the Find button): type part of a name, a title or a service
-- ("innkeeper", "repair", "flight master", "auction house"), optionally with a zone
-- ("stormwind flight master"), click a result, and the arrow takes you there by the fastest travel.
-- Data: ns.NpcData = { { name, title, map, x, y, search words }, ... } (Routes/<Flavor>/NpcData.lua).
local _, ns = ...
local S = {}
ns.Search = S

local ROWS, ROW_H, WIDTH = 12, 20, 360
-- Below the search box (bottom at -50) sits the hint line (-56 to about -68); the quick picks
-- and the result rows start under it.
local QUICK_TOP, LIST_TOP = 76, 74

local zoneNames = {}
local function ZoneLower(map)
    local z = zoneNames[map]
    if not z then
        local info = C_Map.GetMapInfo and C_Map.GetMapInfo(map)
        z = info and info.name and info.name:lower() or ""
        zoneNames[map] = z
    end
    return z
end

-- General searches: what you want rather than who. Each lists every NPC whose title has one of
-- these words in it, nearest first. Add a zone to narrow it down ("ironforge ammo").
local GENERAL_GOODS = { "general goods", "general supplies", "general trade", "trade supplies", "trade goods", "tradesman" }
local function With(list, ...) local t = { ... }; for _, v in ipairs(list) do t[#t + 1] = v end; return t end
local CATEGORIES = {
    { words = { "ammo", "ammunition", "shot", "shots" }, label = "sells ammo",
        titles = With(GENERAL_GOODS, "bowyer", "bow merchant", "fletcher", "gunsmith", "gun merchant") },
    { words = { "arrow", "arrows" }, label = "sells arrows", titles = With(GENERAL_GOODS, "bowyer", "bow merchant", "fletcher") },
    { words = { "bullet", "bullets" }, label = "sells bullets", titles = With(GENERAL_GOODS, "gunsmith", "gun merchant") },
    { words = { "food", "drink", "drinks", "water", "eat" }, label = "sells food or drink",
        titles = With(GENERAL_GOODS, "food & drink", "innkeeper", "baker", "butcher", "bartender", "barmaid", "waitress",
            "fruit", "meat vendor", "drink vendor", "fish vendor") },
    { words = { "pet food", "petfood" }, label = "sells pet food",
        titles = { "butcher", "meat vendor", "fish vendor", "baker", "fruit", "food & drink", "innkeeper" } },
    { words = { "reagent", "reagents" }, label = "sells reagents", titles = { "reagent" } },
    { words = { "poison", "poisons" }, label = "sells poisons", titles = { "poison" } },
    { words = { "bandage", "bandages", "first aid" }, label = "teaches First Aid", titles = { "first aid", "physician" } },
    { words = { "mount", "mounts", "riding" }, label = "sells mounts",
        titles = { "horse breeder", "riding", "ram breeder", "mechanostrider", "saber handler" } },
    { words = { "bag", "bags" }, label = "sells bags", titles = With(GENERAL_GOODS, "bag vendor", "bags") },
    { words = { "weapon", "weapons" }, label = "sells weapons",
        titles = { "weapon", "blade merchant", "axe merchant", "mace", "staff merchant", "bowyer", "gunsmith", "gun merchant", "bow merchant" } },
    { words = { "armor", "armour" }, label = "sells armor", titles = { "armor merchant", "armorer", "clothier", "shield merchant", "robe" } },
    { words = { "pet trainer", "pet skills" }, label = "trains pets", titles = { "pet trainer" } },
    { words = { "class trainer", "my trainer" }, label = "trains your class", titles = "class" },
    -- Services, matched on the NPC list's service words as well as titles.
    { words = { "flight master", "flight", "flights", "fp", "taxi", "gryphon" }, label = "is a flight master",
        titles = {}, services = { "flight master" } },
    { words = { "inn", "innkeeper", "hearth", "hearthstone" }, label = "is an innkeeper", titles = { "innkeeper" } },
    { words = { "repair", "repairs" }, label = "repairs gear", titles = {}, services = { "repair" } },
    { words = { "auction house", "auction", "ah", "auctioneer" }, label = "runs an auction house", titles = {}, services = { "auction house" } },
    { words = { "bank", "banker" }, label = "is a banker", titles = { "banker" } },
    { words = { "stable", "stable master" }, label = "is a stable master", titles = { "stable master" } },
}
local CATEGORY, KEYS = {}, {}
for _, c in ipairs(CATEGORIES) do for _, w in ipairs(c.words) do CATEGORY[w] = c; KEYS[#KEYS + 1] = w end end
table.sort(KEYS, function(a, b) return #a > #b end) -- "pet food" before "food"

local CLASS_TITLE = { WARRIOR = "warrior trainer", PALADIN = "paladin trainer", HUNTER = "hunter trainer",
    ROGUE = "rogue trainer", PRIEST = "priest trainer", SHAMAN = "shaman trainer", MAGE = "mage trainer",
    WARLOCK = "warlock trainer", DRUID = "druid trainer" }

-- The general search in `q`, if any, and the rest of the text (a zone to narrow it to).
local function Category(q)
    if CATEGORY[q] then return CATEGORY[q], "" end
    for _, w in ipairs(KEYS) do
        local c = CATEGORY[w]
        if q:sub(1, #w + 1) == w .. " " then return c, q:sub(#w + 2) end
        if q:sub(-(#w + 1)) == " " .. w then return c, q:sub(1, #q - #w - 1) end
    end
end

local function Matches(c, e)
    e.ltitle = e.ltitle or e[2]:lower()
    e.lservices = e.lservices or (e[6] or ""):lower()
    local titles = c.titles
    if titles == "class" then titles = { CLASS_TITLE[select(2, UnitClass("player")) or ""] or "trainer" } end
    if e.ltitle ~= "" then
        for _, t in ipairs(titles) do if e.ltitle:find(t, 1, true) then return true end end
    end
    for _, s in ipairs(c.services or {}) do if e.lservices:find(s, 1, true) then return true end end
    return false
end

-- The general search's results: every matching NPC (in the zone, if one was given), nearest first.
function S:FindCategory(c, zone, limit)
    local hits = {}
    for _, e in ipairs(ns.NpcData or {}) do
        if Matches(c, e) and (zone == "" or ZoneLower(e[3]):find(zone, 1, true)) then
            hits[#hits + 1] = { e = e, dist = ns.Arrow:Distance({ map = e[3], x = e[4], y = e[5] }) }
        end
    end
    table.sort(hits, function(a, b)
        if (a.dist ~= nil) ~= (b.dist ~= nil) then return a.dist ~= nil end
        if a.dist and b.dist and a.dist ~= b.dist then return a.dist < b.dist end
        return a.e[1] < b.e[1]
    end)
    local out = {}
    for i = 1, math.min(#hits, limit) do out[i] = hits[i] end
    return out, #hits
end

-- Places: every zone and city (from the game's own map names) and every flight master town.
-- A zone takes you to its main town: its flight master if it has one, else an innkeeper, else
-- the middle of the map. Entries look like NPC entries: { name, title, map, x, y }.
local FIRST_MAP, LAST_MAP = 1411, 1458
function S:Places()
    if self.places then return self.places end
    local list, seen = {}, {}
    local fms = (ns.TravelData and ns.TravelData.flightMasters) or {}
    local function Inn(map)
        for _, e in ipairs(ns.NpcData or {}) do if e[3] == map and e[2] == "Innkeeper" then return e end end
    end
    for map = FIRST_MAP, LAST_MAP do
        local info = C_Map.GetMapInfo and C_Map.GetMapInfo(map)
        local name = info and info.name
        if name and name ~= "" and not seen[name] then
            seen[name] = true
            local fm
            for _, f in ipairs(fms) do if f.map == map then fm = f; break end end
            local inn = not fm and Inn(map)
            local e
            if fm then e = { name, "Zone - " .. fm.town .. " flight master", map, fm.x, fm.y }
            elseif inn then e = { name, "Zone - the inn", map, inn[4], inn[5] }
            else e = { name, "Zone", map, 50, 50 } end
            e.place = true
            list[#list + 1] = e
        end
    end
    for _, f in ipairs(fms) do
        if not seen[f.town] then
            seen[f.town] = true
            list[#list + 1] = { f.town, "Town in " .. (f.zone or "?") .. " - flight master", f.map, f.x, f.y, place = true }
        end
    end
    self.places = list
    return list
end

-- Places whose name starts with (best) or contains the text; nearest first within each.
function S:FindPlaces(q)
    if #q < 3 then return {} end
    local hits = {}
    for _, e in ipairs(self:Places()) do
        e.lname = e.lname or e[1]:lower()
        local score = e.lname:sub(1, #q) == q and 0 or (e.lname:find(q, 1, true) and 1)
        if score then hits[#hits + 1] = { e = e, score = score, dist = ns.Arrow:Distance({ map = e[3], x = e[4], y = e[5] }) } end
    end
    table.sort(hits, function(a, b)
        if a.score ~= b.score then return a.score < b.score end
        return a.e[1] < b.e[1]
    end)
    return hits
end

-- Best matches first: the name starts with the text, then contains it, then the title or a
-- service word does ("flight master", "auction house"), then every word you typed appears
-- somewhere in the name, title, service words or zone ("stormwind flight master").
-- Nearest first within each group. Returns up to `limit` entries.
function S:Find(text, limit)
    limit = limit or ROWS
    local q = (text or ""):lower():gsub("^%s+", ""):gsub("%s+$", ""):gsub("%s+", " ")
    if #q < 2 then return {} end
    local cat, zone = Category(q)
    if cat then
        local out, count = self:FindCategory(cat, zone, limit)
        self.category, self.categoryCount = cat, count
        return out
    end
    self.category = nil
    local words = {}
    for w in q:gsub("[^%w%s]", " "):gmatch("%S+") do words[#words + 1] = w end
    local hits = {}
    for _, e in ipairs(ns.NpcData or {}) do
        e.lname = e.lname or e[1]:lower()
        e.lmore = e.lmore or (e[2] .. " " .. (e[6] or "")):lower()
        local score
        if e.lname:sub(1, #q) == q then score = 0
        elseif e.lname:find(q, 1, true) then score = 1
        elseif e.lmore:find(q, 1, true) then score = 2
        elseif #words > 1 then
            local all = " " .. (e.lname .. " " .. e.lmore .. " " .. ZoneLower(e[3])):gsub("[^%w]", " ") -- words start after a space
            score = 3
            for _, w in ipairs(words) do
                if not all:find(" " .. w, 1, true) then score = nil; break end -- word starts only: "ah" is not "Sarah"
            end
        end
        if score then hits[#hits + 1] = { e = e, score = score } end
    end
    table.sort(hits, function(a, b) if a.score ~= b.score then return a.score < b.score end return a.e[1] < b.e[1] end)
    -- Distances only for the best few hundred (cheap enough to do on every keypress).
    local top = {}
    for i = 1, math.min(#hits, 300) do
        local h = hits[i]
        h.dist = ns.Arrow:Distance({ map = h.e[3], x = h.e[4], y = h.e[5] })
        top[#top + 1] = h
    end
    table.sort(top, function(a, b)
        if a.score ~= b.score then return a.score < b.score end
        if (a.dist ~= nil) ~= (b.dist ~= nil) then return a.dist ~= nil end
        if a.dist and b.dist and a.dist ~= b.dist then return a.dist < b.dist end
        return a.e[1] < b.e[1]
    end)
    -- Zones and towns that match go first (a few), then the NPCs.
    local out = {}
    for _, p in ipairs(self:FindPlaces(q)) do
        if #out >= math.min(3, limit) then break end
        out[#out + 1] = p
    end
    for i = 1, #top do
        if #out >= limit then break end
        out[#out + 1] = top[i]
    end
    return out
end

local function ZoneName(map)
    local info = C_Map.GetMapInfo and C_Map.GetMapInfo(map)
    return info and info.name or "?"
end

function S:Pick(entry)
    ns:GoTo(entry[1], entry[2], entry[3], entry[4], entry[5])
    if self.frame then self.frame:Hide() end
end

-- Quick picks: shown while the search box is empty. Click one and the arrow goes to the nearest
-- of them; right-click lists them all. { label, search word, classes (nil = everyone) }
local QUICK = {
    { "Flight Master", "flight master" }, { "Innkeeper", "innkeeper" }, { "Repair", "repair" },
    { "Auction House", "auction house" }, { "Bank", "bank" }, { "Class Trainer", "class trainer" },
    { "Food & Water", "food" }, { "Bags", "bags" }, { "First Aid", "first aid" },
    { "Ammo", "ammo", { HUNTER = true } }, { "Pet Food", "pet food", { HUNTER = true } },
    { "Stable Master", "stable master", { HUNTER = true } }, { "Pet Trainer", "pet trainer", { HUNTER = true } },
    { "Reagents", "reagents", { MAGE = true, PRIEST = true, DRUID = true, SHAMAN = true, PALADIN = true, WARLOCK = true, ROGUE = true } },
    { "Poisons", "poison", { ROGUE = true } },
}

function S:QuickList()
    local class, out = select(2, UnitClass("player")), {}
    for _, q in ipairs(QUICK) do if not q[3] or q[3][class or ""] then out[#out + 1] = q end end
    return out
end

-- Point the arrow at the nearest NPC for a quick pick.
function S:Quick(word)
    local results = self:Find(word, 1)
    if results[1] then
        self:Pick(results[1].e)
    else
        ns.Print("No %s found in the NPC list.", word)
    end
end

function S:Refresh()
    local f = self.frame
    local results = self:Find(f.box:GetText(), ROWS)
    for i, row in ipairs(f.rows) do
        local h = results[i]
        row.entry = h and h.e or nil
        if h then
            local e = h.e
            local dist = h.dist and string.format("%d yd", math.floor(h.dist + 0.5)) or ZoneName(e[3])
            row.label:SetText(string.format("|cff%s%s|r%s  |cff888888%s%s|r", e.place and "3fe066" or "ffffff", e[1],
                e[2] ~= "" and (" |cffffd200<" .. e[2] .. ">|r") or "", h.dist and (ZoneName(e[3]) .. ", ") or "", dist))
            row:Show()
        else
            row:Hide()
        end
    end
    local q = f.box:GetText() or ""
    for _, b in ipairs(f.quick) do if #q < 2 then b:Show() else b:Hide() end end
    local hint
    if #q < 2 then
        hint = "|cff3fe066Click|r: go to the nearest.  |cff3fe066Right-click|r: list them all."
    elseif #results == 0 then
        hint = "No matches."
    elseif self.category then
        hint = string.format("|cff3fe066Everyone who %s|r, nearest first (%d found).", self.category.label, self.categoryCount or #results)
    else
        hint = ""
    end
    f.hint:SetText(hint)
    -- Fit the window to what it shows: the quick picks, or the result rows.
    if #q < 2 then
        f:SetHeight(QUICK_TOP + math.ceil(#f.quick / 3) * 28 + 8)
    else
        f:SetHeight(LIST_TOP + math.max(1, #results) * ROW_H + 10)
    end
end

function S:Create()
    local f = CreateFrame("Frame", "CosmiksQLSearch", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    f:SetSize(WIDTH, LIST_TOP + ROWS * ROW_H + 10)
    f:SetPoint("CENTER", 0, 80)
    f:SetFrameStrata("DIALOG")
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    ns.UI.Skin(f, 0.95)

    f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    f.title:SetPoint("TOPLEFT", 12, -8)
    f.title:SetText(ns.UI.TITLE .. "  |cffaaaaaaFind an NPC|r")
    ns.UI.Close(f, function() f:Hide() end)

    f.box = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
    f.box:SetSize(WIDTH - 30, 20)
    f.box:SetPoint("TOPLEFT", 16, -30)
    f.box:SetAutoFocus(true)
    f.box:SetScript("OnTextChanged", function() S:Refresh() end)
    f.box:SetScript("OnEscapePressed", function() f:Hide() end)
    f.box:SetScript("OnEnterPressed", function() if f.rows[1].entry then S:Pick(f.rows[1].entry) end end)

    f.hint = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    f.hint:SetPoint("TOPLEFT", f.box, "BOTTOMLEFT", -4, -6)
    f.hint:SetWidth(WIDTH - 24)
    f.hint:SetJustifyH("LEFT")
    f.hint:SetWordWrap(false)

    f.rows = {}
    for i = 1, ROWS do
        local row = CreateFrame("Button", nil, f)
        row:SetSize(WIDTH - 24, ROW_H)
        row:SetPoint("TOPLEFT", 12, -LIST_TOP - (i - 1) * ROW_H)
        row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
        row.label = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.label:SetPoint("LEFT", 4, 0)
        row.label:SetWidth(WIDTH - 32)
        row.label:SetJustifyH("LEFT")
        row:SetScript("OnClick", function(self) if self.entry then S:Pick(self.entry) end end)
        row:Hide()
        f.rows[i] = row
    end

    -- Quick-pick buttons, three to a row, where the results go.
    f.quick = {}
    local cols, gap = 3, 4
    local bw = math.floor((WIDTH - 24 - gap * (cols - 1)) / cols)
    for i, q in ipairs(self:QuickList()) do
        local b = ns.UI.Button(f, q[1], bw, 24, nil,
            "Click: point the arrow at the nearest " .. q[1]:lower() .. ". Right-click: list them all, nearest first.")
        b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        b:SetScript("OnClick", function(_, button)
            if button == "RightButton" then f.box:SetText(q[2]); f.box:SetFocus() else S:Quick(q[2]) end
        end)
        b.word = q[2]
        local r, c = math.floor((i - 1) / cols), (i - 1) % cols
        b:SetPoint("TOPLEFT", 12 + c * (bw + gap), -QUICK_TOP - r * (24 + gap))
        f.quick[i] = b
    end

    if UISpecialFrames then table.insert(UISpecialFrames, "CosmiksQLSearch") end -- Esc closes it
    f:Hide()
    self.frame = f
end

function S:Open(text)
    if not self.frame then self:Create() end
    self.frame:Show()
    self.frame.box:SetText(text or "")
    self:Refresh()
end
