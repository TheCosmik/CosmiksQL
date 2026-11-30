-- Quest log cleanup (/cql cleanup, or Options > Leveling > Clean up quest log): a review window
-- listing the quests in your log that aren't on the CosmiksQL route (ticked), and route quests
-- you've outleveled (unticked), each with its level and why it's listed. Finished quests (free
-- XP) and quests you track or focused stay unticked. "Abandon N quests" asks once more, then
-- abandons the ticked ones, one at a time. Abandoning can't be undone.
local _, ns = ...
local CL = { picked = {} }
ns.Cleanup = CL

local ROWS, ROW_H = 12, 22

local function Tracked(qid)
    if ns.char.focus and ns.char.focus[qid] then return true end
    return ns.Focus and ns.Focus.IsWatched and ns.Focus.IsWatched(qid) == true
end

-- The quests to list: { qid, title, level, reason, tick, note }.
function CL:Candidates()
    local E, out = ns.Engine, {}
    for qid, q in pairs(ns.Quests.log or {}) do
        local onRoute = E.questIds and E.questIds[qid]
        local entry
        if not onRoute then
            entry = { qid = qid, title = q.title, level = q.level, reason = "not on the route", tick = true }
        elseif E.Outleveled and E:Outleveled(qid) then
            entry = { qid = qid, title = q.title, level = q.level, reason = "outleveled (the route skips it)", tick = false }
        end
        if entry then
            if q.complete and not q.failed then entry.tick, entry.note = false, "ready to turn in" end
            if Tracked(qid) then entry.tick, entry.note = false, entry.note or "you track it" end
            out[#out + 1] = entry
        end
    end
    table.sort(out, function(a, b)
        if a.tick ~= b.tick then return a.tick end
        if (a.level or 0) ~= (b.level or 0) then return (a.level or 0) < (b.level or 0) end
        return (a.title or "") < (b.title or "")
    end)
    return out
end

local function MaxQuests()
    if C_QuestLog and C_QuestLog.GetMaxNumQuestsCanAccept then
        local ok, n = pcall(C_QuestLog.GetMaxNumQuestsCanAccept)
        if ok and type(n) == "number" and n > 0 then return n end
    end
    return MAX_QUESTLOG_QUESTS or 20
end

local function InLogCount()
    local n = 0
    for _ in pairs(ns.Quests.log or {}) do n = n + 1 end
    return n
end

------------------------------------------------------------------ abandoning
function CL:Abandon(qid)
    if C_QuestLog and C_QuestLog.SetSelectedQuest and C_QuestLog.AbandonQuest then
        pcall(C_QuestLog.SetSelectedQuest, qid)
        if C_QuestLog.SetAbandonQuest then pcall(C_QuestLog.SetAbandonQuest) end
        return pcall(C_QuestLog.AbandonQuest)
    end
    local index = GetQuestLogIndexByID and GetQuestLogIndexByID(qid)
    if not index or index == 0 or not (SelectQuestLogEntry and SetAbandonQuest and AbandonQuest) then return false end
    pcall(SelectQuestLogEntry, index)
    pcall(SetAbandonQuest)
    return pcall(AbandonQuest)
end

-- Abandon the ticked quests one by one (the quest log needs a moment between them).
function CL:AbandonPicked()
    local list = {}
    for _, e in ipairs(self.list or {}) do if self.picked[e.qid] then list[#list + 1] = e end end
    if #list == 0 then return end
    self.busy = true
    local done = 0
    local function Next(i)
        local e = list[i]
        if not e then
            self.busy = false
            ns.Print("Abandoned %d quest%s. Your quest log has %d free slot%s now.", done, done == 1 and "" or "s",
                math.max(0, MaxQuests() - (InLogCount() - done)), (MaxQuests() - (InLogCount() - done)) == 1 and "" or "s")
            wipe(self.picked)
            C_Timer.After(0.5, function() ns:Refresh(); CL.list = CL:Candidates(); CL:Refresh() end)
            return
        end
        if self:Abandon(e.qid) then
            done = done + 1
            ns.Print("Abandoned: %s", e.title or ("quest " .. e.qid))
        end
        C_Timer.After(0.3, function() Next(i + 1) end)
    end
    Next(1)
end

------------------------------------------------------------------ the window
function CL:Window()
    if self.win then return self.win end
    local f = ns.UI.Panel("CosmiksQLCleanup")
    f:SetSize(420, 118 + ROWS * ROW_H)
    f:SetPoint("CENTER", 0, 40)
    f:SetFrameStrata("DIALOG")
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    f.title:SetPoint("TOPLEFT", 12, -8)
    f.title:SetText(ns.UI.TITLE .. "  |cffaaaaaaClean up quest log|r")
    ns.UI.Close(f, function() f:Hide() end)
    ns.UI.Divider(f, -26)
    f.intro = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.intro:SetPoint("TOPLEFT", 12, -32)
    f.intro:SetWidth(396)
    f.intro:SetJustifyH("LEFT")
    f.rows = {}
    for i = 1, ROWS do
        local r = ns.UI.Check(f, "", nil, function() return false end, function() end)
        r:SetPoint("TOPLEFT", 12, -62 - (i - 1) * ROW_H)
        r:SetWidth(396)
        -- Each row reads and flips its own quest's tick.
        function r:Update()
            self.on = self.qid and CL.picked[self.qid] and true or false
            if self.on then self.fill:Show() else self.fill:Hide() end
            self.label:SetTextColor(self.on and 1 or ns.UI.DIM[1], self.on and 1 or ns.UI.DIM[2], self.on and 1 or ns.UI.DIM[3])
        end
        r:SetScript("OnClick", function(self)
            if not self.qid then return end
            CL.picked[self.qid] = not CL.picked[self.qid] or nil
            CL.confirming = false
            CL:Refresh()
        end)
        r:Hide()
        f.rows[i] = r
    end
    f.go = ns.UI.Button(f, "Abandon", 200, 24, function() CL:OnGo() end)
    f.go:SetPoint("BOTTOMLEFT", 12, 12)
    f.cancel = ns.UI.Button(f, "Cancel", 120, 24, function() CL.confirming = false; CL:Refresh() end)
    f.cancel:SetPoint("LEFT", f.go, "RIGHT", 8, 0)
    f.foot = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    f.foot:SetPoint("BOTTOMLEFT", 12, 42)
    f.foot:SetWidth(396)
    f.foot:SetJustifyH("LEFT")
    if UISpecialFrames then table.insert(UISpecialFrames, "CosmiksQLCleanup") end
    f:Hide()
    self.win = f
    return f
end

function CL:OnGo()
    local n = 0
    for _ in pairs(self.picked) do n = n + 1 end
    if n == 0 or self.busy then return end
    if not self.confirming then
        self.confirming = true -- one more click to be sure
        self:Refresh()
        return
    end
    self.confirming = false
    self:AbandonPicked()
    self:Refresh()
end

function CL:Refresh()
    local f = self.win
    if not (f and f:IsShown()) then return end
    local list = self.list or {}
    local n = 0
    for i, r in ipairs(f.rows) do
        local e = list[i]
        r.qid = e and e.qid
        if e then
            r.label:SetText(string.format("|cffffffff[%s] %s|r  |cff888888%s%s|r", tostring(e.level or "?"), e.title or "?",
                e.reason, e.note and (", " .. e.note) or ""))
            r:Update()
            r:Show()
        else
            r:Hide()
        end
    end
    for _ in pairs(self.picked) do n = n + 1 end
    local inLog, max = InLogCount(), MaxQuests()
    if #list == 0 then
        f.intro:SetText("|cff3fe066Nothing to clean up:|r every quest in your log is on your route.")
    else
        f.intro:SetText(string.format("%d of your %d quests aren't worth keeping for the route. Ticked ones get abandoned; untick any you want to keep.",
            #list, inLog))
    end
    if #list > ROWS then f.foot:SetText(string.format("(%d more not shown)", #list - ROWS)) else f.foot:SetText("") end
    if not ns.Engine:RouteOn() then
        f.foot:SetText("The route is off, so \"not on the route\" just means CosmiksQL wouldn't pick these.")
    end
    if self.busy then
        f.go:SetText("Abandoning...")
    elseif self.confirming then
        f.go:SetText(string.format("|cffff6060Yes, abandon %d (no undo)|r", n))
        f.foot:SetText(string.format("You'll lose these quests' progress and their quest items. That frees %d of your %d quest slots.", n, max))
        f.cancel:Show()
    else
        f.go:SetText(n > 0 and string.format("Abandon %d quest%s", n, n == 1 and "" or "s") or "Nothing ticked")
        f.cancel:Hide()
    end
end

function CL:Toggle()
    local f = self:Window()
    if f:IsShown() then f:Hide(); return end
    ns.Quests:Scan()
    self.list = self:Candidates()
    wipe(self.picked)
    for _, e in ipairs(self.list) do if e.tick then self.picked[e.qid] = true end end
    self.confirming = false
    f:Show()
    self:Refresh()
end

function CL:Enable() end
