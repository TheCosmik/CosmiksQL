-- Auction house prices (on by default; Options > Vendors & loot, or /cql ah).
--
-- Addons can only read prices while you're at an auctioneer, so CosmiksQL remembers them:
--   * Scan all prices: a full scan from the panel beside the auction house (the game allows one
--     about every 15 minutes).
--   * While you browse and search, the prices you see are saved too (always the freshest).
--   * Item tooltips anywhere show the last price, and how old it is.
--   * Selling: the panel suggests a price just under the cheapest listing, and "Use this price"
--     fills in the price boxes. You still click Create Auction yourself.
--   * Bag value: what your bags would fetch at auction.
-- Prices are kept per realm and faction (each has its own auction house), in CosmiksQLDB.ah.
--
-- Works with both kinds of auction house: the classic one (QueryAuctionItems, pages and a full
-- "get all" scan) and the newer one (C_AuctionHouse, ReplicateItems and browse/search results).
local _, ns = ...
local AH = { }
ns.Auction = AH

local CHUNK = 400      -- auctions read per frame during a full scan (keeps the game smooth)
local FULL_WAIT = 15 * 60

local function Now() return time() end

local function Money(c)
    c = math.floor((c or 0) + 0.5)
    if GetCoinTextureString then return GetCoinTextureString(c) end
    return string.format("%dg %ds %dc", math.floor(c / 10000), math.floor(c / 100) % 100, c % 100)
end
AH.Money = Money

local function Ago(t)
    local s = Now() - (t or 0)
    if s < 90 then return "just now" end
    if s < 3600 then return string.format("%dm ago", math.floor(s / 60)) end
    if s < 86400 * 2 then return string.format("%dh ago", math.floor(s / 3600)) end
    return string.format("%dd ago", math.floor(s / 86400))
end
AH.Ago = Ago

-- An item's name, if the game has it cached.
local function ItemName(id)
    if C_Item and C_Item.GetItemNameByID then local ok, n = pcall(C_Item.GetItemNameByID, id); if ok and n then return n end end
    if GetItemInfo then local ok, n = pcall(GetItemInfo, id); if ok and n then return n end end
end
AH.ItemName = ItemName

------------------------------------------------------------------ storage
function AH:Key()
    local realm = (GetRealmName and GetRealmName()) or "?"
    return realm .. "-" .. (UnitFactionGroup("player") or "?")
end

function AH:Store()
    ns.db.ah = ns.db.ah or {}
    local db = ns.db.ah
    if db.on == nil then db.on = true end
    db.realms = db.realms or {}
    local key = self:Key()
    db.realms[key] = db.realms[key] or { prices = {} }
    return db.realms[key], db
end

-- Lowest buyout per item from a batch of auctions: { [itemID] = { unit price, quantity } }.
function AH:Merge(batch, full)
    local store = self:Store()
    local t = Now()
    for id, v in pairs(batch) do
        local old = store.prices[id]
        store.prices[id] = { p = math.floor(v[1] + 0.5), n = v[2], t = t, nm = v[3] or (old and old.nm) or ItemName(id) }
    end
    if full then store.lastFull = t end
end

function AH:Price(itemID)
    local store = self:Store()
    local e = itemID and store.prices[itemID]
    if e then return e.p, e.t, e.n end
end

local function Add(batch, id, buyout, count, name)
    if type(id) ~= "number" or type(buyout) ~= "number" or buyout <= 0 then return end
    count = (type(count) == "number" and count > 0) and count or 1
    local unit = buyout / count
    local b = batch[id]
    if not b then batch[id] = { unit, count, type(name) == "string" and name or nil } return end
    if unit < b[1] then b[1] = unit end
    b[2] = b[2] + count
end

------------------------------------------------------------------ which auction house
function AH:Kind()
    if C_AuctionHouse and C_AuctionHouse.ReplicateItems then return "modern" end
    if QueryAuctionItems and GetAuctionItemInfo then return "classic" end
    return nil
end

