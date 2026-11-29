-- UI skin (off by default; Options > Display, or /cql skin): the game's own layout, in the
-- CosmiksQL look. Round 1: action bars (flat square buttons with a thin dark edge that lights up
-- green on hover, the bar art and end caps hidden, a dark strip behind each bar), bag slots and
-- the menu buttons, nameplates (flat health bars, a bigger click area), chat windows, and tooltips
-- (near-black with a green edge).
--
-- Only how things look changes; nothing is moved. The skin is applied outside combat (action
-- buttons are protected in combat), and turning it off needs a /reload to bring the default art
-- back. Frame names differ between clients, so both the modern and the classic names are tried;
-- /cql skin debug lists what was found.
local _, ns = ...
local K = { buttons = {}, strips = {}, found = {}, missing = {} }
ns.Skin = K

local FLAT = "Interface\\Buttons\\WHITE8X8"
local TEMPLATE = BackdropTemplateMixin and "BackdropTemplate" or nil
local G = function() return ns.UI.GREEN end

local BARS = {
    { "ActionButton", 12 }, { "MultiBarBottomLeftButton", 12 }, { "MultiBarBottomRightButton", 12 },
    { "MultiBarRightButton", 12 }, { "MultiBarLeftButton", 12 }, { "MultiBar5Button", 12 },
    { "MultiBar6Button", 12 }, { "MultiBar7Button", 12 }, { "PetActionButton", 10 },
    { "StanceButton", 10 }, { "ShapeshiftButton", 10 }, { "BonusActionButton", 12 },
}

-- Bar art: frames whose own textures get hidden (their child frames, like the buttons, stay),
-- and single textures to hide. Names from both the modern and the classic action bar.
local ART_FRAMES = { "MainMenuBarArtFrame", "MainMenuBarArtFrameBackground", "MainMenuBar", "MainActionBar",
    "MultiBarBottomLeft", "MultiBarBottomRight", "MultiBarRight", "MultiBarLeft", "PetActionBarFrame",
    "StanceBarFrame", "ShapeshiftBarFrame", "MainMenuBarBackpackButton_Background" }
local ART_TEXTURES = { "MainMenuBarLeftEndCap", "MainMenuBarRightEndCap", "MainMenuBarTexture0", "MainMenuBarTexture1",
    "MainMenuBarTexture2", "MainMenuBarTexture3", "MainMenuBarPageNumber", "SlidingActionBarTexture0",
    "SlidingActionBarTexture1", "ShapeshiftBarLeft", "ShapeshiftBarMiddle", "ShapeshiftBarRight",
    "PossessBackground1", "PossessBackground2" }

