-- Fishing waters on the world map (farm routes ticket 22): one mark per water (a zone's open water or a subzone's own),
-- on zone maps and continent maps, coloured by how it fishes at the player's Fishing (with pole, lure and gear):
-- green nothing gets away (few fish do where unconfirmed: the fastest skill-ups), yellow some fish get
-- away (slower skill-ups, better fish), faint red too hard ("needs Fishing N"). Skill-ups come from catches only, in any water, up to 300.
-- - When: with a fish picked on the Farming tab, only the waters where that fish bites; with none picked, every water
--   after "Show on world map" on the Farming card, until the map closes. Nothing for characters without Fishing.
-- - A mark sits on its water's shore spot nearest the middle of its spots. Hover: the water, its skills and fish.
--   Click: the game's map pin on that water's shore spot nearest the player. The Farming card's water has a white ring.
-- Reads FishingSpots.lua (ns.FishingSpots); never changes the plan or the Farming tab.
local _, ns = ...

local floor, format, max = math.floor, string.format, math.max
local pairs, ipairs, type, tostring = pairs, ipairs, type, tostring

local FM = {}
ns.FishingMap = FM

local REFRESH = 0.5
local SIZE = { zone = 15, continent = 10 }      -- UI units across a mark
local COLOURS = {
    green = { 0.24, 0.88, 0.24, 1 },
    yellow = { 1, 0.82, 0.1, 1 },
    red = { 0.86, 0.24, 0.24, 0.5 },
}
local EDGE = { 0.06, 0.05, 0.03, 0.9 }
local DISC = 'Interface\\CHARACTERFRAME\\TempPortraitAlphaMask'
local CONTINENT_OF_INSTANCE = { [0] = 1415, [1] = 1414 }   -- Eastern Kingdoms, Kalimdor

local function call(fn, ...)
    if type(fn) ~= 'function' then return nil end
    local ok, a, b, c = pcall(fn, ...)
    if ok then return a, b, c end
end
local function finite(v) return ns.FishingSpots.Finite(v) end
local function defaultWorld() return ns.FishingSpots.DefaultWorld() end

-- ---------------------------------------------------------------- which marks, where (no game frames: replays test it)

-- A continent map's frame: world position -> map percent, from three of its corners (any axes, any orientation).
local frames = {}
local function continentFrame(map, world)
    local key = tostring(map) .. ':' .. tostring(world)
    local f = frames[key]
    if f ~= nil then return f or nil end
    local i0, x0, y0 = call(world, map, 0, 0)
    local i1, x1, y1 = call(world, map, 100, 0)
    local i2, x2, y2 = call(world, map, 0, 100)
    f = false
    if i0 ~= nil and i0 == i1 and i0 == i2 and finite(x0) and finite(x1) and finite(x2) then
        local ax, ay, bx, by = x1 - x0, y1 - y0, x2 - x0, y2 - y0
        local det = ax * by - ay * bx
        if det ~= 0 then f = { instance = i0, x0 = x0, y0 = y0, ax = ax, ay = ay, bx = bx, by = by, det = det } end
    end
    frames[key] = f
    return f or nil
end
local function onContinent(f, world, zone, x, y)
    local i, wx, wy = call(world, zone, x, y)
    if i == nil or i ~= f.instance or not finite(wx) then return nil end
    local dx, dy = wx - f.x0, wy - f.y0
    local a = (dx * f.by - dy * f.bx) / f.det
    local b = (f.ax * dy - f.ay * dx) / f.det
    if a < 0 or a > 1 or b < 0 or b > 1 then return nil end
    return a * 100, b * 100
end

