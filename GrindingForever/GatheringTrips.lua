-- Gathering trips (farm routes ticket 13; owner's readback 2026-12-07): at a Hub of a Zone ring, when Herbalism or Mining
-- is too low for the nodes of the ring's zone or of the next zone on the road to 60, GF leaves the ring for one of its own
-- Farm routes. The step list shows it as a section of its own, "Gathering trip · <route>", with the goal and progress
-- ("Herbalism 72/100") and ordinary rows: a trainer when the goal is past the skill's cap, go to the route, gather round
-- it, back to the ring's Hub nearest the route. Afterwards the plan rejoins the ring at the nearest Hub.
-- - Too low: the skill can't gather 3 of every 4 of that zone's herb (ore) nodes (GF's own node positions). The goal is
--   the skill that can, capped by the rank the character's level allows; worth a trip only MIN_GAP points or more.
-- - Urgent: the zone the player is in already needs it. A skipped trip (any of its rows dismissed) is offered again only
--   on another Zone ring, or in the same zone once it became urgent there.
-- - Route: among the herb (ore) Farm routes on the player's continent whose mobs are not above the character, the one
--   reaching the goal soonest: skill-ups each lap from nodes still orange (one) or yellow (half), plus the ride from the
--   Hub and back.
-- - One trip at a time, for the profession furthest behind. A bag trip, a due Critical quest's dungeon trip, a Class trip
--   and a live Holiday go ahead of it (its rows sit just before the ring's own); it never starts while a Holiday runs.
-- - Skinning gets no trip (skinning what the ring's kills give keeps it in step with the level).
local _, ns = ...
local P, E, R = ns.QuestPlan, ns.Forever, ns.RingPlan
if not (P and E and R) then return end

local G = {}
ns.GatheringTrips = G
local floor, min, max, ceil, huge = math.floor, math.min, math.max, math.ceil, math.huge
local format, sort = string.format, table.sort
local pairs, ipairs, type, tonumber = pairs, ipairs, type, tonumber

local KINDS = {Herbalism = 'herb', Mining = 'ore'}
local ORDER = {'Herbalism', 'Mining'}
local SHARE, MIN_NODES, MIN_GAP = 0.75, 20, 25
local ORANGE, YELLOW, YELLOW_RATE = 25, 50, 0.5
local SHORTLIST, ARRIVE_YARDS, BASE_CAP = 6, 150, 75
local SKILL_LINE = {Herbalism = 182, Mining = 186}
local RANK_NAME = {[150] = 'Journeyman', [225] = 'Expert', [300] = 'Artisan'}
-- The trainers who teach Artisan (300): the Superior Herbalists and Pikkle in Gadgetzan. Junior and Apprentice trainers
-- teach up to Journeyman (150), the others up to Expert (225).
local ARTISAN = {Pikkle = true}
local ID = 'gf-plan:gathering:'
local STEPS = {'train', 'go', 'gather', 'back'}
local NONE = {}

-- PlanData's rank gates: {cap, level, skill} for Journeyman, Expert and Artisan, lowest first.
local function gates() return ns.PlanData and ns.PlanData.rankGates or NONE end
local function rankOf(s, kind)
    local sk = type(s) == 'table' and type(s.skills) == 'table' and s.skills[kind]
    local rank = type(sk) == 'table' and tonumber(sk.rank)
    if not (rank and rank > 0) then return nil end
    return rank, tonumber(sk.cap) or BASE_CAP
end
local function yards(a, b)
    local p, q = P.World(a), P.World(b)
    if p and q and p[1] == q[1] then return ((p[2] - q[2]) ^ 2 + (p[3] - q[3]) ^ 2) ^ 0.5 end
end
local function spot(mapID, x, y, name) return {mapID = mapID, x = x, y = y, name = name} end

-- ---------------------------------------------------------------- what a zone's nodes need
-- The skill that gathers SHARE of the zone's nodes of that kind (FarmingPlanner's known nodes, from Main.lua's
-- ClassicGatheringLocations5); nil when GF has too few node positions there.
local needs = {}
function G.ZoneNeed(kind, mapID)
    if not (KINDS[kind] and mapID) then return nil end
    local key = kind .. ':' .. mapID
    if needs[key] ~= nil then return needs[key] or nil end
    local F = ns.FarmingPlanner
    if F and F.LoadKnown then pcall(F.LoadKnown) end
    local skills = {}
    for _, id in pairs(F and F.known and F.known[kind] and F.known[kind][mapID] or NONE) do
        local m = F.meta and F.meta[id]
        if m and m.kind == kind then skills[#skills + 1] = tonumber(m.skill) or 1 end
    end
    local need = false
    if #skills >= MIN_NODES then
        sort(skills)
        need = skills[ceil(#skills * SHARE)]
    end
    needs[key] = need
    return need or nil
end

-- The next zone on the road to 60 that isn't this ring's (QuestRoadmap.lua).
local function nextZone(s, here)
    local road = P.RoadFor and P.RoadFor(s, P.last)
    for _, c in ipairs(road and road.chapters or NONE) do
        if c.kind == 'zone' and c.mapID and c.mapID ~= here then return c.mapID end
    end
end

-- The highest cap the character's level allows (PlanData's rank gates), never below the cap already learned.
local function levelCap(level, cap)
    local best = cap
    for _, g in ipairs(gates()) do
        if level >= g.level and g.cap > best then best = g.cap end
    end
    return best
end

-- The profession furthest behind on this ring: {kind, rank, cap, goal, urgent}, or nil.
function G.Need(s, here)
    local level = tonumber(s.level) or 1
    local after = nextZone(s, here)
    local best
    for _, kind in ipairs(ORDER) do
        local rank, cap = rankOf(s, kind)
        if rank then
            local nowNeed, nextNeed = G.ZoneNeed(kind, here), after and G.ZoneNeed(kind, after)
            local need = max(nowNeed or 0, nextNeed or 0)
            local goal = min(need, levelCap(level, cap))
            if goal - rank >= MIN_GAP and (not best or need - rank > best.need - best.rank) then
                best = {kind = kind, rank = rank, cap = cap, need = need, goal = goal,
                    urgent = nowNeed ~= nil and nowNeed - rank >= MIN_GAP}
            end
        end
    end
    return best
end

-- ---------------------------------------------------------------- the route
-- Each item's lowest node skill for a kind (ClassicGatheringMeta).
local itemSkills = {}
local function skillsOf(kind)
    if itemSkills[kind] then return itemSkills[kind] end
    local F, out = ns.FarmingPlanner, {}
    for _, m in pairs(F and F.meta or NONE) do
        local item, skill = tonumber(m.item), tonumber(m.skill) or 1
        if m.kind == kind and item and (not out[item] or skill < out[item]) then out[item] = skill end
    end
    itemSkills[kind] = out
    return out
end
-- Seconds from `rank` towards `goal` on one route, and the skill it reaches (it stops where its nodes go green).
local function simulate(route, skills, rank, goal)
    local nodes, extra = {}, 0
    for item, y in pairs(route.yields) do
        local sk = skills[item]
        if sk and y[2] > 0 then nodes[#nodes + 1] = {sk, y[2]}; extra = extra + (y[3] or 0) end
    end
    if not nodes[1] then return nil end
    local cycle = max(route.lap_seconds + extra, route.respawn_seconds)
    local seconds, r = 0, rank
    while r < goal do
        local ups = 0
        for i = 1, #nodes do
            local sk, n = nodes[i][1], nodes[i][2]
            if r >= sk then
                if r < sk + ORANGE then ups = ups + n elseif r < sk + YELLOW then ups = ups + n * YELLOW_RATE end
            end
        end
        if ups <= 0 then break end
        seconds, r = seconds + cycle / ups, r + 1
    end
    return seconds, r
end
-- Where a route's loop starts nearest `from`, from its packed geometry; nil when it can't be read.
local function entry(route, from)
    local runtime = GrindingForeverRouteRuntime
    if not (runtime and runtime.ResolveRoute) then return nil end
    local was = runtime.GetActiveZoneID and runtime.GetActiveZoneID()
    local ok, points = pcall(runtime.ResolveRoute, route.zone_id, route.route_id)
    if was and was ~= route.zone_id then pcall(runtime.ActivateZone, was)
    elseif not was and runtime.ClearActiveZone then runtime.ClearActiveZone() end
    if not (ok and type(points) == 'table' and points[1]) then return nil end
    local best, bestD
    for _, p in ipairs(points) do
        local at = spot(route.zone_id, p[1], p[2])
        local d = yards(from, at)
        if d and (not bestD or d < bestD) then best, bestD = at, d end
    end
    return best or spot(route.zone_id, points[1][1], points[1][2])
end
local function better(a, b)
    if a.reach ~= b.reach then return a.reach > b.reach end
    if a.seconds ~= b.seconds then return a.seconds < b.seconds end
    if a.zone ~= b.zone then return a.zone < b.zone end
    return a.route < b.route
end
-- The best route for a need, from the Hub `from`: {zone, route, name, start, reach, seconds}, or nil.
local routeMemo = {}
function G.BestRoute(kind, rank, goal, from, s)
    local cards, lookup = GrindingForeverFarmCards, ns.FarmRoutes
    if not (cards and type(cards.cards) == 'table' and lookup and lookup.Decode and P.World(from)) then return nil end
    local level = tonumber(s.level) or 1
    local key = format('%s:%d:%d:%d:%d:%.1f:%.1f:%s', kind, rank, goal, level, from.mapID, from.x or 0, from.y or 0, tostring(P.flightStamp))
    if routeMemo.key == key then return routeMemo.value end
    local continent = P.World(from)[1]
    local speed, faction = P.RunSpeed(s), s.faction
    local skills, want = skillsOf(kind), KINDS[kind]
    local found = {}
    for zone, text in pairs(cards.cards) do
        local centre = spot(zone, 50, 50)
        local w = P.World(centre)
        if w and w[1] == continent then
            local ride
            for line in text:gmatch('[^\n]+') do
                if line:find('^%d+;' .. want .. ';') then
                    local route = lookup.Decode(zone, line)
                    if route and route.min_level <= level then
                        local seconds, reach = simulate(route, skills, rank, goal)
                        if seconds and reach > rank then
                            ride = ride or (P.TravelSeconds(from, centre, speed, faction) or huge)
                            found[#found + 1] = {zone = zone, route = route.route_id, name = route.name, reach = reach,
                                gather = seconds, seconds = seconds + 2 * ride, decoded = route}
                        end
                    end
                end
            end
        end
    end
    sort(found, better)
    -- The few best by the zone's middle, then each by its own nearest point of the loop.
    local best
    for i = 1, min(SHORTLIST, #found) do
        local c = found[i]
        c.start = entry(c.decoded, from)
        if c.start then
            c.seconds = c.gather + 2 * (P.TravelSeconds(from, c.start, speed, faction) or huge)
            if not best or better(c, best) then best = c end
        end
    end
    if best then best.decoded = nil end
    routeMemo.key, routeMemo.value = key, best
    return best
end

-- ---------------------------------------------------------------- trainers
local function teaches(t)
    local role = tostring(t.role or '')
    if ARTISAN[t.name] or role:find('Superior', 1, true) then return 300 end
    if role:find('Junior', 1, true) or role:find('Apprentice', 1, true) then return 150 end
    return 225
end
-- The trainer of the character's faction nearest `from` who teaches up to `cap`.
function G.Trainer(kind, cap, from, s)
    local list = ns.ProfessionOnboardingTrainers and ns.ProfessionOnboardingTrainers[SKILL_LINE[kind]]
    local best, bestT, speed = nil, nil, P.RunSpeed(s)
    for _, t in ipairs(list or NONE) do
        if (t.faction == s.faction or t.faction == 'Both') and teaches(t) >= cap then
            local at = spot(t.mapID, t.x, t.y, t.name)
            local secs = P.TravelSeconds(from, at, speed, s.faction)
            if secs and (not bestT or secs < bestT) then best, bestT = at, secs end
        end
    end
    return best
end
-- The next rank to train when the goal is past the cap: {cap, level, skill}, or nil.
local function nextGate(trip, rank, cap, level)
    if trip.goal <= cap then return nil end
    for _, g in ipairs(gates()) do
        if g.cap > cap then
            if level >= g.level and rank >= g.skill then return g end
            return nil
        end
    end
end

-- ---------------------------------------------------------------- the trip under way
local function ringHubs(map)
    local all = E.state and E.state.faction == 'Alliance' and ns.AllianceZoneRings or ns.ZoneRings
    local ring = type(all) == 'table' and all[map]
    return type(ring) == 'table' and ring.hubs or NONE
end
-- The ring's Hub nearest the route (where the trip comes back to).
local function backHub(map, start)
    local best, bestD
    for _, h in ipairs(ringHubs(map)) do
        local at = spot(map, h.x, h.y, h.name)
        local d = yards(at, start) or huge
        if not bestD or d < bestD then best, bestD = at, d end
    end
    return best
end
-- The step list's buttons on the trip's rows: Done (Main.lua's P.Done, saved as manual[id]) finishes that row; Skip
-- (P.Skip, a short deferral) skips the whole trip. Both marks are read once and taken off again, so a later trip's
-- rows start clean. Returns the steps marked done, and whether any was skipped.
local function marks()
    local db, now = E.db, E.Time and E.Time() or 0
    local done, skip = {}, false
    for _, step in ipairs(STEPS) do
        local id = ID .. step
        if type(db.manual) == 'table' and db.manual[id] then done[step], db.manual[id] = true, nil end
        if type(db.deferred) == 'table' and db.deferred[id] then
            if db.deferred[id] > now then skip = true end
            db.deferred[id] = nil
        end
    end
    return done, skip
end
-- Done or skipped: the plan rejoins the ring at the nearest Hub (as Fresh Steps does; the ring's quests and what is
-- done of them are untouched, only the Petal it was on is let go).
local function finish()
    E.db.gatheringTrip = nil
    marks()
    P.journey, P.locked, P.cache = nil, nil, nil
    E.db.ringPlace = nil
end
local function canStart(s)
    if R.holiday then return false end
    return R.HubAt(s.position) ~= nil
end

-- QuestPlan's P.Apply, before planning: carries the trip on, ends it, or starts one at a Hub. G.trip = the trip now.
function G.Update(s)
    G.trip = nil
    local db = E.db
    if not (db and type(s) == 'table' and type(s.position) == 'table') then return end
    db.planGather = nil                                   -- the old "Gather on this trip" goal (removed with this ticket)
    local trip = db.gatheringTrip
    if type(trip) == 'table' then
        local rank = rankOf(s, trip.kind)
        local done, skip = marks()
        if skip then
            db.gatheringSkip = db.gatheringSkip or {}
            db.gatheringSkip[trip.kind] = {map = trip.map, urgent = trip.urgent}
            finish()
            return
        end
        if done.train then trip.trained = true end
        if done.go then trip.arrived = true end
        if done.gather then trip.gathered = true end
        local reached = rank and (rank >= trip.goal or trip.gathered)
        if not rank or done.back or reached and R.HubAt(s.position) then finish() return end
        if not trip.arrived and (yards(s.position, trip.start) or huge) <= ARRIVE_YARDS then trip.arrived = true end
        G.trip = trip
        return
    end
    if not canStart(s) then return end
    local here = s.position.mapID
    local need = G.Need(s, here)
    if not need then return end
    local skip = db.gatheringSkip and db.gatheringSkip[need.kind]
    if type(skip) == 'table' then
        if skip.map ~= here then db.gatheringSkip[need.kind] = nil
        elseif not (need.urgent and not skip.urgent) then return end
    end
    -- Measured from the Hub's own spot (the ride from the Hub; and the choice holds while the player walks about in it).
    local hubName, from = R.HubAt(s.position), nil
    for _, h in ipairs(ringHubs(here)) do if h.name == hubName then from = spot(here, h.x, h.y, h.name) end end
    from = from or spot(here, s.position.x, s.position.y)
    local route = G.BestRoute(need.kind, need.rank, need.goal, from, s)
    if not route or min(route.reach, need.goal) - need.rank < MIN_GAP then return end
    local back = backHub(here, route.start)
    if not back then return end
    marks()
    trip = {kind = need.kind, goal = min(route.reach, need.goal), map = here, urgent = need.urgent, zone = route.zone,
        route = route.route, name = route.name, start = route.start, back = back}
    db.gatheringTrip = trip
    G.trip = trip
end
R.GatheringNow = function(s)
    if s then G.Update(s) end
    return G.trip
end

-- The trip's rows now, in order (row._gathering = the profession).
function G.Rows(s)
    local trip = G.trip
    if not trip then return {} end
    local rank, cap = rankOf(s, trip.kind)
    if not rank then return {} end
    local out = {}
    local function add(step, title, detail, body, dest)
        out[#out + 1] = {id = ID .. step, kind = 'information', category = 'Gathering', title = title, detail = detail,
            body = body, destination = P.Spot(dest, title), questStep = false, planGathering = true, _gathering = trip.kind}
    end
    local going = rank < trip.goal and not trip.gathered
    local gate = going and not trip.trained and nextGate(trip, rank, cap, tonumber(s.level) or 1)
    if gate then
        local t = G.Trainer(trip.kind, gate.cap, s.position, s)
        if t then
            local title = format('Train %s %s', RANK_NAME[gate.cap] or 'the next rank of', trip.kind)
            add('train', title, t.name, format('%s at %s, so %s can go past %d on the route.', title, t.name, trip.kind, cap), t)
        end
    end
    if going then
        if not trip.arrived then
            add('go', 'Go to ' .. trip.name, nil, format('Ride to %s for %s.', trip.name, trip.kind), trip.start)
        end
        local what = KINDS[trip.kind]
        add('gather', 'Gather round ' .. trip.name, format('until %s %d', trip.kind, trip.goal),
            format('Follow the loop round %s and gather every %s you can until %s %d (now %d). The Farming tab shows the loop on the map.',
                trip.name, what, trip.kind, trip.goal, rank), trip.start)
    end
    add('back', 'Back to ' .. trip.back.name, nil, format('Back to %s; the ring carries on from there.', trip.back.name), trip.back)
    return out
end

-- QuestPlan's P.Apply, once the plan is in `out`: the trip's rows go just before the ring's own (after a bag trip, a
-- dungeon trip, a Class trip or a Holiday that comes first), or after the must-do steps when the ring has none listed.
function G.Insert(out, plan, s, at)
    if not G.trip then return end
    local rows = G.Rows(s)
    if not rows[1] then return end
    local ring
    for _, b in ipairs(plan and plan.blocks or NONE) do if b.ringHub then ring = b break end end
    local pos
    if ring then
        local mine = {}
        for _, st in ipairs(ring.route or NONE) do if st.row then mine[st.row] = true end end
        for i, row in ipairs(out) do if type(row) == 'table' and mine[row] then pos = i break end end
    end
    if not pos then
        -- No ring rows: after every step of the trips that come first.
        pos = at or 1
        local first = plan and plan.blocks and plan.blocks[1]
        local lead = first and not first.ringHub and first.quests or NONE
        for i, row in ipairs(out) do
            if type(row) == 'table' and (row._holiday or row.quest and lead[row.quest]) then pos = i + 1 end
        end
    end
    for k, row in ipairs(rows) do table.insert(out, pos + k - 1, row) end
end

-- The card (GroupedSteps.lua): nil unless a trip is under way.
function G.Card(s)
    local trip = G.trip
    if not trip then return nil end
    local rank = rankOf(s or E.state, trip.kind) or 0
    return {key = format('%s:%d:%d', trip.kind, trip.zone, trip.route), title = 'Gathering trip',
        heading = 'Gathering trip · ' .. trip.name, progress = format('%s %d/%d', trip.kind, min(rank, trip.goal), trip.goal)}
end
