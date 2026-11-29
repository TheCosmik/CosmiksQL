-- Focus quests: click a quest on the tracker (right side of the screen), highlight it, or track it
-- yourself in the quest log, and the arrow takes you to it, nearest
-- unfinished objective first, then its turn-in. When it's turned in, abandoned or untracked, or you
-- press Route, the arrow goes back to your route. Route progress is never touched.
--
-- Telling your tracks apart from automatic ones:
--   * The game's own "track every quest you accept" setting (autoQuestWatch, and autoQuestProgress
--     where it exists) is turned off while /cql autowatch is on, and put back when you turn it off.
--   * Backup: a quest that gets tracked within a few seconds of accepting it was tracked by the
--     game; it's untracked again (unless it's the route quest CosmiksQL wants on the tracker).
--   * Quests CosmiksQL tracks itself (the current route quest) are remembered and ignored.
-- Any other quest that appears on the tracker was tracked by you, and becomes a focus quest.
-- Locations: route steps for route quests, otherwise ns.QuestLocData (Routes/<Flavor>/QuestLocs.lua).
local _, ns = ...
local F = { known = nil, ours = {}, accepted = {}, steps = {} }
ns.Focus = F

local GRACE = 3 -- seconds after accepting (or CosmiksQL tracking) during which a new track isn't yours
local CVARS = { "autoQuestWatch", "autoQuestProgress" }

-- Quest tracker access. Modern client: by quest ID; Classic Era: by quest log index.
-- Returns nil when it can't tell (Classic Era: the quest is under a collapsed header).
function F.IsWatched(questID)
    if C_QuestLog and C_QuestLog.GetQuestWatchType then
        local ok, w = pcall(C_QuestLog.GetQuestWatchType, questID)
        return ok and w ~= nil
    end
    local index = GetQuestLogIndexByID and GetQuestLogIndexByID(questID)
    if not (index and index > 0 and IsQuestWatched) then return nil end
    return IsQuestWatched(index) and true or false
end

function F.Watch(questID)
    F.ours[questID] = GetTime()
    if C_QuestLog and C_QuestLog.AddQuestWatch then
        return pcall(C_QuestLog.AddQuestWatch, questID)
    end
    local index = GetQuestLogIndexByID and GetQuestLogIndexByID(questID)
    if index and index > 0 and AddQuestWatch then return pcall(AddQuestWatch, index) end
end

function F.Unwatch(questID)
    if C_QuestLog and C_QuestLog.RemoveQuestWatch then
        return pcall(C_QuestLog.RemoveQuestWatch, questID)
    end
    local index = GetQuestLogIndexByID and GetQuestLogIndexByID(questID)
    if index and index > 0 and RemoveQuestWatch then return pcall(RemoveQuestWatch, index) end
end

-- The game's auto-track settings: off while blocking, your old values back otherwise.
function F:ApplyAutoWatch()
    if not (GetCVar and SetCVar) then return end
    local db = ns.db
    db.autoWatchOrig = db.autoWatchOrig or {}
    for _, name in ipairs(CVARS) do
        local cur = GetCVar(name)
        if cur ~= nil then
            if db.blockAutoTrack then
                if db.autoWatchOrig[name] == nil then db.autoWatchOrig[name] = cur end
                if cur ~= "0" then pcall(SetCVar, name, "0") end
            elseif db.autoWatchOrig[name] ~= nil then
                pcall(SetCVar, name, db.autoWatchOrig[name])
                db.autoWatchOrig[name] = nil
            end
        end
    end
end

function F:ToggleAutoWatch()
    ns.db.blockAutoTrack = not ns.db.blockAutoTrack
    self:ApplyAutoWatch()
    ns.Print("Blocking the game's auto-tracking of new quests %s.", ns.db.blockAutoTrack and "|cff00ff00on|r" or "|cffff4040off|r")
end