function AH:CanFullScan()
    if self.scanning then return false, "scanning" end
    local kind = self:Kind()
    if kind == "classic" then
        if not CanSendAuctionQuery then return false end
        local ok, canQuery, canAll = pcall(CanSendAuctionQuery)
        return ok and canAll and true or false
    elseif kind == "modern" then
        local last = self:Store().lastFull
        return not last or Now() - last > FULL_WAIT
    end
    return false
end

-- Start a full scan (from the panel's button, a real click: the game wants that).
function AH:FullScan()
    local kind = self:Kind()
    if not kind then ns.Print("This client's auction house can't be read by addons."); return end
    if not self:CanFullScan() then
        local last = self:Store().lastFull
        ns.Print("The game allows a full scan about every 15 minutes%s.", last and (" (last one " .. Ago(last) .. ")") or "")
        return
    end
    self.scanning = { kind = kind, batch = {}, i = 0, started = Now() }
    if kind == "classic" then
        local ok = pcall(QueryAuctionItems, "", nil, nil, 0, false, -1, true, false, nil)
        if not ok then self.scanning = nil; ns.Print("The game didn't accept the scan."); return end
    else
        local ok = pcall(C_AuctionHouse.ReplicateItems)
        if not ok then self.scanning = nil; ns.Print("The game didn't accept the scan."); return end
    end
    self:UpdatePanel()
end

-- The full scan's results are in: read them a few hundred at a time.
function AH:OnFullResults()
    local s = self.scanning
    if not s or s.total then return end
    if s.kind == "classic" then
        local ok, n = pcall(GetNumAuctionItems, "list")
        s.total = ok and n or 0
    else
        local ok, n = pcall(C_AuctionHouse.GetNumReplicateItems)
        s.total = ok and n or 0
    end
end

function AH:ScanStep()
    local s = self.scanning
    if not (s and s.total) then return end
    local last = math.min(s.total, s.i + CHUNK)
    for i = s.i + 1, last do
        local ok, name, _, count, _, _, _, _, _, _, buyout, _, _, _, _, _, _, itemID
        if s.kind == "classic" then
            ok, name, _, count, _, _, _, _, _, _, buyout, _, _, _, _, _, _, itemID = pcall(GetAuctionItemInfo, "list", i)
        else
            ok, name, _, count, _, _, _, _, _, _, buyout, _, _, _, _, _, _, itemID = pcall(C_AuctionHouse.GetReplicateItemInfo, i - 1)
        end
        if ok then Add(s.batch, itemID, buyout, count, name) end
    end
    s.i = last
    if s.i >= s.total then
        self:Merge(s.batch, true)
        local items = 0
        for _ in pairs(s.batch) do items = items + 1 end
        ns.Print("Auction house scanned: %d auctions, prices for %d items.", s.total, items)
        self.scanning = nil
        self.lastScanCount = s.total
    end
    self:UpdatePanel()
end

-- Browsing and searching: save the prices on screen.
function AH:OnClassicPage()
    if self.scanning then self:OnFullResults(); return end
    local ok, n = pcall(GetNumAuctionItems, "list")
    if not ok or type(n) ~= "number" or n > 200 then return end -- a page is at most 50
    local batch = {}
    for i = 1, n do
        local okI, name, _, count, _, _, _, _, _, _, buyout, _, _, _, _, _, _, itemID = pcall(GetAuctionItemInfo, "list", i)
        if okI then Add(batch, itemID, buyout, count, name) end
    end
    self:Merge(batch)
    self:UpdateSell()
end

function AH:OnModernBrowse()
    if not (C_AuctionHouse and C_AuctionHouse.GetBrowseResults) then return end
    local ok, list = pcall(C_AuctionHouse.GetBrowseResults)
    if not ok or type(list) ~= "table" then return end
    local batch = {}
    for _, r in ipairs(list) do
        local id = r.itemKey and r.itemKey.itemID
        if id and type(r.minPrice) == "number" then batch[id] = { r.minPrice, r.totalQuantity or 1 } end
    end
    self:Merge(batch)
end

function AH:OnModernSearch(itemID)
    if type(itemID) ~= "number" or not C_AuctionHouse.GetCommoditySearchResultInfo then return end
    local ok, r = pcall(C_AuctionHouse.GetCommoditySearchResultInfo, itemID, 1)
    if ok and type(r) == "table" and type(r.unitPrice) == "number" then
        self:Merge({ [itemID] = { r.unitPrice, r.quantity or 1 } })
        self:UpdateSell()
    end
end

------------------------------------------------------------------ tooltips
local function ItemIDFromLink(link)
    return type(link) == "string" and tonumber(link:match("item:(%d+)")) or nil
end

function AH:TooltipLines(itemID, count)
    if not (self:Store() and ns.db.ah.on) or not itemID then return nil end
    local p, t = self:Price(itemID)
    if not p then return nil end
    count = (type(count) == "number" and count > 1) and count or nil
    local text = count and string.format("%s each, %s for %d", Money(p), Money(p * count), count) or Money(p)
    return "|cff3fe066Auction:|r " .. text, "|cff888888scanned " .. Ago(t) .. "|r"
end

function AH:OnTooltip(tt, itemID, count)
    if tt.cqlAHDone == itemID then return end
    local a, b = self:TooltipLines(itemID, count)
    if a then
        tt:AddDoubleLine(a, b)
        tt.cqlAHDone = itemID
        tt:Show()
    end
end

function AH:HookTooltips()
    local function FromTooltip(tt)
        if not (tt and tt.GetItem) then return end
        local ok, _, link = pcall(tt.GetItem, tt)
        local id = ok and ItemIDFromLink(link)
        if id then AH:OnTooltip(tt, id, AH.hoverCount) end
    end
    if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tt) FromTooltip(tt) end)
    end
    for _, name in ipairs({ "GameTooltip", "ItemRefTooltip" }) do
        local tt = _G[name]
        if tt and tt.HookScript then
            pcall(tt.HookScript, tt, "OnTooltipSetItem", function(self) FromTooltip(self) end)
            pcall(tt.HookScript, tt, "OnTooltipCleared", function(self) self.cqlAHDone = nil end)
            pcall(tt.HookScript, tt, "OnHide", function(self) self.cqlAHDone = nil end)
        end
    end
    -- Stack sizes for bag items, so the tooltip can show the stack's total.
    if GameTooltip and GameTooltip.SetBagItem then
        hooksecurefunc(GameTooltip, "SetBagItem", function(_, bag, slot)
            local n
            if C_Container and C_Container.GetContainerItemInfo then
                local i = C_Container.GetContainerItemInfo(bag, slot)
                n = i and i.stackCount
            end
            AH.hoverCount = n
        end)
    end
    if GameTooltip then GameTooltip:HookScript("OnHide", function() AH.hoverCount = nil end) end
