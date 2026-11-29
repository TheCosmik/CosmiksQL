-- Cooldown alerts (on by default; Options > Display, or /cql cooldowns), for everything on your
-- action bars:
--   * Ready pulse: when a spell or item comes off cooldown, its icon pops up in the middle of the
--     screen for a moment and fades out.
--   * Still on cooldown: press something that isn't ready and its icon pops up with the time
--     left and a clock sweep.
-- The global cooldown (the short lock after every ability) is ignored.
--
-- WoW Forever may hide exact cooldown times from addons in combat (secret values). Then the
-- "still on cooldown" pop-up hands the times straight to the game's own cooldown sweep, which
-- shows the countdown itself, and the ready pulse only happens outside combat.
local _, ns = ...
local CD = { ends = {}, icons = {}, names = {}, starts = {}, durs = {} }
ns.Cooldowns = CD

local GCD = 1.6          -- anything this short is the global cooldown
local PRESS_BARS = { "ActionButton", "MultiBarBottomLeftButton", "MultiBarBottomRightButton", "MultiBarRightButton",
    "MultiBarLeftButton", "MultiBar5Button", "MultiBar6Button", "MultiBar7Button" }
local SCAN_SLOTS = 180   -- action slots to watch (every bar, pages and stances)
local PULSE_TIME = 0.9   -- seconds the ready pulse is on screen
local NOTREADY_TIME = 1.4
local function IsSecret(v) return issecretvalue ~= nil and issecretvalue(v) or false end
-- Cooldowns are watched while the pop-ups or the row (or both) are on; each has its own switch.
local function Watching() return ns.db.cooldowns.on or ns.db.cooldowns.bar end

local function Plain(...)
    for i = 1, select("#", ...) do
        local v = select(i, ...)
        if v ~= nil and IsSecret(v) then return false end
    end
    return true
end

-- What's in an action slot: a key ("spell:133" / "item:6948" / "slot:5"), its icon and name.
local function SlotInfo(slot)
    if not (GetActionInfo and HasAction and HasAction(slot)) then return nil end
    local ok, kind, id = pcall(GetActionInfo, slot)
    if not ok or not kind or IsSecret(kind) or IsSecret(id) then return nil end
    local key = (kind == "spell" or kind == "item" or kind == "macro") and (kind .. ":" .. tostring(id)) or ("slot:" .. slot)
    local icon = GetActionTexture and GetActionTexture(slot)
    local name
    if kind == "spell" then
        name = (C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(id)) or (GetSpellInfo and GetSpellInfo(id))
    elseif kind == "item" then
        name = (C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)) or (GetItemInfo and GetItemInfo(id))
    end
    return key, icon, name
end

-- start, duration for a slot (numbers, possibly secret), and whether they're plain numbers.
local function SlotCooldown(slot)
    if not GetActionCooldown then return nil end
    local ok, start, duration, enabled = pcall(GetActionCooldown, slot)
    if not ok then return nil end
    if type(start) == "table" and not IsSecret(start) then start, duration, enabled = start.startTime, start.duration, start.isEnabled end
    return start, duration, Plain(start, duration, enabled) and (enabled ~= 0 and enabled ~= false)
end

------------------------------------------------------------------ the pop-up
function CD:Frame()
    if self.frame then return self.frame end
    local db = ns.db.cooldowns
    local f = CreateFrame("Frame", "CosmiksQLCooldown", UIParent)
    f:SetSize(56, 56)
    f:SetPoint(db.point, UIParent, db.point, db.x, db.y)
    f:SetFrameStrata("HIGH")
    f:EnableMouse(false)
    f.edge = CreateFrame("Frame", nil, f, BackdropTemplateMixin and "BackdropTemplate" or nil)
    f.edge:SetPoint("TOPLEFT", -2, 2)
    f.edge:SetPoint("BOTTOMRIGHT", 2, -2)
    ns.UI.Skin(f.edge, 0.6)
    f.icon = f:CreateTexture(nil, "ARTWORK")
    f.icon:SetAllPoints()
    f.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    f.cd = CreateFrame("Cooldown", nil, f, "CooldownFrameTemplate")
    f.cd:SetAllPoints()
    f.time = f:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
    f.time:SetPoint("CENTER", 0, 0)
    f.time:SetShadowOffset(1, -1)
    f.label = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    f.label:SetPoint("TOP", f, "BOTTOM", 0, -6)
    f:Hide()
    f:SetScript("OnUpdate", function(self, dt) CD:Animate(self, dt) end)
    self.frame = f
    return f