function F:ToggleFocus()
    ns.db.focus = not ns.db.focus
    if not ns.db.focus then wipe(ns.char.focus) end
    ns.Print("Focus on quests you track yourself %s.", ns.db.focus and "|cff00ff00on|r" or "|cffff4040off|r")
    ns:Refresh()
end

function F:Active() return next(ns.char.focus) ~= nil end

-- Stop focusing (Route button, /cql route). The quests stay tracked; only new tracks focus again.
function F:Clear()
    if not self:Active() then return end
    wipe(ns.char.focus)
    self.target = nil
    ns.Print("Back to your route.")
    ns:Refresh()
end

local function RouteQuest()
    local s = ns.Engine:Current()
    return s and s.qid
end

-- Called twice a second: find quests that just appeared on (or left) the tracker.
-- Only a quest that was already in your log the tick before can be one you tracked by hand;
-- a quest that just showed up in the log was just accepted (or the log just loaded).
function F:Tick()
    -- Wait for the first full quest log read after login, so saved focus quests aren't dropped.
    if not ns.ready or GetTime() - (self.enabledAt or 0) < 4 then return end
    local now = GetTime()
    local watched, inLog = {}, {}
    for qid in pairs(ns.Quests.log) do
        inLog[qid] = true
        local w = F.IsWatched(qid)
        if w == nil then w = self.known and self.known[qid] end
        if w then watched[qid] = true end
    end
    local changed = false
    if self.known then
        for qid in pairs(watched) do
            if not self.known[qid] then
                if now - (self.ours[qid] or -99) < GRACE then
                    -- CosmiksQL tracked it (the route quest)
                elseif now - (self.accepted[qid] or -99) < GRACE then
                    -- the game auto-tracked a quest you just accepted
                    if ns.db.blockAutoTrack and qid ~= RouteQuest() then
                        F.Unwatch(qid)
                        watched[qid] = nil
                    end
                elseif not self.inLog[qid] then
                    -- new in the log (just loaded); not a track you made
                elseif ns.db.focus and ns.Engine:RouteOn() and not ns.char.focus[qid] then -- route off: every tracked quest counts already
                    ns.char.focus[qid] = true
                    changed = true
                    local q = ns.Quests.log[qid]
                    ns.Print("Focus: %s. The arrow goes back to your route when it's turned in, untracked, or you press Route.",
                        q and q.title or ("quest " .. qid))
                end
            end
        end
    end
    -- A focus ends when the quest leaves your log, or when you untrack it. A quest picked through
    -- the game's highlight may never have been tracked; it stays until it leaves the log.
    for qid in pairs(ns.char.focus) do
        if not inLog[qid] or (self.known and self.known[qid] and not watched[qid]) then
            ns.char.focus[qid] = nil; changed = true
        end
    end
    self.known, self.inLog = watched, inLog
    if changed then ns:Refresh() end
end

function F:OnAccepted(a, b)
    local qid = b or a -- Classic Era: (questLogIndex, questID); modern: (questID)
    if type(qid) == "number" then self.accepted[qid] = GetTime() end
end

-- Picking a quest on the tracker (right side of the screen) makes it the only focus quest.
function F:Pick(qid)
    if not (ns.db.focus and ns.Quests.log[qid]) then return end
    local only = ns.char.focus[qid] and next(ns.char.focus) == qid and next(ns.char.focus, qid) == nil
    if only and not ns.manual then return end
    wipe(ns.char.focus)
    ns.char.focus[qid] = true
    ns.manual = nil -- picking a quest replaces a /cql find target
    ns.Print("Focus: %s. The arrow goes back to your route when it's turned in, or press Route.", ns.Quests.log[qid].title)
    ns:Refresh()
    local q = ns.Quests.log[qid]
    local places = self:Places(qid, q)
    -- Remember quests our data doesn't cover (saved in CosmiksQLCharDB.missingLocs) so they can be added.
    if not self:Covered(qid, q) or #places == 0 then
        ns.char.missingLocs = ns.char.missingLocs or {}
        ns.char.missingLocs[qid] = (q.title or "?") .. (#places > 0 and " (game marker)" or " (nothing)")
    end
    if #places == 0 then
        ns.Print("No locations known for %s, so the arrow stays on your route. (Noted so it can be added.)", q.title)
    end
end

-- 1) Clicking a quest on the tracker. Works on any tracker layout: find the frame under the mouse,
--    check it's inside the tracker, then read the quest ID from it (or a parent), or match a quest
--    title in its text.
local TRACKERS = { "ObjectiveTrackerFrame", "QuestWatchFrame", "WatchFrame" }
local IsSecret = issecretvalue or function() return false end

