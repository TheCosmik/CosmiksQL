-- The guide window: current step, live objectives, and the next few steps.
local _, ns = ...
local G = {}
ns.Guide = G

local WIDTH, PAD = 320, 10
local UPCOMING = 3

local BTN_H = 20

function G:Create()
    local db = ns.db.guide
    local f = ns.UI.Panel("CosmiksQLGuide")
    f:SetWidth(WIDTH)
    f:SetPoint(db.point, UIParent, db.point, db.x, db.y)
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetFrameStrata("MEDIUM")

    f:SetScript("OnDragStart", function(self) if not ns.db.guide.locked then self:StartMoving() end end)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, _, x, y = self:GetPoint()
        db.point, db.x, db.y = point, x, y
    end)

    f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    f.title:SetPoint("TOPLEFT", PAD, -8)
    f.title:SetJustifyH("LEFT")
    ns.UI.Close(f, function() G:Toggle() end)
    f.friends = ns.UI.Button(f, "Friends", 52, 18, function() ns.Friends:Toggle() end, "Your CosmiksQL friends: where they are, and the arrow to them.")
    f.friends:SetPoint("TOPRIGHT", -26, -4)
    ns.UI.Divider(f, -26)

    local function Text(template)
        local fs = f:CreateFontString(nil, "OVERLAY", template)
        fs:SetWidth(WIDTH - PAD * 2)
        fs:SetJustifyH("LEFT")
        fs:SetWordWrap(true)
        return fs
    end
    -- XP tracker line (XP.lua), just under the title bar.
    f.xp = Text("GameFontHighlightSmall")
    f.xp:SetPoint("TOPLEFT", PAD, -32)
    f.current = Text("GameFontHighlight")
    f.detail = Text("GameFontHighlightSmall")
    f.detail:SetPoint("TOPLEFT", f.current, "BOTTOMLEFT", 0, -4)
    f.next = Text("GameFontDisableSmall")
    f.next:SetPoint("TOPLEFT", f.detail, "BOTTOMLEFT", 0, -8)

    -- Trainer reminder (Trainer.lua) with a button that points the arrow at the trainer.
    f.train = Text("GameFontHighlightSmall")
    f.train:SetWidth(WIDTH - PAD * 2 - 60)
    f.trainBtn = ns.UI.Button(f, "Train", 54, 18, function() ns.Trainer:GoTo() end,
        "Point the arrow at your nearest class trainer.")
    f.trainBtn:SetPoint("BOTTOMRIGHT", -PAD, PAD + BTN_H + 6)
    f.train:SetPoint("LEFT", f, "BOTTOMLEFT", PAD, PAD + BTN_H + 6 + 9) -- level with the Train button

    -- One row of actions. Every on/off setting lives in the Options window.
    local n, gap = 5, 4
    local w = math.floor((WIDTH - PAD * 2 - gap * (n - 1)) / n)
    local function Button(text, onClick, tip) return ns.UI.Button(f, text, w, BTN_H, onClick, tip) end
    f.skip = Button("Skip", function() ns.Engine:Skip() end, "Skip this step (skipping a pickup drops that quest).")
    f.skip:SetPoint("BOTTOMLEFT", PAD, PAD)
    f.back = Button("Back", function() ns.Engine:Unskip() end, "Undo the last skip.")
    f.back:SetPoint("LEFT", f.skip, "RIGHT", gap, 0)
    -- Find an NPC; while heading to one (or a focus quest), the same button takes you back to the route.
    f.find = Button("Find", function()
        if ns.manual then ns:ClearGoTo()
        elseif ns.Focus:Active() then ns.Focus:Clear()
        else ns.Search:Open() end
    end, "Find an NPC by name or service and point the arrow at it.")
    f.find:SetPoint("LEFT", f.back, "RIGHT", gap, 0)
    f.sync = Button("Sync", function() ns:Refresh(); ns.Engine:Report(false) end,
        "Re-read your level and quest log and print a sync report.")
    f.sync:SetPoint("LEFT", f.find, "RIGHT", gap, 0)
    f.options = Button("Options", function() ns.Options:Toggle() end, "Every on/off setting, in one window.")
    f.options:SetPoint("LEFT", f.sync, "RIGHT", gap, 0)

    self.frame = f
    if not db.shown then f:Hide() end
