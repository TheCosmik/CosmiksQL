-- Route engine: builds the single optimal route for this character and works out
-- which step you are on from your level, quest log and completion history.
--
-- Step types:
--   accept   { qid, quest, npc, x, y }          done when the quest is in your log or turned in
--   complete { qid, quest, x, y }               done when the quest's objectives are finished
--   turnin   { qid, quest, npc, x, y }          done when the quest is turned in
--   goto     { text, x, y }                     done when you arrive, or the next step is done
--   grind    { level, x, y }                    done when you reach the level
-- Optional on any step: map (uiMapID, defaults to the route's map), note, lvl (min level),
-- reward (quest reward choice index for auto turn-in).
local _, ns = ...
local E = { steps = {}, questIds = {}, questTitles = {}, questMeta = {}, outleveledCache = {}, index = 1 }

-- Quest XP is full until you're 5 levels above a quest, then falls 20% per level. From 6
-- levels above it's no longer worth the trip, so the route drops it.
E.OUTLEVEL = 6
ns.Engine = E

local TYPE_LABEL = {
    accept = "|cffffd200Accept|r",
    complete = "|cffff9a3cComplete|r",
    turnin = "|cff40ff40Turn in|r",
    ["goto"] = "|cff4fc3ffGo to|r",
    grind = "|cffc77dffGrind|r",
    corpse = "|cffb0b0ffGhost|r",
}

function E:Build()
    wipe(self.steps); wipe(self.questIds); wipe(self.questTitles); wipe(self.questMeta)
    local faction = UnitFactionGroup("player")
    local _, race = UnitRace("player") -- file token: "Human", "Dwarf", "NightElf", "Gnome", "Orc", "Scourge", ...

    local chosen = {}
    for _, r in ipairs(ns.routes) do
        if (not r.faction or r.faction == faction) and (not r.races or r.races[race]) then
            chosen[#chosen + 1] = r
        end
    end
    table.sort(chosen, function(a, b) return (a.order or 0) < (b.order or 0) end)

    for _, r in ipairs(chosen) do
        for i, s in ipairs(r.steps) do
            s.route = r
            s.map = s.map or r.map
            s.key = r.id .. ":" .. s.type .. ":" .. (s.qid or i)
            self.steps[#self.steps + 1] = s
            if s.qid then
                self.questIds[s.qid] = true
                if s.quest then self.questTitles[s.quest:lower()] = s.qid end
                local meta = self.questMeta[s.qid] or {}
                meta.ql = meta.ql or s.ql
                if s.unlocks then meta.unlocks = s.unlocks end
                self.questMeta[s.qid] = meta
            end
        end
    end
    self.routeNames = {}
    for _, r in ipairs(chosen) do self.routeNames[#self.routeNames + 1] = r.name or r.id end
end

-- Is the quest-carrying step after i done? Lets "goto" steps sync when you're already ahead.
function E:NextQuestStepDone(i)
    for j = i + 1, #self.steps do
        local s = self.steps[j]
        if s.type ~= "goto" then return self:IsDone(s, j) end
    end
    return false
end

-- Is this quest too low for you to bother with? True when all of these hold:
--   * you're at least OUTLEVEL levels above it
--   * it isn't in your log (a quest you hold is always finished and turned in)
--   * it isn't turned in already
--   * nothing it unlocks later on the route is still needed
-- Cached per sync; the cache is cleared in E:Update().
function E:Outleveled(questID)
    if not ns.db.autoSkip then return false end
    local cache = self.outleveledCache
    if cache[questID] ~= nil then return cache[questID] end
    cache[questID] = false -- guards against cycles while we work it out
    local Q, meta = ns.Quests, self.questMeta[questID]
    local result = false
    if meta and meta.ql and not Q:InLog(questID) and not Q:IsTurnedIn(questID)
        and ns:Level() >= meta.ql + self.OUTLEVEL then
        result = true
        for _, unlocked in ipairs(meta.unlocks or {}) do
            if self:StillNeeded(unlocked) then result = false break end
        end
    end
    cache[questID] = result
    return result
end

-- A later quest still has to be done (so its prerequisites stay on the route).
function E:StillNeeded(questID)
    local Q = ns.Quests
    if Q:InLog(questID) or Q:IsTurnedIn(questID) then return false end
    if ns.char.skippedQuests[questID] then return false end
    return not self:Outleveled(questID)
end

function E:IsDone(s, i)
    local char, Q = ns.char, ns.Quests
    if char.skipped[s.key] then return true end
    if s.qid and char.skippedQuests[s.qid] and not Q:InLog(s.qid) then return true end
    if s.qid and self:Outleveled(s.qid) then return true end

    local t = s.type
    if t == "accept" then
        return Q:InLog(s.qid) or Q:IsTurnedIn(s.qid)
    elseif t == "complete" then
        return Q:IsTurnedIn(s.qid) or Q:IsComplete(s.qid)
    elseif t == "turnin" then
        return Q:IsTurnedIn(s.qid)
    elseif t == "grind" then
        return ns:Level() >= s.level
    elseif t == "goto" then
        return char.reached[s.key] or self:NextQuestStepDone(i)
    end
    return false
end

function E:Update()
    self.outleveledCache = {}
    self.first = #self.steps + 1
    for i, s in ipairs(self.steps) do
        if not self:IsDone(s, i) then
            self.first = i
            break
        end
    end
    self.index = self.first
    self:PickNearest()
end

-- When the route has several "complete" steps in a row (kill/collect objectives in the same
-- area), their order doesn't matter, so point at whichever unfinished one is closest to you.
-- The current pick gets a 25% bonus so the arrow doesn't flip between two similar distances.
-- Returns true when the pick changed.
function E:PickNearest()
    local s = self.steps[self.first]
    if not s or s.type ~= "complete" then
        local changed = self.index ~= self.first
        self.index = self.first
        return changed
    end
    local best, bestDist
    for j = self.first, #self.steps do
        local t = self.steps[j]
        if t.type ~= "complete" then break end
        if not self:IsDone(t, j) then
            local d = ns.Arrow:Distance(t)
            if d then
                if t.key == self.pickedKey then d = d * 0.75 end
                if not bestDist or d < bestDist then best, bestDist = j, d end
            end
        end
    end
    local pick = best or self.first
    local changed = pick ~= self.index
    self.index = pick
    self.pickedKey = self.steps[pick].key
    return changed
end

-- No current step while the route is switched off (Options > Questing): the arrow then follows
-- the quests you track yourself (Focus.lua).
function E:RouteOn() return ns.db.route ~= false end
function E:Current() if not self:RouteOn() then return nil end return self.steps[self.index] end

-- The next unfinished steps after the current one (including any the nearest-pick jumped over).
function E:Upcoming(count)
    local list = {}
    if not self:RouteOn() then return list end
    for i = (self.first or self.index), #self.steps do
        if #list >= count then break end
        if i ~= self.index and not self:IsDone(self.steps[i], i) then list[#list + 1] = self.steps[i] end
    end
    return list
end

function E:ZoneName(s)
    local info = s and s.map and C_Map.GetMapInfo(s.map)
    return info and info.name or "?"
end

-- Returns label, main text, and an optional warning line.
function E:Describe(s)
    local label, text, warn = TYPE_LABEL[s.type] or s.type, "", nil
    local q = s.quest and ("|cffffffff" .. s.quest .. "|r") or ""
    if s.type == "accept" then
        text = q .. (s.npc and (" from " .. s.npc) or "")
        if s.lvl and ns:Level() < s.lvl then
            warn = string.format("Needs level %d (you are %d)", s.lvl, ns:Level())
        end
    elseif s.type == "complete" then
        text = q
    elseif s.type == "turnin" then
        text = q .. (s.npc and (" to " .. s.npc) or "")
        if not ns.Quests:IsComplete(s.qid) and ns.Quests:InLog(s.qid) then
            warn = "Quest objectives aren't finished yet"
        elseif not ns.Quests:InLog(s.qid) then
            warn = "This quest isn't in your log"
        end
    elseif s.type == "goto" or s.type == "corpse" then
        text = s.text or self:ZoneName(s)
    elseif s.type == "grind" then
        local xp, max = UnitXP("player"), UnitXPMax("player")
        text = string.format("to level %d (you are %d, %d%% of the way)", s.level, ns:Level(),
            max > 0 and math.floor(xp / max * 100) or 0)
    end
    return label, text, warn
end

-- Objective lines for the step's quest, straight from the quest log.
function E:Objectives(s)
    local q = s.qid and ns.Quests.log[s.qid]
    return q and q.objectives or nil
end

function E:Skip()
    local s = self:Current()
    if not s then return end
    ns.char.skipped[s.key] = true
    table.insert(ns.char.skipOrder, s.key)
    if s.type == "accept" and s.qid then ns.char.skippedQuests[s.qid] = true end
    ns.Print("Skipped: %s", select(2, self:Describe(s)))
    ns:Refresh()
end

function E:Unskip()
    local key = table.remove(ns.char.skipOrder)
    if not key then ns.Print("Nothing to undo.") return end
    ns.char.skipped[key] = nil
    local qid = tonumber(key:match(":accept:(%d+)$"))
    if qid then ns.char.skippedQuests[qid] = nil end
    ns.char.reached[key] = nil
    ns.Print("Restored a skipped step.")
    ns:Refresh()
end

function E:CountOutleveled()
    local n = 0
    for questID in pairs(self.questIds) do
        if self:Outleveled(questID) then n = n + 1 end
    end
    return n
end

-- Sync report: where you are on the route, and how your quest log compares to it.
function E:Report(brief)
    if not self:RouteOn() then
        ns.Print("The route is off: the arrow follows the quests you track yourself. Turn it back on in Options > Questing.")
        return
    end
    if #self.steps == 0 then
        local _, race = UnitRace("player")
        ns.Print("No route yet for %s (%s). Routes so far: Alliance 1-20 for Human, Dwarf, Gnome and Night Elf.",
            race or "?", UnitFactionGroup("player") or "?")
        return
    end
    local s = self:Current()
    if not s then
        ns.Print("Route complete - you've finished 1-20! More route sections are coming.")
        return
    end
    local label, text = self:Describe(s)
    ns.Print("Synced - level %d, step %d/%d: %s %s", ns:Level(), self.index, #self.steps, label, text)
    local outleveled = self:CountOutleveled()
    if outleveled > 0 then
        ns.Print("Skipped %d quest%s too low level for you to be worth it (/cql autoskip to turn off).",
            outleveled, outleveled == 1 and "" or "s")
    end
    if brief then return end

    local ready, offRoute = {}, {}
    for qid, q in pairs(ns.Quests.log) do
        if not self.questIds[qid] then
            offRoute[#offRoute + 1] = q.title
        elseif q.complete then
            ready[#ready + 1] = q.title
        end
    end
    local skipped = {}
    for qid in pairs(ns.char.skippedQuests) do
        if self.questIds[qid] then skipped[#skipped + 1] = tostring(qid) end
    end

    if #ready > 0 then ns.Print("Ready to turn in: |cff40ff40%s|r", table.concat(ready, ", ")) end
    if #offRoute > 0 then
        ns.Print("Not on the route (safe to abandon): |cffff8080%s|r", table.concat(offRoute, ", "))
    end
    if #skipped > 0 then ns.Print("Skipped quest IDs: %s (/cql reset to restore)", table.concat(skipped, ", ")) end
    if #ready == 0 and #offRoute == 0 and #skipped == 0 then ns.Print("Your quest log matches the route.") end
end