local function Note(kind, name) K.found[#K.found + 1] = kind .. ": " .. name end

local function Edge(parent, alpha)
    local e = CreateFrame("Frame", nil, parent, TEMPLATE)
    e:SetAllPoints()
    if e.SetBackdrop then
        e:SetBackdrop({ edgeFile = FLAT, edgeSize = 1 })
        e:SetBackdropBorderColor(0, 0, 0, alpha or 1)
    end
    return e
end

local function HideTexture(t)
    if type(t) ~= "table" then return end
    if t and t.SetAlpha then pcall(t.SetAlpha, t, 0) end
end

------------------------------------------------------------------ action buttons
local function SkinButton(b, name)
    if K.buttons[b] then return end
    K.buttons[b] = true
    local icon = b.icon or b.Icon or _G[name .. "Icon"]
    if icon then
        -- Round cutouts (action buttons: IconMask; the backpack and bag slots: CircleMask).
        for _, key in ipairs({ "IconMask", "CircleMask", "IconCircleMask" }) do
            if b[key] and icon.RemoveMaskTexture then pcall(icon.RemoveMaskTexture, icon, b[key]) end
        end
        pcall(icon.SetTexCoord, icon, 0.08, 0.92, 0.08, 0.92)
        icon:ClearAllPoints()
        icon:SetPoint("TOPLEFT", 1, -1)
        icon:SetPoint("BOTTOMRIGHT", -1, 1)
    end
    -- The round slot art: hidden, and kept hidden when the game puts it back.
    local function Clear(self)
        local nt = self.GetNormalTexture and self:GetNormalTexture()
        HideTexture(nt)
    end
    Clear(b)
    -- Newer clients set the art with SetNormalAtlas (bag slots), older ones with SetNormalTexture.
    if b.SetNormalTexture then hooksecurefunc(b, "SetNormalTexture", Clear) end
    if b.SetNormalAtlas then hooksecurefunc(b, "SetNormalAtlas", Clear) end
    for _, key in ipairs({ "NormalTexture", "SlotBackground", "SlotArt", "FloatingBG", "RightDivider", "BottomDivider" }) do
        HideTexture(b[key])
    end
    HideTexture(_G[name .. "NormalTexture"])
    HideTexture(_G[name .. "FloatingBG"])
    -- A dark square behind the icon and a thin edge around it.
    if not rawget(b, "cqlBg") then
        b.cqlBg = b:CreateTexture(nil, "BACKGROUND", nil, -8)
        b.cqlBg:SetAllPoints()
        b.cqlBg:SetColorTexture(ns.UI.BG[1], ns.UI.BG[2], ns.UI.BG[3], 0.9)
    end
    if not rawget(b, "cqlEdge") then b.cqlEdge = Edge(b, 1) end
    -- Hover, pressed and active states in the flat style.
    local hl = b.GetHighlightTexture and b:GetHighlightTexture()
    if hl then pcall(hl.SetColorTexture, hl, 1, 1, 1, 0.12) end
    local pushed = b.GetPushedTexture and b:GetPushedTexture()
    if pushed then pcall(pushed.SetColorTexture, pushed, 0, 0, 0, 0.35) end
    local checked = b.GetCheckedTexture and b:GetCheckedTexture()
    if checked then pcall(checked.SetColorTexture, checked, G()[1], G()[2], G()[3], 0.25) end
    b:HookScript("OnEnter", function(self)
        if self.cqlEdge and self.cqlEdge.SetBackdropBorderColor then self.cqlEdge:SetBackdropBorderColor(G()[1], G()[2], G()[3], 1) end
    end)
    b:HookScript("OnLeave", function(self)
        if self.cqlEdge and self.cqlEdge.SetBackdropBorderColor then self.cqlEdge:SetBackdropBorderColor(0, 0, 0, 1) end
    end)
end

-- A dark strip behind a bar, from its first button to its last (our own frame, anchored to them).
local function Strip(first, last, key)
    if K.strips[key] or not (first and last) then return end
    local s = CreateFrame("Frame", nil, UIParent, TEMPLATE)
    s:SetFrameStrata("BACKGROUND")
    s:SetPoint("TOPLEFT", first, "TOPLEFT", -4, 4)
    s:SetPoint("BOTTOMRIGHT", last, "BOTTOMRIGHT", 4, -4)
    ns.UI.Skin(s, 0.75)
    if s.SetBackdropBorderColor then s:SetBackdropBorderColor(G()[1], G()[2], G()[3], 0.35) end
    -- Show the strip only while its bar is on screen.
    s:SetScript("OnUpdate", function(self)
        local shown = first:IsVisible()
        if shown ~= self.wasShown then self.wasShown = shown; self:SetAlpha(shown and 1 or 0) end
    end)
    K.strips[key] = s
end

function K:SkinBars()
    for _, bar in ipairs(BARS) do
        local prefix, count = bar[1], bar[2]
        local first, last, n = nil, nil, 0
        for i = 1, count do
            local b = _G[prefix .. i]
            if b then
                SkinButton(b, prefix .. i)
                first = first or b
                last = b
                n = n + 1
            end
        end
        if n > 0 then
            Note("bar", prefix .. " x" .. n)
            if prefix ~= "PetActionButton" and prefix ~= "StanceButton" and prefix ~= "ShapeshiftButton" then
                Strip(first, last, prefix)
            end
        end
    end
end

------------------------------------------------------------------ bar art
function K:HideArt()
    for _, name in ipairs(ART_FRAMES) do
        local f = _G[name]
        if f and f.GetRegions then
            local hidden = 0
            for _, r in ipairs({ f:GetRegions() }) do
                if r.GetObjectType and r:GetObjectType() == "Texture" then HideTexture(r); hidden = hidden + 1 end
            end
            -- Modern bars keep their art in sub-tables.
            for _, key in ipairs({ "EndCaps", "BorderArt", "Background", "ActionBarPageNumber" }) do
                local sub = f[key]
                if sub and sub.GetRegions then
                    for _, r in ipairs({ sub:GetRegions() }) do HideTexture(r); hidden = hidden + 1 end
                    if sub.LeftEndCap then HideTexture(sub.LeftEndCap) end
                    if sub.RightEndCap then HideTexture(sub.RightEndCap) end
                end
            end
            if hidden > 0 then Note("art", name .. " (" .. hidden .. " textures)") end
        end
    end
    for _, name in ipairs(ART_TEXTURES) do
        if _G[name] then HideTexture(_G[name]); Note("art", name) end
    end
end

------------------------------------------------------------------ tooltips
local TOOLTIPS = { "GameTooltip", "ItemRefTooltip", "ShoppingTooltip1", "ShoppingTooltip2", "EmbeddedItemTooltip",
    "WorldMapTooltip", "FriendsTooltip" }

local function SkinTooltip(tt)
    if not tt then return end
    -- Our backdrop sits just below the tooltip's own text.
    if not rawget(tt, "cqlBack") then
        local back = CreateFrame("Frame", nil, tt, TEMPLATE)
        back:SetAllPoints()
        ns.UI.Skin(back, 0.94)
        tt.cqlBack = back
        tt:HookScript("OnShow", function(self)
            if self.NineSlice then HideTexture(self.NineSlice) end
            if self.SetBackdropColor then pcall(self.SetBackdropColor, self, 0, 0, 0, 0) end
            if self.SetBackdropBorderColor then pcall(self.SetBackdropBorderColor, self, 0, 0, 0, 0) end
            local lvl = self:GetFrameLevel() or 1
            self.cqlBack:SetFrameLevel(math.max(0, lvl - 1))
        end)
    end
    if tt.NineSlice then HideTexture(tt.NineSlice) end
    local bar = tt == GameTooltip and GameTooltipStatusBar
    if bar and bar.SetStatusBarTexture then pcall(bar.SetStatusBarTexture, bar, FLAT) end
end

function K:SkinTooltips()
    for _, name in ipairs(TOOLTIPS) do
        if _G[name] and type(_G[name]) == "table" and _G[name].HookScript then
            SkinTooltip(_G[name]); Note("tooltip", name)
        end
    end
end

------------------------------------------------------------------ bags and the menu buttons
local BAGS = { "MainMenuBarBackpackButton", "CharacterBag0Slot", "CharacterBag1Slot", "CharacterBag2Slot",
    "CharacterBag3Slot", "CharacterReagentBag0Slot", "KeyRingButton" }
local MICRO = { "CharacterMicroButton", "SpellbookMicroButton", "ProfessionMicroButton", "PlayerSpellsMicroButton",
    "TalentMicroButton", "AchievementMicroButton", "QuestLogMicroButton", "SocialsMicroButton", "GuildMicroButton",
    "LFGMicroButton", "LFDMicroButton", "PVPMicroButton", "CollectionsMicroButton", "EJMicroButton",
    "WorldMapMicroButton", "MainMenuMicroButton", "HelpMicroButton", "StoreMicroButton", "HousingMicroButton" }
-- Art behind the bags and menu buttons (texture regions only; the buttons are children).
local BAG_ART = { "MicroButtonAndBagsBar", "MicroMenuContainer", "BagsBar", "MainMenuBarPerformanceBarFrame" }

-- Bag slots: the same flat square as the action buttons.
function K:SkinBags()
    local n = 0
    for _, name in ipairs(BAGS) do
        local b = _G[name]
        if b then
            if not b.icon and not b.Icon then b.icon = _G[name .. "IconTexture"] or b.IconTexture end
            SkinButton(b, name)
            n = n + 1
        end
    end
    if n > 0 then Note("bags", n .. " slots") end
end

-- Menu buttons: their icon is their own art on newer clients, so it stays; they get the dark
-- square and the green-hover edge behind and around it.
function K:SkinMicro()
    local n = 0
    for _, name in ipairs(MICRO) do
        local b = _G[name]
        if b and not K.buttons[b] then
            K.buttons[b] = true
            b.cqlBg = b:CreateTexture(nil, "BACKGROUND", nil, -8)
            b.cqlBg:SetPoint("TOPLEFT", 1, -1)
            b.cqlBg:SetPoint("BOTTOMRIGHT", -1, 1)
            b.cqlBg:SetColorTexture(ns.UI.BG[1], ns.UI.BG[2], ns.UI.BG[3], 0.85)
            b.cqlEdge = Edge(b, 0.9)
            b:HookScript("OnEnter", function(self)
                if self.cqlEdge.SetBackdropBorderColor then self.cqlEdge:SetBackdropBorderColor(G()[1], G()[2], G()[3], 1) end
            end)
            b:HookScript("OnLeave", function(self)
                if self.cqlEdge.SetBackdropBorderColor then self.cqlEdge:SetBackdropBorderColor(0, 0, 0, 0.9) end
            end)
            n = n + 1
        elseif b then
            n = n + 1
        end
    end
    if n > 0 then Note("menu buttons", tostring(n)) end
    for _, name in ipairs(BAG_ART) do
        local f = _G[name]
        if f and f.GetRegions then
            for _, r in ipairs({ f:GetRegions() }) do
                if r.GetObjectType and r:GetObjectType() == "Texture" then HideTexture(r) end
            end
            Note("art", name)
        end
    end
end

------------------------------------------------------------------ nameplates
-- The names and health bars over heads: a flat health bar with a thin edge (green for friends,
-- dark for enemies), Blizzard's thick frame and level box art hidden, and a bigger clickable
-- area so they're easier to click. Nameplates the game protects (friendly ones in dungeons) are
-- skipped. The quest tracker is deliberately left in the game's own style.
local PLATE_GROW_W, PLATE_GROW_H = 1.25, 1.6 -- how much bigger the clickable area gets

local function PlateParts(plate)
    local uf = plate and (plate.UnitFrame or plate.unitFrame)
    if type(uf) ~= "table" then return nil end
    local hb = uf.healthBar or uf.HealthBar or (type(uf.HealthBarsContainer) == "table" and uf.HealthBarsContainer.healthBar)
    return uf, hb
end

function K:SkinPlate(unit)
    if not (ns.db.skin and C_NamePlate and C_NamePlate.GetNamePlateForUnit) then return end
    local ok, plate = pcall(C_NamePlate.GetNamePlateForUnit, unit)
    if not ok or not plate then return end -- a nameplate addons may not touch
    local uf, hb = PlateParts(plate)
    if type(hb) ~= "table" or not hb.SetStatusBarTexture then return end
    pcall(hb.SetStatusBarTexture, hb, FLAT)
    -- Blizzard's frame around the bar (a texture, or a frame of textures), and its level box.
    for _, key in ipairs({ "border", "Border", "bgTexture" }) do
        local b = hb[key]
        if type(b) == "table" then
            HideTexture(b)
            if b.GetRegions then for _, r in ipairs({ b:GetRegions() }) do HideTexture(r) end end
        end
    end
    for _, key in ipairs({ "LevelFrame", "levelFrame" }) do
        local lf = uf[key]
        if type(lf) == "table" and lf.GetRegions then
            for _, r in ipairs({ lf:GetRegions() }) do
                if r.GetObjectType and r:GetObjectType() == "Texture" then HideTexture(r) end
            end
        end
    end
    if not rawget(hb, "cqlBg") then
        hb.cqlBg = hb:CreateTexture(nil, "BACKGROUND", nil, -8)
        hb.cqlBg:SetPoint("TOPLEFT", -1, 1)
        hb.cqlBg:SetPoint("BOTTOMRIGHT", 1, -1)
        hb.cqlBg:SetColorTexture(0, 0, 0, 0.85)
        hb.cqlEdge = Edge(hb, 1)
        hb.cqlEdge:ClearAllPoints()
        hb.cqlEdge:SetPoint("TOPLEFT", -1, 1)
        hb.cqlEdge:SetPoint("BOTTOMRIGHT", 1, -1)
    end
    -- Friends get a green edge, everyone else a dark one.
    local friend = false
    local okF, f = pcall(UnitIsFriend, "player", unit)
    if okF and f and not (issecretvalue and issecretvalue(f)) then friend = true end
    if hb.cqlEdge.SetBackdropBorderColor then
        if friend then hb.cqlEdge:SetBackdropBorderColor(G()[1], G()[2], G()[3], 0.8) else hb.cqlEdge:SetBackdropBorderColor(0, 0, 0, 1) end
    end
    local name = uf.name or uf.Name
    if type(name) == "table" and name.SetShadowOffset then pcall(name.SetShadowOffset, name, 1, -1) end
    self.platesSkinned = (self.platesSkinned or 0) + (rawget(hb, "cqlCounted") and 0 or 1)
    hb.cqlCounted = true
end

-- A bigger clickable area for every nameplate (outside combat; the old sizes are kept to put back).
function K:GrowPlates()
    if not (C_NamePlate and C_NamePlate.SetNamePlateFriendlySize and C_NamePlate.GetNamePlateFriendlySize) then return end
    if InCombatLockdown() then self.pending = true; return end
    local db = ns.db
    if db.plateSizeOrig then return end
    local okF, fw, fh = pcall(C_NamePlate.GetNamePlateFriendlySize)
    local okE, ew, eh = pcall(C_NamePlate.GetNamePlateEnemySize)
    if not (okF and okE and type(fw) == "number" and type(ew) == "number") then return end
    db.plateSizeOrig = { fw, fh, ew, eh }
    pcall(C_NamePlate.SetNamePlateFriendlySize, fw * PLATE_GROW_W, fh * PLATE_GROW_H)
    pcall(C_NamePlate.SetNamePlateEnemySize, ew * PLATE_GROW_W, eh * PLATE_GROW_H)
    Note("nameplates", "click area made bigger")
end

function K:RestorePlates()
    local o = ns.db.plateSizeOrig
    if not o or not C_NamePlate or InCombatLockdown() then return end
    pcall(C_NamePlate.SetNamePlateFriendlySize, o[1], o[2])
    pcall(C_NamePlate.SetNamePlateEnemySize, o[3], o[4])
    ns.db.plateSizeOrig = nil
end

function K:SkinPlates()
    self:GrowPlates()
    for i = 1, 40 do
        local unit = "nameplate" .. i
        if UnitExists(unit) then self:SkinPlate(unit) end
    end
    if self.platesSkinned and self.platesSkinned > 0 then Note("nameplates", self.platesSkinned .. " skinned so far") end
end


------------------------------------------------------------------ unit frames
-- Player, target, focus, pet and party frames: flat health and mana bars (health green, mana in
-- its power colour), Blizzard's frame art hidden, a dark panel with a thin green edge behind the
-- bars. Names, levels and portraits stay. Both the classic and the newer frame layouts are tried.
local UNIT_FRAMES = { "PlayerFrame", "TargetFrame", "FocusFrame", "PetFrame", "TargetFrameToT", "FocusFrameToT",
    "PartyMemberFrame1", "PartyMemberFrame2", "PartyMemberFrame3", "PartyMemberFrame4" }
local HEALTH = { 0.2, 0.72, 0.32 }

local function FlatBar(bar, color)
    if type(bar) ~= "table" or not bar.SetStatusBarTexture then return end
    pcall(bar.SetStatusBarTexture, bar, FLAT)
    if color then pcall(bar.SetStatusBarColor, bar, color[1], color[2], color[3]) end
    if rawget(bar, "cqlFlat") then return end
    bar.cqlFlat = true
    -- The game swaps the bar art back (power type changes, vehicles); keep it flat.
    local busy = false
    local function Keep(self)
        if busy or not ns.db.skin then return end
        busy = true
        pcall(self.SetStatusBarTexture, self, FLAT)
        if self.cqlColor then pcall(self.SetStatusBarColor, self, self.cqlColor[1], self.cqlColor[2], self.cqlColor[3]) end
        busy = false
    end
    hooksecurefunc(bar, "SetStatusBarTexture", Keep)
    if bar.SetStatusBarAtlas then hooksecurefunc(bar, "SetStatusBarAtlas", Keep) end
end

local function PowerColor(unit)
    local ok, ptype, token = pcall(UnitPowerType, unit)
    local c = ok and PowerBarColor and (PowerBarColor[token] or PowerBarColor[ptype])
    if type(c) == "table" and c.r then return { c.r, c.g, c.b } end
    return { 0.2, 0.4, 0.95 }
end

-- The game's frame art: classic global names, and the newer frames' containers.
local function FrameArt(f, name)
    local list = { _G[name .. "Texture"], _G[name .. "TextureFrameTexture"], _G[name .. "TextureFrame"],
        rawget(f, "texture"), rawget(f, "Texture"), rawget(f, "FrameTexture"), rawget(f, "borderTexture") }
    for _, key in ipairs({ "PlayerFrameContainer", "TargetFrameContainer", "FocusFrameContainer", "PetFrameContainer" }) do
        local c = rawget(f, key)
        if type(c) == "table" then
            for _, k in ipairs({ "FrameTexture", "AlternatePowerFrameTexture", "VehicleFrameTexture", "BossPortraitFrameTexture" }) do
                list[#list + 1] = rawget(c, k)
            end
        end
    end
    return list
end

function K:SkinUnitFrames()
    local names = {}
    for _, n in ipairs(UNIT_FRAMES) do names[#names + 1] = n end
    local frames = {}
    for _, n in ipairs(names) do if type(_G[n]) == "table" then frames[#frames + 1] = { _G[n], n } end end
    if type(PartyFrame) == "table" then
        for i = 1, 4 do
            local m = rawget(PartyFrame, "MemberFrame" .. i)
            if type(m) == "table" then frames[#frames + 1] = { m, "PartyFrameMember" .. i } end
        end
    end
    local done = 0
    for _, e in ipairs(frames) do
        local f, name = e[1], e[2]
        local hb = rawget(f, "healthbar") or rawget(f, "HealthBar") or _G[name .. "HealthBar"]
        local mb = rawget(f, "manabar") or rawget(f, "ManaBar") or _G[name .. "ManaBar"]
        if type(hb) == "table" then
            local unit = rawget(f, "unit") or (f.GetAttribute and f:GetAttribute("unit"))
            hb.cqlColor = HEALTH
            FlatBar(hb, HEALTH)
            if type(mb) == "table" then
                mb.cqlColor = type(unit) == "string" and PowerColor(unit) or nil
                FlatBar(mb, mb.cqlColor)
            end
            for _, t in ipairs(FrameArt(f, name)) do
                HideTexture(t)
                if type(t) == "table" and t.GetRegions and t.GetObjectType and t:GetObjectType() == "Frame" then
                    for _, r in ipairs({ t:GetRegions() }) do
                        if r.GetObjectType and r:GetObjectType() == "Texture" then HideTexture(r) end
                    end
                end
            end
            -- A dark panel with a thin green edge behind the bars.
            if not rawget(f, "cqlPanel") then
                local p = CreateFrame("Frame", nil, f, TEMPLATE)
                p:SetPoint("TOPLEFT", hb, "TOPLEFT", -3, 3)
                p:SetPoint("BOTTOMRIGHT", type(mb) == "table" and mb or hb, "BOTTOMRIGHT", 3, -3)
                p:SetFrameLevel(math.max(0, (hb:GetFrameLevel() or 1) - 1))
                ns.UI.Skin(p, 0.8)
                if p.SetBackdropBorderColor then p:SetBackdropBorderColor(G()[1], G()[2], G()[3], 0.5) end
                f.cqlPanel = p
            end
            done = done + 1
        end
    end
    -- Mana colour follows power type changes (druid forms, a warrior's rage).
    if not self.powerHooked and UnitFrameManaBar_UpdateType then
        self.powerHooked = true
        hooksecurefunc("UnitFrameManaBar_UpdateType", function(bar)
            if not ns.db.skin or type(bar) ~= "table" or not rawget(bar, "cqlFlat") then return end
            local unit = rawget(bar, "unit")
            if type(unit) == "string" then
                bar.cqlColor = PowerColor(unit)
                pcall(bar.SetStatusBarTexture, bar, FLAT)
                pcall(bar.SetStatusBarColor, bar, bar.cqlColor[1], bar.cqlColor[2], bar.cqlColor[3])
            end
        end)
    end
    if done > 0 then Note("unit frames", done .. " found") end
end

------------------------------------------------------------------ chat
-- Each chat window gets a dark panel with a thin green edge behind it (our own frame, anchored
-- to it); Blizzard's chat background, tab art and typing-box art are hidden; tab names are
-- white (green when selected) and the typing box gets a dark green-edged box.
local CHAT_BG = { "Background", "TopLeftTexture", "TopRightTexture", "BottomLeftTexture", "BottomRightTexture",
    "TopTexture", "BottomTexture", "LeftTexture", "RightTexture" }
local TAB_ART = { "Left", "Middle", "Right", "SelectedLeft", "SelectedMiddle", "SelectedRight",
    "HighlightLeft", "HighlightMiddle", "HighlightRight", "ActiveLeft", "ActiveMiddle", "ActiveRight" }
local EDIT_ART = { "Left", "Mid", "Right", "FocusLeft", "FocusMid", "FocusRight" }

local function Panel(target, key, pad)
    if K.strips[key] then return end
    local p = CreateFrame("Frame", nil, UIParent, TEMPLATE)
    p:SetFrameStrata("BACKGROUND")
    p:SetPoint("TOPLEFT", target, "TOPLEFT", -(pad or 4), pad or 4)
    p:SetPoint("BOTTOMRIGHT", target, "BOTTOMRIGHT", pad or 4, -(pad or 4))
    ns.UI.Skin(p, 0.55)
    if p.SetBackdropBorderColor then p:SetBackdropBorderColor(G()[1], G()[2], G()[3], 0.45) end
    -- Shown only while its chat window is (tabs that are docked and not selected are hidden).
    p:SetScript("OnUpdate", function(self)
        local shown = target:IsVisible()
        if shown ~= self.wasShown then self.wasShown = shown; self:SetAlpha(shown and 1 or 0) end
    end)
    K.strips[key] = p
end

function K:SkinChat()
    local n = 0
    for i = 1, (NUM_CHAT_WINDOWS or 10) do
        local name = "ChatFrame" .. i
        local cf = _G[name]
        if type(cf) == "table" and cf.GetObjectType then
            n = n + 1
            for _, part in ipairs(CHAT_BG) do HideTexture(_G[name .. part]) end
            if cf.Background then HideTexture(cf.Background) end
            Panel(cf, "chat" .. i, 5)
            -- The tab: art hidden, the name in our colours.
            local tab = _G[name .. "Tab"]
            if type(tab) == "table" then
                for _, part in ipairs(TAB_ART) do HideTexture(_G[name .. "Tab" .. part]); HideTexture(tab[part]) end
                local text = tab.Text or _G[name .. "TabText"]
                if type(text) == "table" and text.SetTextColor and not rawget(tab, "cqlHooked") then
                    tab.cqlHooked = true
                    local function Color()
                        local selected = (SELECTED_CHAT_FRAME == cf) or (GeneralDockManager and FCFDock_GetSelectedWindow
                            and FCFDock_GetSelectedWindow(GeneralDockManager) == cf)
                        if selected then text:SetTextColor(G()[1], G()[2], G()[3]) else text:SetTextColor(0.85, 0.85, 0.85) end
                    end
                    Color()
                    tab:HookScript("OnClick", Color)
                    tab:HookScript("OnShow", Color)
                end
            end
            -- The typing box.
            local eb = _G[name .. "EditBox"]
            if type(eb) == "table" and eb.GetObjectType then
                for _, part in ipairs(EDIT_ART) do HideTexture(_G[name .. "EditBox" .. part]); HideTexture(eb[part]) end
                if not rawget(eb, "cqlBox") then
                    local box = CreateFrame("Frame", nil, eb, TEMPLATE)
                    box:SetPoint("TOPLEFT", 2, -4)
                    box:SetPoint("BOTTOMRIGHT", -2, 4)
                    box:SetFrameLevel(math.max(0, (eb:GetFrameLevel() or 1) - 1))
                    ns.UI.Skin(box, 0.85)
                    eb.cqlBox = box
                end
            end
        end
    end
    if n > 0 then Note("chat", n .. " windows") end
    -- Chat windows fade their background and tab art back in on mouse-over; hide them again.
    if not self.chatHooked then
        self.chatHooked = true
        local function Rehide(cf)
            if type(cf) ~= "table" or not cf.GetName or not ns.db.skin then return end
            local name = cf:GetName()
            if not name then return end
            for _, part in ipairs(CHAT_BG) do HideTexture(_G[name .. part]) end
            for _, part in ipairs(TAB_ART) do HideTexture(_G[name .. "Tab" .. part]) end
        end
        for _, fn in ipairs({ "FCF_FadeInChatFrame", "FCF_FadeOutChatFrame", "FCF_SetWindowAlpha" }) do
            if _G[fn] then hooksecurefunc(fn, function(cf) Rehide(cf); C_Timer.After(0.3, function() Rehide(cf) end) end) end
        end
        -- Switching tabs recolours their names; put ours back (green for the selected one).
        if FCFTab_UpdateColors then
            hooksecurefunc("FCFTab_UpdateColors", function(tab, selected)
                if not ns.db.skin or type(tab) ~= "table" then return end
                local text = tab.Text or (tab.GetName and tab:GetName() and _G[tab:GetName() .. "Text"])
                if type(text) == "table" and text.SetTextColor then
                    if selected then text:SetTextColor(G()[1], G()[2], G()[3]) else text:SetTextColor(0.85, 0.85, 0.85) end
                end
                local name = tab.GetName and tab:GetName()
                if name then for _, part in ipairs(TAB_ART) do HideTexture(_G[name .. part]) end end
            end)
        end
    end
    -- The buttons beside the chat (menu, channels, social), like the menu buttons.
    for _, bname in ipairs({ "ChatFrameMenuButton", "ChatFrameChannelButton", "QuickJoinToastButton",
        "FriendsMicroButton", "ChatFrameToggleVoiceDeafenButton", "ChatFrameToggleVoiceMuteButton" }) do
        local b = _G[bname]
        if type(b) == "table" and b.CreateTexture and not K.buttons[b] then
            K.buttons[b] = true
            b.cqlEdge = Edge(b, 0.9)
        end
    end
end

------------------------------------------------------------------ apply / toggle
function K:Apply()
    if not ns.db.skin then return end
    if InCombatLockdown() then self.pending = true; return end
    self.pending = false
    wipe(self.found)
    local ok, err = pcall(function()
        self:SkinBars()
        self:HideArt()
        self:SkinTooltips()
        self:SkinBags()
        self:SkinMicro()
        self:SkinPlates()
        self:SkinChat()
        self:SkinUnitFrames()
    end)
    if not ok then ns:ReportError("UI skin", err) end
    self.applied = true
end

function K:Toggle()
    ns.db.skin = not ns.db.skin
    if ns.db.skin then
        self:Apply()
        ns.Print("UI skin on: action bars, bags, menu buttons, unit frames, nameplates, chat and tooltips now use the CosmiksQL look.")
    else
        self:RestorePlates()
        ns.Print("UI skin off. Type /reload to bring back the game's default look.")
    end
end

function K:Debug()
    self.found = {}
    if ns.db.skin then self:Apply() end
    local lines = { "UI skin " .. (ns.db.skin and "on" or "off") .. ", found:" }
    for _, l in ipairs(self.found) do lines[#lines + 1] = "  " .. l end
    if #self.found == 0 then lines[#lines + 1] = "  nothing (is the skin on?)" end
    ns.db.skinDebug = lines
    for _, l in ipairs(lines) do ns.Print("%s", l) end
    ns.Print("Saved. Type /reload so it's written to your settings file.")
end

function K:Enable()
    local f = CreateFrame("Frame")
    for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_ENABLED", "UPDATE_MULTI_ACTIONBAR", "PET_BAR_UPDATE",
        "UPDATE_SHAPESHIFT_FORMS", "NAME_PLATE_UNIT_ADDED" }) do
        pcall(f.RegisterEvent, f, e)
    end
    f:SetScript("OnEvent", function(_, event, unit)
        if event == "NAME_PLATE_UNIT_ADDED" then K:SkinPlate(unit); return end
        if event == "PLAYER_REGEN_ENABLED" and not K.pending then return end
        -- Some bars are built a moment after login.
        K:Apply()
        C_Timer.After(1, function() K:Apply() end)
    end)
    if not ns.db.skin then self:RestorePlates() end -- turned off last session: put the click size back
    self:Apply()
end
