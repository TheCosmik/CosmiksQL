-- Quest item button: when a quest needs you to use an item (a torch, a bottle to fill, a sample
-- kit), a button for it shows up so you don't have to dig through your bags. Click it, or bind
-- a key to it (Key Bindings > AddOns > CosmiksQL). Shift-drag to move it.
--
-- It follows the quest the arrow is on first, then any other unfinished quest in your log that
-- has a usable item. The game locks action buttons in combat, so the button can only change
-- between fights; it still works (and shows its cooldown) during them.
local _, ns = ...
local Q = {}
ns.QuestItem = Q

BINDING_HEADER_COSMIKSQL = "CosmiksQL"
_G["BINDING_NAME_CLICK CosmiksQLItemButton:LeftButton"] = "Use the quest item"

local SIZE = 40

local function ItemCount(id)
    if C_Item and C_Item.GetItemCount then return C_Item.GetItemCount(id) or 0 end
    return GetItemCount and GetItemCount(id) or 0
end
local function ItemSpell(id)
    if C_Item and C_Item.GetItemSpell then return C_Item.GetItemSpell(id) end
    return GetItemSpell and GetItemSpell(id)
end
local function ItemIcon(id)
    if C_Item and C_Item.GetItemIconByID then return C_Item.GetItemIconByID(id) end
    return GetItemIcon and GetItemIcon(id)
end
local function ItemName(id)
    if C_Item and C_Item.GetItemNameByID then return C_Item.GetItemNameByID(id) end
    return GetItemInfo and (GetItemInfo(id))
end
local function ItemCooldown(id)
    if C_Container and C_Container.GetItemCooldown then return C_Container.GetItemCooldown(id) end
    if GetItemCooldown then return GetItemCooldown(id) end
end

-- The game's own "use this" item for a quest, where the client has it (newer quest logs).
local function SpecialItem(qid)
    if not GetQuestLogSpecialItemInfo then return nil end
    local index
    if C_QuestLog and C_QuestLog.GetLogIndexForQuestID then index = C_QuestLog.GetLogIndexForQuestID(qid)
    elseif GetQuestLogIndexByID then index = GetQuestLogIndexByID(qid) end
    if not index or index == 0 then return nil end
    local ok, link = pcall(GetQuestLogSpecialItemInfo, index)
    local id = ok and type(link) == "string" and tonumber(link:match("item:(%d+)"))
    return id
end

-- A usable item in your bags for this quest, or nil.
function Q:ItemFor(qid)
    if not qid then return nil end
    local special = SpecialItem(qid)
    if special and ItemCount(special) > 0 then return special end
    for _, id in ipairs(ns.QuestItemData and ns.QuestItemData[qid] or {}) do
        if ItemCount(id) > 0 and ItemSpell(id) then return id end
    end
end

-- Which item to show, and for which quest.
function Q:Pick()
    local t = ns:ArrowTarget()
    local first = t and t.qid
    if first and ns.Quests:InLog(first) then
        local id = self:ItemFor(first)
        if id then return id, first end
    end
    for qid, q in pairs(ns.Quests.log or {}) do
        if qid ~= first and not q.complete then
            local id = self:ItemFor(qid)
            if id then return id, qid end
        end
    end
end

function Q:Create()
    local db = ns.db.itemButton
    local b = CreateFrame("Button", "CosmiksQLItemButton", UIParent, "SecureActionButtonTemplate")
    b:SetSize(SIZE, SIZE)
    b:SetPoint(db.point, UIParent, db.point, db.x, db.y)
    b:SetClampedToScreen(true)
    b:SetMovable(true)
    b:RegisterForClicks("AnyUp", "AnyDown")
    b:RegisterForDrag("LeftButton")
    b:SetAttribute("type", "item")
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetPoint("TOPLEFT", 1, -1)
    b.icon:SetPoint("BOTTOMRIGHT", -1, 1)
    b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    b:SetPushedTexture("Interface\\Buttons\\UI-Quickslot-Depress")
    b.edge = CreateFrame("Frame", nil, b, BackdropTemplateMixin and "BackdropTemplate" or nil)
    b.edge:SetAllPoints()
    ns.UI.Skin(b.edge, 0)
    b.cooldown = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate")
    b.cooldown:SetAllPoints(b.icon)
    b.count = b:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    b.count:SetPoint("BOTTOMRIGHT", -2, 2)
    b.label = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.label:SetPoint("TOP", b, "BOTTOM", 0, -3)
    b.label:SetWidth(160)
    b:SetScript("OnDragStart", function(self)
        if not db.locked and IsShiftKeyDown() and not InCombatLockdown() then self:StartMoving() end
    end)
    b:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, _, x, y = self:GetPoint()
        db.point, db.x, db.y = point, x, y
    end)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if Q.item and GameTooltip.SetItemByID then GameTooltip:SetItemByID(Q.item) end
        GameTooltip:AddLine("Click or use your key binding to use it. Shift-drag to move.", 0.25, 0.88, 0.4, true)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", GameTooltip_Hide)
    b:Hide()
    self.button = b
end

-- Count and cooldown: plain frames, fine to change in combat.
function Q:Decorate()
    local b, id = self.button, self.item
    if not (b and id) then return end
    local n = ItemCount(id)
    b.count:SetText(n > 1 and n or "")
    local start, duration, enabled = ItemCooldown(id)
    if b.cooldown.SetCooldown and type(start) == "number" and type(duration) == "number" then
        if enabled ~= 0 and enabled ~= false and duration > 0 then b.cooldown:SetCooldown(start, duration) else b.cooldown:SetCooldown(0, 0) end
    end
end

function Q:Update()
    local b = self.button
    if not b then return end
    if InCombatLockdown() then self.pending = true; self:Decorate(); return end
    self.pending = false
    local id, qid
    if ns.db.itemButton.shown and ns.ready then id, qid = self:Pick() end
    if id ~= self.item then
        self.item, self.qid = id, qid
        if id then
            b:SetAttribute("item", "item:" .. id)
            b.icon:SetTexture(ItemIcon(id) or 134400)
            local q = ns.Quests.log[qid]
            b.label:SetText((ItemName(id) or "Quest item") .. (q and ("\n|cff888888" .. q.title .. "|r") or ""))
        else
            b:SetAttribute("item", nil)
        end
    end
    if id then b:Show() else b:Hide() end
    self:Decorate()
end

function Q:Toggle()
    local db = ns.db.itemButton
    db.shown = not db.shown
    ns.Print("Quest item button %s.", ns.OnOff(db.shown))
    if InCombatLockdown() then ns.Print("It updates when this fight ends.") end
    self:Update()
end

function Q:Enable()
    self:Create()
    local f = CreateFrame("Frame")
    for _, e in ipairs({ "BAG_UPDATE_DELAYED", "PLAYER_REGEN_ENABLED", "BAG_UPDATE_COOLDOWN", "GET_ITEM_INFO_RECEIVED" }) do
        pcall(f.RegisterEvent, f, e)
    end
    f:SetScript("OnEvent", function(_, event)
        if event == "BAG_UPDATE_COOLDOWN" then Q:Decorate()
        elseif event == "PLAYER_REGEN_ENABLED" then if Q.pending then Q:Update() end
        else Q:Update() end
    end)
    self:Update()
end