end

-- Fade in, hold, fade out; the ready pulse also grows a little.
function CD:Animate(f, dt)
    f.t = (f.t or 0) + dt
    local total = f.total or PULSE_TIME
    local p = f.t / total
    if p >= 1 then if CD.moving then f.t = 0; f:SetAlpha(1); return end f:Hide(); return end
    local alpha = p < 0.15 and p / 0.15 or (p > 0.7 and (1 - p) / 0.3 or 1)
    f:SetAlpha(alpha)
    if f.mode == "ready" then f:SetScale(1 + 0.35 * p) else f:SetScale(1) end
    if f.mode == "notready" and f.until_ then
        local left = f.until_ - GetTime()
        f.time:SetText(left > 0 and (left >= 10 and string.format("%d", math.floor(left + 0.5)) or string.format("%.1f", left)) or "")
    end
end

function CD:Show(mode, icon, name, start, duration, plain)
    if not ns.db.cooldowns.on then return end
    local f = self:Frame()
    f.mode, f.t = mode, 0
    f.total = mode == "ready" and PULSE_TIME or NOTREADY_TIME
    f.icon:SetTexture(icon or 134400)
    f.icon:SetDesaturated(mode == "notready")
    f.label:SetText(mode == "ready" and ((name or "") .. " |cff3fe066ready|r") or (name or ""))
    f.until_ = nil
    f.time:SetText("")
    if f.cd.SetHideCountdownNumbers then f.cd:SetHideCountdownNumbers(plain ~= false) end
    if mode == "notready" and start then
        pcall(f.cd.SetCooldown, f.cd, start, duration) -- hidden numbers are fine here: the sweep draws them
        if plain then f.until_ = start + duration end
    else
        pcall(f.cd.SetCooldown, f.cd, 0, 0)
    end
    f:SetAlpha(0)
    f:Show()
    self.lastShown = { mode = mode, name = name, icon = icon }
end

------------------------------------------------------------------ watching cooldowns
-- Remember when each real cooldown (not the global one) ends; pulse when it does.
function CD:Scan()
    if not Watching() then return end
    local now = GetTime()
    for slot = 1, SCAN_SLOTS do
        local key, icon, name = SlotInfo(slot)
        if key then
            local start, duration, plain = SlotCooldown(slot)
            if plain and type(duration) == "number" and duration > GCD and start > 0 then
                local done = start + duration
                if not self.ends[key] or math.abs(self.ends[key] - done) > 0.5 then
                    self.ends[key], self.icons[key], self.names[key] = done, icon, name
                    self.starts[key], self.durs[key] = start, duration
                    if self.plainKeys then self.plainKeys[key] = true end
                end
            elseif plain and type(duration) == "number" and duration <= GCD and self.ends[key] and self.ends[key] - now > 0.3 then
                self.ends[key] = nil -- reset early (a proc, a talent): no pulse needed
            end
        end
    end
end

function CD:Tick()
    local now = GetTime()
    for key, done in pairs(self.ends) do
        if now >= done then
            self.ends[key] = nil
            self:Show("ready", self.icons[key], self.names[key])
        end
    end
    self:DrawBar()
end

------------------------------------------------------------------ the cooldown row
-- Everything on your bars that's on cooldown right now, soonest first, each with a clock sweep
-- and the time left; an icon goes the moment it's ready. Grows outward from its centre.
local BAR_ICON, BAR_GAP, BAR_MAX = 34, 4, 12

local function Short(left)
    if left >= 3600 then return string.format("%dh", math.floor(left / 3600 + 0.5)) end
    if left >= 60 then return string.format("%dm", math.floor(left / 60 + 0.5)) end
    if left >= 10 then return string.format("%d", math.floor(left + 0.5)) end
    return string.format("%.1f", left)
