-- Quest planner: orders ordinary quest steps as trips that make the most of the player's time,
-- keeps a savings pace for the level-40 and level-60 gold milestones, and explains the plan.
-- Must-do steps (training, bag space, nearby hand-ins, dungeon preparation, ...) keep their places.
local _, ns = ...
local E, V, D = ns.Forever, ns.QuestValue, ns.PlanData
if not (E and V and D and type(E.Order) == 'function') then return end

local P = {}
ns.QuestPlan = P
local call, public = E.Call, E.Public
local floor, min, max, sqrt, huge = math.floor, math.min, math.max, math.sqrt, math.huge
local format, concat, sort = string.format, table.concat, table.sort

local KILL_SECONDS, ELITE_FACTOR, OBJECT_SECONDS, EVENT_SECONDS, STOP_SECONDS = D.killSeconds or 30, 3, 20, 60, 20
local DEFAULT_CHANCE, MAX_OBJECTIVE_SECONDS = 0.4, 1800
local FLIGHT_SPEED, FLIGHT_OVERHEAD, FLIGHT_MIN = 28, 90, 1500
local WAIT_SECONDS, RIDE_SECONDS, UNREACHABLE = 150, 150, 3600
local MAX_STOPS = 40
local MUST_DO = {'localQuestTurnIn', 'localQuestPickup', 'starterTurnIn', 'localCampIntro', 'dungeonPrep', 'urgentBags', 'questStarterItem'}

local MAX_PLANNED = 120

