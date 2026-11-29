-- The options window: every on/off setting in one place, grouped, with a tooltip on each.
-- Opened with the guide's Options button or /cql options. Esc closes it.
local _, ns = ...
local O = {}
ns.Options = O

local COL_W, ROW_H, PAD = 210, 19, 12

-- { key, label, tip, get, toggle } per row; a string is a section header.
local function Items()
    local db = ns.db
    local left = {
        "Questing",
        { "route", "Use the CosmiksQL route", "On: the arrow follows the optimal leveling route and suggests new quests. Off: no route or quest suggestions; the arrow follows the quests you track yourself (nearest objective first, then the turn-in).",
            function() return db.route ~= false end, function() ns:ToggleRoute() end },
        { "quests", "Auto accept and turn in", "Accept and turn in route quests by themselves. Hold Shift at an NPC to skip it once.",
            function() return db.auto.accept end, function() ns:ToggleAutoQuests() end },
        { "autoskip", "Skip outleveled quests", "Drop quests from the route once you're too high a level for them to be worth the XP.",
            function() return db.autoSkip end, function() ns:ToggleAutoSkip() end },
        { "focus", "Follow quests I track", "Clicking or tracking a quest in the quest tracker points the arrow at it. Press Route on the guide to go back.",
            function() return db.focus end, function() ns.Focus:ToggleFocus() end },
        { "autowatch", "Stop tracking every new quest", "Stops the game adding every quest you accept to the tracker, so it only shows what you chose.",
            function() return db.blockAutoTrack end, function() ns.Focus:ToggleAutoWatch() end },
        { "track", "Track the route quest", "Add the quest the route is on to the quest tracker.",
            function() return db.autoTrack end, function() ns:ToggleAutoTrack() end },
        { "highlight", "Highlight the route quest", "Colour the route's current quest green in the quest tracker.",
            function() return db.highlight end, function() ns:ToggleHighlight() end },
        { "item", "Quest item button", "A button for the item the current quest needs you to use. Shift-drag to move it, or bind a key in Key Bindings > AddOns.",
            function() return db.itemButton.shown end, function() ns.QuestItem:Toggle() end },
        { "trainer", "Trainer reminders", "When you reach a level with new spells, the guide says so and can point the arrow at your class trainer.",
            function() return db.trainer end, function() ns.Trainer:Toggle() end },
    }
    local right = {
        "Display",
        { "arrow", "Show the arrow", "The arrow pointing at your next step. Right-click it to show or hide the guide.",
            function() return db.arrow.shown end, function() ns.Arrow:Toggle() end },
        { "xp", "XP tracker", "XP per hour, the time and quests to your next level, and rested XP, on the guide.",
            function() return db.xpTracker end, function() ns.XP:Toggle() end },
        { "mapquests", "Quest markers on the map", "On the world map and continent map: a yellow ! at every quest giver you can pick up from (even in places you haven't explored), a ? where to turn in finished quests, and dots at unfinished objectives. Done quests disappear; a grey ! means you're a level or two short.",
            function() return db.mapQuests end, function() ns.MapQuests:Toggle() end },
        { "minimap", "Markers on the minimap", "The same quest markers (!, ?, objective dots) on the minimap for whatever is in range, plus the arrow's target, which stays on the minimap's edge when it's further away.",
            function() return db.minimapQuests end, function() ns.MinimapQuests:Toggle() end },
        { "reveal", "Reveal unexplored areas", "The world map shows every part of a zone, not only the parts you have been to. Unexplored parts are a little darker.",
            function() return db.mapReveal end, function() ns.MapReveal:Toggle() end },
        { "flight", "Flight ETA", "While flying: a bar at the top with where you are going, the time left and what the arrow points at when you land. Times are learned from your flights.",
            function() return db.flightETA end, function() ns.FlightETA:Toggle() end },
        { "maptarget", "Arrow target on the map", "A green arrow on the world map where the CosmiksQL arrow is pointing, plus a green dot at the next travel stop on the way.",
            function() return db.mapTarget end, function() ns.MapQuests:ToggleTarget() end },
        { "skulls", "Quest mob skulls", "A skull over mobs you still need to kill for a quest. Needs enemy nameplates (V).",
            function() return db.questMobs end, function() ns.QuestMobs:Toggle() end },
        { "farplates", "Longer nameplate range", "Show nameplates (and skulls) from further away.",
            function() return db.farPlates end, function() ns.QuestMobs:ToggleRange() end },
        { "marks", "Private markers", "Raid-style icons over party members that only you can see. Use the marker bar (shown in a group) or /cql mark star.",
            function() return db.marks.on end, function() ns.Markers:Toggle() end },
        { "cooldowns", "Cooldown alerts", "When a spell or item on your bars comes off cooldown, its icon pops up in the middle of the screen. Press something that isn't ready and it shows the time left. /cql cooldowns test shows an example.",
            function() return db.cooldowns.on end, function() ns.Cooldowns:Toggle() end },
        { "cdbar", "Cooldown row", "A row of icons for everything on your bars that is on cooldown right now, with the time left. Each one goes away when it is ready.",
            function() return db.cooldowns.bar end, function() ns.Cooldowns:ToggleBar() end },
        { "cdmove", "Move cooldown pop-ups", "Tick to show the cooldown pop-up and the cooldown row as placeholders you can drag; untick to save where they are.",
            function() return ns.Cooldowns.moving end, function() ns.Cooldowns:Move() end },
        { "skin", "Reskin the game's UI", "Action bars and tooltips in the CosmiksQL look: flat dark buttons with a green hover edge, no bar art, dark green-edged tooltips. Same layout as the default UI. Turning it off needs a /reload.",
            function() return db.skin end, function() ns.Skin:Toggle() end },
        { "camera", "Snap camera back", "After you look around by holding left-click, letting go snaps the camera straight back instead of drifting. Uses camera view slot 5.",
            function() return db.cameraSnap end, function() ns.Camera:Toggle() end },
        { "lock", "Lock windows in place", "Stop the arrow, guide, item button and damage meter from being dragged.",
            function() return db.arrow.locked end, function() ns:ToggleLock() end },
        "Vendors & loot",
        { "loot", "Instant loot", "Take everything from a corpse at once with no loot window. Needs the game's Auto Loot setting.",
            function() return db.fastLoot end, function() ns:ToggleFastLoot() end },
        { "repair", "Auto repair", "Repair all your gear when you open a vendor that repairs. Hold Shift to skip once.",
            function() return db.autoRepair end, function() ns.Repair:Toggle() end },
        { "sell", "Sell grey items", "Sell your grey (poor quality) items when you open a vendor. Hold Shift to skip once.",
            function() return db.autoSell end, function() ns.Repair:ToggleSell() end },
    }
    if ns.Meter:Available() then
        table.insert(right, 6, { "meter", "Damage meter", "Damage, healing and more for you and your group, per fight or overall.",
            function() return db.meter.shown end, function() ns.Meter:Toggle() end })
    end
    return left, right
