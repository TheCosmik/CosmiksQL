-- Trainer reminder: class trainers have new spells or ranks at every even level, so when you reach
-- one you haven't trained at, the guide says so and offers to point the arrow at your nearest
-- class trainer (/cql trainer does the same). Opening a class trainer counts as trained.
local _, ns = ...
local T = {}
ns.Trainer = T

local TITLE = {
    WARRIOR = "Warrior Trainer", PALADIN = "Paladin Trainer", HUNTER = "Hunter Trainer", ROGUE = "Rogue Trainer",
    PRIEST = "Priest Trainer", SHAMAN = "Shaman Trainer", MAGE = "Mage Trainer", WARLOCK = "Warlock Trainer",
    DRUID = "Druid Trainer",
}
-- Horde cities and starting zones: their trainers won't train you.
local HORDE = { [1411] = true, [1412] = true, [1413] = true, [1420] = true, [1421] = true, [1454] = true, [1456] = true, [1458] = true }
-- Where to send you when no trainer is on this continent: your race's capital.
local CAPITAL = { Human = 1453, Dwarf = 1455, Gnome = 1455, NightElf = 1457 }

local function Class() return select(2, UnitClass("player")) end

-- The first even level after the one you last trained at.
function T:NextLevel()
    local t = ns.char.trainedLevel or 0
    return t + (t % 2 == 0 and 2 or 1)
end

function T:Due()
    if not ns.db.trainer then return false end
    local level = ns:Level()
    local maxLevel = GetMaxPlayerLevel and GetMaxPlayerLevel() or 60
    return level >= 2 and level >= self:NextLevel() and (ns.char.trainedLevel or 0) < maxLevel
end

-- Nearest class trainer from the NPC list: { name, title, map, x, y }, or nil.
function T:Nearest()
    local title = TITLE[Class() or ""]
    if not title then return nil end
    local best, bestD, fallback
    local capital = CAPITAL[select(2, UnitRace("player")) or ""]
    for _, e in ipairs(ns.NpcData or {}) do
        if e[2] == title and not HORDE[e[3]] then
            local d = ns.Arrow:Distance({ map = e[3], x = e[4], y = e[5] })
            if d and (not bestD or d < bestD) then best, bestD = e, d end
            if not fallback or (e[3] == capital and fallback[3] ~= capital) then fallback = e end
        end
    end
    return best or fallback
end

function T:GoTo()
    local e = self:Nearest()
    if not e then
        ns.Print("No class trainer found in the NPC list for your class.")
        return
    end
    ns:GoTo(e[1], e[2], e[3], e[4], e[5])
end

-- The guide's line, or nil when there's nothing to train.
function T:Line()
    if not self:Due() then return nil end
    local title = TITLE[Class() or ""] or "class trainer"
    return string.format("|cff3fe066Train:|r new spells since level %d - visit a %s", self:NextLevel(), title)
end

function T:Toggle()
    ns.db.trainer = not ns.db.trainer
    ns.Print("Trainer reminders %s.", ns.OnOff(ns.db.trainer))
    ns.Guide:Update()
end

function T:OnTrainer()
    if IsTradeskillTrainer and IsTradeskillTrainer() then return end -- a profession trainer
    local was = self:Due()
    ns.char.trainedLevel = ns:Level()
    if was then ns.Guide:Update() end
    if ns.manual and ns.manual.title and TITLE[Class() or ""] == ns.manual.title then ns:ClearGoTo() end
end

function T:Enable()
    -- A character from before this feature: assume it's trained up to now.
    if (ns.char.trainedLevel or 0) == 0 and ns:Level() > 1 then ns.char.trainedLevel = ns:Level() end
    local f = CreateFrame("Frame")
    pcall(f.RegisterEvent, f, "TRAINER_SHOW")
    pcall(f.RegisterEvent, f, "PLAYER_LEVEL_UP")
    f:SetScript("OnEvent", function(_, event, level)
        if event == "TRAINER_SHOW" then T:OnTrainer(); return end
        if type(level) == "number" and ns.db.trainer and level % 2 == 0 and level >= T:NextLevel() then
            ns.Print("Level %d: new spells at your class trainer. Press Train on the guide or type /cql trainer.", level)
        end
    end)
end
