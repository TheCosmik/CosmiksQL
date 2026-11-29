-- Addon messages: the hidden channel CosmiksQL will use to talk to other CosmiksQL users (the
-- friends list and location sharing to come). For now: /cql comm test, which checks what this
-- client allows by sending invisible test messages to yourself (and your party and guild channels
-- if you're in one), then saves what came back in CosmiksQLDB.commDebug.
-- Nothing here shows in chat for anyone; only CosmiksQL reads these messages.
local _, ns = ...
local C = { received = {} }
ns.Comm = C

C.PREFIX = "CosmiksQL"
local IsSecret = function(v) return issecretvalue ~= nil and issecretvalue(v) or false end

local function Register()
    if C.registered ~= nil then return C.registered end
    local reg = (C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix) or RegisterAddonMessagePrefix
    if not reg then C.registered = false; return false end
    local ok, res = pcall(reg, C.PREFIX)
    C.registered = ok and res ~= false
    C.registerResult = ok and tostring(res) or ("error: " .. tostring(res))
    return C.registered
end

local function Send(text, channel, target)
    local send = (C_ChatInfo and C_ChatInfo.SendAddonMessage) or SendAddonMessage
    if not send then return "no SendAddonMessage" end
    local ok, res = pcall(send, C.PREFIX, text, channel, target)
    if not ok then return "error: " .. tostring(res) end
    return "sent (" .. tostring(res) .. ")"
end

function C:OnMessage(prefix, text, channel, sender)
    if IsSecret(prefix) or prefix ~= C.PREFIX then return end
    local entry = { text = IsSecret(text) and "<hidden>" or tostring(text), channel = IsSecret(channel) and "<hidden>" or tostring(channel),
        sender = IsSecret(sender) and "<hidden>" or tostring(sender), at = GetTime() }
    table.insert(self.received, entry)
    while #self.received > 20 do table.remove(self.received, 1) end
end

function C:Test()
    local out = {}
    local function Add(fmt, ...) out[#out + 1] = string.format(fmt, ...) end
    local inInstance, kind = IsInInstance and IsInInstance()
    Add("in combat: %s, in an instance: %s (%s)", tostring(InCombatLockdown()), tostring(inInstance), tostring(kind))
    Add("prefix registered: %s (%s)", tostring(Register()), tostring(self.registerResult))
    local stamp = string.format("%.1f", GetTime())
    local me = UnitName("player")
    if type(me) == "string" and not IsSecret(me) then
        Add("whisper to yourself: %s", Send("test:" .. stamp, "WHISPER", me))
    end
    if IsInGroup and IsInGroup() then Add("party: %s", Send("test:" .. stamp, "PARTY")) end
    if IsInGuild and IsInGuild() then Add("guild: %s", Send("test:" .. stamp, "GUILD")) end
    -- Battle.net: only check the functions exist and count friends in WoW; nothing is sent to them.
    local bnSend = BNSendGameData ~= nil or (C_BattleNet and C_BattleNet.SendGameData ~= nil)
    local inWoW = 0
    if C_BattleNet and C_BattleNet.GetFriendAccountInfo and BNGetNumFriends then
        local okN, n = pcall(BNGetNumFriends)
        for i = 1, (okN and type(n) == "number" and n or 0) do
            local okA, a = pcall(C_BattleNet.GetFriendAccountInfo, i)
            local g = okA and type(a) == "table" and a.gameAccountInfo
            if type(g) == "table" and g.isOnline and g.clientProgram == (BNET_CLIENT_WOW or "WoW") then inWoW = inWoW + 1 end
        end
    end
    Add("Battle.net game data: %s, Battle.net friends online in WoW: %d", bnSend and "available" or "not available", inWoW)
    -- A hidden channel: you normally receive your own channel messages, so this tests sending and
    -- receiving without anyone else. Joined for the test and left again afterwards.
    local CHANNEL = "CosmiksQLnet"
    local eventsBefore = C.allEvents or 0
    if JoinTemporaryChannel and GetChannelName then
        pcall(JoinTemporaryChannel, CHANNEL)
        if ChatFrame_RemoveChannel and DEFAULT_CHAT_FRAME then pcall(ChatFrame_RemoveChannel, DEFAULT_CHAT_FRAME, CHANNEL) end
        C_Timer.After(1.5, function()
            local okI, id = pcall(GetChannelName, CHANNEL)
            if okI and type(id) == "number" and id > 0 then
                Add("hidden channel %d: %s", id, Send("test:" .. stamp, "CHANNEL", id))
            else
                Add("hidden channel: couldn't join (%s)", tostring(id))
            end
        end)
    else
        Add("hidden channel: this client can't join channels from addons")
    end
    ns.Print("Addon message test sent; checking what came back in 5 seconds...")
    C_Timer.After(5, function()
        if LeaveChannelByName then pcall(LeaveChannelByName, CHANNEL) end
        local prefixes = {}
        for p, n in pairs(C.prefixes or {}) do if #prefixes < 6 then prefixes[#prefixes + 1] = p .. " x" .. n end end
        Add("addon messages arriving from any addon: %d during the test, %d since login (%s)%s", (C.allEvents or 0) - eventsBefore,
            C.allEvents or 0, #prefixes > 0 and table.concat(prefixes, ", ") or "none",
            (C.hiddenPrefixes or 0) > 0 and (", " .. C.hiddenPrefixes .. " with hidden prefixes") or "")
        local got = 0
        for _, r in ipairs(C.received) do
            if r.text == "test:" .. stamp or r.text == "<hidden>" then
                got = got + 1
                Add("received on %s from %s: %s", r.channel, r.sender, r.text)
            end
        end
        if got == 0 then Add("received: nothing came back") end
        ns.db.commDebug = out
        for _, l in ipairs(out) do ns.Print("%s", l) end
        ns.Print("Saved. Type /reload so it's written to your settings file.")
    end)
end

function C:Enable()
    Register()
    local f = CreateFrame("Frame")
    pcall(f.RegisterEvent, f, "CHAT_MSG_ADDON")
    pcall(f.RegisterEvent, f, "BN_CHAT_MSG_ADDON")
    f:SetScript("OnEvent", function(_, event, prefix, text, channel, sender)
        -- Every addon message that arrives, from any addon: shows whether they reach addons at all.
        C.allEvents = (C.allEvents or 0) + 1
        if type(prefix) == "string" and not IsSecret(prefix) then
            C.prefixes = C.prefixes or {}
            C.prefixes[prefix] = (C.prefixes[prefix] or 0) + 1
        else
            C.hiddenPrefixes = (C.hiddenPrefixes or 0) + 1
        end
        C:OnMessage(prefix, text, channel, sender)
    end)
end
