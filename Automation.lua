-- Auto accept / turn-in for quests that are on the route. Hold Shift to bypass.
-- Quests that aren't on the route, or that you skipped, are never touched.
local _, ns = ...
local Auto = {}
ns.Auto = Auto

local function Allowed(kind)
    return ns.db.auto[kind] and not IsShiftKeyDown()
end

local function OnRoute(questID)
    return questID and ns.Engine:RouteOn() and ns.Engine.questIds[questID] and not ns.char.skippedQuests[questID]
        and not ns.Engine:Outleveled(questID)
end

local function TitleOnRoute(title)
    return OnRoute(title and ns.Engine.questTitles[title:lower()])
end

-- The step for this quest of the given type, so turn-ins can use a route-chosen reward.
local function StepFor(questID, stepType)
    for _, s in ipairs(ns.Engine.steps) do
        if s.qid == questID and s.type == stepType then return s end
    end
end

local handlers = {}

-- NPCs with a gossip menu.
function handlers.GOSSIP_SHOW()
    if not C_GossipInfo then return end
    if Allowed("turnin") then
        for _, q in ipairs(C_GossipInfo.GetActiveQuests() or {}) do
            if q.isComplete and OnRoute(q.questID) then
                C_GossipInfo.SelectActiveQuest(q.questID)
                return
            end
        end
    end
    if Allowed("accept") then
        for _, q in ipairs(C_GossipInfo.GetAvailableQuests() or {}) do
            if OnRoute(q.questID) then
                C_GossipInfo.SelectAvailableQuest(q.questID)
                return
            end
        end
    end
end

-- NPCs that list quests without a gossip menu (these only expose titles).
function handlers.QUEST_GREETING()
    if Allowed("turnin") then
        for i = 1, GetNumActiveQuests() do
            local title, isComplete = GetActiveTitle(i)
            if isComplete and TitleOnRoute(title) then
                SelectActiveQuest(i)
                return
            end
        end
    end
    if Allowed("accept") then
        for i = 1, GetNumAvailableQuests() do
            if TitleOnRoute(GetAvailableTitle(i)) then
                SelectAvailableQuest(i)
                return
            end
        end
    end
end

function handlers.QUEST_DETAIL()
    if Allowed("accept") and OnRoute(GetQuestID()) then AcceptQuest() end
end

function handlers.QUEST_PROGRESS()
    if Allowed("turnin") and OnRoute(GetQuestID()) and IsQuestCompletable() then CompleteQuest() end
end

function handlers.QUEST_COMPLETE()
    local questID = GetQuestID()
    if not (Allowed("reward") and OnRoute(questID)) then return end
    local choices = GetNumQuestChoices() or 0
    if choices <= 1 then
        GetQuestReward(choices == 1 and 1 or nil)
        return
    end
    local step = StepFor(questID, "turnin")
    if step and step.reward and step.reward <= choices then
        GetQuestReward(step.reward)
    else
        ns.Print("Pick your reward - the route doesn't choose one for this quest.")
    end
end

function Auto:Enable()
    local f = CreateFrame("Frame")
    for event in pairs(handlers) do f:RegisterEvent(event) end
    f:SetScript("OnEvent", function(_, event) handlers[event]() end)
end
