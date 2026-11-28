-- Damage meter in the style of the popular meter addons: one class-coloured bar per group member
-- with spec icon, rank and name on the left and "total (share)" on the right; modes
-- for damage, healing, absorbs, damage taken, interrupts and dispels; the current fight or overall.
-- Hover a bar for that player's top spells. Drag to move, drag the corner to resize.
-- /cql dps or the guide's DPS toggle shows it.
--
-- Two data sources:
--   * The game's own meter data (C_DamageMeter), on clients that have it (WoW Forever, Classic Era
--     1.15.9+). While you're in combat the game hands addons hidden ("secret") numbers: they can be
--     shown on bars and text but not added up, compared or divided, and can't be passed back into
--     the game. So during a fight the bars and numbers update live in the game's order, and the
--     shares, totals line and spell breakdown appear once the fight ends.
--   * The combat log (COMBAT_LOG_EVENT_UNFILTERED), only on older clients without C_DamageMeter.
--     Never on Forever: an addon even asking for the combat log there is forbidden (the game pops
--     up "CosmiksQL has been blocked from an action only available to the Blizzard UI").
local _, ns = ...
local M = { overall = nil, current = nil, pets = {}, blocked = nil }
ns.Meter = M

local ROW_H, MAX_ROWS, HEADER = 18, 25, 22
local MINE_PARTY_RAID = 0x7      -- COMBATLOG_OBJECT_AFFILIATION_MINE | PARTY | RAID
local PET_OR_GUARDIAN = 0x3000   -- COMBATLOG_OBJECT_TYPE_PET | GUARDIAN
local function IsSecret(v) return issecretvalue ~= nil and issecretvalue(v) or false end
local function band(a, b) -- the game has bit.band; the plain loop is for the test runner
    if bit and bit.band then return bit.band(a, b) end
    local r, v = 0, 1
    while a > 0 and b > 0 do
        if a % 2 == 1 and b % 2 == 1 then r = r + v end
        a, b, v = math.floor(a / 2), math.floor(b / 2), v * 2
    end
    return r
end

local DAMAGE = { SWING_DAMAGE = true, RANGE_DAMAGE = true, SPELL_DAMAGE = true, SPELL_PERIODIC_DAMAGE = true,
    DAMAGE_SHIELD = true, DAMAGE_SPLIT = true }
local HEAL = { SPELL_HEAL = true, SPELL_PERIODIC_HEAL = true }

-- Modes. `type` is the Enum.DamageMeterType name; `rate` means it has a per-second number.
local MODES = {
    { key = "damage", label = "Damage Done", type = "DamageDone", rate = true, log = true },
    { key = "healing", label = "Healing Done", type = "HealingDone", rate = true, log = true },
    { key = "absorbs", label = "Absorbs", type = "Absorbs", rate = true },
    { key = "taken", label = "Damage Taken", type = "DamageTaken", rate = true },
    { key = "interrupts", label = "Interrupts", type = "Interrupts" },
    { key = "dispels", label = "Dispels", type = "Dispels" },
}
local MODE = {}
for _, m in ipairs(MODES) do MODE[m.key] = m end

local function NewSegment()
    return { start = GetTime(), stop = nil, actors = {} }
end

-- The game's meter, when this client has it.
function M:Native() return C_DamageMeter ~= nil and C_DamageMeter.GetCombatSessionFromType ~= nil end

function M:Reset()
    if self:Native() and self.frame then
        if C_DamageMeter.ResetAllCombatSessions then pcall(C_DamageMeter.ResetAllCombatSessions) end
    end
    self.overall = NewSegment()
    self.current = NewSegment()
    self.current.stop = self.current.start
    self.inFight = false
    self:Refresh()
end

-- Seconds of fighting in a segment (an open fight counts up to now).
local function Duration(seg)
    return math.max(1, (seg.stop or GetTime()) - seg.start)
end

local function ClassOf(guid)
    if GetPlayerInfoByGUID then
        local ok, _, class = pcall(GetPlayerInfoByGUID, guid)
        if ok and type(class) == "string" and not IsSecret(class) then return class end
    end
end

local function Actor(seg, guid, name)
    local a = seg.actors[guid]
    if not a then
        a = { name = name, class = ClassOf(guid), damage = 0, healing = 0, spells = { damage = {}, healing = {} } }
        seg.actors[guid] = a
    end
    return a