-- The marks for one map view. v: map (shown map), continent (true for a continent map), skill (Fishing with boosts),
-- rank (without), item (picked fish or nil), all (every water, after "Show on world map"), position (player), world.
-- Each mark: x, y (percent of the shown map), colour, water (FishingSpots.Waters entry), ring (the card's water).
function FM.Marks(view)
    local v = view
    local FS = ns.FishingSpots
    if not (FS and FS.Waters and type(v) == 'table' and type(v.map) == 'number' and type(v.skill) == 'number') then
        return {}
    end
    if v.item == nil and not v.all then return {} end
    local world = v.world or defaultWorld()
    local f = v.continent and continentFrame(v.map, world)
    if v.continent and not f then return {} end
    local card = v.position and FS.Card(v.item, v.skill, v.position, world, v.rank)
    local out = {}
    for _, water in ipairs(FS.Waters()) do
        if v.item == nil or FS.Share(water.place, v.item) then
            local x, y
            if f then x, y = onContinent(f, world, water.zone_id, water.x, water.y)
            elseif water.zone_id == v.map then x, y = water.x, water.y end
            if x then
                out[#out + 1] = { x = x, y = y, water = water, colour = FS.Colour(water.place, v.skill),
                    ring = card and not card.elsewhere and card.zone_id == water.zone_id and card.place == water.place.name
                        or false }
            end
        end
    end
    return out
end

-- The hover text of a mark: title and lines.
function FM.Tooltip(mark, item, skill)
    local FS, water = ns.FishingSpots, mark.water
    local p = water.place
    local lines = { 'Catches from Fishing ' .. max(p.catch_from, 1) .. '; ' .. FS.GetawayText(p) .. '.' }
    if mark.colour == 'green' then
        lines[2] = p.getaways_unconfirmed and 'Green: few fish get away (unconfirmed). Fast skill-ups.'
            or 'Green: every cast catches fish. Fastest skill-ups.'
    elseif mark.colour == 'yellow' then
        lines[2] = 'Yellow: some fish get away. Slower skill-ups, better fish.'
    else
        lines[2] = 'Red: too hard, needs Fishing ' .. p.catch_from .. ' (you have ' .. tostring(skill or 0) .. ').'
    end
    if item ~= nil then
        local share = FS.Share(p, item)
        if share then lines[#lines + 1] = FS.NameOf(item) .. ' ' .. share .. ' of catches.' end
    end
    lines[#lines + 1] = FS.FishList(p)
    if mark.ring then lines[#lines + 1] = 'The Farming card\'s water.' end
    lines[#lines + 1] = 'Click: pin the spot nearest you.'
    return FS.PlaceName(p, water.zone), lines
end

-- ---------------------------------------------------------------- what to show now

-- all: every water is marked, after "Show on world map", until the map closes.
local shown = { all = false }

-- The first picked fish on the Farming tab, or nil.
local function pickedFish()
    local FS, B = ns.FishingSpots, ns.FarmingBrowser
    for _, m in ipairs(B and type(B.selected) == 'table' and B.selected or {}) do
        if type(m) == 'table' and m.id and FS.Gives(m.id) then return m.id end
    end
end
FM.PickedFish = pickedFish

local function playerPosition()
    return call(ns.Retail and ns.Retail.Client and ns.Retail.Client.PlayerPosition)
end

-- The player's continent map, by the map's parents, else by world instance.
local function playerContinent()
    local p = playerPosition()
    local map = type(p) == 'table' and p.mapID
    local continentType = type(Enum) == 'table' and type(Enum.UIMapType) == 'table' and Enum.UIMapType.Continent or 2
    for _ = 1, 6 do
        local info = type(map) == 'number' and call(C_Map and C_Map.GetMapInfo, map)
        if type(info) ~= 'table' then break end
        if info.mapType == continentType then return map end
        map = info.parentMapID
    end
    if type(p) == 'table' and type(p.mapID) == 'number' and p.x then
        local i = call(defaultWorld(), p.mapID, p.x * 100, p.y * 100)
        return CONTINENT_OF_INSTANCE[i]
    end
end

-- "Show on world map" on the Farming card: opens the world map on the player's continent with every water marked,
-- until the map closes. False without Fishing or a world map.
function FM.ShowAll()
    local FS = ns.FishingSpots
    if not (FS and FS.FishingSkill() and WorldMapFrame) then return false end
    FM.HookMap()
    shown.all = true
    -- In combat the map is left for the player to open (opening it from an addon then can be blocked); the marks are
    -- there when they do.
    if call(InCombatLockdown) then return true end
    if not WorldMapFrame:IsShown() then
        if type(ToggleWorldMap) == 'function' then call(ToggleWorldMap)
        elseif type(ShowUIPanel) == 'function' then call(ShowUIPanel, WorldMapFrame) end
    end
    local continent = playerContinent()
    if continent then call(WorldMapFrame.SetMapID, WorldMapFrame, continent) end
    FM.Update()
    return true
end

-- ---------------------------------------------------------------- drawing

local pool, drawnKey = {}, nil
local hover = {}     -- the picked fish and skill the marks were drawn for, for their tooltips

-- Closing the map ends "Show on world map" at once (the redraw only runs twice a second).
local hooked = false
function FM.HookMap()
    if hooked or not (WorldMapFrame and WorldMapFrame.HookScript) then return end
    hooked = true
    WorldMapFrame:HookScript('OnHide', function() shown.all = false end)
end

local function hideAll()
    for _, b in ipairs(pool) do b:Hide() end
    drawnKey = nil
end

local function onEnter(self)
    if not (GameTooltip and self.mark) then return end
    local title, lines = FM.Tooltip(self.mark, hover.item, hover.skill)
    GameTooltip:SetOwner(self, 'ANCHOR_RIGHT')
    GameTooltip:SetText(title, 1, 0.82, 0)
    for _, line in ipairs(lines) do GameTooltip:AddLine(line, 1, 1, 1, true) end
    GameTooltip:Show()
end
local function onLeave() if GameTooltip then GameTooltip:Hide() end end
local function onClick(self)
    local FS, mark = ns.FishingSpots, self.mark
    if not (FS and mark) then return end
    local x, y = FS.NearestSpot(mark.water, playerPosition())
    FS.Pin({ zone_id = mark.water.zone_id, x = x, y = y })
end

local function disc(b, layer, sub)
    local t = b:CreateTexture(nil, layer, nil, sub)
    t:SetTexture(DISC)
    t:SetPoint('CENTER', b, 'CENTER', 0, 0)
    return t
end
local function button(canvas, i)
    local b = pool[i]
    if b then return b end
    b = CreateFrame('Button', nil, canvas)
    b.ring = disc(b, 'ARTWORK', 0)
    b.ring:SetVertexColor(1, 1, 1, 0.95)
    b.edge = disc(b, 'ARTWORK', 1)
    b.edge:SetVertexColor(EDGE[1], EDGE[2], EDGE[3], EDGE[4])
    b.core = disc(b, 'OVERLAY', 0)
    b:SetScript('OnEnter', onEnter)
    b:SetScript('OnLeave', onLeave)
    b:SetScript('OnClick', onClick)
    pool[i] = b
    return b
end

-- The map canvas, its scale (marks keep their size on screen at any zoom) and continent test: QuestMap's own.
local function canvasOf(frame) local QM = ns.QuestMap return QM and QM.CanvasOf and QM.CanvasOf(frame) end
local function perUiUnit(canvas) local QM = ns.QuestMap return QM and QM.PerUiUnit and QM.PerUiUnit(canvas) or 1 end
local function isContinent(map)
    local QM = ns.QuestMap
    if QM and QM.IsContinent then return QM.IsContinent(map) end
    local info = call(C_Map and C_Map.GetMapInfo, map)
    return type(info) == 'table' and type(info.mapType) == 'number' and info.mapType <= 2
end
-- Red under yellow under green, the card's water on top.
local ORDER = { red = 1, yellow = 2, green = 3 }
local function drawOrder(a, b)
    if a.ring ~= b.ring then return not a.ring end
    return (ORDER[a.colour] or 0) < (ORDER[b.colour] or 0)
end
local sort = table.sort

function FM.Update()
    local frame = WorldMapFrame
    if not (frame and frame:IsShown()) then
        shown.all = false
        if drawnKey then hideAll() end
        return
    end
    local FS = ns.FishingSpots
    local skill, rank
    if FS then skill, rank = FS.FishingSkill() end
    local item = skill and pickedFish()
    local map = call(frame.GetMapID, frame)
    if not (skill and type(map) == 'number' and (item ~= nil or shown.all)) then
        if drawnKey then hideAll() end
        return
    end
    local canvas = canvasOf(frame)
    local width, height = canvas and canvas:GetWidth() or 0, canvas and canvas:GetHeight() or 0
    if width <= 0 or height <= 0 then
        if drawnKey then hideAll() end
        return
    end
    FM.HookMap()
    local position = playerPosition()
    local continent = isContinent(map)
    local scale = perUiUnit(canvas)
    local here = type(position) == 'table' and position.x and (floor(position.x * 50) .. ',' .. floor(position.y * 50)) or '-'
    local key = format('%d:%s:%s:%s:%s:%s:%d:%d:%d', map, tostring(skill), tostring(rank), tostring(item),
        tostring(shown.all), here, floor(width), floor(height), floor(scale * 20 + 0.5))
    if key == drawnKey then return end
    drawnKey = key
    hover.item, hover.skill = item, skill
    local marks = FM.Marks({ map = map, continent = continent, skill = skill, rank = rank, item = item,
        all = item == nil and shown.all, position = position })
    local level = canvas:GetFrameLevel()
    local manager = call(frame.GetPinFrameLevelsManager, frame)
    local highlight = manager and call(manager.GetValidFrameLevel, manager, 'PIN_FRAME_LEVEL_MAP_HIGHLIGHT')
    if type(highlight) == 'number' then level = max(level, highlight) end
    local size = (continent and SIZE.continent or SIZE.zone) * scale
    sort(marks, drawOrder)
    for i, m in ipairs(marks) do
        local b = button(canvas, i)
        local c = COLOURS[m.colour] or COLOURS.red
        local s = m.colour == 'red' and size * 0.8 or size
        b:SetParent(canvas)
        b:SetFrameLevel(level + 11 + (m.ring and 1 or 0))
        b:SetSize(s, s)
        b.ring:SetSize(s * 1.7, s * 1.7)
        b.ring:SetShown(m.ring)
        b.edge:SetSize(s, s)
        b.edge:SetAlpha(m.colour == 'red' and 0.5 or 1)
        b.core:SetSize(s * 0.72, s * 0.72)
        b.core:SetVertexColor(c[1], c[2], c[3], c[4])
        b.mark = m
        b:ClearAllPoints()
        b:SetPoint('CENTER', canvas, 'TOPLEFT', m.x * width / 100, -m.y * height / 100)
        b:Show()
    end
    for i = #marks + 1, #pool do pool[i]:Hide() end
end

local worker = type(CreateFrame) == 'function' and call(CreateFrame, 'Frame')
if worker and worker.SetScript then
    local elapsed = 0
    worker:SetScript('OnUpdate', function(_, dt)
        elapsed = elapsed + (dt or 0)
        if elapsed >= REFRESH then elapsed = 0; pcall(FM.Update) end
    end)
end
