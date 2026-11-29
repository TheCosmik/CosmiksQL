-- Reveal unexplored areas (on by default; Options > Display, or /cql reveal): the world map shows
-- every part of a zone, not only the parts you've been to. Unexplored parts are drawn a little
-- darker so you can still tell them apart.
--
-- The game has no API for unexplored map art, so the pieces come from its own map tables
-- (Routes/MapReveal.lua, dev/tools/build-mapreveal.js). Each zone's map is made of overlays; the
-- ones C_MapExplorationInfo says you've explored are already drawn by the game, the rest are
-- drawn here, laid out the same way the game lays out its own (256-pixel tiles).
local _, ns = ...
local R = { textures = {} }
ns.MapReveal = R

local TILE = 256
local TINT = 0.72 -- unexplored parts a little darker

local function Canvas()
    if not WorldMapFrame then return nil end
    local ok, c = pcall(WorldMapFrame.GetCanvas, WorldMapFrame)
    return ok and c or nil
end

-- Overlays you've explored on this map, by their spot: { ["offsetX:offsetY"] = fileDataIDs }.
function R:Explored(map)
    local out = {}
    if not (C_MapExplorationInfo and C_MapExplorationInfo.GetExploredMapTextures) then return out end
    local ok, list = pcall(C_MapExplorationInfo.GetExploredMapTextures, map)
    if not ok or type(list) ~= "table" then return out end
    for _, t in ipairs(list) do
        if type(t) == "table" and t.offsetX then out[t.offsetX .. ":" .. t.offsetY] = t.fileDataIDs or true end
    end
    return out
end

