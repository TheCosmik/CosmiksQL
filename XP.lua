-- XP tracker: a line on the guide with how far into the level you are, XP per hour, the time and
-- the number of quests to the next level at that pace, and your rested XP.
-- The session survives /reload and short breaks; after 30 minutes offline a new one starts
-- (/cql xp reset starts one by hand).
local _, ns = ...
local X = {}
ns.XP = X

local GAP = 30 * 60 -- seconds offline that end a session

local function Now() return time() end

function X:NewSession()
    ns.char.xp = { start = Now(), last = Now(), gained = 0, questXP = 0, quests = 0,
        level = ns:Level(), cur = UnitXP("player") or 0, max = UnitXPMax("player") or 0 }
end

function X:Reset()
    self:NewSession()
    ns.Print("XP tracker: new session started.")
    ns.Guide:Update()
end

function X:Toggle()
    ns.db.xpTracker = not ns.db.xpTracker
    ns.Print("XP tracker %s.", ns.OnOff(ns.db.xpTracker))
    ns.Guide:Update()
end

-- Add the XP gained since the last look (across a level-up too).
function X:Sample()
    local s = ns.char.xp
    if not s then self:NewSession(); return end
    local level, cur, max = ns:Level(), UnitXP("player") or 0, UnitXPMax("player") or 0
    local d
    if level > s.level then
        d = math.max(0, (s.max or 0) - (s.cur or 0)) + cur
        if level > s.level + 1 then d = cur end -- more than one level at once: don't guess
    elseif level == s.level then
        d = cur - (s.cur or 0)
    else
        d = 0
    end
    if d > 0 then s.gained = s.gained + d end
    s.level, s.cur, s.max, s.last = level, cur, max, Now()
end

function X:OnTurnIn(xp)
    local s = ns.char.xp
    if not s then return end
    if type(xp) == "number" and xp > 0 then
        s.questXP = s.questXP + xp
        s.quests = s.quests + 1
    end
end

local function Time(sec)
    sec = math.floor(sec + 0.5)
    if sec >= 3600 then return string.format("%dh %02dm", math.floor(sec / 3600), math.floor(sec / 60) % 60) end
    return string.format("%dm", math.max(1, math.floor(sec / 60)))
end

local function Short(n)
    if n >= 1e6 then return string.format("%.1fM", n / 1e6) end
    if n >= 1e3 then return string.format("%.1fk", n / 1e3) end
    return tostring(math.floor(n))
end

-- Numbers for the guide: { pct, perHour, toLevel (seconds), quests, rested (% of a level) }.
function X:Stats()
    local s = ns.char.xp
    local cur, max = UnitXP("player") or 0, UnitXPMax("player") or 0
    if max <= 0 then return nil end
    local maxLevel = GetMaxPlayerLevel and GetMaxPlayerLevel() or 60
    if ns:Level() >= maxLevel then return nil end
    local out = { pct = cur / max * 100, left = max - cur }
    local rested = GetXPExhaustion and GetXPExhaustion()
    if type(rested) == "number" and rested > 0 then out.rested = rested / max * 100 end
    if s then
        local elapsed = Now() - s.start
        if elapsed >= 60 and s.gained > 0 then
            out.perHour = s.gained / elapsed * 3600
            out.toLevel = out.left / s.gained * elapsed
        end
        if s.quests > 0 then out.quests = math.ceil(out.left / (s.questXP / s.quests)) end
    end
    return out
end

function X:Line()
    if not ns.db.xpTracker then return nil end
    local st = self:Stats()
    if not st then return nil end
    local parts = { string.format("|cff3fe066XP|r %.0f%%", st.pct) }
    if st.perHour then
        parts[#parts + 1] = Short(st.perHour) .. "/hr"
        parts[#parts + 1] = "~" .. Time(st.toLevel) .. " to " .. (ns:Level() + 1)
    end
    if st.quests then parts[#parts + 1] = "~" .. st.quests .. " quest" .. (st.quests == 1 and "" or "s") end
    if st.rested then parts[#parts + 1] = string.format("|cff4fc3ffRested %.0f%%|r", st.rested) end
    return table.concat(parts, "  |cff666666-|r  ")
end

function X:Enable()
    local s = ns.char.xp
    if not s or not s.start or Now() - (s.last or 0) > GAP then self:NewSession() else self:Sample() end
    local f = CreateFrame("Frame")
    for _, e in ipairs({ "PLAYER_XP_UPDATE", "PLAYER_LEVEL_UP", "QUEST_TURNED_IN", "UPDATE_EXHAUSTION" }) do
        pcall(f.RegisterEvent, f, e)
    end
    f:SetScript("OnEvent", function(_, event, a, b)
        if event == "QUEST_TURNED_IN" then X:OnTurnIn(b)
        elseif event == "PLAYER_LEVEL_UP" then return -- the XP update right after it counts the level
        else X:Sample() end
        if ns.db.xpTracker then ns.Guide:Update() end
    end)
    -- Keep the session alive while you play, and the line fresh.
    local elapsed = 0
    f:SetScript("OnUpdate", function(_, dt)
        elapsed = elapsed + dt
        if elapsed < 30 then return end
        elapsed = 0
        if ns.char.xp then ns.char.xp.last = Now() end
        if ns.db.xpTracker then ns.Guide:Update() end
    end)
end