end

function CD:Bar()
    if self.bar then return self.bar end
    local db = ns.db.cooldowns
    local f = CreateFrame("Frame", "CosmiksQLCooldownBar", UIParent)
    f:SetSize(BAR_ICON * 4, BAR_ICON + 16)
    f:SetPoint(db.barPoint, UIParent, db.barPoint, db.barX, db.barY)
    f:SetFrameStrata("MEDIUM")
    f:SetClampedToScreen(true)
    f.icons = {}
    self.bar = f
    return f
end

local function BarIcon(f, i)
    local b = f.icons[i]
    if not b then
        b = CreateFrame("Frame", nil, f)
        b:SetSize(BAR_ICON, BAR_ICON)
        b.edge = CreateFrame("Frame", nil, b, BackdropTemplateMixin and "BackdropTemplate" or nil)
        b.edge:SetPoint("TOPLEFT", -1, 1)
        b.edge:SetPoint("BOTTOMRIGHT", 1, -1)
        ns.UI.Skin(b.edge, 0.7)
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetAllPoints()
        b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        b.cd = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate")
        b.cd:SetAllPoints()
        if b.cd.SetHideCountdownNumbers then b.cd:SetHideCountdownNumbers(true) end
        b.time = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        b.time:SetPoint("TOP", b, "BOTTOM", 0, -2)
        f.icons[i] = b
    end
    return b
end

function CD:DrawBar()
    local db = ns.db.cooldowns
    if not db.bar and not self.moving then
        if self.bar then self.bar:Hide() end
        return
    end
    local f = self:Bar()
    local now, list = GetTime(), {}
    for key, done in pairs(self.ends) do
        if done > now then list[#list + 1] = key end
    end
    table.sort(list, function(a, b) return self.ends[a] < self.ends[b] end)
    if self.moving and #list == 0 then list = { "example" } end
    local n = math.min(#list, BAR_MAX)
    local width = n * BAR_ICON + math.max(0, n - 1) * BAR_GAP
    for i = 1, n do
        local key, b = list[i], BarIcon(f, i)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", f, "TOP", -width / 2 + (i - 1) * (BAR_ICON + BAR_GAP), 0)
        if key == "example" then
            b.icon:SetTexture(134400)
            b.time:SetText("|cff3fe066drag|r")
            pcall(b.cd.SetCooldown, b.cd, 0, 0)
        else
            b.icon:SetTexture(self.icons[key] or 134400)
            b.time:SetText(Short(self.ends[key] - now))
            if b.key ~= key or b.start ~= self.starts[key] then
                b.key, b.start = key, self.starts[key]
                pcall(b.cd.SetCooldown, b.cd, self.starts[key] or now, self.durs[key] or 0)
            end
        end
        b:Show()
    end
    for i = n + 1, #f.icons do f.icons[i]:Hide(); f.icons[i].key = nil end
    f:SetWidth(math.max(BAR_ICON, width))
    if n > 0 then f:Show() else f:Hide() end
    self.barCount = n
end

------------------------------------------------------------------ moving them
-- Move mode: both show a placeholder you can drag; turning it off saves the spots.
local function Draggable(f, save)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) self:StartMoving() end)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, _, x, y = self:GetPoint()
        save(point, x, y)
    end)
end

