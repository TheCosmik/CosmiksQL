-- The options window: tabs down the left (Leveling, Quest tracker, Map, Combat & group,
-- Look & controls, Vendors & loot, Friends), and on each tab its settings, each with a short line
-- saying what it does. Opened with the guide's Options button or /cql options. Esc closes it.
local _, ns = ...
local O = {}
ns.Options = O

local W, H, SIDE, PAD = 620, 384, 138, 14
local ROW_H = 44 -- a setting: its check box and name, then up to two lines of explanation
local DESC_W = W - SIDE - PAD * 2 - 18

-- Tabs: { name, items }. An item is a setting { key, label, explanation, get, toggle } or an
-- action button { button = label, explanation, onClick }.
local function Tabs()
    local db = ns.db
    local tabs = {
        { "Leveling", {
            { "route", "Use the CosmiksQL route", "The arrow follows the best leveling route. Off: it follows the quests you track.",
                function() return db.route ~= false end, function() ns:ToggleRoute() end },
            { "quests", "Auto accept and turn in", "Route quests are accepted and handed in for you. Hold Shift to skip once.",
                function() return db.auto.accept end, function() ns:ToggleAutoQuests() end },
            { "autoskip", "Skip outleveled quests", "Quests too low to be worth the XP are dropped from the route.",
                function() return db.autoSkip end, function() ns:ToggleAutoSkip() end },
            { "xp", "XP tracker", "XP per hour, time and quests to level, and rested XP on the guide.",
                function() return db.xpTracker end, function() ns.XP:Toggle() end },
            { "trainer", "Trainer reminders", "Tells you when new spells are ready and points the way to your trainer.",
                function() return db.trainer end, function() ns.Trainer:Toggle() end },
            { "item", "Quest item button", "A button for the item a quest needs you to use. Shift-drag to move.",
                function() return db.itemButton.shown end, function() ns.QuestItem:Toggle() end },
        } },
        { "Quest tracker", {
            { "focus", "Follow quests I track", "Clicking a quest in the tracker points the arrow at it.",
                function() return db.focus end, function() ns.Focus:ToggleFocus() end },
            { "autowatch", "Stop tracking every new quest", "The game won't add every quest you accept to the tracker.",
                function() return db.blockAutoTrack end, function() ns.Focus:ToggleAutoWatch() end },
            { "track", "Track the route quest", "The quest the route is on is added to the tracker.",
                function() return db.autoTrack end, function() ns:ToggleAutoTrack() end },
            { "highlight", "Highlight the route quest", "The arrow's quest is coloured green in the tracker.",
                function() return db.highlight end, function() ns:ToggleHighlight() end },
            { "skulls", "Quest mob skulls", "A skull over mobs a quest still needs. Needs enemy nameplates (V).",
                function() return db.questMobs end, function() ns.QuestMobs:Toggle() end },
            { "farplates", "Longer nameplate range", "Nameplates (and skulls) from further away. Turn off if busy cities lag.",
                function() return db.farPlates end, function() ns.QuestMobs:ToggleRange() end },
        } },
        { "Map", {
            { "arrow", "Show the arrow", "The arrow to your next step. Right-click it to show or hide the guide.",
                function() return db.arrow.shown end, function() ns.Arrow:Toggle() end },
            { "mapquests", "Quest markers on the map", "! to pick up, ? to turn in, dots at objectives, even unexplored.",
                function() return db.mapQuests end, function() ns.MapQuests:Toggle() end },
            { "minimap", "Markers on the minimap", "The same markers on the minimap, and the arrow's target on its edge.",
                function() return db.minimapQuests end, function() ns.MinimapQuests:Toggle() end },
            { "maptarget", "Arrow target on the map", "A green arrow where CosmiksQL is pointing, and your next travel stop.",
                function() return db.mapTarget end, function() ns.MapQuests:ToggleTarget() end },
            { "reveal", "Reveal unexplored areas", "The world map shows every part of each zone. Also on the map itself.",
                function() return db.mapReveal end, function() ns.MapReveal:Toggle() end },
            { "flight", "Flight ETA", "On a flight: where you're going, the time left, what's next.",
                function() return db.flightETA end, function() ns.FlightETA:Toggle() end },
        } },
        { "Combat & group", {
            { "cooldowns", "Cooldown pop-ups", "A spell's icon pops up when it's ready, or with the time left if you press it early.",
                function() return db.cooldowns.on end, function() ns.Cooldowns:Toggle() end },
            { "cdbar", "Cooldown row", "Icons for everything on cooldown, with the time left, until it's ready.",
                function() return db.cooldowns.bar end, function() ns.Cooldowns:ToggleBar() end },
            { button = "Move cooldown pop-ups", "Drag the pop-up and the row where you want them; press again to save.",
                function() ns.Cooldowns:Move() end, key = "cdmove" },
            { button = "Show an example", "Shows both cooldown pop-ups once.", function() ns.Cooldowns:Test() end, key = "cdtest" },
            { "marks", "Private markers", "Raid icons over party members that only you can see (marker bar in a group).",
                function() return db.marks.on end, function() ns.Markers:Toggle() end },
        } },
        { "Look & controls", {
            { "skin", "Reskin the game's UI", "Bars, unit frames, nameplates, chat and tooltips in the CosmiksQL look. Off needs /reload.",
                function() return db.skin end, function() ns.Skin:Toggle() end },
            { "lock", "Lock windows in place", "The arrow, guide, item button and meters can't be dragged.",
                function() return db.arrow.locked end, function() ns:ToggleLock() end },
            { "camera", "Snap camera back", "After looking around with left-click, the camera jumps straight back.",
                function() return db.cameraSnap end, function() ns.Camera:Toggle() end },
        } },
        { "Vendors & loot", {
            { "loot", "Instant loot", "Everything from a corpse at once, no loot window. Needs the game's Auto Loot.",
                function() return db.fastLoot end, function() ns:ToggleFastLoot() end },
            { "sell", "Sell grey items", "Greys are sold when you open a vendor. Hold Shift to skip once.",
                function() return db.autoSell end, function() ns.Repair:ToggleSell() end },
            { "repair", "Auto repair", "All your gear is repaired at vendors that repair. Hold Shift to skip once.",
                function() return db.autoRepair end, function() ns.Repair:Toggle() end },
        } },
        { "Friends", {
            { "share", "Share my location", "Your zone and spot go to your accepted CosmiksQL friends only.",
                function() return ns.db.friends and ns.db.friends.share end, function() ns.Friends:ToggleShare() end },
            { button = "Open friends list", "Add friends, see where they are, and send the arrow to them.",
                function() ns.Friends:Toggle() end, key = "friendslist" },
        } },
    }
    if ns.Meter:Available() then
        table.insert(tabs[4][2], 3, { "meter", "Damage meter", "Damage, healing and more for you and your group.",
            function() return db.meter.shown end, function() ns.Meter:Toggle() end })
    end
    return tabs
