-- Fast auto-loot: with the game's auto loot on, take everything the moment a corpse opens and
-- never show the loot window. If anything is left (bags full, a bind-on-pickup confirmation),
-- the normal loot window is shown so nothing is lost. /cql fastloot turns it off.
local _, ns = ...
local L = { open = false, handled = false }
ns.FastLoot = L

-- Auto loot is "on" when the setting is on and the auto-loot modifier isn't held, or the other way round.
local function AutoLootActive()
    local setting = GetCVarBool and GetCVarBool("autoLootDefault")
    local toggled = IsModifiedClick and IsModifiedClick("AUTOLOOTTOGGLE")
    return (setting and not toggled) or (not setting and toggled)
end

local function LootAll()
    for i = GetNumLootItems(), 1, -1 do
        local ok, _, _, _, _, _, locked = pcall(GetLootSlotInfo, i)
        if ok and not locked then LootSlot(i) end
    end
end

-- The loot window's own handler, called only when there's something left to show.
local defaultHandler
local function ShowDefault(...)
    if defaultHandler then pcall(defaultHandler, LootFrame, "LOOT_OPENED", ...) end
end

function L:Enable()
    local f = CreateFrame("Frame")
    f:RegisterEvent("LOOT_READY")
    f:RegisterEvent("LOOT_OPENED")
    f:RegisterEvent("LOOT_CLOSED")

    -- Take over LOOT_OPENED from the loot window so it only appears when needed. If the client's
    -- loot window doesn't work that way, leave it alone (looting is still instant, it may flash).
    if LootFrame and LootFrame.GetScript and LootFrame.IsEventRegistered
        and LootFrame:IsEventRegistered("LOOT_OPENED") and LootFrame:GetScript("OnEvent") then
        defaultHandler = LootFrame:GetScript("OnEvent")
        LootFrame:UnregisterEvent("LOOT_OPENED")
    end

    f:SetScript("OnEvent", function(_, event, ...)
        if event == "LOOT_CLOSED" then
            L.open, L.handled = false, false
            return
        end
        local fast = ns.db.fastLoot and AutoLootActive()
        if event == "LOOT_READY" then
            if fast and not L.handled then
                L.handled = true
                LootAll()
            end
        elseif event == "LOOT_OPENED" then
            L.open = true
            if not fast then
                ShowDefault(...)
                return
            end
            if not L.handled then
                L.handled = true
                LootAll()
            end
            -- Whatever couldn't be taken gets the normal window.
            local args = { ... }
            C_Timer.After(0.3, function()
                if L.open and GetNumLootItems() > 0 then ShowDefault((unpack or table.unpack)(args)) end
            end)
        end
    end)
end
