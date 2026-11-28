-- Colors the current route quest's title green in the game's quest tracker (right side of the
-- screen), so you can see which tracked quest CosmiksQL wants you to work on.
--
-- It only changes text color: it finds the title by text inside the tracker frames, never moves
-- or rebuilds the tracker. The tracker recolors itself on every redraw, so this re-applies
-- the green twice a second and puts the original color back when the step moves on.
-- /cql highlight turns it off.
local _, ns = ...
local H = { fs = nil, orig = nil, title = nil }
ns.Highlight = H

local GREEN = { 0.25, 1, 0.25 }
local TRACKERS = { "ObjectiveTrackerFrame", "QuestWatchFrame", "WatchFrame" } -- Forever, Classic Era, older
local MAX_DEPTH = 12
local IsSecret = issecretvalue or function() return false end
local unpack = unpack or table.unpack -- the game's Lua 5.1 has a global unpack; the tests' 5.3 doesn't

local function TextOf(fs)
    local ok, t = pcall(fs.GetText, fs)
    if ok and type(t) == "string" and not IsSecret(t) then return t end
end

local function Shows(fs, title)
    local t = TextOf(fs)
    return t ~= nil and t:find(title, 1, true) ~= nil
end

local function Find(frame, title, depth)
    if depth > MAX_DEPTH or not frame then return nil end
    for _, r in ipairs({ frame:GetRegions() }) do
        if r.GetObjectType and r:GetObjectType() == "FontString" and r:IsVisible() and Shows(r, title) then return r end
    end
    for _, c in ipairs({ frame:GetChildren() }) do
        local hit = Find(c, title, depth + 1)
        if hit then return hit end
    end
end

-- Title of the quest the arrow is on (a focus quest, else the route's), when it's in your log.
local function CurrentTitle()
    local s = ns:ArrowTarget()
    if not (s and s.qid) then s = ns.Engine:Current() end
    if not (s and s.qid) then return nil end
    local q = ns.Quests.log[s.qid]
    return q and (q.title or s.quest) or nil
end

function H:Clear()
    if self.fs and self.orig then pcall(self.fs.SetTextColor, self.fs, unpack(self.orig)) end
    self.fs, self.orig, self.title = nil, nil, nil
end

-- Make sure the route quest is in the tracker. Done once per step, so a quest you untrack yourself
-- stays untracked. Tracking goes through Focus.lua so it knows CosmiksQL did it, not you.

function H:TrackCurrent()
    if not ns.db.autoTrack then return end
    local s = ns.Engine:Current()
    if not (s and s.qid and ns.Quests.log[s.qid]) or self.trackedKey == s.key then return end
    self.trackedKey = s.key
    if ns.Focus.IsWatched(s.qid) == false then ns.Focus.Watch(s.qid) end
end

function H:Tick()
    self:TrackCurrent()
    if not ns.db.highlight then self:Clear() return end
    local title = CurrentTitle()
    -- The step changed, or the tracker reused this line for another quest.
    if self.fs and (title ~= self.title or not Shows(self.fs, title)) then self:Clear() end
    if not title then return end
    if not self.fs then
        for _, name in ipairs(TRACKERS) do
            local root = _G[name]
            local fs = root and root.IsVisible and root:IsVisible() and Find(root, title, 0)
            if fs then
                self.fs, self.title = fs, title
                self.orig = { fs:GetTextColor() }
                break
            end
        end
    end
    if self.fs then pcall(self.fs.SetTextColor, self.fs, GREEN[1], GREEN[2], GREEN[3]) end
end

function H:Enable()
    local f = CreateFrame("Frame")
    local elapsed = 0
    f:SetScript("OnUpdate", function(_, dt)
        elapsed = elapsed + dt
        if elapsed < 0.5 then return end
        elapsed = 0
        H:Tick()
    end)
end
