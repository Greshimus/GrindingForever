-- Wayside nodes: on a Zone ring, a herb or ore node for one of the player's professions near the way to the current
-- step's Stop shows as one line under the current step ("Peacebloom, 40 yd to your left", "(+2 more nearby)" when there
-- are more) and as a pin on the minimap and the world map.
-- - Which nodes: GF's own node positions (ClassicGatheringLocations5 in Main.lua), only kinds the player's skill can
--   gather now, only professions whose "on the way" switch is on (on by default). Skinning gets no line.
-- - Near the way: within REACH yards of the stretch from the player to the current step's Stop. A node behind the
--   player (passed), past the Stop, or harvested in the last HIDE seconds (a respawn takes longer) drops out.
-- - Never changes the ring: it only reads the plan (RingPlan.Now) and the current step.
local _, ns = ...
local E, F = ns.Forever, ns.FarmingPlanner
if not (E and F) then return end

local abs, atan2, floor, max, sqrt, pi = math.abs, math.atan2, math.floor, math.max, math.sqrt, math.pi
local pairs, type, sort, format = pairs, type, table.sort, string.format

local W = {}
ns.WaysideNodes = W
local REACH, HIDE, GATHERED_YARDS = 60, 600, 15
-- The professions with Wayside nodes, and their pin icon.
local KINDS = {Herbalism = 'Interface\\Icons\\INV_Misc_Flower_02', Mining = 'Interface\\Icons\\INV_Ore_Copper_01'}

local function call(fn, ...)
    if type(fn) ~= 'function' then return nil end
    local r = {pcall(fn, ...)}
    if r[1] then return unpack(r, 2, 4) end
end
local function num(v) return type(v) == 'number' and v == v end

-- ---------------------------------------------------------------- switches (options page)
function W.Enabled(kind)
    local off = E.db and E.db.waysideOff
    return KINDS[kind] ~= nil and not (type(off) == 'table' and off[kind])
end
function W.SetEnabled(kind, on)
    if not (E.db and KINDS[kind]) then return end
    E.db.waysideOff = E.db.waysideOff or {}
    E.db.waysideOff[kind] = not on or nil
    W.shown = nil
    call(ns.UI and ns.UI.Refresh, true)
end