function CD:Move()
    local db = ns.db.cooldowns
    self.moving = not self.moving
    local pop, bar = self:Frame(), self:Bar()
    if self.moving then
        if not rawget(pop, "cqlDrag") then
            pop.cqlDrag = true
            Draggable(pop, function(p, x, y) db.point, db.x, db.y = p, x, y end)
            Draggable(bar, function(p, x, y) db.barPoint, db.barX, db.barY = p, x, y end)
            pop.hint = pop:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            pop.hint:SetPoint("BOTTOM", pop, "TOP", 0, 6)
            bar.hint = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            bar.hint:SetPoint("BOTTOM", bar, "TOP", 0, 6)
        end
        pop.hint:SetText("|cff3fe066Pop-up|r - drag me"); pop.hint:Show()
        bar.hint:SetText("|cff3fe066Cooldown row|r - drag me"); bar.hint:Show()
        pop:EnableMouse(true); bar:EnableMouse(true)
        local was = db.on
        db.on = true
        self:Show("ready", 134400, "Pop-up")
        db.on = was
        self:DrawBar()
        ns.Print("Drag the pop-up and the cooldown row where you want them, then type /cql cooldowns move again (or untick it in Options).")
    else
        pop:EnableMouse(false); bar:EnableMouse(false)
        if rawget(pop, "hint") then pop.hint:Hide(); bar.hint:Hide() end
        pop:Hide()
        self:DrawBar()
        ns.Print("Cooldown pop-up and row positions saved.")
    end
end

function CD:ToggleBar()
    ns.db.cooldowns.bar = not ns.db.cooldowns.bar
    ns.Print("Cooldown row %s.", ns.OnOff(ns.db.cooldowns.bar))
    self:DrawBar()
end

-- You pressed an action: if it's on a real cooldown, say how long is left.
function CD:OnUse(slot)
    if not Watching() or type(slot) ~= "number" or IsSecret(slot) then return end
    local now = GetTime()
    if self.lastSlot == slot and now - (self.lastSlotTime or 0) < 0.15 then return end
    self.lastSlot, self.lastSlotTime = slot, now
    self.presses = (self.presses or 0) + 1
    local key, icon, name = SlotInfo(slot)
    if not key then return end
    local kind, id = key:match("^(%a+):(%d+)$")
    self:Press(kind, tonumber(id), icon, name)
    local start, duration, plain = SlotCooldown(slot)
    if start == nil then return end
    -- Hidden numbers but our own timer from the cast knows: use that.
    if not plain and self.ends[key] and self.ends[key] - GetTime() > 0.2 then
        self:Show("notready", icon, name, self.starts[key], self.durs[key], true)
        return
    end
    if plain then
        if type(duration) ~= "number" or duration <= GCD or start <= 0 then return end
        if start + duration - GetTime() <= 0.2 then return end
    end
    -- Hidden numbers: can't tell the global cooldown apart, so only react to the game's own
    -- "not ready" error (see Enable).
    if not plain and not self.notReadyError then return end
    self:Show("notready", icon, name, start, duration, plain)
end

function CD:Toggle()
    ns.db.cooldowns.on = not ns.db.cooldowns.on
    ns.Print("Cooldown alerts %s.", ns.OnOff(ns.db.cooldowns.on))
end

-- /cql cooldowns test: show both pop-ups so you can see them.
function CD:Test()
    local was = ns.db.cooldowns.on
    ns.db.cooldowns.on = true
    self:Show("ready", 135932, "Example spell")
    C_Timer.After(1.2, function()
        CD:Show("notready", 135932, "Example spell", GetTime(), 12, true)
        ns.db.cooldowns.on = was
    end)
end

------------------------------------------------------------------ from casts
-- The game may hide cooldown times in combat, so every cast by you or your pet also starts a
-- timer of our own from the spell's normal cooldown length (GetSpellBaseCooldown, a plain number).
-- Whenever the action bars do give plain numbers, Scan corrects it (talents, haste).
local function SpellIcon(id)
    if C_Spell and C_Spell.GetSpellTexture then return C_Spell.GetSpellTexture(id) end
    return GetSpellTexture and GetSpellTexture(id)
end
local function SpellName(id)
    if C_Spell and C_Spell.GetSpellName then return C_Spell.GetSpellName(id) end
    return GetSpellInfo and (GetSpellInfo(id))
end

function CD:BaseCooldown(id)
    if not GetSpellBaseCooldown then return nil end
    local ok, ms = pcall(GetSpellBaseCooldown, id)
    if not ok or type(ms) ~= "number" or IsSecret(ms) then return nil end
    return ms / 1000
end

