-- Private markers: raid-style icons over party members that only you can see. Nothing is sent to
-- the game's raid markers, so nobody else in the group sees them.
--
-- The marker bar shows while you're in a group: target someone and click an icon to mark them
-- (click it again to remove it); right-click an icon to take it off whoever has it; x clears all.
-- Or type /cql mark star (or 1-8, or clear).
--
-- Markers show over the player's friendly nameplate (Shift+V turns friendly nameplates on) and on
-- their party, raid, target and focus frames. In dungeons the game may hide friendly nameplates
-- from addons; the unit frames still show them. Saved per character by player.
local _, ns = ...
local K = { plates = {}, overlays = {} }
ns.Markers = K

local NAMES = { "Star", "Circle", "Diamond", "Triangle", "Moon", "Square", "Cross", "Skull" }
local ICON = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_"
local PLATE_SIZE, FRAME_SIZE, BAR_ICON = 26, 18, 22
local IsSecret = issecretvalue or function() return false end

local function GUID(unit)
    local ok, g = pcall(UnitGUID, unit)
    if ok and type(g) == "string" and not IsSecret(g) then return g end
end

local function IsPlayer(unit)
    local ok, p = pcall(UnitIsPlayer, unit)
    return ok and p and not IsSecret(p)
end

function K:Find(text)
    text = (text or ""):lower()
    local n = tonumber(text)
    if n and NAMES[n] then return n end
    for i, name in ipairs(NAMES) do if name:lower() == text then return i end end
end

function K:IconFor(guid) local m = guid and ns.char.marks[guid]; return m and m.icon end

-- Mark (or unmark, if it already has this icon) your target. Each icon goes on one player at a time.
function K:Mark(icon)
    local guid = GUID("target")
    if not (guid and IsPlayer("target")) then
        ns.Print("Target a player first, then pick a marker.")
        return
    end
    local marks = ns.char.marks
    local name = UnitName("target")
    if type(name) ~= "string" or IsSecret(name) then name = "your target" end
    if marks[guid] and marks[guid].icon == icon then
        marks[guid] = nil
        ns.Print("Removed your %s marker from %s.", NAMES[icon], name)
    else
        for g, m in pairs(marks) do if m.icon == icon then marks[g] = nil end end
        marks[guid] = { icon = icon, name = name }
        ns.Print("Marked %s with %s |T%s%d:0|t (only you can see it).", name, NAMES[icon], ICON, icon)
    end
    self:Refresh()
end

function K:Unmark(icon)
    for g, m in pairs(ns.char.marks) do if m.icon == icon then ns.char.marks[g] = nil end end
    self:Refresh()
end

function K:Clear()
    wipe(ns.char.marks)
    ns.Print("All private markers cleared.")
    self:Refresh()
end

-- Nameplates -----------------------------------------------------------------------------------

local function PlateIcon(plate)
    local f = K.plates[plate]
    if not f then
        f = CreateFrame("Frame", nil, plate)
        f:SetSize(PLATE_SIZE, PLATE_SIZE)
        f:SetPoint("BOTTOM", plate, "TOP", 0, 4)
        f.tex = f:CreateTexture(nil, "OVERLAY")
        f.tex:SetAllPoints()
        K.plates[plate] = f
    end
    return f
end

function K:UpdatePlate(unit)
    local ok, plate = pcall(C_NamePlate.GetNamePlateForUnit, unit)
    if not ok or not plate then return end -- nameplates the game won't let addons touch
    local icon = ns.db.marks.on and IsPlayer(unit) and self:IconFor(GUID(unit))
    if icon then
        local f = PlateIcon(plate)
        f.tex:SetTexture(ICON .. icon)
        f:Show()
    elseif self.plates[plate] then
        self.plates[plate]:Hide()
    end
end

function K:UpdatePlates()
    if not (C_NamePlate and C_NamePlate.GetNamePlateForUnit) then return end
    for i = 1, 40 do
        local unit = "nameplate" .. i
        if UnitExists(unit) then self:UpdatePlate(unit) end
    end
end

-- Unit frames ----------------------------------------------------------------------------------