-- ---------------------------------------------------------------- geometry (yards east and south of the map's corner)
local sizes = {}
local function mapSize(mapID)
    if sizes[mapID] then return sizes[mapID][1], sizes[mapID][2] end
    local w, h = call(C_Map and C_Map.GetMapWorldSize, mapID)
    if not (num(w) and num(h) and w > 0 and h > 0) then
        local i, a, b = E.World(mapID, 0, 0)
        local j, c, d = E.World(mapID, 100, 100)
        if i and i == j and a and b and c and d then w, h = abs(d - b), abs(c - a) end
    end
    if num(w) and num(h) and w > 0 and h > 0 then sizes[mapID] = {w, h}; return w, h end
end

local function yardsTo(from, x, y, w, h) return (x - from.x) / 100 * w, (y - from.y) / 100 * h end

-- Where a point lies from the player facing `facing` (radians, 0 north, turning left): ahead, left, right, behind.
local function side(east, south, facing)
    if not num(facing) then return nil end
    local bearing = atan2(-east, -south)               -- measured like the game's facing: from north, turning west
    local rel = (bearing - facing + pi) % (2 * pi) - pi
    if abs(rel) <= pi / 4 then return 'ahead' end
    if abs(rel) >= 3 * pi / 4 then return 'behind you' end
    return rel > 0 and 'to your left' or 'to your right'
end

-- Whether (x, y) lies within `reach` yards of the stretch from the player (pos) to the Stop (to), neither behind the
-- player nor past the Stop. Returns its yards east and south of the player when it does.
local function along(pos, to, x, y, w, h, reach)
    local ex, ey = yardsTo(pos, to.x, to.y, w, h)
    local len2 = ex * ex + ey * ey
    local dx, dy = yardsTo(pos, x, y, w, h)
    local t = len2 > 0 and (dx * ex + dy * ey) / len2 or 0     -- 0 at the player, 1 at the Stop
    if t < 0 or t > 1 then return nil end
    local ox, oy = dx - t * ex, dy - t * ey
    if ox * ox + oy * oy <= reach * reach then return dx, dy end
end
-- Shared with Turn-in errands (TurnInErrands.lua), which find NPCs on the way the same way.
W.MapSize, W.YardsTo, W.Side, W.Along = mapSize, yardsTo, side, along

-- ---------------------------------------------------------------- what the player harvested lately
-- The node memory's harvests on this map in the last HIDE seconds, read once per look rather than once per node.
local function recentHarvests(mapID, now)
    local G, list = ns.GatheringObserver, {}
    if not num(now) then return list end
    for _, node in pairs(G and G.data and G.data.nodes or {}) do
        local p = node.position
        if p and p.mapID == mapID and num(node.lastHarvest) and now - node.lastHarvest <= HIDE then
            list[#list + 1] = p
        end
    end
    return list
end
local function harvestedNear(recent, x, y, w, h)
    for i = 1, #recent do
        local dx, dy = (recent[i].x - x) / 100 * w, (recent[i].y - y) / 100 * h
        if dx * dx + dy * dy <= GATHERED_YARDS * GATHERED_YARDS then return true end
    end
    return false
end

-- ---------------------------------------------------------------- the nodes near the way
-- s: the character (position {mapID, x, y} in map percent, skills); step: the current step (id, destination);
-- facing: radians or nil. Returns {name, kind, mapID, x, y, yards, side, more} for the node nearest the player, or nil.
function W.Find(s, step, facing, now)
    local pos, to = type(s) == 'table' and s.position, type(step) == 'table' and step.destination
    if type(pos) ~= 'table' or type(to) ~= 'table' or pos.mapID ~= to.mapID or not (num(pos.x) and num(to.x)) then return end
    local ring = ns.RingPlan and call(ns.RingPlan.Now)
    if not (ring and ring.places and step.id ~= nil and ring.places[step.id]) then return end
    local w, h = mapSize(pos.mapID)
    if not w then return end
    call(F.LoadKnown)
    local recent = recentHarvests(pos.mapID, now)
    local found = {}
    for kind in pairs(KINDS) do
        local skill = s.skills and s.skills[kind]
        local rank = type(skill) == 'table' and skill.rank or nil
        if num(rank) and rank > 0 and W.Enabled(kind) then
            for coord, id in pairs(F.known[kind] and F.known[kind][pos.mapID] or {}) do
                local meta = F.meta[id]
                if meta and meta.kind == kind and (meta.skill or 1) <= rank then
                    local x, y = F.Decode(coord)
                    local dx, dy = along(pos, to, x, y, w, h, REACH)
                    if dx and not harvestedNear(recent, x, y, w, h) then
                        found[#found + 1] = {name = meta.name, kind = kind, mapID = pos.mapID, x = x, y = y,
                            yards = sqrt(dx * dx + dy * dy), side = side(dx, dy, facing)}
                    end
                end
            end
        end
    end
    if not found[1] then return end
    sort(found, function(a, b) return a.yards < b.yards end)
    local best = found[1]
    best.more = #found - 1
    return best
end

-- "Peacebloom, 40 yd to your left": the name, the distance rounded to 5 yards, and the side.
function W.Where(hit)
    local yards = max(5, floor(hit.yards / 5 + 0.5) * 5)
    return format('%s, %d yd%s', hit.name, yards, hit.side and (' ' .. hit.side) or '')
end
-- The line under the current step: "Peacebloom, 40 yd to your left (+2 more nearby)".
function W.Text(hit)
    if not hit then return nil end
    local text = W.Where(hit)
    if (hit.more or 0) > 0 then text = text .. format(' (+%d more nearby)', hit.more) end
    return text
end

-- For the step list (Main.lua): the line for this step now, or nil. Remembers the step so the line keeps up as the
-- player moves; a nil step (no line wanted) stops that.
function W.Line(step)
    W.step = step
    W.hit, W.shown = nil, nil
    if not step then return nil end
    local s = E.state or call(E.Snapshot)
    local pos = call(E.CurrentPosition)
    if not (type(s) == 'table' and pos) or call(IsInInstance) then return nil end
    W.hit = W.Find({position = pos, skills = s.skills}, step, call(GetPlayerFacing), call(GetServerTime))
    W.shown = W.Text(W.hit)
    return W.shown
end

-- On the parchment step list, under the How line: "On the way:" in GF's teal (as "How:"), the line in the step's ink.
-- `shownIn` is the text the line is drawn in: while it is off screen the line stops following the player.
function W.Display(step, shownIn)
    W.shownIn = shownIn
    local text = W.Line(step)
    return text and ('|cff057361On the way:|r ' .. text) or nil
end

-- ---------------------------------------------------------------- pins (minimap and world map)
local minimapPin, worldPin
local function pinIcon(frame, size)
    local pin = CreateFrame('Frame', nil, frame)
    pin:SetSize(size, size)
    pin.icon = pin:CreateTexture(nil, 'OVERLAY')
    pin.icon:SetAllPoints()
    pin:Hide()
    return pin
end

local function placeMinimap(hit, pos)
    if not Minimap then return end
    local M = ns.KnownNodePins
    local w, h
    if hit and pos then w, h = mapSize(hit.mapID) end   -- not `hit and pos and mapSize(...)`: that keeps only w
    local radius = w and M and call(M.Range)
    local px, py
    if radius and M.Project and not call(IsIndoors) then
        local dx, dy = yardsTo(pos, hit.x, hit.y, w, h)
        local facing = call(GetCVar, 'rotateMinimap') == '1' and call(GetPlayerFacing) or 0
        px, py = M.Project(dx, -dy, Minimap:GetWidth(), Minimap:GetHeight(), radius, facing)
    end
    if not px then if minimapPin then minimapPin:Hide() end return end
    minimapPin = minimapPin or pinIcon(Minimap, 16)
    minimapPin:SetFrameLevel(Minimap:GetFrameLevel() + 6)
    minimapPin.icon:SetTexture(KINDS[hit.kind])
    minimapPin:ClearAllPoints()
    minimapPin:SetPoint('CENTER', Minimap, 'CENTER', px, py)
    minimapPin:Show()
end

local function placeWorld(hit)
    local frame = WorldMapFrame
    local canvas = frame and frame:IsShown() and frame.ScrollContainer and frame.ScrollContainer.Child
    if not (hit and canvas and call(frame.GetMapID, frame) == hit.mapID) then
        if worldPin then worldPin:Hide() end
        return
    end
    worldPin = worldPin or pinIcon(canvas, 22)
    worldPin:SetParent(canvas)
    worldPin:SetFrameLevel(canvas:GetFrameLevel() + 20)
    worldPin.icon:SetTexture(KINDS[hit.kind])
    worldPin:ClearAllPoints()
    worldPin:SetPoint('CENTER', canvas, 'TOPLEFT', hit.x / 100 * canvas:GetWidth(), -hit.y / 100 * canvas:GetHeight())
    worldPin:Show()
end

-- Every half second while the step list shows the line: follow the player; when the words change, the list redraws.
local ticker = CreateFrame and CreateFrame('Frame')
if ticker and ticker.SetScript then
    local age = 0
    ticker:SetScript('OnUpdate', function(_, delta)
        age = age + (delta or 0)
        if age < 0.5 then return end
        age = 0
        local onScreen = W.step and W.shownIn and call(W.shownIn.IsVisible, W.shownIn)
        if not onScreen then
            if W.hit then W.hit, W.shown = nil, nil end
        else
            local before = W.shown
            if W.Line(W.step) ~= before then call(ns.UI and ns.UI.Refresh, true) end
        end
        placeMinimap(W.hit, W.hit and call(E.CurrentPosition))
        placeWorld(W.hit)
    end)
end