end

function O:Create()
    local db = ns.db.options
    local f = ns.UI.Panel("CosmiksQLOptions")
    f:SetPoint(db.point, UIParent, db.point, db.x, db.y)
    f:SetFrameStrata("DIALOG")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) self:StartMoving() end)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, _, x, y = self:GetPoint()
        db.point, db.x, db.y = point, x, y
    end)
    f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    f.title:SetPoint("TOPLEFT", PAD, -9)
    f.title:SetText(ns.UI.TITLE .. "  |cffaaaaaaOptions|r")
    ns.UI.Close(f, function() O:Toggle() end)
    ns.UI.Divider(f, -28)

    self.rows = {}
    local left, right = Items()
    local function Column(list, x)
        local y = -36
        for _, item in ipairs(list) do
            if type(item) == "string" then
                if y < -36 then y = y - 6 end
                local h = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
                h:SetPoint("TOPLEFT", x, y)
                h:SetText(ns.UI.Green(item:upper()))
                y = y - 16
            else
                local r = ns.UI.Check(f, item[2], item[3], item[4], function() item[5](); O:Update() end)
                r:SetPoint("TOPLEFT", x, y)
                r:SetWidth(COL_W - 8)
                self.rows[item[1]] = r
                y = y - ROW_H
            end
        end
        return y
    end
    local y1 = Column(left, PAD)
    local y2 = Column(right, PAD + COL_W)
    f:SetSize(PAD * 2 + COL_W * 2, -math.min(y1, y2) + 34)

    f.foot = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    f.foot:SetPoint("BOTTOMLEFT", PAD, 10)
    f.foot:SetText("Hover an option for details.  /cql help lists the chat commands.")

    if UISpecialFrames then table.insert(UISpecialFrames, "CosmiksQLOptions") end -- Esc closes it
    f:Hide()
    self.frame = f
end

function O:Update()
    for _, r in pairs(self.rows or {}) do r:Update() end
end

function O:Toggle()
    if not self.frame then self:Create() end
    if self.frame:IsShown() then self.frame:Hide() else self:Update(); self.frame:Show() end
end

function O:Enable() self:Create() end