-- Class quests the quest data leaves open to every class (some of Forever's own, like the Rogue quest Goblin Lockpicks):
-- the quest's category is that class's own, so the quest gets the class's mark and GF offers it to that class only.
local CLASS_OF_CATEGORY = {[-61] = 256, [-81] = 1, [-82] = 64, [-141] = 2, [-161] = 128, [-162] = 8, [-261] = 4, [-262] = 16, [-263] = 1024}
for _, q in pairs(ns.ForeverQuestData and ns.ForeverQuestData.quests or {}) do
    local only = (q.classes == nil or q.classes == 0) and CLASS_OF_CATEGORY[q.zone_area]
    if only then q.classes = only end
end

-- Quests in GF's data that don't exist on Forever: never offered (map, steps, road). Owner, 2026-12-02, in Twilight Grove:
-- "This questgiver might not exist" (Field Captain Palandar's 18 Duskwood Missions, from another WoW version's event).
-- Also those the owner checked on Wowhead the same evening: not implemented, removed, never released, or placeholders
-- (REUSE, test quests, "<CHANGE TO GOSSIP>"). 3911 The Last Element was replaced by 7201.
local NOT_ON_FOREVER = {{81730, 81747}, {636, 636}, {785, 785}, {912, 912}, {1174, 1174}, {1263, 1263}, {1281, 1281}, {1283, 1283},
    {1289, 1289}, {3111, 3111}, {3911, 3911}, {5101, 5101}, {5659, 5659}, {6000, 6000}, {7681, 7682}, {7797, 7797}, {7961, 7962},
    {8001, 8001}, {8237, 8237}, {8274, 8274}, {8971, 8976}}
for _, span in ipairs(NOT_ON_FOREVER) do
    for id = span[1], span[2] do
        local q = ns.ForeverQuestData and ns.ForeverQuestData.quests and ns.ForeverQuestData.quests[id]
        if q then q.catalogOnly, q.notOnForever = true, true end
    end
end

local function num(v) if public(v) and type(v) == 'number' then return v end end
local function dismissed(id)
    if E.db and E.db.manual and E.db.manual[id] then return true end
    local untilTime = E.StepDeferredUntil and E.StepDeferredUntil(id)
    return untilTime and E.Time and untilTime > E.Time() or false
end
local function questFacts(q)
    local data = ns.ForeverQuestData
    return data and data.quests and data.quests[q]
end
local function zoneName(loc)
    if type(loc) ~= 'table' then return 'an unknown zone' end
    if type(loc.zone) == 'string' and loc.zone ~= '' then return loc.zone end
    local info = loc.mapID and call(C_Map and C_Map.GetMapInfo, loc.mapID)
    local name = type(info) == 'table' and public(info.name) and info.name
    return type(name) == 'string' and name or ('map ' .. tostring(loc.mapID))
end
-- A step's destination: where to go, and the name GF's guide arrow shows for it ("Destination: <name>").
function P.Spot(where, name)
    if type(where) ~= 'table' or not num(where.mapID) then return nil end
    return {mapID = where.mapID, x = where.x, y = where.y, zone = zoneName(where), name = where.name or name}
end
local function thousands(n)
    local s = tostring(floor(n + 0.5))
    while true do
        local t, k = s:gsub('^(%d+)(%d%d%d)', '%1,%2')
        s = t
        if k == 0 then return s end
    end
end
P.ZoneName, P.Thousands, P.Dismissed = zoneName, thousands, dismissed

-- ---------------------------------------------------------------- savings pace
local function gold(s) return num(s and s.money) or num(call(GetMoney)) or 0 end
local function ridingRank(s)
    local r = s and s.skills and s.skills.Riding
    return type(r) == 'table' and (num(r.rank) or 0) or 0
end
local function milestoneStart(m) return m.level == 40 and 10 or 40 end

-- Gold the character should have saved: milestones at 40 (riding, dual spec) and 60 (epic riding).
function P.Pace(s)
    local level = num(s and s.level) or 1
    local class = tostring(s and s.class or ''):upper()
    local g = gold(s)
    local items, need, expected = {}, 0, 0
    for _, m in ipairs(D.milestones or {}) do
        local exempt = m.exempt and m.exempt[class]
        local done = (m.key == 'riding' and ridingRank(s) >= 75) or (m.key == 'epicriding' and ridingRank(s) >= 150)
        local due = level < 40 and m.level == 40 or level >= 40 and (m.level == 60 or m.key == 'riding')
        if due and not exempt and not done then
            items[#items + 1] = m
            need = need + m.copper
            local span = m.level - milestoneStart(m)
            local share = m.level <= level and 1 or max(0, min(1, (level - milestoneStart(m)) / span))
            expected = expected + m.copper * share
        end
    end
    local short = expected > 0 and max(0, (expected - g) / expected) or 0
    return {gold = g, need = need, expected = expected, items = items, level = level,
        weight = need > 0 and (1 + 2 * min(1, short)) or 1, behind = g < expected, ready = need > 0 and g >= need}
end

local function itemLabel(m)
    local short = m.key == 'dualspec' and 'dual spec' or m.label
    return short .. ' ' .. V.Money(m.copper)
end
-- The level the savings are for: the latest milestone still due (40, or 60 from level 40).
local function paceTarget(pace)
    local target = 0
    for _, m in ipairs(pace.items) do target = max(target, m.level) end
    return target
end
function P.PaceText(pace, long)
    if not pace or pace.need <= 0 or (pace.level < 10 and not long) then return nil end
    local labels = {}
    local target = paceTarget(pace)
    for _, m in ipairs(pace.items) do labels[#labels + 1] = itemLabel(m) end
    local text = format('Savings: %s of %s for level %d (%s).', V.Money(pace.gold), V.Money(pace.need), target, concat(labels, ', '))
    if pace.behind then
        local expected = pace.expected >= 10000 and floor(pace.expected / 10000 + 0.5) * 10000 or pace.expected
        text = text .. format(' About %s by now keeps you on pace, so gold counts %.1fx in quest choices.', V.Money(expected), pace.weight)
    elseif long then
        text = text .. ' You are on pace.'
    end
    if long then
        for _, m in ipairs(pace.items) do
            if m.firstMountFree then text = text .. ' The first mount is free; 10% off at Honored with your race\'s faction.'; break end
        end
    end
    return text
end

-- ---------------------------------------------------------------- value of a quest
local function curveAt(curve, level)
    if type(curve) ~= 'table' then return nil end
    level = max(1, min(#curve, floor(level or 1)))
    return curve[level]
end
P.CurveAt = curveAt
local function xpMax()
    local m = num(call(UnitXPMax, 'player'))
    return m and m > 0 and m or nil
end

function P.QuestValue(q, s, pace, level)
    local ok, qv = pcall(V.Score, q, s)
    if not ok then qv = nil end
    local facts = questFacts(q)
    local qlevel = facts and (num(facts.level) or num(facts.min_level)) or level
    local live = qv and qv.live
    local xp, xpEst = qv and qv.xp or 0, false
    if xp <= 0 and not live then
        local base = curveAt(D.questXP, qlevel)
        if base then xp, xpEst = V.XPAt(base, qlevel, level), true end
        local offered = P.OfferedXP and P.OfferedXP(q, level)
        if offered then xp, xpEst = offered, false end
    end
    local money, goldEst = qv and qv.gold or 0, false
    if money <= 0 and not live then
        local base = curveAt(D.questMoney, qlevel)
        if base then money, goldEst = base, true end
    end
    local cap = xpMax()
    local share = cap and level < (num(call(GetMaxPlayerLevel)) or 60) and xp / cap or 0
    local gear, prof = qv and qv.gear or 0, qv and qv.profession or 0
    local weight = pace and pace.weight or 1
    local goldShare = min(1, money / max(1, level * level * 20))
    local value = gear * 1.0 + share * 3 * 0.8 + goldShare * 0.4 * weight + prof * 0.6
    -- The reward at the end of its chain counts too, so the early steps of a chain aren't undervalued (Stage 1, 2026-12-02).
    local chainEnd, chainGear, chainGold = nil, 0, 0
    if P.ChainEnd then chainEnd, chainGear, chainGold = P.ChainEnd(q, s) end
    local chain = chainEnd and (chainGear + min(1, chainGold / max(1, level * level * 20)) * 0.4 * weight) or 0
    return {quest = q, value = value + chain, xp = xp, xpEst = xpEst, share = share, gold = money, goldEst = goldEst, gear = gear,
        chain = chain, chainEnd = chainEnd, chainGear = chainGear,
        reason = qv and qv.reason, item = qv and qv.gear and qv.gear >= 0.15 and qv.reason or nil}
end

-- ---------------------------------------------------------------- time
local function objectiveItem(facts, slot)
    for _, o in ipairs(facts and facts.objectives or {}) do
        if o.n == slot and o.kind == 'item' then return o.target end
    end
end
local function itemSeconds(item, need, kill)
    local chance = item and D.dropChance and D.dropChance[item] or DEFAULT_CHANCE
    return min(MAX_OBJECTIVE_SECONDS, need / max(chance, 0.02) * kill)
end
local function factsSeconds(facts, kill)
    local total = 0
    for _, o in ipairs(facts and facts.objectives or {}) do
        local need = num(o.count) or 1
        if o.kind == 'kill' then total = total + need * kill
        elseif o.kind == 'item' then total = total + itemSeconds(o.target, need, kill)
        elseif o.kind == 'object' then total = total + need * OBJECT_SECONDS
        else total = total + EVENT_SECONDS end
    end
    return total
end
P.FactsSeconds = factsSeconds
-- Seconds per kill while questing (elite quests take longer).
function P.KillSeconds(facts) return KILL_SECONDS * ((facts and facts.elite) and ELITE_FACTOR or 1) end
-- Seconds of work left on a quest: kills, drops (by drop chance), objects and events.
function P.WorkSeconds(row, s)
    local facts = questFacts(row.quest)
    local kill = P.KillSeconds(facts)
    local live = s and s.quests and s.quests[row.quest]
    local objectives = type(live) == 'table' and type(live.objectives) == 'table' and live.objectives
    if not objectives then return row.kind == 'turnin' and 0 or factsSeconds(facts, kill) end
    local total = 0
    for slot, o in ipairs(objectives) do
        if type(o) == 'table' and o.finished ~= true then
            local need = max(0, (num(o.numRequired) or 1) - (num(o.numFulfilled) or 0))
            if o.type == 'monster' then total = total + need * kill
            elseif o.type == 'item' then total = total + itemSeconds(objectiveItem(facts, slot), need, kill)
            elseif o.type == 'object' then total = total + need * OBJECT_SECONDS
            elseif need > 0 then total = total + EVENT_SECONDS end
        end
    end
    return total
end

-- Travel speed: running, or riding once trained (60% faster at skill 75, 100% at 150).
local function runSpeed(s)
    local _, run = call(GetUnitSpeed, 'player')
    run = num(run)
    run = run and run >= 7 and run or 7
    local riding = ridingRank(s or E.state)
    return riding >= 150 and max(run, 14) or riding >= 75 and max(run, 11.2) or run
end
P.RunSpeed = runSpeed
local worldCache = setmetatable({}, {__mode = 'k'})
local function world(loc)
    if type(loc) ~= 'table' or not loc.mapID then return nil end
    local w = worldCache[loc]
    if w == nil then
        local ok, i, x, y = pcall(E.World, loc.mapID, loc.x, loc.y)
        w = ok and i and x and y and {i, x, y} or false
        worldCache[loc] = w
    end
    return w or nil
end
P.World = world
local function yards(a, b)
    local p, q = world(a), world(b)
    if p and q and p[1] == q[1] then return sqrt((p[2] - q[2]) ^ 2 + (p[3] - q[3]) ^ 2) end
end
-- ---------------------------------------------------------------- flight paths
-- Each character's flight paths are read whenever the flight map opens (its current and reachable points are the
-- known ones) and kept with the character. On a continent whose flight map GF hasn't seen yet, it guesses: the home
-- city's flight master and those in zones where the character has finished quests.
local HOME_FLIGHT = {Human = 352, Dwarf = 1573, Gnome = 1573, NightElf = 3838, Orc = 3310, Troll = 3310, Scourge = 4551, Tauren = 2995}
local NODE_MATCH_YARDS, FLIGHT_NEAR_SECONDS, GUESS_QUESTS, MEASURED_OVERHEAD = 250, 90, 2, 30
local EMPTY = {}
-- Where a plan built in slices may stop for this frame (PlanSlices.lua, live-audit 30): only between the planner's own
-- steps, never inside a pcall, a sort or a callback. Nothing happens outside a sliced build.
local function pause()
    local f = E.PlanPause
    if f then f() end
end
P.flightStamp, P.FlightMatchYards = 0, NODE_MATCH_YARDS
local function spot(loc, extra)
    local w = world(loc)
    if not w then return nil end
    local p = {mapID = loc.mapID, x = loc.x, y = loc.y, name = loc.name, w = w}
    for k, v in pairs(extra or EMPTY) do p[k] = v end
    return p
end
local function nearest(w, list)
    local best, bestD
    for _, n in ipairs(list) do
        if n.w[1] == w[1] then
            local d = sqrt((n.w[2] - w[2]) ^ 2 + (n.w[3] - w[3]) ^ 2)
            if not bestD or d < bestD then best, bestD = n, d end
        end
    end
    return best, bestD
end
P.NearestSpot = nearest
local masterCache = {}
-- Flight masters a character of this faction can use, with world positions.
function P.FlightMasters(faction)
    local key = tostring(faction)
    if not masterCache[key] then
        local list = {}
        for _, fm in ipairs(D.flightMasters or EMPTY) do
            if fm.faction == 'Neutral' or fm.faction == faction then list[#list + 1] = spot(fm, {npc = fm.npc}) end
        end
        masterCache[key] = list
    end
    return masterCache[key]
end
-- Read the open flight map: every flight point on it, and whether this character knows it.
function P.LearnFlights()
    if not E.db then return end
    local map = num(call(GetTaxiMapID))
    local nodes = map and call(C_TaxiMap and C_TaxiMap.GetAllTaxiNodes, map)
    local states = Enum and Enum.FlightPathState
    if type(nodes) ~= 'table' or type(states) ~= 'table' then return end
    local seen, any = {}, false
    for _, node in ipairs(nodes) do
        local id = type(node) == 'table' and num(node.nodeID)
        local p, x, y = id and node.position
        if type(p) == 'table' then
            if p.GetXY then x, y = call(p.GetXY, p) else x, y = p.x, p.y end
        end
        x, y = num(x), num(y)
        if x and y then
            local name = public(node.name) and type(node.name) == 'string' and node.name or nil
            seen[id] = {name = name, x = x * 100, y = y * 100, known = node.state == states.Current or node.state == states.Reachable}
            any = true
        end
    end
    if not any then return end
    E.db.flightNodes = type(E.db.flightNodes) == 'table' and E.db.flightNodes or {}
    E.db.flightNodes[map] = {seen = num(call(time)) or 0, nodes = seen}
    P.flightStamp, P.cache, P.road = P.flightStamp + 1, nil, nil
end
-- Zones where the character has finished quests (for the guess on continents not seen yet).
local zoneCache = {}
local function questZones(s)
    local done = 0
    for _ in pairs(s.completed or EMPTY) do done = done + 1 end
    if zoneCache.done == done and zoneCache.faction == s.faction then return zoneCache.zones end
    local zones, place, quests = {}, P.QuestPlace, ns.ForeverQuestData and ns.ForeverQuestData.quests
    for id in pairs(s.completed or EMPTY) do
        local evidence = ns.QuestLocationEvidence and ns.QuestLocationEvidence[id]
        local zone = evidence and num(evidence.zoneMapID)
        if not zone and place and quests and quests[id] then
            local _, z = place(id, quests[id])
            zone = z
        end
        if zone then zones[zone] = (zones[zone] or 0) + 1 end
    end
    zoneCache.done, zoneCache.faction, zoneCache.zones = done, s.faction, zones
    return zones
end
-- Flight points the character can use: what the flight map showed, or the guess where it hasn't been seen.
-- Returns the known points, every point seen on a flight map, and the continents (world instances) seen.
function P.KnownFlights(s)
    s = s or P.flightState or E.state
    if type(s) ~= 'table' then return EMPTY, EMPTY, EMPTY end
    local c = P.flightCache
    if c and c.s == s and c.stamp == P.flightStamp then return c.known, c.all, c.seen end
    local zones = questZones(s)
    if c and c.zones == zones and c.stamp == P.flightStamp and c.faction == s.faction and c.race == s.race then
        c.s = s
        return c.known, c.all, c.seen
    end
    local known, all, seen = {}, {}, {}
    local saved = E.db and type(E.db.flightNodes) == 'table' and E.db.flightNodes or EMPTY
    for map, rec in pairs(saved) do
        for id, n in pairs(type(rec) == 'table' and type(rec.nodes) == 'table' and rec.nodes or EMPTY) do
            local p = type(n) == 'table' and spot({mapID = map, x = n.x, y = n.y, name = n.name}, {node = id, known = n.known and true or false})
            if p then
                seen[p.w[1]] = true
                all[#all + 1] = p
                if p.known then known[#known + 1] = p end
            end
        end
    end
    local home = HOME_FLIGHT[tostring(s.race or '')]
    for _, fm in ipairs(P.FlightMasters(s.faction)) do
        if not seen[fm.w[1]] and (fm.npc == home or (zones[fm.mapID] or 0) >= GUESS_QUESTS) then known[#known + 1] = fm end
    end
    P.flightCache = {s = s, stamp = P.flightStamp, zones = zones, faction = s.faction, race = s.race, known = known, all = all, seen = seen}
    return known, all, seen
end
-- On one continent: overland, or by air between the known flight points nearest each end (measured flight times
-- where GF has them).
local function direct(a, b, d, speed, nodes)
    local t = d / speed
    if d > FLIGHT_MIN and nodes and nodes[2] then
        local na, da = nearest(world(a), nodes)
        local nb, db = nearest(world(b), nodes)
        if na and nb and na ~= nb then
            local durations = E.db and type(E.db.flightDurations) == 'table' and E.db.flightDurations
            local measured = durations and na.node and nb.node and num(durations[na.node .. ':' .. nb.node])
            local air = measured and (measured + MEASURED_OVERHEAD)
                or FLIGHT_OVERHEAD + sqrt((na.w[2] - nb.w[2]) ^ 2 + (na.w[3] - nb.w[3]) ^ 2) / FLIGHT_SPEED
            t = min(t, (da + db) / speed + air)
        end
    end
    return t
end
-- Links on one continent (live-audit 60): a portal, the Skyborne's glide (Walk on Air), a set flight. Taken when
-- quicker than the way overland, up to MAX_LINKS in a row (the glide, then the flight to Orgrimmar; a cap so that a
-- travel time, asked for thousands of times a plan, stays cheap). Every other kind in D.transports crosses between
-- continents. A route may name the one race that can take it, its price in copper and its own words (how).
-- What each kind of route is: link (on one continent), lead (a step of its own leads to it: P.CrossingStep), action
-- (its own words say what to do: "glide across with Walk on Air"), seconds (a link's time; else as a flight), word (what
-- the player calls it; else the kind: tram, ferry, zeppelin, skycutter), title (its step's).
local KINDS = {
    ship = {word = 'boat'},
    skycutter = {lead = true},
    portal = {link = true, lead = true, seconds = 10, title = 'Take the portal to %s'},
    glide = {link = true, lead = true, action = true, seconds = 45, title = 'Glide across to %s'},
    flight = {link = true, lead = true, action = true, title = 'Fly to %s'},
}
local NO_KIND = {}
local MAX_LINKS = 2
local function kindOf(route) return KINDS[route.kind] or NO_KIND end
-- The race GF plans for: Skyborne by race ids (95, 96) whatever the client calls the race, as QuestValue.lua does.
local function raceOf(s)
    if type(s) ~= 'table' then return nil end
    return (s.raceId == 95 or s.raceId == 96) and 'Skyborne' or s.race
end
local function usable(route, faction, race)
    return (route.faction == 'Neutral' or route.faction == faction) and (route.race == nil or route.race == race)
end
local linkList = {}
local function links()
    local all = D.transports or EMPTY
    if linkList.all ~= all then
        linkList = {all = all}
        for _, route in ipairs(all) do if kindOf(route).link then linkList[#linkList + 1] = route end end
    end
    return linkList
end
local function linkSeconds(link)
    return kindOf(link).seconds or FLIGHT_OVERHEAD + (yards(link.from, link.to) or 0) / FLIGHT_SPEED
end
-- Seconds from a to b on one continent, and the links taken in order (none, or up to MAX_LINKS).
local function overland(a, b, d, speed, nodes, faction, race, taken)
    local seconds, first, second = direct(a, b, d, speed, nodes), nil, nil
    if taken >= MAX_LINKS then return seconds end
    for _, link in ipairs(links()) do
        if usable(link, faction, race) then
            local toLink, fromLink = yards(a, link.from), yards(link.to, b)
            -- Only a link that brings both ends nearer can help.
            if toLink and fromLink and toLink + fromLink < d then
                local rest, after = overland(link.to, b, fromLink, speed, nodes, faction, race, taken + 1)
                local via = direct(a, link.from, toLink, speed, nodes) + linkSeconds(link) + rest
                if via < seconds then seconds, first, second = via, link, after end
            end
        end
    end
    return seconds, first, second
end
-- Seconds from a to b: overland on one continent (portals and other links included); by ship, zeppelin or
-- skycutter between continents. `nodes` are the flight points that may be used (default: the ones this character
-- knows). With `legs`, the transports and links taken are put in it, in order.
local function travel(a, b, speed, faction, nodes, race, legs)
    if not (a and b) then return nil end
    speed = speed or 7
    nodes = nodes or P.KnownFlights()
    local d = yards(a, b)
    if d then
        local seconds, first, second = overland(a, b, d, speed, nodes, faction, race, 0)
        if legs then legs[#legs + 1] = first; legs[#legs + 1] = second end
        return seconds
    end
    local best, way
    for _, crossing in ipairs(D.transports or EMPTY) do
        if not kindOf(crossing).link and usable(crossing, faction, race) then
            local toDock, fromDock = yards(a, crossing.from), yards(crossing.to, b)
            if toDock and fromDock then
                local before, b1, b2 = overland(a, crossing.from, toDock, speed, nodes, faction, race, 0)
                local after, a1, a2 = overland(crossing.to, b, fromDock, speed, nodes, faction, race, 0)
                local total = before + WAIT_SECONDS + RIDE_SECONDS + after
                if not best or total < best then
                    best = total
                    if legs then way = {b1, b2, crossing, a1, a2} end
                end
            end
        end
    end
    if way then for i = 1, 5 do if way[i] then legs[#legs + 1] = way[i] end end end
    return best
end
-- The race is the planned character's (P.KnownFlights' own): the Skyborne's glide and flight are theirs only.
function P.TravelSeconds(a, b, speed, faction, nodes)
    return travel(a, b, speed, faction, nodes, raceOf(P.flightState or E.state))
end
-- The transports and links on the quickest way from a to b for character s, in order (empty when there are none),
-- and the seconds.
function P.Legs(a, b, speed, s)
    local legs = {}
    local seconds = travel(a, b, speed, s and s.faction, nil, raceOf(s), legs)
    return legs, seconds
end
-- One leg in words: its own How with the price ("take the tower lift, fly to Orgrimmar (50c)"), the portal to a
-- place, or the crossing from one place to another.
local function legWords(leg)
    local kind = kindOf(leg)
    if kind.action then return leg.how .. (leg.copper and format(' (%dc)', leg.copper) or '') end
    if leg.kind == 'portal' then return format('the portal to %s', leg.to.name) end
    return format('the %s from %s to %s', kind.word or leg.kind, leg.from.name, leg.to.name)
end
-- The way in words: "Take the skycutter from Valanaar to Dalaran, then the portal to Stormwind City"; ", then on to
-- <name>" when the last leg doesn't land there; a warning when a leg costs more than the money carried.
function P.LegsText(legs, s, name)
    if not (legs and legs[1]) then return nil end
    local parts, short = {}, nil
    for i, leg in ipairs(legs) do
        local text = legWords(leg)
        if i == 1 then
            text = kindOf(leg).action and (text:sub(1, 1):upper() .. text:sub(2)) or 'Take ' .. text
        else
            -- After an action the rest is one string of actions; after a crossing or portal, ", then".
            text = (kindOf(legs[i - 1]).action and ', ' or ', then ') .. text
        end
        parts[#parts + 1] = text
        if leg.copper and gold(s) < leg.copper and not short then short = leg.copper end
    end
    local last = legs[#legs]
    if name and last.to.name ~= name then parts[#parts + 1] = format(', then on to %s', name) end
    if short then parts[#parts + 1] = format(' (you have under %dc: attack a few things or finish a quest first)', short) end
    return concat(parts)
end
-- The title of the step that leads to a leg: "Take the skycutter to Dalaran", "Glide across to Thunder Bluff".
local function legTitle(leg)
    local kind = kindOf(leg)
    return kind.title and format(kind.title, leg.to.name) or format('Take the %s to %s', kind.word or leg.kind, leg.to.name)
end
-- A flight master within a short walk whose flight path the character lacks, for a one-line mention (a ring's Hub).
-- Never a step (owner, 2026-12-04), and never on a continent whose flight map GF hasn't seen: GF only learns which
-- flight paths you know when you open a flight map yourself.
function P.FlightErrand(s, speed)
    local here = s and s.position and world(s.position)
    if not here then return nil end
    local _, all, seen = P.KnownFlights(s)
    local masters = P.FlightMasters(s.faction)
    local best, bestT
    local function consider(p)
        local t = sqrt((p.w[2] - here[2]) ^ 2 + (p.w[3] - here[3]) ^ 2) / (speed or 7)
        if t <= FLIGHT_NEAR_SECONDS and (not bestT or t < bestT) then best, bestT = p, t end
    end
    for _, fm in ipairs(masters) do
        if fm.w[1] == here[1] then
            local node, d = nearest(fm.w, all)
            if seen[here[1]] and node and d <= NODE_MATCH_YARDS and not node.known then consider(fm) end
        end
    end
    -- Flight points the flight map showed that GF has no flight master for (Forever's new ones): the point itself.
    for _, node in ipairs(all) do
        if node.w[1] == here[1] and not node.known and node.name then
            local _, d = nearest(node.w, masters)
            if not d or d > NODE_MATCH_YARDS then consider(node) end
        end
    end
    if not best then return nil end
    local body
    if best.npc then
        body = format('%s in %s has a flight path you don\'t have yet. Talk to them to learn it; GF then plans trips with it.', best.name, zoneName(best))
    else
        body = format('%s is a flight path you don\'t have yet. Talk to the flight master there to learn it; GF then plans trips with it.', best.name)
    end
    return {id = 'gf-plan:flight:' .. tostring(best.npc or best.node), kind = 'information', category = 'Questing',
        title = 'Get the flight path: ' .. best.name, body = body,
        destination = P.Spot(best, 'Flight master'), planFlight = true, questStep = false}
end
-- One line for /gfg plan.
function P.FlightSummary(s)
    local here = s and s.position and world(s.position)
    if not here then return nil end
    local known, all, seen = P.KnownFlights(s)
    local k, n = 0, 0
    if seen[here[1]] then
        for _, p in ipairs(all) do
            if p.w[1] == here[1] then n = n + 1; if p.known then k = k + 1 end end
        end
        return format('Flight paths: you know %d of the %d on this continent; trips use only those.', k, n)
    end
    for _, p in ipairs(known) do if p.w[1] == here[1] then k = k + 1 end end
    return format('Flight paths: GF hasn\'t seen your flight map on this continent yet, so it assumes %d (your home city\'s and those in zones where you have done quests). Open any flight master\'s map once to correct it.', k)
end

-- ---------------------------------------------------------------- routes
-- Leg times are kept for one plan build (trips are routed again from different starts while the plan is made).
local weakKeys = {__mode = 'k'}
local legMemo = setmetatable({}, weakKeys)
local function legSeconds(a, b, speed, faction)
    local row = legMemo[a]
    if not row then
        row = setmetatable({}, weakKeys)
        legMemo[a] = row
    end
    local t = row[b]
    if not t then
        t = P.TravelSeconds(a, b, speed, faction) or UNREACHABLE
        row[b] = t
    end
    return t
end
local function matrix(points, speed, faction)
    local m, n = {}, #points
    for i = 1, n do m[i] = {[i] = 0} end
    for i = 1, n do
        for j = i + 1, n do
            local t = legSeconds(points[i], points[j], speed, faction)
            m[i][j], m[j][i] = t, t
        end
    end
    return m
end
local function pathLength(m, order)
    local total = 0
    for i = 2, #order do total = total + m[order[i - 1]][order[i]] end
    return total
end
-- Open path from point 1 (the start) through every other point: nearest neighbour, then 2-opt. `fixed` is visited
-- first; with `toEnd`, point n is where the path must finish (the way on to the next trip).
function P.Route(m, n, fixed, toEnd)
    local order, used = {1}, {[1] = true}
    if fixed then order[2], used[fixed] = fixed, true end
    if toEnd then used[n] = true end
    while #order < (toEnd and n - 1 or n) do
        local last, best, bestT = order[#order], nil, huge
        for j = 2, n do
            if not used[j] and m[last][j] < bestT then best, bestT = j, m[last][j] end
        end
        order[#order + 1], used[best] = best, true
    end
    if toEnd then order[n] = n end
    local first, stop = fixed and 3 or 2, toEnd and n - 1 or n
    for _ = 1, 8 do
        local improved = false
        for i = first, stop - 1 do
            for k = i + 1, stop do
                local a, b, c, d = order[i - 1], order[i], order[k], order[k + 1]
                local before = m[a][b] + (d and m[c][d] or 0)
                local after = m[a][c] + (d and m[b][d] or 0)
                if after + 0.01 < before then
                    local x, y = i, k
                    while x < y do order[x], order[y] = order[y], order[x]; x, y = x + 1, y - 1 end
                    improved = true
                end
            end
        end
        if not improved then break end
    end
    return order, pathLength(m, order)
end

-- ---------------------------------------------------------------- Stage 2 helpers
-- Every zone has a ring or a Host Hub (zone-rings 27), and a Capital's quests are its home ring's (zone-rings 29, Q9):
-- the pre-ring "one loop per hub" planner is gone (live-audit 07). These helpers share one table (S2): this file is
-- close to Lua 5.1's limit of 200 locals.
local S2 = {HUB_YARDS = 200}
do
local HUB_YARDS = S2.HUB_YARDS
local function endPoint(q)
    local e = ns.QuestLocationEvidence and ns.QuestLocationEvidence[q]
    local p = type(e) == 'table' and type(e.endPoints) == 'table' and e.endPoints[1]
    return type(p) == 'table' and num(p.mapID) and p or nil
end
S2.endPoint = endPoint
function S2.near(a, b)
    local d = a and b and yards(a, b)
    return d ~= nil and d <= HUB_YARDS
end
-- A ring's Petals run back to back: later parts follow the first one wherever it lands.
function S2.keepSiblings(blocks)
    local out, placed = {}, {}
    for _, b in ipairs(blocks) do
        if not placed[b] then
            out[#out + 1], placed[b] = b, true
            if b.siblingOf then
                for _, c in ipairs(blocks) do
                    if not placed[c] and c.siblingOf == b.siblingOf then out[#out + 1], placed[c] = c, true end
                end
            end
        end
    end
    return out
end
end

-- `toward`: where the character goes after this trip, so the trip ends on that side.
local function routeBlock(block, start, speed, faction, toward)
    if block.holiday and ns.RingPlan.RouteHoliday(block, start, speed, faction) then return end
    if block.ring and ns.RingPlan.Route(block, start, speed, faction) then return end
    local points = {start or block.stops[1].loc}
    for _, st in ipairs(block.stops) do points[#points + 1] = st.loc end
    if toward then points[#points + 1] = toward end
    local m = matrix(points, speed, faction)
    local order, travel = P.Route(m, #points, nil, toward ~= nil)
    local stops = #order
    if toward then
        stops = stops - 1
        travel = travel - m[order[stops]][order[stops + 1]]
    end
    block.travel, block.route = travel, {}
    for i = 2, stops do block.route[#block.route + 1] = block.stops[order[i] - 1] end
    block.last = block.route[#block.route] and block.route[#block.route].loc
    block.minutes = (travel + block.work) / 60
end

-- ---------------------------------------------------------------- class training
-- Every class's trainer spells, levels and costs come with GF (PlanData, WhatsTraining's Forever data). When a class
-- trainer window opens GF also reads it, so prices there (with any reputation discount) replace the listed ones.
local TRAINING_LOOKBACK = 9 -- untrained ranks older than this many levels are taken as deliberate skips
local RACE_IDS = {Human = 1, Orc = 2, Dwarf = 3, NightElf = 4, Scourge = 5, Tauren = 6, Gnome = 7, Troll = 8}
local function spellKnown(id)
    return id ~= nil and (call(IsPlayerSpell, id) == true or call(IsSpellKnown, id) == true)
end
local function playerClass()
    local _, class = call(UnitClass, 'player')
    return type(class) == 'string' and class:upper() or nil
end
local function isClassTrainer(class)
    if call(IsTradeskillTrainer) == true then return false end
    local id = E.NPCID and E.NPCID(call(UnitGUID, 'npc'))
    local name = call(UnitName, 'npc')
    for _, t in ipairs(D.classTrainers and D.classTrainers[class] or {}) do
        if (id and t.npc == id) or (type(name) == 'string' and t.name == name) then return true end
    end
    return false
end
function P.ReadTrainer()
    local class = playerClass()
    if not (E.db and class and isClassTrainer(class)) then return end
    local store = type(E.db.planTraining) == 'table' and E.db.planTraining or {}
    store.services = type(store.services) == 'table' and store.services or {}
    local read = 0
    for i = 1, num(call(GetNumTrainerServices)) or 0 do
        local name, sub, kind = call(GetTrainerServiceInfo, i)
        local link = call(GetTrainerServiceItemLink, i)
        local spell = type(link) == 'string' and tonumber(link:match('spell:(%d+)')) or nil
        if public(name) and type(name) == 'string' and (kind == 'available' or kind == 'unavailable' or kind == 'used') then
            local rank = public(sub) and type(sub) == 'string' and sub ~= '' and sub or nil
            -- Keyed by spell when the client gives one; otherwise by name and rank, with "used" from this visit.
            store.services[spell or (name .. (rank and (' ' .. rank) or ''))] = {name = name, rank = rank, spell = spell,
                level = num(call(GetTrainerServiceLevelReq, i)), cost = num(call(GetTrainerServiceCost, i)), used = kind == 'used' or nil}
            read = read + 1
        end
    end
    if read > 0 then
        E.db.planTraining = store
        E.db.planTrainedLevel = num(call(UnitLevel, 'player'))
        P.cache = nil
        P.trainingStamp = P.trainingStamp + 1
        if ns.ProfessionGuide then ns.ProfessionGuide.dirty = true end
    end
end
-- Trainer spells from level `from` to `to` the character can learn: right race and faction, talent known, and the
-- ranks it builds on known or learned earlier in the same walk. `have` (optional) carries learned spells between calls.
function P.ClassSpells(s, from, to, have)
    local byLevel = D.classSpells and D.classSpells[tostring(s and s.class or ''):upper()]
    if not byLevel then return nil, 0 end
    have = have or {}
    local race, faction = num(s.raceId) or RACE_IDS[tostring(s.race or '')], s.faction
    local function known(id) return have[id] or spellKnown(id) end
    local list, cost = {}, 0
    for level = max(1, from), to do
        for _, sp in ipairs(byLevel[level] or {}) do
            local id = sp[1]
            if (not sp.r or sp.r == race) and (not sp.f or sp.f == faction) and (not sp.t or known(sp.t)) and not known(id) then
                local ready = true
                for _, r in ipairs(sp.req or {}) do
                    if not known(r) then ready = false break end
                end
                if ready then
                    have[id] = true
                    list[#list + 1] = {spell = id, level = level, cost = sp[2]}
                    cost = cost + sp[2]
                end
            end
        end
    end
    return list, cost
end
-- Class abilities learned from quests (PlanData.classQuests) for this character's class and race.
function P.ClassQuestList(s)
    local race = num(s.raceId) or RACE_IDS[tostring(s.race or '')]
    local out = {}
    for _, v in ipairs(D.classQuests and D.classQuests[tostring(s.class or ''):upper()] or {}) do
        for _, r in ipairs(v.races or {}) do
            if r == race then out[#out + 1] = v break end
        end
    end
    return out
end
local function questDone(id, s)
    local live = s.quests and s.quests[id]
    return (s.completed and s.completed[id]) or type(live) == 'table' and (live.rewarded == true or live.rewarded == 1) or false
end
-- The next quest of a chain to pick up: walk back through unfinished required quests.
local function chainStart(id, s)
    for _ = 1, 12 do
        local q = questFacts(id)
        local back
        for _, p in ipairs(q and q.prerequisites or {}) do
            if not p.breadcrumb and type(p.pre) == 'number' and p.pre > 0 and not questDone(p.pre, s) then back = p.pre break end
        end
        if not back then return id end
        id = back
    end
    return id
end
-- Class quests open now: level reached, ability not known, reward quest not done and the chain not under way.
function P.ClassQuestsDue(s)
    local level, due, seen = num(s.level) or 1, {}, {}
    for _, v in ipairs(P.ClassQuestList(s)) do
        if v.level <= level and not seen[v.spell] and not spellKnown(v.spell) then
            local done = false
            for _, q in ipairs(v.quests or {}) do if questDone(q, s) then done = true end end
            local start = not done and v.quests and v.quests[1] and chainStart(v.quests[1], s)
            local live = start and s.quests and s.quests[start]
            if start and not (type(live) == 'table' and live.inLog) then
                seen[v.spell] = true
                due[#due + 1] = {spell = v.spell, name = v.name, level = v.level, quest = start}
            end
        end
    end
    return due
end
-- ---------------------------------------------------------------- pickup spots GF lacks
-- Plan data may carry extra pickup spots (D.questStarts, only in the owner's own build) for quests with no spot in
-- GF's own data: no verified start point and no spawn record of a quest giver off the continent maps. They are
-- used only while GF itself has none for that quest.
local CONTINENT_MAPS = {[946] = true, [947] = true, [1414] = true, [1415] = true}
local function ownStartSpot(id)
    local evidence = ns.QuestLocationEvidence and ns.QuestLocationEvidence[id]
    if evidence and type(evidence.startPoints) == 'table' and evidence.startPoints[1] then return true end
    local data = ns.ForeverQuestData
    local q = data and data.quests and data.quests[id]
    for _, src in ipairs(q and q.starts or EMPTY) do
        for _, p in ipairs(data.spawns and data.spawns[tostring(src.kind) .. ':' .. tostring(src.id)] or EMPTY) do
            if p.mapID and not CONTINENT_MAPS[p.mapID] then return true end
        end
    end
    return false
end
function P.FallbackStart(id)
    local learned = E.db and type(E.db.learnedStarts) == 'table' and E.db.learnedStarts[id]
    local p = D.questStarts and D.questStarts[id] or learned
    if type(p) ~= 'table' or ownStartSpot(id) then return nil end
    local data = ns.ForeverQuestData
    local name = p.npc and data and data.names and data.names['npc:' .. p.npc]
    return {mapID = p.mapID, x = p.x, y = p.y, name = type(name) == 'string' and name or 'Quest giver', zone = zoneName({mapID = p.mapID}),
        npcID = p.npc, source = 'plan data pickup spot', evidence = 'plan-data-quest-giver'}
end
-- Learned as you play: when a quest giver's window opens for a quest GF has no pickup spot for (not one started from
-- an item), where the character stands is that quest's pickup spot from now on (kept per character).
function P.LearnStart(id)
    if not E.db or P.FallbackStart(id) or ownStartSpot(id) then return end
    local data = ns.ForeverQuestData
    local q = data and data.quests and data.quests[id]
    local start = q and q.starts and q.starts[1]
    if not q or (start and start.kind == 'item') then return end
    local here = E.CurrentPosition and E.CurrentPosition()
    if type(here) ~= 'table' or not (num(here.mapID) and num(here.x) and num(here.y)) then return end
    local npc = E.NPCID and E.NPCID(call(UnitGUID, 'npc'))
    E.db.learnedStarts = type(E.db.learnedStarts) == 'table' and E.db.learnedStarts or {}
    E.db.learnedStarts[id] = {mapID = here.mapID, x = floor(here.x * 10 + 0.5) / 10, y = floor(here.y * 10 + 0.5) / 10, npc = npc}
    if ns.QuestMap and ns.QuestMap.ResetStarts then ns.QuestMap.ResetStarts() end
    P.road = nil
end
-- GF's guide asks this hook for a quest's pickup spot before its own records; the fallback answers only when the
-- reviewed contacts have nothing and GF has no spot at all.
local resolveContact = ns.ResolveQuestContact
ns.ResolveQuestContact = function(quest, start, context)
    local found = resolveContact and resolveContact(quest, start, context)
    if found or not start or context ~= nil then return found end
    return P.FallbackStart(type(quest) == 'table' and quest.id or quest)
end

local function questStartPoint(id)
    local evidence = ns.QuestLocationEvidence and ns.QuestLocationEvidence[id]
    local points = evidence and evidence.startPoints
    local p = type(points) == 'table' and points[1]
    return type(p) == 'table' and p.mapID and {mapID = p.mapID, x = p.x, y = p.y, zone = zoneName(p)} or P.FallbackStart(id)
end
P.QuestStartPoint = questStartPoint   -- a Class trip's next pickup (RingPlan.lua, ticket zone-rings 19)
local function spellLabel(id)
    -- The newer spell-name call first, as Main.lua does (the older one gave nothing in game: "spell 348").
    local name = call(C_Spell and C_Spell.GetSpellName, id) or call(GetSpellInfo, id)
    local rank = call(GetSpellSubtext, id)
    name = public(name) and type(name) == 'string' and name or ('spell ' .. id)
    return name, public(rank) and type(rank) == 'string' and rank ~= '' and rank or nil
end
-- Abilities the character can learn now, with the next level that brings more (cached until the level,
-- a trainer reading or the spellbook changes).
P.trainingStamp = 0
function P.Training(s)
    local level = num(s and s.level) or 1
    local cached = P.trainingCache
    if cached and cached.level == level and cached.stamp == P.trainingStamp and cached.class == s.class then return cached.value end
    local value = P.TrainingNow(s, level)
    P.trainingCache = {level = level, stamp = P.trainingStamp, class = s.class, value = value}
    return value
end
function P.TrainingNow(s, level)
    local services = E.db and type(E.db.planTraining) == 'table' and E.db.planTraining.services
    local read = type(services) == 'table' and services or {}
    local offline = P.ClassSpells(s, level - TRAINING_LOOKBACK, level)
    if offline then
        local list, cost = {}, 0
        for _, sp in ipairs(offline) do
            local sv = read[sp.spell]
            local name, rank = spellLabel(sp.spell)
            local entry = {name = sv and sv.name or name, rank = sv and sv.rank or rank, spell = sp.spell, level = sp.level,
                cost = sv and sv.cost or sp.cost}
            list[#list + 1], cost = entry, cost + entry.cost
        end
        sort(list, function(a, b)
            if a.level ~= b.level then return a.level < b.level end
            return a.name < b.name
        end)
        local nextLevel
        for lv = level + 1, 60 do
            local upcoming = P.ClassSpells(s, lv, lv, {})
            if upcoming and #upcoming > 0 then nextLevel = lv break end
        end
        return {list = list, cost = cost, nextLevel = nextLevel, seen = true, offline = true}
    end
    if next(read) then
        local list, cost, nextLevel = {}, 0, nil
        for spell, sv in pairs(read) do
            if not sv.used and sv.level and not spellKnown(sv.spell or (type(spell) == 'number' and spell or nil)) then
                if sv.level <= level then
                    list[#list + 1] = sv
                    cost = cost + (sv.cost or 0)
                elseif not nextLevel or sv.level < nextLevel then
                    nextLevel = sv.level
                end
            end
        end
        sort(list, function(a, b)
            if (a.level or 0) ~= (b.level or 0) then return (a.level or 0) < (b.level or 0) end
            return a.name < b.name
        end)
        return {list = list, cost = cost, nextLevel = nextLevel, seen = true}
    end
    local trained = E.db and num(E.db.planTrainedLevel)
    return {list = {}, cost = 0, guess = level >= 10 and level % 2 == 0 and (not trained or trained < level)}
end
local function nearestClassTrainer(s, speed)
    local best, bestSeconds
    for _, t in ipairs(D.classTrainers and D.classTrainers[tostring(s.class or ''):upper()] or {}) do
        if not t.faction or t.faction == s.faction then
            local seconds = P.TravelSeconds(s.position, t, speed, s.faction)
            if seconds and (not bestSeconds or seconds < bestSeconds) then best, bestSeconds = t, seconds end
        end
    end
    return best, bestSeconds
end
local function abilityNames(list, limit)
    local names = {}
    for i, sv in ipairs(list) do
        if i > limit then names[#names + 1] = format('%d more', #list - limit) break end
        names[#names + 1] = sv.rank and (sv.name .. ' (' .. sv.rank .. ')') or sv.name
    end
    return concat(names, ', ')
end
P.AbilityNames = abilityNames
function P.TrainingNote(s, training, speed)
    if not training or (#training.list == 0 and not training.guess) then return nil end
    local t, seconds = nearestClassTrainer(s, speed)
    local what = training.guess and format('new abilities are likely at level %d', num(s.level) or 0)
        or format('%d new %s at your class trainer (%s)', #training.list, #training.list == 1 and 'ability' or 'abilities', V.Money(training.cost))
    local where = t and format('%s in %s, about %d min away', t.name, zoneName(t), floor(seconds / 60 + 0.5)) or 'your class trainer'
    return {text = format('Plan: %s%s: %s.', what:sub(1, 1):upper(), what:sub(2), where), trainer = t, seconds = seconds}
end

-- ---------------------------------------------------------------- a new character's first step
-- A new character's log is empty, so the first step is their starting area's first quest. Skyborne by race ids
-- (95, 96) whatever the client calls the race, as QuestValue.lua does.
P.STARTING_QUESTS = {
    Orc = 4641, Troll = 4641,           -- Your Place in the World (Kaltunk, Valley of Trials)
    Tauren = 747,                       -- The Hunt Begins (Grull Hawkwind, Camp Narache)
    Scourge = 363, Undead = 363,        -- Rude Awakening (Undertaker Mordo, Deathknell)
    Human = 783,                        -- A Threat Within (Deputy Willem, Northshire)
    Dwarf = 179, Gnome = 179,           -- Dwarven Outfitters (Sten Stoutarm, Coldridge Valley)
    NightElf = 456,                     -- The Balance of Nature (Conservator Ilthalaine, Shadowglen)
    Skyborne = 92460,                   -- Coming of Age (Ailee Farheart, Zephras Isle)
}
-- Past this level a character who skipped it has moved on; it is not pulled back.
P.STARTING_LEVEL_MAX = 5
function P.StartingQuest(s)
    local id = P.STARTING_QUESTS[tostring(raceOf(s) or '')]
    if not id or (num(s.level) or 1) > P.STARTING_LEVEL_MAX then return nil end
    local live = s.quests and s.quests[id]
    if live and (live.inLog == true or live.inLog == 1) or s.completed and s.completed[id] then return nil end
    return id
end
-- The starting quest's accept step goes first: the planner's own row when it has one, else a row of the same shape.
function P.StartingStep(s, out)
    local id = P.StartingQuest(s)
    if not id then return end
    for i, row in ipairs(out) do
        if row.quest == id and row.kind == 'accept' then table.insert(out, 1, table.remove(out, i)) return end
    end
    local facts = questFacts(id)
    local spot = questStartPoint(id)
    local title = 'Accept ' .. (facts and facts.title or ('quest ' .. id))
    table.insert(out, 1, {id = 'fq:' .. id .. ':accept:0', quest = id, kind = 'accept', title = title, body = title,
        category = 'Questing', destination = spot, zone = spot and spot.zone, level = facts and facts.level,
        questStep = true, source = 'Bundled quest facts'})
end
-- ---------------------------------------------------------------- crossings led as steps
-- The Skyborne crossings off Zephras Isle (live-audit 60): when the quickest way to the first step starts with a
-- skycutter, a portal, the glide or the flight to Orgrimmar, a step leads to it first, naming the whole way. A level-15
-- Skyborne is taken dock, portal (Alliance) or cliff, glide, tower lift, flight (Horde) to their Capital, one step at
-- each place. Ships, zeppelins and the tram keep the guide's "Travel to" line.
function P.CrossingStep(s, out)
    local here = type(s) == 'table' and s.position
    if type(here) ~= 'table' or not here.mapID then return false end
    local target
    for _, row in ipairs(out) do
        local d = row.destination
        if type(d) == 'table' and num(d.mapID) then target = d break end
    end
    if not target then return false end
    local legs = P.Legs(here, target, runSpeed(s), s)
    local leg = legs[1]
    if not (leg and kindOf(leg).lead) then return false end
    local id = format('gf-plan:crossing:%s:%s:%s', leg.kind, tostring(leg.from.name), tostring(leg.to.name))
    if dismissed(id) then return false end
    local title, text = legTitle(leg), P.LegsText(legs, s)
    table.insert(out, 1, {id = id, kind = 'information', category = 'Questing', title = title, body = text .. '.', travel = text,
        destination = P.Spot(leg.from, title), planCrossing = true, questStep = false})
    return true
end
-- The training step only when the money covers at least one ability on the list (a new character has none). Without
-- a price list (only "abilities are likely at level N") there is nothing to check.
function P.CanAffordTraining(s, training)
    if not training or training.guess then return true end
    local cheapest
    for _, sv in ipairs(training.list or EMPTY) do
        local cost = num(sv.cost) or 0
        if not cheapest or cost < cheapest then cheapest = cost end
    end
    return cheapest ~= nil and gold(s) >= cheapest
end

-- ---------------------------------------------------------------- dungeons
-- A dungeon is a trip too: its remaining quests, with a run of about RUN_MINUTES plus travel. Boss drops are never the
-- reason to go, so only quest rewards count.
local RUN_MINUTES = 50
local SIDE = {Alliance = 1, Horde = 2}
-- A quest the character can do: already in the log, or eligible now (faction, race, class, chain) by GF's own rules.
local function obtainable(id, s)
    if s.quests and s.quests[id] then return true end
    local facts = questFacts(id)
    local side = facts and num(facts.side)
    if side and (side == 1 or side == 2) and SIDE[s.faction] and side ~= SIDE[s.faction] then return false end
    local planner = ns.ForeverQuestPlanner
    if planner and planner.Eligible then
        local ok, eligible = pcall(planner.Eligible, id, s)
        if ok then return eligible and true or false end
    end
    return true
end
-- Dungeon facts from the installed journal when present, otherwise from GF's own dungeon reference.
local function referenceEntrance(e)
    if type(e) ~= 'table' then return nil end
    if e.mapID then return e end
    if type(e[1]) == 'number' then return {mapID = e[1], x = e[2], y = e[3], name = e[4]} end
end
local function buildDungeonFacts()
    local out, ref = {}, type(ns.DungeonReference) == 'table' and ns.DungeonReference or {}
    local function add(name, live, r)
        local levels = D.dungeonLevels and D.dungeonLevels[name]
        local lo = live and num(live.minimum) or levels and levels[1]
        local hi = live and num(live.maximum) or levels and levels[2]
        local quests = live and type(live.quests) == 'table' and #live.quests > 0 and live.quests or r and r.quests
        -- A chain's dungeon work joined to this dungeon (Bodley's summons, zone-rings 30) stays with the journal's list.
        if r and quests ~= r.quests then
            local have, more = {}, nil
            for _, ref in ipairs(quests) do have[type(ref) == 'table' and num(ref.id) or num(ref) or 0] = true end
            for _, ref in ipairs(r.quests or EMPTY) do
                if type(ref) == 'table' and ref.joined and not have[ref.id] then
                    more = more or {unpack(quests)}
                    more[#more + 1] = ref
                end
            end
            quests = more or quests
        end
        local bosses = live and type(live.bosses) == 'table' and #live.bosses > 0 and live.bosses or r and r.encounters
        out[name] = {name = name, lo = lo, hi = hi, quests = quests or {}, bosses = bosses or {},
            entrance = live and type(live.entrance) == 'table' and live.entrance or referenceEntrance(r and r.entrance)
                or D.dungeonEntrances and referenceEntrance(D.dungeonEntrances[name])}
    end
    for name, live in pairs(E.dungeons or {}) do
        if type(live) == 'table' then add(name, live, ref[name]) end
    end
    for name, r in pairs(ref) do
        if type(r) == 'table' and type(r.encounters) == 'table' and not out[name] then add(name, nil, r) end
    end
    return out
end
-- Kept while everything they are read from is the same: the plan asks several times for every step, and building them
-- each time held one slice of a rebuild for 0.1-0.25 s (live-audit 39). Callers read them, never change them. A field
-- buildDungeonFacts starts to read must be added to the see() lines below, or a change to it goes unnoticed.
local factsKept = {from = {}, n = 0}
local function dungeonFacts()
    local from, n, same = factsKept.from, 0, factsKept.facts ~= nil
    local function see(v)
        n = n + 1
        if from[n] ~= v then from[n], same = v, false end
    end
    local function seeList(list)
        see(list)
        see(type(list) == 'table' and #list or nil)
    end
    see(E.dungeons); see(ns.DungeonReference); see(D.dungeonLevels); see(D.dungeonEntrances)
    for name, live in pairs(E.dungeons or EMPTY) do
        see(name); see(live)
        if type(live) == 'table' then
            see(live.minimum); see(live.maximum); see(live.entrance); seeList(live.quests); seeList(live.bosses)
        end
    end
    for name, r in pairs(type(ns.DungeonReference) == 'table' and ns.DungeonReference or EMPTY) do
        see(name); see(r)
        if type(r) == 'table' then see(r.entrance); seeList(r.quests); seeList(r.encounters) end
    end
    if same and factsKept.n == n then return factsKept.facts end
    factsKept.facts, factsKept.n = buildDungeonFacts(), n
    return factsKept.facts
end
P.DungeonFacts = dungeonFacts
-- Boss drops that would be upgrades: shown as possibilities, never counted in the value.
-- Recipes in the loot that the character lacks for its professions are listed too (with the runs for even odds).
local function dropUpgrades(d, s)
    local names, waiting, seen, recipes = {}, 0, {}, {}
    if not V.GearCheck then return names, waiting, recipes end
    for _, boss in ipairs(d.bosses or {}) do
        for _, entry in ipairs(type(boss) == 'table' and type(boss.loot) == 'table' and boss.loot or {}) do
            local id = type(entry) == 'table' and num(entry[1]) or num(entry)
            if id and id > 0 and not seen[id] then
                seen[id] = true
                local ok, check = pcall(V.GearCheck, id, s)
                if ok and type(check) == 'table' then
                    if check.waiting then waiting = waiting + 1
                    elseif (check.value or 0) >= 0.15 and check.info and check.info.name then names[#names + 1] = check.info.name
                    elseif P.MissingRecipe then
                        local okRecipe, text = pcall(P.MissingRecipe, id, s)
                        if okRecipe and text then recipes[#recipes + 1] = text end
                    end
                end
            end
        end
    end
    return names, waiting, recipes
end
-- Two dungeons in one fixed order (live-audit 06, owner 2026-12-11): while leveling, or not in a group, the lowest level
-- range first; at the level cap in a group, the nearest first (from the middle of the zone the player is in, so walking
-- about never flips it). `keyOf(x)` gives an entry's dungeon facts, the spot GF sends the player to for it, and a tie
-- key (a quest ID or a name) so the order never flips. No score decides.
function P.SortDungeons(list, s, keyOf)
    local level = num(s.level) or 1
    local nearest = level >= (num(call(GetMaxPlayerLevel)) or 60)
        and (call(IsInGroup) == true or (num(call(GetNumGroupMembers)) or 0) > 1)
    local here = type(s.position) == 'table' and s.position.mapID and {mapID = s.position.mapID, x = 50, y = 50}
    local speed, keys = runSpeed(s), {}
    for i, x in ipairs(list) do
        local d, at, tie = keyOf(x)
        local k = {lo = d and num(d.lo) or huge, tie = tie, i = i}
        if nearest then k.t = type(at) == 'table' and here and P.TravelSeconds(here, at, speed, s.faction) or huge end
        keys[x] = k
    end
    sort(list, function(a, b)
        local x, y = keys[a], keys[b]
        if nearest and x.t ~= y.t then return x.t < y.t end
        if x.lo ~= y.lo then return x.lo < y.lo end
        if x.tie ~= y.tie then return x.tie < y.tie end
        return x.i < y.i
    end)
    return list
end
function P.Dungeons(s, pace)
    local level = num(s.level) or 1
    local speed, out = runSpeed(s), {}
    for name, d in pairs(dungeonFacts()) do
        local lo, hi = d.lo, d.hi
        if lo and hi and level >= lo - 1 and level <= hi then
            local option = {name = name, lo = lo, hi = hi, xp = 0, quests = 0, upgrades = {}, facts = d}
            for _, q in ipairs(type(d.quests) == 'table' and d.quests or {}) do
                local id = type(q) == 'table' and num(q.id) or num(q)
                local side = type(q) == 'table' and q.faction
                local minLevel = type(q) == 'table' and num(q.min_level) or 0
                if id and not (s.completed and s.completed[id]) and (side == nil or side == s.faction) and minLevel <= level + 1
                    and obtainable(id, s) then
                    local qv = P.QuestValue(id, s, pace, level)
                    option.xp, option.quests = option.xp + qv.xp, option.quests + 1
                    if qv.item then option.upgrades[#option.upgrades + 1] = qv.item end
                end
            end
            if option.quests > 0 then
                local travel = type(d.entrance) == 'table' and P.TravelSeconds(s.position, d.entrance, speed, s.faction) or 600
                option.minutes = RUN_MINUTES + travel / 60
                out[#out + 1] = option
            end
        end
    end
    -- Listed by the dungeon rule (live-audit 06), not by worth.
    P.SortDungeons(out, s, function(o) return o.facts, o.facts.entrance, o.name end)
    for i = 1, min(3, #out) do
        out[i].drops, out[i].dropsWaiting, out[i].recipes = dropUpgrades(out[i].facts, s)
    end
    return out
end
local function dungeonText(o)
    local text = format('%s (%d-%d): %d %s left, +%s XP%s, about %d min', o.name, o.lo, o.hi, o.quests, o.quests == 1 and 'quest' or 'quests',
        thousands(o.xp), #o.upgrades > 0 and format(', %d %s', #o.upgrades, #o.upgrades == 1 and 'upgrade' or 'upgrades') or '', floor(o.minutes + 0.5))
    if o.drops and #o.drops > 0 then
        local shown = {}
        for i = 1, min(3, #o.drops) do shown[i] = o.drops[i] end
        text = text .. format('; possible boss-drop upgrades: %s%s', concat(shown, ', '), #o.drops > 3 and format(' and %d more', #o.drops - 3) or '')
    end
    if o.recipes and #o.recipes > 0 then
        text = text .. format('; recipes you lack: %s%s', concat(o.recipes, ', ', 1, min(3, #o.recipes)), #o.recipes > 3 and format(' and %d more', #o.recipes - 3) or '')
    end
    local cleared = P.ClearText and P.ClearText(o.name)
    if cleared then text = text .. '; ' .. cleared end
    return text
end

-- ---------------------------------------------------------------- critical and obsolete quests (Stage 1, owner 2026-12-02)
-- Critical, even when gray: breadcrumbs and steps of a dungeon's quest series (and attunement chains, once GF has that
-- data), while the character hasn't outleveled the dungeon. Obsolete: everything else that is gray or worth almost nothing
-- and whose chain doesn't end in a gear upgrade. Obsolete quests leave the leveling steps (Completionist keeps them),
-- GF doesn't auto-accept them, warns when one is offered and suggests abandoning those in the log.
-- Its helpers live in blocks sharing one table (S1): this file is close to Lua 5.1's limit of 200 locals.
local S1 = {WORTHLESS = 0.01}
do
local CHAIN_DEPTH, WORTHLESS, CHAIN_GEAR = 12, S1.WORTHLESS, 0.15
local ATTUNEMENTS = D.attunements or {} -- [questID] = 'Molten Core' (no data until raids arrive)
local CLASS_BIT = {WARRIOR = 1, PALADIN = 2, HUNTER = 4, ROGUE = 8, PRIEST = 16, SHAMAN = 64, MAGE = 128, WARLOCK = 256, DRUID = 1024}
local function allowedFor(q, s)
    local side = num(q.side)
    if side and (side == 1 or side == 2) and SIDE[s.faction] and side ~= SIDE[s.faction] then return false end
    local bit, classes = CLASS_BIT[tostring(s.class or ''):upper()], num(q.classes)
    return not (bit and classes and classes > 0 and floor(classes / bit) % 2 ~= 1)
end
local function questList() local data = ns.ForeverQuestData return data and data.quests or EMPTY end
local function positivePre(p) return type(p) == 'table' and type(p.pre) == 'number' and p.pre > 0 and p.pre or nil end
-- Follow-ups: the quests a hand-in (or a breadcrumb) opens.
local followUps
local function chainLinks()
    if followUps then return followUps end
    followUps = {}
    for id, q in pairs(questList()) do
        for _, p in ipairs(q.prerequisites or EMPTY) do
            local pre = positivePre(p)
            if pre and pre ~= id then
                local list = followUps[pre] or {}
                followUps[pre], list[#list + 1] = list, id
            end
        end
    end
    return followUps
end
local chainMemo = {}
-- The best reward at the end of a quest's chain (gear first, then money): its quest, gear value and money.
function P.ChainEnd(id, s)
    local level = num(s and s.level) or 1
    local memo = chainMemo[id]
    if memo and memo.level == level then return memo.quest, memo.gear, memo.gold end
    local links, seen, bestQ, bestGear, bestGold, bestScore = chainLinks(), {}, nil, 0, 0, nil
    local function walk(q, depth)
        if seen[q] or depth > CHAIN_DEPTH then return end
        seen[q] = true
        local more = false
        for _, f in ipairs(links[q] or EMPTY) do
            local facts = questFacts(f)
            if facts and not facts.repeatable and allowedFor(facts, s) and not (s.completed and s.completed[f]) then
                more = true
                walk(f, depth + 1)
            end
        end
        if not more and q ~= id then
            local ok, qv = pcall(V.Score, q, s)
            qv = ok and type(qv) == 'table' and qv or EMPTY
            local facts = questFacts(q)
            local gear, money = num(qv.gear) or 0, num(qv.gold) or 0
            if money <= 0 then money = facts and num(facts.money_copper) or 0 end
            local score = gear * 10 + money / max(1, level * level * 20)
            if not bestScore or score > bestScore then bestQ, bestGear, bestGold, bestScore = q, gear, money, score end
        end
    end
    walk(id, 0)
    chainMemo[id] = {level = level, quest = bestQ, gear = bestGear, gold = bestGold}
    return bestQ, bestGear, bestGold
end
-- Every quest of a dungeon's series: the dungeon's own quests, then everything leading to them.
local chainsOf, chainsKey
local function dungeonChains()
    local facts = dungeonFacts()
    local key = 0
    for _ in pairs(facts) do key = key + 1 end
    if chainsOf and chainsKey == key then return chainsOf end
    local out, quests, roots = {}, questList(), {}
    -- Dungeons in name order, so a quest joined to two (Three Kings of Flame: Blackrock Depths and Upper Blackrock
    -- Spire) names the same one on every load.
    local names = {}
    for name in pairs(facts) do names[#names + 1] = name end
    table.sort(names)
    for _, name in ipairs(names) do
        local d = facts[name]
        for _, ref in ipairs(type(d.quests) == 'table' and d.quests or EMPTY) do
            local id = type(ref) == 'table' and num(ref.id) or num(ref)
            -- A quest joined to the dungeon (zone-rings 30) leads no series: its earlier steps are work of their own.
            if id and not out[id] then
                out[id] = {dungeon = d, final = true}
                if not (type(ref) == 'table' and ref.joined) then roots[#roots + 1] = id end
            end
        end
    end
    local function lead(id, d, depth, seen)
        if seen[id] or depth > CHAIN_DEPTH then return end
        seen[id] = true
        local q = quests[id]
        local pres = {}
        for _, p in ipairs(q and q.prerequisites or EMPTY) do pres[#pres + 1] = positivePre(p) end
        if q and num(q.availableStartingWith) then pres[#pres + 1] = q.availableStartingWith end
        for _, pre in ipairs(pres) do
            if not out[pre] then out[pre] = {dungeon = d} end
            lead(pre, d, depth + 1, seen)
        end
    end
    for _, id in ipairs(roots) do lead(id, out[id].dungeon, 0, {}) end
    chainsOf, chainsKey = out, key
    return out
end
P.DungeonChains = dungeonChains
-- Why a quest must stay in the leveling steps even when gray ("Starts the Zul'Farrak chain"), or nil.
function P.Critical(id, s)
    if ATTUNEMENTS[id] then return format('Part of the %s attunement', ATTUNEMENTS[id]) end
    local c = dungeonChains()[id]
    local d = c and c.dungeon
    if not d or (d.hi and (num(s.level) or 1) > d.hi) then return nil end
    if c.final then return 'Quest for ' .. d.name end
    for _, p in ipairs((questFacts(id) or EMPTY).prerequisites or EMPTY) do
        if positivePre(p) and not p.breadcrumb then return format('Part of the %s chain', d.name) end
    end
    return format('Starts the %s chain', d.name)
end
-- Gray by the game's own rule (Main.lua's levelRisk): 3+ levels below and below the green range.
function P.IsGray(id, s)
    local live = s.quests and s.quests[id]
    local facts = questFacts(id)
    local level = type(live) == 'table' and num(live.level) or facts and (num(facts.level) or num(facts.min_level))
    if not level or level <= 0 then return false end
    local planner = ns.ForeverQuestPlanner
    local range = planner and planner.GreenRange and num((call(planner.GreenRange))) or 8
    local delta = level - (num(s.level) or 1)
    return delta < -2 and delta < -range
end
-- A gray quest whose chain opens a quest still worth doing stays (owner, 2026-12-04; ticket zone-rings 07): a
-- follow-up (any steps on) that is not gray, not too high yet (red: 5+ levels above) and worth more than almost
-- nothing. Returns that follow-up, or nil.
function S1.unlocks(id, s, pace, level)
    local links, seen = chainLinks(), {}
    local function walk(q, depth)
        if seen[q] or depth > CHAIN_DEPTH then return nil end
        seen[q] = true
        for _, f in ipairs(links[q] or EMPTY) do
            local facts = questFacts(f)
            if facts and not facts.repeatable and allowedFor(facts, s) and not (s.completed and s.completed[f]) then
                local lv = num(facts.level) or num(facts.min_level)
                if lv and lv > 0 and lv < level + 5 and not P.IsGray(f, s) and P.QuestValue(f, s, pace, level).value >= WORTHLESS then return f end
                local deeper = walk(f, depth + 1)
                if deeper then return deeper end
            end
        end
    end
    return walk(id, 0)
end
local obsoleteMemo = {}
-- Why a quest no longer helps (outleveled, worth almost nothing), or nil. A quest ready to hand in is still worth the stop.
function P.Obsolete(id, s, gray, pace)
    local live = s.quests and s.quests[id]
    if type(live) == 'table' and (live.ready == true or live.ready == 1) then return nil end
    local level = num(s.level) or 1
    local key = format('%d:%s', level, gray and 'g' or '')
    local memo = obsoleteMemo[id]
    if memo and memo.key == key then return memo.why end
    local why
    if not P.Critical(id, s) then
        local qv = P.QuestValue(id, s, pace, level)
        if (qv.chainGear or 0) < CHAIN_GEAR then
            why = gray and 'outleveled' or qv.value < WORTHLESS and 'worth almost nothing' or nil
            if why == 'outleveled' and S1.unlocks(id, s, pace, level) then why = nil end
        end
    end
    obsoleteMemo[id] = {key = key, why = why}
    return why
end
-- Gear, level or reward data changed: chain ends and obsolete verdicts are worked out again.
local resetValues = V.Reset
V.Reset = function(...)
    chainMemo, obsoleteMemo, followUps = {}, {}, nil
    if resetValues then return resetValues(...) end
end
local function questTitle(id, row)
    local facts = questFacts(id)
    return facts and facts.title or type(row) == 'table' and type(row.title) == 'string' and row.title:gsub('^Accept ', '') or ('Quest ' .. id)
end
-- A quest window opened (GF_OPT_IN in Main.lua): true for a quest that no longer helps leveling, which auto-accept
-- leaves to the player. GF says nothing about it (owner, 2026-12-04): WoW already shows it gray in the giver's list and
-- the quest log. Completionist accepts every quest; Critical quests never count as obsolete.
function P.SkipAutoAccept(id)
    local s = E.state
    if not (num(id) and type(s) == 'table' and questFacts(id)) or E.db.journey == 'Completionist' then return false end
    local live = s.quests and s.quests[id]
    if type(live) == 'table' and (live.inLog == true or live.inLog == 1) then return false end
    return P.Obsolete(id, s, P.IsGray(id, s), P.Pace(s)) ~= nil
end
-- A quest selected in the quest log (GF's log note, Main.lua GF_PAGES): waiting for its dungeon run.
-- Quests the plan set aside get no note (owner, 2026-12-04); the Completionist list still names them.
function P.LogStatus(id)
    id = num(id)
    if not id then return nil end
    for name, list in pairs(P.awaiting or EMPTY) do
        if list.seen[id] then return format('Waits for your %s run.', name) end
    end
end
-- Quests begun by handing over an item they also start from (Forever's Librarian collection: the book starts the quest
-- and is its only objective): only offered with the item in the bags (owner, 2026-12-02: "I don't have the books to even
-- start those quests"). And a quest the data says is offered only with an item in the bags (eligibility.itemInBags, one
-- id or a list where any one does: the Librarian shows a book's quest only to a player holding the book, owner
-- 2026-12-17, ticket 56). Returns the missing item, or nil.
local startItem = {}
function P.StartItemMissing(id)
    local need = startItem[id]
    if need == nil then
        need = false
        local q = questFacts(id)
        local inBags = q and type(q.eligibility) == 'table' and q.eligibility.itemInBags
        if num(inBags) then need = {inBags} elseif type(inBags) == 'table' and inBags[1] then need = inBags end
        local giver = false
        for _, st in ipairs(q and q.starts or EMPTY) do if st.kind == 'npc' then giver = true end end
        for _, st in ipairs(q and q.starts or EMPTY) do
            -- Not when a quest giver hands the item over on accepting (the data marks it as the quest's provided item).
            if st.kind == 'item' and not (giver and q.providedItem == st.id) then
                for _, o in ipairs(q.objectives or EMPTY) do
                    if o.kind == 'item' and o.target == st.id and not need then need = {st.id} end
                end
            end
        end
        startItem[id] = need
    end
    if not need then return nil end
    local count = C_Item and C_Item.GetItemCount or GetItemCount
    for _, item in ipairs(need) do
        if (num(call(count, item)) or 0) >= 1 then return nil end
    end
    return need[1]
end
-- Where an NPC stands, from any record that places them: other quests' pickup and hand-in spots, and the dungeon data's
-- quest givers. The last resort for a quest whose own records give no spot (owner, 2026-12-02: "The step doesn't tell me
-- where to turn this in": Dragonmaw Rumors, handed in to the Deathstalker Agent, known only as Open the Maw's giver).
local npcIndex
local function indexNpcs()
    npcIndex = {}
    local function add(npc, p)
        if num(npc) and type(p) == 'table' and not npcIndex[npc] then
            local mapID, x, y = num(p.mapID) or num(p[1]), num(p.x) or num(p[2]), num(p.y) or num(p[3])
            if mapID and x and y then npcIndex[npc] = {mapID = mapID, x = x, y = y, name = p.name or p[4]} end
        end
    end
    for _, e in pairs(ns.QuestLocationEvidence or EMPTY) do
        if type(e) == 'table' then
            for _, list in ipairs({e.startPoints, e.endPoints}) do
                if type(list) == 'table' then for _, p in ipairs(list) do if type(p) == 'table' then add(p.npcID, p) end end end
            end
        end
    end
    for _, d in pairs(type(ns.DungeonReference) == 'table' and ns.DungeonReference or EMPTY) do
        for _, ref in ipairs(type(d) == 'table' and type(d.quests) == 'table' and d.quests or EMPTY) do
            local q = type(ref) == 'table' and questFacts(num(ref.id))
            for _, pair in ipairs({{'starts', 'startPoint'}, {'ends', 'endPoint'}}) do
                for _, who in ipairs(q and q[pair[1]] or EMPTY) do
                    if who.kind == 'npc' then add(who.id, ref[pair[2]]) end
                end
            end
        end
    end
end
-- The spot of the first NPC in a quest's starts or ends list whose place is known.
function P.NpcSpot(list)
    if not npcIndex then indexNpcs() end
    for _, who in ipairs(type(list) == 'table' and list or EMPTY) do
        local p = who.kind == 'npc' and npcIndex[who.id]
        if p then return {mapID = p.mapID, x = p.x, y = p.y, name = p.name} end
    end
end
-- Hand-ins GF's own records lack, read on Wowhead's WoW Forever pages and checked by the owner (2026-12-02; facts only:
-- who and where). Inside a dungeon: the step points to its entrance. Approximate spots are read off Wowhead's map pins.
-- Named only: no map spot, the step names the NPC.
local HANDIN = {
    [1098] = {inside = 'Shadowfang Keep'}, [1144] = {inside = 'Razorfen Kraul'}, [5722] = {inside = 'Ragefire Chasm'},
    [79946] = {inside = 'Scarlet Monastery'}, [79963] = {inside = 'Scarlet Monastery'}, [95250] = {inside = 'Ruins of Lordaeron'},
    [96395] = {inside = 'Hall of Thanes'}, [96987] = {inside = 'City of Dalaran'},
    [98287] = {mapID = 1453, x = 61.9, y = 30.6, name = 'Sprite Jumpsprocket'},
    [92754] = {mapID = 1443, x = 70, y = 71, name = 'Mirda', approximate = true},
    [94825] = {mapID = 1455, x = 25, y = 9, name = 'High Priestess Mims', approximate = true},
    [98471] = {who = 'Elaadrin Evengale, on the cliffs above the Uplands in Alterac Mountains'},
    [6661] = {who = 'Monty, in the Deeprun Tram (Ironforge end)'},
    [6662] = {who = 'Nipsy, in the Deeprun Tram (Stormwind end)'},
}
P.HANDIN = HANDIN
local function entranceOf(name)
    local facts = dungeonFacts()
    local d = facts[name]
    if not d then
        for key, f in pairs(facts) do if key:find(name, 1, true) then d = f break end end
    end
    local e = d and d.entrance
    if type(e) ~= 'table' then return nil end
    local mapID, x, y = num(e.mapID) or num(e[1]), num(e.x) or num(e[2]), num(e.y) or num(e[3])
    return mapID and x and y and {mapID = mapID, x = x, y = y} or nil
end
-- A hand-in spot when GF's records have none: the reviewed list above, then where this character handed it in before.
function P.HandInSpot(id)
    local h = HANDIN[id]
    if h and h.mapID then return {mapID = h.mapID, x = h.x, y = h.y, name = h.name .. (h.approximate and ' (approximate spot)' or '')} end
    if h and h.inside then
        local e = entranceOf(h.inside)
        if e then e.name = 'Inside ' .. h.inside return e end
    end
    local seen = E.db and type(E.db.learnedEnds) == 'table' and E.db.learnedEnds[id]
    if type(seen) == 'table' and num(seen.mapID) then return {mapID = seen.mapID, x = seen.x, y = seen.y, name = seen.name} end
end
-- What a hand-in step without a spot says.
function P.HandInText(id)
    local h = HANDIN[id]
    if h and h.who then return format('Plan: hand in to %s.', h.who) end
    if h and h.inside then return format('Plan: handed in inside %s.', h.inside) end
    return 'Plan: GF doesn\'t know where to hand this in yet: your quest log names the NPC. GF remembers the spot once you have handed it in.'
end
-- Whether GF's own records place a quest's hand-in (its spots, or its NPC's spawns).
local function ownEnd(id)
    local e = ns.QuestLocationEvidence and ns.QuestLocationEvidence[id]
    if type(e) == 'table' and type(e.endPoints) == 'table' and e.endPoints[1] then return true end
    local data = ns.ForeverQuestData
    local spawns = data and data.spawns or EMPTY
    for _, w in ipairs((questFacts(id) or EMPTY).ends or EMPTY) do
        local list = spawns[w.kind .. ':' .. w.id]
        if type(list) == 'table' and list[1] then return true end
    end
    return false
end
-- The turn-in window is open: remember where this character stands for a hand-in GF had no spot for.
function P.LearnEnd()
    local id = num(call(GetQuestID))
    if not (E.db and id and questFacts(id)) or ownEnd(id) or HANDIN[id] and not HANDIN[id].who then return end
    local here = E.CurrentPosition and E.CurrentPosition()
    if type(here) ~= 'table' or not (num(here.mapID) and num(here.x) and num(here.y)) then return end
    local name = call(UnitName, 'npc')
    E.db.learnedEnds = type(E.db.learnedEnds) == 'table' and E.db.learnedEnds or {}
    E.db.learnedEnds[id] = {mapID = here.mapID, x = floor(here.x * 10 + 0.5) / 10, y = floor(here.y * 10 + 0.5) / 10,
        name = type(name) == 'string' and public(name) and name or nil}
end
-- Reputation a quest needs before it can be picked up (owner's Wowhead check: Magram Clan Centaur Friendly). Returns the
-- faction's name when the character's standing is too low, or nil (also when the game doesn't say).
local NEEDS_REPUTATION = {[92754] = {faction = 93, standing = 5, name = 'Magram Clan Centaur'}}
function P.RepMissing(id)
    local need = NEEDS_REPUTATION[id]
    if not need then return nil end
    local standing
    local data = C_Reputation and C_Reputation.GetFactionDataByID and call(C_Reputation.GetFactionDataByID, need.faction)
    if type(data) == 'table' then standing = num(data.reaction) end
    if not standing then standing = num((select(3, call(GetFactionInfoByID, need.faction)))) end
    if not standing then return nil end
    return standing < need.standing and need.name or nil
end
-- ---------------------------------------------------------------- quests a giver didn't offer (live-audit 32)
-- The quest data marks some quests as counting only while the game offers them (eligibility.liveOfferOnly): Forever
-- changed or replaced many of them (Khan Shaka: after Gizmo for Warug, Warug offers only A Conqueror's Crown). When a
-- giver's window lists its quests and leaves out one of these that it starts, GF stops planning it (Main.lua's
-- Q.Eligible asks P.NotOffered) once every giver of it was seen leaving it out, until the character's level changes, a
-- quest is handed in to that giver, or one of its prerequisites is handed in anywhere: each can bring it. Talking to
-- the giver again looks afresh. Kept in the character's save (E.db.notOffered: quest -> {level, npcs = {[npc] = true}}).
local giverIndex
-- Giver NPC -> the "offered live only" quests it starts.
local function liveOnlyBy(npc)
    if not giverIndex then
        giverIndex = {}
        local data = ns.ForeverQuestData
        for q, f in pairs(data and data.quests or EMPTY) do
            if type(q) == 'number' and type(f) == 'table' and type(f.eligibility) == 'table' and f.eligibility.liveOfferOnly then
                for _, st in ipairs(f.starts or EMPTY) do
                    if st.kind == 'npc' and type(st.id) == 'number' then
                        giverIndex[st.id] = giverIndex[st.id] or {}
                        local list = giverIndex[st.id]
                        list[#list + 1] = q
                    end
                end
            end
        end
    end
    return giverIndex[npc] or EMPTY
end
-- What GF remembers (nil when there is nothing), and the same made ready to write to.
local function notOfferedRead() return E.db and type(E.db.notOffered) == 'table' and E.db.notOffered or nil end
local function notOfferedBook()
    if not E.db then return nil end
    E.db.notOffered = notOfferedRead() or {}
    return E.db.notOffered
end
-- A giver's window listed its quests: `offered` holds the quest IDs (gossip) and titles (greeting window) it offers,
-- `held(q)` whether a quest is in the log, `title(q)` the game's own title (a client in another language). Returns
-- true when what GF remembers changed. Marks from an earlier level are let go.
function P.SeeOffers(npc, offered, level, held, title)
    local book = notOfferedBook()
    if not (book and type(npc) == 'number' and type(offered) == 'table' and type(level) == 'number') then return false end
    local ids, titles, changed = offered.ids or EMPTY, offered.titles or EMPTY, false
    for q, entry in pairs(book) do
        if type(entry) ~= 'table' or entry.level ~= level then book[q], changed = nil, true end
    end
    for _, q in ipairs(liveOnlyBy(npc)) do
        local f = questFacts(q)
        local own = title and title(q)
        local listed = ids[q] or f and f.title and titles[f.title] or own and titles[own]
        local entry = book[q]
        if listed or held and held(q) then
            if entry then book[q], changed = nil, true end
        elseif not (entry and entry.npcs and entry.npcs[npc]) then
            entry = entry or {level = level, npcs = {}}
            entry.npcs[npc], book[q], changed = true, entry, true
        end
    end
    return changed
end
-- A quest was handed in: what its giver left out, and the quests it is a prerequisite of, may be offered now. Returns
-- true when something was let go.
function P.HandedInTo(q)
    local book = notOfferedRead()
    if not book or type(q) ~= 'number' then return false end
    local to, changed = {}, false
    for _, w in ipairs((questFacts(q) or EMPTY).ends or EMPTY) do if w.kind == 'npc' then to[w.id] = true end end
    for id, entry in pairs(book) do
        local free = type(entry) ~= 'table' or type(entry.npcs) ~= 'table'
        for npc in pairs(not free and entry.npcs or EMPTY) do if to[npc] then free = true end end
        for _, p in ipairs(not free and (questFacts(id) or EMPTY).prerequisites or EMPTY) do
            if math.abs(tonumber(p.pre) or 0) == q then free = true end
        end
        if free then book[id], changed = nil, true end
    end
    return changed
end
-- Whether every giver of this quest was seen leaving it out at the character's level.
function P.NotOffered(q, level)
    local book = notOfferedRead()
    local entry = book and book[q]
    if type(entry) ~= 'table' or type(entry.npcs) ~= 'table' then return false end
    level = level or num(call(UnitLevel, 'player'))
    if level == nil or entry.level ~= level then return false end
    for _, st in ipairs((questFacts(q) or EMPTY).starts or EMPTY) do
        if st.kind == 'npc' and not entry.npcs[st.id] then return false end
    end
    return true
end
-- The open window's giver and its offers, read from the game.
local function npcID()
    local guid = call(UnitGUID, 'npc')
    if not (public(guid) and type(guid) == 'string') then return nil end
    local kind, id = guid:match('^(%a+)%-%d+%-%d+%-%d+%-%d+%-(%d+)%-')
    if kind ~= 'Creature' then return nil end
    return tonumber(id)
end
local function onLog(q)
    local yes = call(C_QuestLog and C_QuestLog.IsOnQuest, q)
    return public(yes) and yes == true
end
function P.ReadOffers(event)
    local npc, offered = npcID(), {ids = {}, titles = {}}
    if not npc then return false end
    if event == 'QUEST_GREETING' then
        for i = 1, num(call(GetNumAvailableQuests)) or 0 do
            local title = call(GetAvailableTitle, i)
            if public(title) and type(title) == 'string' then offered.titles[title] = true end
        end
    else
        local rows = call(C_GossipInfo and C_GossipInfo.GetAvailableQuests)
        if type(rows) ~= 'table' then return false end
        for _, row in ipairs(rows) do
            local id = type(row) == 'table' and num(row.questID)
            if id then offered.ids[id] = true end
        end
    end
    local function gameTitle(q)
        local t = call(C_QuestLog and C_QuestLog.GetTitleForQuestID, q)
        return public(t) and type(t) == 'string' and t ~= '' and t or nil
    end
    return P.SeeOffers(npc, offered, num(call(UnitLevel, 'player')), onLog, gameTitle)
end
S1.title = questTitle
S1.criticalLine = function(why) return format('Plan: %s, so GF keeps it even if it gives little XP.', why) end
end

-- ---------------------------------------------------------------- learning rewards from quest givers
-- A quest giver's window shows the rewards before accepting (and again when turning in). GF records them
-- (per character) and fills gaps in its offline reward data with them: money and items join the reward table,
-- and the offered XP replaces an estimate.
local function offerItems(kind, count)
    local list = {}
    for i = 1, count or 0 do
        local link = call(GetQuestItemLink, kind, i)
        local id = type(link) == 'string' and tonumber(link:match('item:(%d+)'))
        local _, _, n = call(GetQuestItemInfo, kind, i)
        if id then list[#list + 1] = id; list[#list + 1] = num(n) or 1 end
    end
    return #list > 0 and list or nil
end
-- What the quest giver's window showed is the game's own answer: its money and items replace offline records
-- (sources disagree on 262 quests' items); a window without items leaves the offline list alone.
local function mergeOffer(q, o)
    local data = ns.QuestRewardData
    if not (data and type(data.quests) == 'table' and type(o) == 'table') then return end
    local r = data.quests[q]
    if not r then r = {}; data.quests[q] = r end
    if o.m and o.m > 0 then r.m = o.m end
    if o.i or o.c then r.i, r.c, r.u = o.i, o.c, nil end
end
function P.MergeOffers()
    if not E.db or type(E.db.planOffers) ~= 'table' then return end
    for q, o in pairs(E.db.planOffers) do mergeOffer(q, o) end
    P.offersMerged = true
end
function P.RecordOffer()
    local q = num(call(GetQuestID))
    if not (E.db and q and q > 0) then return end
    local o = {x = num(call(GetRewardXP)), m = num(call(GetRewardMoney)), level = num(call(UnitLevel, 'player')),
        i = offerItems('reward', num(call(GetNumQuestRewards))), c = offerItems('choice', num(call(GetNumQuestChoices)))}
    E.db.planOffers = type(E.db.planOffers) == 'table' and E.db.planOffers or {}
    E.db.planOffers[q] = o
    mergeOffer(q, o)
    if V.Reset then V.Reset(false) end
    P.cache = nil
    if P.LearnStart then pcall(P.LearnStart, q) end
end
function P.OfferedXP(q, level)
    local o = E.db and type(E.db.planOffers) == 'table' and E.db.planOffers[q]
    if type(o) == 'table' and o.x and o.x > 0 and (not o.level or o.level == level) then return o.x end
end

-- ---------------------------------------------------------------- the game's objective tracker
-- The current trip's quests are watched in the game's own tracker. GF only removes watches it added itself,
-- and a watch the player removes stays removed.
local WATCH_MAX = 6
local function isWatched(q) return call(C_QuestLog and C_QuestLog.GetQuestWatchType, q) ~= nil end
function P.SyncWatches(plan, s)
    local api = C_QuestLog
    if not (E.db and api and api.AddQuestWatch and api.RemoveQuestWatch and api.GetQuestWatchType) then return end
    -- Never during combat: the tracker's quest-item buttons are protected, and changing watches mid-fight made the game
    -- block GF ("blocked from an action only available to the Blizzard UI", owner's screenshot 2026-12-02, a group
    -- fight). GF catches up when combat ends (PLAYER_REGEN_ENABLED below).
    if call(InCombatLockdown) then P.watchDeferred = true return end
    P.watchDeferred = nil
    local mine = type(E.db.planWatched) == 'table' and E.db.planWatched or {}
    local skip = type(E.db.planUnwatched) == 'table' and E.db.planUnwatched or {}
    E.db.planWatched, E.db.planUnwatched = mine, skip
    local want, count = {}, 0
    if not E.db.planWatchOff then
        local b = plan and plan.blocks and plan.blocks[1]
        for _, st in ipairs(b and b.route or {}) do
            local q = st.row.quest
            if s and s.quests and s.quests[q] and not want[q] and count < WATCH_MAX then want[q], count = true, count + 1 end
        end
    end
    for q in pairs(mine) do
        if not isWatched(q) then
            mine[q] = nil
            if want[q] then skip[q] = true end
        end
    end
    local manual = Enum and Enum.QuestWatchType and Enum.QuestWatchType.Manual
    for q in pairs(want) do
        if not skip[q] and not isWatched(q) then
            call(api.AddQuestWatch, q, manual)
            if isWatched(q) then mine[q] = true end
        end
    end
    for q in pairs(mine) do
        if not want[q] then
            call(api.RemoveQuestWatch, q)
            mine[q] = nil
        end
    end
    for q in pairs(skip) do
        if not (s and s.quests and s.quests[q]) then skip[q] = nil end
    end
end
local function watchSignature(plan, s)
    local ids = {}
    local b = plan and plan.blocks and plan.blocks[1]
    for _, st in ipairs(b and b.route or {}) do
        if s.quests and s.quests[st.row.quest] and #ids < WATCH_MAX then ids[#ids + 1] = st.row.quest end
    end
    return concat(ids, ',') .. (E.db and E.db.planWatchOff and ':off' or '')
end

-- ---------------------------------------------------------------- the plan
-- The zones a quest belongs to: its own zone, where most of its objectives are, and where it is handed in.
local questZoneCache = {}
local function questZones(id)
    local zones = questZoneCache[id]
    if zones then return zones end
    zones = {}
    local data = ns.ForeverQuestData
    local q = data and data.quests and data.quests[id]
    local e = ns.QuestLocationEvidence and ns.QuestLocationEvidence[id]
    local function add(map) if num(map) then zones[map] = true end end
    add(type(e) == 'table' and e.zoneMapID)
    add(q and q.zoneMapID)
    if q and P.ObjectiveZone then add((P.ObjectiveZone(id, q))) end
    local ends = type(e) == 'table' and type(e.endPoints) == 'table' and e.endPoints[1]
    add(type(ends) == 'table' and ends.mapID)
    questZoneCache[id] = zones
    return zones
end
-- A quest giver a few steps away is a do-it-now pickup only when the quest belongs to the trip under way or the next
-- one; other pickups nearby wait in their own trip, so passing through a town doesn't pull you off the road (owner,
-- 2026-12-01). With no trip planned yet every nearby pickup counts, as before.
local function onTheWay(row)
    local j = P.journey
    if not (j and row.quest) then return true end
    local zones = questZones(row.quest)
    return (zones[j.first] or j.second ~= nil and zones[j.second]) and true or false
end
-- On a Zone ring a step the ring owns is never "do it now" for being close by (ticket zone-rings 21): the ring places it
-- (a new pickup joins its Hub or Stop, RingPlan.lua R.Place), whatever score the old ranking gave it. Only the nearby
-- flags give way; a quest-starter item, dungeon prep, full bags or a pace pickup still lead.
local function mustDo(row)
    local ringOwns = ns.RingPlan and ns.RingPlan.Holds(row)
    for _, flag in ipairs(MUST_DO) do
        local nearby = flag == 'localQuestPickup' or flag == 'localQuestTurnIn' or flag == 'starterTurnIn' or flag == 'localCampIntro'
        if row[flag] and not (ringOwns and nearby) and (flag ~= 'localQuestPickup' or onTheWay(row)) then return true end
    end
    return false
end
local function reorderable(row)
    if type(row) ~= 'table' or type(row.quest) ~= 'number' or not (row.questStep or row.groupObjectives) then return false end
    if row.kind ~= 'accept' and row.kind ~= 'objective' and row.kind ~= 'turnin' then return false end
    if mustDo(row) then return false end
    if row.overworldTravel then
        local leg = E.db and E.db.questTravelLeg
        if type(leg) == 'table' then return false end -- a leg is always one the player chose (live-audit 14)
    end
    return true
end

-- Every trip after the first, each routed from where the one before it ends (routing only: the order is fixed).
local function routeLater(blocks, start, speed, faction)
    local from = blocks[1].last or start
    for k = 2, #blocks do
        local nextUp = blocks[k + 1]
        routeBlock(blocks[k], from, speed, faction, nextUp and nextUp.route[1] and nextUp.route[1].loc)
        from = blocks[k].last or from
    end
end

-- The trip under way, or the next one planned once it is done. It counts as home, so zones passed through on the way
-- don't pull the plan into them; GF plans afresh when you quest somewhere else (see P.Apply).
local function committedTrip(byZone)
    local j = P.journey
    if not j then return nil end
    if byZone[j.first] then return j.first end
    if j.second and byZone[j.second] then return j.second end
end

-- ---------------------------------------------------------------- bag space
-- Owner, 2026-12-02: with the bags nearly full, the hand-ins that free space come first as one trip on this continent,
-- and the trip holds until they are handed in; quests still collecting drops wait while the bags are completely full.
local LOW_BAG_SLOTS = 4
local function container(name)
    local api = C_Container
    return api and api[name] or _G[name]
end
local function itemSlots()
    local slotsOf, numSlots, itemAt = {}, container('GetContainerNumSlots'), container('GetContainerItemID')
    for bag = 0, NUM_BAG_SLOTS or 4 do
        for slot = 1, num(call(numSlots, bag)) or 0 do
            local id = num(call(itemAt, bag, slot))
            if id then slotsOf[id] = (slotsOf[id] or 0) + 1 end
        end
    end
    return slotsOf
end
P.ItemSlots = itemSlots
-- Free spaces in ordinary bags (quivers, herb bags and other special bags can't hold quest items). Which items fill the
-- bags is read only when space is short or a bag trip is under way.
function P.BagState()
    local numFree = container('GetContainerNumFreeSlots')
    local free, valid = 0, false
    for bag = 0, NUM_BAG_SLOTS or 4 do
        local n, family = call(numFree, bag)
        if num(n) then
            valid = true
            if not num(family) or family == 0 then free = free + n end
        end
    end
    if not valid then return nil end
    local bags = {free = free, low = free <= LOW_BAG_SLOTS, full = free == 0}
    if bags.low or P.bagRun then bags.slotsOf = itemSlots() end
    return bags
end
-- Bag spaces a hand-in frees: the items the quest collected leave the bags (a stack holding more than the quest needs
-- keeps its space).
local function spacesFreed(q, bags)
    local facts = questFacts(q)
    local count = C_Item and C_Item.GetItemCount or GetItemCount
    local freed = 0
    for _, o in ipairs(facts and facts.objectives or EMPTY) do
        local slots = o.kind == 'item' and bags.slotsOf[o.target]
        if slots then
            local have = num(call(count, o.target, false))
            freed = freed + ((have and have > (num(o.count) or 1)) and slots - 1 or slots)
        end
    end
    -- An item the quest giver handed over for delivery leaves with the hand-in too (Stage 3).
    local given = facts and num(facts.providedItem)
    if given and bags.slotsOf[given] then freed = freed + bags.slotsOf[given] end
    return freed
end
local function onThisSide(loc, home)
    local w = type(loc) == 'table' and world(loc)
    return w and home and w[1] == home[1] or false
end
local function newBlock(mapID, zone)
    return {mapID = mapID, zone = zone, stops = {}, work = 0, quests = {}, xp = 0, gold = 0, upgrades = {}}
end
-- Every planned row is in the plan's order exactly once (live-audit 03): a step no trip kept (a ring step with no Stop,
-- say) goes in the tail, so one lost step never costs the list its plan order. stopOf(row) makes a row's step.
local function keepEvery(blocks, tail, rows, stopOf)
    local seen = {}
    for _, b in ipairs(blocks) do for _, st in ipairs(b.route) do seen[st.row] = true end end
    for _, st in ipairs(tail) do seen[st.row] = true end
    for _, row in ipairs(rows) do
        if not seen[row] then
            seen[row] = true
            local st = stopOf(row)
            st.dropped = true
            tail[#tail + 1] = st
        end
    end
end
local function orderOf(blocks, tail)
    local order, seen = {}, {}
    local function add(st)
        if not seen[st.row] then seen[st.row], order[#order + 1] = true, st end
    end
    for _, b in ipairs(blocks) do for _, st in ipairs(b.route) do add(st) end end
    for _, st in ipairs(tail) do add(st) end
    return order
end
local function addStop(b, st)
    -- A zone whose ring holds it keeps every step (live-audit 02): the ring cuts it into Petals; other trips keep the cap.
    if #b.stops >= MAX_STOPS and not (not b.bagRun and ns.RingPlan and ns.RingPlan.Has(b.mapID)) then return false end
    local q, qv = st.row.quest, st.quest
    b.stops[#b.stops + 1] = st
    b.work = b.work + st.work
    if not b.quests[q] then
        b.quests[q] = true
        -- What the trip brings, for its line ("+XP, gold, upgrades"); no worth of the trip is kept (live-audit 06).
        b.xp, b.gold = b.xp + qv.xp, b.gold + qv.gold
        b.estimated = b.estimated or qv.xpEst or qv.goldEst
        if qv.item then b.upgrades[#b.upgrades + 1] = qv.item end
    end
    return true
end
-- The bag trip: with the bags nearly full, the hand-ins in the zone of the trip under way that free space (and the other
-- hand-ins there) come first. Stage 3 (owner, 2026-12-02): never a trip into another zone just for bag space; hand-ins
-- elsewhere wait for the route to pass through their zone. Once planned it holds (P.bagRun) until they are done.
local function bagZone(start)
    return P.journey and P.journey.first or start and start.mapID
end
P.BagZone = bagZone
local function bagRun(rows, start, bags)
    local held = P.bagRun and P.bagRun.quests
    if not (bags and bags.slotsOf and (bags.low or held)) then return nil end
    local zone = bagZone(start)
    local members, zones, freed = {}, {}, 0
    for _, row in ipairs(rows) do
        local loc = row.kind == 'turnin' and row.destination
        if type(loc) == 'table' and loc.mapID == zone then
            local frees = spacesFreed(row.quest, bags)
            if held and held[row.quest] or bags.low and frees > 0 then
                members[row], zones[loc.mapID], freed = true, true, freed + frees
            end
        end
    end
    if not next(members) then return nil end
    for _, row in ipairs(rows) do
        local loc = row.kind == 'turnin' and row.destination
        if type(loc) == 'table' and zones[loc.mapID] then members[row] = true end
    end
    local run = newBlock(nil, 'Hand-ins to free bag space')
    run.bagRun, run.members, run.freed, run.free = true, members, freed, bags.free
    return run
end
-- With the bags completely full, a quest still collecting drops waits (they won't fit), unless one of its items is already
-- in the bags (the stack can take more).
local function waitsForSpace(row, s, bags)
    if not (bags and bags.full and bags.slotsOf) or row.kind ~= 'objective' then return false end
    local facts = questFacts(row.quest)
    local live = s.quests and s.quests[row.quest]
    local progress = type(live) == 'table' and type(live.objectives) == 'table' and live.objectives or EMPTY
    for _, o in ipairs(facts and facts.objectives or EMPTY) do
        local p = progress[o.n]
        local done = type(p) == 'table' and (p.finished == true or p.finished == 1 or (num(p.numFulfilled) or 0) >= (num(p.numRequired) or huge))
        if o.kind == 'item' and not done and not bags.slotsOf[o.target] then return true end
    end
    return false
end

-- ---------------------------------------------------------------- Stage 3: bag space (owner, 2026-12-02)
-- With the bags nearly full, a loot quest handed in elsewhere is held back until there is room: its items would need a
-- slot the whole way to another zone. Bag space is never a cost on a quest's worth (no score orders trips).
local S3 = {}
do
function S3.slots(q, bags)
    local facts = questFacts(q)
    local have = bags and bags.slotsOf or EMPTY
    local n = 0
    for _, o in ipairs(facts and facts.objectives or EMPTY) do
        if o.kind == 'item' and not have[o.target] then n = n + 1 end
    end
    local given = facts and num(facts.providedItem)
    if given and not have[given] then n = n + 1 end
    return n
end
-- Handed in in another zone than where its work is done.
function S3.away(q, loc)
    local e = S2.endPoint(q)
    return e ~= nil and type(loc) == 'table' and e.mapID ~= loc.mapID
end
function S3.holdsOff(row, bags)
    return bags ~= nil and bags.low and row.kind == 'accept' and S3.slots(row.quest, bags) > 0 and S3.away(row.quest, row.destination) or false
end
end
-- Gray (poor) items in the ordinary bags, and what a vendor pays for them: what to sell or destroy for room.
function P.GrayItems()
    local info, numSlots, itemAt = container('GetContainerItemInfo'), container('GetContainerNumSlots'), container('GetContainerItemID')
    local n, value = 0, 0
    for bag = 0, NUM_BAG_SLOTS or 4 do
        for slot = 1, num(call(numSlots, bag)) or 0 do
            local a, b, _, d = call(info, bag, slot)
            local quality, count, id
            if type(a) == 'table' then quality, count, id = a.quality, a.stackCount, a.itemID
            else quality, count, id = d, b, call(itemAt, bag, slot) end
            if num(quality) == 0 then
                local it = num(id) and V.ItemInfo and V.ItemInfo(id)
                n, value = n + 1, value + (it and num(it.sell) or 0) * (num(count) or 1)
            end
        end
    end
    return n, value
end

-- The steps set aside under Later keep a fixed order (live-audit 08: never Main.lua's distance score, which reshuffled
-- them as the player walked): zone name, quest level, quest ID, then step kind (hand in, pick up, objectives).
local TAIL_KIND = {turnin = 1, accept = 2, objective = 3}
function S1.sortTail(tail)
    local function keyOf(st)
        local row = st.row
        local loc = type(row.destination) == 'table' and row.destination
        local facts = type(row.quest) == 'number' and questFacts(row.quest)
        return loc and loc.mapID and zoneName(loc) or '', facts and (num(facts.level) or num(facts.min_level)) or 0,
            num(row.quest) or 0, TAIL_KIND[row.kind] or 4, tostring(row.id or '')
    end
    for _, st in ipairs(tail) do st._tailKey = {keyOf(st)} end
    sort(tail, function(a, b)
        local x, y = a._tailKey, b._tailKey
        for i = 1, 5 do if x[i] ~= y[i] then return x[i] < y[i] end end
        return false
    end)
end
function P.Build(rows, s, pace, bags)
    legMemo = setmetatable({}, weakKeys)
    local level = num(s.level) or 1
    local speed, faction, start = runSpeed(s), s.faction, s.position
    local values, blocks, byZone, tail, made, extras = {}, {}, {}, {}, {}, {}
    local run = bagRun(rows, start, bags)
    -- A ticked, live Holiday's rows are its own trip, first (RingPlan.lua, holiday rings ticket 05).
    local holiday = ns.RingPlan and ns.RingPlan.HolidayBlock(newBlock)
    for _, row in ipairs(rows) do
        local q = row.quest
        values[q] = values[q] or P.QuestValue(q, s, pace, level)
        local qv = values[q]
        local st = {row = row, loc = row.destination, quest = qv,
            work = row.kind == 'objective' and P.WorkSeconds(row, s) or STOP_SECONDS}
        made[row] = st
        local loc = st.loc
        if holiday and row._holiday == holiday.holiday then
            ns.RingPlan.TakeHoliday(holiday, st)
        elseif run and run.members[row] then
            if not addStop(run, st) then tail[#tail + 1] = st end
        elseif ns.RingPlan and ns.RingPlan.Extra(row, s) then
            -- Taken only where the ring's loop stops anyway (live-audit 38); else no step at all.
            local home = ns.RingPlan.RingOf(row, loc)
            if home then
                extras[home] = extras[home] or {}
                extras[home][#extras[home] + 1] = st
            end
        elseif waitsForSpace(row, s, bags) then
            st.waits = true
            tail[#tail + 1] = st
        elseif S3.holdsOff(row, bags) then
            st.holds = true
            tail[#tail + 1] = st
        -- A quest above the player that a ring holds stays on the ring: its loop decides by the enemies' level at each
        -- Grove, not the quest's (live-audit 38).
        elseif type(loc) ~= 'table' or not loc.mapID or not world(loc) or row._questRisk and not (ns.RingPlan and ns.RingPlan.Holds(row))
            or (qv.value < S1.WORTHLESS and not row._critical and not row._classChain and not (E.db and E.db.journey == 'Completionist')
                and not (ns.RingPlan and ns.RingPlan.Holds(row))) then
            tail[#tail + 1] = st
        else
            -- A step joins the trip of the ring that holds it (zone-rings 25 and 27): its zone's, the ring carrying its
            -- zone's Petals (Alterac's on the Hillsbrad ring) or Capital Hub (Orgrimmar's on the Durotar ring), or the
            -- ring listing its hand-in where the NPC stands. A ring holds its zone at every level: no Waiting list, no
            -- Bridge rings.
            local home = ns.RingPlan and ns.RingPlan.RingOf(row, loc) or loc.mapID
            local b = byZone[home]
            if not b then
                local at = home ~= loc.mapID and {mapID = home} or loc
                b = newBlock(at.mapID, zoneName(at))
                byZone[home] = b
                blocks[#blocks + 1] = b
            end
            if not addStop(b, st) then tail[#tail + 1] = st end
        end
        pause()
    end
    -- A zone with a Zone ring is one block, routed round the ring (RingPlan.lua) and cut into Petals at the end.
    for _, b in ipairs(blocks) do b.ring = not b.bagRun and ns.RingPlan and ns.RingPlan.Has(b.mapID) or nil end
    local here = start and start.mapID
    local committed = committedTrip(byZone)
    -- Standing in a Capital or a zone with no Hub of its own counts as the ring that carries it (zone-rings 27).
    local homeMap = committed or here and ns.RingPlan and ns.RingPlan.HostMap(here) or here
    -- Class trips (RingPlan.lua, ticket zone-rings 19). No trip is ever made of Critical quests alone (zone-rings 31):
    -- their pickups and objectives go under Later and wait for their ring, a trip that goes there anyway, or the run.
    if ns.RingPlan then
        blocks = ns.RingPlan.Critical(blocks, s, newBlock, addStop, homeMap)
        blocks = ns.RingPlan.NoCriticalTrips(blocks, s, tail, homeMap, newBlock, addStop)
    end
    pause()
    for _, b in ipairs(blocks) do
        if b.ring then b.ringExtras = extras[b.mapID] end
        routeBlock(b, start, speed, faction)
        -- A Holiday starting at a Hub: the ring's walk from here is the Return point (holiday rings ticket 06).
        if b.ring and ns.RingPlan then ns.RingPlan.SaveReturn(b) end
        pause()
    end
    -- No score picks the first trip (live-audit 05; owner's rule: Band, Ring and Petal replace the score order). The
    -- ring the player is on leads (the Petal lock, zone-rings 26; else the zone-rings 24 finder): after a reload or a
    -- Hub return it keeps going until a leave condition lets it go. Else the trip under way keeps going. Else the
    -- Band picks the next ring: a Branch held, the nearest ring with quests at their level, the first in questing order.
    -- Completionist (live-audit 17): the ring of the zone the player is in, or of the Petal locked into, leads while it
    -- has anything they can take; with nothing there (Zone complete) or off every ring, the Band picks. No saved place
    -- or finished lock brings them back to a ring already left.
    local first, completeMap
    if E.db and E.db.journey == 'Completionist' then
        if ns.RingPlan then first, completeMap = ns.RingPlan.CompletionistRing(blocks, s) end
    else
        first = ns.RingPlan and ns.RingPlan.Current(blocks, s)
    end
    if not first and not completeMap and committed then
        for i, b in ipairs(blocks) do if b.mapID == committed then first = i break end end
    end
    first = first or ns.RingPlan and ns.RingPlan.Next(blocks, s, start, speed, faction)
    local lead
    if first then
        table.insert(blocks, 1, table.remove(blocks, first))
        lead = blocks[1]
        -- Its loop goes on, or the next one is made from here (RingPlan.lua, live-audit 38).
        if ns.RingPlan then ns.RingPlan.Lead(lead, start, speed, faction) end
    end
    -- Every trip in one fixed order (live-audit 06): Class trips, dungeon trips (zone-rings 08), the trip that leads,
    -- hand-in Trips, then the Band's order. No score: the order changes only when the trips do.
    pause()
    if ns.RingPlan then ns.RingPlan.TripOrder(blocks, s, lead, speed, faction) end
    pause()
    -- Ready hand-ins in the zone you stand in (off the ring under way) or within about a minute, and that Hub's quests:
    -- one short trip first, then back to the ring (RingPlan.lua R.HereHandIns, live-audit 33 and 37). The bag trip and a Holiday still go before it.
    local leadMap = lead and lead.mapID
    local hereRun
    if ns.RingPlan then hereRun, blocks = ns.RingPlan.HereHandIns(blocks, rows, s, lead, speed, newBlock, addStop) end
    if hereRun then
        routeBlock(hereRun, start, speed, faction)
        ns.RingPlan.HandInsFirst(hereRun)
        table.insert(blocks, 1, hereRun)
    end
    -- The bag trip goes first; the other trips follow from where it ends.
    if run and run.stops[1] then
        routeBlock(run, start, speed, faction)
        table.insert(blocks, 1, run)
    end
    if holiday and holiday.stops[1] then
        routeBlock(holiday, start, speed, faction)
        table.insert(blocks, 1, holiday)
    end
    -- A zone's loops run back to back; each later trip is routed from where the one before ends.
    if #blocks > 1 then
        blocks = S2.keepSiblings(blocks)
        pause()
        routeLater(blocks, start, speed, faction)
        pause()
    end
    -- A Holiday just over: its Return point's ring goes first, after a bag trip (holiday rings ticket 06).
    if ns.RingPlan then leadMap = ns.RingPlan.ReturnFirst(blocks) or leadMap end
    if ns.RingPlan then blocks = ns.RingPlan.Explode(blocks) end
    keepEvery(blocks, tail, rows, function(row) return made[row] end)
    S1.sortTail(tail)
    return {blocks = blocks, tail = tail, order = orderOf(blocks, tail), pace = pace, level = level, speed = speed,
        leadMap = leadMap}
end

local function setReason(row, lines)
    local kept = {}
    local current = type(row.recommendationReason) == 'string' and row.recommendationReason or ''
    for line in current:gmatch('[^\n]+') do
        if not (line:find('^Plan: ') or line:find('^Savings: ')) then kept[#kept + 1] = line end
    end
    for _, line in ipairs(lines) do kept[#kept + 1] = line end
    row.recommendationReason = #kept > 0 and concat(kept, '\n') or nil
end

local function blockGains(b)
    local parts = {}
    if b.xp > 0 then parts[#parts + 1] = '+' .. thousands(b.xp) .. ' XP' end
    if b.gold > 0 then parts[#parts + 1] = V.Money(b.gold) end
    if #b.upgrades > 0 then parts[#parts + 1] = #b.upgrades == 1 and '1 upgrade' or (#b.upgrades .. ' upgrades') end
    return concat(parts, ', ') .. (b.estimated and ' (some estimated)' or '')
end

-- A natural place to stop after a trip: the nearest inn of the character's faction (resting there earns rested XP).
local STOP_MAX_SECONDS = 600
function P.StoppingPoint(loc, s, speed)
    local best, bestSeconds
    for _, inn in ipairs(D.innkeepers or {}) do
        if not inn.faction or inn.faction == s.faction then
            local seconds = P.TravelSeconds(loc, inn, speed, s.faction)
            if seconds and seconds <= STOP_MAX_SECONDS and (not bestSeconds or seconds < bestSeconds) then best, bestSeconds = inn, seconds end
        end
    end
    return best, bestSeconds
end
local function innText(inn, seconds)
    local name = tostring(inn.name or 'the'):gsub('^Innkeeper ', '')
    return format('%s\'s inn in %s (%s)', name, zoneName(inn), seconds < 60 and 'right there' or format('about %d min away', floor(seconds / 60 + 0.5)))
end

local function spaces(n) return format('%d bag %s', n, n == 1 and 'space' or 'spaces') end
local function handInWord(n) return n == 1 and 'hand-in' or 'hand-ins' end
local function pickupsIn(b)
    local n = 0
    for _, st in ipairs(b.route) do if st.row.kind == 'accept' then n = n + 1 end end
    return n
end
-- What the short trip before the ring holds (RingPlan.lua R.HereHandIns): "1 ready hand-in and 2 pickups".
local function hereSteps(b)
    local pickups = pickupsIn(b)
    local handIns, parts = #b.route - pickups, {}
    if handIns > 0 then parts[1] = format('%d ready %s', handIns, handInWord(handIns)) end
    if pickups > 0 then parts[#parts + 1] = format('%d %s', pickups, pickups == 1 and 'pickup' or 'pickups') end
    return concat(parts, ' and ')
end
local function firstStopLine(b)
    if b.hereHandIns then
        return format('Plan: %s nearby, then back to your ring. This trip: about %d min, %s.', hereSteps(b), floor(b.minutes + 0.5), blockGains(b))
    end
    if not b.bagRun then
        return format('Plan: stop 1 of %d in %s. This trip: about %d min, %s.%s', #b.route, b.zone, floor(b.minutes + 0.5), blockGains(b),
            b.legLine and (' ' .. b.legLine) or '')
    end
    local why = b.free <= LOW_BAG_SLOTS and format('Your bags are nearly full (%d free)', b.free) or 'Finishing the trip to free bag space'
    return format('Plan: %s: these %d hand-ins free %s. This trip: about %d min, %s.', why, #b.route, spaces(b.freed), floor(b.minutes + 0.5), blockGains(b))
end
local WAITS_LINE = 'Plan: waits for bag space: your bags are full and this quest still needs drops.'
local HOLDS_LINE = 'Plan: waits for bag space: your bags are nearly full, and the items of this quest would be carried to another zone for the hand-in.'

local function annotate(plan)
    for bi, b in ipairs(plan.blocks) do
        for k, st in ipairs(b.route) do
            local lines
            if bi == 1 then
                lines = {k == 1 and firstStopLine(b)
                    or format(b.bagRun and 'Plan: stop %d of %d on the trip to free bag space.' or 'Plan: stop %d of %d in %s.', k, #b.route, b.zone)}
                if k == 1 then
                    -- A dungeon trip says why it goes now, and trains while in town (ticket zone-rings 08).
                    lines[#lines + 1] = b.criticalLine
                    -- ... and lists the steps inside the dungeon ahead of time (ticket zone-rings 16).
                    lines[#lines + 1] = ns.RingPlan and ns.RingPlan.InsideLine(b)
                    lines[#lines + 1] = b.trainLine
                    lines[#lines + 1] = b.professionLine -- profession training in that town (crafting plan ticket 09)
                    -- A Profession trip merged in, or Annora on an Uldaman run (crafting plan ticket 10).
                    for _, also in ipairs(b.alsoLines or EMPTY) do lines[#lines + 1] = also end
                    local savings = P.PaceText(plan.pace)
                    if savings then lines[#lines + 1] = savings end
                    for _, note in ipairs(plan.notes or {}) do lines[#lines + 1] = note end
                end
                if k == #b.route and plan.stop then
                    lines[#lines + 1] = 'Plan: a good place to stop after this: ' .. innText(plan.stop.inn, plan.stop.seconds) .. ', for rested XP.'
                end
            else
                lines = {format('Plan: later, trip %d in %s.', bi, b.zone)}
            end
            if b.ringHub then
                -- On a Zone ring the order is fixed, so a row says nothing about why it was picked: only the Critical
                -- quest line stays (ticket zone-rings 10, owner 2026-12-04).
                st.row.recommendationReason = st.row._critical and S1.criticalLine(st.row._critical) or nil
            else
                if st.row._critical then lines[#lines + 1] = S1.criticalLine(st.row._critical) end
                setReason(st.row, lines)
            end
        end
    end
    for _, st in ipairs(plan.tail) do
        local lines = st.waits and {WAITS_LINE} or st.holds and {HOLDS_LINE} or {}
        if st.row._critical then lines[#lines + 1] = S1.criticalLine(st.row._critical) end
        if st.row.kind == 'turnin' and type(st.row.destination) ~= 'table' and type(st.row.quest) == 'number' then
            lines[#lines + 1] = P.HandInText(st.row.quest)
        end
        setReason(st.row, lines)
    end
end

-- Races whose first mount comes from their riding trainer's quest (Skyborne: Genn Fairweather, Zephras Isle).
local FIRST_MOUNT_QUEST = {Skyborne = 96996}
local function riderRow(s, pace)
    local level = num(s.level) or 1
    for _, m in ipairs(pace.items or {}) do
        if (m.key == 'riding' or m.key == 'epicriding') and m.level <= level and pace.gold >= m.copper and not dismissed('gf-plan:' .. m.key) then
            local t = D.ridingTrainers and D.ridingTrainers[tostring(s.race or '')]
            local dest = t and P.Spot({mapID = t.mapID, x = t.x, y = t.y, name = t.name, zone = t.zone}, 'Riding instructor')
            local where = t and format('%s (%s)', t.name, zoneName(dest)) or 'your race\'s riding instructor near your capital'
            local mountQuest = m.key == 'riding' and FIRST_MOUNT_QUEST[tostring(s.race or '')]
            local facts = mountQuest and questFacts(mountQuest)
            local mount = mountQuest and format(' Then take "%s" from them: it gives your first mount.', facts and facts.title or 'your first mount quest')
                or m.firstMountFree and ' Your first mount from the mount vendor nearby is free.' or ''
            return {id = 'gf-plan:' .. m.key, kind = 'information', category = 'Questing', title = 'Learn ' .. m.label,
                body = format('You can afford %s (%s). Train with %s.%s', m.label, V.Money(m.copper), where, mount),
                destination = dest, planMilestone = true, questStep = false}
        end
    end
end

local function signature(rows, s, pace, bags)
    local parts = {tostring(s.level), floor((pace.gold or 0) / 50000), bags and bags.low and ('bags' .. bags.free) or 'bags', P.bagRun and 'run' or ''}
    local p = s.position
    if type(p) == 'table' then parts[#parts + 1] = tostring(p.mapID) .. ':' .. floor((p.x or 0) / 2) .. ':' .. floor((p.y or 0) / 2) end
    for _, row in ipairs(rows) do
        local live = s.quests and s.quests[row.quest]
        local done = 0
        for _, o in ipairs(type(live) == 'table' and type(live.objectives) == 'table' and live.objectives or {}) do
            done = done + (type(o) == 'table' and num(o.numFulfilled) or 0)
        end
        parts[#parts + 1] = tostring(row.id) .. '=' .. done
    end
    return concat(parts, '|')
end

-- Quest work outside the trip under way (an objective counted, or a quest finished, elsewhere) means you chose to quest
-- there: GF lets go of the trip and plans afresh from where you are, which favours the zone you're in.
local function progressOf(live)
    local done = (live.ready == true or live.ready == 1) and 100000 or 0
    for _, o in ipairs(type(live.objectives) == 'table' and live.objectives or EMPTY) do
        if type(o) == 'table' then done = done + (num(o.numFulfilled) or 0) + ((o.finished == true or o.finished == 1) and 1000 or 0) end
    end
    return done
end
local function questedElsewhere(s)
    local before, now, trip, elsewhere = P.progress, {}, P.journey and P.journey.quests, false
    -- P.moved: the quests with progress this pass, for the Petal lock (RingPlan.lua R.Track, zone-rings 26).
    P.moved = {}
    for id, live in pairs(s.quests or EMPTY) do
        if type(live) == 'table' and (live.inLog == true or live.inLog == 1) then
            local done = progressOf(live)
            now[id] = done
            if before and before[id] and done > before[id] then
                P.moved[id] = true
                -- On a Zone ring, work anywhere on the ring is the ring under way (ticket zone-rings 05, the Gresh Skyfury case).
                if not (trip and trip[id]) and not (ns.RingPlan and ns.RingPlan.Within(P.journey, s)) then elsewhere = true end
            end
        end
    end
    P.progress = now
    return elsewhere
end

-- ---------------------------------------------------------------- the list as trips
-- Owner, 2026-12-02 ("show the list as trips"): GF's step list reads as Now (the steps to do here and the trip under
-- way), Then (what follows it: the errands planned after this trip, and the next trip) and Later (every trip after
-- that, and the steps the plan sets aside). Each step gets its group when the plan is applied; Main.lua draws a heading
-- where the group changes and above the first step on screen.
local tripGen = 0
local function tripLine(word, b)
    if not b then return word end
    local n = 0
    for _ in pairs(b.quests) do n = n + 1 end
    local minutes = max(1, floor(b.minutes + 0.5))
    if b.bagRun then
        return format('%s: %s · %d %s · about %d min', word, b.freed > 0 and ('free ' .. spaces(b.freed)) or 'finish the bag trip',
            n, handInWord(n), minutes)
    end
    local handInsOnly = b.hereHandIns and pickupsIn(b) == 0
    local unit = handInsOnly and handInWord(n) or (n == 1 and 'quest' or 'quests')
    return format('%s: %s · %d %s · about %d min', word, b.zone, n, unit, minutes)
end
local function laterLine(blocks)
    local names, seen = {}, {}
    for i = 3, #blocks do
        local zone = blocks[i].zone
        if zone and not seen[zone] then seen[zone], names[#names + 1] = true, zone end
    end
    if #names == 0 then return 'Later' end
    if #names <= 2 then return 'Later: ' .. concat(names, ', ') end
    return format('Later: %s, %s and %d more', names[1], names[2], #names - 2)
end
local function markTrips(out, plan, afterRows)
    local blocks = plan.blocks
    if not blocks[1] then return end
    local groupOf = {}
    for bi, b in ipairs(blocks) do
        for _, st in ipairs(b.route) do groupOf[st.row] = min(bi, 3) end
    end
    for _, st in ipairs(plan.tail) do groupOf[st.row] = 3 end
    for _, row in ipairs(afterRows) do groupOf[row] = 2 end
    for _, row in ipairs(out) do if row.planAwaiting then groupOf[row] = 3 end end
    tripGen = tripGen + 1
    local current = 1
    for _, row in ipairs(out) do
        current = max(current, groupOf[row] or 1)
        row._trip, row._tripGen = current, tripGen
    end
    -- Questing in a zone off the plan that GF adopted (Stage 2): "Now: Following Desolace 34-36 · ...".
    local levels = plan.following and S2.levels(blocks[1])
    local now = plan.following and tripLine('Now', {zone = 'Following ' .. blocks[1].zone .. (levels and (' ' .. levels) or ''),
        quests = blocks[1].quests, minutes = blocks[1].minutes}) or tripLine('Now', blocks[1])
    P.trips = {gen = tripGen, now, tripLine('Then', blocks[2]), laterLine(blocks)}
end
-- A Dungeon run under way (zone-rings 31; Main.lua's Prepare Quests): its first `n` rows are "Now: Razorfen Downs run ·
-- 5 stops", everything after them Later.
function P.MarkRun(rows, name, n)
    tripGen = tripGen + 1
    local stops = 0
    for i, row in ipairs(rows) do
        if type(row) == 'table' then
            row._trip, row._tripGen = i <= n and 1 or 3, tripGen
            -- Places to go: the dungeon's notes are no stop.
            if i <= n and row.kind ~= 'information' then stops = stops + 1 end
        end
    end
    P.trips = {gen = tripGen, format('Now: %s run · %d %s', name, stops, stops == 1 and 'stop' or 'stops'), 'Then', 'Later'}
end
-- A Capital visit under way (zone-rings 29): its first `n` rows are "Now: Capital visit · Thunder Bluff · 4 stops"
-- (`name` is "Capital visit · Thunder Bluff");
-- the trip that leads the plan follows as "Then", everything after it Later.
function P.MarkVisit(rows, plan, n, name)
    local stops, trips = 0, P.trips or {}
    tripGen = tripGen + 1
    for i, row in ipairs(rows) do
        if type(row) == 'table' then
            row._trip = row._tripGen == trips.gen and row._trip or 1
            row._tripGen = tripGen
            if i <= n then
                row._trip = 1
                if not (row.visitBack or row.planCrossing) then stops = stops + 1 end
            else
                row._trip = min(3, (row._trip or 1) + 1)
            end
        end
    end
    local first = plan and plan.blocks and plan.blocks[1]
    local visitLine = stops > 0 and format('Now: %s \194\183 %d %s', tostring(name), stops, stops == 1 and 'stop' or 'stops')
        or format('Now: %s \194\183 way back', tostring(name))
    P.trips = {gen = tripGen, visitLine, first and tripLine('Then', first) or 'Then', trips[3] or 'Later'}
end
-- The group of each step shown (1 Now, 2 Then, 3 Later) and the heading lines, or nil when the list isn't the plan's
-- (the Gathering or Crafting view, a farming circuit). Steps GF builds after the plan (a group of nearby
-- objectives, a route card) take the group of the step before them.
-- Bag spaces the ready hand-ins in the list free while the bags are nearly full (Main.lua's bag warning sends you to a
-- vendor only when they don't free enough).
function P.BagFrees() return P.bagFrees end
function P.TripGroups(visible, view)
    local trips = P.trips
    if not trips or type(visible) ~= 'table' or view ~= nil and view ~= 'All' and view ~= 'Questing' then return nil end
    local groups, current, marked = {}, 1, false
    for i, step in ipairs(visible) do
        local g = type(step) == 'table' and step._tripGen == trips.gen and step._trip or nil
        if g then marked, current = true, max(current, g) end
        groups[i] = current
    end
    if marked then return groups, trips end
end

-- ---------------------------------------------------------------- Stage 1: what stays in the leveling steps
-- Steps of obsolete quests leave the list (P.left keeps them for "Show the plan" and the abandon step); critical ones stay,
-- labelled, even when gray. Steps of a dungeon the player chose to prepare for are left alone.
do
local criticalLine, questTitle = S1.criticalLine, S1.title
-- A dungeon's own quest waits for the run (owner, 2026-12-02: "I can't work on my other quests since Open the Maw and
-- Changing Tastes are occupying the top steps"): its objectives inside the dungeon are no steps until the player chooses
-- to run it (Prepare in GF's Dungeons tab: those steps are GF's dungeon preparation and stay) or is inside an instance.
-- Objectives GF places out in the world, away from the entrance, stay steps. Outleveled and gray, the quest goes to
-- Completionist as before. Hand-ins and pickups inside a dungeon wait for the run too (ticket zone-rings 16,
-- RingPlan.lua's R.StepDungeon): they belong to the dungeon's trip, never a ring.
function S1.awaits(row, s)
    if type(row.quest) ~= 'number' or not (row.questStep or row.groupObjectives) or row.dungeonPrep or row.dungeonPrerequisite
        or call(IsInInstance) or not ns.RingPlan then return nil end
    local d = ns.RingPlan.StepDungeon(row)
    if d then return d end
    -- Outdoors in the zone of its entrance, off the ring under way (zone-rings 31): waits for the Dungeon run.
    d = ns.RingPlan.WaitsNearEntrance(row, s)
    if d then return d end
    -- A dungeon the player will run later (ticket zone-rings 23): its pickups and objectives wait for the run too.
    local later = E.db and type(E.db.dungeonLater) == 'table' and E.db.dungeonLater
    local c = later and (row.kind == 'accept' or row.kind == 'objective') and P.DungeonChains()[row.quest]
    local name = c and c.dungeon and c.dungeon.name
    if name and later[name] then return P.DungeonFacts()[name] or c.dungeon end
end
-- "I'll run it later" (owner, 2026-12-09: "every time I skip the quest because I will run the dungeon later, it pops
-- back up"; ticket zone-rings 23). Skip on a dungeon quest's step (a Critical quest) puts that dungeon's quests with
-- the ones waiting for the run: one line under Later, no dungeon trip. Prepare for it in GF's Dungeons tab
-- (P.RunDungeon) or entering it lets them go. Returns true when the step was held (Main.lua's P.Skip).
function P.LaterDungeon(row, s)
    local q = type(row) == 'table' and type(row.quest) == 'number' and row.quest
    s = type(s) == 'table' and s or E.state
    if not (q and E.db and type(s) == 'table') or row.dungeonPrep then return false end
    local c = P.DungeonChains()[q]
    local name = c and c.dungeon and c.dungeon.name
    if not (name and P.Critical(q, s)) then return false end
    E.db.dungeonLater = type(E.db.dungeonLater) == 'table' and E.db.dungeonLater or {}
    E.db.dungeonLater[name] = true
    return true
end
function P.RunDungeon(name)
    if E.db and type(E.db.dungeonLater) == 'table' and name then E.db.dungeonLater[name] = nil end
end
-- A pickup the player can't take yet (its required level above theirs): skipped for now, back once in range. A ring
-- holds its zone's quests at every level (zone-rings 27); the planner, not the ring, keeps the level order.
function S1.aboveLevel(row, s)
    if type(row) ~= 'table' or row.kind ~= 'accept' or type(row.quest) ~= 'number' then return false end
    local live = s.quests and s.quests[row.quest]
    if type(live) == 'table' and (live.inLog == true or live.inLog == 1) then return false end
    local facts = questFacts(row.quest)
    local need = num(row.minLevel) or facts and num(facts.min_level)
    return need ~= nil and need > (num(s.level) or 1)
end
local function sortOut(out, s, pace)
    local kept, left, seen, awaiting = {}, {}, {}, {}
    for _, row in ipairs(out) do
        pause()   -- the costliest pass with a full quest log (live-audit 39)
        local q = type(row) == 'table' and type(row.quest) == 'number' and (row.questStep or row.groupObjectives)
            and (row.kind == 'accept' or row.kind == 'objective') and not row.dungeonPrep and not row.dungeonPrerequisite and row.quest
        local drop = S1.aboveLevel(row, s)
        if q and not drop then
            local critical = P.Critical(q, s)
            row._critical = critical
            if critical then
                -- Never dropped as gray; and its pickup is taken as soon as the character can take it, however far off
                -- its dungeon is (zone-rings 31, Q8: A Host of Evil at 29 on The Barrens ring): never held back as red.
                if row._questRisk == 'gray' or row.kind == 'accept' then row._questRisk = nil end
                setReason(row, {criticalLine(critical)})
            elseif ns.RingPlan and ns.RingPlan.ClassChainOf(q, s) then
                -- A due Class trip's quest is never dropped as gray, nor held back as red or elite: warriors solo
                -- their elites (ticket zone-rings 19).
                row._questRisk = nil
            else
                -- Completionist drops nothing as gray (ticket zone-rings 09).
                local why = not (E.db and E.db.journey == 'Completionist') and P.Obsolete(q, s, row._questRisk == 'gray', pace)
                -- A quest its ring holds stays a Stop whatever its value; only gray ones leave (live-audit 08).
                if why == 'worth almost nothing' and ns.RingPlan and ns.RingPlan.Holds(row) then why = nil end
                -- A gray quest kept for its chain (a gear upgrade, or a quest still worth doing) is planned like any other.
                if why == nil and row._questRisk == 'gray' then row._questRisk = nil end
                if why then
                    drop = true
                    if not seen[q] then
                        seen[q] = true
                        local live = s.quests and s.quests[q]
                        left[#left + 1] = {quest = q, why = why, title = (questTitle(q, row)),
                            inLog = type(live) == 'table' and (live.inLog == true or live.inLog == 1)}
                    end
                end
            end
        end
        local dungeon = not drop and type(row) == 'table' and S1.awaits(row, s)
        if dungeon then
            drop = true
            local list = awaiting[dungeon.name]
            if not list then list = {dungeon = dungeon, titles = {}, seen = {}}; awaiting[dungeon.name] = list end
            q = row.quest
            if not list.seen[q] then
                list.seen[q], list.titles[#list.titles + 1] = true, (row.kind == 'turnin' and 'hand in ' or row.kind == 'accept' and 'pick up ' or '') .. questTitle(q, row)
            end
        end
        if not drop then kept[#kept + 1] = row end
    end
    for i = 1, max(#out, #kept) do out[i] = kept[i] end
    sort(left, function(a, b) return a.title < b.title end)
    return left, awaiting
end
-- A due dungeon (zone-rings 31, ADR 0008): one line under Later, "Razorfen Downs is due: 1 of 3 quests in hand", the
-- quests still missing and where, with Prepare Quests and Dungeon details (Main.lua). It replaces the dungeon's
-- "Waiting for your … run" line and names those steps. GF never moves the player for it.
function S1.dueRow(e, list)
    local held = #e.held
    local missing = {}
    for _, m in ipairs(e.missing) do missing[#missing + 1] = ns.RingPlan.MissingText(m) end
    local body = {}
    if missing[1] then body[#body + 1] = 'Missing: ' .. concat(missing, '; ') .. '.' end
    if list and list.titles[1] then body[#body + 1] = format('Waiting for the run: %s.', concat(list.titles, ', ')) end
    body[#body + 1] = 'Prepare Quests when you have a group: GF fetches the missing quests on the way in.'
    local hi = tonumber(e.dungeon.hi)
    if hi then body[#body + 1] = format('If you outlevel it (above level %d), they move to Completionist.', hi) end
    local quests = e.total == 1 and 'quest' or 'quests'
    -- At the entrance with no run under way (Q5 C): on top once, with Prepare Quests and Not now.
    local here = ns.RingPlan.AtEntrance(e._s, e)
    return {id = 'gf-plan:due:' .. e.name, kind = 'information', category = 'Dungeons', planAwaiting = not here or nil, planDue = true,
        questStep = false, dueDungeon = e.name, duePrepare = true, dueDetails = true, dueHeld = held, dueTotal = e.total,
        dueMissing = missing, dueAtEntrance = here or nil,
        title = here and format('You\'re at %s. %d of %d %s in hand', e.name, held, e.total, quests)
            or format('%s is due: %d of %d %s in hand', e.name, held, e.total, quests),
        body = concat(body, ' ')}
end
-- One line per dungeon under Later: a due dungeon's line (lowest range first), then its quests waiting for the run.
local function awaitingRows(awaiting, s)
    local names, rows, due = {}, {}, {}
    for _, e in ipairs(ns.RingPlan and type(s) == 'table' and ns.RingPlan.DueDungeons(s) or EMPTY) do
        due[e.name] = true
        e._s = s
        -- Prepare Quests pressed: the run leads the list, so the line has nothing left to offer.
        local prep = ns.RingPlan.Preparing()
        if not dismissed('gf-plan:due:' .. e.name) and not (prep and ns.RingPlan.NameKey(e.name) == prep) then rows[#rows + 1] = S1.dueRow(e, awaiting and awaiting[e.name]) end
    end
    for name in pairs(awaiting or EMPTY) do if not due[name] then names[#names + 1] = name end end
    sort(names)
    for _, name in ipairs(names) do
        local list = awaiting[name]
        local n, hi = #list.titles, list.dungeon.hi
        if not dismissed('gf-plan:awaiting:' .. name) then
            rows[#rows + 1] = {id = 'gf-plan:awaiting:' .. name, kind = 'information', category = 'Dungeons', planAwaiting = true, questStep = false,
                title = format('Waiting for your %s run: %d %s', name, n, n == 1 and 'quest' or 'quests'),
                body = format('%s. They become steps when you choose Prepare in the Dungeons tab of GF, or when you enter the dungeon.%s', concat(list.titles, ', '),
                    hi and format(' If you outlevel it (above level %d), they move to Completionist.', hi) or '')}
        end
    end
    return rows
end
local ABANDON_SHOWN = 6
local function abandonRow(left)
    local names = {}
    for _, o in ipairs(left) do
        -- A held dungeon quest is never offered for abandoning: it waits for its run (live-audit 38).
        local f = questFacts(o.quest)
        if o.inLog and not (f and f.type == 81) then names[#names + 1] = format('%s (%s)', o.title, o.why) end
    end
    local n = #names
    if n == 0 or dismissed('gf-plan:abandon') then return nil end
    return {id = 'gf-plan:abandon', kind = 'information', category = 'Questing',
        title = format('Abandon %d %s that no longer %s', n, n == 1 and 'quest' or 'quests', n == 1 and 'helps' or 'help'),
        body = format('No longer worth your time for leveling: %s%s. Abandon them in your quest log to make room; Completionist still lists them.',
            concat(names, '; ', 1, min(n, ABANDON_SHOWN)), n > ABANDON_SHOWN and format(' and %d more', n - ABANDON_SHOWN) or ''),
        planAbandon = true, questStep = false}
end

-- Dungeons are never recommended: GF picks up and progresses their quests, and once the character reaches the level
-- those quests are made for (never below the dungeon's minimum) it reminds the player that now is a good time to run it.
function P.DungeonReminders(s)
    local level, out = num(s.level) or 1, {}
    for name, d in pairs(dungeonFacts()) do
        if d.lo and d.hi and level <= d.hi then
            local n, lowest = 0, nil
            for _, ref in ipairs(type(d.quests) == 'table' and d.quests or EMPTY) do
                local id = type(ref) == 'table' and num(ref.id) or num(ref)
                local live = id and s.quests and s.quests[id]
                if type(live) == 'table' and (live.inLog == true or live.inLog == 1) then
                    n = n + 1
                    local facts = questFacts(id)
                    local ql = num(live.level) or facts and num(facts.level)
                    if ql and (not lowest or ql < lowest) then lowest = ql end
                end
            end
            local from = max(d.lo, lowest or d.lo)
            if n > 0 and level >= from then out[#out + 1] = {name = name, quests = n, from = from, hi = d.hi} end
        end
    end
    sort(out, function(a, b) return a.hi < b.hi or a.hi == b.hi and a.name < b.name end)
    return out
end
function P.ReminderText(r)
    return format('Now is a good time to run %s: %d of its quests %s in your log. Your choice; if you skip it, its quests fall to Completionist once you pass level %d.',
        r.name, r.quests, r.quests == 1 and 'is' or 'are', r.hi)
end

-- Recipe purchases are not steps (owner, 2026-12-02, seven "Buy ..." steps in Booty Bay): the nearby ones show as the
-- "Recipe vendor nearby" line on the current step (P.recipesNearby, read by Main.lua), and Recipe Sources lists them all.
-- No recipe is a step for keeping a profession on pace either, and there is no "Gather on this trip" step: Wayside nodes
-- and Gathering trips (GatheringTrips.lua) do that job (farm routes ticket 13).
local function recipeRows(out)
    local promoted, kept, nearby, all = false, {}, {}, {}
    for _, row in ipairs(out) do
        local r = type(row) == 'table' and row.kind == 'recipe' and type(row.recipe) == 'table' and row.recipe
        if r then
            all[#all + 1] = row
            if row.nearbyRecipeVendor then nearby[#nearby + 1] = row end
            promoted = true
        else
            kept[#kept + 1] = row
        end
    end
    for i = 1, max(#out, #kept) do out[i] = kept[i] end
    P.recipesNearby = nearby[1] and nearby or nil
    -- Every recipe to buy: a Capital visit takes those sold there along (CapitalVisit.lua, zone-rings 29).
    P.recipeRows = all
    return promoted
end

S1.sortOut, S1.abandonRow, S1.recipeRows, S1.awaitingRows = sortOut, abandonRow, recipeRows, awaitingRows
end

-- ---------------------------------------------------------------- Stage 2: the order holds until a decision point
-- Once planned, the order holds: GF plans afresh only at a decision point (the loop under way is done, you quest
-- somewhere else, a dungeon is cleared, the bags fill up or empty, or a new session). In between, a quest picked up or
-- an objective counted never reorders the loop: steps still to do keep their places, a quest ready to hand in at the hub
-- moves to the end of the loop, and new steps join a later trip in their zone (or a next loop here, or a new trip).
do
local function stopFor(row, s, pace, level, values)
    local q = row.quest
    values[q] = values[q] or P.QuestValue(q, s, pace, level)
    return {row = row, loc = row.destination, quest = values[q], work = row.kind == 'objective' and P.WorkSeconds(row, s) or STOP_SECONDS}
end
local function onTrip(st)
    local loc = st.loc
    return type(loc) == 'table' and loc.mapID and world(loc) and (st.row._holiday or (not st.row._questRisk or ns.RingPlan and ns.RingPlan.Holds(st.row))
        and not (st.quest.value < S1.WORTHLESS and not st.row._critical)) and true or false
end
function S2.decision(rows, s, bags, elsewhere)
    local lock = P.locked
    if not lock then return 'start' end
    -- A ticked Holiday starting here, or let go (RingPlan.lua, holiday rings ticket 05).
    local holiday = ns.RingPlan and ns.RingPlan.HolidayTurn(lock, rows)
    if holiday then return holiday end
    if elsewhere then return 'elsewhere' end
    -- Completionist in another zone than the one the order held was made for, or with new work in theirs: plan afresh
    -- so that zone's ring leads (live-audit 17).
    if ns.RingPlan and ns.RingPlan.ZoneMoved(lock, rows, s) then return 'zone' end
    -- On a Zone ring the order is planned afresh only back at a Hub (RingPlan.lua, the Hub rules).
    local ring = ns.RingPlan and ns.RingPlan.Decide(lock, rows, s)
    if ring then return ring end
    -- The ready hand-ins that go first changed: one came within reach, or they are done or left behind (live-audit 33).
    if ns.RingPlan and ns.RingPlan.HereKey(lock.plan, rows, s, runSpeed(s)) ~= lock.here then return 'here' end
    if ring == false then return nil end
    if (bags and bags.low or false) ~= lock.bagsLow then return 'bags' end
    if (P.clears or 0) ~= lock.clears then return 'dungeon' end
    local first = lock.plan.blocks[1]
    if not first then return 'start' end
    for _, row in ipairs(rows) do if first.quests[row.quest] then return nil end end
    return 'loop'
end
function S2.refit(old, rows, s, pace)
    local level, values = num(s.level) or 1, {}
    local byId, readyOf, used = {}, {}, {}
    for _, row in ipairs(rows) do
        byId[row.id] = row
        if row.kind == 'turnin' then readyOf[row.quest] = row end
    end
    local function take(row) if row and not used[row] then used[row] = true return row end end
    local blocks = {}
    for bi, b in ipairs(old.blocks) do
        local route, back = {}, {}
        for _, st in ipairs(b.route) do
            local row = take(byId[st.row.id])
            if row then
                st.row = row
                route[#route + 1] = st
            elseif st.row.kind ~= 'turnin' then
                -- The hand-in takes the pickup's place only in the same zone (owner, 2026-12-03: "Speak with Regthar
                -- Deathgate", picked up in Orgrimmar and handed in in The Barrens, became the Orgrimmar trip's stop).
                -- Elsewhere it joins a trip in its own zone, below.
                local d = readyOf[st.row.quest] and readyOf[st.row.quest].destination
                local ready = type(d) == 'table' and d.mapID == b.mapID and not b.ringData and take(readyOf[st.row.quest]) or nil
                if ready then
                    local nst = stopFor(ready, s, pace, level, values)
                    if b.hub and S2.near(ready.destination, b.hub) then back[#back + 1] = nst else route[#route + 1] = nst end
                end
            end
        end
        for _, st in ipairs(back) do route[#route + 1] = st end
        if #route > 0 or bi == 1 then
            local nb = {}
            for k, v in pairs(b) do nb[k] = v end
            nb.route = route
            blocks[#blocks + 1] = nb
        end
    end
    local tail = {}
    for _, st in ipairs(old.tail) do
        local row = byId[st.row.id]
        -- Set aside as too hard, and a level-up brought it in reach: planned again below (live-audit 38).
        local eased = row and st.row._questRisk and not row._questRisk
        row = not eased and take(row)
        if row then st.row = row; tail[#tail + 1] = st end
    end
    for _, row in ipairs(rows) do
        if not used[row] then
            local st = stopFor(row, s, pace, level, values)
            if not onTrip(st) then tail[#tail + 1] = st
            elseif ns.RingPlan and ns.RingPlan.Place(blocks, st) then -- joined its ring's trip (RingPlan.lua)
            else
                local map, home = st.loc.mapID, nil
                -- A hand-in that became ready in the zone of the trip under way joins that trip (owner, 2026-12-03:
                -- Alliance Relations, ready next to you in Orgrimmar, waited for a later trip).
                local first = blocks[1]
                if row.kind == 'turnin' and first and first.mapID == map and not first.bagRun and not first.ringData then home = first end
                for bi = 2, #blocks do
                    if not home and blocks[bi].mapID == map and not blocks[bi].bagRun and not blocks[bi].ringData then home = blocks[bi] break end
                end
                if not home then
                    home = newBlock(map, zoneName(st.loc))
                    home.route, home.minutes = {}, 0
                    table.insert(blocks, blocks[1] and blocks[1].mapID == map and 2 or #blocks + 1, home)
                end
                home.route[#home.route + 1], home.stops[#home.stops + 1] = st, st
                home.minutes = home.minutes + st.work / 60
            end
        end
    end
    if ns.RingPlan then ns.RingPlan.Refit(blocks, tail, s) end
    for _, b in ipairs(blocks) do
        b.quests = {}
        for _, st in ipairs(b.route) do b.quests[st.row.quest] = true end
    end
    keepEvery(blocks, tail, rows, function(row) return stopFor(row, s, pace, level, values) end)
    local order = orderOf(blocks, tail)
    local plan = {}
    for k, v in pairs(old) do plan[k] = v end
    plan.blocks, plan.tail, plan.order, plan.refitted, plan.decision = blocks, tail, order, true, nil
    return plan
end
-- The loop's last step: back to the hub to hand in the quests whose objectives are still under way.
function S2.returnRow(b, s)
    if not (b and b.hub and b.returns) or dismissed('gf-plan:return') then return nil end
    local names, giver = {}, nil
    for _, st in ipairs(b.route) do
        local q = st.row.quest
        local live = s.quests and s.quests[q]
        if b.returns[q] and st.row.kind == 'objective' and not (type(live) == 'table' and (live.ready == true or live.ready == 1)) then
            local facts = questFacts(q)
            names[#names + 1] = facts and facts.title or st.row.title
        end
        if not giver and st.row.kind ~= 'objective' and S2.near(st.loc, b.hub) and type(st.loc.name) == 'string' then giver = st.loc.name end
    end
    local n = #names
    local place = b.ringBack or b.zone
    local home = ns.RingPlan and ns.RingPlan.Home(s, b)
    if home then
        -- The nearest Hub, not the one the loop ends at.
        local hub, name = ns.RingPlan.HomeHub(s, b)
        return {id = 'gf-plan:return', kind = 'information', category = 'Questing', title = 'Back to ' .. name,
            body = format(home == 'bags' and 'Your bags are nearly full: head back to %s now to sell and repair, then carry on with the ring.'
                or 'Your gear is nearly broken: head back to %s now to repair and sell, then carry on with the ring.', name),
            destination = P.Spot(hub, name), planReturn = true, ringHome = home, questStep = false}
    end
    -- A loop always ends at a Hub (to sell, repair and pick up), hand-ins or not.
    if n == 0 and b.ringPetal then
        return {id = 'gf-plan:return', kind = 'information', category = 'Questing', title = 'Back to ' .. place,
            body = format('When the Petal is done, return to %s to sell, repair and pick up what\'s next.', place),
            destination = P.Spot(b.hub, place), planReturn = true, questStep = false}
    end
    if n == 0 then return nil end
    local where = giver and format('%s in %s', giver, place) or ('the quest givers in ' .. place)
    return {id = 'gf-plan:return', kind = 'information', category = 'Questing',
        title = format('Back to hand in %d %s', n, n == 1 and 'quest' or 'quests'),
        body = format('When the %s is done, return to %s and hand in: %s.', b.ringPetal and 'Petal' or 'circuit', where, concat(names, ', ')),
        destination = P.Spot(b.hub, giver or (place .. ' quest givers')), planReturn = true, questStep = false}
end
-- The levels of a trip's quests ("34-36"), for "Following <zone> 34-36".
function S2.levels(b)
    local lo, hi
    for q in pairs(b and b.quests or EMPTY) do
        local facts = questFacts(q)
        local lv = facts and (num(facts.level) or num(facts.min_level))
        if lv then lo, hi = min(lo or lv, lv), max(hi or lv, lv) end
    end
    return lo and (lo == hi and tostring(lo) or format('%d-%d', lo, hi)) or nil
end
end

function P.Apply(out, s)
    P.trips, P.bagFrees, P.recipesNearby = nil, nil, nil
    s = s or E.state
    if type(out) ~= 'table' then return out end
    if type(s) ~= 'table' then return out end
    P.flightState = s
    if not P.offersMerged and E.db then P.MergeOffers() end
    local pace = P.Pace(s)
    -- The order held travels with the trip under way; with none (a new session, or the plan let go) nothing holds it.
    P.locked = P.journey and P.journey.lock or nil
    local elsewhere = questedElsewhere(s)
    if elsewhere then P.journey, P.cache, P.bagRun = nil, nil, nil end
    local bags = P.BagState()
    -- Inside a dungeon held for later (ticket zone-rings 23): the hold is let go.
    local inside = ns.RingPlan and E.db and type(E.db.dungeonLater) == 'table' and ns.RingPlan.Inside(s)
    for name in pairs(inside or EMPTY) do E.db.dungeonLater[name] = nil end
    -- Seeds (zone-rings 28): a quest-starter item in the bags reads "Use <item>" and leads (or waits for room in the
    -- quest log); a named Seed source on the rings in play is a pickup step at its Stop.
    if ns.RingPlan then
        ns.RingPlan.SeedUse(out, s)
        ns.RingPlan.SeedRows(out, s)
        -- Pick-one quests (zone-rings 30): only the version held is planned; with none, one "Pick one" row.
        ns.RingPlan.PickOne(out, s)
        -- An item made or bought (the Flask of Supreme Power) is a Hub errand on its quest's step, never a Stop.
        ns.RingPlan.HubErrands(out)
    end
    pause()
    -- Obsolete quests leave the leveling steps; critical ones stay (Stage 1).
    P.left, P.awaiting = S1.sortOut(out, s, pace)
    pause()
    -- Inside a dungeon its steps are no part of the plan: they go first, once the plan is made (ticket zone-rings 16).
    local insideSteps = ns.RingPlan and ns.RingPlan.TakeInside(out, s)
    -- A due Class trip's next pickup is a step wherever its giver stands (ticket zone-rings 19).
    if ns.RingPlan then ns.RingPlan.ClassPickups(out, s) end
    -- A ticked, live Holiday's current Leg goes first, from the next Hub (holiday rings ticket 05).
    if ns.RingPlan then ns.RingPlan.HolidayRows(out, s) end
    -- A Gathering trip carries on, ends (back to the ring at the nearest Hub) or starts at a Hub (farm routes ticket 13).
    if ns.GatheringTrips then ns.GatheringTrips.Update(s) end
    pause()
    -- A faraway trainer's Profession trip carries on, ends or starts at a Hub (crafting plan ticket 10).
    if ns.ProfessionTrips then ns.ProfessionTrips.Update(s) end
    pause()
    -- A hand-in step GF has no spot for says so (or names the NPC) instead of staying blank.
    for _, row in ipairs(out) do
        if type(row) == 'table' and row.kind == 'turnin' and type(row.quest) == 'number' and type(row.destination) ~= 'table' then
            setReason(row, {P.HandInText(row.quest)})
        end
    end
    local promoted = S1.recipeRows(out)
    -- Pickups nearby for somewhere else leave the top to the steps that stay there (the trip fills in after those).
    local top, rest, demoted = {}, {}, false
    for _, row in ipairs(out) do
        local away = row.localQuestPickup and not mustDo(row)
        demoted = demoted or away
        -- A quest step leads only for a must-do flag, never for its old distance score (live-audit 01: class and race
        -- quests sit on their ring); other rows (training, repairs...) keep their place by Main.lua's order as before.
        local questRow = type(row.quest) == 'number' and (row.questStep or row.groupObjectives)
        local pinned = questRow and mustDo(row) or not questRow and (row._priority or 0) >= 1100
        if pinned and not away then top[#top + 1] = row else rest[#rest + 1] = row end
    end
    -- A must-do row below a quest step Main.lua scored higher (a class quest at 1150 above dungeon prep at 1140) moves
    -- up too: once that quest is planned, its slot goes to the plan's first step (live-audit 01).
    local below = false
    for i, row in ipairs(top) do if out[i] ~= row then below = true end end
    if demoted or promoted or below then
        for i, row in ipairs(top) do out[i] = row end
        for i, row in ipairs(rest) do out[#top + i] = row end
    end
    -- The Petal lock (zone-rings 26) reads this pass's progress before Stage 2 decides.
    if ns.RingPlan then ns.RingPlan.Track(s, out, P.moved) end
    pause()
    if ns.RingPlan and #out > MAX_PLANNED then ns.RingPlan.TrimExtras(out, s, MAX_PLANNED, reorderable) end
    local slots, rows = {}, {}
    for i, row in ipairs(out) do
        if reorderable(row) and #rows < MAX_PLANNED then slots[#slots + 1], rows[#rows + 1] = i, row end
    end
    local sig = signature(rows, s, pace, bags)
    local plan
    -- Stage 2: plan afresh only at a decision point; otherwise the order under way holds (see S2.refit).
    local why = S2.decision(rows, s, bags, elsewhere)
    if not why and P.cache and P.cache.sig == sig then
        plan = P.cache.plan
        plan.decision = nil
        local byId = {}
        for _, row in ipairs(rows) do byId[row.id] = row end
        for _, st in ipairs(plan.order) do st.row = byId[st.row.id] or st.row end
    else
        if not why then
            plan = S2.refit(P.locked.plan, rows, s, pace)
            if plan.blocks[1] and #plan.blocks[1].route == 0 and not plan.blocks[1].ringData then why = 'loop' end
        end
        if why then
            if ns.RingPlan then ns.RingPlan.Prepare(why, s) end
            pause()
            plan = P.Build(rows, s, pace, bags)
            pause()
            plan.dungeons = P.Dungeons(s, pace)
            pause()
            plan.decision = why
            -- Questing in a zone off the plan: GF follows it when it's worth it, otherwise says so and keeps its plan.
            local here = s.position and s.position.mapID
            if why == 'elsewhere' and here then
                -- Back on a Zone ring the list is that ring ("Now: Durotar ring"), not a zone GF follows.
                if plan.blocks[1] and plan.blocks[1].ringHub and plan.blocks[1].mapID == here then plan.following = nil
                elseif plan.blocks[1] and plan.blocks[1].mapID == here then plan.following = true
                else plan.pointBack = {zone = zoneName(s.position), to = plan.blocks[1] and plan.blocks[1].zone} end
            end
        end
        P.locked = {plan = plan, bagsLow = bags and bags.low or false, clears = P.clears or 0, ring = ns.RingPlan and ns.RingPlan.Lock(plan, rows, s),
            zone = ns.RingPlan and ns.RingPlan.ZoneMark(rows, s), here = ns.RingPlan and ns.RingPlan.HereKey(plan, rows, s, runSpeed(s))}
        P.cache = {sig = sig, plan = plan}
    end
    pause()
    P.last = plan
    -- The rows the plan placed go in plan order; any it missed follow them (live-audit 03). Never the whole old order.
    local listed, seq, used = {}, {}, {}
    for _, row in ipairs(rows) do listed[row] = true end
    for _, st in ipairs(plan.order) do
        local row = st.row
        if listed[row] and not used[row] then used[row], seq[#seq + 1] = true, row end
    end
    local placed = #seq
    for _, row in ipairs(rows) do
        if not used[row] then used[row], seq[#seq + 1] = true, row end
    end
    for k, i in ipairs(slots) do out[i] = seq[k] end
    if ns.RingPlan then ns.RingPlan.DropExtras(out, plan, s) end
    if placed ~= #rows or #plan.order ~= #rows then P.lastError = format('order: %d planned, %d rows', #plan.order, #rows) end
    local firstBlock, nextBlock = plan.blocks[1], plan.blocks[2]
    P.journey = firstBlock and {first = firstBlock.mapID, second = nextBlock and nextBlock.mapID, quests = firstBlock.quests, lock = P.locked} or nil
    P.bagRun = firstBlock and firstBlock.bagRun and {quests = firstBlock.quests} or nil
    if ns.RingPlan then ns.RingPlan.Hold(plan) end
    -- Spaces the hand-ins in the zone of the trip under way (and right here) free, for the bag warning in Main.lua.
    if bags and bags.low and bags.slotsOf then
        local zone, total = bagZone(s.position), 0
        for _, row in ipairs(out) do
            local d = row.kind == 'turnin' and row.destination
            if type(d) == 'table' and (d.mapID == zone or d.mapID == (s.position and s.position.mapID)) then total = total + spacesFreed(row.quest, bags) end
        end
        P.bagFrees = total
    end
    -- Extra lines on the first stop: class training, a dungeon reminder (never a recommendation).
    plan.training = P.Training(s)
    local trainingNote = P.TrainingNote(s, plan.training, plan.speed)
    plan.trainingNote = trainingNote
    plan.notes = {}
    local back = plan.pointBack
    if back and back.to then
        plan.notes[1] = format('Plan: questing in %s is worth less than %s for your level, so GF\'s plan stays with %s.', back.zone, back.to, back.to)
    elseif back then
        plan.notes[1] = format('Plan: GF has no worthwhile quests for you in %s.', back.zone)
    end
    if trainingNote then plan.notes[#plan.notes + 1] = trainingNote.text end
    pause()
    plan.reminders = P.DungeonReminders(s)
    if plan.reminders[1] then plan.notes[#plan.notes + 1] = 'Plan: ' .. P.ReminderText(plan.reminders[1]) end
    while #plan.notes > 2 do table.remove(plan.notes) end
    local inn, innSeconds
    if firstBlock and firstBlock.last then inn, innSeconds = P.StoppingPoint(firstBlock.last, s, plan.speed) end
    plan.stop = inn and innSeconds and {inn = inn, seconds = innSeconds} or nil
    pause()
    plan.farm = P.FarmPlan(s, pace)
    plan.weapon = P.WeaponTraining(s, plan)
    annotate(plan)
    pause()
    for i, row in ipairs(insideSteps or EMPTY) do table.insert(out, i, row) end
    local at = 1
    while out[at] and (out[at].insideStep or out[at].urgentBags or out[at].kind == 'train' or out[at].trainingRequired) do at = at + 1 end
    -- Zone complete (Completionist, live-audit 17): the note leads, naming the Band's next ring as a suggestion.
    local zoneNote = ns.RingPlan and ns.RingPlan.ZoneNote(plan.blocks, s)
    if zoneNote and not dismissed(zoneNote.id) then
        table.insert(out, at, zoneNote)
        at = at + 1
    end
    local rider = riderRow(s, pace)
    if rider then
        table.insert(out, at, rider)
        at = at + 1
    end
    -- Back to a Holiday's Return point from far away: the flight first, when it's quicker (holiday rings ticket 06).
    local back = ns.RingPlan and ns.RingPlan.ReturnFlight(plan, s)
    if back and not dismissed(back.id) then
        table.insert(out, at, back)
        at = at + 1
    end
    -- The "Next:" card (QuestRoadmap.lua, live-audit 11): the Road to 60's next ring, only when the plan has no trip at all.
    if P.LookAhead then
        local ok, err = pcall(P.LookAhead, plan, s, out, at)
        if not ok then P.lastError = 'road: ' .. tostring(err) end
    end
    -- Class quests that teach abilities: their own step until done (the chain's own steps take over once it is under way).
    for _, cq in ipairs(P.ClassQuestsDue(s)) do
        local id = 'gf-plan:classquest:' .. cq.spell
        if not dismissed(id) then
            local facts = questFacts(cq.quest)
            local title = facts and facts.title or ('quest ' .. cq.quest)
            table.insert(out, at, {id = id, kind = 'information', category = 'Questing', title = 'Class quest: ' .. (cq.name ~= '' and cq.name or title),
                body = format('Your class quest from level %d teaches %s. Start with "%s".', cq.level, cq.name ~= '' and cq.name or 'a class ability', title),
                destination = P.Spot(questStartPoint(cq.quest), title), planClassQuest = true, questStep = false})
            at = at + 1
        end
    end
    -- After the current trip (or now, when no trip is planned): weapon training and writs. Behind on gold is a note in
    -- the Farming tab, never a row (live-audit 13). Crafting rides the Hub's Crafting session (CraftingSession.lua).
    local after = {}
    if plan.weapon and not dismissed(plan.weapon.row.id) then after[#after + 1] = plan.weapon.row end
    for _, writ in ipairs(P.WritRows(s)) do
        if not dismissed(writ.id) then after[#after + 1] = writ end
    end
    local abandon = S1.abandonRow(P.left)
    if abandon then after[#after + 1] = abandon end
    -- The loop under way ends back at its hub (Stage 2).
    local returnRow = S2.returnRow(firstBlock, s)
    if returnRow or #after > 0 then
        -- Sent home mid-Petal (bags nearly full, gear nearly broken): the return comes first.
        local early = returnRow and returnRow.ringHome
        local lastRow = firstBlock and firstBlock.route[early and 1 or #firstBlock.route] and firstBlock.route[early and 1 or #firstBlock.route].row
        local pos
        for i, row in ipairs(out) do
            if lastRow and row == lastRow then pos = early and i or i + 1 break end
        end
        pos = pos or at
        if returnRow then
            table.insert(out, pos, returnRow)
            pos = pos + 1
        end
        for k, row in ipairs(after) do table.insert(out, pos + k - 1, row) end
    end
    pause()
    -- A dungeon's own quests waiting for the run: one line each, under Later.
    local onTop = {}
    for _, row in ipairs(S1.awaitingRows(P.awaiting, s)) do
        if row.dueAtEntrance then onTop[#onTop + 1] = row else out[#out + 1] = row end
    end
    -- Completionist: named Seed sources here waiting on a prerequisite, one line each under Later (zone-rings 28, Q5).
    for _, row in ipairs(ns.RingPlan and ns.RingPlan.SeedGateRows(s) or EMPTY) do
        if not dismissed(row.id) then out[#out + 1] = row end
    end
    -- A Gathering trip under way: its rows just before the ring's own (GatheringTrips.lua, farm routes ticket 13).
    pause()
    if ns.GatheringTrips then ns.GatheringTrips.Insert(out, plan, s, at) end
    -- A faraway trainer's Profession trip (ahead of a Gathering trip) and the specialization choices (ticket 10).
    if ns.ProfessionTrips then ns.ProfessionTrips.Insert(out, plan, s, at) end
    pause()
    -- A due dungeon's line at its entrance goes on top (zone-rings 31, Q5 C).
    for i, row in ipairs(onTop) do table.insert(out, i, row) end
    -- A Capital visit (zone-rings 29): one line under Later while held, else its stops lead (CapitalVisit.lua).
    local visit, visitLater, visitName = 0, nil, nil
    if ns.CapitalVisit then
        local ok, n, later, name = pcall(ns.CapitalVisit.Apply, out, s, plan)
        if ok then visit, visitLater, visitName = n or 0, later, name else P.lastError = 'visit: ' .. tostring(n) end
        if visitLater and not dismissed(visitLater.id) then out[#out + 1] = visitLater end
    end
    pause()
    P.StartingStep(s, out)
    -- A Skyborne crossing on the way to the first step leads (live-audit 60); within a visit it is the visit's.
    if P.CrossingStep(s, out) and visit > 0 then visit = visit + 1 end
    markTrips(out, plan, after)
    if visit > 0 then P.MarkVisit(out, plan, visit, visitName) end
    -- Every plan step names its destination (a step added later without one would break the guide arrow's text).
    for _, row in ipairs(out) do
        local d = row.destination
        if type(d) == 'table' and d.name == nil and type(row.id) == 'string' and row.id:find('^gf%-plan:') then
            local named = {}
            for k, v in pairs(d) do named[k] = v end
            named.name = row.title
            row.destination = named
        end
    end
    local watchSig = watchSignature(plan, s)
    if watchSig ~= P.watchSig then
        P.watchSig = watchSig
        local sync = function() pcall(P.SyncWatches, P.last, E.state or s) end
        if C_Timer and C_Timer.After then C_Timer.After(0, sync) else sync() end
    end
    return out
end

local baseOrder = E.Order
-- Holiday quests stay only on a ticked Holiday's ring, whatever path the list took (holiday rings ticket 08): a
-- dungeon's steps put back after the Holiday's rows, or the paused plan after an error.
local function holidayRingOnly(list)
    if ns.RingPlan and ns.RingPlan.DropHolidayQuests then ns.RingPlan.DropHolidayQuests(list) end
    return list
end
E.Order = function(rows, s, ...)
    local out = baseOrder(rows, s, ...)
    pause()
    -- P.Apply changes the list in place; on an error the plan is paused (live-audit 16), never the usual order. In a plan
    -- built in slices the pcall lets its pauses through (PlanSlices.lua, live-audit 30).
    local eligible = {}
    for i, row in ipairs(out) do eligible[i] = row end
    P.lastError, P.paused = nil, nil
    local slices = ns.PlanSlices
    local ok, result = (slices and slices.Pcall or pcall)(P.Apply, out, s or E.state)
    if ok and type(result) == 'table' then
        P.lastGood = P.Snapshot(result, eligible)
        return holidayRingOnly(result)
    end
    P.lastError, P.paused = ok and 'the plan came back empty' or tostring(result), true
    return holidayRingOnly(P.Paused(eligible, s or E.state))
end

-- ---------------------------------------------------------------- plan paused (live-audit 16)
-- The planner failed. The last plan that built stays on screen, frozen, under a "Plan paused" note: each of its steps
-- shows today's row (live progress); a step gone from today's list (handed in, done) leaves it; a new one goes last.
-- The planner tries again at the next refresh (a Hub reached, a quest picked up or handed in), and the first good build
-- clears the note. With no good plan yet the quest log's quests show, in the log's order. The error stays in P.lastError
-- for the plan's Notes. `eligible` is today's eligible list in the usual order; each row's _sequence is its place in the log.
local PAUSED_ID = 'gf-plan:paused'
local PAUSED_TAIL = ' It tries again at your next Hub or quest change. The error is under Notes in Show the plan.'
local function bySequence(a, b) return (a._sequence or 0) < (b._sequence or 0) end
-- The last good plan: its steps in order, its trip headings, and the ids it was built from (so a step it left out on
-- purpose, gray or obsolete, isn't taken for a new one).
function P.Snapshot(result, eligible)
    local snap = {steps = {}, trips = P.trips, built = {}}
    for i, row in ipairs(result) do snap.steps[i] = row end
    for _, row in ipairs(eligible) do if row.id ~= nil then snap.built[row.id] = true end end
    return snap
end
function P.PausedNote()
    return 'Note: the planner hit an error, so the plan is paused (' .. (P.lastGood and 'last good plan shown' or 'quest log shown')
        .. '): ' .. tostring(P.lastError)
end
-- The last good plan, frozen: today's row for each of its steps, the plan's own steps as built, new steps last.
local function frozenPlan(good, eligible)
    local today, list, placed = {}, {}, {}
    for _, row in ipairs(eligible) do if row.id ~= nil then today[row.id] = row end end
    for _, old in ipairs(good.steps) do
        local id = old.id
        local row = today[id]
        -- Steps the plan built itself (trips' returns, training, the road) aren't in today's list: they stay as built.
        if not row and type(id) == 'string' and id:find('^gf%-plan:') and id ~= PAUSED_ID and not dismissed(id) then row = old end
        if row and not placed[row] then list[#list + 1], placed[row] = row, true end
    end
    local fresh = {}
    for _, row in ipairs(eligible) do if not placed[row] and not good.built[row.id] then fresh[#fresh + 1] = row end end
    sort(fresh, bySequence)
    for _, row in ipairs(fresh) do list[#list + 1] = row end
    return list
end
-- No good plan yet: the quest log's quests, in the log's order.
local function questLog(eligible, s)
    local log, list = type(s) == 'table' and s.quests or EMPTY, {}
    for _, row in ipairs(eligible) do
        local q = row.quest and log[row.quest]
        if type(q) == 'table' and q.inLog then list[#list + 1] = row end
    end
    sort(list, bySequence)
    return list
end
function P.Paused(eligible, s)
    local good = P.lastGood
    local list = good and frozenPlan(good, eligible) or questLog(eligible, s)
    P.trips = good and good.trips or nil
    table.insert(list, 1, {id = PAUSED_ID, kind = 'information', category = 'Questing', title = 'Plan paused',
        body = (good and 'GF\'s planner hit an error, so this is the last plan it made, frozen.'
            or 'GF\'s planner hit an error before it made a plan, so these are your quest log\'s quests.') .. PAUSED_TAIL,
        questStep = false, planPaused = true})
    return list
end

-- ---------------------------------------------------------------- professions on pace
local function interpolate(points, level)
    local prevLevel, prevSkill = 1, 1
    for _, p in ipairs(points) do
        if level <= p[1] then return prevSkill + (p[2] - prevSkill) * (level - prevLevel) / max(1, p[1] - prevLevel) end
        prevLevel, prevSkill = p[1], p[2]
    end
    return prevSkill
end
-- Pace for one profession: Forever's own skill target for the level, capped by what's farmable solo and the rank gates.
-- Cooking and First Aid: the skill that makes the best food or First Aid healing product at or below the level
-- (ProfessionPathFacts.lua Pace tables; crafting plan ticket 06).
local PRODUCT_PACE = ns.ProfessionPathFacts and ns.ProfessionPathFacts.Pace or EMPTY
local function rankGate(level)
    local gate = 75
    for _, g in ipairs(D.rankGates or EMPTY) do if level >= g.level then gate = g.cap end end
    return gate
end
function P.ProfessionPace(name, level)
    local spec = D.professionPace and D.professionPace[name]
    local products = not spec and PRODUCT_PACE[name]
    if products and products.byLevel then
        local skill = products.byLevel[max(1, min(#products.byLevel, floor(num(level) or 1)))]
        return skill and min(skill, rankGate(level)) or nil
    end
    if not spec then return nil end
    local target = spec.perLevel and spec.perLevel * level or interpolate(spec.target or {}, level)
    local band
    if spec.bands then
        local cap = 0
        for _, b in ipairs(spec.bands) do
            if b.level <= level + 2 and b.cap > cap then cap, band = b.cap, b end
        end
        target = min(target, cap)
    end
    return floor(min(target, rankGate(level), 300)), band
end

-- ---------------------------------------------------------------- gold plan
-- Prices: the lowest buyout per item GF saved from the auction house (AuctionPrices.lua; less the 5% cut), else the
-- vendor price. Gathering: what each gathering profession brings in on a questing route, by the best material its
-- skill and the character's level allow. Farming: only when gold is behind the milestone pace, about how long the best
-- gold per minute at the character's level takes to catch up, as one note in the Farming tab (never a step row).
local AUCTION_DAYS, AUCTION_CUT = 14, 0.95
local ROUTE_GATHERS = {Herbalism = 8, Mining = 6}       -- nodes picked up along a questing route per hour (estimate)
local FARM_GATHERS = {Herbalism = 40, Mining = 30}      -- nodes per hour in a gathering session (estimate)
local BEAST_SHARE, FARM_BEAST_SHARE = 0.35, 0.9          -- kills that can be skinned: questing, farming beasts (estimate)
local FARM_MIN, FARM_MAX, FARM_BEHIND = 15, 45, 0.15     -- session minutes; suggested when this share behind the pace
local FARM_KILL_FACTOR = 0.6                             -- farming kills take this share of a questing kill's time
-- Material by profession: {skill needed, item, items per gather, level where its zones start} (classic yields).
local MATERIALS = {
    Herbalism = {{1, 765, 2.5, 1}, {50, 785, 2.5, 14}, {100, 2453, 2.5, 22}, {125, 3356, 2.5, 28}, {160, 3818, 2.5, 34},
        {205, 4625, 2.5, 42}, {230, 8838, 2.5, 46}, {260, 13464, 2.5, 52}, {270, 13463, 2.5, 55}},
    Mining = {{1, 2770, 2, 1}, {65, 2771, 2, 15}, {125, 2772, 2, 28}, {175, 3858, 2, 38}, {245, 10620, 2, 48}},
    Skinning = {{1, 2318, 1.3, 1}, {100, 2319, 1.3, 20}, {150, 4234, 1.3, 30}, {200, 4304, 1.3, 40}, {250, 8170, 1.3, 50}},
}
P.priceStamp = 0
-- What an item fetches: auction price when seen in the last two weeks, else the vendor price.
function P.ItemPrice(item)
    local seen = E.db and type(E.db.auctionPrices) == 'table' and E.db.auctionPrices[item]
    local now = num(call(time))
    if type(seen) == 'table' and num(seen.p) and (not now or now - (num(seen.t) or 0) <= AUCTION_DAYS * 86400) then
        return seen.p * AUCTION_CUT, 'auction'
    end
    local info = V.ItemInfo and V.ItemInfo(item)
    if info and (info.sell or 0) > 0 then return info.sell, 'vendor' end
    return 0, nil
end
local function material(profession, rank, level)
    local best, top
    for _, m in ipairs(MATERIALS[profession] or EMPTY) do
        if level >= m[4] then
            top = m
            if rank >= m[1] then best = m end
        end
    end
    if best then return best, best == top and 1 or 0.5 end
end
-- Copper per hour from the character's gathering professions at a level (farming: a dedicated session).
-- Later levels assume the profession keeps its pace. Returns copper per hour and the parts behind it.
function P.GatherPerHour(s, level, farming)
    local total, parts = 0, {}
    local now = num(s.level) or level
    for name in pairs(MATERIALS) do
        local skill = s.skills and s.skills[name]
        local rank = type(skill) == 'table' and num(skill.rank)
        if rank and rank > 0 then
            if level > now then rank = max(rank, P.ProfessionPace(name, level) or rank) end
            local m, factor = material(name, rank, level)
            if m then
                local price, source = P.ItemPrice(m[2])
                local per = name == 'Skinning' and 3600 / (P.KillSeconds() * (farming and FARM_KILL_FACTOR or 1)) * (farming and FARM_BEAST_SHARE or BEAST_SHARE)
                    or (farming and FARM_GATHERS or ROUTE_GATHERS)[name]
                local copper = per * factor * m[3] * price
                if copper > 0 then
                    total = total + copper
                    parts[#parts + 1] = {name = name, item = m[2], copper = copper, source = source}
                end
            end
        end
    end
    sort(parts, function(a, b) return a.copper > b.copper end)
    return total, parts
end
local function itemName(item, fallback)
    local info = V.ItemInfo and V.ItemInfo(item)
    return info and info.name or fallback
end
-- Behind on savings (live-audit 13, owner 2026-12-10): one line for the Farming tab, never a step row. The minutes come
-- from the best of killing mobs at the character's level (coin, vendor trash and, for skinners, leather) and each
-- gathering profession's own session, 15 to 45 minutes rounded to 5.
function P.FarmPlan(s, pace)
    local level = num(s.level) or 1
    if level < 10 or not pace or pace.need <= 0 or not pace.behind or pace.expected <= 0 then return nil end
    local short = pace.expected - pace.gold
    if short < pace.expected * FARM_BEHIND then return nil end
    local kill = (D.coinPerKill and curveAt(D.coinPerKill, level) or 0) + (D.vendorPerKill and curveAt(D.vendorPerKill, level) or 0)
    local killing = 3600 / (P.KillSeconds() * FARM_KILL_FACTOR) * kill
    local best = killing
    local _, parts = P.GatherPerHour(s, level, true)
    for _, p in ipairs(parts) do
        best = max(best, p.name == 'Skinning' and p.copper + killing * FARM_BEAST_SHARE or p.copper)
    end
    if best <= 0 then return nil end
    local minutes = max(FARM_MIN, min(FARM_MAX, short / (best / 60)))
    minutes = floor(minutes / 5 + 0.5) * 5
    return {minutes = minutes, note = format('Behind on gold for level %d: about %d minutes of farming.', paceTarget(pace), minutes)}
end
-- The note for the Farming tab from the current plan, or nil when savings are on pace.
function P.FarmGoldNote()
    return P.last and P.last.farm and P.last.farm.note or nil
end

-- ---------------------------------------------------------------- professions behind pace
-- A profession 15+ points behind its pace (the Professions section and Gathering trips read this). Crafting itself is
-- the Hub's Crafting session (CraftingSession.lua); the old catch-up line, "Prepare N x" crafts before materials and
-- the separate "Craft upgrade" row retired (crafting plan ticket 05).
local CATCH_UP_BEHIND = 15
local GEAR_UPGRADE = 0.15
function P.BehindProfessions(skills, level)
    local out = {}
    for name, skill in pairs(skills or EMPTY) do
        local rank = type(skill) == 'table' and num(skill.rank)
        local cap = type(skill) == 'table' and num(skill.cap)
        local pace = rank and P.ProfessionPace(name, level)
        if pace and pace - rank >= CATCH_UP_BEHIND and (not cap or rank < cap) then out[name] = pace - rank end
    end
    return out
end
local gathering = ns.QuestGathering
-- Recipe drops a dungeon offers that the character lacks for its professions, with the runs for even odds.
local RECIPE_PROFESSIONS = {[1] = 'Leatherworking', [2] = 'Tailoring', [3] = 'Engineering', [4] = 'Blacksmithing',
    [5] = 'Cooking', [6] = 'Alchemy', [7] = 'First Aid', [8] = 'Enchanting', [9] = 'Fishing'}
local function missingRecipe(id, s)
    local info = V.ItemInfo and V.ItemInfo(id)
    if not (info and info.class == 9) then return nil end
    local profession = RECIPE_PROFESSIONS[info.sub]
    if not (profession and s.skills and s.skills[profession]) then return nil end
    local recipe = E.recipes and E.recipes[id]
    if recipe and E.Known and E.Known(recipe) == true then return nil end
    local chance = D.dropChance and num(D.dropChance[id])
    local runs = chance and chance > 0 and chance < 1 and math.ceil(math.log(0.5) / math.log(1 - chance)) or nil
    return chance and format('%s (%s%%, about %d %s for even odds)', info.name, format('%g', floor(chance * 1000 + 0.5) / 10), runs or 1,
        (runs or 1) == 1 and 'run' or 'runs') or format('%s (drop chance unknown)', info.name)
end
P.MissingRecipe = missingRecipe
-- Craftsman's Writs in the quest log (Forever's crafting orders): the requested item still to make or get. GF's own
-- steps already handle the writ item in the bags and the hand-in to the customer.
function P.WritRows(s)
    local data = ns.ForeverQuestData
    local runtime = type(gathering) == 'table' and gathering.Runtime
    local okSnap, snap = pcall(runtime and runtime.Snapshot)
    local recipes = okSnap and type(snap) == 'table' and snap.recipes or EMPTY
    local rows = {}
    for id, live in pairs(s.quests or EMPTY) do
        local q = data and data.quests and data.quests[id]
        if type(live) == 'table' and (live.inLog == true or live.inLog == 1) and q and tostring(q.title):find("^Craftsman's Writ") then
            local start = q.starts and q.starts[1]
            local writItem = start and start.kind == 'item' and start.id
            for _, o in ipairs(q.objectives or EMPTY) do
                local item = o.kind == 'item' and num(o.target)
                if item and item ~= writItem and (num(call(GetItemCount, item)) or 0) < (num(o.count) or 1) then
                    local recipe
                    for _, r in ipairs(recipes) do if r.known and r.product == item then recipe = r break end end
                    local name = itemName(item, 'the requested item')
                    local body = recipe and format('%s asks for %s. You know the recipe (%s); craft it, then deliver it with the writ for a Coin Pouch and reputation.', q.title, name, recipe.profession or 'crafting')
                        or format('%s asks for %s. You don\'t know its recipe: buy it at the auction house or ask a crafter, then deliver it with the writ for a Coin Pouch and reputation.', q.title, name)
                    rows[#rows + 1] = {id = 'gf-plan:writ:' .. id, kind = 'information', category = 'Crafting',
                        title = (recipe and 'Writ: craft ' or 'Writ: get ') .. name, body = body,
                        recipe = recipe and {name = recipe.name, spellID = recipe.id} or nil, itemID = item, planWrit = true, questStep = false}
                end
            end
        end
    end
    sort(rows, function(a, b) return a.id < b.id end)
    return rows
end

-- ---------------------------------------------------------------- weapon skills and demon tomes
-- A weapon upgrade (a current-trip quest reward) of a type the character hasn't trained: train
-- it with the nearest weapon master of the faction who teaches it. Warlocks: demon tomes that became available at
-- this level or the one before, for demons they can summon.
local WEAPON_SKILLS = {[0] = {196, 'One-Handed Axes'}, [1] = {197, 'Two-Handed Axes'}, [2] = {264, 'Bows'}, [3] = {266, 'Guns'},
    [4] = {198, 'One-Handed Maces'}, [5] = {199, 'Two-Handed Maces'}, [6] = {200, 'Polearms'}, [7] = {201, 'One-Handed Swords'},
    [8] = {202, 'Two-Handed Swords'}, [10] = {227, 'Staves'}, [13] = {15590, 'Fist Weapons'}, [15] = {1180, 'Daggers'},
    [16] = {2567, 'Thrown'}, [18] = {5011, 'Crossbows'}}
local SUMMONS = {Imp = 688, Voidwalker = 697, Succubus = 712, Incubus = 713, Felhunter = 691}
local function weaponUpgrades(s, plan)
    local out = {}
    local function consider(id)
        local info = id and V.ItemInfo and V.ItemInfo(id)
        if info and info.class == 2 and WEAPON_SKILLS[info.sub] then out[#out + 1] = info end
    end
    local first = plan and plan.blocks and plan.blocks[1]
    for q in pairs(first and first.quests or EMPTY) do
        local ok, qv = pcall(V.Score, q, s)
        local best
        for _, entry in ipairs(ok and type(qv) == 'table' and qv.items or EMPTY) do
            local c = entry.check
            if c and not c.waiting and (c.value or 0) >= GEAR_UPGRADE and (not best or c.value > best.check.value) then best = entry end
        end
        if best then consider(best.id) end
    end
    return out
end
function P.WeaponTraining(s, plan)
    local level, training = num(s.level) or 1, D.weaponTraining or EMPTY
    for _, info in ipairs(weaponUpgrades(s, plan)) do
        local skill, polearm = WEAPON_SKILLS[info.sub], info.sub == 6
        if not spellKnown(skill[1]) and not (polearm and level < (training.polearmLevel or 20)) then
            local best, bestT
            for _, m in ipairs(D.weaponMasters or EMPTY) do
                local teaches = false
                for _, t in ipairs(m.faction == s.faction and m.teaches or EMPTY) do if t == info.sub then teaches = true end end
                local t = teaches and P.TravelSeconds(s.position, m, runSpeed(s), s.faction)
                if t and (not bestT or t < bestT) then best, bestT = m, t end
            end
            local cost = polearm and (training.polearmCost or 10000) or (training.cost or 1000)
            local where = best and format('%s in %s', best.name, zoneName(best)) or 'a weapon master in a capital city'
            local text = format('%s is a weapon upgrade, but you haven\'t trained %s yet. Train it with %s (%s).', info.name, skill[2], where, V.Money(cost))
            return {text = text, row = {id = 'gf-plan:weapon:' .. info.sub, kind = 'information', category = 'Questing',
                title = format('Train %s (%s)', skill[2], V.Money(cost)), body = text,
                destination = P.Spot(best, 'Weapon master'), planWeapon = true, questStep = false}}
        end
    end
end
function P.TomesNow(s)
    if tostring(s.class or ''):upper() ~= 'WARLOCK' then return nil end
    local level, names, cost = num(s.level) or 1, {}, 0
    for _, tome in ipairs(D.warlockTomes or EMPTY) do
        if tome.level >= level - 1 and tome.level <= level and SUMMONS[tome.family] and spellKnown(SUMMONS[tome.family]) then
            names[#names + 1] = format('%s (%s)', itemName(tome.item, tome.family .. ' tome'), V.Money(tome.cost))
            cost = cost + tome.cost
        end
    end
    if #names == 0 then return nil end
    return format('New demon tomes at your demon trainer (if you don\'t have them yet): %s.', concat(names, ', ')), cost
end

-- ---------------------------------------------------------------- dungeon clears
-- Boss kills are recorded per character from now on: a known boss dying in the combat log (watched only inside
-- instances) or the game's encounter-ended signal. Killing a dungeon's last boss counts as a clear.
local CLEAR_REPEAT_SECONDS = 600 -- one kill, however many signals report it
local bossIndex
local function bossLookup()
    if bossIndex then return bossIndex end
    bossIndex = {byName = {}}
    for dungeon, r in pairs(type(ns.DungeonReference) == 'table' and ns.DungeonReference or EMPTY) do
        local list = type(r) == 'table' and type(r.encounters) == 'table' and r.encounters or EMPTY
        for i, e in ipairs(list) do
            if type(e) == 'table' and type(e.name) == 'string' then
                local entry = {dungeon = dungeon, boss = e.name, last = i == #list}
                bossIndex.byName[e.name] = bossIndex.byName[e.name] or entry
            end
        end
    end
    return bossIndex
end
function P.RecordKill(entry)
    if not (E.db and type(entry) == 'table') then return end
    local clears = type(E.db.dungeonClears) == 'table' and E.db.dungeonClears or {}
    E.db.dungeonClears = clears
    local d = type(clears[entry.dungeon]) == 'table' and clears[entry.dungeon] or {bosses = {}, cleared = 0}
    clears[entry.dungeon] = d
    local now = num(call(time)) or 0
    local before = num(d.bosses[entry.boss])
    if before and now - before < CLEAR_REPEAT_SECONDS then return end
    d.bosses[entry.boss] = now
    if entry.last then
        d.cleared, d.last = (d.cleared or 0) + 1, now
        P.clears = (P.clears or 0) + 1 -- a finished dungeon is a decision point (Stage 2)
    end
    P.cache = nil
end
-- Boss kills come from the game's own boss signals. Forever forbids addons the combat log: listening to it on entering
-- a dungeon made the game block GF on every zone-in (owner's taint.log, 2026-12-03).
function P.OnBossKill(name)
    if public(name) and type(name) == 'string' then P.RecordKill(bossLookup().byName[name]) end
end
function P.OnEncounterEnd(name, success)
    if success == 1 or success == true then P.OnBossKill(name) end
end
-- "cleared 2 times, last 3 days ago" for a dungeon, or nil.
function P.ClearText(dungeon)
    local d = E.db and type(E.db.dungeonClears) == 'table' and E.db.dungeonClears[dungeon]
    if type(d) ~= 'table' or (d.cleared or 0) <= 0 or not d.last then return nil end
    local days = floor(((num(call(time)) or d.last) - d.last) / 86400)
    return format('cleared %d %s, last %s', d.cleared, d.cleared == 1 and 'time' or 'times', days <= 0 and 'today' or days == 1 and 'yesterday' or (days .. ' days ago'))
end
local watcher = type(CreateFrame) == 'function' and call(CreateFrame, 'Frame')
if watcher then
    for _, event in ipairs({'ENCOUNTER_END', 'BOSS_KILL'}) do pcall(watcher.RegisterEvent, watcher, event) end
    watcher:SetScript('OnEvent', function(_, event, _, name, _, _, success)
        if event == 'ENCOUNTER_END' then pcall(P.OnEncounterEnd, name, success) else pcall(P.OnBossKill, name) end
    end)
end

-- ---------------------------------------------------------------- /gfg plan
local function stopText(st)
    local row = st.row
    local title = type(row.title) == 'string' and row.title or ('Quest ' .. tostring(row.quest))
    return title
end
-- "Show the plan" as sections (a heading and its lines). GF's window shows them as a page (Main.lua, GF_PAGES; owner,
-- 2026-12-02: no chat window); without the window (offline tests) the same lines print as before. A section's
-- `printed` lines are the old chat lines; its `lines` are what the page shows (page = false: printed only).
function P.ReportSections()
    local sections, byTitle = {}, {}
    local function say(title, line, page)
        local sec = byTitle[title]
        if not sec then
            sec = {title = title, lines = {}, printed = {}}
            byTitle[title], sections[#sections + 1] = sec, sec
        end
        sec.printed[#sec.printed + 1] = line
        if page ~= false then sec.lines[#sec.lines + 1] = page or line end
    end
    local s, plan = E.state, P.last
    if not plan or type(s) ~= 'table' then
        say('The plan', 'No plan yet. Open the Grinding Forever window once, then try again.')
        if P.paused then say('Notes', P.PausedNote()) end
        return sections
    end
    local head = format('Level %d · %s', plan.level, V.Money(plan.pace.gold))
    say(head, format('Plan for your level %d character (%s):', plan.level, V.Money(plan.pace.gold)), false)
    local savings = P.PaceText(plan.pace, true)
    if savings then say(head, savings) end
    for bi, b in ipairs(plan.blocks) do
        if bi > 4 then say('Later', format('...and %d more trips.', #plan.blocks - 4)) break end
        local word = bi == 1 and 'Now' or bi == 2 and 'Then' or ('Trip ' .. bi)
        local title = format('%s: %s · %d %s · about %d min', word, b.zone, #b.route, #b.route == 1 and 'stop' or 'stops', floor(b.minutes + 0.5))
        say(title, format('%s %s: %d stops, about %d min, %s.', bi == 1 and 'Now:' or ('Trip ' .. bi .. ':'), b.zone, #b.route,
            floor(b.minutes + 0.5), blockGains(b)), blockGains(b))
        if bi == 1 then
            for k, st in ipairs(b.route) do
                if k > 10 then say(title, format('  ...%d more stops.', #b.route - 10)) break end
                say(title, format('  %d. %s', k, stopText(st)))
            end
            for _, u in ipairs(b.upgrades) do say(title, '  ' .. u) end
            if plan.stop then
                local inn = innText(plan.stop.inn, plan.stop.seconds)
                say(title, '  Good place to stop after this trip: ' .. inn .. ' (rested XP).', 'Good place to stop: ' .. inn .. ' (rested XP).')
            end
        end
    end
    local waiting = 0
    for _, st in ipairs(plan.tail) do if st.waits then waiting = waiting + 1 end end
    if waiting > 0 then say('Set aside', format('Waiting for bag space: %d %s (your bags are full).', waiting, waiting == 1 and 'quest' or 'quests')) end
    local held = 0
    for _, st in ipairs(plan.tail) do if st.holds then held = held + 1 end end
    if held > 0 then
        say('Set aside', format('Held back: %d loot %s until your bags have room (%s would be carried to another zone for the hand-in).', held,
            held == 1 and 'quest' or 'quests', held == 1 and 'its items' or 'their items'))
    end
    waiting = waiting + held
    if #plan.tail > waiting then say('Set aside', format('Set aside: %d steps (too hard, too easy, low value or no location yet).', #plan.tail - waiting)) end
    local kept, keptSeen = {}, {}
    for _, st in ipairs(plan.order) do
        local row = st.row
        if row._critical and not keptSeen[row.quest] and #kept < 4 then
            keptSeen[row.quest], kept[#kept + 1] = true, format('%s (%s)', (S1.title(row.quest, row)), row._critical)
        end
    end
    if #kept > 0 then say('Kept even when gray', 'Kept even when gray: ' .. concat(kept, '; ') .. '.', concat(kept, '\n')) end
    local left = P.left or EMPTY
    if #left > 0 then
        local names, inLog = {}, 0
        for i, o in ipairs(left) do
            if i <= 6 then names[#names + 1] = format('%s (%s)', o.title, o.why) end
            if o.inLog then inLog = inLog + 1 end
        end
        local more = #left > 6 and format(' and %d more', #left - 6) or ''
        local title = format('Left for Completionist · %d', #left)
        say(title, format('Left for Completionist: %d %s your leveling: %s%s.', #left, #left == 1 and 'quest that no longer helps' or 'quests that no longer help',
            concat(names, '; '), more), concat(names, '\n') .. more)
        if inLog > 0 then say(title, format('  %d of them %s in your quest log: abandon %s to make room.', inLog, inLog == 1 and 'is' or 'are', inLog == 1 and 'it' or 'them')) end
    end
    local errands = {}
    for _, row in ipairs(ns.NormalUI and ns.NormalUI.visible or {}) do
        if type(row) == 'table' and type(row.title) == 'string' and (row.kind == 'train' or row.trainingRequired or row.professionChoice or row.planMilestone) then
            errands[#errands + 1] = row.title
            if #errands >= 4 then break end
        end
    end
    if #errands > 0 then say('Don\'t miss', 'Don\'t miss: ' .. concat(errands, '; ') .. '.', concat(errands, '\n')) end
    local training = plan.training
    if plan.trainingNote then
        say('Class training', 'Class training: ' .. (plan.trainingNote.text:gsub('^Plan: ', '')))
        if training and #training.list > 0 then say('Class training', '  ' .. abilityNames(training.list, 8)) end
    elseif training and training.seen then
        say('Class training', training.nextLevel and format('Class training: nothing new until level %d.', training.nextLevel) or 'Class training: up to date.')
    else
        say('Class training', 'Class training: no list for this class yet; open your class trainer once and GF will remember what each new rank costs.')
    end
    local tomes = P.TomesNow(s)
    if tomes then say('Class training', 'Class training: ' .. tomes) end
    local flights = P.FlightSummary(s)
    if flights then say('Flight paths', flights) end
    local perHour, parts = P.GatherPerHour(s, plan.level)
    if perHour > 0 then
        local names, vendor = {}, false
        for _, p in ipairs(parts) do
            names[#names + 1] = format('%s %s', p.name, V.Money(p.copper))
            vendor = vendor or p.source == 'vendor'
        end
        say('Gold', format('Gathering while questing: about %s per hour (%s)%s.', V.Money(perHour), concat(names, ', '),
            vendor and '; vendor prices until GF sees these materials at the auction house' or ''))
    end
    local known = 0
    for _ in pairs(E.db and type(E.db.auctionPrices) == 'table' and E.db.auctionPrices or EMPTY) do known = known + 1 end
    if known > 0 then say('Gold', format('Auction prices: GF knows %d items from your auction house browsing.', known)) end
    if plan.weapon then say('Weapon skill', 'Weapon skill: ' .. plan.weapon.text) end
    -- Dungeons are never recommended: only reminders once their quests' level is reached, with what the run would bring.
    local options = {}
    for _, o in ipairs(plan.dungeons or EMPTY) do options[o.name] = o end
    for _, r in ipairs(plan.reminders or EMPTY) do
        say('Dungeons', 'Dungeon reminder: ' .. P.ReminderText(r), P.ReminderText(r))
        if options[r.name] then say('Dungeons', '  ' .. dungeonText(options[r.name]) .. '.') end
    end
    if not (plan.reminders and plan.reminders[1]) then
        say('Dungeons', 'Dungeons: GF picks up their quests along the way and reminds you when one is at the right level; running them is your choice.')
    end
    for name, list in pairs(P.awaiting or EMPTY) do
        say('Dungeons', format('Waiting for your %s run: %s.', name, concat(list.titles, ', ')))
    end
    local profs = {}
    for name, skill in pairs(s.skills or {}) do
        local rank = type(skill) == 'table' and num(skill.rank)
        local pace, band = P.ProfessionPace(name, plan.level)
        if rank and pace then
            local state = rank + 5 < pace and format('%d behind', pace - rank) or rank > pace + 5 and 'ahead' or 'on pace'
            profs[#profs + 1] = format('%s %d (pace %d%s): %s', name, rank, pace, band and (', ' .. band.name) or '', state)
        end
    end
    sort(profs)
    -- The Professions section (crafting plan ticket 12, ProfessionSection.lua): one block per profession with its
    -- buttons, in place of these lines. Without it (offline planner tests) the summary lines stay.
    local section = ns.ProfessionSection
    local ok, sec = false, nil
    if section and section.Section then ok, sec = pcall(section.Section) end
    if ok and type(sec) == 'table' then
        byTitle[sec.title], sections[#sections + 1] = sec, sec
    elseif #profs > 0 then
        say('Professions', 'Professions: ' .. concat(profs, '; ') .. '.', concat(profs, '\n'))
    end
    if P.RoadFor and P.RoadLines then
        for _, line in ipairs(P.RoadLines(P.RoadFor(s, plan), true)) do say('Road to 60', line) end
    end
    if E.db and E.db.planWatchOff then say('Notes', 'Objective tracker: GF is not adding watches (turn on "Track the plan\'s quests" on GF\'s options page).') end
    if P.paused then say('Notes', P.PausedNote())
    elseif P.lastError and P.lastError:find('^order: ') then
        say('Notes', 'Note: the plan missed some steps; they follow the planned ones (' .. P.lastError .. ').')
    elseif P.lastError then say('Notes', 'Note: part of the plan hit an error (the plan still leads): ' .. P.lastError) end
    return sections
end
-- Shows the plan as a page in GF's window; prints it only when there is no window (offline tests).
function P.Report()
    local sections = P.ReportSections()
    local pages = ns.GFPages
    if pages and pages.Show and pages.Show('plan', sections) then return end
    if not ns.Print then return end
    for _, sec in ipairs(sections) do
        for _, line in ipairs(sec.printed) do ns.Print(line) end
    end
end

local events = type(CreateFrame) == 'function' and call(CreateFrame, 'Frame')
if events then
    for _, event in ipairs({'TRAINER_SHOW', 'TRAINER_UPDATE', 'QUEST_DETAIL', 'QUEST_COMPLETE', 'PLAYER_LEVEL_UP', 'LEARNED_SPELL_IN_TAB', 'SPELLS_CHANGED',
        'PLAYER_REGEN_ENABLED', 'GOSSIP_SHOW', 'QUEST_GREETING', 'QUEST_TURNED_IN'}) do pcall(events.RegisterEvent, events, event) end
    events:SetScript('OnEvent', function(_, event, arg1)
        if event == 'GOSSIP_SHOW' or event == 'QUEST_GREETING' or event == 'QUEST_TURNED_IN' then
            -- A giver left out (or offers again) a quest that counts only while offered (live-audit 32): plan afresh.
            local ok, changed
            if event == 'QUEST_TURNED_IN' then ok, changed = pcall(P.HandedInTo, num(arg1))
            else ok, changed = pcall(P.ReadOffers, event) end
            if ok and changed then
                P.cache = nil
                local planner = ns.ForeverQuestPlanner
                if planner and planner.InvalidateRefreshCache then pcall(planner.InvalidateRefreshCache) end
            end
        elseif event == 'PLAYER_REGEN_ENABLED' then
            if P.watchDeferred then pcall(P.SyncWatches, P.last, E.state) end
        elseif event == 'QUEST_DETAIL' or event == 'QUEST_COMPLETE' then
            pcall(P.RecordOffer)
            if event == 'QUEST_COMPLETE' then pcall(P.LearnEnd) end
        elseif event == 'TRAINER_SHOW' or event == 'TRAINER_UPDATE' then
            pcall(P.ReadTrainer)
        elseif event == 'TAXIMAP_OPENED' then
            pcall(P.LearnFlights)
        else
            P.cache = nil
            P.trainingStamp = P.trainingStamp + 1
        end
    end)
end
-- Read the flight map before GF's own flight handling acts on it (it may pick a destination at once).
if type(E.ObserveTaxi) == 'function' then
    local observe = E.ObserveTaxi
    E.ObserveTaxi = function(...)
        pcall(P.LearnFlights)
        return observe(...)
    end
elseif events then
    pcall(events.RegisterEvent, events, 'TAXIMAP_OPENED')
end

-- GF's watches in the objective tracker (GF's options page; /gfg plan watch still works). The plan itself has no off
-- switch (live-audit 15): a player who doesn't want it disables the addon.
function P.SetWatch(on)
    if not E.db then return false end
    E.db.planWatchOff = not on or nil
    P.watchSig = nil
    pcall(P.SyncWatches, P.last, E.state)
    return true
end
local slash = SlashCmdList and SlashCmdList.GRINDINGFOREVERLIVE
if type(slash) == 'function' then
    SlashCmdList.GRINDINGFOREVERLIVE = function(message, ...)
        if type(message) == 'string' then
            local lower = message:lower()
            if (lower:match('^%s*road%s*$') or lower:match('^%s*plan%s+road%s*$')) and P.RoadReport then
                P.RoadReport()
                return
            end
            local watch = lower:match('^%s*plan%s+watch%s+(%a+)%s*$')
            if watch == 'off' or watch == 'on' then
                if not P.SetWatch(watch == 'on') then ns.Print('Grinding Forever has not finished loading.') return end
                ns.Print(watch == 'off' and 'GF removed the watches it added and will not add more.' or 'GF will watch the current trip\'s quests in the objective tracker.')
                return
            end
            local word = message:lower():match('^%s*plan%s*(%a*)%s*$')
            if word then
                P.Report()
                return
            end
        end
        return slash(message, ...)
    end
end
