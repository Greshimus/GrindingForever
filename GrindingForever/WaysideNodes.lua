-- Wayside nodes (farm routes ticket 12, owner 2026-12-06): on a Zone ring, a herb or ore node for one of the player's
-- professions near the way to the current step's Stop shows as one line under the current step ("Peacebloom, 40 yd to
-- your left", "(+2 more nearby)" when there are more) and as a pin on the minimap and the world map.
-- - Which nodes: GF's own node positions (ClassicGatheringLocations5 in Main.lua), only kinds the player's skill can
--   gather now, only professions whose "on the way" switch is on (on by default). Skinning gets no line.
-- - Near the way: within REACH yards of the stretch from the player to the current step's Stop, and not behind the
--   player. A node passed (behind), gathered in the last HIDE seconds (GatheringMemory), or past the Stop drops out.
-- - Never changes the ring: it only reads the plan (RingPlan.Now) and the current step.
-- Terms: E:\GF\GLOSSARY.md (Wayside node, Zone ring, Petal, Stop).
local _, ns = ...
local E, F = ns.Forever, ns.FarmingPlanner
if not (E and F) then return end

local W = {}
ns.WaysideNodes = W
local REACH, HIDE, GATHERED_YARDS = 60, 600, 15
local KINDS = {Herbalism = 'herbs', Mining = 'ore'}
W.REACH, W.KINDS = REACH, KINDS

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
        if i and i == j and a and b and c and d then w, h = math.abs(d - b), math.abs(c - a) end
    end
    if num(w) and num(h) and w > 0 and h > 0 then sizes[mapID] = {w, h}; return w, h end
end

local function yardsTo(from, x, y, w, h) return (x - from.x) / 100 * w, (y - from.y) / 100 * h end

-- Where a point lies from the player facing `facing` (radians, 0 north, turning left): ahead, left, right, behind.
local function side(east, south, facing)
    if not num(facing) then return nil end
    local bearing = math.atan2(-east, -south)          -- from north, turning left (west), like the game's facing
    local rel = (bearing - facing + math.pi) % (2 * math.pi) - math.pi
    if math.abs(rel) <= math.pi / 4 then return 'ahead' end
    if math.abs(rel) >= 3 * math.pi / 4 then return 'behind you' end
    return rel > 0 and 'to your left' or 'to your right'
end

-- ---------------------------------------------------------------- what the player gathered lately
local function gatheredNear(mapID, x, y, w, h, now)
    local G = ns.GatheringObserver
    for _, node in pairs(G and G.data and G.data.nodes or {}) do
        local p = node.position
        if p and p.mapID == mapID and num(node.lastSeen) and num(now) and now - node.lastSeen <= HIDE
            and (node.harvests or 0) > 0 then
            local dx, dy = (p.x - x) / 100 * w, (p.y - y) / 100 * h
            if dx * dx + dy * dy <= GATHERED_YARDS * GATHERED_YARDS then return true end
        end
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
    local ex, ey = yardsTo(pos, to.x, to.y, w, h)        -- the stretch to the Stop
    local len2 = ex * ex + ey * ey
    local found = {}
    for kind in pairs(KINDS) do
        local skill = s.skills and s.skills[kind]
        local rank = type(skill) == 'table' and skill.rank or nil
        if num(rank) and rank > 0 and W.Enabled(kind) then
            for coord, id in pairs(F.known[kind] and F.known[kind][pos.mapID] or {}) do
                local meta = F.meta[id]
                if meta and meta.kind == kind and (meta.skill or 1) <= rank then
                    local x, y = F.Decode(coord)
                    local dx, dy = yardsTo(pos, x, y, w, h)
                    local t = len2 > 0 and (dx * ex + dy * ey) / len2 or 0
                    if t >= 0 and t <= 1 then                -- not behind the player, not past the Stop
                        local ox, oy = dx - t * ex, dy - t * ey
                        if ox * ox + oy * oy <= REACH * REACH and not gatheredNear(pos.mapID, x, y, w, h, now) then
                            found[#found + 1] = {name = meta.name, kind = kind, mapID = pos.mapID, x = x, y = y,
                                yards = math.sqrt(dx * dx + dy * dy), side = side(dx, dy, facing)}
                        end
                    end
                end
            end
        end
    end
    if not found[1] then return end
    table.sort(found, function(a, b) return a.yards < b.yards end)
    local best = found[1]
    best.more = #found - 1
    return best
end

-- The line under the current step: "Peacebloom, 40 yd to your left (+2 more nearby)".
function W.Text(hit)
    if not hit then return nil end
    local yards = math.max(5, math.floor(hit.yards / 5 + 0.5) * 5)
    local text = string.format('%s, %d yd%s', hit.name, yards, hit.side and (' ' .. hit.side) or '')
    if (hit.more or 0) > 0 then text = text .. string.format(' (+%d more nearby)', hit.more) end
    return text
end

-- For the step list (Main.lua): the line for this step now, or nil. Remembers the step so the line keeps up as the
-- player moves.
function W.Line(step)
    W.step = step
    local s = E.state or call(E.Snapshot)
    local pos = call(E.CurrentPosition)
    if not (type(s) == 'table' and pos) or call(IsInInstance) then W.hit = nil; return nil end
    W.hit = W.Find({position = pos, skills = s.skills}, step, call(GetPlayerFacing), call(GetServerTime))
    W.shown = W.Text(W.hit)
    return W.shown
end

-- On the parchment step list, under the How line: "On the way:" in GF's teal (as "How:"), the line in the step's ink.
function W.Display(step)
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
local ICON = {Herbalism = 'Interface\\Icons\\INV_Misc_Flower_02', Mining = 'Interface\\Icons\\INV_Ore_Copper_01'}

local function placeMinimap(hit, pos)
    if not Minimap then return end
    local M = ns.KnownNodePins
    local w, h = hit and mapSize(hit.mapID)
    local radius = M and call(M.Range)
    local px, py
    if hit and w and radius and M.Project then
        local dx, dy = yardsTo(pos, hit.x, hit.y, w, h)
        local facing = GetCVar and GetCVar('rotateMinimap') == '1' and call(GetPlayerFacing) or 0
        px, py = M.Project(dx, -dy, Minimap:GetWidth(), Minimap:GetHeight(), radius, facing)
    end
    if not px then if minimapPin then minimapPin:Hide() end return end
    minimapPin = minimapPin or pinIcon(Minimap, 16)
    minimapPin:SetFrameLevel(Minimap:GetFrameLevel() + 6)
    minimapPin.icon:SetTexture(ICON[hit.kind])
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
    worldPin.icon:SetTexture(ICON[hit.kind])
    worldPin:ClearAllPoints()
    worldPin:SetPoint('CENTER', canvas, 'TOPLEFT', hit.x / 100 * canvas:GetWidth(), -hit.y / 100 * canvas:GetHeight())
    worldPin:Show()
end

-- Every half second: follow the player; when the line's words change, the step list redraws.
local ticker = CreateFrame and CreateFrame('Frame')
if ticker and ticker.SetScript then
    local age = 0
    ticker:SetScript('OnUpdate', function(_, delta)
        age = age + (delta or 0)
        if age < 0.5 then return end
        age = 0
        local before = W.shown
        local text = W.step and W.Line(W.step)
        if text ~= before then call(ns.UI and ns.UI.Refresh, true) end
        local pos = W.hit and call(E.CurrentPosition)
        placeMinimap(W.hit, pos)
        placeWorld(W.hit)
    end)
end