local function MouseFrame()
    if GetMouseFoci then
        local ok, foci = pcall(GetMouseFoci)
        if ok and type(foci) == "table" then return foci[1] end
    end
    if GetMouseFocus then
        local ok, f = pcall(GetMouseFocus)
        if ok then return f end
    end
end

local function Parent(f)
    local ok, p = pcall(function() return f:GetParent() end)
    return ok and p or nil
end

local function InTracker(f)
    for _ = 1, 25 do
        if not f then return false end
        for _, name in ipairs(TRACKERS) do
            if _G[name] and f == _G[name] then return true end
        end
        f = Parent(f)
    end
    return false
end

local function Field(f, key)
    local ok, v = pcall(function() return f[key] end)
    if ok and type(v) == "number" and not IsSecret(v) then return v end
end

-- The longest quest title in your log that this frame's text contains ("Wolves" vs "Wolves at Bay").
local function TitleIn(f)
    local ok, regions = pcall(function() return { f:GetRegions() } end)
    if not ok then return nil end
    local best, bestLen
    for _, r in ipairs(regions) do
        local okType, kind = pcall(function() return r:GetObjectType() end)
        if okType and kind == "FontString" then
            local okText, text = pcall(r.GetText, r)
            if okText and type(text) == "string" and not IsSecret(text) then
                for qid, q in pairs(ns.Quests.log) do
                    if q.title and text:find(q.title, 1, true) and (not bestLen or #q.title > bestLen) then
                        best, bestLen = qid, #q.title
                    end
                end
            end
        end
    end
    return best
end

local function QuestAt(f)
    for _ = 1, 8 do
        if not f then return nil end
        for _, key in ipairs({ "questID", "id" }) do
            local v = Field(f, key)
            if v and ns.Quests.log[v] then return v end
        end
        local byTitle = TitleIn(f)
        if byTitle then return byTitle end
        f = Parent(f)
    end
end

function F:OnMouseUp(button)
    if button ~= "LeftButton" or not ns.db.focus then return end
    local f = MouseFrame()
    if not (f and InTracker(f)) then return end
    local qid = QuestAt(f)
    if qid then self:Pick(qid) end
end

-- 2) The game's own quest highlight (super tracking), where the client has it. The game also moves
--    the highlight by itself when a quest is accepted, turned in or abandoned; those changes are
--    ignored. Clearing the highlight ends the focus on that quest.
function F:OnQuestChanged() self.questChangedAt = GetTime() end

function F:OnSuperTrack()
    if not (C_SuperTrack and C_SuperTrack.GetSuperTrackedQuestID) or not ns.db.focus then return end
    local ok, qid = pcall(C_SuperTrack.GetSuperTrackedQuestID)
    if not ok or IsSecret(qid) then return end
    local prev = self.superQid
    self.superQid = qid
    if GetTime() - (self.enabledAt or 0) < 4 or GetTime() - (self.questChangedAt or -99) < GRACE then return end
    if type(qid) == "number" and qid > 0 then
        self:Pick(qid)
    elseif prev and ns.char.focus[prev] then
        ns.char.focus[prev] = nil
        ns:Refresh()
    end
end