-- The game's party, raid, target and focus frames that exist on this client.
local function UnitFrames()
    local list = {}
    local function Add(f) if type(f) == "table" and f.GetObjectType then list[#list + 1] = f end end
    Add(TargetFrame); Add(FocusFrame)
    for i = 1, 4 do
        Add(_G["PartyMemberFrame" .. i])
        if PartyFrame then Add(PartyFrame["MemberFrame" .. i]) end
    end
    for i = 1, 5 do Add(_G["CompactPartyFrameMember" .. i]) end
    for i = 1, 40 do Add(_G["CompactRaidFrame" .. i]) end
    for g = 1, 8 do for m = 1, 5 do Add(_G["CompactRaidGroup" .. g .. "Member" .. m]) end end
    return list
end

local function FrameUnit(f)
    local u = rawget(f, "unit") or f.unit
    if not u and f.GetAttribute then
        local ok, a = pcall(f.GetAttribute, f, "unit")
        if ok then u = a end
    end
    if f == TargetFrame then u = "target" elseif f == FocusFrame then u = "focus" end
    if type(u) == "string" and not IsSecret(u) then return u end
end

-- Our own icon floating over a game frame (parented to UIParent so the game frame stays untouched).
local function Overlay(f)
    local o = K.overlays[f]
    if not o then
        o = CreateFrame("Frame", nil, UIParent)
        o:SetSize(FRAME_SIZE, FRAME_SIZE)
        o:SetFrameStrata("HIGH")
        o:SetPoint("CENTER", f, "TOP", 0, -2)
        o.tex = o:CreateTexture(nil, "OVERLAY")
        o.tex:SetAllPoints()
        o:Hide()
        K.overlays[f] = o
    end
    return o
end

function K:UpdateFrames()
    if not self.frameList or GetTime() - (self.frameListAt or 0) > 5 then
        self.frameList, self.frameListAt = UnitFrames(), GetTime()
    end
    for _, f in ipairs(self.frameList) do
        local icon
        if ns.db.marks.on and f:IsVisible() then
            local unit = FrameUnit(f)
            icon = unit and UnitExists(unit) and IsPlayer(unit) and self:IconFor(GUID(unit))
        end
        if icon then
            local o = Overlay(f)
            o.tex:SetTexture(ICON .. icon)
            o:Show()
        elseif self.overlays[f] then
            self.overlays[f]:Hide()
        end
    end
end

-- The bar ---------------------------------------------------------------------------------------

function K:CreateBar()
    local db = ns.db.marks
    local f = ns.UI.Panel("CosmiksQLMarkers")
    f:SetSize(14 + 9 * (BAR_ICON + 4), BAR_ICON + 26)
    f:SetPoint(db.point, UIParent, db.point, db.x, db.y)
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) if not ns.db.arrow.locked then self:StartMoving() end end)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, _, x, y = self:GetPoint()
        db.point, db.x, db.y = point, x, y
    end)
    f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    f.title:SetPoint("TOPLEFT", 7, -5)
    f.title:SetText(ns.UI.Green("Private markers") .. " |cff888888- only you see them|r")
    f.icons = {}
    for i = 1, 8 do
        local b = CreateFrame("Button", nil, f)
        b:SetSize(BAR_ICON, BAR_ICON)
        b:SetPoint("BOTTOMLEFT", 7 + (i - 1) * (BAR_ICON + 4), 5)
        b:SetNormalTexture(ICON .. i)
        b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
        b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        b:SetScript("OnClick", function(_, button) if button == "RightButton" then K:Unmark(i) else K:Mark(i) end end)
        ns.UI.Tooltip(b, NAMES[i] .. ": click to mark your target, again to remove it. Right-click: take it off whoever has it.")
        f.icons[i] = b
    end
    f.clear = ns.UI.Button(f, "x", BAR_ICON, BAR_ICON, function() K:Clear() end, "Clear all your private markers.")
    f.clear:SetPoint("BOTTOMLEFT", 7 + 8 * (BAR_ICON + 4), 5)
    self.bar = f
    self:UpdateBar()
end

function K:InGroup()
    if IsInGroup then return IsInGroup() and true or false end
    return (GetNumGroupMembers and GetNumGroupMembers() or 0) > 0
end

function K:UpdateBar()
    if not self.bar then return end
    local db = ns.db.marks
    if db.on and db.bar and (self:InGroup() or db.barSolo) then self.bar:Show() else self.bar:Hide() end
end

function K:Refresh()
    self:UpdatePlates()
    self:UpdateFrames()
    self:UpdateBar()
end

function K:Toggle()
    local db = ns.db.marks
    db.on = not db.on
    ns.Print("Private markers %s.", ns.OnOff(db.on))
    self:Refresh()
end

-- /cql mark: show or hide the bar (even when solo). /cql mark <icon|clear>: mark your target.
function K:Command(arg)
    if arg == "" then
        -- In a group this hides or shows the bar; solo it shows or hides it just for when you're solo.
        local db = ns.db.marks
        local shown = self.bar and self.bar:IsShown()
        if self:InGroup() then db.bar = not shown else db.barSolo = not shown; if not shown then db.bar = true end end
        if not shown then db.on = true end
        ns.Print("Marker bar %s.", ns.OnOff(not shown))
        self:Refresh()
    elseif arg == "clear" or arg == "reset" then
        self:Clear()
    else
        local icon = self:Find(arg)
        if icon then self:Mark(icon)
        else ns.Print("Markers: star, circle, diamond, triangle, moon, square, cross, skull (or 1-8), or clear.") end
    end
end

function K:Enable()
    self:CreateBar()
    local f = CreateFrame("Frame")
    for _, e in ipairs({ "NAME_PLATE_UNIT_ADDED", "NAME_PLATE_UNIT_REMOVED", "GROUP_ROSTER_UPDATE", "PLAYER_TARGET_CHANGED",
        "PLAYER_FOCUS_CHANGED", "PLAYER_ENTERING_WORLD" }) do
        pcall(f.RegisterEvent, f, e)
    end
    f:SetScript("OnEvent", function(_, event, unit)
        if event == "NAME_PLATE_UNIT_ADDED" then K:UpdatePlate(unit)
        elseif event == "NAME_PLATE_UNIT_REMOVED" then
            local ok, plate = pcall(C_NamePlate.GetNamePlateForUnit, unit)
            if ok and plate and K.plates[plate] then K.plates[plate]:Hide() end
        else
            if event == "GROUP_ROSTER_UPDATE" then K.frameList = nil end
            K:Refresh()
        end
    end)
    -- Party and raid frames move and swap members; keep the icons on the right frames.
    local elapsed = 0
    f:SetScript("OnUpdate", function(_, dt)
        elapsed = elapsed + dt
        if elapsed < 0.5 then return end
        elapsed = 0
        K:UpdateFrames()
    end)
    self:Refresh()
end