-- The overlays to draw for a map: the ones in the data you haven't explored.
function R:Missing(map)
    local data = ns.MapRevealData and ns.MapRevealData[map]
    if not data then return {} end
    local explored, out = self:Explored(map), {}
    for _, o in ipairs(data) do
        if not explored[o[3] .. ":" .. o[4]] then out[#out + 1] = o end
    end
    return out
end

-- The frame the pieces sit in: the size of the map art, stretched over the map canvas.
function R:Holder(canvas, map)
    local f = self.holder
    if not f then
        f = CreateFrame("Frame", nil, canvas)
        f:SetPoint("TOPLEFT", canvas, "TOPLEFT", 0, 0)
        self.holder = f
    end
    local w, h = 1002, 668 -- classic zone maps
    if C_Map and C_Map.GetMapArtLayers then
        local ok, layers = pcall(C_Map.GetMapArtLayers, map)
        if ok and type(layers) == "table" and layers[1] and layers[1].layerWidth then w, h = layers[1].layerWidth, layers[1].layerHeight end
    end
    f:SetSize(w, h)
    local okW, cw = pcall(canvas.GetWidth, canvas)
    f:SetScale((okW and type(cw) == "number" and cw > 0) and (cw / w) or 1)
    -- Same level as the game's own explored pieces, so pins stay on top.
    local level
    if WorldMapFrame.EnumeratePinsByTemplate then
        local ok, iter = pcall(WorldMapFrame.EnumeratePinsByTemplate, WorldMapFrame, "MapExplorationPinTemplate")
        if ok and iter then for pin in iter do level = pin:GetFrameLevel(); break end end
    end
    if f.SetFrameLevel then f:SetFrameLevel(level or ((canvas.GetFrameLevel and canvas:GetFrameLevel() or 0) + 1)) end
    return f
end

local function Texture(f, i)
    local t = R.textures[i]
    if not t then
        t = f:CreateTexture(nil, "ARTWORK", nil, 0)
        R.textures[i] = t
    end
    return t
end

-- The smallest power of two at least this big (the game stores tiles at those sizes).
local function Pow2(n)
    local p = 16
    while p < n do p = p * 2 end
    return math.min(p, TILE)
end

function R:Refresh()
    local canvas = Canvas()
    local n = 0
    local map = canvas and WorldMapFrame:IsShown() and WorldMapFrame:GetMapID()
    if map and ns.db.mapReveal then
        local missing = self:Missing(map)
        if #missing > 0 then
            local f = self:Holder(canvas, map)
            f:Show()
            for _, o in ipairs(missing) do
                local width, height, ox, oy = o[1], o[2], o[3], o[4]
                local wide, tall = math.ceil(width / TILE), math.ceil(height / TILE)
                for row = 1, tall do
                    local ph = (row < tall) and TILE or (height % TILE == 0 and TILE or height % TILE)
                    for col = 1, wide do
                        local pw = (col < wide) and TILE or (width % TILE == 0 and TILE or width % TILE)
                        local file = o[4 + (row - 1) * wide + col]
                        if file then
                            n = n + 1
                            local t = Texture(f, n)
                            t:SetTexture(file)
                            t:SetSize(pw, ph)
                            t:SetTexCoord(0, pw / Pow2(pw), 0, ph / Pow2(ph))
                            t:ClearAllPoints()
                            t:SetPoint("TOPLEFT", f, "TOPLEFT", ox + TILE * (col - 1), -(oy + TILE * (row - 1)))
                            t:SetVertexColor(TINT, TINT, TINT)
                            t:Show()
                        end
                    end
                end
            end
        end
    end
    for i = n + 1, #self.textures do self.textures[i]:Hide() end
    if n == 0 and self.holder then self.holder:Hide() end
    self.shownTiles = n
end

function R:Toggle()
    ns.db.mapReveal = not ns.db.mapReveal
    ns.Print("Revealing unexplored map areas %s.", ns.OnOff(ns.db.mapReveal))
    if self.mapCheck then self.mapCheck:Update() end
    self:Refresh()
end

-- /cql reveal debug: does our data line up with what this client says you've explored?
function R:Debug()
    local out = {}
    local map = C_Map.GetBestMapForUnit("player")
    local data = map and ns.MapRevealData and ns.MapRevealData[map]
    local explored = map and self:Explored(map) or {}
    local ex, matched = 0, 0
    for key, files in pairs(explored) do
        ex = ex + 1
        for _, o in ipairs(data or {}) do
            if o[3] .. ":" .. o[4] == key then
                matched = matched + 1
                if type(files) == "table" and files[1] and files[1] ~= o[5] then out[#out + 1] = "  different art at " .. key end
                break
            end
        end
    end
    table.insert(out, 1, string.format("map %s: %d pieces in our data, %d explored, %d of those match our data",
        tostring(map), data and #data or 0, ex, matched))
    ns.db.revealDebug = out
    for _, l in ipairs(out) do ns.Print("%s", l) end
    ns.Print("Saved. Type /reload so it's written to your settings file.")
end

-- A "Show unexplored" check box in the world map's top-right corner, so it can be flipped right
-- there (the same setting as in Options).
function R:MapToggle()
    if self.mapCheck or not WorldMapFrame then return end
    local parent = WorldMapFrame.ScrollContainer or WorldMapFrame
    local holder = CreateFrame("Frame", nil, WorldMapFrame, BackdropTemplateMixin and "BackdropTemplate" or nil)
    holder:SetSize(132, 22)
    holder:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -6, -6)
    holder:SetFrameStrata("HIGH")
    ns.UI.Skin(holder, 0.8)
    local row = ns.UI.Check(holder, "Show unexplored", "Show the parts of the map you haven't explored yet (a little darker). Same as Options > Display > Reveal unexplored areas.",
        function() return ns.db.mapReveal end, function() R:Toggle(); if ns.Options and ns.Options.rows then ns.Options:Update() end end)
    row:SetPoint("LEFT", holder, "LEFT", 6, 0)
    row:SetWidth(120)
    self.mapCheck = row
end

function R:Enable()
    if not WorldMapFrame then return end
    self:MapToggle()
    local function Again() if WorldMapFrame:IsShown() then R:Refresh() end end
    WorldMapFrame:HookScript("OnShow", function() R:Refresh() end)
    for _, method in ipairs({ "OnMapChanged", "OnCanvasSizeChanged" }) do
        if WorldMapFrame[method] then hooksecurefunc(WorldMapFrame, method, Again) end
    end
    local f = CreateFrame("Frame")
    pcall(f.RegisterEvent, f, "MAP_EXPLORATION_UPDATED")
    f:SetScript("OnEvent", Again)
end