-- One step-like table per place, reused so the travel planner's cache stays valid.
local function Step(key, t)
    local s = F.steps[key]
    if not s then s = t; s.key = key; s.focus = true; F.steps[key] = s end
    s.quest = t.quest
    return s
end

local function RouteStep(qid, kind)
    for _, s in ipairs(ns.Engine.steps) do
        if s.qid == qid and s.type == kind and s.x and s.map then return s end
    end
end

-- Where to go for one focus quest: its unfinished objectives, or its turn-in once it's complete.
function F:Covered(qid, q)
    return (ns.QuestLocData and ns.QuestLocData[qid]) ~= nil or RouteStep(qid, q.complete and "turnin" or "complete") ~= nil
end

function F:Places(qid, q)
    local out = {}
    local data = ns.QuestLocData and ns.QuestLocData[qid]
    if q.complete then
        local r = RouteStep(qid, "turnin")
        if r then
            out[1] = Step("focus:" .. qid .. ":turnin", { type = "turnin", qid = qid, quest = q.title, npc = r.npc, map = r.map, x = r.x, y = r.y })
        elseif data and data[2] ~= 0 then
            out[1] = Step("focus:" .. qid .. ":turnin", { type = "turnin", qid = qid, quest = q.title,
                npc = data[1] ~= "" and data[1] or nil, map = data[2], x = data[3], y = data[4] })
        end
        return out
    end
    if data then
        local named = {}
        for i = 5, #data, 4 do
            local name = data[i]
            if name ~= "" then named[#named + 1] = name:lower() end
        end
        for i = 5, #data, 4 do
            local name, lname = data[i], data[i]:lower()
            -- Find this objective's line in the quest log; an event objective ("") takes a line no
            -- other objective claims. Unmatched objectives count as not done.
            local done = false
            for _, o in ipairs(q.objectives or {}) do
                local text = o.text:lower()
                local mine
                if lname ~= "" then
                    mine = text:find(lname, 1, true) ~= nil
                else
                    mine = true
                    for _, other in ipairs(named) do
                        if text:find(other, 1, true) then mine = false; break end
                    end
                end
                if mine then done = o.done; break end
            end
            if not done then
                out[#out + 1] = Step("focus:" .. qid .. ":" .. i, { type = "complete", qid = qid, quest = q.title,
                    map = data[i + 1], x = data[i + 2], y = data[i + 3], note = name ~= "" and name or nil })
            end
        end
    end
    if #out == 0 then
        local r = RouteStep(qid, "complete")
        if r then out[1] = Step("focus:" .. qid .. ":route", { type = "complete", qid = qid, quest = q.title, map = r.map, x = r.x, y = r.y }) end
    end
    if #out == 0 then
        -- Not in our data: use the game's own marker for it (the spot shown on the world map).
        local map, x, y = self:GameMarker(qid)
        if map then
            out[1] = Step("focus:" .. qid .. ":game", { type = q.complete and "turnin" or "complete", qid = qid, quest = q.title,
                map = map, x = x, y = y, note = "from the game's map marker" })
        end
    end
    return out
end

-- The game's marker for a quest: its next waypoint, or its spot on the player's map, that map's
-- parent, or any zone on this continent. Returns uiMapID, x, y (0-100), or nil. Cached briefly.
local function Num(v) return type(v) == "number" and (issecretvalue == nil or not issecretvalue(v)) end
local function OnMap(qid, map)
    if not (C_QuestLog and C_QuestLog.GetQuestsOnMap) then return nil end
    local ok, list = pcall(C_QuestLog.GetQuestsOnMap, map)
    if not ok or type(list) ~= "table" then return nil end
    for _, p in ipairs(list) do
        if type(p) == "table" and p.questID == qid and Num(p.x) and Num(p.y) then return map, p.x * 100, p.y * 100 end
    end
end

