-- The options window: tabs down the left (Leveling, Quest tracker, Map, Combat & group,
-- Look & controls, Vendors & loot, Friends), and on each tab its settings, each with a short line
-- saying what it does. Opened with the guide's Options button or /cql options. Esc closes it.
local _, ns = ...
local O = {}
ns.Options = O

local W, H, SIDE, PAD = 620, 430, 138, 14
local ROW_H = 44 -- a setting: its check box and name, then up to two lines of explanation
local DESC_W = W - SIDE - PAD * 2 - 18

-- Extra words people might search for, per setting (on top of its name, explanation and tab).
local KEYWORDS = {
    route = "route leveling guide optimal path steps suggest suggestions",
    quests = "auto accept turn in hand npc automatic quest giver",
    autoskip = "skip outleveled low level grey gray worth",
    xp = "xp experience exp per hour rested level time tracker",
    trainer = "trainer spells train class abilities ranks reminder",
    item = "item button use usable quest keybind bind key",
    focus = "follow track tracked tracker click quest focus arrow",
    autowatch = "tracking new quests accept watch tracker auto clutter",
    track = "track tracker route quest add watch",
    highlight = "highlight green colour color tracker",
    skulls = "skull skulls mobs kill nameplate quest enemy",
    farplates = "nameplate nameplates range distance lag fps performance far slow",
    arrow = "arrow direction waypoint pointer navigation",
    mapquests = "map world markers exclamation question quest giver pins icons",
    minimap = "minimap markers pins radar",
    maptarget = "map target arrow waypoint destination",
    reveal = "reveal unexplored fog explore discovered undiscovered map",
    flight = "flight eta taxi flying gryphon hippogryph fly time travel",
    cooldowns = "cooldown cooldowns pop popup ready spell timer pulse cd",
    cdbar = "cooldown row bar icons timer cd",
    cdmove = "move cooldown position drag cd place",
    cdtest = "example test preview cooldown demo",
    marks = "markers marks raid icons party private star target",
    meter = "damage meter dps healing hps details recount",
    skin = "skin theme look ui reskin bars action unit frames nameplates chat tooltips green style",
    lock = "lock windows drag move frames position",
    camera = "camera snap view look mouse",
    loot = "loot instant fast auto corpse",
    sell = "sell grey gray junk vendor money gold trash",
    repair = "repair gear durability broken vendor gold money",
    share = "share location friends position privacy where",
    friendslist = "friends list add social party buddy",
    cleanup = "clean cleanup abandon quest log full slots drop remove quests",
    pricelist = "price prices list lookup auction ah value bags worth search",
    ah = "auction house ah prices price scan sell buy gold value tooltip market auctionator",
}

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
            { button = "Clean up quest log", "Review the quests that aren't on the route and abandon the ones you don't want.",
                function() ns.Cleanup:Toggle() end, key = "cleanup" },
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
            { "ah", "Auction house prices", "Scan prices at the auction house; see them in item tooltips; get a selling price.",
                function() return not ns.db.ah or ns.db.ah.on ~= false end, function() ns.Auction:Toggle() end },
            { button = "Open price list", "Look up saved auction prices anywhere, or see what your bags are worth (/cql prices).",
                function() ns.Auction:ToggleList() end, key = "pricelist" },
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

    self.rows, self.buttons, self.tabs, self.pages, self.all = {}, {}, {}, {}, {}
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
            self.all[#self.all + 1] = { item = item, tab = i, tabName = name }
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

    -- Search, top right: matching settings replace the tab's page while there's text in the box.
    f.search = CreateFrame("EditBox", "CosmiksQLOptionsSearch", f, "InputBoxTemplate")
    f.search:SetSize(190, 18)
    f.search:SetPoint("TOPRIGHT", -32, -6)
    f.search:SetAutoFocus(false)
    f.search:SetScript("OnTextChanged", function(self) O:Search(self:GetText()) end)
    f.search:SetScript("OnEscapePressed", function(self) self:SetText(""); self:ClearFocus() end)
    f.search:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    f.searchHint = f.search:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    f.searchHint:SetPoint("LEFT", 2, 0)
    f.searchHint:SetText("Search settings...")
    f.search:SetScript("OnEditFocusGained", function() f.searchHint:Hide() end)
    f.search:SetScript("OnEditFocusLost", function(self) if (self:GetText() or "") == "" then f.searchHint:Show() end end)

    -- The results page: one entry per setting (made once), placed in order when it matches.
    local results = CreateFrame("Frame", nil, f)
    results:SetPoint("TOPLEFT", SIDE + PAD, -36)
    results:SetPoint("BOTTOMRIGHT", -PAD, 30)
    results.heading = results:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    results.heading:SetPoint("TOPLEFT", 0, 0)
    results.empty = results:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    results.empty:SetPoint("TOPLEFT", 0, -30)
    results.empty:SetWidth(DESC_W)
    results.empty:SetJustifyH("LEFT")
    results.entries = {}
    for n, e in ipairs(self.all) do
        local item, entry = e.item, {}
        if item.button then
            entry.widget = ns.UI.Button(results, item.button, 170, 20, function() item[2](); O:Update() end)
            entry.desc = item[1]
            entry.offset = 18
        else
            entry.widget = ns.UI.Check(results, item[2], item[3], item[4], function() item[5](); O:Update() end)
            entry.widget:SetWidth(W - SIDE - PAD * 2)
            entry.desc = item[3]
            entry.offset = 0
        end
        entry.text = results:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        entry.text:SetWidth(DESC_W)
        entry.text:SetJustifyH("LEFT")
        entry.text:SetWordWrap(true)
        entry.text:SetText(entry.desc .. "  |cff3fe066(" .. e.tabName .. ")|r")
        entry.widget:Hide(); entry.text:Hide()
        entry.e = e
        results.entries[n] = entry
    end
    results:Hide()
    self.results = results

    f.foot = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    f.foot:SetPoint("BOTTOMLEFT", PAD, 10)
    f.foot:SetText("Hover a setting for its tooltip.  /cql help lists every chat command.")

    if UISpecialFrames then table.insert(UISpecialFrames, "CosmiksQLOptions") end -- Esc closes it
    f:Hide()
    self.frame = f
    self:Show(db.tab or 1)
end

-- How well a setting matches the search: each word typed counts if a word of the setting's name,
-- explanation, tab or extra keywords starts with it ("rep" finds repair). nil = no match.
local function Words(s)
    local t = {}
    for w in (s or ""):lower():gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gmatch("[%w']+") do t[#t + 1] = w end
    return t
end

function O:Score(e, query)
    local item = e.item
    local key = item.key or item[1]
    local label = item.button or item[2]
    local desc = item.button and item[1] or item[3]
    local hay = Words(label .. " " .. desc .. " " .. e.tabName .. " " .. (KEYWORDS[key] or ""))
    local nameWords = Words(label)
    local score = 0
    for _, q in ipairs(query) do
        local hit = 0
        for _, w in ipairs(nameWords) do if w:sub(1, #q) == q then hit = 3 break end end
        if hit == 0 then for _, w in ipairs(hay) do if w:sub(1, #q) == q then hit = 1 break end end end
        if hit == 0 then return nil end -- every word typed has to match something
        score = score + hit
    end
    return score
end

function O:Search(text)
    local query = Words(text)
    local r = self.results
    if #query == 0 then
        r:Hide()
        self:Show(self.current or 1)
        return
    end
    for _, page in ipairs(self.pages) do page:Hide() end
    r:Show()
    local hits = {}
    for n, entry in ipairs(r.entries) do
        entry.widget:Hide(); entry.text:Hide()
        local s = self:Score(entry.e, query)
        if s then hits[#hits + 1] = { entry = entry, score = s, n = n } end
    end
    table.sort(hits, function(a, b) if a.score ~= b.score then return a.score > b.score end return a.n < b.n end)
    local y, shown = -26, 0
    for _, h in ipairs(hits) do
        if y - ROW_H < -(H - 36 - 30) then break end -- no more room
        local entry = h.entry
        entry.widget:ClearAllPoints()
        entry.widget:SetPoint("TOPLEFT", entry.offset, y)
        entry.text:ClearAllPoints()
        entry.text:SetPoint("TOPLEFT", 18, y - (entry.offset > 0 and 23 or 17))
        entry.widget:Show(); entry.text:Show()
        if entry.widget.Update then entry.widget:Update() end
        y = y - ROW_H - (entry.offset > 0 and 4 or 0)
        shown = shown + 1
    end
    r.heading:SetText(ns.UI.Green("Search: " .. text))
    r.empty:SetText(shown == 0 and "No settings match. Try another word, like \"map\", \"gold\" or \"cooldown\"." or "")
    self.searchCount = shown
end

-- Show one tab's page (and remember it for next time).
function O:Show(i)
    if self.frame and self.frame.search and (self.frame.search:GetText() or "") ~= "" then
        self.frame.search:SetText("") -- picking a tab ends the search
        self.results:Hide()
    end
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
    local label = ns.Cooldowns.moving and "Save positions" or "Move cooldown pop-ups"
    if self.buttons and self.buttons.cdmove then self.buttons.cdmove:SetText(label) end
    for _, entry in ipairs(self.results and self.results.entries or {}) do
        if entry.widget.Update then entry.widget:Update() end
        if entry.e.item.key == "cdmove" then entry.widget:SetText(label) end
    end
end

function O:Toggle()
    if not self.frame then self:Create() end
    if self.frame:IsShown() then self.frame:Hide() else self:Update(); self.frame:Show() end
end

function O:Enable() self:Create() end
