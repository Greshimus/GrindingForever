-- Quest map: GF's own quest markers on the world map and the minimap (GF takes over Questie's map work; no other
-- addon is needed). One marker per quest giver in the zone being viewed, as GF's own bold icons: "!" where the
-- character can pick quests up now, by GF's own quest rules (too-low quests hidden unless switched on), "?" where
-- quests are ready to hand in; blue for repeatable quests, a teal tint for quests new in Forever (not in original
-- Classic). Objective spots for quests in the log, merged into soft areas where they cluster; patrol routes of the
-- named mobs those objectives need (and mobs whose drop starts a quest you can take); nearby markers and a dotted
-- trail of those paths on the minimap. Hovering lists the giver's quests; clicking pins the
-- marker on GF's compass, so the arrow points there.
-- Settings: Options > AddOns > Grinding Forever (Options.lua).
local _, ns = ...
local E, D = ns.Forever, ns.PlanData or {}
local data = ns.ForeverQuestData
if not (E and E.Call and data and data.quests) then return end

local M = {}
ns.QuestMap = M
local P = ns.QuestPlan
local call, public = E.Call, E.Public
local floor, min, max, sqrt, sin, cos = math.floor, math.min, math.max, math.sqrt, math.sin, math.cos
local format, concat, sort, tostring = string.format, table.concat, table.sort, tostring

-- GF's own art: bold "!" and "?" with a dark edge that read on the parchment (Questie's style), and a soft white disc
-- tinted for objective areas.
local MEDIA = 'Interface\\AddOns\\GrindingForever\\Media\\'
local ART = {available = MEDIA .. 'QuestMapAvailable', turnin = MEDIA .. 'QuestMapTurnin',
    objective = 'Interface\\COMMON\\Indicator-Yellow', area = MEDIA .. 'QuestMapArea',
    kill = MEDIA .. 'QuestMapKill', loot = MEDIA .. 'QuestMapLoot'}