end

------------------------------------------------------------------ bag value
function AH:BagValue()
    local total, priced, vendor = 0, 0, 0
    for bag = 0, NUM_BAG_SLOTS or 4 do
        local slots = (C_Container and C_Container.GetContainerNumSlots and C_Container.GetContainerNumSlots(bag)) or 0
        for slot = 1, slots do
            local i = C_Container.GetContainerItemInfo(bag, slot)
            if i and i.itemID then
                local n = i.stackCount or 1
                local p = self:Price(i.itemID)
                if p then total = total + p * n; priced = priced + 1 end
                local info = (C_Item and C_Item.GetItemInfo) or GetItemInfo
                local okV, sell = pcall(function() return select(11, info(i.itemID)) end)
                if okV and type(sell) == "number" then vendor = vendor + sell * n end
            end
        end
    end
    return total, priced, vendor
end

------------------------------------------------------------------ selling
-- The item in the sell slot (classic auction house): name, count, itemID.
function AH:SellItem()
    if GetAuctionSellItemInfo then
        local ok, name, _, count, _, _, _, _, _, _, itemID = pcall(GetAuctionSellItemInfo)
        if ok and name then
            if not itemID and GetAuctionSellItemLink then itemID = ItemIDFromLink(GetAuctionSellItemLink()) end
            return name, count or 1, itemID
        end
    end
end

-- A price just under the cheapest listing (1 copper less per item), for a stack of `count`.
function AH:Suggest(itemID, count)
    local p = self:Price(itemID)
    if not p then return nil end
    local unit = math.max(1, p - 1)
    return unit * (count or 1), unit
