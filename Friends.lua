-- CosmiksQL friends: add other people who have CosmiksQL (by character name on your realm, or from
-- your Battle.net friends on any realm), see where they are on your map and minimap, and click
-- one to have the arrow take you to them the fastest way, following them as they move.
--
-- Privacy: nothing about you is sent until a friend request has been accepted on both sides, and
-- your location is only shared while "Share my location" is on (off by default). In a dungeon
-- only its name is shared (the game hides positions there).
--
-- Messages go over hidden addon messages (Comm.lua's prefix): whispers to the character for
-- realm friends, Battle.net game data for Battle.net friends. Messages are short text:
--   REQ / ACC / DEC / DEL           friend request, accept, decline, remove
--   POS:map:x:y:level:class:zone    where I am (x, y 0-100)
--   INST:zone:level:class           I'm in a dungeon
--   HI / BYE                        online / stopped sharing
local _, ns = ...
local FR = { pos = {} }
ns.Friends = FR

local SHARE_EVERY = 5    -- seconds between location updates while moving
local KEEPALIVE = 30     -- at least this often even standing still
local STALE = 90         -- a friend's position is old after this many seconds
local IsSecret = function(v) return issecretvalue ~= nil and issecretvalue(v) or false end

local function DB()
    ns.db.friends = ns.db.friends or {}
    local db = ns.db.friends
    db.list = db.list or {}
    if db.share == nil then db.share = false end
    return db
end

------------------------------------------------------------------ who is who
-- A friend's key: "Name-Realm" for realm friends, "bnet:BattleTag" for Battle.net friends.
local function MyRealm()
    local r = GetNormalizedRealmName and GetNormalizedRealmName() or (GetRealmName and GetRealmName():gsub("%s", ""))
    return r or ""
end

function FR:Normalize(name)
    if type(name) ~= "string" or name == "" then return nil end
    name = name:gsub("%s", "")
    if not name:find("-", 1, true) then name = name .. "-" .. MyRealm() end
    local n, r = name:match("^([^-]+)-(.+)$")
    if not n then return nil end
    return n:sub(1, 1):upper() .. n:sub(2):lower() .. "-" .. r
end

-- Battle.net friends who are in WoW right now: { battleTag, gameAccountID, character, realm }.
function FR:BNetInWoW()
    local out = {}
    if not (C_BattleNet and C_BattleNet.GetFriendAccountInfo and BNGetNumFriends) then return out end
    local okN, n = pcall(BNGetNumFriends)
    for i = 1, (okN and type(n) == "number" and n or 0) do
        local okA, a = pcall(C_BattleNet.GetFriendAccountInfo, i)
        local g = okA and type(a) == "table" and a.gameAccountInfo
        if type(g) == "table" and g.isOnline and g.clientProgram == (BNET_CLIENT_WOW or "WoW") and g.gameAccountID then
            out[#out + 1] = { battleTag = a.battleTag, gameAccountID = g.gameAccountID, character = g.characterName, realm = g.realmName }
        end
    end
    return out
end

local function BNetByTag(tag)
    for _, b in ipairs(FR:BNetInWoW()) do if b.battleTag == tag then return b end end
end

local function BNetById(id)
    for _, b in ipairs(FR:BNetInWoW()) do if b.gameAccountID == id then return b end end
end

------------------------------------------------------------------ sending
-- "No player named X is currently playing." after whispering someone offline: hide those for
-- names we just messaged, so sharing never spams your chat.
local quiet = {}
local function Quiet(name) quiet[(name:match("^([^-]+)") or name):lower()] = GetTime() end

function FR:Send(key, text)
    local f = DB().list[key]
    if not f then return false end
    if f.battleTag then
        local b = BNetByTag(f.battleTag)
        if not b then return false end -- not in WoW right now: nothing to send
        local send = BNSendGameData or (C_BattleNet and C_BattleNet.SendGameData)
        if not send then return false end
        return pcall(send, b.gameAccountID, ns.Comm.PREFIX, text)
    end
    local send = (C_ChatInfo and C_ChatInfo.SendAddonMessage) or SendAddonMessage
    if not send then return false end
    Quiet(key)
    return pcall(send, ns.Comm.PREFIX, text, "WHISPER", key)
end

------------------------------------------------------------------ the list
function FR:Add(input)
    local db = DB()
    local key, rec
    local tag = type(input) == "string" and input:match("^bnet:(.+)$")
    if tag then
        key, rec = "bnet:" .. tag, { battleTag = tag }
        local b = BNetByTag(tag)
        if b then rec.label = (b.character or "?") .. " (" .. tag:gsub("#%d+$", "") .. ")" end
    else
        key = self:Normalize(input)
        if not key then ns.Print("Type a character name, e.g. /cql friend add Jack"); return end
        rec = {}
    end
    if db.list[key] and db.list[key].status == "friend" then ns.Print("%s is already a CosmiksQL friend.", self:Label(key)); return end
    rec.status = "sent"
    db.list[key] = rec
    self:Send(key, "REQ")
    ns.Print("Friend request sent to %s. They need CosmiksQL to see it.", self:Label(key))
    self:RefreshWindow()
end

function FR:Remove(key)
    local db = DB()
    if not db.list[key] then return end
    self:Send(key, "DEL")
    db.list[key] = nil
    self.pos[key] = nil
    if ns.manual and ns.manual.friend == key then ns:ClearGoTo() end
    self:RefreshWindow()
end

function FR:Label(key)
    local f = DB().list[key]
    if f and f.label then return f.label end
    if f and f.battleTag then return (f.battleTag:gsub("#%d+$", "")) end
    return (key:match("^([^-]+)") or key)
end

function FR:Accept(key)
    local f = DB().list[key]
    if not f then return end
    f.status = "friend"
    self:Send(key, "ACC")
    ns.Print("You and %s are now CosmiksQL friends.%s", self:Label(key),
        DB().share and "" or " Turn on \"Share my location\" in /cql friends to show them where you are.")
    if DB().share then self:Share(true) end
    self:HideRequest()
    self:RefreshWindow()
end

function FR:Decline(key)
    if DB().list[key] then self:Send(key, "DEC") end
    DB().list[key] = nil
    self:HideRequest()
    self:RefreshWindow()
end

------------------------------------------------------------------ receiving
function FR:OnMessage(text, key, label)
    if type(text) ~= "string" or IsSecret(text) or not key then return end
    local db = DB()
    local f = db.list[key]
    local cmd = text:match("^(%u+)")
    if cmd == "REQ" then
        if f and (f.status == "friend" or f.status == "sent") then
            -- Already friends, or we both asked: just be friends.
            f.status = "friend"
            self:Send(key, "ACC")
            self:RefreshWindow()
            return
        end
        db.list[key] = { status = "incoming", battleTag = key:match("^bnet:(.+)$"), label = label }
        self:ShowRequest(key)
        self:RefreshWindow()
    elseif not f then
        return -- only friends (and requests) are listened to
    elseif cmd == "ACC" then
        f.status = "friend"
        if label then f.label = label end
        ns.Print("%s accepted your CosmiksQL friend request.", self:Label(key))
        if db.share then self:Share(true) end
        self:RefreshWindow()
    elseif cmd == "DEC" then
        ns.Print("%s declined your CosmiksQL friend request.", self:Label(key))
        db.list[key] = nil
        self:RefreshWindow()
    elseif cmd == "DEL" then
        db.list[key] = nil
        self.pos[key] = nil
        self:RefreshWindow()
    elseif f.status ~= "friend" then
        return
    elseif cmd == "POS" then
        local map, x, y, level, class, zone = text:match("^POS:(%d+):([%d.]+):([%d.]+):(%d*):(%u*):?(.*)$")
        if map then
            self.pos[key] = { map = tonumber(map), x = tonumber(x), y = tonumber(y), level = tonumber(level), class = class,
                zone = zone ~= "" and zone or nil, at = GetTime() }
            self:FollowUpdate(key)
        end
    elseif cmd == "INST" then
        local zone, level, class = text:match("^INST:([^:]*):(%d*):(%u*)")
        self.pos[key] = { inside = zone or "a dungeon", level = tonumber(level), class = class, at = GetTime() }
    elseif cmd == "HI" then
        self.pos[key] = self.pos[key] or {}
        self.pos[key].at = GetTime()
        -- They came online: answer with where we are, if we share.
        if db.share then self:SendPosition(key) end
    elseif cmd == "BYE" then
        self.pos[key] = nil
    end
end

------------------------------------------------------------------ sharing
function FR:MyPosition()
    local level = UnitLevel("player") or 0
    local class = select(2, UnitClass("player")) or ""
    local inInstance = IsInInstance and IsInInstance()
    if inInstance then
        local zone = GetRealZoneText and GetRealZoneText() or ""
        return string.format("INST:%s:%d:%s", (zone or ""):gsub(":", ""), level, class)
    end
    local map = C_Map.GetBestMapForUnit("player")
    local pos = map and C_Map.GetPlayerMapPosition(map, "player")
    if not pos then return nil end
    local x, y = pos:GetXY()
    if not x or IsSecret(x) or (x == 0 and y == 0) then return nil end
    local info = C_Map.GetMapInfo and C_Map.GetMapInfo(map)
    local zone = info and info.name or ""
    return string.format("POS:%d:%.1f:%.1f:%d:%s:%s", map, x * 100, y * 100, level, class, zone:gsub(":", "")), map, x * 100, y * 100
end

function FR:SendPosition(key)
    local msg = self:MyPosition()
    if msg then self:Send(key, msg) end
end

-- Send where we are to every friend (who's online, for Battle.net friends).
function FR:Share(force)
    local db = DB()
    if not db.share then return end
    local msg, map, x, y = self:MyPosition()
    if not msg then return end
    local now = GetTime()
    local moved = not self.lastSent or self.lastSent.msg ~= msg
    if not force and not moved and now - (self.lastSent.at or 0) < KEEPALIVE then return end
    if not force and moved and self.lastSent and now - self.lastSent.at < SHARE_EVERY then return end
    self.lastSent = { msg = msg, at = now }
    for key, f in pairs(db.list) do
        if f.status == "friend" then self:Send(key, msg) end
    end
end

function FR:ToggleShare()
    local db = DB()
    db.share = not db.share
    if db.share then
        ns.Print("Sharing your location with your CosmiksQL friends: %s.", ns.OnOff(true))
        self:Share(true)
    else
        for key, f in pairs(db.list) do if f.status == "friend" then self:Send(key, "BYE") end end
        ns.Print("Sharing your location with your CosmiksQL friends: %s.", ns.OnOff(false))
    end
    self:RefreshWindow()
end

------------------------------------------------------------------ positions, the map and the arrow
-- Friends with a fresh position: { key, label, map, x, y, level, class, zone } (or inside = dungeon).
function FR:Known()
    local out, now = {}, GetTime()
    for key, p in pairs(self.pos) do
        local f = DB().list[key]
        if f and f.status == "friend" and p.at and now - p.at < STALE and (p.map or p.inside) then
            out[#out + 1] = { key = key, label = self:Label(key), map = p.map, x = p.x, y = p.y, level = p.level,
                class = p.class, zone = p.zone, inside = p.inside }
        end
    end
    table.sort(out, function(a, b) return a.label < b.label end)
    return out
end

-- Point the arrow at a friend; it follows them as their position updates.
function FR:GoTo(key)
    local p = self.pos[key]
    if not p or not p.map then
        if p and p.inside then ns.Print("%s is in %s, where the game hides positions.", self:Label(key), p.inside)
        else ns.Print("No location from %s yet (they need \"Share my location\" on).", self:Label(key)) end
        return
    end
    ns:GoTo(self:Label(key), "CosmiksQL friend", p.map, p.x, p.y)
    ns.manual.friend = key
end

-- A new position for the friend the arrow is following: move the target with them.
function FR:FollowUpdate(key)
    local m = ns.manual
    if not (m and m.friend == key) then return end
    local p = self.pos[key]
    if not (p and p.map) then return end
    m.map, m.x, m.y = p.map, p.x, p.y
    if ns.Travel then ns.Travel.cache = nil end
    ns.Arrow:SetStep(m)
end

------------------------------------------------------------------ the request pop-up
function FR:ShowRequest(key)
    local f = self.request
    if not f then
        f = ns.UI.Panel("CosmiksQLFriendRequest")
        f:SetSize(300, 86)
        f:SetPoint("TOP", UIParent, "TOP", 0, -180)
        f:SetFrameStrata("DIALOG")
        f.text = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        f.text:SetPoint("TOP", 0, -12)
        f.text:SetWidth(280)
        f.accept = ns.UI.Button(f, "Accept", 110, 22, function() FR:Accept(f.key) end)
        f.accept:SetPoint("BOTTOMLEFT", 30, 12)
        f.decline = ns.UI.Button(f, "Decline", 110, 22, function() FR:Decline(f.key) end)
        f.decline:SetPoint("BOTTOMRIGHT", -30, 12)
        self.request = f
    end
    f.key = key
    f.text:SetText(ns.UI.Green(self:Label(key)) .. " wants to be CosmiksQL friends.\nFriends can share where they are on the map.")
    f:Show()
    if PlaySound then PlaySound(SOUNDKIT and SOUNDKIT.IG_QUEST_LIST_SELECT or 875) end
end

function FR:HideRequest() if self.request then self.request:Hide() end end

------------------------------------------------------------------ the friends window
local ROWS, ROW_H = 8, 22

function FR:Window()
    if self.win then return self.win end
    local f = ns.UI.Panel("CosmiksQLFriends")
    f:SetSize(360, 130 + ROWS * ROW_H)
    f:SetPoint("CENTER", 0, 40)
    f:SetFrameStrata("DIALOG")
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    f.title:SetPoint("TOPLEFT", 12, -8)
    f.title:SetText(ns.UI.TITLE .. "  |cffaaaaaaFriends|r")
    ns.UI.Close(f, function() f:Hide() end)
    ns.UI.Divider(f, -26)
    f.share = ns.UI.Check(f, "Share my location with my CosmiksQL friends",
        "Off by default. While on, your zone and spot on the map go to your accepted CosmiksQL friends every few seconds (in a dungeon, only its name).",
        function() return DB().share end, function() FR:ToggleShare() end)
    f.share:SetPoint("TOPLEFT", 12, -34)
    f.share:SetWidth(330)
    f.rows = {}
    for i = 1, ROWS do
        local r = CreateFrame("Frame", nil, f)
        r:SetSize(336, ROW_H)
        r:SetPoint("TOPLEFT", 12, -58 - (i - 1) * ROW_H)
        r.name = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        r.name:SetPoint("LEFT", 0, 0)
        r.name:SetWidth(200)
        r.name:SetJustifyH("LEFT")
        r.go = ns.UI.Button(r, "Go", 56, 18, function() if r.key then FR:GoTo(r.key) end end, "Point the arrow at them; it follows them as they move.")
        r.go:SetPoint("RIGHT", -62, 0)
        r.remove = ns.UI.Button(r, "Remove", 56, 18, function() if r.key then FR:Remove(r.key) end end)
        r.remove:SetPoint("RIGHT", 0, 0)
        r:Hide()
        f.rows[i] = r
    end
    f.box = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
    f.box:SetSize(170, 20)
    f.box:SetPoint("BOTTOMLEFT", 18, 40)
    f.box:SetAutoFocus(false)
    f.box:SetScript("OnEnterPressed", function(self) FR:Add(self:GetText()); self:SetText(""); self:ClearFocus() end)
    f.box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    f.add = ns.UI.Button(f, "Add by name", 110, 20, function() FR:Add(f.box:GetText()); f.box:SetText("") end,
        "Add a character on your realm by name. They get a request if they have CosmiksQL.")
    f.add:SetPoint("LEFT", f.box, "RIGHT", 8, 0)
    f.bnet = ns.UI.Button(f, "Add a Battle.net friend", 200, 20, function() FR:ShowBNetList() end,
        "Pick from your Battle.net friends who are in WoW right now (any realm).")
    f.bnet:SetPoint("BOTTOMLEFT", 12, 12)
    f.hint = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    f.hint:SetPoint("TOPLEFT", 12, -58)
    f.hint:SetWidth(336)
    f.hint:SetJustifyH("LEFT")
    if UISpecialFrames then table.insert(UISpecialFrames, "CosmiksQLFriends") end
    f:Hide()
    self.win = f
    return f
end

function FR:RefreshWindow()
    local f = self.win
    if not (f and f:IsShown()) then return end
    f.share:Update()
    local keys = {}
    for key in pairs(DB().list) do keys[#keys + 1] = key end
    table.sort(keys, function(a, b) return self:Label(a) < self:Label(b) end)
    local now = GetTime()
    for i, r in ipairs(f.rows) do
        local key = keys[i]
        r.key = key
        if key then
            local rec, p = DB().list[key], self.pos[key]
            local state
            if rec.status == "sent" then state = "|cff888888request sent|r"
            elseif rec.status == "incoming" then state = "|cffffd200wants to be friends|r"
            elseif p and p.at and now - p.at < STALE then
                state = p.inside and ("|cff3fe066in " .. p.inside .. "|r") or ("|cff3fe066" .. (p.zone or "online") .. "|r")
                if p.level then state = state .. " |cff888888(" .. p.level .. ")|r" end
            else state = "|cff888888offline or not sharing|r" end
            r.name:SetText("|cffffffff" .. self:Label(key) .. "|r  " .. state)
            if rec.status == "friend" then r.go:Show() else r.go:Hide() end
            r:Show()
        else
            r:Hide()
        end
    end
    f.hint:SetText(#keys == 0 and "No CosmiksQL friends yet. Add someone by name (same realm) or from your Battle.net friends (any realm). They need CosmiksQL too." or "")
end

function FR:ShowBNetList()
    local list = self:BNetInWoW()
    if #list == 0 then ns.Print("None of your Battle.net friends are in WoW right now."); return end
    local f = self.bnetList
    if not f then
        f = ns.UI.Panel("CosmiksQLBNetPick")
        f:SetSize(260, 40)
        f:SetFrameStrata("DIALOG")
        f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        f.title:SetPoint("TOPLEFT", 10, -8)
        f.title:SetText(ns.UI.Green("Battle.net friends in WoW"))
        ns.UI.Close(f, function() f:Hide() end)
        f.buttons = {}
        self.bnetList = f
    end
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", self:Window(), "TOPRIGHT", 6, 0)
    for i, b in ipairs(list) do
        local btn = f.buttons[i]
        if not btn then
            btn = ns.UI.Button(f, "", 240, 20, nil)
            btn:SetPoint("TOPLEFT", 10, -28 - (i - 1) * 24)
            f.buttons[i] = btn
        end
        btn:SetText((b.character or "?") .. (b.realm and (" - " .. b.realm) or "") .. "  |cff888888" .. (b.battleTag or ""):gsub("#%d+$", "") .. "|r")
        btn:SetScript("OnClick", function() FR:Add("bnet:" .. b.battleTag); f:Hide() end)
        btn:Show()
    end
    for i = #list + 1, #f.buttons do f.buttons[i]:Hide() end
    f:SetHeight(36 + #list * 24)
    f:Show()
end

function FR:Toggle()
    local f = self:Window()
    if f:IsShown() then f:Hide() else f:Show(); self:RefreshWindow() end
end

------------------------------------------------------------------ start
function FR:Enable()
    DB()
    local f = CreateFrame("Frame")
    pcall(f.RegisterEvent, f, "CHAT_MSG_ADDON")
    pcall(f.RegisterEvent, f, "BN_CHAT_MSG_ADDON")
    pcall(f.RegisterEvent, f, "PLAYER_ENTERING_WORLD")
    pcall(f.RegisterEvent, f, "ZONE_CHANGED_NEW_AREA")
    f:SetScript("OnEvent", function(_, event, prefix, text, channel, sender)
        if event == "PLAYER_ENTERING_WORLD" or event == "ZONE_CHANGED_NEW_AREA" then
            if event == "PLAYER_ENTERING_WORLD" then
                for key, rec in pairs(DB().list) do if rec.status == "friend" then FR:Send(key, "HI") end end
            end
            FR:Share(true)
            return
        end
        if IsSecret(prefix) or prefix ~= ns.Comm.PREFIX then return end
        if event == "BN_CHAT_MSG_ADDON" then
            local b = BNetById(sender)
            if b and b.battleTag then FR:OnMessage(text, "bnet:" .. b.battleTag, (b.character or "?") .. " (" .. b.battleTag:gsub("#%d+$", "") .. ")") end
        elseif channel == "WHISPER" and type(sender) == "string" and not IsSecret(sender) then
            FR:OnMessage(text, FR:Normalize(sender))
        end
    end)
    -- Hide "No player named X is currently playing" right after we messaged X.
    if ChatFrame_AddMessageEventFilter and ERR_CHAT_PLAYER_NOT_FOUND_S then
        local pattern = ERR_CHAT_PLAYER_NOT_FOUND_S:gsub("%%s", "(.+)")
        ChatFrame_AddMessageEventFilter("CHAT_MSG_SYSTEM", function(_, _, msg)
            local who = type(msg) == "string" and not IsSecret(msg) and msg:match(pattern)
            if who and quiet[who:lower()] and GetTime() - quiet[who:lower()] < 3 then return true end
        end)
    end
    local elapsed, sinceRefresh = 0, 0
    f:SetScript("OnUpdate", function(_, dt)
        elapsed, sinceRefresh = elapsed + dt, sinceRefresh + dt
        if elapsed >= 1 then elapsed = 0; FR:Share(false) end
        if sinceRefresh >= 5 then sinceRefresh = 0; FR:RefreshWindow() end
    end)
end