end

-- Pets and guardians count for their owner when we know who that is.
function M:RememberPets()
    local function link(petUnit, ownerUnit)
        local pg, og = UnitGUID and UnitGUID(petUnit), UnitGUID and UnitGUID(ownerUnit)
        if pg and og and not IsSecret(pg) and not IsSecret(og) then
            self.pets[pg] = { guid = og, name = UnitName(ownerUnit) }
        end
    end
    link("pet", "player")
    for i = 1, 4 do link("partypet" .. i, "party" .. i) end
    for i = 1, 40 do link("raidpet" .. i, "raid" .. i) end
end

local function StartFight(self)
    if self.inFight then return end
    self.inFight = true
    self.current = NewSegment()
end

function M:EndFight()
    if not self.inFight then return end
    self.inFight = false
    self.current.stop = GetTime()
    self:Refresh()
end

function M:Add(kind, guid, name, flags, spell, amount)
    if band(flags, PET_OR_GUARDIAN) ~= 0 then
        local owner = self.pets[guid]
        if owner then
            guid, name = owner.guid, owner.name or name
            spell = (spell or "Melee") .. " (pet)"
        end
    end
    StartFight(self)
    self.lastHit = GetTime()
    for _, seg in ipairs({ self.current, self.overall }) do
        local a = Actor(seg, guid, name)
        a[kind] = a[kind] + amount
        local sp = a.spells[kind]
        sp[spell or "Melee"] = (sp[spell or "Melee"] or 0) + amount
    end
end

function M:OnCombatLog(...)
    local _, sub, _, sguid, sname, sflags, _, dguid, _, _, _, a12, a13, _, a15, a16 = ...
    if not sub or IsSecret(sub) or not sflags or IsSecret(sflags) then return end
    if band(sflags, MINE_PARTY_RAID) == 0 then return end
    if sub == "SPELL_SUMMON" then
        if sguid and dguid then self.pets[dguid] = { guid = sguid, name = sname } end
        return
    end
    local kind, amount, spell, over
    if sub == "SWING_DAMAGE" then
        kind, amount, spell = "damage", a12, "Melee"
    elseif DAMAGE[sub] then
        kind, amount, spell = "damage", a15, a13
    elseif HEAL[sub] then
        kind, amount, spell, over = "healing", a15, a13, a16
    else
        return
    end
    if type(amount) ~= "number" or IsSecret(amount) or IsSecret(sguid) then
        self.secret = true
        return
    end
    if over and type(over) == "number" and not IsSecret(over) then amount = amount - over end
    if amount <= 0 then return end
    if type(spell) ~= "string" or IsSecret(spell) then spell = "Melee" end
    self:Add(kind, sguid, sname or "?", sflags, spell, amount)
end