-- Start (or restart) our own timer for a spell from its normal cooldown length.
function CD:StartTimer(spellID, icon, name)
    if type(spellID) ~= "number" or IsSecret(spellID) then return false end
    local base = self:BaseCooldown(spellID)
    self.lastTimer = { id = spellID, base = base }
    if not base or base <= GCD then return false end
    local key, now = "spell:" .. spellID, GetTime()
    -- Already timed from plain numbers for this same cast: keep that.
    if self.ends[key] and self.ends[key] > now + base - 1 and self.plainKeys[key] then return true end
    self.ends[key], self.starts[key], self.durs[key] = now + base, now, base
    self.icons[key] = icon or self.icons[key] or SpellIcon(spellID)
    self.names[key] = name or self.names[key] or SpellName(spellID)
    self.plainKeys[key] = nil
    return true
end

-- A spell ID from a cast GUID ("Cast-3-0000-0000-0000-3044-0000000000"), when the ID itself is hidden.
local function FromGUID(guid)
    if type(guid) ~= "string" or IsSecret(guid) then return nil end
    return tonumber(guid:match("^Cast%-%d+%-%d+%-%d+%-%d+%-(%d+)%-"))
end

-- The game says you (or your pet) cast something. Use its spell ID if it's readable; otherwise
-- the cast GUID; otherwise the button pressed a moment ago.
function CD:OnCast(unit, castGUID, spellID)
    self.castEvents = (self.castEvents or 0) + 1
    self.lastCastArgs = { unit = IsSecret(unit) and "<hidden>" or tostring(unit),
        guid = IsSecret(castGUID) and "<hidden>" or (castGUID and "readable" or "nil"),
        id = IsSecret(spellID) and "<hidden>" or tostring(spellID) }
    if not Watching() then return end
    local hiddenUnit = IsSecret(unit)
    if not hiddenUnit and unit ~= "player" and unit ~= "pet" then return end
    local id = (type(spellID) == "number" and not IsSecret(spellID)) and spellID or FromGUID(castGUID)
    local now = GetTime()
    local press = (unit == "pet") and self.lastPetPress or self.lastPress
    if hiddenUnit and not id then press = self.lastPress end
    if not id and press and not press.started and now - press.time < 1.5 then id = press.id end -- each press counts once (Auto Shot fires all the time)
    if id and self:StartTimer(id) then
        if press and press.id == id then press.started = true end
    end
end