end

function O:Create()
    local db = ns.db.options
    local f = ns.UI.Panel("CosmiksQLOptions")
    f:SetSize(W, H)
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
    -- The line between the tabs and the settings.
    local split = f:CreateTexture(nil, "ARTWORK")
    split:SetColorTexture(ns.UI.GREEN[1], ns.UI.GREEN[2], ns.UI.GREEN[3], 0.25)
    split:SetWidth(1)
    split:SetPoint("TOPLEFT", SIDE, -29)
    split:SetPoint("BOTTOMLEFT", SIDE, 28)

    self.rows, self.buttons, self.tabs, self.pages = {}, {}, {}, {}
    local tabs = Tabs()
    for i, tab in ipairs(tabs) do
        local name, items = tab[1], tab[2]
        -- The tab button.
        local tb = ns.UI.Button(f, name, SIDE - PAD - 6, 24, function() O:Show(i) end)
        tb:SetPoint("TOPLEFT", PAD - 4, -36 - (i - 1) * 28)
        tb.label:ClearAllPoints()
        tb.label:SetPoint("LEFT", 10, 0)
        self.tabs[i] = tb
        -- Its page.
        local page = CreateFrame("Frame", nil, f)
        page:SetPoint("TOPLEFT", SIDE + PAD, -36)
        page:SetPoint("BOTTOMRIGHT", -PAD, 30)
        page.heading = page:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        page.heading:SetPoint("TOPLEFT", 0, 0)
        page.heading:SetText(ns.UI.Green(name))
        local y = -26
        for _, item in ipairs(items) do
            if item.button then
                local b = ns.UI.Button(page, item.button, 170, 20, function() item[2](); O:Update() end)
                b:SetPoint("TOPLEFT", 18, y)
                local d = page:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
                d:SetPoint("TOPLEFT", 18, y - 23)
                d:SetWidth(DESC_W)
                d:SetJustifyH("LEFT")
                d:SetWordWrap(true)
                d:SetText(item[1])
                self.buttons[item.key] = b
                y = y - ROW_H - 4
            else
                local r = ns.UI.Check(page, item[2], item[3], item[4], function() item[5](); O:Update() end)
                r:SetPoint("TOPLEFT", 0, y)
                r:SetWidth(W - SIDE - PAD * 2)
                local d = page:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
                d:SetPoint("TOPLEFT", 18, y - 17)
                d:SetWidth(DESC_W)
                d:SetJustifyH("LEFT")
                d:SetWordWrap(true)
                d:SetText(item[3])
                r.desc = d
                self.rows[item[1]] = r
                y = y - ROW_H
            end
        end
        page:Hide()
        self.pages[i] = page
    end

    f.foot = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    f.foot:SetPoint("BOTTOMLEFT", PAD, 10)
    f.foot:SetText("Hover a setting for its tooltip.  /cql help lists every chat command.")

    if UISpecialFrames then table.insert(UISpecialFrames, "CosmiksQLOptions") end -- Esc closes it
    f:Hide()
    self.frame = f
    self:Show(db.tab or 1)
end

-- Show one tab's page (and remember it for next time).
function O:Show(i)
    if not self.pages[i] then i = 1 end
    for n, page in ipairs(self.pages) do
        local on = n == i
        if on then page:Show() else page:Hide() end
        local tb = self.tabs[n]
        tb.label:SetTextColor(on and 1 or ns.UI.GREEN[1], on and 1 or ns.UI.GREEN[2], on and 1 or ns.UI.GREEN[3])
        if tb.SetBackdropColor then
            if on then tb:SetBackdropColor(ns.UI.GREEN[1] * 0.35, ns.UI.GREEN[2] * 0.35, ns.UI.GREEN[3] * 0.35, 0.95)
            else tb:SetBackdropColor(0.06, 0.08, 0.07, 0.95) end
        end
    end
    self.current = i
    ns.db.options.tab = i
end

function O:Update()
    for _, r in pairs(self.rows or {}) do r:Update() end
    if self.buttons and self.buttons.cdmove then
        self.buttons.cdmove:SetText(ns.Cooldowns.moving and "Save positions" or "Move cooldown pop-ups")
    end
end

function O:Toggle()
    if not self.frame then self:Create() end
    if self.frame:IsShown() then self.frame:Hide() else self:Update(); self.frame:Show() end
end

function O:Enable() self:Create() end
