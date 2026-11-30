-- CosmiksQL core: namespace, saved variables, events, slash commands.
local ADDON, ns = ...
_G.CosmiksQL = ns

ns.routes = {}

local PREFIX = "|cff3fe066Cosmiks|r|cffffffffQL|r"
function ns.Print(msg, ...)
    if select("#", ...) > 0 then msg = string.format(msg, ...) end
    DEFAULT_CHAT_FRAME:AddMessage(PREFIX .. ": " .. tostring(msg))
end

-- Route files call this at load time.
function ns:RegisterRoute(route)
    assert(type(route) == "table" and route.id and route.steps, "CosmiksQL: invalid route")
    self.routes[#self.routes + 1] = route
end

local DEFAULTS = {
    arrow = { point = "TOP", x = 0, y = -140, scale = 1, locked = false, shown = true },
    guide = { point = "RIGHT", x = -60, y = 120, scale = 1, locked = false, shown = true },
    meter = { point = "BOTTOMRIGHT", x = -300, y = 160, shown = false, locked = false, mode = "damage", segment = "current" }, -- DamageMeter.lua
    auto = { accept = true, turnin = true, reward = true },
    autoSkip = true, -- drop quests you've outleveled (see Engine:Outleveled)
    fastLoot = true, -- with auto loot on, loot instantly without showing the loot window
    autoRepair = true, -- repair all gear when you open a vendor that repairs (Repair.lua)
    autoSell = true, -- sell grey (poor quality) items when you open a vendor (Repair.lua)
    xpTracker = true, -- XP per hour, time and quests to level on the guide (XP.lua)
    itemButton = { point = "TOP", x = 0, y = -250, shown = true, locked = false }, -- quest item button (QuestItem.lua)
    trainer = true, -- remind you to visit your class trainer when you level (Trainer.lua)
    options = { point = "CENTER", x = 0, y = 60 }, -- the options window (Options.lua)
    -- private markers only you see (Markers.lua): on, the bar while grouped, the bar when solo too
    marks = { on = true, bar = true, barSolo = false, point = "TOP", x = 0, y = -60 },
    cameraSnap = false, -- after looking around with left-click, snap the camera straight back (Camera.lua)
    mapQuests = true, -- "!" givers, "?" turn-ins and objective dots on the world map (MapQuests.lua)
    mapTarget = true, -- the arrow's target (and next travel stop) on the world map (MapQuests.lua)
    minimapQuests = true, -- the same markers on the minimap (MinimapQuests.lua)
    skin = false, -- the game's action bars and tooltips in the CosmiksQL look (Skin.lua)
    mapReveal = true, -- draw unexplored parts of zone maps too (MapReveal.lua)
    flightETA = true, -- a bar with where you're flying and the time left (FlightETA.lua)
    flightTimes = {}, -- ["From>To"] = seconds, learned from your flights (FlightETA.lua)
    cooldowns = { on = true, point = "CENTER", x = 0, y = 120, bar = true, barPoint = "CENTER", barX = 0, barY = -150 }, -- ready pulse / still-on-cooldown pop-up (Cooldowns.lua)
    highlight = true, -- color the current route quest green in the quest tracker
    autoTrack = true, -- add the current route quest to the quest tracker (once per step)
    questMobs = true, -- skull over the nameplates of mobs you still need for a quest (QuestMobs.lua)
    farPlates = true, -- raise the game's nameplate distance so skulls show from further away
    route = true, -- follow the CosmiksQL route; off = the arrow follows the quests you track (Engine.lua, Focus.lua)
    focus = true, -- a quest you track yourself becomes the arrow's target (Focus.lua)
    blockAutoTrack = true, -- stop the game tracking every quest you accept (Focus.lua)
    arriveYards = 12,
}
local CHAR_DEFAULTS = {
    skipped = {},       -- [stepKey] = true
    skippedQuests = {}, -- [questID] = true (skipping an accept step drops the whole quest)
    skipOrder = {},     -- stack of skipped step keys, for /cql back
    reached = {},       -- [stepKey] = true for "goto" steps you arrived at
    turnedIn = {},      -- [questID] = true, recorded the moment QUEST_TURNED_IN fires
    progress = {},      -- level/XP at each route section and level-up (ProgressLog.lua)
    flights = {},       -- [flight master NPC id] = true for flight paths this character knows (Travel.lua)
    focus = {},         -- [questID] = true for quests you tracked yourself (Focus.lua)
    trainedLevel = 0,   -- the level you last trained at (Trainer.lua)
    marks = {},         -- [player GUID] = { icon = 1-8, name } private markers (Markers.lua)
}

local function applyDefaults(db, defaults)
    for k, v in pairs(defaults) do
        if type(v) == "table" then
            if type(db[k]) ~= "table" then db[k] = {} end
            applyDefaults(db[k], v)
        elseif db[k] == nil then
            db[k] = v
        end
    end
end

-- UnitLevel can lag one frame behind PLAYER_LEVEL_UP, so remember the event's value.
function ns:Level()
    return math.max(UnitLevel("player") or 1, self.pendingLevel or 0)
end

-- Option toggles shared by the slash commands and the guide window's buttons.
function ns:ToggleFastLoot()
    self.db.fastLoot = not self.db.fastLoot
    self.Print("Instant auto loot %s.%s", self.db.fastLoot and "|cff00ff00on|r" or "|cffff4040off|r",
        (self.db.fastLoot and GetCVarBool and not GetCVarBool("autoLootDefault")) and " (Turn on Auto Loot in Interface options for it to work.)" or "")
    self.Guide:UpdateToggles()
end

function ns:ToggleAutoQuests()
    local on = not self.db.auto.accept
    self.db.auto.accept, self.db.auto.turnin, self.db.auto.reward = on, on, on
    self.Print("Auto accept / turn-in %s.", on and "|cff00ff00on|r" or "|cffff4040off|r")
    self.Guide:UpdateToggles()
end

-- /cql perf: how much time CosmiksQL takes, from the game's own addon profiler where the client
-- has one, plus its memory and your frame rate. Saved in CosmiksQLDB.perf too.
function ns:Perf()
    local out = {}
    local function Add(fmt, ...) out[#out + 1] = string.format(fmt, ...) end
    Add("Frame rate: %.0f fps", GetFramerate and GetFramerate() or 0)
    local P, M = C_AddOnProfiler, Enum and Enum.AddOnProfilerMetric
    if P and P.GetAddOnMetric and M then
        local function Ms(metric) local ok, v = pcall(P.GetAddOnMetric, ADDON, metric); return ok and type(v) == "number" and v or nil end
        local function All(metric) local ok, v = pcall(P.GetOverallMetric, metric); return ok and type(v) == "number" and v or nil end
        local mine, all = Ms(M.RecentAverageTime), All and All(M.RecentAverageTime)
        if mine then
            Add("CosmiksQL: %.3f ms per frame lately%s", mine, all and all > 0 and string.format(" (%.0f%% of all addons together, %.3f ms)", mine / all * 100, all) or "")
        end
        local peak = Ms(M.PeakTime)
        if peak then Add("CosmiksQL slowest frame: %.2f ms", peak) end
    else
        Add("This client has no addon profiler, so only memory is shown.")
    end
    if UpdateAddOnMemoryUsage and GetAddOnMemoryUsage then
        pcall(UpdateAddOnMemoryUsage)
        local ok, kb = pcall(GetAddOnMemoryUsage, ADDON)
        if ok and type(kb) == "number" then Add("CosmiksQL memory: %.1f MB", kb / 1024) end
    end
    local plates = 0
    for i = 1, 60 do if UnitExists("nameplate" .. i) then plates = plates + 1 end end
    Add("Nameplates on screen: %d (Longer nameplate range is %s)", plates, self.db.farPlates and "on" or "off")
    self.db.perf = out
    for _, l in ipairs(out) do self.Print("%s", l) end
end

local function OnOff(on) return on and "|cff00ff00on|r" or "|cffff4040off|r" end
ns.OnOff = OnOff

function ns:ToggleRoute()
    self.db.route = not self:RouteOnSetting()
    if self.db.route then
        self.Print("CosmiksQL route %s: the arrow follows the optimal route again.", OnOff(true))
    else
        self.Print("CosmiksQL route %s: no route steps or new quests are suggested; the arrow follows the quests you track yourself.", OnOff(false))
    end
    self:Refresh()
end
function ns:RouteOnSetting() return self.db.route ~= false end

function ns:ToggleAutoSkip()
    self.db.autoSkip = not self.db.autoSkip
    self.Print("Skipping outleveled quests %s.", OnOff(self.db.autoSkip))
    self:Refresh()
    self.Engine:Report(true)
end

function ns:ToggleHighlight()
    self.db.highlight = not self.db.highlight
    self.Highlight:Tick()
    self.Print("Quest tracker highlight %s.", OnOff(self.db.highlight))
end

function ns:ToggleAutoTrack()
    self.db.autoTrack = not self.db.autoTrack
    self.Highlight.trackedKey = nil
    self.Highlight:Tick()
    self.Print("Auto-tracking the current quest %s.", OnOff(self.db.autoTrack))
end

function ns:ToggleLock()
    local locked = not self.db.arrow.locked
    self.db.arrow.locked, self.db.guide.locked, self.db.meter.locked, self.db.itemButton.locked = locked, locked, locked, locked
    self.Print(locked and "Arrow, guide, item button and damage meter locked."
        or "Arrow, guide, item button and damage meter unlocked - drag to move (Shift-drag the item button).")
    self.Guide:UpdateToggles()
end

-- What the arrow points at: an NPC picked with /cql find, else a quest you tracked yourself (focus),
-- else the route. The route is untouched by the first two; the arrow goes back to it afterwards.
-- While you're a ghost, your corpse comes first.
function ns:ArrowTarget() return self.Corpse:Target() or self.manual or self.Focus:Target() or self.Engine:Current() end

function ns:GoTo(name, title, map, x, y)
    self.manual = { type = "goto", manual = true, key = "manual", npc = name, title = title,
        text = "Go to " .. name, map = map, x = x, y = y }
    self.Arrow:SetStep(self.manual)
    self.Guide:Update()
    self.Print("Arrow pointing to %s. It goes back to your route when you get there (or /cql route).", name)
end

function ns:ClearGoTo(arrived)
    if not self.manual then return end
    local name = self.manual.npc
    self.manual = nil
    if arrived then self.Print("You've reached %s. Back to your route.", name) end
    self:Refresh()
end

local refreshQueued = false
function ns:QueueRefresh(delay)
    if refreshQueued then return end
    refreshQueued = true
    C_Timer.After(delay or 0.15, function()
        refreshQueued = false
        ns:Refresh()
    end)
end

function ns:Refresh()
    if not self.ready then return end
    local prev = self.Engine.index
    self.Quests:Scan()
    self.Engine:Update()
    self.Focus:Update()
    self.Guide:Update()
    self.Arrow:SetStep(self:ArrowTarget())
    self.QuestItem:Update()
    self.Progress:OnRefresh()
    self.QuestMobs:UpdateAll()
    if prev and prev ~= self.Engine.index and self.Engine:Current() then
        PlaySound(SOUNDKIT and SOUNDKIT.IG_QUEST_LIST_SELECT or 875)
    end
end

-- Report a feature's error once per session in chat, and keep the last few in CosmiksQLDB.errors
-- (written to the settings file on /reload or logout) so they can be fixed.
local reported = {}
function ns:ReportError(what, err)
    local text = tostring(err)
    if ns.db then
        ns.db.errors = ns.db.errors or {}
        table.insert(ns.db.errors, 1, date and (date("%Y-%m-%d %H:%M ") .. what .. ": " .. text) or (what .. ": " .. text))
        while #ns.db.errors > 10 do table.remove(ns.db.errors) end
    end
    if reported[what] then return end
    reported[what] = true
    ns.Print("|cffff4040%s hit an error|r - the rest of CosmiksQL keeps working. Details are saved for fixing: %s", what, text)
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("ADDON_LOADED")
ev:RegisterEvent("PLAYER_LOGIN")
-- If the game ever blocks something CosmiksQL calls, say which call it was (so it can be fixed).
ev:RegisterEvent("ADDON_ACTION_FORBIDDEN")
ev:RegisterEvent("ADDON_ACTION_BLOCKED")

local REFRESH_EVENTS = {
    "QUEST_LOG_UPDATE", "QUEST_ACCEPTED", "QUEST_REMOVED", "UNIT_QUEST_LOG_CHANGED",
    "PLAYER_XP_UPDATE", "ZONE_CHANGED_NEW_AREA", "ZONE_CHANGED", "PLAYER_ENTERING_WORLD",
    "QUEST_TURNED_IN", "PLAYER_LEVEL_UP",
}

ev:SetScript("OnEvent", function(_, event, ...)
    if event == "ADDON_LOADED" then
        if ... ~= ADDON then return end
        CosmiksQLDB = CosmiksQLDB or {}
        CosmiksQLCharDB = CosmiksQLCharDB or {}
        applyDefaults(CosmiksQLDB, DEFAULTS)
        applyDefaults(CosmiksQLCharDB, CHAR_DEFAULTS)
        ns.db, ns.char = CosmiksQLDB, CosmiksQLCharDB
        ev:UnregisterEvent("ADDON_LOADED")

    elseif event == "PLAYER_LOGIN" then
        ns.Engine:Build()
        ns.Arrow:Create()
        ns.Guide:Create()
        -- Extras start one by one; if one fails, report it and carry on, so the route and arrow
        -- always come up.
        for _, m in ipairs({ { "Auto", "auto quests" }, { "FastLoot", "fast loot" }, { "Highlight", "tracker highlight" },
            { "Travel", "travel" }, { "QuestMobs", "quest mobs" }, { "Repair", "auto repair" }, { "Focus", "focus quests" },
            { "Meter", "damage meter" }, { "Corpse", "corpse arrow" }, { "XP", "XP tracker" },
            { "QuestItem", "quest item button" }, { "Trainer", "trainer reminder" }, { "Markers", "private markers" }, { "Camera", "camera snap-back" }, { "MapQuests", "map quest markers" }, { "MinimapQuests", "minimap markers" }, { "Skin", "UI skin" }, { "Cooldowns", "cooldown alerts" }, { "FlightETA", "flight ETA" }, { "MapReveal", "map reveal" }, { "Comm", "addon messages" }, { "Friends", "friends" }, { "Auction", "auction house prices" }, { "Cleanup", "quest log cleanup" },
            { "Options", "options window" } }) do
            local ok, err = pcall(ns[m[1]].Enable, ns[m[1]])
            if not ok then ns:ReportError(m[2], err) end
        end
        ns.ready = true
        for _, e in ipairs(REFRESH_EVENTS) do
            pcall(ev.RegisterEvent, ev, e) -- tolerate events a client build doesn't have
        end
        -- The quest log and completion flags can be empty for a moment after login.
        C_Timer.After(2, function()
            ns:Refresh()
            ns.Engine:Report(true)
            if not ns.db.guide.shown then
                ns.Print("The guide window is hidden - type /cql or right-click the arrow to show it.")
            end
        end)

    elseif event == "ADDON_ACTION_FORBIDDEN" or event == "ADDON_ACTION_BLOCKED" then
        local addon, func = ...
        if addon == ADDON then
            ns.Print("|cffff6060The game blocked a call from CosmiksQL: %s.|r Please report this so it can be fixed.", tostring(func))
        end

    elseif event == "QUEST_TURNED_IN" then
        local questID = ...
        if questID then ns.char.turnedIn[questID] = true end
        ns:QueueRefresh()

    elseif event == "PLAYER_LEVEL_UP" then
        ns.pendingLevel = ...
        if ns.ready then ns.Progress:OnLevelUp() end
        ns:QueueRefresh()

    elseif event == "QUEST_LOG_UPDATE" and GetTime() < (ns.Quests.suppressUntil or 0) then
        return -- caused by our own header expand/collapse during a scan

    else
        ns:QueueRefresh()
    end
end)

-- Slash commands ---------------------------------------------------------------

local HELP = {
    "/cql - show or hide the guide window",
    "/cql options - every on/off setting in one window (also the Options button on the guide)",
    "/cql sync - re-read your level and quest log and print a sync report",
    "/cql skip - skip the current step (skipping a pickup drops that quest)",
    "/cql back - undo the last skip",
    "/cql arrow - show or hide the arrow",
    "/cql lock - lock or unlock the arrow, guide, item button and damage meter",
    "/cql scale <0.5-2> - arrow size",
    "/cql auto - toggle auto accept / turn-in (hold Shift to bypass once)",
    "/cql routing - turn the CosmiksQL route on or off (off: the arrow follows the quests you track yourself)",
    "/cql autoskip - toggle skipping quests you've outleveled",
    "/cql fastloot - toggle instant auto loot (no loot window; needs the game's Auto Loot on)",
    "/cql repair - toggle repairing all gear automatically at vendors that repair (hold Shift to skip once)",
    "/cql sell - toggle selling grey items automatically at vendors (hold Shift to skip once)",
    "/cql xp - toggle the XP tracker on the guide (/cql xp reset starts a new session)",
    "/cql mapquests - toggle the quest markers on the world map (! to pick up, ? to turn in, dots for objectives)",
    "/cql maptarget - toggle showing where the arrow points on the world map",
    "/cql minimap - toggle the quest markers and arrow target on the minimap",
    "/cql cooldowns - toggle the cooldown pop-ups (/cql cooldowns test shows an example)",
    "/cql cooldowns move - drag the cooldown pop-up and the cooldown row where you want them",
    "/cql cooldowns row - toggle the row of icons for everything on cooldown",
    "/cql cleanup - review and abandon quests in your log that aren't on the route",
    "/cql prices - look up saved auction prices anywhere (search by name, or see your bags)",
    "/cql ah - toggle auction house prices; /cql ah scan (at the auction house), /cql ah value (your bags), /cql ah debug",
    "/cql friends - your CosmiksQL friends: add, remove, Go (the arrow follows them); /cql friend add <name>; /cql share - share your location with them",
    "/cql perf - how much time and memory CosmiksQL uses (for tracking down lag)",
    "/cql reveal - toggle showing unexplored parts of the world map (/cql reveal debug checks the map data)",
    "/cql flight - toggle the flight ETA bar",
    "/cql skin - toggle the CosmiksQL look for the game's action bars and tooltips (turning it off needs /reload)",
    "/cql camera - toggle snapping the camera straight back after you look around with left-click",
    "/cql mark - show or hide the private marker bar; /cql mark star (or 1-8) marks your target, /cql mark clear removes all",
    "/cql item - toggle the quest item button (Shift-drag to move it; bind a key in Key Bindings)",
    "/cql trainer - point the arrow at your nearest class trainer (/cql trainer off toggles reminders)",
    "/cql log - show your recorded level progress (used to tune the route's level estimates)",
    "/cql highlight - toggle coloring the current quest green in the quest tracker",
    "/cql track - toggle adding the current quest to the quest tracker automatically",
    "/cql dps - show or hide the damage meter (click its title for healing, the fight name for overall)",
    "/cql skulls - toggle the skull over mobs you still need to kill for a quest (needs enemy nameplates, V)",
    "/cql farplates - toggle raising the nameplate distance so skulls show from further away",
    "/cql find <name or title> - search for an NPC and point the arrow at it (e.g. /cql find innkeeper)",
    "/cql route - stop heading to a found NPC or a focus quest and go back to your route",
    "/cql focus - toggle making a quest you track yourself the arrow's target",
    "/cql autowatch - toggle stopping the game from tracking every quest you accept",
    "/cql here - print your map ID and coordinates (for writing routes)",
    "/cql reset - clear all skips for this character",
}

SLASH_COSMIKSQL1 = "/cql"
SLASH_COSMIKSQL2 = "/cosmiksql"
SLASH_COSMIKSQL3 = "/cqh" -- the old name's command keeps working
SlashCmdList.COSMIKSQL = function(input)
    local cmd, arg = (input or ""):lower():match("^%s*(%S*)%s*(.-)%s*$")
    if cmd == "" then
        ns.Guide:Toggle()
    elseif cmd == "sync" then
        ns:Refresh()
        ns.Engine:Report(false)
    elseif cmd == "skip" then
        ns.Engine:Skip()
    elseif cmd == "back" then
        ns.Engine:Unskip()
    elseif cmd == "arrow" then
        ns.Arrow:Toggle()
        ns.Guide:UpdateToggles()
    elseif cmd == "lock" then
        ns:ToggleLock()
    elseif cmd == "options" or cmd == "config" or cmd == "settings" or cmd == "o" then
        ns.Options:Toggle()
    elseif cmd == "sell" or cmd == "junk" or cmd == "greys" or cmd == "grays" then
        ns.Repair:ToggleSell()
    elseif cmd == "xp" and arg == "reset" then
        ns.XP:Reset()
    elseif cmd == "xp" then
        ns.XP:Toggle()
    elseif cmd == "mapquests" or cmd == "map" or cmd == "pins" then
        ns.MapQuests:Toggle()
        ns.Guide:UpdateToggles()
    elseif (cmd == "cooldowns" or cmd == "cd" or cmd == "cooldown") and arg == "move" then
        ns.Cooldowns:Move()
        ns.Guide:UpdateToggles()
    elseif (cmd == "cooldowns" or cmd == "cd" or cmd == "cooldown") and (arg == "bar" or arg == "row") then
        ns.Cooldowns:ToggleBar()
        ns.Guide:UpdateToggles()
    elseif (cmd == "cooldowns" or cmd == "cd" or cmd == "cooldown") and arg == "debug" then
        ns.Cooldowns:Debug()
    elseif (cmd == "cooldowns" or cmd == "cd" or cmd == "cooldown") and arg == "test" then
        ns.Cooldowns:Test()
    elseif cmd == "cooldowns" or cmd == "cd" or cmd == "cooldown" then
        ns.Cooldowns:Toggle()
        ns.Guide:UpdateToggles()
    elseif cmd == "cleanup" or cmd == "clean" or cmd == "abandon" then
        ns.Cleanup:Toggle()
    elseif cmd == "prices" or cmd == "price" or ((cmd == "ah" or cmd == "auction") and (arg == "prices" or arg == "list")) then
        ns.Auction:ToggleList()
    elseif (cmd == "ah" or cmd == "auction") and arg == "debug" then
        ns.Auction:Debug()
    elseif (cmd == "ah" or cmd == "auction") and arg == "scan" then
        ns.Auction:FullScan()
    elseif (cmd == "ah" or cmd == "auction") and arg == "value" then
        local total, priced, vendor = ns.Auction:BagValue()
        ns.Print("Your bags: %s at auction (%d items with a price), %s from a vendor.", ns.Auction.Money(total), priced, ns.Auction.Money(vendor))
    elseif cmd == "ah" or cmd == "auction" then
        ns.Auction:Toggle()
        ns.Guide:UpdateToggles()
    elseif cmd == "friends" or (cmd == "friend" and arg == "") then
        ns.Friends:Toggle()
    elseif cmd == "friend" and arg:match("^add%s+") then
        ns.Friends:Add(arg:match("^add%s+(.+)$"))
    elseif cmd == "friend" and arg:match("^remove%s+") then
        local key = ns.Friends:Normalize(arg:match("^remove%s+(.+)$"))
        if key then ns.Friends:Remove(key) end
    elseif cmd == "share" then
        ns.Friends:ToggleShare()
    elseif cmd == "comm" and arg == "test" then
        ns.Comm:Test()
    elseif cmd == "perf" or cmd == "lag" or cmd == "cpu" then
        ns:Perf()
    elseif cmd == "reveal" and arg == "debug" then
        ns.MapReveal:Debug()
    elseif cmd == "reveal" or cmd == "fog" then
        ns.MapReveal:Toggle()
        ns.Guide:UpdateToggles()
    elseif cmd == "flight" or cmd == "eta" then
        ns.FlightETA:Toggle()
        ns.Guide:UpdateToggles()
    elseif cmd == "skin" and arg == "debug" then
        ns.Skin:Debug()
    elseif cmd == "skin" or cmd == "reskin" then
        ns.Skin:Toggle()
        ns.Guide:UpdateToggles()
    elseif cmd == "minimap" or cmd == "minimapquests" then
        ns.MinimapQuests:Toggle()
        ns.Guide:UpdateToggles()
    elseif cmd == "maptarget" then
        ns.MapQuests:ToggleTarget()
        ns.Guide:UpdateToggles()
    elseif cmd == "camera" or cmd == "cam" or cmd == "snap" then
        ns.Camera:Toggle()
        ns.Guide:UpdateToggles()
    elseif cmd == "mark" or cmd == "marks" or cmd == "marker" or cmd == "markers" then
        ns.Markers:Command(arg)
    elseif cmd == "item" or cmd == "itembutton" then
        ns.QuestItem:Toggle()
    elseif cmd == "trainer" or cmd == "train" then
        if arg == "off" or arg == "on" or arg == "toggle" then ns.Trainer:Toggle() else ns.Trainer:GoTo() end
    elseif cmd == "scale" then
        local n = tonumber(arg)
        if n and n >= 0.5 and n <= 2 then
            ns.db.arrow.scale = n
            ns.Arrow:ApplyScale()
        else
            ns.Print("Usage: /cql scale 0.5 to 2 (now %.2f)", ns.db.arrow.scale)
        end
    elseif cmd == "auto" then
        ns:ToggleAutoQuests()
    elseif cmd == "routing" or cmd == "optimal" then
        ns:ToggleRoute()
        ns.Guide:UpdateToggles()
    elseif cmd == "autoskip" then
        ns:ToggleAutoSkip()
    elseif cmd == "repair" or cmd == "autorepair" then
        ns.Repair:Toggle()
    elseif cmd == "fastloot" then
        ns:ToggleFastLoot()
    elseif cmd == "highlight" then
        ns:ToggleHighlight()
    elseif (cmd == "dps" or cmd == "meter" or cmd == "damage") and arg == "debug" then
        ns.Meter:Debug()
    elseif cmd == "dps" or cmd == "meter" or cmd == "damage" then
        ns.Meter:Toggle()
    elseif cmd == "skulls" or cmd == "skull" then
        ns.QuestMobs:Toggle()
    elseif cmd == "farplates" or cmd == "range" then
        ns.QuestMobs:ToggleRange()
    elseif cmd == "find" then
        ns.Search:Open(arg)
    elseif cmd == "route" then
        if ns.manual then ns:ClearGoTo()
        elseif ns.Focus:Active() then ns.Focus:Clear()
        else ns.Print("The arrow is already following your route.") end
    elseif cmd == "focus" then
        ns.Focus:ToggleFocus()
    elseif cmd == "autowatch" or cmd == "autotrack" then
        ns.Focus:ToggleAutoWatch()
    elseif cmd == "track" then
        ns:ToggleAutoTrack()
    elseif cmd == "log" then
        ns.Progress:Print(tonumber(arg) or 10)
    elseif cmd == "here" then
        local map = C_Map.GetBestMapForUnit("player")
        local pos = map and C_Map.GetPlayerMapPosition(map, "player")
        if pos then
            local x, y = pos:GetXY()
            local info = C_Map.GetMapInfo(map)
            ns.Print("map=%d, x=%.1f, y=%.1f  (%s)", map, x * 100, y * 100, info and info.name or "?")
        else
            ns.Print("No position available here (instances hide your position).")
        end
    elseif cmd == "reset" then
        wipe(ns.char.skipped); wipe(ns.char.skippedQuests); wipe(ns.char.skipOrder); wipe(ns.char.reached)
        ns.Print("Skips cleared. Re-syncing.")
        ns:Refresh()
    else
        for _, line in ipairs(HELP) do ns.Print(line) end
    end
end
