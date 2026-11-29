-- UI skin (off by default; Options > Display, or /cql skin): the game's own layout, in the
-- CosmiksQL look. Round 1: action bars (flat square buttons with a thin dark edge that lights up
-- green on hover, the bar art and end caps hidden, a dark strip behind each bar), bag slots and
-- the menu buttons, a dark panel behind the quest tracker with green headers, and tooltips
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
    if not b.cqlBg then
        b.cqlBg = b:CreateTexture(nil, "BACKGROUND", nil, -8)
        b.cqlBg:SetAllPoints()
        b.cqlBg:SetColorTexture(ns.UI.BG[1], ns.UI.BG[2], ns.UI.BG[3], 0.9)
    end
    b.cqlEdge = b.cqlEdge or Edge(b, 1)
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
    if type(tt.cqlBack) ~= "table" then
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

------------------------------------------------------------------ quest tracker
-- A dark green-edged panel behind the tracker and green headers. The tracker's own blocks are
-- left alone: rebuilding them is a known way to break quest item buttons in combat.
local TRACKERS = { "ObjectiveTrackerFrame", "QuestWatchFrame", "WatchFrame" }

local function GreenText(fs) if fs and fs.SetTextColor then pcall(fs.SetTextColor, fs, G()[1], G()[2], G()[3]) end end

function K:SkinTracker()
    for _, name in ipairs(TRACKERS) do
        local t = _G[name]
        if t and t.GetRegions and not self.trackerPanel then
            local p = CreateFrame("Frame", nil, UIParent, TEMPLATE)
            p:SetFrameStrata("BACKGROUND")
            p:SetPoint("TOPLEFT", t, "TOPLEFT", -8, 6)
            p:SetPoint("BOTTOMRIGHT", t, "BOTTOMRIGHT", 6, -6)
            ns.UI.Skin(p, 0.55)
            if p.SetBackdropBorderColor then p:SetBackdropBorderColor(G()[1], G()[2], G()[3], 0.4) end
            -- Follow the tracker: hidden when it's hidden or empty.
            p:SetScript("OnUpdate", function(self)
                local shown = t:IsVisible() and (t:GetHeight() or 0) > 20
                if shown ~= self.wasShown then self.wasShown = shown; self:SetAlpha(shown and 1 or 0) end
            end)
            self.trackerPanel = p
            Note("tracker", name)
        end
        if t and self.trackerPanel and not self.trackerNoted then Note("tracker", name); self.trackerNoted = true end
        if t then
            -- Headers ("All Objectives", "Quests"): green text, Blizzard's header art hidden.
            for _, h in ipairs({ t.Header, t.HeaderMenu, t.QuestHeader, t.HeaderText }) do
                if type(h) == "table" then
                    GreenText(h.Text)
                    if h.GetObjectType and h:GetObjectType() == "FontString" then GreenText(h) end
                    HideTexture(h.Background)
                end
            end
            for _, m in ipairs(t.modules or t.MODULES or {}) do
                if type(m) == "table" and type(m.Header) == "table" then GreenText(m.Header.Text); HideTexture(m.Header.Background) end
            end
        end
    end
    for _, name in ipairs({ "QuestObjectiveTracker", "ScenarioObjectiveTracker", "AchievementObjectiveTracker",
        "CampaignQuestObjectiveTracker", "BonusObjectiveTracker", "WorldQuestObjectiveTracker" }) do
        local m = _G[name]
        if type(m) == "table" and type(m.Header) == "table" then GreenText(m.Header.Text); HideTexture(m.Header.Background) end
    end
end

------------------------------------------------------------------ apply / toggle
function K:Apply()
    if not ns.db.skin then return end
    if InCombatLockdown() then self.pending = true; return end
    self.pending = false
    wipe(self.found)
    self.trackerNoted = false
    local ok, err = pcall(function()
        self:SkinBars()
        self:HideArt()
        self:SkinTooltips()
        self:SkinBags()
        self:SkinMicro()
        self:SkinTracker()
    end)
    if not ok then ns:ReportError("UI skin", err) end
    self.applied = true
end

function K:Toggle()
    ns.db.skin = not ns.db.skin
    if ns.db.skin then
        self:Apply()
        ns.Print("UI skin on: action bars, bags, menu buttons, the quest tracker and tooltips now use the CosmiksQL look.")
    else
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
        "UPDATE_SHAPESHIFT_FORMS" }) do
        pcall(f.RegisterEvent, f, e)
    end
    f:SetScript("OnEvent", function(_, event)
        if event == "PLAYER_REGEN_ENABLED" and not K.pending then return end
        -- Some bars are built a moment after login.
        K:Apply()
        C_Timer.After(1, function() K:Apply() end)
    end)
    self:Apply()
end