end

-- Settings changed from chat: keep the options window in step.
function G:UpdateToggles()
    if ns.Options and ns.Options.rows then ns.Options:Update() end
end

function G:Toggle()
    local db = ns.db.guide
    db.shown = not self.frame:IsShown()
    if db.shown then
        self.frame:Show(); self:Update()
    else
        self.frame:Hide()
        ns.Print("Guide window hidden - type /cql or right-click the arrow to bring it back.")
    end
end

local function StepLine(s)
    local label, text = ns.Engine:Describe(s)
    return label .. " " .. text
end

function G:Update()
    local f, E = self.frame, ns.Engine
    if not f then return end
    local total = #E.steps
    local routeOn = E:RouteOn()
    if routeOn then
        f.title:SetFormattedText("%s  |cffaaaaaaLv %d  -  Step %d/%d|r", ns.UI.TITLE, ns:Level(), math.min(E.index, total), total)
    else
        f.title:SetFormattedText("%s  |cffaaaaaaLv %d  -  Route off|r", ns.UI.TITLE, ns:Level())
    end

    local xp = ns.XP:Line()
    f.xp:SetText(xp or "")
    f.current:ClearAllPoints()
    if xp then
        f.xp:Show()
        f.current:SetPoint("TOPLEFT", f.xp, "BOTTOMLEFT", 0, -6)
    else
        f.xp:Hide()
        f.current:SetPoint("TOPLEFT", PAD, -33)
    end

    local s = E:Current()
    local corpse = ns.Corpse:Target()
    local focus = not ns.manual and ns.Focus:Target()
    f.find:SetText((ns.manual or ns.Focus:Active()) and "Route" or "Find")
    if corpse then
        f.current:SetText("|cffb0b0ffGhost|r Run back to your corpse")
        f.detail:SetText(string.format("|cff888888%s %.1f, %.1f|r\n|cffd0c0ffThe arrow goes back to your route when you're alive.|r",
            E:ZoneName(corpse), corpse.x, corpse.y))
        f.next:SetText(s and ("Route: " .. StepLine(s)) or "")
    elseif ns.manual then
        local m = ns.manual
        f.current:SetText("|cff4fc3ffGoing to|r |cffffffff" .. m.npc .. "|r" .. (m.title ~= "" and (" <" .. m.title .. ">") or ""))
        local lines = {}
        local _, trip = ns.Travel:Hop(m)
        for i, leg in ipairs(trip or {}) do
            lines[#lines + 1] = "|cff4fc3ff" .. (i == 1 and "Travel: " or "  then: ") .. leg.text .. "|r"
        end
        lines[#lines + 1] = string.format("|cff888888%s %.1f, %.1f|r", E:ZoneName(m), m.x, m.y)
        lines[#lines + 1] = "|cffd0c0ffYour route picks up again when you arrive, or press Route.|r"
        f.detail:SetText(table.concat(lines, "\n"))
        f.next:SetText(s and ("Route: " .. StepLine(s)) or "")
    elseif focus then
        local label, text = E:Describe(focus)
        local tracked = not routeOn and not ns.Focus:Active()
        f.current:SetText((tracked and "|cff3fe066Tracked|r " or "|cff4fc3ffFocus|r ") .. label .. " " .. text)
        local lines = {}
        local _, trip = ns.Travel:Hop(focus)
        for i, leg in ipairs(trip or {}) do
            lines[#lines + 1] = "|cff4fc3ff" .. (i == 1 and "Travel: " or "  then: ") .. leg.text .. "|r"
        end
        for _, o in ipairs(E:Objectives(focus) or {}) do
            lines[#lines + 1] = (o.done and "|cff40ff40" or "|cffffffff") .. "- " .. o.text .. "|r"
        end
        if focus.note then lines[#lines + 1] = "|cffd0c0ffNearest: " .. focus.note .. "|r" end
        lines[#lines + 1] = string.format("|cff888888%s %.1f, %.1f|r", E:ZoneName(focus), focus.x, focus.y)
        if tracked then
            lines[#lines + 1] = "|cffd0c0ffFollowing the quests you track, nearest first. Track or untrack quests to change where it goes.|r"
        else
            lines[#lines + 1] = "|cffd0c0ffYour route picks up again when this quest is turned in or untracked, or press Route.|r"
        end
        f.detail:SetText(table.concat(lines, "\n"))
        if tracked then
            local others = {}
            for qid in pairs(ns.Focus:Candidates()) do
                local q = ns.Quests.log[qid]
                if q and qid ~= focus.qid and #others < 3 then
                    others[#others + 1] = "Also tracked: " .. q.title .. (q.complete and " |cff40ff40(ready)|r" or "")
                end
            end
            f.next:SetText(table.concat(others, "\n"))
        else
            f.next:SetText(s and ("Route: " .. StepLine(s)) or "")
        end
    elseif not routeOn then
        f.current:SetText("|cff3fe066Route off|r - following the quests you track")
        f.detail:SetText("|cffd0c0ffTrack a quest (in your quest log, or click it in the tracker) and the arrow takes you to it: nearest objective first, then the turn-in. Turn the route back on in Options > Questing.|r")
        f.next:SetText("")
    elseif total == 0 then
        f.current:SetText("No route for this character yet.")
        f.detail:SetText("Routes so far: Alliance 1-60 for Human, Dwarf, Gnome and Night Elf.")
        f.next:SetText("")
    elseif not s then
        f.current:SetText("|cff40ff40Route complete!|r")
        f.detail:SetText("More route sections are on the way.")
        f.next:SetText("")
    else
        local label, text, warn = E:Describe(s)
        f.current:SetText(label .. " " .. text)

        local lines = {}
        local _, trip = ns.Travel:Hop(s)
        for i, leg in ipairs(trip or {}) do
            lines[#lines + 1] = "|cff4fc3ff" .. (i == 1 and "Travel: " or "  then: ") .. leg.text .. "|r"
        end
        if warn then lines[#lines + 1] = "|cffff6060" .. warn .. "|r" end
        local objectives = s.type ~= "accept" and E:Objectives(s)
        if objectives then
            for _, o in ipairs(objectives) do
                lines[#lines + 1] = (o.done and "|cff40ff40" or "|cffffffff") .. "- " .. o.text .. "|r"
            end
        end
        if s.note then lines[#lines + 1] = "|cffd0c0ff" .. s.note .. "|r" end
        if s.x then lines[#lines + 1] = string.format("|cff888888%s %.1f, %.1f|r", E:ZoneName(s), s.x, s.y) end
        f.detail:SetText(table.concat(lines, "\n"))

        local up = {}
        for _, n in ipairs(E:Upcoming(UPCOMING)) do up[#up + 1] = "Then: " .. StepLine(n) end
        f.next:SetText(table.concat(up, "\n"))
    end

    local train = ns.Trainer:Line()
    if train then
        f.train:SetText(train); f.train:Show(); f.trainBtn:Show()
    else
        f.train:SetText(""); f.train:Hide(); f.trainBtn:Hide()
    end

    local h = 33 + (xp and (f.xp:GetStringHeight() + 6) or 0) + f.current:GetStringHeight() + 4
        + f.detail:GetStringHeight() + 8 + f.next:GetStringHeight() + 10
        + (train and (math.max(18, f.train:GetStringHeight()) + 6) or 0) + BTN_H + PAD
    f:SetHeight(h)
end
