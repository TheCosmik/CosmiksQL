-- Reads the player's quest log and completion history.
-- Two readers: the modern C_QuestLog API (WoW Forever and newer clients) and the
-- legacy GetQuestLogTitle API (Classic Era). The modern one is used whenever it exists.
local _, ns = ...
local Q = { log = {}, suppressUntil = 0 }
ns.Quests = Q

local MODERN = C_QuestLog and C_QuestLog.GetInfo and C_QuestLog.GetNumQuestLogEntries and true or false
local IsFlaggedCompleted = (C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted) or IsQuestFlaggedCompleted

-- Every entry: Q.log[questID] = { title, level, complete, failed, objectives = { {text, done} } }
local function Record(questID, title, level, objectives, complete, failed)
    Q.log[questID] = {
        title = title or ("Quest " .. questID),
        level = level,
        failed = failed and true or false,
        -- Delivery quests ("go talk to X") have no objectives and are complete on pickup.
        complete = (complete or #objectives == 0) and true or false,
        objectives = objectives,
    }
end

local function AddModern(questID, title, level)
    local objectives = {}
    local list = C_QuestLog.GetQuestObjectives and C_QuestLog.GetQuestObjectives(questID)
    for _, o in ipairs(list or {}) do
        if o.text and o.text ~= "" then objectives[#objectives + 1] = { text = o.text, done = o.finished and true or false } end
    end
    local failed = C_QuestLog.IsFailed and C_QuestLog.IsFailed(questID)
    local complete = C_QuestLog.IsComplete and C_QuestLog.IsComplete(questID)
    Record(questID, title, level, objectives, complete, failed)
end

local function ScanModern()
    for i = 1, C_QuestLog.GetNumQuestLogEntries() do
        local info = C_QuestLog.GetInfo(i)
        if info and not info.isHeader and not info.isHidden and info.questID and info.questID > 0 then
            AddModern(info.questID, info.title, info.level)
        end
    end
    -- Route quests under a collapsed header may not be listed; ask for them by ID.
    if C_QuestLog.IsOnQuest then
        for questID in pairs(ns.Engine.questIds) do
            if not Q.log[questID] and C_QuestLog.IsOnQuest(questID) then
                local title = C_QuestLog.GetTitleForQuestID and C_QuestLog.GetTitleForQuestID(questID)
                AddModern(questID, title)
            end
        end
    end
end

-- Legacy API: quests under collapsed headers are invisible, so expand every header for the
-- scan and collapse the same ones again afterwards.
local function ScanLegacy()
    local collapsed, anyCollapsed = {}, false
    for i = 1, GetNumQuestLogEntries() do
        local title, _, _, isHeader, isCollapsed = GetQuestLogTitle(i)
        if isHeader and isCollapsed and title then
            collapsed[title] = true
            anyCollapsed = true
        end
    end
    if anyCollapsed then
        Q.suppressUntil = GetTime() + 0.5
        ExpandQuestHeader(0)
    end

    local n = GetNumQuestLogEntries()
    for i = 1, n do
        local title, level, _, isHeader, _, isComplete, _, questID = GetQuestLogTitle(i)
        if not isHeader and questID and questID > 0 then
            local objectives = {}
            for j = 1, (GetNumQuestLeaderBoards(i) or 0) do
                local text, _, done = GetQuestLogLeaderBoard(j, i)
                if text then objectives[#objectives + 1] = { text = text, done = done and true or false } end
            end
            Record(questID, title, level, objectives, isComplete == 1 or isComplete == true, isComplete == -1)
        end
    end

    if anyCollapsed then
        for i = n, 1, -1 do -- back to front so earlier indexes stay valid
            local title, _, _, isHeader = GetQuestLogTitle(i)
            if isHeader and title and collapsed[title] then CollapseQuestHeader(i) end
        end
    end
end

function Q:Scan()
    wipe(self.log)
    if MODERN then ScanModern() else ScanLegacy() end
end

function Q:InLog(questID) return self.log[questID] ~= nil end

function Q:IsComplete(questID)
    local q = self.log[questID]
    return q ~= nil and q.complete and not q.failed
end

function Q:IsTurnedIn(questID)
    if ns.char.turnedIn[questID] then return true end
    return IsFlaggedCompleted and IsFlaggedCompleted(questID) and true or false
end
