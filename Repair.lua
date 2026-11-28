-- At a vendor: sell your grey (poor quality) items, and repair all your gear with your own gold,
-- printing what each came to. Hold Shift while opening the vendor to skip both that time.
local _, ns = ...
local R = {}
ns.Repair = R

local BATCH, BATCH_GAP = 10, 0.2 -- sell a few at a time so the server keeps up

local function Money(copper)
    if GetCoinTextureString then return GetCoinTextureString(copper) end
    return string.format("%dg %ds %dc", math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100)
end

local function NumSlots(bag)
    if C_Container and C_Container.GetContainerNumSlots then return C_Container.GetContainerNumSlots(bag) or 0 end
    return GetContainerNumSlots and GetContainerNumSlots(bag) or 0
end

-- { quality, link, count, noValue, locked } for a bag slot, or nil if empty.
local function SlotInfo(bag, slot)
    if C_Container and C_Container.GetContainerItemInfo then
        local i = C_Container.GetContainerItemInfo(bag, slot)
        if not i then return nil end
        return { quality = i.quality, link = i.hyperlink, count = i.stackCount or 1, noValue = i.hasNoValue, locked = i.isLocked }
    end
    if not GetContainerItemInfo then return nil end
    local _, count, locked, quality, _, _, link, _, noValue = GetContainerItemInfo(bag, slot)
    if not link then return nil end
    return { quality = quality, link = link, count = count or 1, noValue = noValue, locked = locked }
end

local function UseSlot(bag, slot)
    if C_Container and C_Container.UseContainerItem then C_Container.UseContainerItem(bag, slot)
    elseif UseContainerItem then UseContainerItem(bag, slot) end
end

-- Vendor sell price of an item (copper), or 0. Newer clients only have C_Item.GetItemInfo.
local function SellPrice(link)
    local info = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    if not info then return 0 end
    local ok, price = pcall(function() return select(11, info(link)) end)
    return ok and type(price) == "number" and price or 0
end

-- Grey items worth selling: { { bag, slot, value }, ... }
function R:Junk()
    local out = {}
    for bag = 0, NUM_BAG_SLOTS or 4 do
        for slot = 1, NumSlots(bag) do
            local i = SlotInfo(bag, slot)
            if i and i.quality == 0 and not i.noValue and not i.locked and i.link then
                local price = SellPrice(i.link)
                if price > 0 then out[#out + 1] = { bag, slot, price * (i.count or 1) } end
            end
        end
    end
    return out
end

function R:Sell(done)
    local junk = self:Junk()
    if #junk == 0 then return false end
    local total, n, i = 0, #junk, 1
    local function Step()
        if not self.atMerchant then return end
        for _ = 1, BATCH do
            local j = junk[i]
            if not j then break end
            UseSlot(j[1], j[2])
            total = total + j[3]
            i = i + 1
        end
        if junk[i] then C_Timer.After(BATCH_GAP, Step); return end
        ns.Print("Sold %d grey item%s for %s.", n, n == 1 and "" or "s", Money(total))
        if done then C_Timer.After(0.5, done) end
    end
    Step()
    return true
end

function R:Repair(quiet)
    if not ns.db.autoRepair or not self.atMerchant then return true end
    if not (CanMerchantRepair and CanMerchantRepair()) then return true end
    local cost, canRepair = GetRepairAllCost()
    if not canRepair or not cost or cost <= 0 then return true end
    if GetMoney() < cost then
        if not quiet then ns.Print("Not enough gold to repair everything (%s needed).", Money(cost)) end
        return false
    end
    RepairAllItems()
    ns.Print("Repaired all gear for %s.", Money(cost))
    return true
end

function R:OnMerchant()
    self.atMerchant = true
    if IsShiftKeyDown() then return end
    local selling = ns.db.autoSell and self:Sell(function() R:Repair() end)
    -- Repair now if the gold's there; otherwise try again once the greys are sold.
    self:Repair(selling)
end

function R:Toggle()
    ns.db.autoRepair = not ns.db.autoRepair
    ns.Print("Auto repair %s.", ns.OnOff(ns.db.autoRepair))
end

function R:ToggleSell()
    ns.db.autoSell = not ns.db.autoSell
    ns.Print("Selling grey items at vendors %s.", ns.OnOff(ns.db.autoSell))
end

function R:Enable()
    local f = CreateFrame("Frame")
    f:RegisterEvent("MERCHANT_SHOW")
    f:RegisterEvent("MERCHANT_CLOSED")
    f:SetScript("OnEvent", function(_, event)
        if event == "MERCHANT_SHOW" then
            local ok, err = pcall(R.OnMerchant, R)
            if not ok then ns:ReportError("auto sell / repair", err) end
        else
            R.atMerchant = false
        end
    end)
end
