-- Shared look for every CosmiksQL window: the Cosmik signature style, near-black panels with a
-- neon green (#3fe066) edge, flat buttons that light up green on hover, and check rows.
local _, ns = ...
local UI = {}
ns.UI = UI

UI.GREEN = { 0.247, 0.878, 0.4 }  -- #3fe066
UI.HEX = "3fe066"
UI.BG = { 0.027, 0.035, 0.039 }   -- #07090a
UI.DIM = { 0.55, 0.6, 0.57 }
UI.TITLE = "|cff3fe066Cosmiks|r|cffffffffQL|r"

function UI.Green(text) return "|cff3fe066" .. text .. "|r" end

local FLAT = "Interface\\Buttons\\WHITE8X8"
local TEMPLATE = BackdropTemplateMixin and "BackdropTemplate" or nil

-- Dark panel with a thin green edge. `alpha` is the background opacity.
function UI.Skin(f, alpha)
    if not f.SetBackdrop and BackdropTemplateMixin then Mixin(f, BackdropTemplateMixin) end
    if not f.SetBackdrop then return end
    f:SetBackdrop({ bgFile = FLAT, edgeFile = FLAT, edgeSize = 1 })
    f:SetBackdropColor(UI.BG[1], UI.BG[2], UI.BG[3], alpha or 0.92)
    f:SetBackdropBorderColor(UI.GREEN[1], UI.GREEN[2], UI.GREEN[3], 0.85)
end

function UI.Panel(name, parent)
    local f = CreateFrame("Frame", name, parent or UIParent, TEMPLATE)
    UI.Skin(f)
    return f
end

-- A thin green line under a window's title.
function UI.Divider(f, y)
    local t = f:CreateTexture(nil, "ARTWORK")
    t:SetColorTexture(UI.GREEN[1], UI.GREEN[2], UI.GREEN[3], 0.35)
    t:SetHeight(1)
    t:SetPoint("TOPLEFT", 1, y)
    t:SetPoint("TOPRIGHT", -1, y)
    return t
end

local function Tooltip(b, tip)
    if not tip then return end
    b:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(tip, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    b:HookScript("OnLeave", GameTooltip_Hide)
end
UI.Tooltip = Tooltip

-- Flat button: dark fill, dim green edge, bright green edge and white text on hover.
function UI.Button(parent, text, width, height, onClick, tip)
    local b = CreateFrame("Button", nil, parent, TEMPLATE)
    b:SetSize(width or 64, height or 20)
    if b.SetBackdrop then
        b:SetBackdrop({ bgFile = FLAT, edgeFile = FLAT, edgeSize = 1 })
        b:SetBackdropColor(0.06, 0.08, 0.07, 0.95)
        b:SetBackdropBorderColor(UI.GREEN[1], UI.GREEN[2], UI.GREEN[3], 0.35)
    end
    b.label = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.label:SetPoint("CENTER", 0, 0)
    b.label:SetTextColor(UI.GREEN[1], UI.GREEN[2], UI.GREEN[3])
    function b:SetText(s) self.text = s; self.label:SetText(s) end
    function b:GetText() return self.text end
    b:SetText(text or "")
    b:SetScript("OnEnter", function(self)
        if self.SetBackdropBorderColor then self:SetBackdropBorderColor(UI.GREEN[1], UI.GREEN[2], UI.GREEN[3], 1) end
        self.label:SetTextColor(1, 1, 1)
    end)
    b:SetScript("OnLeave", function(self)
        if self.SetBackdropBorderColor then self:SetBackdropBorderColor(UI.GREEN[1], UI.GREEN[2], UI.GREEN[3], 0.35) end
        self.label:SetTextColor(UI.GREEN[1], UI.GREEN[2], UI.GREEN[3])
    end)
    b:SetScript("OnClick", onClick)
    Tooltip(b, tip)
    return b
end

-- Small "x" close button for a window's top-right corner.
function UI.Close(parent, onClick)
    local b = UI.Button(parent, "x", 18, 18, onClick)
    b:SetPoint("TOPRIGHT", -4, -4)
    return b
end

-- A check row: a square box that fills green when on, the label, and a tooltip.
-- `get()` reads the setting; `toggle()` flips it. Call row:Update() to redraw.
function UI.Check(parent, label, tip, get, toggle)
    local r = CreateFrame("Button", nil, parent)
    r:SetHeight(18)
    r.box = CreateFrame("Frame", nil, r, TEMPLATE)
    r.box:SetSize(12, 12)
    r.box:SetPoint("LEFT", 0, 0)
    if r.box.SetBackdrop then
        r.box:SetBackdrop({ bgFile = FLAT, edgeFile = FLAT, edgeSize = 1 })
        r.box:SetBackdropColor(0.06, 0.08, 0.07, 1)
        r.box:SetBackdropBorderColor(UI.GREEN[1], UI.GREEN[2], UI.GREEN[3], 0.6)
    end
    r.fill = r.box:CreateTexture(nil, "OVERLAY")
    r.fill:SetPoint("TOPLEFT", 3, -3)
    r.fill:SetPoint("BOTTOMRIGHT", -3, 3)
    r.fill:SetColorTexture(UI.GREEN[1], UI.GREEN[2], UI.GREEN[3], 1)
    r.label = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.label:SetPoint("LEFT", r.box, "RIGHT", 6, 0)
    r.label:SetPoint("RIGHT", 0, 0)
    r.label:SetJustifyH("LEFT")
    r.label:SetText(label)
    r.name = label
    function r:Update()
        self.on = get() and true or false
        if self.on then self.fill:Show() else self.fill:Hide() end
        self.label:SetTextColor(self.on and 1 or UI.DIM[1], self.on and 1 or UI.DIM[2], self.on and 1 or UI.DIM[3])
    end
    r:SetScript("OnClick", function(self) toggle(); self:Update() end)
    r:SetScript("OnEnter", function(self)
        self.label:SetTextColor(UI.GREEN[1], UI.GREEN[2], UI.GREEN[3])
        if tip then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(label, UI.GREEN[1], UI.GREEN[2], UI.GREEN[3])
            GameTooltip:AddLine(tip, 1, 1, 1, true)
            GameTooltip:Show()
        end
    end)
    r:SetScript("OnLeave", function(self) GameTooltip_Hide(); self:Update() end)
    r:Update()
    return r
end