end

-- Fill in the classic auction house's price boxes with our suggestion.
function AH:UsePrice()
    local name, count, itemID = self:SellItem()
    local total = itemID and self:Suggest(itemID, count)
    if not total then ns.Print("No price known for that yet: scan, or search for it first."); return end
    if MoneyInputFrame_SetCopper and StartPrice and BuyoutPrice then
        MoneyInputFrame_SetCopper(BuyoutPrice, total)
        MoneyInputFrame_SetCopper(StartPrice, math.max(1, math.floor(total * 0.95)))
        ns.Print("Price set: %s buyout for %d %s. Click Create Auction to post it.", Money(total), count, name)
    else
        ns.Print("Suggested buyout: %s for %d %s.", Money(total), count, name)
    end
end

------------------------------------------------------------------ the panel
function AH:Panel()
    if self.panel then return self.panel end
    local f = ns.UI.Panel("CosmiksQLAuction")
    f:SetSize(240, 170)
    f:SetFrameStrata("HIGH")
    f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    f.title:SetPoint("TOPLEFT", 10, -8)
    f.title:SetText(ns.UI.TITLE .. "  |cffaaaaaaPrices|r")
    ns.UI.Divider(f, -26)
    f.scan = ns.UI.Button(f, "Scan all prices", 220, 22, function() AH:FullScan() end,
        "Reads every auction once and saves the prices. The game allows this about every 15 minutes.")
    f.scan:SetPoint("TOPLEFT", 10, -34)
    f.bar = CreateFrame("StatusBar", nil, f)
    f.bar:SetPoint("TOPLEFT", 10, -60)
    f.bar:SetSize(220, 8)
    f.bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
    f.bar:SetStatusBarColor(ns.UI.GREEN[1], ns.UI.GREEN[2], ns.UI.GREEN[3])
    f.bar:SetMinMaxValues(0, 1)
    f.status = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.status:SetPoint("TOPLEFT", 10, -74)
    f.status:SetWidth(220)
    f.status:SetJustifyH("LEFT")
    f.sell = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.sell:SetPoint("TOPLEFT", 10, -102)
    f.sell:SetWidth(220)
    f.sell:SetJustifyH("LEFT")
    f.use = ns.UI.Button(f, "Use this price", 220, 20, function() AH:UsePrice() end,
        "Fills in the buyout (and a slightly lower starting bid). You still click Create Auction.")
    f.use:SetPoint("BOTTOMLEFT", 10, 10)
    f:Hide()
    self.panel = f
    return f
end

function AH:UpdatePanel()
    local f = self.panel
    if not (f and f:IsShown()) then return end
    local store = self:Store()
    local s = self.scanning
    if s then
        f.bar:SetValue(s.total and s.total > 0 and s.i / s.total or 0)
        f.status:SetText(s.total and string.format("Scanning: %d / %d", s.i, s.total) or "Waiting for the game...")
        f.scan:SetText("Scanning...")
    else
        f.bar:SetValue(0)
        local items = 0
        for _ in pairs(store.prices) do items = items + 1 end
        local total, priced = self:BagValue()
        f.status:SetText(string.format("%d prices saved%s\nYour bags: %s at auction (%d items priced)", items,
            store.lastFull and (", last full scan " .. Ago(store.lastFull)) or "", Money(total), priced))
        f.scan:SetText(self:CanFullScan() and "Scan all prices" or "Scan all prices (wait)")
    end
end

function AH:UpdateSell()
    local f = self.panel
    if not (f and f:IsShown()) then return end
    local name, count, itemID = self:SellItem()
    if name and itemID then
        local total, unit = self:Suggest(itemID, count)
        if total then
            f.sell:SetText(string.format("Selling %d %s:\nsuggest %s (%s each)", count, name, Money(total), Money(unit)))
            f.use:Show()
        else
            f.sell:SetText("Selling " .. name .. ": no price yet. Search for it, or scan.")
            f.use:Hide()
        end
    else
        f.sell:SetText("Put an item in the sell slot for a suggested price.")
        f.use:Hide()
    end
end