-- You pressed a spell on your bars (or your pet's bar): remember it, and if the game never says
-- you cast it (it may hide that too) start the timer anyway, unless an error came back
-- ("not ready", "out of range"...).
function CD:Press(kind, id, icon, name, pet)
    if not Watching() or kind ~= "spell" or type(id) ~= "number" then return end
    local now = GetTime()
    local press = { id = id, icon = icon, name = name, time = now }
    if pet then self.lastPetPress = press else self.lastPress = press end
    local castsBefore = self.castEvents or 0
    C_Timer.After(0.35, function()
        if press.started then return end
        if (self.castEvents or 0) > castsBefore then return end -- the cast event came; it handled it
        if self.lastError and self.lastError >= now then return end -- the game said no
        if self:StartTimer(id, icon, name) then press.started = true end
    end)
end

-- /cql cooldowns debug: what the game reports for your bars and your last cast, saved for fixing.
function CD:Debug()
    local out = {}
    local function Add(fmt, ...) out[#out + 1] = fmt:format(...) end
    Add("in combat: %s, issecretvalue: %s, GetSpellBaseCooldown: %s", tostring(InCombatLockdown()),
        tostring(issecretvalue ~= nil), tostring(GetSpellBaseCooldown ~= nil))
    local shown = 0
    for slot = 1, SCAN_SLOTS do
        local key = SlotInfo(slot)
        if key then
            local start, duration, plain = SlotCooldown(slot)
            local s = IsSecret(start) and "<hidden>" or tostring(start)
            local d = IsSecret(duration) and "<hidden>" or tostring(duration)
            if plain == false or (type(duration) == "number" and duration > 0) then
                Add("slot %d %s: start=%s duration=%s plain=%s", slot, key, s, d, tostring(plain))
                shown = shown + 1
                if shown >= 15 then break end
            end
        end
    end
    Add("presses seen: %d, cast events seen: %d", self.presses or 0, self.castEvents or 0)
    if self.lastCastArgs then Add("last cast event: unit=%s guid=%s spellID=%s", self.lastCastArgs.unit, self.lastCastArgs.guid, self.lastCastArgs.id) end
    if self.lastPress then Add("last press: spell %s, %.1f s ago", tostring(self.lastPress.id), GetTime() - self.lastPress.time) end
    if self.lastTimer then Add("last timer: spell %s, normal cooldown %s s", tostring(self.lastTimer.id), tostring(self.lastTimer.base)) end
    local n = 0
    for _ in pairs(self.ends) do n = n + 1 end
    Add("timers running: %d", n)
    ns.db.cooldownDebug = out
    for _, l in ipairs(out) do ns.Print("%s", l) end
    ns.Print("Saved. Type /reload so it's written to your settings file.")
end

function CD:Enable()
    self.plainKeys = {}
    -- Pressing an action: hook the game's action call (both clicks and key bindings go through it).
    if UseAction then hooksecurefunc("UseAction", function(slot) CD:OnUse(slot) end) end
    -- Newer clients may not go through UseAction, so watch the buttons themselves too.
    for _, bar in ipairs(PRESS_BARS) do
        for i = 1, 12 do
            local b = _G[bar .. i]
            if b and b.HookScript then
                b:HookScript("OnClick", function(self)
                    local slot = rawget(self, "action") or (self.GetAttribute and self:GetAttribute("action"))
                    if type(slot) == "number" then CD:OnUse(slot) end
                end)
            end
        end
    end
    -- The pet bar.
    if CastPetAction then
        hooksecurefunc("CastPetAction", function(index)
            if not GetPetActionInfo then return end
            local r = { pcall(GetPetActionInfo, index) }
            if not r[1] then return end
            local name, tex, id = r[2], nil, nil
            for i = 3, #r do
                local v = r[i]
                if not tex and (type(v) == "string" or type(v) == "number") and i <= 4 and not IsSecret(v) then tex = v end
                if type(v) == "number" and not IsSecret(v) and v > 100 and i >= 7 then id = v end
            end
            CD.presses = (CD.presses or 0) + 1
            if id then CD:Press("spell", id, tex, name, true) end
        end)
    end
    local f = CreateFrame("Frame")
    for _, e in ipairs({ "SPELL_UPDATE_COOLDOWN", "ACTIONBAR_UPDATE_COOLDOWN", "BAG_UPDATE_COOLDOWN",
        "ACTIONBAR_SLOT_CHANGED", "PLAYER_ENTERING_WORLD", "UI_ERROR_MESSAGE", "UNIT_SPELLCAST_SUCCEEDED" }) do
        pcall(f.RegisterEvent, f, e)
    end
    f:SetScript("OnEvent", function(_, event, a, b, c)
        if event == "UNIT_SPELLCAST_SUCCEEDED" then
            CD:OnCast(a, b, c)
            return
        end
        if event == "UI_ERROR_MESSAGE" then
            CD.lastError = GetTime() -- any error right after a press means it didn't go off
            -- "Spell is not ready yet" / "Item is not ready yet" right after a press.
            local msg = type(b) == "string" and b or (type(a) == "string" and a) or nil
            if msg and not IsSecret(msg) and (msg == SPELL_FAILED_NOT_READY or msg == ERR_ITEM_COOLDOWN
                or msg == ERR_ABILITY_COOLDOWN or msg == ERR_SPELL_COOLDOWN) then
                CD.notReadyError = GetTime()
            end
            return
        end
        CD.scanDue = true -- read the bars on the next tick (cooldown events can come many times a second)
    end)
    local elapsed = 0
    f:SetScript("OnUpdate", function(_, dt)
        elapsed = elapsed + dt
        if elapsed < 0.1 then return end
        elapsed = 0
        if CD.notReadyError and GetTime() - CD.notReadyError > 0.5 then CD.notReadyError = nil end
        if CD.scanDue then CD.scanDue = false; CD:Scan() end
        CD:Tick()
    end)
    self:Scan()
end
