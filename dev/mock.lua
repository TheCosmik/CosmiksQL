-- Minimal WoW API mock for exercising CosmiksQL outside the game.
math.atan2 = function(y, x) return math.atan(y, x) end
function wipe(t) for k in pairs(t) do t[k] = nil end return t end
function tostring2(v) return tostring(v) end

WOW_PROJECT_CAMELOT, WOW_PROJECT_ID = 18, 18 -- the tests run as WoW Forever
PRINTED = {}
DEFAULT_CHAT_FRAME = { AddMessage = function(_, m) PRINTED[#PRINTED + 1] = m end }
UIParent = {}
SOUNDKIT = { IG_QUEST_LIST_SELECT = 1 }
function PlaySound() end
function GameTooltip_Hide() end
GameTooltip = setmetatable({}, { __index = function() return function() end end })

local function newObj()
    local o = { shown = true, scripts = {}, text = "" }
    return setmetatable(o, { __index = function(t, k)
        if k == "SetScript" then return function(self, n, fn) self.scripts[n] = fn end end
        if k == "Show" then return function(self) self.shown = true end end
        if k == "Hide" then return function(self) self.shown = false end end
        if k == "IsShown" then return function(self) return self.shown end end
        if k == "IsVisible" then return function(self) return self.shown end end
        if k == "SetTexture" then return function(self, t) self.texture = t end end
        if k == "SetAlpha" then return function(self, a) self.alpha = a end end
        if k == "SetText" then return function(self, s) self.text = s end end
        if k == "GetText" then return function(self) return rawget(self, "text") end end
        if k == "SetFormattedText" then return function(self, f, ...) self.text = string.format(f, ...) end end
        if k == "GetStringHeight" then return function() return 12 end end
        if k == "SetRotation" then return function(self, r) self.rot = r end end
        if k == "GetPoint" then return function() return "CENTER", nil, "CENTER", 0, 0 end end
        if k == "CreateTexture" or k == "CreateFontString" then return function() return newObj() end end
        if k == "SetAttribute" then return function(self, a, v)
            if COMBAT then error("SetAttribute on a secure frame in combat") end
            rawset(self, "attrs", rawget(self, "attrs") or {}); self.attrs[a] = v
        end end
        if k == "GetAttribute" then return function(self, a) return (rawget(self, "attrs") or {})[a] end end
        return function() end
    end })
end
FRAMES = {}
function CreateFrame(_, name)
    local o = newObj()
    o.events = {}
    o.RegisterEvent = function(self, e)
        self.events[e] = true
        if not rawget(self, "listed") then self.listed = true; FRAMES[#FRAMES + 1] = self end
    end
    o.UnregisterEvent = function(self, e) self.events[e] = nil end
    if name then _G[name] = o end
    return o
end
function Fire(event, ...)
    for _, f in ipairs(FRAMES) do
        if f.events[event] and f.scripts.OnEvent then f.scripts.OnEvent(f, event, ...) end
    end
end

TIMERS = {}
C_Timer = { After = function(_, fn) TIMERS[#TIMERS + 1] = fn end }
function RunTimers() local t = TIMERS; TIMERS = {}; for _, fn in ipairs(t) do fn() end end

NOW = 100
function GetTime() return NOW end
LEVEL = 1
function UnitLevel() return LEVEL end
function UnitXP() return 50 end
function UnitXPMax() return 400 end
function UnitFactionGroup() return "Alliance" end
RACE = "Human"
function UnitRace() return RACE, RACE end
function IsShiftKeyDown() return false end

-- Quest log: list of { id, title, complete }
LOG = {}
COMPLETED = {}
function GetNumQuestLogEntries() return #LOG + 1 end
function GetQuestLogTitle(i)
    if i == 1 then return "Elwynn Forest", 0, nil, true, false end
    local q = LOG[i - 1]
    return q.title, 5, nil, false, false, q.complete and 1 or nil, nil, q.id
end
-- A LOG entry may list its own objective lines: objs = { { "Wolf Pelt: 2/5", done }, ... }
function GetNumQuestLeaderBoards(i) local q = LOG[i - 1]; return q and (q.objs and #q.objs or 1) or 0 end
function GetQuestLogLeaderBoard(j, i)
    local q = LOG[i - 1]
    if q.objs then return q.objs[j][1], "item", q.objs[j][2] end
    return "Thing: " .. (q.complete and "10/10" or "3/10"), "monster", q.complete
end
function ExpandQuestHeader() end
function CollapseQuestHeader() end
C_QuestLog = { IsQuestFlaggedCompleted = function(id) return COMPLETED[id] or false end }

-- Maps: Elwynn 1429 is 3000x3000 yards. World x points north, world y points west.
PLAYER = { x = 0.48, y = 0.43 }
FACING = 0
-- Continent per map: Kalimdor maps are 1, everything else 0 (Eastern Kingdoms).
KALIMDOR = { [1413] = true, [1438] = true, [1439] = true, [1440] = true, [1444] = true, [1445] = true, [1457] = true }
PLAYER_MAP = 1429
-- Each map sits at its own offset (yards) so distances between zones mean something.
MAPOFF = { [1453] = { 0, 0 }, [1434] = { -6000, 0 }, [1437] = { 12000, 4000 },
           [1438] = { 6000, 8000 }, [1457] = { 6000, 9000 }, [1439] = { 2000, 2000 }, [1445] = { -20000, -6000 }, [1413] = { -16000, -4000 },
           [1455] = { 9000, 2000 }, [1424] = { 16000, 0 }, [1444] = { -12000, 6000 } }
local function world(map, v)
    local o = MAPOFF[map] or { 0, 0 }
    return KALIMDOR[map] and 1 or 0, { x = 1000 - v.y * 3000 + o[1], y = 500 - v.x * 3000 + o[2] }
end
function CreateVector2D(x, y) return { x = x, y = y, GetXY = function(s) return s.x, s.y end } end
C_Map = {
    GetBestMapForUnit = function() return PLAYER_MAP end,
    GetPlayerMapPosition = function() return CreateVector2D(PLAYER.x, PLAYER.y) end,
    GetWorldPosFromMapPos = world,
    GetMapInfo = function(map) return { name = ({ [1453] = "Stormwind City", [1455] = "Ironforge", [1457] = "Darnassus", [1433] = "Redridge Mountains", [1432] = "Loch Modan" })[map] or "Elwynn Forest" } end,
}
function GetPlayerFacing() return FACING end

-- Quest dialogs
GOSSIP_AVAILABLE, GOSSIP_ACTIVE = {}, {}
SELECTED = {}
C_GossipInfo = {
    GetAvailableQuests = function() return GOSSIP_AVAILABLE end,
    GetActiveQuests = function() return GOSSIP_ACTIVE end,
    SelectAvailableQuest = function(id) SELECTED[#SELECTED + 1] = "avail:" .. id end,
    SelectActiveQuest = function(id) SELECTED[#SELECTED + 1] = "active:" .. id end,
}
DIALOG_QUEST = 0
function GetQuestID() return DIALOG_QUEST end
function AcceptQuest() SELECTED[#SELECTED + 1] = "accept:" .. DIALOG_QUEST end
function IsQuestCompletable() return true end
function CompleteQuest() SELECTED[#SELECTED + 1] = "complete:" .. DIALOG_QUEST end
CHOICES = 0
function GetNumQuestChoices() return CHOICES end
function GetQuestReward(i) SELECTED[#SELECTED + 1] = "reward:" .. tostring(i) end
function GetNumActiveQuests() return 0 end
function GetNumAvailableQuests() return 0 end
SlashCmdList = {}

-- Looting
LOOT, LOOTED, AUTOLOOT, LOOTFRAME_SHOWN = {}, {}, true, 0
-- Nameplates: PLATES[unit] = plate frame, GUIDS[unit] = that unit's GUID.
PLATES, GUIDS = {}, {}
C_NamePlate = { GetNamePlateForUnit = function(unit) return PLATES[unit] end }
function UnitGUID(unit) return GUIDS[unit] end
NAMES = {}
function UnitName(unit) return NAMES[unit] end
function SetPortraitTexture() end
COMBAT = false
function InCombatLockdown() return COMBAT end
function UnitExists(unit) return GUIDS[unit] ~= nil end
-- CVars as strings, like the game. nameplateMaxDistance is clamped to CVAR_MAX_PLATES.
CVARS = { nameplateMaxDistance = "20", autoQuestWatch = "1" }
CVAR_MAX_PLATES = 41
function GetCVar(name) return CVARS[name] end
function SetCVar(name, v)
    if name == "nameplateMaxDistance" then v = math.min(tonumber(v), CVAR_MAX_PLATES) end
    CVARS[name] = tostring(v)
end
function GetCVarBool(name) if name == "autoLootDefault" then return AUTOLOOT end return false end
function IsModifiedClick() return false end
function GetNumLootItems() return #LOOT end
function GetLootSlotInfo(i) local s = LOOT[i]; return nil, s and s.name, 1, nil, 1, s and s.locked end
function LootSlot(i) -- a "stuck" item stays (bags full)
    local s = LOOT[i]
    if s and not s.stuck then table.remove(LOOT, i); LOOTED[#LOOTED + 1] = s.name end
end
LootFrame = { registered = { LOOT_OPENED = true } }
function LootFrame:IsEventRegistered(e) return self.registered[e] end
function LootFrame:UnregisterEvent(e) self.registered[e] = nil end
function LootFrame:GetScript(name)
    if name == "OnEvent" then return function() LOOTFRAME_SHOWN = LOOTFRAME_SHOWN + 1 end end
end
-- Quest tracker (right side of the screen): a frame whose child blocks hold font strings.
unpack = unpack or table.unpack
function FS(text)
    return {
        text = text, color = { 1, 0.82, 0 },
        GetObjectType = function() return "FontString" end,
        IsVisible = function() return true end,
        GetText = function(s) return s.text end,
        SetTextColor = function(s, r, g, b) s.color = { r, g, b } end,
        GetTextColor = function(s) return s.color[1], s.color[2], s.color[3] end,
    }
end
TRACKER_LINES = {}
-- Classic Era quest watches (by quest log index; LOG entry i is index i + 1 after the header).
WATCHED, WATCH_CALLS = {}, {}
function GetQuestLogIndexByID(id) for i, q in ipairs(LOG) do if q.id == id then return i + 1 end end return 0 end
function IsQuestWatched(index) return WATCHED[index] or false end
function AddQuestWatch(index) WATCHED[index] = true; WATCH_CALLS[#WATCH_CALLS + 1] = index end
function RemoveQuestWatch(index) WATCHED[index] = nil end
ObjectiveTrackerFrame = {
    IsVisible = function() return true end,
    GetRegions = function() end,
    GetChildren = function()
        local blocks = {}
        for _, fs in ipairs(TRACKER_LINES) do
            blocks[#blocks + 1] = { GetRegions = function() return fs end, GetChildren = function() end }
        end
        return unpack(blocks)
    end,
}
-- Flight map
TAXI = {} -- list of { name, type }
function NumTaxiNodes() return #TAXI end
function TaxiNodeName(i) return TAXI[i][1] end
function TaxiNodeGetType(i) return TAXI[i][2] end
time = (os and os.time) or function() return 0 end
date = (os and os.date) or function() return "" end
-- Vendors: MERCHANT_REPAIR = can this vendor repair, REPAIR_COST in copper, MONEY = your gold.
MERCHANT_REPAIR, REPAIR_COST, MONEY, REPAIRED, SHIFT = false, 0, 0, 0, false
function CanMerchantRepair() return MERCHANT_REPAIR end
function GetRepairAllCost() return REPAIR_COST, REPAIR_COST > 0 end
function GetMoney() return MONEY end
function RepairAllItems() REPAIRED = REPAIRED + 1; MONEY = MONEY - REPAIR_COST; REPAIR_COST = 0 end
function IsShiftKeyDown() return SHIFT end
-- The frame under the mouse (GetMouseFoci, modern clients).
MOUSE = nil
function GetMouseFoci() return { MOUSE } end
-- Combat log: CLEU = the current event's payload (CombatLogGetCurrentEventInfo).
CLEU = {}
function CombatLogGetCurrentEventInfo() return unpack(CLEU) end
function UnitAffectingCombat() return COMBAT end

-- Class, death and XP (Corpse.lua, Trainer.lua, XP.lua)
CLASS = "MAGE"
function UnitClass() return "Mage", CLASS end
GHOST = false
function UnitIsGhost() return GHOST end
CORPSE = nil -- { map, x, y } (0-1)
C_DeathInfo = { GetCorpseMapPosition = function(map)
    if CORPSE and CORPSE[1] == map then return CreateVector2D(CORPSE[2], CORPSE[3]) end
end }
RESTED = nil
function GetXPExhaustion() return RESTED end
function GetMaxPlayerLevel() return 60 end

-- Bags and items (Repair.lua, QuestItem.lua). BAGS[bag][slot] = { id, quality, count, price, link }
BAGS = {}
SOLD = {}
ITEMS = {} -- [id] = { name, price, spell, icon }
C_Container = {
    GetContainerNumSlots = function(bag) return BAGS[bag] and 16 or 0 end,
    GetContainerItemInfo = function(bag, slot)
        local i = BAGS[bag] and BAGS[bag][slot]
        if not i then return nil end
        return { quality = i.quality, hyperlink = "item:" .. i.id, stackCount = i.count or 1, itemID = i.id }
    end,
    UseContainerItem = function(bag, slot)
        local i = BAGS[bag] and BAGS[bag][slot]
        if i then SOLD[#SOLD + 1] = i.id; MONEY = MONEY + (ITEMS[i.id] and ITEMS[i.id].price or 0) * (i.count or 1); BAGS[bag][slot] = nil end
    end,
}
local function ItemId(x) return type(x) == "number" and x or tonumber(tostring(x):match("item:(%d+)")) end
function GetItemInfo(x)
    local it = ITEMS[ItemId(x)]
    if not it then return nil end
    return it.name, "item:" .. ItemId(x), 1, 1, 1, "", "", 1, "", it.icon, it.price or 0
end
function GetItemCount(id)
    local n = 0
    for _, bag in pairs(BAGS) do for _, i in pairs(bag) do if i.id == id then n = n + (i.count or 1) end end end
    return n
end
function GetItemSpell(id) return ITEMS[id] and ITEMS[id].spell end
function GetItemIcon(id) return ITEMS[id] and ITEMS[id].icon end
function GetItemCooldown() return 0, 0, 1 end

-- Groups and players (Markers.lua)
IN_GROUP = false
function IsInGroup() return IN_GROUP end
function UnitIsPlayer(unit) local g = GUIDS[unit]; return g ~= nil and g:find("^Player") ~= nil end

-- Camera views (Camera.lua)
WorldFrame = { name = "WorldFrame" }
VIEWS = { saved = {}, set = {} }
function SaveView(i) VIEWS.saved[#VIEWS.saved + 1] = i end
function SetView(i) VIEWS.set[#VIEWS.set + 1] = i end
RIGHT_DOWN = false
function IsMouseButtonDown(b) return b == "RightButton" and RIGHT_DOWN end
CVARS.cameraViewBlendStyle = "1"

-- World map (MapQuests.lua)
MAP_SHOWN, MAP_ID = false, 1429
WORLDMAP_CANVAS = CreateFrame("Frame")
WORLDMAP_CANVAS.GetWidth = function() return 1000 end
WORLDMAP_CANVAS.GetHeight = function() return 660 end
WorldMapFrame = CreateFrame("Frame")
WorldMapFrame.GetCanvas = function() return WORLDMAP_CANVAS end
WorldMapFrame.GetMapID = function() return MAP_ID end
WorldMapFrame.GetCanvasScale = function() return 1 end
WorldMapFrame.IsShown = function() return MAP_SHOWN end
WorldMapFrame.OnMapChanged = function() end
HOOKS = {}
function hooksecurefunc(t, name, fn)
    if type(t) == "string" then t, name, fn = _G, t, name end
    HOOKS[#HOOKS + 1] = { t, name, fn }
    local orig = rawget(t, name) or t[name]
    rawset(t, name, function(...) local r = orig and orig(...); fn(...); return r end)
end
Enum = Enum or {}
Enum.UIMapType = { Cosmic = 0, World = 1, Continent = 2, Zone = 3, Dungeon = 4, Micro = 5, Orphan = 6 }
-- Eastern Kingdoms (1415) holds Elwynn (1429) and Stormwind (1453) at these spots.
MAP_RECTS = { ["1429>1415"] = { 0.40, 0.50, 0.70, 0.80 }, ["1453>1415"] = { 0.38, 0.42, 0.66, 0.70 } }
C_Map.GetMapRectOnMap = function(src, view) local r = MAP_RECTS[src .. ">" .. view]; if r then return r[1], r[2], r[3], r[4] end end
C_Map.GetMapChildrenInfo = function(map) if map == 1415 then return { { mapID = 1429 }, { mapID = 1453 } } end return {} end
local baseInfo = C_Map.GetMapInfo
C_Map.GetMapInfo = function(map)
    if map == 1415 then return { name = "Eastern Kingdoms", mapType = 2 } end
    local i = baseInfo(map); i.mapType = 3; return i
end

-- Minimap (MinimapQuests.lua)
MINIMAP_ZOOM = 0
Minimap = CreateFrame("Frame")
Minimap.GetZoom = function() return MINIMAP_ZOOM end
Minimap.GetWidth = function() return 140 end
function IsIndoors() return false end

-- Action slots and cooldowns (Cooldowns.lua). ACTIONS[slot] = { kind, id, icon }; ACTION_CD[slot] = { start, duration }
ACTIONS, ACTION_CD = {}, {}
function HasAction(slot) return ACTIONS[slot] ~= nil end
function GetActionInfo(slot) local a = ACTIONS[slot]; if a then return a[1], a[2] end end
function GetActionTexture(slot) local a = ACTIONS[slot]; return a and a[3] end
function GetActionCooldown(slot) local c = ACTION_CD[slot]; if c then return c[1], c[2], 1 end return 0, 0, 1 end
function UseAction(slot) end
SPELL_FAILED_NOT_READY = "Spell is not ready yet."
BASECD = {} -- [spellID] = milliseconds (GetSpellBaseCooldown)
function GetSpellBaseCooldown(id) return BASECD[id] or 0, 1500 end
PET_ACTIONS = {} -- [index] = { name, texture, spellID }
function GetPetActionInfo(i) local a = PET_ACTIONS[i]; if a then return a[1], a[2], false, false, false, false, a[3] end end
function CastPetAction(i) end

-- Map exploration (MapReveal.lua): EXPLORED[map] = { { offsetX, offsetY }, ... }
EXPLORED = {}
C_MapExplorationInfo = { GetExploredMapTextures = function(map)
    local out = {}
    for _, e in ipairs(EXPLORED[map] or {}) do out[#out + 1] = { offsetX = e[1], offsetY = e[2], fileDataIDs = { e[3] } } end
    return out
end }
C_Map.GetMapArtLayers = function() return { { layerWidth = 1002, layerHeight = 668 } } end
-- Flights (FlightETA.lua)
ONTAXI = false
function UnitOnTaxi() return ONTAXI end
function TakeTaxiNode(i) end
-- Unit frames (Skin.lua)
function UnitPowerType() return 0, "MANA" end
PowerBarColor = { MANA = { r = 0, g = 0, b = 1 } }
function UnitFrameManaBar_UpdateType() end
-- Addon messages (Comm.lua): a whisper to yourself comes straight back.
SENT_ADDON = {}
C_ChatInfo = {
    RegisterAddonMessagePrefix = function() return true end,
    SendAddonMessage = function(prefix, text, channel, target)
        SENT_ADDON[#SENT_ADDON + 1] = { prefix, text, channel, target }
        local toSelf = channel == "WHISPER" and NAMES.player and type(target) == "string" and target:match("^[^-]+") == NAMES.player
        if toSelf or channel == "CHANNEL" then C_Timer.After(0, function() Fire("CHAT_MSG_ADDON", prefix, text, channel, channel == "WHISPER" and target or "Cosmik") end) end
        return 0
    end,
}
function IsInGuild() return false end
function IsInInstance() return false, "none" end
JOINED = {}
function JoinTemporaryChannel(name) JOINED[name] = 5 end
function GetChannelName(name) return JOINED[name] or 0 end
function LeaveChannelByName(name) JOINED[name] = nil end
-- Friends (Friends.lua)
function GetNormalizedRealmName() return "Forever" end
BNET = {} -- { battleTag, gameAccountID, character, realm }
function BNGetNumFriends() return #BNET end
C_BattleNet = { GetFriendAccountInfo = function(i)
    local b = BNET[i]
    if b then return { battleTag = b[1], gameAccountInfo = { isOnline = true, clientProgram = "WoW", gameAccountID = b[2], characterName = b[3], realmName = b[4] } } end
end }
BNET_CLIENT_WOW = "WoW"
BN_SENT = {}
function BNSendGameData(id, prefix, text) BN_SENT[#BN_SENT + 1] = { id, prefix, text } end
CHAT_FILTERS = {}
function ChatFrame_AddMessageEventFilter(event, fn) CHAT_FILTERS[event] = fn end
ERR_CHAT_PLAYER_NOT_FOUND_S = "No player named '%s' is currently playing."
function GetRealZoneText() return "The Deadmines" end
-- Classic auction house (AuctionHouse.lua). AUCTIONS = { { itemID, count, buyout }, ... }
AUCTIONS, AH_QUERIES = {}, {}
function GetRealmName() return "Forever" end
function CanSendAuctionQuery() return true, true end
function QueryAuctionItems(...) AH_QUERIES[#AH_QUERIES + 1] = { ... }; C_Timer.After(0, function() Fire("AUCTION_ITEM_LIST_UPDATE") end) end
function GetNumAuctionItems() return #AUCTIONS end
function GetAuctionItemInfo(_, i)
    local a = AUCTIONS[i]
    if a then return "Item " .. a[1], 1, a[2], 1, true, 1, "", 1, 1, a[3], 0, nil, nil, "Seller", nil, 0, a[1] end
end
SELLITEM = nil -- { name, count, itemID }
function GetAuctionSellItemInfo() if SELLITEM then return SELLITEM[1], 1, SELLITEM[2], 1, true, 0, 0, 1, 1, SELLITEM[3] end end
MONEY_SET = {}
function MoneyInputFrame_SetCopper(frame, c) MONEY_SET[frame] = c end
StartPrice, BuyoutPrice = CreateFrame("Frame"), CreateFrame("Frame")
AuctionFrame = CreateFrame("Frame")
-- Abandoning quests (Cleanup.lua), legacy quest log
SELECTED_LOG, ABANDONED = nil, {}
function SelectQuestLogEntry(i) SELECTED_LOG = i end
function SetAbandonQuest() end
function AbandonQuest()
    local q = SELECTED_LOG and LOG[SELECTED_LOG - 1]
    if q then ABANDONED[#ABANDONED + 1] = q.id; table.remove(LOG, SELECTED_LOG - 1) end
end
