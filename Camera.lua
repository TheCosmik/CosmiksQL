-- Camera snap-back (off by default; Options > Display, or /cql camera): when you look around by
-- holding left-click on the game world, letting go snaps the camera straight back to where it was
-- before, instead of it slowly drifting back behind your character.
--
-- How: on left-button down over the world the current camera is saved as camera view 5
-- (SaveView), and on release the game is told to go to view 5 (SetView) with the view blend set
-- to instant (CVar cameraViewBlendStyle 2). Turning it off puts the old blend setting back.
-- Holding right-click (steering) skips it.
local _, ns = ...
local C = {}
ns.Camera = C

local VIEW = 5
local CVAR = "cameraViewBlendStyle"

local function OverWorld()
    local f
    if GetMouseFoci then f = (GetMouseFoci() or {})[1] elseif GetMouseFocus then f = GetMouseFocus() end
    return f == nil or f == WorldFrame
end

local function RightDown() return IsMouseButtonDown and IsMouseButtonDown("RightButton") end

function C:ApplyBlend()
    if not (GetCVar and SetCVar) or GetCVar(CVAR) == nil then return end
    local db = ns.db
    if db.cameraSnap then
        if db.cameraBlendOrig == nil then db.cameraBlendOrig = GetCVar(CVAR) end
        if GetCVar(CVAR) ~= "2" then pcall(SetCVar, CVAR, "2") end
    elseif db.cameraBlendOrig ~= nil then
        pcall(SetCVar, CVAR, db.cameraBlendOrig)
        db.cameraBlendOrig = nil
    end
end

function C:OnDown(button)
    if button ~= "LeftButton" or not ns.db.cameraSnap then return end
    if not (SaveView and SetView) or not OverWorld() or RightDown() then return end
    pcall(SaveView, VIEW)
    self.downAt = GetTime()
end

-- Every release snaps back, however quick the drag: after a plain click the camera hasn't moved,
-- so going back to the view saved a moment ago changes nothing you can see.
function C:OnUp(button)
    if button ~= "LeftButton" or not self.downAt then return end
    self.downAt = nil
    if not ns.db.cameraSnap or RightDown() then return end
    pcall(SetView, VIEW)
end

function C:Toggle()
    ns.db.cameraSnap = not ns.db.cameraSnap
    self:ApplyBlend()
    ns.Print("Camera snap-back %s.%s", ns.OnOff(ns.db.cameraSnap),
        ns.db.cameraSnap and " Look around with left-click; let go and the camera jumps back." or "")
end

function C:Enable()
    self:ApplyBlend()
    local f = CreateFrame("Frame")
    pcall(f.RegisterEvent, f, "GLOBAL_MOUSE_DOWN")
    pcall(f.RegisterEvent, f, "GLOBAL_MOUSE_UP")
    f:SetScript("OnEvent", function(_, event, button)
        if event == "GLOBAL_MOUSE_DOWN" then C:OnDown(button) else C:OnUp(button) end
    end)
end