------------------------------------------------------------------ the price list (anywhere)
-- /cql prices: search your saved prices by name, or (with nothing typed) see what's in your bags
-- with prices, most valuable first.
local LIST_ROWS = 12

-- Saved prices whose item name contains the text: { { id, name, price, time, count? }, ... }.
function AH:Find(text)
    local store = self:Store()
    local out = {}
    local q = (text or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
    if q == "" then
        -- Your bags, grouped by item.
        local have = {}
        for bag = 0, NUM_BAG_SLOTS or 4 do
            local slots = (C_Container and C_Container.GetContainerNumSlots and C_Container.GetContainerNumSlots(bag)) or 0
            for slot = 1, slots do
                local i = C_Container.GetContainerItemInfo(bag, slot)
                if i and i.itemID then have[i.itemID] = (have[i.itemID] or 0) + (i.stackCount or 1) end
            end
        end
        for id, n in pairs(have) do
            local e = store.prices[id]
            if e then out[#out + 1] = { id = id, name = e.nm or ItemName(id) or ("item " .. id), price = e.p, t = e.t, count = n } end
        end
        table.sort(out, function(a, b) return a.price * a.count > b.price * b.count end)
        return out, true
    end
    for id, e in pairs(store.prices) do
        local name = e.nm or ItemName(id)
        if name and name:lower():find(q, 1, true) then
            out[#out + 1] = { id = id, name = name, price = e.p, t = e.t }
        end
    end
    -- Names that start with the text first, then alphabetical.
    table.sort(out, function(a, b)
        local as, bs = a.name:lower():sub(1, #q) == q, b.name:lower():sub(1, #q) == q
        if as ~= bs then return as end
        return a.name < b.name
    end)
    return out, false
end

function AH:ListWindow()
    if self.list then return self.list end
    local f = ns.UI.Panel("CosmiksQLPrices")
    f:SetSize(380, 92 + LIST_ROWS * 20)
    f:SetPoint("CENTER", 0, 60)
    f:SetFrameStrata("DIALOG")
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    f.title:SetPoint("TOPLEFT", 12, -8)
    f.title:SetText(ns.UI.TITLE .. "  |cffaaaaaaAuction prices|r")
    ns.UI.Close(f, function() f:Hide() end)
    f.box = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
    f.box:SetSize(350, 20)
    f.box:SetPoint("TOPLEFT", 16, -32)
    f.box:SetAutoFocus(true)
    f.box:SetScript("OnTextChanged", function() AH:RefreshList() end)
    f.box:SetScript("OnEscapePressed", function() f:Hide() end)
    f.hint = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    f.hint:SetPoint("TOPLEFT", 12, -58)
    f.hint:SetWidth(356)
    f.hint:SetJustifyH("LEFT")
    f.rows = {}
    for i = 1, LIST_ROWS do
        local r = CreateFrame("Button", nil, f)
        r:SetSize(356, 20)
        r:SetPoint("TOPLEFT", 12, -74 - (i - 1) * 20)
        r:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
        r.name = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        r.name:SetPoint("LEFT", 4, 0)
        r.name:SetWidth(170)
        r.name:SetJustifyH("LEFT")
        r.name:SetWordWrap(false)
        r.price = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        r.price:SetPoint("RIGHT", -4, 0)
        r.price:SetJustifyH("RIGHT")
        -- Hover: the item's own tooltip (with our price line).
        r:SetScript("OnEnter", function(self)
            if self.id and GameTooltip.SetItemByID then
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetItemByID(self.id)
                GameTooltip:Show()
            end
        end)
        r:SetScript("OnLeave", GameTooltip_Hide)
        r:Hide()
        f.rows[i] = r
    end
    if UISpecialFrames then table.insert(UISpecialFrames, "CosmiksQLPrices") end
    f:Hide()
    self.list = f
    return f
end

function AH:RefreshList()
    local f = self.list
    if not f then return end
    local results, bags = self:Find(f.box:GetText())
    for i, r in ipairs(f.rows) do
        local e = results[i]
        r.id = e and e.id
        if e then
            r.name:SetText(e.name .. (e.count and ("  |cff888888x" .. e.count .. "|r") or ""))
            local each = Money(e.price)
            r.price:SetText((e.count and e.count > 1) and (Money(e.price * e.count) .. "  |cff888888(" .. each .. " each, " .. Ago(e.t) .. ")|r")
                or (each .. "  |cff888888" .. Ago(e.t) .. "|r"))
            r:Show()
        else
            r:Hide()
        end
    end
    local store = self:Store()
    local saved = 0
    for _ in pairs(store.prices) do saved = saved + 1 end
    if saved == 0 then
        f.hint:SetText("No prices yet. Visit an auctioneer and press Scan all prices (or just browse).")
    elseif bags then
        local total = 0
        for _, e in ipairs(results) do total = total + e.price * e.count end
        f.hint:SetText(string.format("|cff3fe066Your bags:|r %s at auction. Type an item name to look up any price (%d saved).", Money(total), saved))
    else
        f.hint:SetText(#results == 0 and "No saved price matches that name." or string.format("%d match%s.", #results, #results == 1 and "" or "es"))
    end
end

function AH:ToggleList()
    local f = self:ListWindow()
    if f:IsShown() then f:Hide() else f:Show(); f.box:SetText(""); self:RefreshList() end
end

function AH:OnOpen()
    if not ns.db.ah.on then return end
    local f = self:Panel()
    local host = AuctionHouseFrame or AuctionFrame
    f:ClearAllPoints()
    if host then f:SetPoint("TOPLEFT", host, "TOPRIGHT", 6, 0) else f:SetPoint("CENTER", 0, 0) end
    f:Show()
    self:UpdatePanel()
    self:UpdateSell()
end

function AH:OnClose()
    if self.panel then self.panel:Hide() end
    if self.scanning and not self.scanning.total then self.scanning = nil end
end

function AH:Toggle()
    local db = select(2, self:Store())
    db.on = not db.on
    ns.Print("Auction house prices %s.", ns.OnOff(db.on))
    if not db.on then self:OnClose() end
end

-- /cql ah debug: which auction house this client has and what we've saved.
function AH:Debug()
    local store = self:Store()
    local items = 0
    for _ in pairs(store.prices) do items = items + 1 end
    local out = {
        string.format("auction house kind: %s, full scan allowed now: %s", tostring(self:Kind()), tostring(self:CanFullScan())),
        string.format("realm key: %s, prices saved: %d, last full scan: %s", self:Key(), items, store.lastFull and Ago(store.lastFull) or "never"),
        string.format("last scan read %s auctions", tostring(self.lastScanCount)),
    }
    ns.db.ahDebug = out
    for _, l in ipairs(out) do ns.Print("%s", l) end
    ns.Print("Saved. Type /reload so it's written to your settings file.")
end

function AH:Enable()
    self:Store()
    self:HookTooltips()
    local f = CreateFrame("Frame")
    for _, e in ipairs({ "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED", "AUCTION_ITEM_LIST_UPDATE", "NEW_AUCTION_UPDATE",
        "REPLICATE_ITEM_LIST_UPDATE", "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED", "COMMODITY_SEARCH_RESULTS_UPDATED",
        "BAG_UPDATE_DELAYED" }) do
        pcall(f.RegisterEvent, f, e)
    end
    f:SetScript("OnEvent", function(_, event, a)
        if not ns.db.ah.on then return end
        if event == "AUCTION_HOUSE_SHOW" then AH:OnOpen()
        elseif event == "AUCTION_HOUSE_CLOSED" then AH:OnClose()
        elseif event == "AUCTION_ITEM_LIST_UPDATE" then AH:OnClassicPage()
        elseif event == "REPLICATE_ITEM_LIST_UPDATE" then AH:OnFullResults()
        elseif event == "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" then AH:OnModernBrowse()
        elseif event == "COMMODITY_SEARCH_RESULTS_UPDATED" then AH:OnModernSearch(a)
        elseif event == "NEW_AUCTION_UPDATE" then AH:UpdateSell()
        elseif event == "BAG_UPDATE_DELAYED" then AH:UpdatePanel() end
    end)
    f:SetScript("OnUpdate", function()
        if AH.scanning and AH.scanning.total then AH:ScanStep() end
    end)
end