function F:GameMarker(qid)
    self.markers = self.markers or {}
    local c = self.markers[qid]
    if c and GetTime() - c.t < 10 then return c.map, c.x, c.y end
    local map, x, y
    if C_QuestLog and C_QuestLog.GetNextWaypoint then
        local ok, m, wx, wy = pcall(C_QuestLog.GetNextWaypoint, qid)
        if ok and Num(m) and Num(wx) and Num(wy) and (wx > 0 or wy > 0) then map, x, y = m, wx * 100, wy * 100 end
    end
    if not map and C_Map and C_Map.GetBestMapForUnit then
        local here = C_Map.GetBestMapForUnit("player")
        local seen, maps = {}, {}
        local function Add(m) if m and not seen[m] then seen[m] = true; maps[#maps + 1] = m end end
        Add(here)
        local info = here and C_Map.GetMapInfo and C_Map.GetMapInfo(here)
        local parent = info and info.parentMapID
        Add(parent)
        local root = parent
        local pinfo = parent and C_Map.GetMapInfo(parent)
        if pinfo and pinfo.parentMapID and pinfo.mapType and Enum and Enum.UIMapType and pinfo.mapType ~= Enum.UIMapType.Continent then
            root = pinfo.parentMapID
        end
        if root and C_Map.GetMapChildrenInfo then
            local ok, kids = pcall(C_Map.GetMapChildrenInfo, root)
            if ok and type(kids) == "table" then for _, k in ipairs(kids) do Add(k.mapID) end end
        end
        for _, m in ipairs(maps) do
            map, x, y = OnMap(qid, m)
            if map then break end
        end
    end
    self.markers[qid] = { t = GetTime(), map = map, x = x, y = y }
    return map, x, y
end

-- Picks the nearest place over all focus quests (the current pick gets a 25% bonus so the arrow
-- doesn't flip between two similar distances). Places on another continent come last.
-- Returns true when the pick changed.
-- Quests the arrow can head for: the ones you focused, or, with the route off and nothing
-- focused, every quest you track.
function F:Candidates()
    if next(ns.char.focus) ~= nil or ns.Engine:RouteOn() then return ns.char.focus end
    local list = {}
    for qid in pairs(ns.Quests.log) do
        if F.IsWatched(qid) then list[qid] = true end
    end
    return list
end

function F:Update()
    local prev = self.target
    local best, bestD
    if ns.db.focus or not ns.Engine:RouteOn() then
        for qid in pairs(self:Candidates()) do
            local q = ns.Quests.log[qid]
            if q then
                for _, s in ipairs(self:Places(qid, q)) do
                    local d = ns.Arrow:Distance(s) or 1e9
                    if s == prev then d = d * 0.75 end
                    if not bestD or d < bestD then best, bestD = s, d end
                end
            end
        end
    end
    self.target = best
    return best ~= prev
end

function F:Target() return self.target end

function F:Enable()
    self:ApplyAutoWatch()
    self.enabledAt = GetTime()
    local f = CreateFrame("Frame")
    for _, e in ipairs({ "QUEST_ACCEPTED", "QUEST_REMOVED", "QUEST_TURNED_IN", "GLOBAL_MOUSE_UP", "SUPER_TRACKING_CHANGED" }) do
        pcall(f.RegisterEvent, f, e) -- tolerate events a client build doesn't have
    end
    f:SetScript("OnEvent", function(_, event, ...)
        if event == "QUEST_ACCEPTED" then F:OnAccepted(...); F:OnQuestChanged()
        elseif event == "GLOBAL_MOUSE_UP" then F:OnMouseUp(...)
        elseif event == "SUPER_TRACKING_CHANGED" then F:OnSuperTrack()
        else F:OnQuestChanged() end
    end)
    local elapsed = 0
    f:SetScript("OnUpdate", function(_, dt)
        elapsed = elapsed + dt
        if elapsed < 0.5 then return end
        elapsed = 0
        F:Tick()
    end)
end