-- Sorted rows for the window: { name, class, total, perSecond, share, actor }.
function M:Rows(seg, mode)
    seg, mode = seg or self:Segment(), mode or ns.db.meter.mode
    local list, sum = {}, 0
    local secs = Duration(seg)
    for _, a in pairs(seg.actors) do
        if a[mode] > 0 then
            list[#list + 1] = { name = a.name, class = a.class, total = a[mode], perSecond = a[mode] / secs, actor = a }
            sum = sum + a[mode]
        end
    end
    table.sort(list, function(x, y) return x.total > y.total end)
    for _, r in ipairs(list) do r.share = sum > 0 and r.total / sum * 100 or 0 end
    return list, sum, secs
end

function M:Segment()
    return ns.db.meter.segment == "overall" and self.overall or self.current
end

local function Short(n)
    if n ~= n or n == math.huge or n == -math.huge then return "-" end -- not a number / infinite
    if n >= 1e12 then return ">999B" end
    if n >= 1e9 then return string.format("%.2fB", n / 1e9) end
    if n >= 1e6 then return string.format("%.2fM", n / 1e6) end
    if n >= 1e4 then return string.format("%.1fK", n / 1e3) end
    return tostring(math.floor(n + 0.5))
end
M.Short = Short

local function ClassColor(class)
    if class == nil or IsSecret(class) then return 0.55, 0.45, 0.85 end -- a hidden value can't be a table key
    local c = RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if c then return c.r, c.g, c.b end
    return 0.55, 0.45, 0.85
end


local function SetTextSafe(fs, v) if not pcall(fs.SetText, fs, v) then fs:SetText("?") end end

-- A number for display. Hidden (secret) numbers can't be formatted by us; let the game abbreviate
-- them if it can, otherwise hand the number to the text as it is.
local function Num(v)
    if IsSecret(v) then
        if AbbreviateNumbers then
            local ok, s = pcall(AbbreviateNumbers, v)
            if ok then return s end
        end
        return v
    end
    if type(v) ~= "number" then return "" end
    return Short(v)
end

local function SpellName(id)
    if C_Spell and C_Spell.GetSpellName then
        local ok, n = pcall(C_Spell.GetSpellName, id)
        if ok and n then return n end
    end
    if GetSpellInfo then
        local ok, n = pcall(GetSpellInfo, id)
        if ok and n then return n end
    end
    return "Spell " .. tostring(id)
end

local function Mode()
    local m = MODE[ns.db.meter.mode] or MODE.damage
    if not M:Native() and not m.log then m = MODE.damage end
    return m
end

local function SessionType()
    local e = Enum and Enum.DamageMeterSessionType or {}
    if ns.db.meter.segment == "overall" then return e.Overall or 0 end
    return e.Current or 1
end

-- When a fight ends the game files it under a session ID and the "current" slot empties, so for
-- the current view we fall back to the newest finished fight (as the game's own meter does).
local function LastSessionID()
    if not C_DamageMeter.GetAvailableCombatSessions or not C_DamageMeter.GetCombatSessionFromID then return nil end
    local ok, list = pcall(C_DamageMeter.GetAvailableCombatSessions)
    if not ok or type(list) ~= "table" then return nil end
    local best
    pcall(function()
        for _, s in ipairs(list) do
            local id = type(s) == "table" and s.sessionID or s
            if type(id) == "number" and not IsSecret(id) and (best == nil or id > best) then best = id end
        end
    end)
    return best
end

local function HasSources(session)
    if type(session) ~= "table" then return false end
    local ok, has = pcall(function() return session.combatSources ~= nil and session.combatSources[1] ~= nil end)
    return ok and has
end

-- /cql dps debug: report what the game's meter hands us, in chat and in the saved settings
-- (CosmiksQLDB.meterDebug) so it can be read from the file after a /reload.
local function Show(v)
    if IsSecret(v) then return "<hidden>" end
    local ok, s = pcall(tostring, v)
    return ok and s or "<?>"
end

local function Describe(session)
    if session == nil then return "nil" end
    if type(session) ~= "table" then return type(session) .. " " .. Show(session) end
    local parts = {}
    local ok, err = pcall(function()
        parts[#parts + 1] = "max=" .. Show(session.maxAmount) .. " total=" .. Show(session.totalAmount)
        local n = 0
        for i, s in ipairs(session.combatSources or {}) do
            n = i
            if i <= 3 then
                parts[#parts + 1] = ("[%d] %s %s total=%s ps=%s"):format(i, Show(s.name), Show(s.classFilename),
                    Show(s.totalAmount), Show(s.amountPerSecond))
            end
        end
        table.insert(parts, 2, "sources=" .. n .. (session.combatSources == nil and " (no combatSources field)" or ""))
        local keys = {}
        for k in pairs(session) do keys[#keys + 1] = Show(k) end
        parts[#parts + 1] = "keys: " .. table.concat(keys, ",")
    end)
    if not ok then parts[#parts + 1] = "read error: " .. Show(err) end
    return table.concat(parts, " | ")
end

function M:Debug()
    local out = {}
    local function Add(fmt, ...) out[#out + 1] = fmt:format(...) end
    Add("client %s project=%s inCombat=%s", Show((select(4, GetBuildInfo()))), Show(WOW_PROJECT_ID),
        Show(UnitAffectingCombat and UnitAffectingCombat("player")))
    Add("native=%s C_DamageMeter=%s Enum.Type=%s Enum.Session=%s", Show(self:Native()), Show(C_DamageMeter ~= nil),
        Show(Enum and Enum.DamageMeterType ~= nil), Show(Enum and Enum.DamageMeterSessionType ~= nil))
    Add("cvar damageMeterEnabled=%s", Show(GetCVar and GetCVar("damageMeterEnabled")))
    if C_DamageMeter then
        local fns = {}
        for k, v in pairs(C_DamageMeter) do if type(v) == "function" then fns[#fns + 1] = k end end
        table.sort(fns)
        Add("functions: %s", table.concat(fns, ","))
        if C_DamageMeter.IsDamageMeterAvailable then
            local r = { pcall(C_DamageMeter.IsDamageMeterAvailable) }
            Add("IsDamageMeterAvailable: ok=%s %s %s", Show(r[1]), Show(r[2]), Show(r[3]))
        end
        local mt = Enum and Enum.DamageMeterType and Enum.DamageMeterType.DamageDone or 0
        local et = Enum and Enum.DamageMeterSessionType or {}
        for _, name in ipairs({ "Current", "Overall", "Expired" }) do
            local st = et[name]
            if st ~= nil then
                local ok, s = pcall(C_DamageMeter.GetCombatSessionFromType, st, mt)
                Add("FromType %s(%s): %s", name, Show(st), ok and Describe(s) or ("error " .. Show(s)))
            end
        end
        if C_DamageMeter.GetAvailableCombatSessions then
            local ok, list = pcall(C_DamageMeter.GetAvailableCombatSessions)
            if not ok or type(list) ~= "table" then
                Add("sessions: %s %s", Show(ok), Show(list))
            else
                Add("sessions: %d", #list)
                for i, s in ipairs(list) do
                    if i > 4 then break end
                    local fields = {}
                    if type(s) == "table" then for k, v in pairs(s) do fields[#fields + 1] = Show(k) .. "=" .. Show(v) end end
                    Add("  session %d: %s", i, type(s) == "table" and table.concat(fields, " ") or Show(s))
                    local id = type(s) == "table" and s.sessionID or s
                    if C_DamageMeter.GetCombatSessionFromID and id ~= nil then
                        local ok2, s2 = pcall(C_DamageMeter.GetCombatSessionFromID, id, mt)
                        Add("  FromID %s: %s", Show(id), ok2 and Describe(s2) or ("error " .. Show(s2)))
                    end
                end
            end
        end
    end
    local rows, info = self:DisplayRows()
    Add("meter shows %d rows, msg=%s, secret=%s", #rows, Show(info and info.msg), Show(info and info.secret))
    ns.db.meterDebug = out
    for _, line in ipairs(out) do ns.Print("%s", line) end
    ns.Print("Saved. Type /reload so it's written to your settings file.")
end

-- Returns the session to show and how to fetch its sources again: (session, sessionType, sessionID).
function M:Session(mt)
    local st = SessionType()
    local ok, session = pcall(C_DamageMeter.GetCombatSessionFromType, st, mt)
    if not ok then session = nil end
    if ns.db.meter.segment ~= "overall" and not HasSources(session) then
        local id = LastSessionID()
        if id then
            local ok2, s2 = pcall(C_DamageMeter.GetCombatSessionFromID, id, mt)
            if ok2 and HasSources(s2) then return s2, nil, id end
        end
    end
    return session, st, nil
end

-- Rows to draw: { name, class, spec, value, rate, share, max, guid, actor }, plus info
-- { secret = numbers are hidden (in combat), msg = text to show instead of rows }.
function M:NativeRows()
    local mode = Mode()
    local mt = Enum and Enum.DamageMeterType and Enum.DamageMeterType[mode.type]
    if mt == nil then return {}, { msg = "The game has no " .. mode.label:lower() .. " data here." } end
    if C_DamageMeter.IsDamageMeterAvailable then
        local ok, avail, reason = pcall(C_DamageMeter.IsDamageMeterAvailable)
        if ok and avail == false then
            local why = type(reason) == "string" and not IsSecret(reason) and (" (" .. reason .. ")") or ""
            return {}, { msg = "The game's damage meter data isn't available right now" .. why .. "." }
        end
    end
    local session, st, sid = self:Session(mt)
    self.shownType, self.shownID = st, sid
    if session == nil then return {}, { msg = "The game didn't return any meter data." } end
    local rows, info = {}, { secret = false }
    local okRead = pcall(function()
        local maxAmount, total = session.maxAmount, session.totalAmount
        info.secret = IsSecret(maxAmount) or IsSecret(total)
        for _, s in ipairs(session.combatSources or {}) do
            local r = { name = s.name, class = s.classFilename, spec = s.specIconID, value = s.totalAmount,
                rate = mode.rate and s.amountPerSecond or nil, guid = s.sourceGUID, max = maxAmount }
            if IsSecret(r.value) or IsSecret(r.rate) then info.secret = true end
            rows[#rows + 1] = r
        end
        info.total = total
    end)
    if not okRead then return {}, { msg = "The game's meter data couldn't be read." } end
    if info.secret then return rows, info end -- the game's order, numbers untouched
    -- Per second over a fight a split second long is huge (or infinite): leave it out until the
    -- fight has run long enough to mean something.
    local dur = session.durationSeconds
    if (type(dur) ~= "number" or IsSecret(dur)) and st and C_DamageMeter.GetSessionDurationSeconds then
        local ok, d = pcall(C_DamageMeter.GetSessionDurationSeconds, st)
        dur = ok and d or nil
    end
    local tooShort = type(dur) == "number" and not IsSecret(dur) and dur < 1.5
    -- Plain numbers (out of combat): drop empty rows, sort, work out shares.
    local kept, sum = {}, 0
    for _, r in ipairs(rows) do
        if tooShort or (type(r.rate) == "number" and (r.rate ~= r.rate or r.rate == math.huge)) then r.rate = nil end
        if type(r.value) == "number" and r.value > 0 then kept[#kept + 1] = r; sum = sum + r.value end
    end
    table.sort(kept, function(a, b) return a.value > b.value end)
    for _, r in ipairs(kept) do
        r.share = sum > 0 and r.value / sum * 100 or 0
        r.max = kept[1].value
    end
    info.total = sum
    return kept, info
end

function M:LogRows()
    if self.blocked then
        return {}, { msg = "This version of WoW doesn't let addons read combat data, so the meter can't count here." }
    end
    local list = self:Rows(self:Segment(), Mode().key)
    local rows = {}
    for i, r in ipairs(list) do
        rows[i] = { name = r.name, class = r.class, value = r.total, rate = r.perSecond, share = r.share,
            max = list[1].total, actor = r.actor }
    end
    return rows, { secret = false }
end

function M:DisplayRows()
    if self:Native() then return self:NativeRows() end
    return self:LogRows()
end

-- Window -------------------------------------------------------------------------------------

local function Bar(f)
    local b = CreateFrame("StatusBar", nil, f)
    b:SetHeight(ROW_H - 1)
    b:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
    b:SetMinMaxValues(0, 1)
    b.bg = b:CreateTexture(nil, "BACKGROUND")
    b.bg:SetAllPoints()
    b.bg:SetColorTexture(0.12, 0.12, 0.12, 0.6)
    b.icon = b:CreateTexture(nil, "OVERLAY")
    b.icon:SetSize(ROW_H - 1, ROW_H - 1)
    b.icon:SetPoint("LEFT", 0, 0)
    b.rank = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.rank:SetPoint("LEFT", b.icon, "RIGHT", 3, 0)
    b.rate = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.rate:SetPoint("RIGHT", -4, 0)
    b.rate:SetTextColor(0.8, 0.8, 0.8)
    b.total = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.total:SetPoint("RIGHT", b.rate, "LEFT", -6, 0)
    b.total:SetJustifyH("RIGHT")
    b.name = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.name:SetPoint("LEFT", b.rank, "RIGHT", 2, 0)
    b.name:SetPoint("RIGHT", b.total, "LEFT", -4, 0)
    b.name:SetJustifyH("LEFT")
    b.name:SetWordWrap(false)
    for _, fs in ipairs({ b.rank, b.name, b.total, b.rate }) do fs:SetShadowOffset(1, -1) end
    b:EnableMouse(true)
    b:SetScript("OnEnter", function(self) M:ShowSpells(self) end)
    b:SetScript("OnLeave", GameTooltip_Hide)
    b:Hide()
    return b
end

local function HeaderButton(f, template, onClick)
    local b = CreateFrame("Button", nil, f)
    b:SetHeight(HEADER - 4)
    b.text = b:CreateFontString(nil, "OVERLAY", template)
    b.text:SetPoint("LEFT")
    b.text:SetShadowOffset(1, -1)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:SetScript("OnClick", onClick)
    return b
end

function M:Create()
    local db = ns.db.meter
    local f = CreateFrame("Frame", "CosmiksQLMeter", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    f:SetSize(db.w or 240, db.h or (HEADER + ROW_H * 8 + 4))
    f:SetPoint(db.point, UIParent, db.point, db.x, db.y)
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:SetResizable(true)
    if f.SetResizeBounds then
        f:SetResizeBounds(170, HEADER + ROW_H * 2 + 4, 520, HEADER + ROW_H * MAX_ROWS + 4)
    elseif f.SetMinResize then
        f:SetMinResize(170, HEADER + ROW_H * 2 + 4)
        f:SetMaxResize(520, HEADER + ROW_H * MAX_ROWS + 4)
    end
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetFrameStrata("MEDIUM")
    f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    f:SetBackdropColor(0.05, 0.05, 0.05, 0.7)
    f:SetBackdropBorderColor(ns.UI.GREEN[1], ns.UI.GREEN[2], ns.UI.GREEN[3], 0.6)
    f:SetScript("OnDragStart", function(self) if not ns.db.meter.locked then self:StartMoving() end end)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, _, x, y = self:GetPoint()
        db.point, db.x, db.y = point, x, y
    end)

    -- Title bar: the mode (left-click: next, right-click: previous), the fight, Reset and close.
    f.header = f:CreateTexture(nil, "ARTWORK")
    f.header:SetPoint("TOPLEFT", 1, -1)
    f.header:SetPoint("TOPRIGHT", -1, -1)
    f.header:SetHeight(HEADER - 2)
    f.header:SetColorTexture(0.04, 0.12, 0.07, 0.95)
    f.mode = HeaderButton(f, "GameFontNormalSmall", function(_, button) M:NextMode(button == "RightButton" and -1 or 1) end)
    f.mode:SetPoint("TOPLEFT", 6, -2)
    f.mode:SetWidth(100)
    f.seg = HeaderButton(f, "GameFontHighlightSmall", function() M:NextSegment() end)
    f.seg:SetPoint("LEFT", f.mode, "RIGHT", 4, 0)
    f.seg:SetWidth(70)
    local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    close:SetSize(18, 18)
    close:SetPoint("TOPRIGHT", 0, -1)
    close:SetScript("OnClick", function() M:Toggle() end)
    local reset = HeaderButton(f, "GameFontDisableSmall", function() M:Reset() end)
    reset.text:SetText("Reset")
    reset:SetWidth(32)
    reset:SetPoint("RIGHT", close, "LEFT", -2, 0)
    for _, b in ipairs({ f.mode, f.seg, reset }) do
        b:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:AddLine(self == f.mode and "Click: next mode. Right-click: previous mode."
                or self == f.seg and "Click: switch between this fight and overall."
                or "Clear all fights.", 1, 1, 1, true)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", GameTooltip_Hide)
    end

    f.empty = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    f.empty:SetPoint("TOPLEFT", 6, -HEADER - 4)
    f.empty:SetPoint("TOPRIGHT", -6, -HEADER - 4)
    f.empty:SetJustifyH("LEFT")

    f.bars = {}
    for i = 1, MAX_ROWS do
        local b = Bar(f)
        b:SetPoint("TOPLEFT", 1, -HEADER - (i - 1) * ROW_H)
        b:SetPoint("TOPRIGHT", -1, -HEADER - (i - 1) * ROW_H)
        f.bars[i] = b
    end

    -- Resize grip, bottom right.
    local grip = CreateFrame("Button", nil, f)
    grip:SetSize(14, 14)
    grip:SetPoint("BOTTOMRIGHT", -1, 1)
    grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    grip:SetScript("OnMouseDown", function() if not ns.db.meter.locked then f:StartSizing("BOTTOMRIGHT") end end)
    grip:SetScript("OnMouseUp", function()
        f:StopMovingOrSizing()
        db.w, db.h = f:GetWidth(), f:GetHeight()
        M:Refresh()
    end)
    f.grip = grip

    self.frame = f
    if not db.shown then f:Hide() end
    self:Refresh()
end

function M:VisibleRows()
    local h = self.frame and self.frame:GetHeight()
    if type(h) ~= "number" then return 8 end
    return math.max(1, math.min(MAX_ROWS, math.floor((h - HEADER - 4) / ROW_H)))
end

local function SetIcon(b, r)
    -- Check for hidden values first: comparing one or using it as a table key is an error.
    if r.spec ~= nil and not IsSecret(r.spec) and r.spec ~= 0 then
        b.icon:SetTexture(r.spec)
        b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        b.icon:Show()
    elseif r.class ~= nil and not IsSecret(r.class) and CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[r.class] then
        b.icon:SetTexture("Interface\\TargetingFrame\\UI-Classes-Circles")
        b.icon:SetTexCoord(unpack(CLASS_ICON_TCOORDS[r.class]))
        b.icon:Show()
    else
        b.icon:SetTexture(nil)
        b.icon:Hide()
    end
end

-- Drawing never takes the rest of the addon down: an error is reported once and saved
-- (CosmiksQLDB.errors), and the meter shows a note instead.
function M:Refresh()
    local f = self.frame
    if not (f and f:IsShown()) then return end
    local ok, err = pcall(self.Draw, self)
    if not ok then
        ns:ReportError("damage meter", err)
        pcall(f.empty.SetText, f.empty, "The meter hit an error (saved for fixing).")
    end
end

function M:Draw()
    local f = self.frame
    local db, mode = ns.db.meter, Mode()
    local rows, info = self:DisplayRows()
    self.rows, self.info = rows, info
    f.mode.text:SetText(mode.label)
    local segLabel
    if db.segment == "overall" then segLabel = "Overall"
    elseif self:Native() then segLabel = "Current"
    else segLabel = self.inFight and "|cffff6060Fighting|r" or "Last fight" end
    f.seg.text:SetText("|cff888888[|r" .. segLabel .. "|cff888888]|r")
    local visible = self:VisibleRows()
    for i, b in ipairs(f.bars) do
        local r = i <= visible and rows[i] or nil
        b.row = r
        if r then
            pcall(b.SetMinMaxValues, b, 0, r.max or 1)
            if not pcall(b.SetValue, b, r.value or 0) then b:SetValue(0) end
            b:SetStatusBarColor(ClassColor(r.class))
            SetIcon(b, r)
            b.rank:SetText(i .. ".")
            SetTextSafe(b.name, r.name or "?")
            -- Just the total and the share: "45.6K (42.0%)". (No per-second number: it jumps around
            -- too much.) In combat the game hides the numbers' values, so the share can't be worked
            -- out until the fight ends; the total still counts up live.
            if info.secret then
                SetTextSafe(b.total, Num(r.value))
            else
                local share = r.share and string.format("%.1f%%", r.share) or nil
                b.total:SetText(string.format("%s%s", Short(r.value), share and (" (" .. share .. ")") or ""))
            end
            b.rate:SetText("")
            b:Show()
        else
            b:Hide()
        end
    end
    if info.msg then
        f.empty:SetText(info.msg)
    elseif #rows == 0 then
        f.empty:SetText("Nothing yet for " .. mode.label:lower() .. ". Fight something!")
    else
        f.empty:SetText("")
    end
end

function M:ShowSpells(bar)
    local r = bar.row
    if not r then return end
    local mode = Mode()
    GameTooltip:SetOwner(bar, "ANCHOR_LEFT")
    if IsSecret(r.name) or not r.name then GameTooltip:AddLine("Player") else GameTooltip:AddLine(r.name) end
    local spells = {}
    if r.actor then
        for name, amount in pairs(r.actor.spells[mode.key] or {}) do spells[#spells + 1] = { name, amount } end
    elseif self.info and self.info.secret or not r.guid or IsSecret(r.guid) then
        -- Never pass hidden values back to the game.
        GameTooltip:AddLine("Spell details show once the fight is over.", 0.8, 0.8, 0.8, true)
        GameTooltip:Show()
        return
    else
        local mt = Enum.DamageMeterType[mode.type]
        local ok, src
        if self.shownID and C_DamageMeter.GetCombatSessionSourceFromID then
            ok, src = pcall(C_DamageMeter.GetCombatSessionSourceFromID, self.shownID, mt, r.guid)
        else
            ok, src = pcall(C_DamageMeter.GetCombatSessionSourceFromType, self.shownType or SessionType(), mt, r.guid)
        end
        if ok and src then
            pcall(function()
                for _, s in ipairs(src.combatSpells or {}) do
                    if not IsSecret(s.totalAmount) then
                        local name = s.spellID and SpellName(s.spellID) or s.creatureName or "?"
                        spells[#spells + 1] = { name, s.totalAmount }
                    end
                end
            end)
        end
    end
    table.sort(spells, function(x, y) return x[2] > y[2] end)
    for i = 1, math.min(#spells, 8) do
        local s = spells[i]
        local pct = type(r.value) == "number" and r.value > 0 and string.format(" (%.0f%%)", s[2] / r.value * 100) or ""
        GameTooltip:AddDoubleLine(s[1], Short(s[2]) .. pct, 1, 1, 1, 1, 1, 1)
    end
    if #spells == 0 then GameTooltip:AddLine("No spell details.", 0.8, 0.8, 0.8) end
    GameTooltip:Show()
end

function M:NextMode(step)
    local db, list = ns.db.meter, {}
    for _, m in ipairs(MODES) do
        if self:Native() or m.log then list[#list + 1] = m.key end
    end
    local at = 1
    for i, k in ipairs(list) do if k == Mode().key then at = i end end
    db.mode = list[(at - 1 + (step or 1)) % #list + 1]
    self:Refresh()
end

function M:NextSegment()
    local db = ns.db.meter
    db.segment = db.segment == "overall" and "current" or "overall"
    self:Refresh()
end

-- Whether this client lets addons read the combat log. Decided without trying, because trying is
-- what triggers the "blocked" popup on Forever.
function M:CanRead()
    if WOW_PROJECT_ID ~= nil and WOW_PROJECT_ID == (WOW_PROJECT_CAMELOT or 18) then return false end -- WoW Forever
    if C_DamageMeter ~= nil or issecretvalue ~= nil then return false end -- newer clients
    return CombatLogGetCurrentEventInfo ~= nil
end

function M:Available() return self:Native() or self:CanRead() end

function M:Toggle()
    local db = ns.db.meter
    if not self:Available() then
        db.shown = false
        ns.Print("This version of WoW doesn't let addons read combat data, so CosmiksQL can't run a damage meter here.")
        return
    end
    db.shown = not db.shown
    if db.shown then self.frame:Show(); self:Refresh() else self.frame:Hide() end
    if ns.Guide.UpdateToggles then ns.Guide:UpdateToggles() end
end

function M:Enable()
    self:Reset()
    self:Create()
    local f = CreateFrame("Frame")
    self.blocked = not self:CanRead()
    if not self:Available() then
        ns.db.meter.shown = false
        self.frame:Hide()
    end
    if self:Native() then
        for _, e in ipairs({ "DAMAGE_METER_COMBAT_SESSION_UPDATED", "DAMAGE_METER_CURRENT_SESSION_UPDATED", "DAMAGE_METER_RESET" }) do
            pcall(f.RegisterEvent, f, e)
        end
    elseif not self.blocked then
        local ok = pcall(f.RegisterEvent, f, "COMBAT_LOG_EVENT_UNFILTERED")
        self.blocked = not ok
    end
    for _, e in ipairs({ "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED", "GROUP_ROSTER_UPDATE", "UNIT_PET", "PLAYER_ENTERING_WORLD" }) do
        pcall(f.RegisterEvent, f, e)
    end
    f:SetScript("OnEvent", function(_, event)
        if event == "COMBAT_LOG_EVENT_UNFILTERED" then
            if not pcall(M.OnCombatLog, M, CombatLogGetCurrentEventInfo()) then M.secret = true end
        elseif event:find("^DAMAGE_METER") then
            M:Refresh()
        elseif event == "PLAYER_REGEN_DISABLED" then
            if not M:Native() then StartFight(M) end
        elseif event == "PLAYER_REGEN_ENABLED" then
            if not M:Native() then M:EndFight() end
            M:Refresh()
        else
            M:RememberPets()
        end
    end)
    self:RememberPets()
    -- Redraw twice a second (live numbers in a fight), and end a fight your group had without you.
    local elapsed = 0
    f:SetScript("OnUpdate", function(_, dt)
        elapsed = elapsed + dt
        if elapsed < 0.5 then return end
        elapsed = 0
        M:Tick()
    end)
end

function M:Tick()
    if not self:Native() then
        local inCombat = UnitAffectingCombat and UnitAffectingCombat("player")
        if self.inFight and not inCombat and GetTime() - (self.lastHit or 0) > 5 then self:EndFight() end
    end
    self:Refresh()
end