-- Marker sizes on screen (UI units), the same whether the map is maximized, small beside the quest log, or zoomed.
local SIZES = {available = 22, turnin = 22, objective = 9, area = 14}
local MINIMAP_SIZES = {available = 14, turnin = 14, kill = 13, loot = 13}
-- Objective spots by what to do there; on the minimap claw marks (creatures to kill) or a hand (things to loot or use).
local OBJECTIVE_OF, OBJECTIVE_KINDS = {kill = 'kill', item = 'loot', object = 'loot'}, {'kill', 'loot'}
local MINIMAP_LOOK = {kill = {kind = 'kill'}, loot = {kind = 'loot'}}
local REPEATABLE, GRAY, AREA_TINT = {0.45, 0.75, 1, 1}, {0.8, 0.8, 0.8, 0.6}, {1, 0.8, 0.25, 0.6}
local TEAL, TEAL_SOLID, TEAL_FADE = {0.44, 1, 1}, 0.45, 0.75  -- teal over the icon's lower part, fading out above
                                                              -- (as ForeverQuestTint tints Questie's icons)
local LAST_CLASSIC_QUEST = 9665         -- original Classic's highest quest ID; Forever's own quests are numbered above
local MAP_TYPES = type(Enum) == 'table' and type(Enum.UIMapType) == 'table' and Enum.UIMapType or {}
local ZONE_TYPE, CONTINENT_TYPE = MAP_TYPES.Zone or 3, MAP_TYPES.Continent or 2
local CONTINENTS = {[946] = true, [947] = true, [1414] = true, [1415] = true}
local CONTINENT_YARDS = 20000           -- corner to corner: zone and city maps are far smaller, continents far larger
local MAX_MARKERS, MAX_SEGMENTS, MAX_MINIMAP, MAX_LISTED = 160, 320, 30, 8
local CLUSTER, AREA_MIN = 4, 3          -- objective spots: grid cell (map %) and spots that make an area
local MERGE, SAME_SPOT = 4, 2.5         -- (map %) one quest's nearby spots become one; quests this close share a marker
                                        -- (about a marker's width: Hammerfall's givers stacked unseen at 0.8, owner 2026-12-07)
local UNSURE_ABOVE = 6                  -- levels above the character: hidden when GF doesn't know the quest's minimum level
local REFRESH, MINIMAP_REFRESH = 0.5, 0.25
-- Yards across the minimap (edge to edge) at each zoom level, outdoors and indoors.
local MINIMAP_ACROSS = {outdoor = {466.67, 400, 333.33, 266.67, 200, 133.33}, indoor = {300, 240, 180, 120, 80, 50}}
-- Patrol paths of named quest mobs (owner 2026-12-08, picture gf-patrol-lines-preview A): Questie's look, a dark edge
-- with a coloured core, bronze, silver and gold in turn by mob; a dotted trail on the minimap in the same colours.
local PATROL_COLOURS = {{0.84, 0.59, 0.27}, {0.81, 0.83, 0.87}, {0.96, 0.8, 0.25}}
local PATROL_EDGE = {0.09, 0.06, 0.03, 0.92}
local PATROL_WIDTH = 3                  -- UI units across, a quarter of it dark edge on each side
local LOOP_CLOSE = 3                    -- map %: a path whose ends are this close walks round in a loop
local TRAIL_STEP, TRAIL_DOT, MAX_TRAIL = 18, 5, 150   -- minimap: yards between dots, dot size, dots shown
local DISC = 'Interface\\CHARACTERFRAME\\TempPortraitAlphaMask'
local EMPTY = {}

local function num(v) if public(v) and type(v) == 'number' then return v end end
local function settings()
    local d = E.db
    if type(d) ~= 'table' then return EMPTY end
    if type(d.questMap) ~= 'table' then d.questMap = {} end
    return d.questMap
end
function M.Enabled() return type(E.db) == 'table' and not settings().off end
local function planner() return ns.ForeverQuestPlanner end
local function questTitle(id) local q = data.quests[id] return q and q.title or ('Quest ' .. id) end
local function spawnsOf(kind, id) return data.spawns and data.spawns[tostring(kind) .. ':' .. tostring(id)] or EMPTY end
local function nameOf(kind, id) return data.names and data.names[tostring(kind) .. ':' .. tostring(id)] end
local function giverName(p) return p.npcID and nameOf('npc', p.npcID) or p.name end
local function mapName(map)
    local info = call(C_Map and C_Map.GetMapInfo, map)
    return type(info) == 'table' and public(info.name) and info.name or ('map ' .. tostring(map))
end
-- New in Forever: not one of original Classic's quests.
local function isNew(id) return type(id) == 'number' and id > LAST_CLASSIC_QUEST end
M.IsNew = isNew

-- ---------------------------------------------------------------- which map a spot belongs to
local mapTypes, mapSpans = {}, {}
local function mapType(map)
    local t = mapTypes[map]
    if t == nil then
        local info = call(C_Map and C_Map.GetMapInfo, map)
        t = type(info) == 'table' and num(info.mapType) or false
        mapTypes[map] = t
    end
    return t
end
-- Corner to corner in yards (false where the game can't place the map in the world).
local function mapYards(map)
    local v = mapSpans[map]
    if v == nil then
        local i, x1, y1 = E.World(map, 0, 0)
        local j, x2, y2 = E.World(map, 100, 100)
        v = i and i == j and sqrt((x2 - x1) ^ 2 + (y2 - y1) ^ 2) or false
        mapSpans[map] = v
    end
    return v
end
-- Continents and the world get no markers (too crowded).
local function isContinent(map)
    if CONTINENTS[map] then return true end
    local t = mapType(map)
    if t then return t <= CONTINENT_TYPE end
    local yards = mapYards(map)
    return yards and yards >= CONTINENT_YARDS or false
end
M.IsContinent = isContinent
-- Zone and city maps share the world between them; continents, dungeons and small sub-maps sit over them.
local function isZone(map)
    local t = mapType(map)
    if t then return t == ZONE_TYPE end
    return not isContinent(map)
end
local function depth(p) return min(p.x, 100 - p.x, p.y, 100 - p.y) end
local function spawnKey(p)
    local wx, wy = num(p.worldX), num(p.worldY)
    return wx and wy and (tostring(p.worldMap) .. ':' .. floor(wx + 0.5) .. ':' .. floor(wy + 0.5))
end
-- GF's spawn spots list each spawn on every map that shows it: the neighbouring zone whose map reaches over the border,
-- the city inside a zone, the continent. A spawn belongs to the zone map it sits deepest inside (farthest from that
-- map's edges), so a zone map shows its own quest givers and creatures, not its neighbours'. Once per list and map.
local homes = {}
local function homeSpawns(list, map)
    local byList = homes[map]
    local cached = byList and byList[list]
    if cached then return cached end
    local mine = false
    for _, p in ipairs(list) do if p.mapID == map then mine = true break end end
    if not mine then return EMPTY end
    local owner = {}
    if isZone(map) then
        for _, p in ipairs(list) do
            local key = p.mapID and num(p.x) and num(p.y) and isZone(p.mapID) and spawnKey(p)
            if key then
                local d, best = depth(p), owner[key]
                if not best or d > best.depth then owner[key] = {depth = d, map = p.mapID} end
            end
        end
    end
    local out = {}
    for _, p in ipairs(list) do
        if p.mapID == map and num(p.x) and num(p.y) then
            local key = spawnKey(p)
            local best = key and owner[key]
            if not best or best.map == map then out[#out + 1] = p end
        end
    end
    if not byList then byList = setmetatable({}, {__mode = 'k'}); homes[map] = byList end
    byList[list] = out
    return out
end
M.HomeSpawns = homeSpawns
-- Spots close together (an NPC's few spawn spots, a creature's many) become one at their middle, biggest group first.
local function mergeNear(points)
    local groups = {}
    for _, p in ipairs(points) do
        local into
        for _, g in ipairs(groups) do
            if (g.x - p.x) ^ 2 + (g.y - p.y) ^ 2 <= MERGE * MERGE then into = g break end
        end
        if into then
            into.n, into.sx, into.sy = into.n + 1, into.sx + p.x, into.sy + p.y
            into.x, into.y = into.sx / into.n, into.sy / into.n
        else
            groups[#groups + 1] = {x = p.x, y = p.y, sx = p.x, sy = p.y, n = 1, giver = p.giver}
        end
    end
    sort(groups, function(a, b) return a.n > b.n end)
    return groups
end

-- ---------------------------------------------------------------- what goes on a map
-- Verified spots on the quest's own zone map keep the quest there: QuestieDB lists a creature near a border in both
-- zones (A Darker Truth's Broodmother Valraxx: Mulgore, and the edge of the Stonetalon map), but the quest is Mulgore's.
local function belongsElsewhere(points, q, map)
    local home = num(q.zoneMapID)
    if not home or home == map then return false end
    for _, p in ipairs(points) do if p.mapID == home then return true end end
    return false
end
-- Quest givers on a map: verified start points first, else the givers' own spawn spots on this map. A quest's nearby
-- spots become one; a quest started by an item a creature drops gets one marker, where most of them are (built once
-- per map).
local startIndex = {}
function M.Starts(map)
    local cached = startIndex[map]
    if cached then return cached end
    local list = {}
    local evidence = ns.QuestLocationEvidence or EMPTY
    for id, q in pairs(data.quests) do
        if not q.catalogOnly then
            local e = evidence[id]
            local verified = type(e) == 'table' and type(e.startPoints) == 'table' and e.startPoints or EMPTY
            local elsewhere = belongsElsewhere(verified, q, map)
            local points = {}
            for _, p in ipairs(elsewhere and EMPTY or verified) do
                if p.mapID == map and num(p.x) and num(p.y) then points[#points + 1] = {x = p.x, y = p.y, giver = giverName(p)} end
            end
            if #points == 0 and not elsewhere then
                for _, src in ipairs(q.starts or EMPTY) do
                    if src.kind == 'npc' or src.kind == 'object' then
                        local giver = nameOf(src.kind, src.id)
                        for _, p in ipairs(homeSpawns(spawnsOf(src.kind, src.id), map)) do points[#points + 1] = {x = p.x, y = p.y, giver = giver} end
                    end
                end
            end
            local first = q.starts and q.starts[1]
            local drop = first and first.kind == 'item' or nil
            for i, g in ipairs(mergeNear(points)) do
                if i == 1 or not drop then list[#list + 1] = {id = id, x = g.x, y = g.y, giver = g.giver, drop = drop} end
            end
            -- No spot of GF's own: the owner's build may carry one, or GF learned it at the quest giver's window.
            local fallback = #points == 0 and not elsewhere and P and P.FallbackStart and P.FallbackStart(id)
            if fallback and fallback.mapID == map and num(fallback.x) and num(fallback.y) then
                list[#list + 1] = {id = id, x = fallback.x, y = fallback.y, giver = fallback.name}
            end
        end
    end
    startIndex[map] = list
    return list
end
function M.ResetStarts() startIndex = {} end
-- Too low to be worth it ("gray"), as GF's quest steps judge it.
local function isGray(level, s)
    local Q = planner()
    local range = Q and Q.GreenRange and Q.GreenRange()
    local me = num(s.level) or 1
    range = range or (me <= 39 and floor(me / 10) + 5 or floor(me / 5) + 1)
    local delta = level - me
    return delta < -2 and delta < -range
end
-- Not offered yet as far as GF can tell: well above the character, with no real minimum level in GF's data (Forever's
-- own quests often have none; owner, 2026-12-01: hide quests I can't yet accept).
local function notYetOffered(q, level, s)
    local need = num(q.min_level)
    return (not need or need <= 1) and level - (num(s.level) or 1) >= UNSURE_ABOVE
end
-- Where a quest is handed in on a map: verified end points, else the turn-in NPC's own spawn spots here.
local function endPoints(id, map)
    local q = data.quests[id]
    local e = ns.QuestLocationEvidence and ns.QuestLocationEvidence[id]
    local verified = type(e) == 'table' and type(e.endPoints) == 'table' and #e.endPoints > 0 and e.endPoints
    local points = {}
    if verified then
        for _, p in ipairs(belongsElsewhere(verified, q, map) and EMPTY or verified) do
            if p.mapID == map and num(p.x) and num(p.y) then points[#points + 1] = {x = p.x, y = p.y, giver = giverName(p)} end
        end
    else
        for _, src in ipairs(q and q.ends or EMPTY) do
            if src.kind == 'npc' or src.kind == 'object' then
                local giver = nameOf(src.kind, src.id)
                for _, p in ipairs(homeSpawns(spawnsOf(src.kind, src.id), map)) do points[#points + 1] = {x = p.x, y = p.y, giver = giver} end
            end
        end
    end
    return mergeNear(points)
end
local function objectiveDone(o)
    if type(o) ~= 'table' then return false end
    if o.finished == true or o.finished == 1 then return true end
    local have, need = num(o.numFulfilled), num(o.numRequired)
    return have and need and need > 0 and have >= need or false
end
-- Spots for a quest's unfinished objectives on a map (verified spots, else where the creatures to kill live, where
-- the objects are, or the creatures that drop the items), the creatures involved, and the objective lines.
local function objectivesOn(id, live, map)
    local q = data.quests[id]
    local e = ns.QuestLocationEvidence and ns.QuestLocationEvidence[id]
    local points, npcs, lines = {}, {}, {}
    for slot, o in ipairs(q and q.objectives or EMPTY) do
        local liveObjective = live and type(live.objectives) == 'table' and live.objectives[slot]
        if not objectiveDone(liveObjective) then
            if type(liveObjective) == 'table' and public(liveObjective.text) and type(liveObjective.text) == 'string' then lines[#lines + 1] = liveObjective.text end
            local typed = type(e) == 'table' and type(e.objectives) == 'table' and e.objectives[slot]
            local verified, what = false, OBJECTIVE_OF[o.kind] or 'loot'
            for _, p in ipairs(type(typed) == 'table' and type(typed.points) == 'table' and typed.points or EMPTY) do
                if p.mapID == map then points[#points + 1] = {x = p.x, y = p.y, objective = what}; verified = true end
            end
            local targets = {}
            if o.kind == 'kill' then targets[1] = {'npc', o.target}
            elseif o.kind == 'object' then targets[1] = {'object', o.target}
            elseif o.kind == 'item' then
                for _, src in ipairs(data.itemSources and data.itemSources[o.target] or EMPTY) do
                    if (src.kind == 'npc' or src.kind == 'object') and #targets < 8 then targets[#targets + 1] = {src.kind, src.id} end
                end
                -- No drop source known: GF's hand-checked list names the mob that carries it (roaming rares such as
                -- Stormheart, patrol-lines ticket 02).
                if #targets == 0 then
                    for _, npc in ipairs(D.itemOwners and D.itemOwners[o.target] or EMPTY) do targets[#targets + 1] = {'npc', npc} end
                end
            end
            for _, t in ipairs(targets) do
                if t[1] == 'npc' and t[2] then npcs[t[2]] = true end
                if not verified then
                    for _, p in ipairs(homeSpawns(spawnsOf(t[1], t[2]), map)) do points[#points + 1] = {x = p.x, y = p.y, objective = what} end
                end
            end
        end
    end
    return points, npcs, lines
end
-- Objective spots merged into soft areas where they cluster (AREA_MIN+ spots in a grid cell), single dots elsewhere.
function M.Cluster(points)
    local cells, list = {}, {}
    for _, p in ipairs(points) do
        local key = floor(p.x / CLUSTER) .. ':' .. floor(p.y / CLUSTER)
        local c = cells[key]
        if not c then
            c = {n = 0, sx = 0, sy = 0, pts = {}}
            cells[key] = c
            list[#list + 1] = c
        end
        c.n, c.sx, c.sy = c.n + 1, c.sx + p.x, c.sy + p.y
        c.pts[#c.pts + 1] = p
    end
    local out = {}
    for _, c in ipairs(list) do
        local cx, cy = c.sx / c.n, c.sy / c.n
        if c.n >= AREA_MIN then
            local r = 0
            for _, p in ipairs(c.pts) do r = max(r, sqrt((p.x - cx) ^ 2 + (p.y - cy) ^ 2)) end
            out[#out + 1] = {area = true, x = cx, y = cy, r = max(1.2, min(CLUSTER, r + 0.6)), n = c.n}
        else
            for _, p in ipairs(c.pts) do out[#out + 1] = {x = p.x, y = p.y, n = 1} end
        end
    end
    sort(out, function(a, b) return a.n > b.n end)
    return out
end
local function byTurnInThenLevel(a, b)
    if a.kind ~= b.kind then return a.kind == 'turnin' end
    if a.level ~= b.level then return a.level < b.level end
    return a.id < b.id
end
-- Patrol paths: on unless switched off on GF's options page.
local function patrolsOn() return not settings().patrolsOff end
-- Could the character pick this quest up now, by the same rules as the "!" markers?
local function canPickUp(id, s, showGray)
    local q = data.quests[id]
    local live = s.quests and s.quests[id]
    if not q or (type(live) == 'table' and (live.inLog == true or live.inLog == 1)) or (s.completed and s.completed[id]) then return false end
    local Q = planner()
    local ok, eligible = true, true
    if Q and Q.Eligible then ok, eligible = pcall(Q.Eligible, id, s) end
    local level = num(q.level) or num(q.min_level) or 1
    return ok and eligible and not notYetOffered(q, level, s) and (showGray or not isGray(level, s)) and true or false
end
-- One mob's paths on this map, once per map whichever quests need it.
local function addPatrols(routes, seen, npc, id, map)
    if seen[npc] then return end
    seen[npc] = true
    for _, path in ipairs(D.patrols and D.patrols[npc] or EMPTY) do
        local pts = path[2]
        if path[1] == map and type(pts) == 'table' and #pts >= 4 then
            local n = #pts
            local loop = (pts[1] - pts[n - 1]) ^ 2 + (pts[2] - pts[n]) ^ 2 <= LOOP_CLOSE * LOOP_CLOSE
            routes[#routes + 1] = {id = id, npc = npc, points = pts, loop = loop}
        end
    end
end
-- Bronze, silver, gold in turn by mob, in a steady order so colours don't swap as the map refreshes.
local function colourPatrols(routes)
    sort(routes, function(a, b) if a.npc ~= b.npc then return a.npc < b.npc end return a.points[1] < b.points[1] end)
    local index, last = 0, nil
    for _, route in ipairs(routes) do
        if route.npc ~= last then index, last = index + 1, route.npc end
        route.colour = PATROL_COLOURS[(index - 1) % #PATROL_COLOURS + 1]
    end
end
-- Everything GF shows on one map for this character: markers and patrol routes. Quests at one spot share a marker
-- ("?" when any of them is ready to hand in), listing them all.
function M.Markers(map, s)
    local out, routes = {}, {}
    if type(s) ~= 'table' or not map or isContinent(map) then return out, routes end
    local Q = planner()
    local showGray = settings().gray
    local spots = {}
    local function place(kind, x, y, entry)
        local spot
        for _, sp in ipairs(spots) do
            if (sp.x - x) ^ 2 + (sp.y - y) ^ 2 <= SAME_SPOT * SAME_SPOT then spot = sp break end
        end
        if not spot then
            spot = {kind = kind, x = x, y = y, giver = entry.giver, quests = {}}
            spots[#spots + 1] = spot
        end
        if kind == 'turnin' then spot.kind = 'turnin' end
        spot.giver = spot.giver or entry.giver
        entry.kind = kind
        spot.quests[#spot.quests + 1] = entry
    end
    for _, st in ipairs(M.Starts(map)) do
        local live = s.quests and s.quests[st.id]
        if not (type(live) == 'table' and (live.inLog == true or live.inLog == 1)) and not (s.completed and s.completed[st.id]) then
            local q = data.quests[st.id]
            local ok, eligible = true, true
            if Q and Q.Eligible then ok, eligible = pcall(Q.Eligible, st.id, s) end
            local level = num(q.level) or num(q.min_level) or 1
            local gray = isGray(level, s)
            if ok and eligible and not notYetOffered(q, level, s) and (showGray or not gray) then
                place('available', st.x, st.y, {id = st.id, level = level, giver = st.giver, drop = st.drop,
                    repeatable = q.repeatable and true or nil, gray = gray or nil})
            end
        end
    end
    local seenNpc = {}
    for id, live in pairs(s.quests or EMPTY) do
        local q = data.quests[id]
        if type(live) == 'table' and (live.inLog == true or live.inLog == 1) and q then
            if live.ready == true or live.ready == 1 or live.complete == true then
                for _, g in ipairs(endPoints(id, map)) do
                    place('turnin', g.x, g.y, {id = id, level = num(q.level) or 1, giver = g.giver, repeatable = q.repeatable and true or nil})
                end
            else
                local points, npcs, lines = objectivesOn(id, live, map)
                for _, what in ipairs(OBJECTIVE_KINDS) do
                    local same = {}
                    for _, p in ipairs(points) do if p.objective == what then same[#same + 1] = p end end
                    for _, c in ipairs(M.Cluster(same)) do
                        out[#out + 1] = {kind = c.area and 'area' or 'objective', objective = what, id = id, x = c.x, y = c.y, r = c.r, n = c.n, lines = lines}
                    end
                end
                for npc in pairs(npcs) do addPatrols(routes, seenNpc, npc, id, map) end
            end
        end
    end
    for _, spot in ipairs(spots) do
        local quests = spot.quests
        sort(quests, byTurnInThenLevel)
        local repeatable, gray, new = true, true, false
        for _, entry in ipairs(quests) do
            if entry.kind == spot.kind then
                repeatable = repeatable and entry.repeatable == true
                gray = gray and entry.gray == true
                new = new or isNew(entry.id)
            end
        end
        local first = quests[1]
        -- One marker can hold several givers standing close together: it is then "3 quests here", and each quest's
        -- line names its giver (the hover adds "from <giver>").
        local givers, mixed = {}, false
        for _, entry in ipairs(quests) do
            if entry.giver then givers[entry.giver] = true end
        end
        local count = 0
        for _ in pairs(givers) do count = count + 1 end
        mixed = count > 1
        local heading = mixed and format('%d quests here', #quests) or nil
        out[#out + 1] = {kind = spot.kind, id = first.id, x = spot.x, y = spot.y, giver = not mixed and spot.giver or nil,
            heading = heading, quests = quests,
            level = first.level, repeatable = repeatable or nil, gray = gray or nil, new = new or nil,
            title = #quests == 1 and questTitle(first.id) or heading or format('%s (%d quests)', spot.giver or 'Quest giver', #quests)}
    end
    -- Quests started by an item a patrolling mob drops: its path while the quest could be picked up (Galak Messenger).
    for id, starters in pairs(D.patrolStarts or EMPTY) do
        if canPickUp(id, s, showGray) then
            for _, npc in ipairs(starters) do addPatrols(routes, seenNpc, npc, id, map) end
        end
    end
    colourPatrols(routes)
    if not patrolsOn() then routes = {} end
    -- Turn-ins and quest givers first when the map is crowded.
    local rank = {turnin = 1, available = 2, area = 3, objective = 4}
    sort(out, function(a, b) if rank[a.kind] ~= rank[b.kind] then return rank[a.kind] < rank[b.kind] end return a.id < b.id end)
    while #out > MAX_MARKERS do out[#out] = nil end
    return out, routes
end
-- A cheap fingerprint of what changes the markers: level, finished quests, the quest log and objective progress.
local function stateKey(s)
    local done, parts = 0, {}
    for _ in pairs(s.completed or EMPTY) do done = done + 1 end
    for id, live in pairs(s.quests or EMPTY) do
        if type(live) == 'table' and (live.inLog == true or live.inLog == 1) then
            local have = 0
            for _, o in ipairs(type(live.objectives) == 'table' and live.objectives or EMPTY) do have = have + (num(o.numFulfilled) or 0) + (objectiveDone(o) and 1000 or 0) end
            parts[#parts + 1] = id .. (live.ready and 'r' or '') .. have
        end
    end
    sort(parts)
    return tostring(s.level) .. ':' .. done .. ':' .. concat(parts, ',') .. ':' .. tostring(settings().gray)
end
M.StateKey = stateKey

-- ---------------------------------------------------------------- tooltip and click
local function questColour(entry)
    if entry.kind == 'turnin' then return 1, 0.82, 0 end
    if entry.gray then return 0.6, 0.6, 0.6 end
    if entry.repeatable then return REPEATABLE[1], REPEATABLE[2], REPEATABLE[3] end
    if isNew(entry.id) then return TEAL[1], TEAL[2], TEAL[3] end
    return 1, 1, 1
end
local function tooltip(self)
    local m = self.marker
    if not (m and GameTooltip) then return end
    GameTooltip:SetOwner(self, 'ANCHOR_RIGHT')
    if m.quests then
        GameTooltip:AddLine(m.heading or m.giver or questTitle(m.id), 1, 0.82, 0.3)
        local V = ns.QuestValue
        for i, entry in ipairs(m.quests) do
            if i > MAX_LISTED then
                GameTooltip:AddLine(format('and %d more', #m.quests - MAX_LISTED), 0.7, 0.7, 0.7)
                break
            end
            local q = data.quests[entry.id] or EMPTY
            local r, g, b = questColour(entry)
            GameTooltip:AddLine(format('%s %s%s', entry.kind == 'turnin' and '?' or '!', questTitle(entry.id), num(q.level) and format(' (%d)', q.level) or ''), r, g, b, true)
            local notes = {}
            if entry.kind == 'turnin' then notes[#notes + 1] = 'ready to hand in' end
            if entry.giver and entry.giver ~= m.giver then notes[#notes + 1] = (entry.kind == 'turnin' and 'to ' or 'from ') .. entry.giver end
            if entry.drop then notes[#notes + 1] = 'starts from an item ' .. (entry.giver and (entry.giver .. ' drops') or 'found here') end
            if entry.repeatable then notes[#notes + 1] = 'repeatable' end
            if isNew(entry.id) then notes[#notes + 1] = 'new in Forever' end
            if entry.kind == 'available' then
                local ok, qv = pcall(V and V.Score, entry.id, E.state)
                if ok and type(qv) == 'table' and (qv.xp or 0) > 0 then notes[#notes + 1] = format('+%d XP%s', qv.xp, qv.reason and (', ' .. qv.reason) or '') end
            end
            if #notes > 0 then GameTooltip:AddLine('   ' .. concat(notes, '; '), 0.75, 0.75, 0.75, true) end
        end
    else
        local q = data.quests[m.id] or EMPTY
        GameTooltip:AddLine(format('%s%s', questTitle(m.id), num(q.level) and format(' (%d)', q.level) or ''), 1, 0.82, 0.3)
        for _, line in ipairs(m.lines or EMPTY) do GameTooltip:AddLine(line, 1, 1, 1, true) end
        if m.kind == 'area' then GameTooltip:AddLine(format('%d spots around here', m.n), 0.7, 0.7, 0.7) end
    end
    GameTooltip:AddLine('Click: pin on GF\'s compass. Right-click: unpin.', 0.6, 0.6, 0.6, true)
    GameTooltip:Show()
end
local function hideTooltip() if GameTooltip then GameTooltip:Hide() end end
-- Pin a marker on GF's compass (the arrow points there); a second click on the same marker or a right-click unpins.
function M.Pin(m, map, button)
    local K = ns.NavigationCompass
    if not (K and K.FlagKey and K.pins and m) then return false end
    local title = m.title or questTitle(m.id)
    local loc = {mapID = map, x = m.x, y = m.y, name = title, zone = mapName(map)}
    local key = K.FlagKey({name = 'Quest: ' .. title}, loc)
    if button == 'RightButton' or K.questPin == key then
        if K.ClearQuestPin then K.ClearQuestPin() end
        if ns.Print then ns.Print('Quest pin cleared.') end
        return false
    end
    if K.ClearQuestPin then K.ClearQuestPin() end
    K.questPin = key
    K.pins[key] = {key = key, name = title, zone = loc.zone, location = loc, icon = K.questIcon}
    K.age = 1
    if ns.Print then ns.Print('Pinned on GF\'s compass: ' .. title) end
    return true
end

-- ---------------------------------------------------------------- drawing
-- Part of a teal copy of the icon over the marker, from `from` to `to` of its height (from the bottom); `fading`
-- fades it out towards its top.
local solidTeal, clearTeal
local function tealSlice(b, key, file, size, from, to, fading)
    local t = b[key]
    if not t then
        t = b:CreateTexture(nil, 'OVERLAY', nil, 1)
        b[key] = t
    end
    t:ClearAllPoints()
    t:SetPoint('BOTTOMLEFT', b, 'BOTTOMLEFT', 0, size * from)
    t:SetPoint('BOTTOMRIGHT', b, 'BOTTOMRIGHT', 0, size * from)
    t:SetHeight(size * (to - from))
    t:SetTexture(file)
    t:SetTexCoord(0, 1, 1 - to, 1 - from)
    if t.SetDesaturated then t:SetDesaturated(true) end
    if t.SetGradient and CreateColor then
        solidTeal = solidTeal or CreateColor(TEAL[1], TEAL[2], TEAL[3], 1)
        clearTeal = clearTeal or CreateColor(TEAL[1], TEAL[2], TEAL[3], 0)
        t:SetVertexColor(1, 1, 1, 1)
        t:SetGradient('VERTICAL', solidTeal, fading and clearTeal or solidTeal)
    else
        t:SetVertexColor(TEAL[1], TEAL[2], TEAL[3], fading and 0.5 or 1)
    end
    t:Show()
end
-- Dress a marker: its art, blue for repeatable quests, faded for too-low ones, teal below for quests new in Forever,
-- gold for objective areas.
local function paint(b, m, size)
    local file = ART[m.kind] or ART.objective
    local icon = b.icon
    icon:SetTexture(file)
    local quest = m.kind == 'available' or m.kind == 'turnin'
    local tint = m.kind == 'area' and AREA_TINT or quest and (m.gray and GRAY or m.repeatable and REPEATABLE) or nil
    if icon.SetDesaturated then icon:SetDesaturated(quest and tint ~= nil) end
    if tint then icon:SetVertexColor(tint[1], tint[2], tint[3], tint[4]) else icon:SetVertexColor(1, 1, 1, 1) end
    if quest and m.new and not tint then
        tealSlice(b, 'tealSolid', file, size, 0, TEAL_SOLID, false)
        tealSlice(b, 'tealFade', file, size, TEAL_SOLID, TEAL_FADE, true)
    else
        if b.tealSolid then b.tealSolid:Hide() end
        if b.tealFade then b.tealFade:Hide() end
    end
end
M.Paint = paint
local world = {pins = {}, areas = {}, lines = {}, key = nil}
local function canvasOf(frame)
    local scroll = frame.ScrollContainer
    return call(frame.GetCanvas, frame) or (scroll and (call(scroll.GetScrollChild, scroll) or scroll.Child)) or WorldMapDetailFrame
end
M.CanvasOf = canvasOf
-- Map-canvas units per UI unit: the canvas shrinks with a small map and grows with zoom; markers sized by this keep
-- their size on screen, like the game's own map pins.
local function perUiUnit(canvas)
    local mine = num(call(canvas.GetEffectiveScale, canvas))
    local ui = num(UIParent and call(UIParent.GetEffectiveScale, UIParent)) or 1
    return mine and mine > 0 and ui > 0 and ui / mine or 1
end
M.PerUiUnit = perUiUnit
local function makeButton(parent, size)
    local b = CreateFrame('Button', nil, parent)
    b:SetSize(size, size)
    b.icon = b:CreateTexture(nil, 'OVERLAY')
    b.icon:SetAllPoints()
    if b.RegisterForClicks then b:RegisterForClicks('LeftButtonUp', 'RightButtonUp') end
    b:SetScript('OnEnter', tooltip)
    b:SetScript('OnLeave', hideTooltip)
    b:SetScript('OnClick', function(self, button) M.Pin(self.marker, self.map, button) end)
    return b
end
local function hideAll(list) for _, f in ipairs(list) do f:Hide() end end
function M.ClearWorld()
    hideAll(world.pins)
    hideAll(world.areas)
    for _, l in ipairs(world.lines) do l:Hide() end
    world.key, world.markersKey = nil, nil
end
local function drawWorld(frame, map, s)
    local canvas = canvasOf(frame)
    local width, height = canvas and canvas:GetWidth() or 0, canvas and canvas:GetHeight() or 0
    if width <= 0 or height <= 0 then return end
    -- What to show changes with the quest state; how big to draw it with the map's size and zoom.
    local markersKey = map .. ':' .. stateKey(s)
    if world.markersKey ~= markersKey then
        world.markersKey, world.key = markersKey, nil
        world.markers, world.routes = M.Markers(map, s)
    end
    local scale = perUiUnit(canvas)
    local key = markersKey .. ':' .. floor(width) .. ':' .. floor(height) .. ':' .. floor(scale * 20 + 0.5)
    if world.key == key then return end
    world.key = key
    local markers, routes = world.markers, world.routes
    -- The game's own map layers (explored-area art, the lit-up area under the mouse) sit at fixed levels above the
    -- canvas: GF's marks drawn just above the canvas went under them, unseen or washed out (Thousand Needles, owner
    -- 2026-12-08). Everything GF draws here starts above the lit-up area, as GF's travel routes do.
    local level = canvas:GetFrameLevel()
    local manager = call(frame.GetPinFrameLevelsManager, frame)
    local highlight = manager and num(call(manager.GetValidFrameLevel, manager, 'PIN_FRAME_LEVEL_MAP_HIGHLIGHT'))
    if highlight then level = max(level, highlight) end
    local pinCount, areaCount = 0, 0
    for _, m in ipairs(markers) do
        local b, size, above
        if m.kind == 'area' then
            areaCount = areaCount + 1
            b = world.areas[areaCount] or makeButton(canvas, 10)
            world.areas[areaCount] = b
            size, above = max(SIZES.area * scale, 2 * m.r * width / 100), 9
        else
            pinCount = pinCount + 1
            b = world.pins[pinCount] or makeButton(canvas, 18)
            world.pins[pinCount] = b
            -- Hand-ins above quest givers above objective dots.
            size, above = SIZES[m.kind] * scale, m.kind == 'objective' and 10 or m.kind == 'available' and 12 or 13
        end
        b:SetParent(canvas)
        b:SetFrameLevel(level + above)
        b:SetSize(size, size)
        paint(b, m, size)
        b.marker, b.map = m, map
        b:ClearAllPoints()
        b:SetPoint('CENTER', canvas, 'TOPLEFT', m.x * width / 100, -m.y * height / 100)
        b:Show()
    end
    for i = pinCount + 1, #world.pins do world.pins[i]:Hide() end
    for i = areaCount + 1, #world.areas do world.areas[i]:Hide() end
    -- Patrol paths: each segment a dark edge line with a thinner coloured core on top (Questie's look), as wide on
    -- screen whatever the map's size or zoom; loops closed, one-way walks left open.
    world.layer = world.layer or CreateFrame('Frame', nil, canvas)
    local layer = world.layer
    layer:SetParent(canvas)
    layer:SetAllPoints(canvas)
    layer:SetFrameLevel(level + 8)
    layer:Show()
    local used = 0
    local function segment(layerName, thickness, r, g, b, a, x1, y1, x2, y2)
        used = used + 1
        local line = world.lines[used]
        if not line then
            line = layer:CreateLine(nil, 'ARTWORK')
            world.lines[used] = line
        end
        line:SetDrawLayer('ARTWORK', layerName)
        line:SetThickness(thickness)
        line:SetColorTexture(r, g, b, a)
        line:SetStartPoint('TOPLEFT', layer, x1 * width / 100, -y1 * height / 100)
        line:SetEndPoint('TOPLEFT', layer, x2 * width / 100, -y2 * height / 100)
        line:Show()
    end
    local segments = 0
    for _, route in ipairs(routes) do
        local pts, colour = route.points, route.colour or PATROL_COLOURS[1]
        local n = #pts
        local last = route.loop and n + 2 or n
        for i = 3, last - 1, 2 do
            if segments >= MAX_SEGMENTS then break end
            segments = segments + 1
            local j = i > n and 1 or i
            local x1, y1, x2, y2 = pts[i - 2], pts[i - 1], pts[j], pts[j + 1]
            segment(0, PATROL_WIDTH * scale, PATROL_EDGE[1], PATROL_EDGE[2], PATROL_EDGE[3], PATROL_EDGE[4], x1, y1, x2, y2)
            segment(1, PATROL_WIDTH * scale / 2, colour[1], colour[2], colour[3], 1, x1, y1, x2, y2)
        end
    end
    for i = used + 1, #world.lines do world.lines[i]:Hide() end
end
function M.UpdateWorld()
    local frame = WorldMapFrame
    local s = E.state
    if not (frame and frame:IsShown() and M.Enabled() and type(s) == 'table') then
        if world.key then M.ClearWorld() end
        return
    end
    local map = num(call(frame.GetMapID, frame))
    if not map or isContinent(map) then
        if world.key then M.ClearWorld() end
        return
    end
    drawWorld(frame, map, s)
end

-- The minimap: nearby objective spots around the player (no pickups or hand-ins: the game draws those). Which markers to show, and where each
-- stands in the world, is worked out a few times a second (and again when the quest state changes); where they sit on
-- the minimap follows the player every frame, so they glide with the ground instead of stepping along.
local mini = {pins = {}, dots = {}, trail = EMPTY, key = nil, markers = nil, map = nil, here = nil, rotate = false, axes = nil, last = {}}
local function hideMini()
    hideAll(mini.pins)
    hideAll(mini.dots)
    mini.map = nil
end
-- The minimap's dotted trail: points every TRAIL_STEP yards along each patrol path, in world positions, with the
-- path's colour (owner 2026-12-08: dots, easier than a line on the round minimap).
local function trailOf(map, routes)
    local out = {}
    for _, route in ipairs(routes or EMPTY) do
        local pts, n = route.points, #route.points
        local last = route.loop and n + 2 or n
        local carry = 0
        local pi, px, py = E.World(map, pts[1], pts[2])
        for i = 3, last - 1, 2 do
            local j = i > n and 1 or i
            local qi, qx, qy = E.World(map, pts[j], pts[j + 1])
            if pi and qi == pi then
                local length = sqrt((qx - px) ^ 2 + (qy - py) ^ 2)
                local t = carry
                while t < length do
                    local f = t / length
                    out[#out + 1] = {wi = pi, wx = px + (qx - px) * f, wy = py + (qy - py) * f, colour = route.colour or PATROL_COLOURS[1]}
                    t = t + TRAIL_STEP
                end
                carry = t - length
            end
            pi, px, py = qi, qx, qy
        end
    end
    return out
end
local function trailDot(index)
    local dot = mini.dots[index]
    if dot then return dot end
    dot = CreateFrame('Frame', nil, Minimap)
    dot:SetSize(TRAIL_DOT, TRAIL_DOT)
    dot.edge = dot:CreateTexture(nil, 'ARTWORK')
    dot.edge:SetAllPoints()
    dot.edge:SetTexture(DISC)
    dot.edge:SetVertexColor(PATROL_EDGE[1], PATROL_EDGE[2], PATROL_EDGE[3], PATROL_EDGE[4])
    dot.core = dot:CreateTexture(nil, 'OVERLAY')
    dot.core:SetPoint('CENTER', dot, 'CENTER', 0, 0)
    dot.core:SetSize(TRAIL_DOT - 2, TRAIL_DOT - 2)
    dot.core:SetTexture(DISC)
    mini.dots[index] = dot
    return dot
end
-- How the game's own world position of the player (UnitPosition: no tables made, fine every frame) lines up with GF's
-- world positions: same order, swapped, or not usable (then GF's position is used, a little dearer).
local AXES_TOLERANCE = 10                 -- yards
local function axesFor(map, here)
    local a, b, _, instance = call(UnitPosition, 'player')
    local i, wx, wy = E.World(map, here.x, here.y)
    if not (num(a) and num(b) and i and instance == i) then return nil end
    if math.abs(a - wx) + math.abs(b - wy) < AXES_TOLERANCE then return 'same' end
    if math.abs(b - wx) + math.abs(a - wy) < AXES_TOLERANCE then return 'swapped' end
    return nil
end
function M.RefreshMinimap()
    local s = E.state
    local here = type(s) == 'table' and (E.CurrentPosition and E.CurrentPosition() or s.position)
    local map = Minimap and Minimap:IsShown() and M.Enabled() and type(here) == 'table'
        and num(here.mapID)
    if not map or isContinent(map) then hideMini() return end
    local objectivesOff = settings().minimapObjectivesOff
    local key = map .. ':' .. stateKey(s) .. ':' .. tostring(objectivesOff) .. ':' .. tostring(patrolsOn())
    if mini.key ~= key then
        local list = {}
        local markers, routes = M.Markers(map, s)
        mini.trail = not objectivesOff and trailOf(map, routes) or EMPTY
        for _, m in ipairs(markers) do
            -- Only objective spots: the game marks quest givers and hand-ins (! and ?) at their real spot, and GF's
            -- mark from its database sat beside it, offset (owner 2026-12-07).
            local spot = m.kind == 'objective' or m.kind == 'area'
            local i, wx, wy
            if spot and not objectivesOff then i, wx, wy = E.World(map, m.x, m.y) end
            if i then
                m.wi, m.wx, m.wy, m.look = i, wx, wy, spot and MINIMAP_LOOK[m.objective or 'loot'] or m
                list[#list + 1] = m
            end
        end
        mini.key, mini.markers, mini.last[1] = key, list, nil
    end
    mini.map, mini.here = map, here
    mini.rotate = call(GetCVar, 'rotateMinimap') == '1'
    mini.axes = axesFor(map, here)
end
local function playerWorld()
    if mini.axes then
        local a, b, _, instance = call(UnitPosition, 'player')
        if num(a) and num(b) then
            if mini.axes == 'swapped' then a, b = b, a end
            return instance, a, b
        end
    end
    local here = E.CurrentPosition and E.CurrentPosition() or mini.here
    if type(here) ~= 'table' then return end
    return E.World(num(here.mapID) or mini.map, here.x, here.y)
end
function M.PlaceMinimap(force)
    local map, list = mini.map, mini.markers
    if not (map and list) then return end
    local pi, px, py = playerWorld()
    if not pi then hideAll(mini.pins) return end
    local zoom = (num(call(Minimap.GetZoom, Minimap)) or 0) + 1
    local indoors = call(IsIndoors) and true or false
    local facing = mini.rotate and (num(call(GetPlayerFacing)) or 0) or 0
    local last = mini.last
    if not force and last[1] == px and last[2] == py and last[3] == facing and last[4] == zoom and last[5] == indoors then return end
    last[1], last[2], last[3], last[4], last[5] = px, py, facing, zoom, indoors
    local radius = ((indoors and MINIMAP_ACROSS.indoor or MINIMAP_ACROSS.outdoor)[zoom] or 466.67) / 2
    local scale = Minimap:GetWidth() / 2 / radius
    local c, sn = cos(facing), sin(facing)
    local count = 0
    for _, m in ipairs(list) do
        if count >= MAX_MINIMAP then break end
        if m.wi == pi then
            local north, east = m.wx - px, -(m.wy - py)
            if north * north + east * east <= radius * radius then
                local x, y = east, north
                if mini.rotate then x, y = east * c + north * sn, -east * sn + north * c end
                count = count + 1
                local b = mini.pins[count] or makeButton(Minimap, 12)
                mini.pins[count] = b
                if b.marker ~= m then
                    local look = m.look
                    local size = MINIMAP_SIZES[look.kind]
                    b:SetFrameLevel(Minimap:GetFrameLevel() + 5)
                    b:SetSize(size, size)
                    paint(b, look, size)
                    b.marker, b.map = m, map
                    b:ClearAllPoints()
                end
                b:SetPoint('CENTER', Minimap, 'CENTER', x * scale, y * scale)
                b:Show()
            end
        end
    end
    for i = count + 1, #mini.pins do mini.pins[i]:Hide() end
    -- The dotted trail, under the markers; dots past the round edge hide.
    local dots, inside = 0, (radius - TRAIL_DOT / scale) ^ 2
    for _, d in ipairs(mini.trail or EMPTY) do
        if dots >= MAX_TRAIL then break end
        if d.wi == pi then
            local north, east = d.wx - px, -(d.wy - py)
            if north * north + east * east <= inside then
                local x, y = east, north
                if mini.rotate then x, y = east * c + north * sn, -east * sn + north * c end
                dots = dots + 1
                local dot = trailDot(dots)
                if dot.colour ~= d.colour then
                    dot.colour = d.colour
                    dot.core:SetVertexColor(d.colour[1], d.colour[2], d.colour[3], 1)
                end
                dot:SetFrameLevel(Minimap:GetFrameLevel() + 4)
                dot:ClearAllPoints()
                dot:SetPoint('CENTER', Minimap, 'CENTER', x * scale, y * scale)
                dot:Show()
            end
        end
    end
    for i = dots + 1, #mini.dots do mini.dots[i]:Hide() end
end
function M.UpdateMinimap()
    M.RefreshMinimap()
    M.PlaceMinimap(true)
end

local worker = type(CreateFrame) == 'function' and call(CreateFrame, 'Frame')
if worker then
    local elapsed, miniElapsed = 0, 0
    worker:SetScript('OnUpdate', function(_, dt)
        elapsed, miniElapsed = elapsed + (dt or 0), miniElapsed + (dt or 0)
        if elapsed >= REFRESH then elapsed = 0; pcall(M.UpdateWorld) end
        if miniElapsed >= MINIMAP_REFRESH then miniElapsed = 0; pcall(M.RefreshMinimap) end
        pcall(M.PlaceMinimap)
    end)
end

-- ---------------------------------------------------------------- settings (GF's options page; /gfg map still works)
-- A quest map setting by key: off, gray, minimapObjectivesOff or patrolsOff.
function M.Option(key) return settings()[key] == true end
function M.SetOption(key, value)
    if type(E.db) ~= 'table' then return false end
    settings()[key] = value and true or nil
    M.ClearWorld()
    mini.key = nil
    for _, b in ipairs(mini.pins) do b.marker = nil end
    return true
end
local slash = SlashCmdList and SlashCmdList.GRINDINGFOREVERLIVE
if type(slash) == 'function' then
    local KEYS = {[''] = 'off', on = 'off', off = 'off', gray = 'gray', grey = 'gray', minimap = 'minimapObjectivesOff',
        patrols = 'patrolsOff'}
    local SAID = {off = {'Quest map on.', 'Quest map off.'}, gray = {'Too-low quests hidden.', 'Too-low quests shown.'},
        minimapObjectivesOff = {'Minimap objective spots on.', 'Minimap objective spots off.'},
        patrolsOff = {'Patrol paths on.', 'Patrol paths off.'}}
    local WHERE = ' Quest map settings are on Options > AddOns > Grinding Forever.'
    SlashCmdList.GRINDINGFOREVERLIVE = function(message, ...)
        local word = type(message) == 'string' and message:lower():match('^%s*map%s*(%a*)%s*$')
        if not word then return slash(message, ...) end
        local key = KEYS[word]
        if not key then ns.Print(WHERE) return end
        local value
        if word == 'on' then value = false elseif word == 'off' then value = true else value = not M.Option(key) end
        if not M.SetOption(key, value) then ns.Print('Grinding Forever has not finished loading.') return end
        ns.Print(SAID[key][value and 2 or 1] .. WHERE)
    end
end
